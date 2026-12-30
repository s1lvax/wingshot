/**
 * WINGSHOT accounts, server directory, leaderboard, match history, crash reporting,
 * and community pack CDN on Cloudflare Workers + D1 + R2.
 *
 * Keeps full HTTP parity with tools/accounts/server.py and docs/CONTRACT-wave2.md
 * so desktop WINGSHOT 0.3.2 clients work with zero changes.
 */

import { renderProfileCardPng } from "./card.js";

const NAME_RE = /^[A-Za-z0-9_-]{3,18}$/;
const CLAN_TAG_RE = /^[A-Z0-9]{2,4}$/;
const SERVER_ID_RE = /^[A-Za-z0-9_.-]{1,48}$/;
const MIN_PASSWORD = 6;
const MAX_BODY = 128 * 1024;
const MAX_CRASH_BODY = 32 * 1024;
const PBKDF2_ITERATIONS = 100000; // Cloudflare Workers WebCrypto max is 100,000
const SESSION_SEC = 180 * 24 * 3600;
const SERVER_TTL = 35.0;
const MAX_SERVERS = 100;

const RATE_AUTH = { prefix: "auth", limit: 10, windowSec: 60 };
const RATE_CRASH = { prefix: "crash", limit: 5, windowSec: 600 };
const RATE_MATCH = { prefix: "match", limit: 10, windowSec: 300 };
const RATE_RENAME = { prefix: "rename", limit: 5, windowSec: 600 };

const WEAPON_NAMES = {
  peregrine: "AWX-338",
  harrier: "M95 .50",
  merlin: "R700 Scout",
  kestrel: "WA-200",
  acor: "1894 Ranger",
  brecha: "870 Slug",
  virote: "TAC-15",
  shrike: "R-357",
  estalo: "DB-45",
  fagulha: "XM-9 Rail",
  knife: "Karambit",
  butterfly: "Butterfly Knife",
};
const TITLES = ["Fledgling", "Talon", "Raptor", "Stoop", "Apex", "Wingshot"];

const TRUSTED_ORIGINS = new Set([
  "https://wingshot.online",
  "https://www.wingshot.online",
  "https://wingshot-web.pages.dev",
]);
const LOCAL_ORIGIN_RE = /^http:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/;

const ALL_WEAPONS = [
  "shrike", "merlin", "kestrel", "harrier", "peregrine", "acor",
  "brecha", "virote", "estalo", "fagulha", "knife", "butterfly",
];
const ALL_PACK_SKINS = [
  "hazard", "ivory", "cobalt", "relic", "obsidian", "crimson",
  "azulejo", "solar", "aurora",
];
const ALL_MYTHICS = [
  "skin:void", "skin:kintsugi", "skin:reactive", "skin:damascus", "skin:prismatic",
  "trail:void_ribbon", "trail:solar_arc", "trail:plasma_storm", "trail:ember_wake",
  "kill:void_dissolve", "kill:golden_ash", "kill:arc_pulse",
  "reticle:void_halo", "reticle:sovereign_gold", "reticle:pulse_range",
  "banner:event_horizon", "banner:sovereign_crest", "banner:obsidian_crown",
];
const ALL_MEDALS = [
  "one_shot", "headshot", "wallbang", "airborne", "longshot", "noscope",
  "quickscope", "double", "triple", "through_smoke", "wallrun_kill",
  "first_blood", "clutch",
];
const ALL_STAT_KEYS = [
  "kills", "ground", "aerial", "wallrun", "flying", "slide",
  "headshot", "quickscope", "noscope", "longshot", "wallbang",
];

const MAX_XP = 315650;
const UNLOCK_MASTERY = 500.0;
const UNLOCK_PACKS = 25;

// Progression.gd constants for leaderboard level calculation
const MAX_LEVEL = 60;
const XP_FIRST = 1000;
const XP_STEP = 150;

const VALID_MODES = new Set(["snd", "ffa", "oitc"]);
const VALID_MAPS = new Set(["ribeira", "freight", "sandgate"]);
const MAP_DISPLAY = {
  ribeira: "Ribeira",
  freight: "Drydock",
  sandgate: "Kasbah",
};

class Refused extends Error {
  constructor(status, error, extraHeaders = {}) {
    super(error);
    this.status = status;
    this.error = error;
    this.extraHeaders = extraHeaders;
  }
}

const enc = new TextEncoder();

function corsOriginFor(request, isPublic) {
  if (isPublic) return "*";
  const origin = request ? (request.headers.get("Origin") || "") : "";
  if (TRUSTED_ORIGINS.has(origin) || LOCAL_ORIGIN_RE.test(origin)) {
    return origin;
  }
  return "";
}

function jsonResponse(status, body, opts = {}) {
  const headers = new Headers({
    "Content-Type": "application/json",
    "Cache-Control": opts.cacheControl || "no-store",
  });
  if (opts.corsOrigin) {
    headers.set("Access-Control-Allow-Origin", opts.corsOrigin);
    if (opts.corsOrigin !== "*") {
      headers.set("Vary", "Origin");
    }
  } else if (opts.cors) {
    headers.set("Access-Control-Allow-Origin", "*");
  }
  if (opts.extraHeaders) {
    for (const [k, v] of Object.entries(opts.extraHeaders)) {
      headers.set(k, String(v));
    }
  }
  return new Response(JSON.stringify(body), { status, headers });
}

function bytesToHex(bytes) {
  let out = "";
  for (let i = 0; i < bytes.length; i++) {
    out += bytes[i].toString(16).padStart(2, "0");
  }
  return out;
}

function hexToBytes(hex) {
  if (typeof hex !== "string" || hex.length % 2 !== 0 || !/^[0-9a-fA-F]*$/.test(hex)) {
    return new Uint8Array(0);
  }
  const out = new Uint8Array(hex.length / 2);
  for (let i = 0; i < out.length; i++) {
    out[i] = parseInt(hex.slice(i * 2, i * 2 + 2), 16);
  }
  return out;
}

function bytesToBase64Url(bytes) {
  let binary = "";
  for (let i = 0; i < bytes.length; i++) {
    binary += String.fromCharCode(bytes[i]);
  }
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function constantTimeEqualBytes(a, b) {
  if (!(a instanceof Uint8Array) || !(b instanceof Uint8Array)) return false;
  if (a.byteLength !== b.byteLength) return false;
  if (typeof crypto.subtle.timingSafeEqual === "function") {
    return crypto.subtle.timingSafeEqual(a, b);
  }
  let diff = 0;
  for (let i = 0; i < a.byteLength; i++) diff |= a[i] ^ b[i];
  return diff === 0;
}

function constantTimeEqualStrings(a, b) {
  const ba = enc.encode(typeof a === "string" ? a : "");
  const bb = enc.encode(typeof b === "string" ? b : "");
  if (ba.byteLength !== bb.byteLength) {
    // Burn a constant comparison pass before returning false
    constantTimeEqualBytes(ba, ba);
    return false;
  }
  return constantTimeEqualBytes(ba, bb);
}

async function sha256Hex(text) {
  const buf = await crypto.subtle.digest("SHA-256", enc.encode(text));
  return bytesToHex(new Uint8Array(buf));
}

async function pbkdf2Hex(password, saltBytes) {
  const keyMaterial = await crypto.subtle.importKey(
    "raw",
    enc.encode(password),
    "PBKDF2",
    false,
    ["deriveBits"],
  );
  const bits = await crypto.subtle.deriveBits(
    {
      name: "PBKDF2",
      hash: "SHA-256",
      salt: saltBytes,
      iterations: PBKDF2_ITERATIONS,
    },
    keyMaterial,
    256,
  );
  return bytesToHex(new Uint8Array(bits));
}

function randomToken() {
  const buf = new Uint8Array(32);
  crypto.getRandomValues(buf);
  return bytesToBase64Url(buf);
}

function randomSalt() {
  const buf = new Uint8Array(16);
  crypto.getRandomValues(buf);
  return buf;
}

function expandIpv6(ip) {
  const clean = ip.split("%")[0].trim().toLowerCase();
  if (!clean.includes(":")) return null;
  const parts = clean.split("::");
  if (parts.length > 2) return null;
  const left = parts[0] ? parts[0].split(":").filter(Boolean) : [];
  const right = parts.length === 2 && parts[1] ? parts[1].split(":").filter(Boolean) : [];
  // Reject IPv4-mapped suffix simplicity edge cases cleanly
  const missing = 8 - (left.length + right.length);
  if ((parts.length === 2 && missing < 0) || (parts.length === 1 && left.length !== 8)) return null;
  const full = parts.length === 2
    ? [...left, ...new Array(missing).fill("0"), ...right]
    : left;
  if (full.length !== 8) return null;
  const hextets = full.map((h) => {
    const n = parseInt(h, 16);
    if (!Number.isFinite(n) || n < 0 || n > 0xffff) return null;
    return n.toString(16);
  });
  if (hextets.some((h) => h === null)) return null;
  return `${hextets[0]}:${hextets[1]}:${hextets[2]}:${hextets[3]}::/64`;
}

function clientIpKey(request) {
  let raw = request.headers.get("CF-Connecting-IP") || "";
  if (!raw) {
    const xff = request.headers.get("X-Forwarded-For") || "";
    raw = xff.split(",").pop().trim();
  }
  raw = raw || "127.0.0.1";
  if (raw.includes(":")) {
    const v6 = expandIpv6(raw);
    if (v6) return v6;
  }
  return raw;
}

async function readBodyBytes(request, maxBytes) {
  const cl = request.headers.get("Content-Length");
  if (cl !== null && cl !== "") {
    if (!/^[0-9]{1,12}$/.test(cl)) {
      throw new Refused(400, "Bad length");
    }
    if (Number(cl) > maxBytes) {
      throw new Refused(413, "Too big");
    }
  }
  if (!request.body) return new Uint8Array(0);
  const reader = request.body.getReader();
  const chunks = [];
  let total = 0;
  while (true) {
    const { done, value } = await reader.read();
    if (done) break;
    total += value.byteLength;
    if (total > maxBytes) {
      await reader.cancel().catch(() => {});
      throw new Refused(413, "Too big");
    }
    chunks.push(value);
  }
  const out = new Uint8Array(total);
  let offset = 0;
  for (const c of chunks) {
    out.set(c, offset);
    offset += c.byteLength;
  }
  return out;
}

async function readJsonObject(request, maxBytes = MAX_BODY) {
  const raw = await readBodyBytes(request, maxBytes);
  let text = "";
  try {
    text = new TextDecoder("utf-8", { fatal: true }).decode(raw);
  } catch {
    throw new Refused(400, "Not JSON");
  }
  let got;
  try {
    got = JSON.parse(text);
  } catch {
    throw new Refused(400, "Not JSON");
  }
  if (got === null || typeof got !== "object" || Array.isArray(got)) {
    throw new Refused(400, "Not a JSON object");
  }
  return got;
}

function isPlainObject(v) {
  return v !== null && typeof v === "object" && !Array.isArray(v);
}

function isUnlockAllUser(username, env) {
  if (typeof username !== "string") return false;
  const list = String(env.UNLOCK_ALL_USERS || "")
    .split(",")
    .map((u) => u.trim().toLowerCase())
    .filter(Boolean);
  return list.includes(username.toLowerCase());
}

// ---------- Godot JSON.from_native Dictionary helpers ----------

function isGodotDict(obj) {
  return isPlainObject(obj) && obj.type === "Dictionary" && Array.isArray(obj.args);
}

function godotDictGet(d, key, fallback = undefined) {
  const k = `s:${key}`;
  const args = d.args;
  for (let i = 0; i < args.length - 1; i += 2) {
    if (args[i] === k) return args[i + 1];
  }
  return fallback;
}

function godotDictSet(d, key, value) {
  const k = `s:${key}`;
  const args = d.args;
  for (let i = 0; i < args.length - 1; i += 2) {
    if (args[i] === k) {
      args[i + 1] = value;
      return;
    }
  }
  args.push(k, value);
}

function godotNum(v, fallback = 0.0) {
  if (typeof v === "string" && v.length >= 2 && v[1] === ":" && (v[0] === "i" || v[0] === "f")) {
    const n = Number(v.slice(2));
    return Number.isFinite(n) ? n : fallback;
  }
  if (typeof v === "number" && Number.isFinite(v)) return v;
  return fallback;
}

function godotBool(v, fallback = false) {
  if (v === "b:true") return true;
  if (v === "b:false") return false;
  if (typeof v === "boolean") return v;
  return fallback;
}

function godotCount(v) {
  return Math.max(0, Math.floor(godotNum(v, 0) + 0.0001));
}

function sumDictNumbers(v) {
  if (isGodotDict(v)) {
    let sum = 0;
    for (let i = 1; i < v.args.length; i += 2) {
      sum += godotCount(v.args[i]);
    }
    return sum;
  }
  if (isPlainObject(v)) {
    let sum = 0;
    for (const val of Object.values(v)) {
      sum += godotCount(val);
    }
    return sum;
  }
  return godotCount(v);
}

function fmtFloat(n) {
  return Number.isInteger(n) ? n.toFixed(1) : String(n);
}

function applyUnlockAllGodotProfile(profile) {
  godotDictSet(profile, "unlock_all", true);
  godotDictSet(profile, "xp", `i:${Math.max(godotCount(godotDictGet(profile, "xp")), MAX_XP)}`);
  godotDictSet(profile, "prestige", `i:${Math.max(godotCount(godotDictGet(profile, "prestige")), 1)}`);

  let packs = godotDictGet(profile, "packs");
  if (!isGodotDict(packs)) {
    packs = { type: "Dictionary", args: [] };
    godotDictSet(profile, "packs", packs);
  }
  for (const tier of ["field", "tactical", "apex", "vault"]) {
    godotDictSet(packs, tier, `i:${Math.max(godotCount(godotDictGet(packs, tier)), UNLOCK_PACKS)}`);
  }

  let mastery = godotDictGet(profile, "mastery");
  if (!isGodotDict(mastery)) {
    mastery = { type: "Dictionary", args: [] };
    godotDictSet(profile, "mastery", mastery);
  }
  for (const w of ALL_WEAPONS) {
    const cur = godotNum(godotDictGet(mastery, w));
    godotDictSet(mastery, w, `f:${fmtFloat(Math.max(cur, UNLOCK_MASTERY))}`);
  }

  let skins = godotDictGet(profile, "unlocked_skins");
  if (!Array.isArray(skins)) {
    skins = [];
    godotDictSet(profile, "unlocked_skins", skins);
  }
  const seen = new Set(skins.filter((x) => typeof x === "string"));
  for (const w of ALL_WEAPONS) {
    for (const s of ALL_PACK_SKINS) {
      const entry = `s:${w}:${s}`;
      if (!seen.has(entry)) {
        skins.push(entry);
        seen.add(entry);
      }
    }
  }

  let mythics = godotDictGet(profile, "unlocked_mythics");
  if (!Array.isArray(mythics)) {
    mythics = [];
    godotDictSet(profile, "unlocked_mythics", mythics);
  }
  const seenMythics = new Set(mythics.filter((x) => typeof x === "string"));
  for (const m of ALL_MYTHICS) {
    const entry = `s:${m}`;
    if (!seenMythics.has(entry)) {
      mythics.push(entry);
      seenMythics.add(entry);
    }
  }

  let medals = godotDictGet(profile, "medals");
  if (!isGodotDict(medals)) {
    medals = { type: "Dictionary", args: [] };
    godotDictSet(profile, "medals", medals);
  }
  for (const m of ALL_MEDALS) {
    godotDictSet(medals, m, `i:${Math.max(godotCount(godotDictGet(medals, m)), 100)}`);
  }

  let wstats = godotDictGet(profile, "weapon_stats");
  if (!isGodotDict(wstats)) {
    wstats = { type: "Dictionary", args: [] };
    godotDictSet(profile, "weapon_stats", wstats);
  }
  for (const w of ALL_WEAPONS) {
    let entry = godotDictGet(wstats, w);
    if (!isGodotDict(entry)) {
      entry = { type: "Dictionary", args: [] };
      godotDictSet(wstats, w, entry);
    }
    for (const st of ALL_STAT_KEYS) {
      godotDictSet(entry, st, `i:${Math.max(godotCount(godotDictGet(entry, st)), 100)}`);
    }
  }
}

function applyUnlockAllPlainProfile(profile) {
  profile.unlock_all = true;
  profile.xp = Math.max(godotCount(profile.xp), MAX_XP);
  profile.prestige = Math.max(godotCount(profile.prestige), 1);

  if (!isPlainObject(profile.packs)) profile.packs = {};
  for (const tier of ["field", "tactical", "apex", "vault"]) {
    profile.packs[tier] = Math.max(godotCount(profile.packs[tier]), UNLOCK_PACKS);
  }

  if (!isPlainObject(profile.mastery)) profile.mastery = {};
  for (const w of ALL_WEAPONS) {
    profile.mastery[w] = Math.max(godotNum(profile.mastery[w]), UNLOCK_MASTERY);
  }

  if (!Array.isArray(profile.unlocked_skins)) profile.unlocked_skins = [];
  const seen = new Set(profile.unlocked_skins.filter((x) => typeof x === "string"));
  for (const w of ALL_WEAPONS) {
    for (const s of ALL_PACK_SKINS) {
      const entry = `${w}:${s}`;
      if (!seen.has(entry)) {
        profile.unlocked_skins.push(entry);
        seen.add(entry);
      }
    }
  }

  if (!Array.isArray(profile.unlocked_mythics)) profile.unlocked_mythics = [];
  const seenMythics = new Set(profile.unlocked_mythics.filter((x) => typeof x === "string"));
  for (const m of ALL_MYTHICS) {
    if (!seenMythics.has(m)) {
      profile.unlocked_mythics.push(m);
      seenMythics.add(m);
    }
  }

  if (!isPlainObject(profile.medals)) profile.medals = {};
  for (const m of ALL_MEDALS) {
    profile.medals[m] = Math.max(godotCount(profile.medals[m]), 100);
  }

  if (!isPlainObject(profile.weapon_stats)) profile.weapon_stats = {};
  for (const w of ALL_WEAPONS) {
    if (!isPlainObject(profile.weapon_stats[w])) profile.weapon_stats[w] = {};
    for (const st of ALL_STAT_KEYS) {
      profile.weapon_stats[w][st] = Math.max(godotCount(profile.weapon_stats[w][st]), 100);
    }
  }
}

function applyUnlockAll(data) {
  if (!isPlainObject(data) || Object.keys(data).length === 0) {
    const profile = { type: "Dictionary", args: [] };
    applyUnlockAllGodotProfile(profile);
    return { type: "Dictionary", args: ["s:profile", profile] };
  }
  if (isGodotDict(data)) {
    let profile = godotDictGet(data, "profile");
    if (!isGodotDict(profile)) {
      profile = { type: "Dictionary", args: [] };
      godotDictSet(data, "profile", profile);
    }
    applyUnlockAllGodotProfile(profile);
    return data;
  }
  const profile = data.profile;
  if (isGodotDict(profile)) {
    applyUnlockAllGodotProfile(profile);
    return data;
  }
  if (!isPlainObject(profile)) {
    data.profile = {};
  }
  applyUnlockAllPlainProfile(data.profile);
  return data;
}

function computeLevelInfo(xp) {
  let level = 1;
  let into = Math.max(0, Math.floor(xp));
  while (level < MAX_LEVEL) {
    const need = XP_FIRST + XP_STEP * (level - 1);
    if (into < need) break;
    into -= need;
    level += 1;
  }
  const need = XP_FIRST + XP_STEP * (Math.min(level, MAX_LEVEL - 1) - 1);
  const tier = Math.min(5, Math.floor((level - 1) / 10));
  return {
    level,
    xp_into: level < MAX_LEVEL ? into : need,
    xp_need: need,
    title: TITLES[tier],
  };
}

function computeLevel(xp) {
  return computeLevelInfo(xp).level;
}

function dictToPlainCounts(v) {
  const out = {};
  if (isGodotDict(v)) {
    for (let i = 0; i < v.args.length - 1; i += 2) {
      const rk = v.args[i];
      if (typeof rk !== "string") continue;
      const k = rk.startsWith("s:") ? rk.slice(2) : rk;
      out[k] = godotCount(v.args[i + 1]);
    }
  } else if (isPlainObject(v)) {
    for (const [k, val] of Object.entries(v)) {
      out[k] = godotCount(val);
    }
  }
  return out;
}

function dictToPlainFloats(v) {
  const out = {};
  if (isGodotDict(v)) {
    for (let i = 0; i < v.args.length - 1; i += 2) {
      const rk = v.args[i];
      if (typeof rk !== "string") continue;
      const k = rk.startsWith("s:") ? rk.slice(2) : rk;
      out[k] = Math.max(0, godotNum(v.args[i + 1], 0));
    }
  } else if (isPlainObject(v)) {
    for (const [k, val] of Object.entries(v)) {
      out[k] = Math.max(0, godotNum(val, 0));
    }
  }
  return out;
}

function getProfileObj(data) {
  if (isGodotDict(data)) {
    const p = godotDictGet(data, "profile");
    if (isGodotDict(p)) return p;
  } else if (isPlainObject(data)) {
    if (isGodotDict(data.profile) || isPlainObject(data.profile)) {
      return data.profile;
    }
  }
  return null;
}

function getSettingsObj(data) {
  if (isGodotDict(data)) {
    const s = godotDictGet(data, "settings");
    if (isGodotDict(s)) return s;
  } else if (isPlainObject(data)) {
    if (isGodotDict(data.settings) || isPlainObject(data.settings)) {
      return data.settings;
    }
  }
  return null;
}

function extractProfileSummary(username, data, isUnlockEnv) {
  const profile = getProfileObj(data);
  if (!profile) {
    const li = computeLevelInfo(0);
    return {
      username,
      level: li.level,
      prestige: 0,
      title: li.title,
      xp: 0,
      xp_into: li.xp_into,
      xp_need: li.xp_need,
      kills: 0,
      deaths: 0,
      assists: 0,
      kda_kills: 0,
      kd: null,
      kda: null,
      headshots: 0,
      noscopes: 0,
      wallbangs: 0,
      best_chain: 0,
      longest_shot_m: 0,
      time_played_s: 0,
      wins: 0,
      matches: 0,
      wins_by_mode: { snd: 0, ffa: 0, oitc: 0 },
      matches_by_mode: { snd: 0, ffa: 0, oitc: 0 },
      unlocked_skins: 0,
      unlocked_mythics: 0,
      packs: { field: 1, tactical: 0, apex: 0, vault: 0 },
      top_weapons: [],
      medals: {},
      unlock_all: Boolean(isUnlockEnv),
    };
  }
  const get = (k) => (isGodotDict(profile) ? godotDictGet(profile, k) : profile[k]);
  const xp = godotCount(get("xp"));
  const prestige = godotCount(get("prestige"));
  const li = computeLevelInfo(xp);
  const winsRaw = dictToPlainCounts(get("wins"));
  const matchesRaw = dictToPlainCounts(get("matches"));
  const winsByMode = { snd: winsRaw.snd || 0, ffa: winsRaw.ffa || 0, oitc: winsRaw.oitc || 0 };
  const matchesByMode = { snd: matchesRaw.snd || 0, ffa: matchesRaw.ffa || 0, oitc: matchesRaw.oitc || 0 };
  const packsRaw = dictToPlainCounts(get("packs"));
  const skinsArr = Array.isArray(get("unlocked_skins")) ? get("unlocked_skins") : [];
  const uniqueSkins = new Set(skinsArr.filter((s) => typeof s === "string"));
  const mythicsArr = Array.isArray(get("unlocked_mythics")) ? get("unlocked_mythics") : [];
  const uniqueMythics = new Set(mythicsArr.filter((s) => typeof s === "string"));

  const killsByWeapon = dictToPlainCounts(get("kills_by_weapon"));
  const masteryByWeapon = dictToPlainFloats(get("mastery"));
  const allWids = new Set([...Object.keys(killsByWeapon), ...Object.keys(masteryByWeapon)]);
  const topWeapons = [];
  for (const wid of allWids) {
    const k = killsByWeapon[wid] || 0;
    const m = Math.round((masteryByWeapon[wid] || 0) * 10) / 10;
    if (k <= 0 && m <= 0) continue;
    topWeapons.push({
      id: wid,
      name: WEAPON_NAMES[wid] || wid,
      kills: k,
      mastery: m,
    });
  }
  topWeapons.sort((a, b) => (b.kills - a.kills) || (b.mastery - a.mastery) || a.name.localeCompare(b.name));

  const medalsRaw = dictToPlainCounts(get("medals"));
  const medals = {};
  for (const [m, c] of Object.entries(medalsRaw)) {
    if (c > 0) medals[m] = c;
  }

  const kills = godotCount(get("kills"));
  const deaths = godotCount(get("deaths"));
  const assists = godotCount(get("assists"));
  const kdaKills = godotCount(get("kda_kills"));
  const hasKda = deaths > 0 || assists > 0;
  const numK = kdaKills > 0 ? kdaKills : kills;
  const kd = hasKda ? Math.round((numK / Math.max(1, deaths)) * 100) / 100 : null;
  const kda = hasKda ? Math.round(((numK + assists) / Math.max(1, deaths)) * 100) / 100 : null;

  return {
    username,
    level: li.level,
    prestige,
    title: li.title,
    xp,
    xp_into: li.xp_into,
    xp_need: li.xp_need,
    kills,
    deaths,
    assists,
    kda_kills: kdaKills,
    kd,
    kda,
    headshots: godotCount(get("headshots")),
    noscopes: godotCount(get("noscopes")),
    wallbangs: godotCount(get("wallbangs")),
    best_chain: godotCount(get("best_chain")),
    longest_shot_m: Math.round(Math.max(0, godotNum(get("longest_shot_m"), 0)) * 10) / 10,
    time_played_s: godotCount(get("time_played_s")),
    wins: sumDictNumbers(get("wins")),
    matches: sumDictNumbers(get("matches")),
    wins_by_mode: winsByMode,
    matches_by_mode: matchesByMode,
    unlocked_skins: uniqueSkins.size,
    unlocked_mythics: uniqueMythics.size,
    packs: { field: packsRaw.field || 0, tactical: packsRaw.tactical || 0, apex: packsRaw.apex || 0, vault: packsRaw.vault || 0 },
    top_weapons: topWeapons.slice(0, 6),
    medals,
    unlock_all: Boolean(isUnlockEnv || godotBool(get("unlock_all"), false)),
  };
}

function extractLeaderboardStats(username, data, isUnlockEnv) {
  let profile = null;
  if (isGodotDict(data)) {
    const p = godotDictGet(data, "profile");
    if (isGodotDict(p)) profile = p;
  } else if (isPlainObject(data)) {
    if (isGodotDict(data.profile) || isPlainObject(data.profile)) {
      profile = data.profile;
    }
  }
  if (!profile) {
    return {
      username,
      level: 1,
      prestige: 0,
      xp: 0,
      kills: 0,
      deaths: 0,
      assists: 0,
      headshots: 0,
      wins: 0,
      matches: 0,
      longest_shot_m: 0,
      best_chain: 0,
      is_unlock_all: isUnlockEnv ? 1 : 0,
    };
  }
  const get = (k) => (isGodotDict(profile) ? godotDictGet(profile, k) : profile[k]);
  const xp = godotCount(get("xp"));
  const prestige = godotCount(get("prestige"));
  const kills = godotCount(get("kills"));
  const deaths = godotCount(get("deaths"));
  const assists = godotCount(get("assists"));
  const headshots = godotCount(get("headshots"));
  const bestChain = godotCount(get("best_chain"));
  const longestShot = Math.round(Math.max(0, godotNum(get("longest_shot_m"), 0)) * 10) / 10;
  const wins = sumDictNumbers(get("wins"));
  const matches = sumDictNumbers(get("matches"));
  const unlockFlag = isUnlockEnv || godotBool(get("unlock_all"), false) ? 1 : 0;
  return {
    username,
    level: computeLevel(xp),
    prestige,
    xp,
    kills,
    deaths,
    assists,
    headshots,
    wins,
    matches,
    longest_shot_m: longestShot,
    best_chain: bestChain,
    is_unlock_all: unlockFlag,
  };
}

// ---------- Rate limiting & auth ----------

async function checkRateLimit(env, bucket, ipKey, nowSec) {
  const key = `${bucket.prefix}:${ipKey}`;
  const cutoff = nowSec - bucket.windowSec;
  const row = await env.DB.prepare("SELECT stamps FROM rate_limits WHERE ip_key = ?").bind(key).first();
  let stamps = [];
  if (row && typeof row.stamps === "string") {
    try {
      const parsed = JSON.parse(row.stamps);
      if (Array.isArray(parsed)) stamps = parsed.filter((t) => typeof t === "number" && t > cutoff);
    } catch {
      stamps = [];
    }
  }
  if (stamps.length >= bucket.limit) {
    throw new Refused(429, "Too many tries, wait a minute", { "Retry-After": String(bucket.windowSec) });
  }
  stamps.push(nowSec);
  await env.DB.prepare(
    "INSERT INTO rate_limits (ip_key, stamps) VALUES (?, ?) ON CONFLICT(ip_key) DO UPDATE SET stamps = excluded.stamps",
  )
    .bind(key, JSON.stringify(stamps))
    .run();
}

async function openSession(env, userId, nowSec) {
  const token = randomToken();
  const key = await sha256Hex(token);
  await env.DB.batch([
    env.DB.prepare("DELETE FROM sessions WHERE used_at <= ?").bind(nowSec - SESSION_SEC),
    env.DB.prepare("INSERT INTO sessions (token, user_id, used_at) VALUES (?, ?, ?)").bind(key, userId, nowSec),
  ]);
  return token;
}

async function requireSession(request, env, nowSec) {
  const auth = request.headers.get("Authorization") || "";
  const sp = auth.indexOf(" ");
  if (sp <= 0) throw new Refused(401, "Sign in again");
  const kind = auth.slice(0, sp).toLowerCase();
  const token = auth.slice(sp + 1).trim();
  if (kind !== "bearer" || !token) throw new Refused(401, "Sign in again");
  const key = await sha256Hex(token);
  const user = await env.DB.prepare(
    "SELECT users.* FROM sessions JOIN users ON users.id = sessions.user_id WHERE sessions.token = ? AND sessions.used_at > ?",
  )
    .bind(key, nowSec - SESSION_SEC)
    .first();
  if (!user) throw new Refused(401, "Sign in again");
  await env.DB.prepare("UPDATE sessions SET used_at = ? WHERE token = ?").bind(nowSec, key).run();
  return { user, key };
}

function hasValidServerKey(request, env) {
  const expected = String(env.SERVER_KEY || "");
  if (!expected) return false;
  const got = request.headers.get("X-Server-Key") || "";
  return constantTimeEqualStrings(got, expected);
}

function requireServerKey(request, env) {
  if (!hasValidServerKey(request, env)) {
    throw new Refused(403, "Forbidden");
  }
}

async function verifyTurnstile(token, ip, env) {
  const secret = String(env.TURNSTILE_SECRET || "");
  if (!secret || typeof token !== "string" || token.length < 10) return false;
  const form = new URLSearchParams();
  form.set("secret", secret);
  form.set("response", token);
  if (ip && !ip.includes("/")) form.set("remoteip", ip);
  try {
    const resp = await fetch("https://challenges.cloudflare.com/turnstile/v0/siteverify", {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: form.toString(),
    });
    if (!resp.ok) return false;
    const out = await resp.json();
    return out && out.success === true;
  } catch {
    return false;
  }
}

function clampStr(val, limit, fallback = "") {
  return typeof val === "string" ? val.slice(0, limit) : fallback;
}

function contentTypeForKey(key) {
  const lower = key.toLowerCase();
  if (lower.endsWith(".json")) return "application/json; charset=utf-8";
  if (lower.endsWith(".png")) return "image/png";
  if (lower.endsWith(".jpg") || lower.endsWith(".jpeg")) return "image/jpeg";
  if (lower.endsWith(".webp")) return "image/webp";
  if (lower.endsWith(".glb")) return "model/gltf-binary";
  if (lower.endsWith(".pck") || lower.endsWith(".zip")) return "application/octet-stream";
  if (lower.endsWith(".txt") || lower.endsWith(".md")) return "text/plain; charset=utf-8";
  return "application/octet-stream";
}

async function tryGetSessionUserId(request, env, nowSec) {
  const auth = request.headers.get("Authorization") || "";
  const sp = auth.indexOf(" ");
  if (sp <= 0) return null;
  const kind = auth.slice(0, sp).toLowerCase();
  const token = auth.slice(sp + 1).trim();
  if (kind !== "bearer" || !token) return null;
  const key = await sha256Hex(token);
  const row = await env.DB.prepare(
    "SELECT user_id FROM sessions WHERE token = ? AND used_at > ?",
  )
    .bind(key, nowSec - SESSION_SEC)
    .first();
  return row ? Number(row.user_id) : null;
}

// ---------- Handlers ----------

async function handleRegister(request, env, nowSec, corsOrigin) {
  const body = await readJsonObject(request, MAX_BODY);
  await checkRateLimit(env, RATE_AUTH, clientIpKey(request), nowSec);
  const hasOrigin = Boolean(request.headers.get("Origin"));
  const suppliedToken = typeof body.cf_turnstile_token === "string" ? body.cf_turnstile_token : "";
  if (hasOrigin || suppliedToken) {
    const rawIp = request.headers.get("CF-Connecting-IP") || "";
    const ok = await verifyTurnstile(suppliedToken, rawIp, env);
    if (!ok) throw new Refused(403, "Verification failed, please try again");
  }
  const { username, password } = body;
  if (typeof username !== "string" || typeof password !== "string") {
    throw new Refused(400, "Name and password needed");
  }
  if (!NAME_RE.test(username)) {
    throw new Refused(400, "Name: 3 to 18 letters, digits, - or _");
  }
  if (Array.from(password).length < MIN_PASSWORD) {
    throw new Refused(400, `Password: ${MIN_PASSWORD} characters or more`);
  }
  const salt = randomSalt();
  const hashHex = await pbkdf2Hex(password, salt);
  const saltHex = bytesToHex(salt);
  const existing = await env.DB.prepare("SELECT * FROM users WHERE username = ?").bind(username).first();
  if (existing) {
    if (existing.hash_algo === "migrated_reset") {
      await env.DB.prepare(
        "UPDATE users SET salt = ?, hash = ?, hash_algo = 'pbkdf2_sha256_100000' WHERE id = ?",
      )
        .bind(saltHex, hashHex, existing.id)
        .run();
      let data = {};
      try {
        data = JSON.parse(existing.data || "{}");
      } catch {
        data = {};
      }
      const isUnlockEnv = isUnlockAllUser(existing.username, env);
      if (isUnlockEnv) {
        data = applyUnlockAll(data);
      }
      const token = await openSession(env, existing.id, nowSec);
      const summary = extractProfileSummary(existing.username, data, isUnlockEnv);
      return jsonResponse(201, { ok: true, username: existing.username, token, data, summary }, { corsOrigin });
    }
    throw new Refused(409, "Name taken");
  }
  let inserted;
  try {
    inserted = await env.DB.prepare(
      "INSERT INTO users (username, salt, hash, hash_algo, data, updated_at, created_at) VALUES (?, ?, ?, 'pbkdf2_sha256_100000', '{}', 0, ?) RETURNING id",
    )
      .bind(username, saltHex, hashHex, nowSec)
      .first();
  } catch (err) {
    const msg = String(err && err.message ? err.message : err);
    if (msg.includes("UNIQUE") || msg.includes("constraint")) {
      throw new Refused(409, "Name taken");
    }
    throw err;
  }
  const token = await openSession(env, inserted.id, nowSec);
  return jsonResponse(201, { ok: true, username, token, data: {} }, { corsOrigin });
}

function syncSettingsPlayerName(data, username) {
  const settings = getSettingsObj(data);
  if (!settings || typeof username !== "string" || !username) return false;
  if (isGodotDict(settings)) {
    const target = `s:${username}`;
    const changed = godotDictGet(settings, "player_name") !== target;
    godotDictSet(settings, "player_name", target);
    return changed;
  }
  if (isPlainObject(settings)) {
    const changed = settings.player_name !== username;
    settings.player_name = username;
    return changed;
  }
  return false;
}

async function handleLogin(request, env, nowSec, corsOrigin) {
  const body = await readJsonObject(request, MAX_BODY);
  await checkRateLimit(env, RATE_AUTH, clientIpKey(request), nowSec);
  if (typeof body.cf_turnstile_token === "string" && body.cf_turnstile_token !== "") {
    const rawIp = request.headers.get("CF-Connecting-IP") || "";
    const okTs = await verifyTurnstile(body.cf_turnstile_token, rawIp, env);
    if (!okTs) throw new Refused(403, "Verification failed, please try again");
  }
  const { username, password } = body;
  if (typeof username !== "string" || typeof password !== "string") {
    throw new Refused(400, "Name and password needed");
  }
  const user = NAME_RE.test(username)
    ? await env.DB.prepare("SELECT * FROM users WHERE username = ?").bind(username).first()
    : null;
  if (user && user.hash_algo === "migrated_reset") {
    throw new Refused(
      401,
      "Account migrated: use Create account once with this username to set your password (stats kept)",
    );
  }
  // Burn identical PBKDF2 work on missing users so timing does not leak existence
  const saltBytes = user ? hexToBytes(user.salt) : new Uint8Array(16);
  const expected = user ? hexToBytes(user.hash) : new Uint8Array(32);
  const actual = hexToBytes(await pbkdf2Hex(password, saltBytes));
  const ok = user !== null && expected.byteLength === 32 && constantTimeEqualBytes(actual, expected);
  if (!ok) {
    throw new Refused(401, "Wrong name or password");
  }
  let data = {};
  try {
    data = JSON.parse(user.data || "{}");
  } catch {
    data = {};
  }
  const isUnlockEnv = isUnlockAllUser(user.username, env);
  if (isUnlockEnv) {
    data = applyUnlockAll(data);
  }
  syncSettingsPlayerName(data, user.username);
  const token = await openSession(env, user.id, nowSec);
  const summary = extractProfileSummary(user.username, data, isUnlockEnv);
  return jsonResponse(200, { ok: true, username: user.username, token, data, summary }, { corsOrigin });
}

async function loadRecentMatchRows(env, limit = 250) {
  const res = await env.DB.prepare(
    "SELECT id, played_at, mode, map_id, winner, duration_s, server_id, players_json FROM match_history ORDER BY played_at DESC, id DESC LIMIT ?",
  )
    .bind(limit)
    .all();
  return res.results || [];
}

function buildMatchIndex(matchRows) {
  const index = new Map();
  for (const r of matchRows || []) {
    let players = [];
    try {
      const parsed = JSON.parse(r.players_json || "[]");
      if (Array.isArray(parsed)) players = parsed;
    } catch {
      players = [];
    }
    const mode = String(r.mode || "").toLowerCase();
    const winner = String(r.winner || "");
    const winnerLower = winner.toLowerCase();
    const baseMatch = {
      id: Number(r.id),
      played_at: Number(r.played_at || 0),
      mode,
      map_id: r.map_id,
      map: MAP_DISPLAY[r.map_id] || r.map_id,
      winner,
      duration_s: Number(r.duration_s || 0),
      server_id: r.server_id || "",
      players,
    };
    const seen = new Set();
    for (const p of players) {
      if (!isPlainObject(p)) continue;
      const pname = String(p.name || "").trim();
      if (!pname) continue;
      const lower = pname.toLowerCase();
      if (seen.has(lower)) continue;
      seen.add(lower);
      const team = String(p.team || "");
      const won = mode === "snd"
        ? (team !== "" && winnerLower === team.toLowerCase())
        : (winnerLower !== "" && winnerLower === lower);
      const entry = {
        ...baseMatch,
        player_stats: {
          kills: Math.max(0, Number(p.kills || 0)),
          deaths: Math.max(0, Number(p.deaths || 0)),
          assists: Math.max(0, Number(p.assists || 0)),
          score: Math.max(0, Number(p.score || 0)),
          team,
          won,
        },
      };
      if (!index.has(lower)) index.set(lower, []);
      index.get(lower).push(entry);
    }
    if (winnerLower && !seen.has(winnerLower) && mode !== "snd") {
      const entry = {
        ...baseMatch,
        player_stats: { kills: 0, deaths: 0, assists: 0, score: 0, team: "", won: true },
      };
      if (!index.has(winnerLower)) index.set(winnerLower, []);
      index.get(winnerLower).push(entry);
    }
  }
  return index;
}

function reconcilePlayerStats(base, playerMatches, savedUpdatedAt) {
  const matchesList = Array.isArray(playerMatches) ? playerMatches : [];
  const savedAt = Number(savedUpdatedAt || 0);
  const winsByMode = base.wins_by_mode ? { ...base.wins_by_mode } : { snd: 0, ffa: 0, oitc: 0 };
  const matchesByMode = base.matches_by_mode ? { ...base.matches_by_mode } : { snd: 0, ffa: 0, oitc: 0 };

  let unsyncedKills = 0;
  let unsyncedDeaths = 0;
  let unsyncedAssists = 0;
  let unsyncedWins = 0;
  let unsyncedMatches = 0;

  let mhKills = 0;
  let mhDeaths = 0;
  let mhAssists = 0;

  for (const m of matchesList) {
    const ps = m.player_stats || { kills: 0, deaths: 0, assists: 0, won: false };
    const mk = Math.max(0, Number(ps.kills || 0));
    const md = Math.max(0, Number(ps.deaths || 0));
    const ma = Math.max(0, Number(ps.assists || 0));
    mhKills += mk;
    mhDeaths += md;
    mhAssists += ma;

    if (Number(m.played_at || 0) > savedAt + 15) {
      unsyncedKills += mk;
      unsyncedDeaths += md;
      unsyncedAssists += ma;
      unsyncedMatches += 1;
      const modeKey = String(m.mode || "").toLowerCase();
      if (modeKey in matchesByMode) matchesByMode[modeKey] += 1;
      if (ps.won) {
        unsyncedWins += 1;
        if (modeKey in winsByMode) winsByMode[modeKey] += 1;
      }
    }
  }

  const baseKills = Math.max(0, Number(base.kills || 0));
  const baseDeaths = Math.max(0, Number(base.deaths || 0));
  const baseAssists = Math.max(0, Number(base.assists || 0));
  const baseWins = Math.max(0, Number(base.wins || 0));
  const baseMatches = Math.max(0, Number(base.matches || 0));
  const baseKdaKills = Math.max(0, Number(base.kda_kills || 0));

  const totalKills = baseKills + unsyncedKills;
  const totalDeaths = Math.max(baseDeaths + unsyncedDeaths, mhDeaths);
  const totalAssists = Math.max(baseAssists + unsyncedAssists, mhAssists);
  const totalWins = baseWins + unsyncedWins;
  const totalMatches = baseMatches + unsyncedMatches;

  let kdaKills;
  if (baseKdaKills > 0) {
    kdaKills = Math.max(baseKdaKills + unsyncedKills, mhKills);
  } else if ((mhKills > 0 || mhDeaths > 0) && totalKills > mhKills + 25 && (baseDeaths + unsyncedDeaths) <= mhDeaths + 5) {
    // Pre-0.3.3 accounts accumulated kills before deaths/assists tracking existed
    kdaKills = mhKills;
  } else {
    kdaKills = Math.max(totalKills, mhKills);
  }

  const hasKda = totalDeaths > 0 || totalAssists > 0 || (mhKills > 0 && matchesList.length > 0);
  const kd = hasKda ? Math.round((kdaKills / Math.max(1, totalDeaths)) * 100) / 100 : null;
  const kda = hasKda ? Math.round(((kdaKills + totalAssists) / Math.max(1, totalDeaths)) * 100) / 100 : null;

  return {
    kills: totalKills,
    deaths: totalDeaths,
    assists: totalAssists,
    wins: totalWins,
    matches: totalMatches,
    wins_by_mode: winsByMode,
    matches_by_mode: matchesByMode,
    kda_kills: hasKda ? kdaKills : 0,
    kda_deaths: totalDeaths,
    kda_assists: totalAssists,
    kd,
    kda,
  };
}

async function getFriendStatus(env, viewerId, targetId) {
  if (viewerId === null || viewerId === undefined) return null;
  if (Number(viewerId) === Number(targetId)) return "self";
  const [f1, f2, reqOut, reqIn] = await Promise.all([
    env.DB.prepare("SELECT 1 AS ok FROM friends WHERE user_id = ? AND friend_id = ?").bind(viewerId, targetId).first(),
    env.DB.prepare("SELECT 1 AS ok FROM friends WHERE user_id = ? AND friend_id = ?").bind(targetId, viewerId).first(),
    env.DB.prepare("SELECT 1 AS ok FROM friend_requests WHERE from_user_id = ? AND to_user_id = ?").bind(viewerId, targetId).first(),
    env.DB.prepare("SELECT 1 AS ok FROM friend_requests WHERE from_user_id = ? AND to_user_id = ?").bind(targetId, viewerId).first(),
  ]);
  if (f1 && f2) return "friends";
  if (reqOut) return "outgoing";
  if (reqIn) return "incoming";
  return "none";
}

async function loadReconciledLeaderboard(env) {
  const [lbRes, matchRows] = await Promise.all([
    env.DB.prepare(
      `SELECT l.username, l.level, l.prestige, l.xp, l.kills, l.deaths, l.assists, l.headshots, l.wins, l.matches,
              l.longest_shot_m, l.best_chain, l.is_unlock_all, l.updated_at,
              COALESCE(NULLIF(l.clan_tag, ''), u.clan_tag, '') AS clan_tag
       FROM leaderboard l
       LEFT JOIN users u ON u.id = l.user_id
       LIMIT 200`,
    ).all(),
    loadRecentMatchRows(env, 250),
  ]);
  const matchIndex = buildMatchIndex(matchRows);
  return (lbRes.results || []).map((row) => {
    const rec = reconcilePlayerStats(
      {
        kills: Number(row.kills || 0),
        deaths: Number(row.deaths || 0),
        assists: Number(row.assists || 0),
        wins: Number(row.wins || 0),
        matches: Number(row.matches || 0),
      },
      matchIndex.get(String(row.username || "").toLowerCase()) || [],
      Number(row.updated_at || 0),
    );
    return {
      username: row.username,
      clan_tag: String(row.clan_tag || "").trim().toUpperCase(),
      level: Number(row.level || 1),
      prestige: Number(row.prestige || 0),
      xp: Number(row.xp || 0),
      kills: rec.kills,
      deaths: rec.deaths,
      assists: rec.assists,
      kda_kills: rec.kda_kills,
      kda_deaths: rec.kda_deaths,
      kda_assists: rec.kda_assists,
      kd: rec.kd,
      kda: rec.kda,
      headshots: Number(row.headshots || 0),
      wins: rec.wins,
      matches: rec.matches,
      longest_shot_m: Number(row.longest_shot_m || 0),
      best_chain: Number(row.best_chain || 0),
      is_unlock_all: Number(row.is_unlock_all || 0),
      updated_at: Number(row.updated_at || 0),
    };
  });
}

async function handleMe(request, env, nowSec, nowFloat, corsOrigin) {
  const { user } = await requireSession(request, env, nowSec);
  let data = {};
  try {
    data = JSON.parse(user.data || "{}");
  } catch {
    data = {};
  }
  const isUnlockEnv = isUnlockAllUser(user.username, env);
  if (isUnlockEnv) {
    data = applyUnlockAll(data);
  }
  syncSettingsPlayerName(data, user.username);
  const rawSummary = extractProfileSummary(user.username, data, isUnlockEnv);
  const cutoff = nowFloat - SERVER_TTL;
  const [matchRows, invRow, friendRes, sRes] = await Promise.all([
    loadRecentMatchRows(env, 250),
    env.DB.prepare("SELECT COUNT(*) AS n FROM friend_requests WHERE to_user_id = ?").bind(user.id).first(),
    env.DB.prepare(
      `SELECT u.username
       FROM friends f
       JOIN friends r ON r.user_id = f.friend_id AND r.friend_id = f.user_id
       JOIN users u ON u.id = f.friend_id
       WHERE f.user_id = ?`,
    ).bind(user.id).all(),
    env.DB.prepare("SELECT payload FROM servers WHERE seen_at > ?").bind(cutoff).all(),
  ]);
  const onlineNames = new Set();
  for (const r of sRes.results || []) {
    try {
      const entry = JSON.parse(r.payload);
      if (!isPlainObject(entry) || !Array.isArray(entry.player_names)) continue;
      for (const nm of entry.player_names) {
        if (typeof nm === "string" && nm.trim()) onlineNames.add(nm.trim().toLowerCase());
      }
    } catch {
      // skip malformed payload
    }
  }
  let onlineFriendsCount = 0;
  for (const fr of friendRes.results || []) {
    if (onlineNames.has(String(fr.username || "").toLowerCase())) onlineFriendsCount += 1;
  }

  const clanTag = String(user.clan_tag || "").trim().toUpperCase();
  const matchIndex = buildMatchIndex(matchRows);
  const reconciled = reconcilePlayerStats(
    rawSummary,
    matchIndex.get(String(user.username || "").toLowerCase()) || [],
    Number(user.updated_at || 0),
  );
  const summary = { ...rawSummary, ...reconciled, clan_tag: clanTag };
  return jsonResponse(
    200,
    {
      ok: true,
      username: user.username,
      clan_tag: clanTag,
      data,
      summary,
      online_friends_count: onlineFriendsCount,
      incoming_invites_count: Number(invRow ? invRow.n : 0),
      updated_at: Number(user.updated_at || 0),
    },
    { corsOrigin },
  );
}

async function handleClanTagChange(request, env, nowSec, corsOrigin) {
  const { user } = await requireSession(request, env, nowSec);
  const body = await readJsonObject(request, MAX_BODY);
  const tag = typeof body.tag === "string" ? body.tag.trim().toUpperCase() : "";
  if (tag !== "" && !CLAN_TAG_RE.test(tag)) {
    throw new Refused(400, "Squad tag: 2 to 4 letters or digits");
  }
  await env.DB.batch([
    env.DB.prepare("UPDATE users SET clan_tag = ? WHERE id = ?").bind(tag, user.id),
    env.DB.prepare("UPDATE leaderboard SET clan_tag = ? WHERE user_id = ?").bind(tag, user.id),
  ]);
  return jsonResponse(200, { ok: true, clan_tag: tag }, { corsOrigin });
}

async function handleUsernameCheck(request, url, env, nowSec) {
  const username = (url.searchParams.get("username") || "").trim();
  if (!NAME_RE.test(username)) {
    return jsonResponse(
      200,
      { ok: true, available: false, reason: "Name: 3 to 18 letters, digits, - or _" },
      { cors: true },
    );
  }
  const existing = await env.DB.prepare("SELECT id FROM users WHERE username = ?").bind(username).first();
  if (!existing) {
    return jsonResponse(200, { ok: true, available: true }, { cors: true });
  }
  const callerId = await tryGetSessionUserId(request, env, nowSec);
  if (callerId !== null && callerId === Number(existing.id)) {
    return jsonResponse(200, { ok: true, available: true }, { cors: true });
  }
  return jsonResponse(200, { ok: true, available: false, reason: "Name taken" }, { cors: true });
}

async function handleUsernameChange(request, env, nowSec, corsOrigin) {
  const { user } = await requireSession(request, env, nowSec);
  await checkRateLimit(env, RATE_RENAME, `u${user.id}`, nowSec);
  const body = await readJsonObject(request, MAX_BODY);
  const rawIp = request.headers.get("CF-Connecting-IP") || "";
  const suppliedToken = typeof body.cf_turnstile_token === "string" ? body.cf_turnstile_token : "";
  const okTs = await verifyTurnstile(suppliedToken, rawIp, env);
  if (!okTs) {
    throw new Refused(403, "Verification failed, please try again");
  }
  const newName = typeof body.username === "string" ? body.username.trim() : "";
  if (!NAME_RE.test(newName)) {
    throw new Refused(400, "Name: 3 to 18 letters, digits, - or _");
  }
  if (newName === user.username) {
    throw new Refused(400, "Already your username");
  }
  const conflict = await env.DB.prepare("SELECT id FROM users WHERE username = ? AND id != ?")
    .bind(newName, user.id)
    .first();
  if (conflict) {
    throw new Refused(409, "Name taken");
  }

  let data = {};
  try {
    data = JSON.parse(user.data || "{}");
  } catch {
    data = {};
  }
  const oldLower = String(user.username || "").toLowerCase();
  const settings = getSettingsObj(data);
  if (settings) {
    if (isGodotDict(settings)) {
      const curRaw = godotDictGet(settings, "player_name");
      const cur = typeof curRaw === "string" && curRaw.startsWith("s:") ? curRaw.slice(2) : "";
      if (!cur || cur.toLowerCase() === oldLower) {
        godotDictSet(settings, "player_name", `s:${newName}`);
      }
    } else if (isPlainObject(settings)) {
      const cur = typeof settings.player_name === "string" ? settings.player_name : "";
      if (!cur || cur.toLowerCase() === oldLower) {
        settings.player_name = newName;
      }
    }
  }
  const text = JSON.stringify(data);
  let updated;
  try {
    updated = await env.DB.prepare(
      "UPDATE users SET username = ?, data = ?, updated_at = max(?, updated_at + 1) WHERE id = ? RETURNING updated_at",
    )
      .bind(newName, text, nowSec, user.id)
      .first();
  } catch (err) {
    const msg = String(err && err.message ? err.message : err);
    if (msg.includes("UNIQUE") || msg.includes("constraint")) {
      throw new Refused(409, "Name taken");
    }
    throw err;
  }
  const updatedAt = Number(updated ? updated.updated_at : nowSec);
  await env.DB.prepare("UPDATE leaderboard SET username = ?, updated_at = ? WHERE user_id = ?")
    .bind(newName, updatedAt, user.id)
    .run();

  const isUnlockEnv = isUnlockAllUser(newName, env);
  if (isUnlockEnv) {
    data = applyUnlockAll(data);
  }
  const summary = extractProfileSummary(newName, data, isUnlockEnv);
  return jsonResponse(200, { ok: true, username: newName, updated_at: updatedAt, summary }, { corsOrigin });
}

async function handleSave(request, env, nowSec, corsOrigin) {
  // Enforce body size BEFORE session check or alongside to match server.py
  const body = await readJsonObject(request, MAX_BODY);
  const { user } = await requireSession(request, env, nowSec);
  let data = body.data;
  if (!isPlainObject(data)) {
    throw new Refused(400, "data has to be an object");
  }
  const isUnlockEnv = isUnlockAllUser(user.username, env);
  if (isUnlockEnv) {
    data = applyUnlockAll(data);
  }
  const nameFixed = syncSettingsPlayerName(data, user.username);
  const text = JSON.stringify(data);
  const updated = await env.DB.prepare(
    "UPDATE users SET data = ?, updated_at = max(?, updated_at + 1) WHERE id = ? RETURNING updated_at",
  )
    .bind(text, nowSec, user.id)
    .first();
  const updatedAt = Number(updated ? updated.updated_at : nowSec);

  const lb = extractLeaderboardStats(user.username, data, isUnlockEnv);
  const clanTag = String(user.clan_tag || "").trim().toUpperCase();
  await env.DB.prepare(
    `INSERT INTO leaderboard (user_id, username, level, prestige, xp, kills, deaths, assists, headshots, wins, matches, longest_shot_m, best_chain, is_unlock_all, updated_at, clan_tag)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
     ON CONFLICT(user_id) DO UPDATE SET
       username = excluded.username,
       level = excluded.level,
       prestige = excluded.prestige,
       xp = excluded.xp,
       kills = excluded.kills,
       deaths = excluded.deaths,
       assists = excluded.assists,
       headshots = excluded.headshots,
       wins = excluded.wins,
       matches = excluded.matches,
       longest_shot_m = excluded.longest_shot_m,
       best_chain = excluded.best_chain,
       is_unlock_all = excluded.is_unlock_all,
       updated_at = excluded.updated_at,
       clan_tag = excluded.clan_tag`,
  )
    .bind(
      user.id,
      lb.username,
      lb.level,
      lb.prestige,
      lb.xp,
      lb.kills,
      lb.deaths,
      lb.assists,
      lb.headshots,
      lb.wins,
      lb.matches,
      lb.longest_shot_m,
      lb.best_chain,
      lb.is_unlock_all,
      updatedAt,
      clanTag,
    )
    .run();

  const mutated = isUnlockEnv || nameFixed;
  // If the server rewrote player_name, return updatedAt - 1 so older clients pull the fix on next sync.
  return jsonResponse(
    200,
    { ok: true, updated_at: nameFixed ? Math.max(0, updatedAt - 1) : updatedAt, mutated, ...(mutated ? { data } : {}) },
    { corsOrigin },
  );
}

async function handleLogout(request, env, nowSec, corsOrigin) {
  const { key } = await requireSession(request, env, nowSec);
  await env.DB.prepare("DELETE FROM sessions WHERE token = ?").bind(key).run();
  return jsonResponse(200, { ok: true }, { corsOrigin });
}

async function handleListServers(env, nowFloat) {
  const cutoff = nowFloat - SERVER_TTL;
  const res = await env.DB.prepare("SELECT payload FROM servers WHERE seen_at > ?").bind(cutoff).all();
  const rows = [];
  for (const r of res.results || []) {
    try {
      const entry = JSON.parse(r.payload);
      if (isPlainObject(entry)) {
        // Keep live player_names internal to /api/friends presence
        const { player_names: _pn, ...pub } = entry;
        rows.push(pub);
      }
    } catch {
      // skip malformed entry
    }
  }
  rows.sort((a, b) => {
    const af = a.humans < a.max_players ? 0 : 1;
    const bf = b.humans < b.max_players ? 0 : 1;
    if (af !== bf) return af - bf;
    if (b.humans !== a.humans) return b.humans - a.humans;
    return String(a.name || "").toLowerCase().localeCompare(String(b.name || "").toLowerCase());
  });
  return jsonResponse(200, { ok: true, servers: rows }, { cors: true });
}

async function handleServerHeartbeat(request, env, nowFloat) {
  requireServerKey(request, env);
  const got = await readJsonObject(request, MAX_BODY);
  const sid = got.id;
  const addr = got.address;
  const port = got.port;
  const maxP = got.max_players === undefined ? 15 : got.max_players;
  const humans = got.humans === undefined ? 0 : got.humans;
  const bots = got.bots === undefined ? 0 : got.bots;
  if (typeof sid !== "string" || !SERVER_ID_RE.test(sid)) throw new Refused(400, "Bad server id");
  if (typeof addr !== "string" || addr.length < 1 || addr.length > 128) throw new Refused(400, "Bad address");
  if (!Number.isInteger(port) || port < 1 || port > 65535) throw new Refused(400, "Bad port");
  if (!Number.isInteger(maxP) || maxP < 1 || maxP > 64) throw new Refused(400, "Bad max_players");
  if (!Number.isInteger(humans) || humans < 0 || !Number.isInteger(bots) || bots < 0) {
    throw new Refused(400, "Bad player count");
  }

  const cutoff = nowFloat - SERVER_TTL;
  const exists = await env.DB.prepare("SELECT id FROM servers WHERE id = ?").bind(sid).first();
  if (!exists) {
    const cnt = await env.DB.prepare("SELECT COUNT(*) AS n FROM servers WHERE seen_at > ?").bind(cutoff).first();
    if (Number(cnt ? cnt.n : 0) >= MAX_SERVERS) {
      throw new Refused(429, "Directory full");
    }
  }

  const rawNames = Array.isArray(got.player_names) ? got.player_names.slice(0, 64) : [];
  const playerNames = [];
  for (const nm of rawNames) {
    if (typeof nm === "string") {
      const trimmed = nm.trim().slice(0, 24);
      if (trimmed) playerNames.push(trimmed);
    }
  }
  const entry = {
    id: sid,
    name: clampStr(got.name, 48, sid),
    region: clampStr(got.region, 16, "EU"),
    address: addr.trim(),
    port,
    mode: clampStr(got.mode, 24, "ffa"),
    map: clampStr(got.map, 32, "ribeira"),
    humans: Math.min(humans, maxP),
    bots: Math.min(bots, 64),
    max_players: maxP,
    status: clampStr(got.status, 24, "waiting"),
    version: clampStr(got.version, 24, ""),
    player_names: playerNames,
  };
  await env.DB.prepare(
    "INSERT INTO servers (id, payload, seen_at) VALUES (?, ?, ?) ON CONFLICT(id) DO UPDATE SET payload = excluded.payload, seen_at = excluded.seen_at",
  )
    .bind(sid, JSON.stringify(entry), nowFloat)
    .run();
  return jsonResponse(200, { ok: true });
}

async function handleServerUnregister(request, env) {
  requireServerKey(request, env);
  const got = await readJsonObject(request, MAX_BODY);
  if (typeof got.id === "string") {
    await env.DB.prepare("DELETE FROM servers WHERE id = ?").bind(got.id).run();
  }
  return jsonResponse(200, { ok: true });
}

async function handleLeaderboard(url, env) {
  const sortRaw = (url.searchParams.get("sort") || "kills").toLowerCase();
  const sort = ["kills", "kda", "xp", "wins", "longest_shot"].includes(sortRaw) ? sortRaw : "kills";
  const limitRaw = Number(url.searchParams.get("limit") || 25);
  const limit = Number.isFinite(limitRaw) ? Math.max(1, Math.min(100, Math.floor(limitRaw))) : 25;

  const allRows = await loadReconciledLeaderboard(env);
  let filtered;
  if (sort === "xp") {
    filtered = allRows.filter((e) => e.is_unlock_all === 0 && (e.xp > 0 || e.prestige > 0 || e.kills > 0));
    filtered.sort((a, b) => (b.prestige - a.prestige) || (b.xp - a.xp) || (b.kills - a.kills));
  } else if (sort === "kda") {
    filtered = allRows.filter((e) => e.kda !== null);
    filtered.sort((a, b) => (b.kda - a.kda) || (b.kda_kills - a.kda_kills) || (b.kills - a.kills));
  } else if (sort === "wins") {
    filtered = allRows.filter((e) => e.wins > 0);
    filtered.sort((a, b) => (b.wins - a.wins) || (b.kills - a.kills));
  } else if (sort === "longest_shot") {
    filtered = allRows.filter((e) => e.longest_shot_m > 0);
    filtered.sort((a, b) => (b.longest_shot_m - a.longest_shot_m) || (b.kills - a.kills));
  } else {
    filtered = allRows.filter((e) => e.kills > 0);
    filtered.sort((a, b) => (b.kills - a.kills) || (b.headshots - a.headshots) || (b.wins - a.wins));
  }

  const entries = filtered.slice(0, limit).map((e, idx) => ({
    rank: idx + 1,
    username: e.username,
    clan_tag: e.clan_tag || "",
    level: e.level,
    prestige: e.prestige,
    xp: e.xp,
    kills: e.kills,
    deaths: e.deaths,
    assists: e.assists,
    kda_kills: e.kda_kills,
    kda_deaths: e.kda_deaths,
    kda_assists: e.kda_assists,
    kd: e.kd,
    kda: e.kda,
    headshots: e.headshots,
    wins: e.wins,
    matches: e.matches,
    longest_shot_m: e.longest_shot_m,
    best_chain: e.best_chain,
    updated_at: e.updated_at,
  }));
  return jsonResponse(200, { ok: true, sort, entries }, { cors: true, cacheControl: "public, max-age=5" });
}

async function handleSquads(env) {
  const allRows = await loadReconciledLeaderboard(env);
  const groups = new Map();
  for (const row of allRows) {
    const tag = String(row.clan_tag || "").trim().toUpperCase();
    if (!tag) continue;
    if (!groups.has(tag)) {
      groups.set(tag, {
        tag,
        members: 0,
        kills: 0,
        wins: 0,
        matches: 0,
        kda_kills: 0,
        kda_deaths: 0,
        kda_assists: 0,
        roster: [],
      });
    }
    const g = groups.get(tag);
    g.members += 1;
    g.kills += Number(row.kills || 0);
    g.wins += Number(row.wins || 0);
    g.matches += Number(row.matches || 0);
    if (row.kda !== null && row.kda !== undefined) {
      g.kda_kills += Number(row.kda_kills || 0);
      g.kda_deaths += Number(row.kda_deaths || 0);
      g.kda_assists += Number(row.kda_assists || 0);
    }
    g.roster.push({ username: row.username, kills: Number(row.kills || 0) });
  }
  const squads = Array.from(groups.values()).map((g) => {
    g.roster.sort((a, b) => (b.kills - a.kills) || a.username.localeCompare(b.username));
    const hasKda = g.kda_deaths > 0 || g.kda_assists > 0 || g.kda_kills > 0;
    return {
      tag: g.tag,
      members: g.members,
      kills: g.kills,
      wins: g.wins,
      matches: g.matches,
      kda_kills: g.kda_kills,
      kda_deaths: g.kda_deaths,
      kda_assists: g.kda_assists,
      kda: hasKda ? Math.round(((g.kda_kills + g.kda_assists) / Math.max(1, g.kda_deaths)) * 100) / 100 : null,
      top_player: g.roster.length > 0 ? g.roster[0].username : "",
      member_names: g.roster.slice(0, 6).map((r) => r.username),
    };
  });
  squads.sort((a, b) => (b.kills - a.kills) || (b.wins - a.wins) || (b.members - a.members));
  return jsonResponse(200, { ok: true, squads }, { cors: true, cacheControl: "public, max-age=5" });
}

async function handleGetMatchById(rawId, env) {
  const idStr = String(rawId || "").trim();
  if (!/^\d+$/.test(idStr)) throw new Refused(400, "Bad match id");
  const idNum = Number(idStr);
  const [row, usersRes] = await Promise.all([
    env.DB.prepare(
      "SELECT id, played_at, mode, map_id, winner, duration_s, server_id, players_json FROM match_history WHERE id = ?",
    ).bind(idNum).first(),
    env.DB.prepare(
      `SELECT u.username, COALESCE(u.clan_tag, '') AS clan_tag,
              COALESCE(l.level, 1) AS level, COALESCE(l.prestige, 0) AS prestige
       FROM users u
       LEFT JOIN leaderboard l ON l.user_id = u.id`,
    ).all(),
  ]);
  if (!row) throw new Refused(404, "Match not found");

  const userMap = new Map();
  for (const u of usersRes.results || []) {
    userMap.set(String(u.username || "").toLowerCase(), {
      username: String(u.username || ""),
      clan_tag: String(u.clan_tag || "").trim().toUpperCase(),
      level: Number(u.level || 1),
      prestige: Number(u.prestige || 0),
    });
  }

  let parsedPlayers = [];
  try {
    const parsed = JSON.parse(row.players_json || "[]");
    if (Array.isArray(parsed)) parsedPlayers = parsed;
  } catch {
    parsedPlayers = [];
  }

  const players = parsedPlayers.filter((p) => isPlainObject(p) && String(p.name || "").trim() !== "").map((p) => {
    const name = String(p.name || "").trim();
    const kills = Math.max(0, Number(p.kills || 0));
    const deaths = Math.max(0, Number(p.deaths || 0));
    const assists = Math.max(0, Number(p.assists || 0));
    const score = Math.max(0, Number(p.score || 0));
    const team = String(p.team || "");
    const u = userMap.get(name.toLowerCase()) || null;
    return {
      name,
      kills,
      deaths,
      assists,
      score,
      team,
      kda: Math.round(((kills + assists) / Math.max(1, deaths)) * 100) / 100,
      registered: Boolean(u),
      username: u ? u.username : "",
      clan_tag: u ? u.clan_tag : "",
      level: u ? u.level : 0,
      prestige: u ? u.prestige : 0,
    };
  });

  players.sort((a, b) => (b.kills - a.kills) || (b.assists - a.assists) || (a.deaths - b.deaths) || (b.score - a.score));
  const mode = String(row.mode || "").toLowerCase();
  const winnerLower = String(row.winner || "").toLowerCase();
  let mvp = null;
  if (mode === "snd" && winnerLower) {
    mvp = players.find((p) => String(p.team || "").toLowerCase() === winnerLower) || null;
  }
  if (!mvp && players.length > 0) mvp = players[0];

  return jsonResponse(
    200,
    {
      ok: true,
      match: {
        id: Number(row.id),
        played_at: Number(row.played_at || 0),
        mode,
        map_id: row.map_id,
        map: MAP_DISPLAY[row.map_id] || row.map_id,
        winner: String(row.winner || ""),
        duration_s: Number(row.duration_s || 0),
        server_id: String(row.server_id || ""),
        mvp,
        players,
      },
    },
    { cors: true, cacheControl: "public, max-age=60" },
  );
}

async function fetchPublicProfile(rawName, env, viewerId = null) {
  let name;
  try {
    name = decodeURIComponent(rawName).trim();
  } catch {
    return null;
  }
  if (!NAME_RE.test(name)) return null;
  const user = await env.DB.prepare("SELECT id, username, clan_tag, data, created_at, updated_at FROM users WHERE username = ?")
    .bind(name)
    .first();
  if (!user) return null;

  let data = {};
  try {
    data = JSON.parse(user.data || "{}");
  } catch {
    data = {};
  }
  const isUnlockEnv = isUnlockAllUser(user.username, env);
  if (isUnlockEnv) {
    data = applyUnlockAll(data);
  }
  const clanTag = String(user.clan_tag || "").trim().toUpperCase();
  const rawSummary = extractProfileSummary(user.username, data, isUnlockEnv);
  const [lbAll, matchRows, friendStatus] = await Promise.all([
    loadReconciledLeaderboard(env),
    loadRecentMatchRows(env, 250),
    viewerId !== null ? getFriendStatus(env, viewerId, Number(user.id)) : Promise.resolve(null),
  ]);
  const matchIndex = buildMatchIndex(matchRows);
  const targetLower = user.username.toLowerCase();
  const userMatches = matchIndex.get(targetLower) || [];
  const reconciled = reconcilePlayerStats(rawSummary, userMatches, Number(user.updated_at || 0));
  const summary = { ...rawSummary, ...reconciled, clan_tag: clanTag };

  let rankKills = null;
  let rankXp = null;
  const byKills = lbAll.filter((e) => e.kills > 0).sort((a, b) => (b.kills - a.kills) || (b.headshots - a.headshots) || (b.wins - a.wins));
  const kIdx = byKills.findIndex((e) => String(e.username || "").toLowerCase() === targetLower);
  if (kIdx >= 0) rankKills = kIdx + 1;

  const byXp = lbAll.filter((e) => e.is_unlock_all === 0 && (e.xp > 0 || e.prestige > 0 || e.kills > 0))
    .sort((a, b) => (b.prestige - a.prestige) || (b.xp - a.xp) || (b.kills - a.kills));
  const xIdx = byXp.findIndex((e) => String(e.username || "").toLowerCase() === targetLower);
  if (xIdx >= 0) rankXp = xIdx + 1;

  const out = {
    ok: true,
    username: user.username,
    clan_tag: clanTag,
    created_at: Number(user.created_at || 0),
    updated_at: Number(user.updated_at || 0),
    rank_kills: rankKills,
    rank_xp: rankXp,
    summary,
    recent_matches: userMatches.slice(0, 10),
  };
  if (friendStatus !== null) out.friend_status = friendStatus;
  return out;
}

async function handlePublicProfile(request, rawName, env, nowSec) {
  const viewerId = await tryGetSessionUserId(request, env, nowSec);
  const profile = await fetchPublicProfile(rawName, env, viewerId);
  if (!profile) throw new Refused(404, "Player not found");
  if (viewerId !== null) {
    return jsonResponse(200, profile, {
      cors: true,
      cacheControl: "no-store",
      extraHeaders: { Vary: "Authorization, Origin" },
    });
  }
  return jsonResponse(200, profile, {
    cors: true,
    cacheControl: "public, max-age=5",
    extraHeaders: { Vary: "Authorization" },
  });
}

async function handleProfileCard(rawFile, env) {
  const stripped = rawFile.toLowerCase().endsWith(".png") ? rawFile.slice(0, -4) : rawFile;
  const profile = await fetchPublicProfile(stripped, env);
  if (!profile) throw new Refused(404, "Player not found");
  const png = await renderProfileCardPng(profile);
  return new Response(png, {
    status: 200,
    headers: {
      "Content-Type": "image/png",
      "Cache-Control": "public, max-age=300",
      "Access-Control-Allow-Origin": "*",
    },
  });
}

async function handleListFriends(request, env, nowSec, nowFloat, corsOrigin) {
  const { user } = await requireSession(request, env, nowSec);
  const cutoff = nowFloat - SERVER_TTL;
  const [fRes, inRes, outRes, sRes, matchRows] = await Promise.all([
    env.DB.prepare(
      `SELECT u.id, u.username, COALESCE(u.clan_tag, '') AS clan_tag, COALESCE(l.level, 1) AS level, COALESCE(l.prestige, 0) AS prestige,
              COALESCE(l.kills, 0) AS kills, COALESCE(l.deaths, 0) AS deaths, COALESCE(l.assists, 0) AS assists,
              COALESCE(l.wins, 0) AS wins, COALESCE(l.matches, 0) AS matches, COALESCE(l.updated_at, 0) AS updated_at
       FROM friends f
       JOIN friends r ON r.user_id = f.friend_id AND r.friend_id = f.user_id
       JOIN users u ON u.id = f.friend_id
       LEFT JOIN leaderboard l ON l.user_id = u.id
       WHERE f.user_id = ?
       ORDER BY u.username COLLATE NOCASE ASC`,
    )
      .bind(user.id)
      .all(),
    env.DB.prepare(
      `SELECT u.id, u.username, COALESCE(u.clan_tag, '') AS clan_tag, COALESCE(l.level, 1) AS level, COALESCE(l.prestige, 0) AS prestige, fr.created_at
       FROM friend_requests fr
       JOIN users u ON u.id = fr.from_user_id
       LEFT JOIN leaderboard l ON l.user_id = u.id
       WHERE fr.to_user_id = ?
       ORDER BY fr.created_at DESC`,
    )
      .bind(user.id)
      .all(),
    env.DB.prepare(
      `SELECT u.id, u.username, COALESCE(u.clan_tag, '') AS clan_tag, COALESCE(l.level, 1) AS level, COALESCE(l.prestige, 0) AS prestige, fr.created_at
       FROM friend_requests fr
       JOIN users u ON u.id = fr.to_user_id
       LEFT JOIN leaderboard l ON l.user_id = u.id
       WHERE fr.from_user_id = ?
       ORDER BY fr.created_at DESC`,
    )
      .bind(user.id)
      .all(),
    env.DB.prepare("SELECT payload FROM servers WHERE seen_at > ?").bind(cutoff).all(),
    loadRecentMatchRows(env, 250),
  ]);

  const matchIndex = buildMatchIndex(matchRows);
  const presence = new Map();
  for (const r of sRes.results || []) {
    try {
      const entry = JSON.parse(r.payload);
      if (!isPlainObject(entry) || !Array.isArray(entry.player_names)) continue;
      for (const nm of entry.player_names) {
        if (typeof nm !== "string" || !nm.trim()) continue;
        presence.set(nm.trim().toLowerCase(), {
          room_id: entry.id || "",
          room_name: entry.name || entry.id || "",
          address: entry.address || "",
          port: Number(entry.port || 7777),
          mode: String(entry.mode || "").toUpperCase(),
          map: MAP_DISPLAY[entry.map] || entry.map || "",
          status: entry.status || "waiting",
        });
      }
    } catch {
      // skip malformed payload
    }
  }

  const friends = (fRes.results || []).map((row) => {
    const uname = String(row.username || "");
    const lower = uname.toLowerCase();
    const p = presence.get(lower) || null;
    const rec = reconcilePlayerStats(
      {
        kills: Number(row.kills || 0),
        deaths: Number(row.deaths || 0),
        assists: Number(row.assists || 0),
        wins: Number(row.wins || 0),
        matches: Number(row.matches || 0),
      },
      matchIndex.get(lower) || [],
      Number(row.updated_at || 0),
    );
    return {
      username: uname,
      clan_tag: String(row.clan_tag || "").trim().toUpperCase(),
      level: Number(row.level || 1),
      prestige: Number(row.prestige || 0),
      kills: rec.kills,
      kd: rec.kd,
      kda: rec.kda,
      online: Boolean(p),
      room_id: p ? p.room_id : "",
      room_name: p ? p.room_name : "",
      address: p ? p.address : "",
      port: p ? p.port : 0,
      mode: p ? p.mode : "",
      map: p ? p.map : "",
      status: p ? p.status : "",
    };
  });
  friends.sort((a, b) => (Number(b.online) - Number(a.online)) || a.username.toLowerCase().localeCompare(b.username.toLowerCase()));

  const incoming = (inRes.results || []).map((row) => ({
    username: String(row.username || ""),
    clan_tag: String(row.clan_tag || "").trim().toUpperCase(),
    level: Number(row.level || 1),
    prestige: Number(row.prestige || 0),
    online: presence.has(String(row.username || "").toLowerCase()),
    created_at: Number(row.created_at || 0),
  }));
  const outgoing = (outRes.results || []).map((row) => ({
    username: String(row.username || ""),
    clan_tag: String(row.clan_tag || "").trim().toUpperCase(),
    level: Number(row.level || 1),
    prestige: Number(row.prestige || 0),
    online: presence.has(String(row.username || "").toLowerCase()),
    created_at: Number(row.created_at || 0),
  }));
  return jsonResponse(200, { ok: true, friends, incoming, outgoing }, { corsOrigin });
}

async function handleInviteFriend(request, env, nowSec, corsOrigin) {
  const { user } = await requireSession(request, env, nowSec);
  const body = await readJsonObject(request, MAX_BODY);
  const targetName = typeof body.username === "string" ? body.username.trim() : "";
  if (!NAME_RE.test(targetName)) {
    throw new Refused(400, "Name: 3 to 18 letters, digits, - or _");
  }
  const target = await env.DB.prepare("SELECT id, username FROM users WHERE username = ?").bind(targetName).first();
  if (!target) throw new Refused(404, "Player not found");
  if (Number(target.id) === Number(user.id)) throw new Refused(400, "Cannot add yourself");

  const status = await getFriendStatus(env, Number(user.id), Number(target.id));
  if (status === "friends") {
    return jsonResponse(200, { ok: true, status: "friends", username: target.username }, { corsOrigin });
  }
  const cnt = await env.DB.prepare(
    "SELECT COUNT(*) AS n FROM friends f JOIN friends r ON r.user_id = f.friend_id AND r.friend_id = f.user_id WHERE f.user_id = ?",
  )
    .bind(user.id)
    .first();
  if (Number(cnt ? cnt.n : 0) >= 100) throw new Refused(400, "Friends list full");

  if (status === "incoming") {
    const tCnt = await env.DB.prepare(
      "SELECT COUNT(*) AS n FROM friends f JOIN friends r ON r.user_id = f.friend_id AND r.friend_id = f.user_id WHERE f.user_id = ?",
    )
      .bind(target.id)
      .first();
    if (Number(tCnt ? tCnt.n : 0) >= 100) throw new Refused(400, "Target friends list full");
    await env.DB.batch([
      env.DB.prepare("DELETE FROM friend_requests WHERE (from_user_id = ? AND to_user_id = ?) OR (from_user_id = ? AND to_user_id = ?)")
        .bind(user.id, target.id, target.id, user.id),
      env.DB.prepare("INSERT OR IGNORE INTO friends (user_id, friend_id, created_at) VALUES (?, ?, ?)").bind(user.id, target.id, nowSec),
      env.DB.prepare("INSERT OR IGNORE INTO friends (user_id, friend_id, created_at) VALUES (?, ?, ?)").bind(target.id, user.id, nowSec),
    ]);
    return jsonResponse(200, { ok: true, status: "accepted", username: target.username }, { corsOrigin });
  }

  await env.DB.prepare("INSERT OR IGNORE INTO friend_requests (from_user_id, to_user_id, created_at) VALUES (?, ?, ?)")
    .bind(user.id, target.id, nowSec)
    .run();
  return jsonResponse(201, { ok: true, status: "invited", username: target.username }, { corsOrigin });
}

async function handleAcceptFriend(request, env, nowSec, corsOrigin) {
  const { user } = await requireSession(request, env, nowSec);
  const body = await readJsonObject(request, MAX_BODY);
  const targetName = typeof body.username === "string" ? body.username.trim() : "";
  if (!NAME_RE.test(targetName)) {
    throw new Refused(400, "Name: 3 to 18 letters, digits, - or _");
  }
  const target = await env.DB.prepare("SELECT id, username FROM users WHERE username = ?").bind(targetName).first();
  if (!target) throw new Refused(404, "Player not found");
  const pending = await env.DB.prepare(
    "SELECT 1 AS ok FROM friend_requests WHERE from_user_id = ? AND to_user_id = ?",
  )
    .bind(target.id, user.id)
    .first();
  if (!pending) throw new Refused(404, "No pending invite");
  const [uCnt, tCnt] = await Promise.all([
    env.DB.prepare("SELECT COUNT(*) AS n FROM friends f JOIN friends r ON r.user_id = f.friend_id AND r.friend_id = f.user_id WHERE f.user_id = ?")
      .bind(user.id)
      .first(),
    env.DB.prepare("SELECT COUNT(*) AS n FROM friends f JOIN friends r ON r.user_id = f.friend_id AND r.friend_id = f.user_id WHERE f.user_id = ?")
      .bind(target.id)
      .first(),
  ]);
  if (Number(uCnt ? uCnt.n : 0) >= 100 || Number(tCnt ? tCnt.n : 0) >= 100) {
    throw new Refused(400, "Friends list full");
  }
  await env.DB.batch([
    env.DB.prepare("DELETE FROM friend_requests WHERE (from_user_id = ? AND to_user_id = ?) OR (from_user_id = ? AND to_user_id = ?)")
      .bind(user.id, target.id, target.id, user.id),
    env.DB.prepare("INSERT OR IGNORE INTO friends (user_id, friend_id, created_at) VALUES (?, ?, ?)").bind(user.id, target.id, nowSec),
    env.DB.prepare("INSERT OR IGNORE INTO friends (user_id, friend_id, created_at) VALUES (?, ?, ?)").bind(target.id, user.id, nowSec),
  ]);
  return jsonResponse(200, { ok: true, status: "friends", username: target.username }, { corsOrigin });
}

async function handleDeclineFriend(request, env, nowSec, corsOrigin) {
  const { user } = await requireSession(request, env, nowSec);
  const body = await readJsonObject(request, MAX_BODY);
  const targetName = typeof body.username === "string" ? body.username.trim() : "";
  if (!NAME_RE.test(targetName)) {
    throw new Refused(400, "Name: 3 to 18 letters, digits, - or _");
  }
  const target = await env.DB.prepare("SELECT id FROM users WHERE username = ?").bind(targetName).first();
  if (target) {
    await env.DB.prepare(
      "DELETE FROM friend_requests WHERE (from_user_id = ? AND to_user_id = ?) OR (from_user_id = ? AND to_user_id = ?)",
    )
      .bind(target.id, user.id, user.id, target.id)
      .run();
  }
  return jsonResponse(200, { ok: true }, { corsOrigin });
}

async function handleRemoveFriendByName(rawName, user, env, corsOrigin) {
  let name;
  try {
    name = decodeURIComponent(rawName).trim();
  } catch {
    throw new Refused(400, "Bad username");
  }
  const target = await env.DB.prepare("SELECT id FROM users WHERE username = ?").bind(name).first();
  if (target) {
    await env.DB.batch([
      env.DB.prepare("DELETE FROM friends WHERE (user_id = ? AND friend_id = ?) OR (user_id = ? AND friend_id = ?)")
        .bind(user.id, target.id, target.id, user.id),
      env.DB.prepare("DELETE FROM friend_requests WHERE (from_user_id = ? AND to_user_id = ?) OR (from_user_id = ? AND to_user_id = ?)")
        .bind(user.id, target.id, target.id, user.id),
    ]);
  }
  return jsonResponse(200, { ok: true }, { corsOrigin });
}

async function handlePostMatch(request, env, nowSec) {
  const byServer = hasValidServerKey(request, env);
  if (!byServer) {
    await checkRateLimit(env, RATE_MATCH, clientIpKey(request), nowSec);
    await requireSession(request, env, nowSec);
  }
  const body = await readJsonObject(request, MAX_BODY);
  const mode = typeof body.mode === "string" ? body.mode.toLowerCase() : "";
  const mapId = typeof body.map_id === "string" ? body.map_id.toLowerCase() : "";
  if (!VALID_MODES.has(mode)) throw new Refused(400, "Bad mode");
  if (!VALID_MAPS.has(mapId)) throw new Refused(400, "Bad map_id");
  const winner = clampStr(body.winner, 32, "");
  const durationS = Number.isInteger(body.duration_s) ? Math.max(0, Math.min(7200, body.duration_s)) : 0;
  const serverId = clampStr(body.server_id, 48, "");
  const playersIn = Array.isArray(body.players) ? body.players.slice(0, 20) : [];
  const players = [];
  for (const p of playersIn) {
    if (!isPlainObject(p)) continue;
    const name = clampStr(p.name, 24, "").trim();
    if (!name) continue;
    players.push({
      name,
      kills: Number.isInteger(p.kills) ? Math.max(0, Math.min(999, p.kills)) : 0,
      deaths: Number.isInteger(p.deaths) ? Math.max(0, Math.min(999, p.deaths)) : 0,
      assists: Number.isInteger(p.assists) ? Math.max(0, Math.min(999, p.assists)) : 0,
      score: Number.isInteger(p.score) ? Math.max(0, Math.min(999999, p.score)) : 0,
      team: clampStr(p.team, 16, ""),
    });
  }
  const row = await env.DB.prepare(
    "INSERT INTO match_history (played_at, mode, map_id, winner, duration_s, server_id, players_json) VALUES (?, ?, ?, ?, ?, ?, ?) RETURNING id",
  )
    .bind(nowSec, mode, mapId, winner, durationS, serverId, JSON.stringify(players))
    .first();
  return jsonResponse(201, { ok: true, id: Number(row ? row.id : 0) }, { cors: true });
}

async function handleGetMatches(url, env) {
  const limitRaw = Number(url.searchParams.get("limit") || 20);
  const limit = Number.isFinite(limitRaw) ? Math.max(1, Math.min(100, Math.floor(limitRaw))) : 20;
  const usernameFilter = (url.searchParams.get("username") || "").trim().toLowerCase();

  // Pull extra rows when filtering by player name so results fill nicely
  const fetchLimit = usernameFilter ? Math.min(200, limit * 5) : limit;
  const res = await env.DB.prepare(
    "SELECT id, played_at, mode, map_id, winner, duration_s, server_id, players_json FROM match_history ORDER BY played_at DESC, id DESC LIMIT ?",
  )
    .bind(fetchLimit)
    .all();

  const matches = [];
  for (const r of res.results || []) {
    let players = [];
    try {
      const parsed = JSON.parse(r.players_json || "[]");
      if (Array.isArray(parsed)) players = parsed;
    } catch {
      players = [];
    }
    if (usernameFilter) {
      const found = players.some((p) => String(p.name || "").toLowerCase() === usernameFilter)
        || String(r.winner || "").toLowerCase() === usernameFilter;
      if (!found) continue;
    }
    matches.push({
      id: Number(r.id),
      played_at: Number(r.played_at),
      mode: r.mode,
      map_id: r.map_id,
      map: MAP_DISPLAY[r.map_id] || r.map_id,
      winner: r.winner,
      duration_s: Number(r.duration_s),
      server_id: r.server_id,
      players,
    });
    if (matches.length >= limit) break;
  }
  return jsonResponse(200, { ok: true, matches }, { cors: true, cacheControl: "public, max-age=5" });
}

async function handleCrash(request, env, nowSec) {
  const ipKey = clientIpKey(request);
  await checkRateLimit(env, RATE_CRASH, ipKey, nowSec);
  const body = await readJsonObject(request, MAX_CRASH_BODY);
  const sourceRaw = typeof body.source === "string" ? body.source.toLowerCase() : "game";
  const source = sourceRaw === "web" ? "web" : "game";
  const hasOrigin = Boolean(request.headers.get("Origin"));
  const suppliedToken = typeof body.cf_turnstile_token === "string" ? body.cf_turnstile_token : "";

  if (source === "web" || hasOrigin || suppliedToken) {
    const rawIp = request.headers.get("CF-Connecting-IP") || "";
    const ok = await verifyTurnstile(suppliedToken, rawIp, env);
    if (!ok) {
      throw new Refused(403, "Verification failed, please try again");
    }
  }

  const error = typeof body.error === "string" ? body.error.trim().slice(0, 500) : "";
  if (!error) throw new Refused(400, "Error description required");
  const version = clampStr(body.version, 32, "");
  const platform = clampStr(body.platform, 64, "");
  const gpu = clampStr(body.gpu, 128, "");
  const username = clampStr(body.username, 32, "");
  const trace = clampStr(body.trace, 16000, "");
  let extra = "{}";
  if (isPlainObject(body.extra)) {
    const serialized = JSON.stringify(body.extra);
    if (serialized.length <= 4000) extra = serialized;
  }

  const row = await env.DB.prepare(
    "INSERT INTO crash_reports (created_at, source, version, platform, gpu, username, error, trace, extra) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?) RETURNING id",
  )
    .bind(nowSec, source, version, platform, gpu, username, error, trace, extra)
    .first();
  return jsonResponse(201, { ok: true, id: Number(row ? row.id : 0) }, { cors: true });
}

async function handleCommunityManifest(env) {
  const fallback = { ok: true, schema: 1, updated_at: "", packs: [], maps: [] };
  const obj = await env.COMMUNITY_BUCKET.get("manifest.json");
  if (!obj) {
    return jsonResponse(200, fallback, { cors: true, cacheControl: "public, max-age=60" });
  }
  try {
    const parsed = JSON.parse(await obj.text());
    if (!isPlainObject(parsed)) {
      return jsonResponse(200, fallback, { cors: true, cacheControl: "public, max-age=60" });
    }
    return jsonResponse(
      200,
      {
        ok: true,
        schema: Number(parsed.schema || 1),
        updated_at: clampStr(parsed.updated_at, 64, ""),
        packs: Array.isArray(parsed.packs) ? parsed.packs : [],
        maps: Array.isArray(parsed.maps) ? parsed.maps : [],
      },
      { cors: true, cacheControl: "public, max-age=60" },
    );
  } catch {
    return jsonResponse(200, fallback, { cors: true, cacheControl: "public, max-age=60" });
  }
}

function sanitizeCommunityKey(rawPath) {
  let key;
  try {
    key = decodeURIComponent(rawPath);
  } catch {
    return null;
  }
  if (!key || key.startsWith("/") || key.includes("\\") || key.includes("..")) return null;
  if (/[\x00-\x1f\x7f]/.test(key)) return null;
  if (key.includes("//")) return null;
  return key;
}

async function handleCommunityAsset(pathname, env) {
  const key = sanitizeCommunityKey(pathname.slice("/community/".length));
  if (!key) throw new Refused(400, "Bad asset path");
  const obj = await env.COMMUNITY_BUCKET.get(key);
  if (!obj) throw new Refused(404, "Not found");
  const headers = new Headers();
  obj.writeHttpMetadata(headers);
  if (!headers.get("Content-Type")) {
    headers.set("Content-Type", contentTypeForKey(key));
  }
  if (obj.httpEtag) headers.set("ETag", obj.httpEtag);
  headers.set("Cache-Control", "public, max-age=3600");
  headers.set("Access-Control-Allow-Origin", "*");
  return new Response(obj.body, { status: 200, headers });
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const path = url.pathname;
    const method = request.method.toUpperCase();
    const nowFloat = Date.now() / 1000;
    const nowSec = Math.floor(nowFloat);

    const isPublic = path === "/api/servers"
      || path === "/api/health"
      || path === "/api/leaderboard"
      || path === "/api/squads"
      || path === "/api/matches"
      || path.startsWith("/api/match/")
      || path === "/api/crash"
      || path === "/api/community/manifest"
      || path === "/api/username/check"
      || path.startsWith("/api/profile/")
      || path.startsWith("/api/card/")
      || path.startsWith("/community/");
    const corsOrigin = corsOriginFor(request, isPublic);

    if (method === "OPTIONS") {
      const headers = new Headers({
        "Access-Control-Allow-Methods": "GET, POST, PUT, DELETE, OPTIONS",
        "Access-Control-Allow-Headers": "Content-Type, Authorization, X-Server-Key",
        "Access-Control-Max-Age": "86400",
      });
      if (corsOrigin) {
        headers.set("Access-Control-Allow-Origin", corsOrigin);
        if (corsOrigin !== "*") headers.set("Vary", "Origin");
      }
      return new Response(null, { status: 204, headers });
    }

    try {
      if (method === "GET" && path === "/") {
        return Response.redirect("https://wingshot.online", 302);
      }
      if (method === "GET" && path === "/api/health") {
        return jsonResponse(200, { ok: true }, { cors: true });
      }
      if (method === "POST" && path === "/api/register") {
        return await handleRegister(request, env, nowSec, corsOrigin);
      }
      if (method === "POST" && path === "/api/login") {
        return await handleLogin(request, env, nowSec, corsOrigin);
      }
      if (method === "GET" && path === "/api/me") {
        return await handleMe(request, env, nowSec, nowFloat, corsOrigin);
      }
      if (method === "POST" && path === "/api/clan") {
        return await handleClanTagChange(request, env, nowSec, corsOrigin);
      }
      if (method === "PUT" && path === "/api/save") {
        return await handleSave(request, env, nowSec, corsOrigin);
      }
      if (method === "POST" && path === "/api/logout") {
        return await handleLogout(request, env, nowSec, corsOrigin);
      }
      if (method === "GET" && path === "/api/username/check") {
        return await handleUsernameCheck(request, url, env, nowSec);
      }
      if (method === "POST" && path === "/api/username") {
        return await handleUsernameChange(request, env, nowSec, corsOrigin);
      }
      if (method === "GET" && path === "/api/servers") {
        return await handleListServers(env, nowFloat);
      }
      if (method === "POST" && path === "/api/servers/heartbeat") {
        return await handleServerHeartbeat(request, env, nowFloat);
      }
      if (method === "POST" && path === "/api/servers/unregister") {
        return await handleServerUnregister(request, env);
      }
      if (method === "GET" && path === "/api/leaderboard") {
        return await handleLeaderboard(url, env);
      }
      if (method === "GET" && path === "/api/squads") {
        return await handleSquads(env);
      }
      if (method === "GET" && path.startsWith("/api/match/")) {
        return await handleGetMatchById(path.slice("/api/match/".length), env);
      }
      if (method === "GET" && path.startsWith("/api/profile/")) {
        return await handlePublicProfile(request, path.slice("/api/profile/".length), env, nowSec);
      }
      if (method === "GET" && path.startsWith("/api/card/")) {
        return await handleProfileCard(path.slice("/api/card/".length), env);
      }
      if (method === "GET" && path === "/api/friends") {
        return await handleListFriends(request, env, nowSec, nowFloat, corsOrigin);
      }
      if (method === "POST" && (path === "/api/friends" || path === "/api/friends/invite")) {
        return await handleInviteFriend(request, env, nowSec, corsOrigin);
      }
      if (method === "POST" && path === "/api/friends/accept") {
        return await handleAcceptFriend(request, env, nowSec, corsOrigin);
      }
      if (method === "POST" && path === "/api/friends/decline") {
        return await handleDeclineFriend(request, env, nowSec, corsOrigin);
      }
      if (method === "POST" && path === "/api/friends/remove") {
        const { user } = await requireSession(request, env, nowSec);
        const body = await readJsonObject(request, MAX_BODY);
        return await handleRemoveFriendByName(typeof body.username === "string" ? body.username : "", user, env, corsOrigin);
      }
      if (method === "DELETE" && path.startsWith("/api/friends/")) {
        const { user } = await requireSession(request, env, nowSec);
        return await handleRemoveFriendByName(path.slice("/api/friends/".length), user, env, corsOrigin);
      }
      if (method === "POST" && path === "/api/matches") {
        return await handlePostMatch(request, env, nowSec);
      }
      if (method === "GET" && path === "/api/matches") {
        return await handleGetMatches(url, env);
      }
      if (method === "POST" && path === "/api/crash") {
        return await handleCrash(request, env, nowSec);
      }
      if (method === "GET" && path === "/api/community/manifest") {
        return await handleCommunityManifest(env);
      }
      if (method === "GET" && path.startsWith("/community/")) {
        return await handleCommunityAsset(path, env);
      }
      throw new Refused(404, "No such call");
    } catch (err) {
      if (err instanceof Refused) {
        return jsonResponse(err.status, { ok: false, error: err.error }, { corsOrigin, extraHeaders: err.extraHeaders });
      }
      console.error("wingshot-api error:", err);
      return jsonResponse(500, { ok: false, error: "Server error" }, { corsOrigin });
    }
  },
};
