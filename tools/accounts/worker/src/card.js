/**
 * Pure-JS 1200x630 indexed-color (PNG Color Type 3) OpenGraph player card renderer.
 * Zero external dependencies, zero WASM; uses native CompressionStream('deflate')
 * so Cloudflare Workers CPU stays fast on the Free plan.
 */

const W = 1200;
const H = 630;

// 16-entry RGB palette aligned with wingshot.online
const PALETTE = [
  [10, 11, 13],    // 0 obsidian bg (#0a0b0d)
  [19, 23, 29],    // 1 subtle grid (#13171d)
  [20, 24, 31],    // 2 card bg (#14181f)
  [42, 48, 58],    // 3 hairline border (#2a303a)
  [255, 174, 46],  // 4 amber (#ffae2e)
  [255, 210, 117], // 5 amber bright (#ffd275)
  [242, 239, 231], // 6 ivory (#f2efe7)
  [156, 153, 144], // 7 muted (#9c9990)
  [56, 182, 201],  // 8 cyan (#38b6c9)
  [20, 38, 44],    // 9 cyan badge bg
  [42, 31, 16],    // 10 amber badge bg
  [32, 38, 48],    // 11 xp track (#202630)
  [14, 17, 22],    // 12 header bar bg
  [25, 30, 38],    // 13 inner accent
  [12, 14, 18],    // 14 subtle shade
  [68, 76, 88],    // 15 bright border
];

// Bold 5x7 uppercase bitmap font (strings of 5 chars, 7 rows)
const FONT = {
  " ": ["00000", "00000", "00000", "00000", "00000", "00000", "00000"],
  "A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
  "B": ["11110", "10001", "10001", "11110", "10001", "10001", "11110"],
  "C": ["01111", "10000", "10000", "10000", "10000", "10000", "01111"],
  "D": ["11110", "10001", "10001", "10001", "10001", "10001", "11110"],
  "E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
  "F": ["11111", "10000", "10000", "11110", "10000", "10000", "10000"],
  "G": ["01111", "10000", "10000", "10111", "10001", "10001", "01111"],
  "H": ["10001", "10001", "10001", "11111", "10001", "10001", "10001"],
  "I": ["11111", "00100", "00100", "00100", "00100", "00100", "11111"],
  "J": ["00111", "00010", "00010", "00010", "10010", "10010", "01100"],
  "K": ["10001", "10010", "10100", "11000", "10100", "10010", "10001"],
  "L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
  "M": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
  "N": ["10001", "11001", "10101", "10011", "10001", "10001", "10001"],
  "O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
  "P": ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
  "Q": ["01110", "10001", "10001", "10001", "10101", "10010", "01101"],
  "R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
  "S": ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
  "T": ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
  "U": ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
  "V": ["10001", "10001", "10001", "10001", "10001", "01010", "00100"],
  "W": ["10001", "10001", "10001", "10101", "10101", "11011", "10001"],
  "X": ["10001", "10001", "01010", "00100", "01010", "10001", "10001"],
  "Y": ["10001", "10001", "01010", "00100", "00100", "00100", "00100"],
  "Z": ["11111", "00001", "00010", "00100", "01000", "10000", "11111"],
  "0": ["01110", "10011", "10101", "10101", "11001", "10001", "01110"],
  "1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
  "2": ["01110", "10001", "00001", "00110", "01000", "10000", "11111"],
  "3": ["11110", "00001", "00001", "01110", "00001", "00001", "11110"],
  "4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
  "5": ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
  "6": ["01110", "10000", "11110", "10001", "10001", "10001", "01110"],
  "7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
  "8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
  "9": ["01110", "10001", "10001", "01111", "00001", "00001", "01110"],
  ".": ["00000", "00000", "00000", "00000", "00000", "01100", "01100"],
  ",": ["00000", "00000", "00000", "00000", "00110", "00100", "01000"],
  "_": ["00000", "00000", "00000", "00000", "00000", "00000", "11111"],
  "-": ["00000", "00000", "00000", "11111", "00000", "00000", "00000"],
  "#": ["01010", "11111", "01010", "01010", "11111", "01010", "00000"],
  ":": ["00000", "01100", "01100", "00000", "01100", "01100", "00000"],
  "/": ["00001", "00010", "00010", "00100", "01000", "01000", "10000"],
  "%": ["11001", "11010", "00010", "00100", "01000", "01011", "10011"],
  "+": ["00000", "00100", "00100", "11111", "00100", "00100", "00000"],
  "·": ["00000", "00000", "01100", "01100", "00000", "00000", "00000"],
};

// Precompute CRC32 lookup table
const CRC_TABLE = new Uint32Array(256);
for (let i = 0; i < 256; i++) {
  let c = i;
  for (let k = 0; k < 8; k++) {
    c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
  }
  CRC_TABLE[i] = c >>> 0;
}

function crc32(bytes) {
  let c = 0xffffffff;
  for (let i = 0; i < bytes.length; i++) {
    c = CRC_TABLE[(c ^ bytes[i]) & 0xff] ^ (c >>> 8);
  }
  return (c ^ 0xffffffff) >>> 0;
}

function u32be(n) {
  return new Uint8Array([(n >>> 24) & 0xff, (n >>> 16) & 0xff, (n >>> 8) & 0xff, n & 0xff]);
}

function pngChunk(type, data) {
  const typeBytes = new TextEncoder().encode(type);
  const full = new Uint8Array(typeBytes.length + data.length);
  full.set(typeBytes, 0);
  full.set(data, typeBytes.length);
  const crc = crc32(full);
  const out = new Uint8Array(4 + full.length + 4);
  out.set(u32be(data.length), 0);
  out.set(full, 4);
  out.set(u32be(crc), 4 + full.length);
  return out;
}

function cleanText(s) {
  return String(s ?? "")
    .toUpperCase()
    .split("")
    .map((ch) => (FONT[ch] ? ch : " "))
    .join("");
}

function textWidth(text, scale) {
  if (!text) return 0;
  return text.length * 6 * scale - scale;
}

function fillRect(px, x, y, w, h, color) {
  const x0 = Math.max(0, x | 0);
  const y0 = Math.max(0, y | 0);
  const x1 = Math.min(W, (x + w) | 0);
  const y1 = Math.min(H, (y + h) | 0);
  for (let row = y0; row < y1; row++) {
    px.fill(color, row * W + x0, row * W + x1);
  }
}

function strokeRect(px, x, y, w, h, color, t = 1) {
  fillRect(px, x, y, w, t, color);
  fillRect(px, x, y + h - t, w, t, color);
  fillRect(px, x, y, t, h, color);
  fillRect(px, x + w - t, y, t, h, color);
}

function drawText(px, text, x, y, scale, color) {
  const s = cleanText(text);
  let cx = x | 0;
  const cy = y | 0;
  for (let i = 0; i < s.length; i++) {
    const glyph = FONT[s[i]] || FONT[" "];
    for (let r = 0; r < 7; r++) {
      const row = glyph[r];
      for (let c = 0; c < 5; c++) {
        if (row[c] === "1") {
          fillRect(px, cx + c * scale, cy + r * scale, scale, scale, color);
        }
      }
    }
    cx += 6 * scale;
  }
}

function drawTextFit(px, text, x, y, maxScale, maxWidth, color) {
  const s = cleanText(text);
  let sc = maxScale;
  while (sc > 2 && textWidth(s, sc) > maxWidth) sc -= 1;
  drawText(px, s, x, y, sc, color);
}

function drawPill(px, label, x, y, scale, bg, border, fg) {
  const t = cleanText(label);
  const padX = 16;
  const padY = 10;
  const pw = textWidth(t, scale) + padX * 2;
  const ph = 7 * scale + padY * 2;
  fillRect(px, x, y, pw, ph, bg);
  strokeRect(px, x, y, pw, ph, border, 2);
  drawText(px, t, x + padX, y + padY, scale, fg);
  return pw;
}

function fmtNum(n) {
  return Math.max(0, Math.floor(Number(n || 0))).toString().replace(/\B(?=(\d{3})+(?!\d))/g, ",");
}

export async function renderProfileCardPng(profile) {
  const px = new Uint8Array(W * H); // initialized to 0 (obsidian)

  // Subtle 48px tactical grid
  for (let x = 0; x < W; x += 48) fillRect(px, x, 0, 1, H, 1);
  for (let y = 0; y < H; y += 48) fillRect(px, 0, y, W, 1, 1);

  // Header strip
  fillRect(px, 0, 0, W, 68, 12);
  fillRect(px, 0, 68, W, 2, 3);

  // Left amber stripe
  fillRect(px, 0, 0, 10, H, 4);

  // Header labels
  drawText(px, "WINGSHOT", 56, 24, 3, 4);
  drawText(px, "// PLAYER PROFILE", 56 + textWidth("WINGSHOT ", 3) + 6, 28, 2, 7);
  const domain = "WINGSHOT.ONLINE";
  drawText(px, domain, W - 56 - textWidth(domain, 2), 28, 2, 7);

  const sum = profile.summary || {};
  const username = String(profile.username || "PLAYER");
  const level = Math.max(1, Number(sum.level || 1));
  const prestige = Math.max(0, Number(sum.prestige || 0));
  const title = String(sum.title || "FLEDGLING");
  const xpInto = Math.max(0, Number(sum.xp_into || 0));
  const xpNeed = Math.max(1, Number(sum.xp_need || 1000));
  const xpRatio = Math.max(0, Math.min(1, xpInto / xpNeed));

  // Big username
  const nameClean = cleanText(username);
  let nameScale = 10;
  while (nameScale > 5 && textWidth(nameClean, nameScale) > 1088) nameScale -= 1;
  drawText(px, nameClean, 56, 114, nameScale, 6);

  // Identity pills
  let pillX = 56;
  const pillY = 210;
  const clanTag = String(profile.clan_tag || sum.clan_tag || "").trim().toUpperCase();
  if (clanTag) {
    pillX += drawPill(px, `[${clanTag}]`, pillX, pillY, 2, 9, 8, 8) + 14;
  }
  const lvlLabel = prestige > 0 ? `P${prestige} · LVL ${level} · ${title}` : `LEVEL ${level} · ${title}`;
  pillX += drawPill(px, lvlLabel, pillX, pillY, 2, 10, 4, 5) + 14;
  if (profile.rank_kills && Number(profile.rank_kills) > 0) {
    pillX += drawPill(px, `#${profile.rank_kills} KILLS`, pillX, pillY, 2, 9, 8, 8) + 14;
  }
  if (profile.rank_xp && Number(profile.rank_xp) > 0) {
    pillX += drawPill(px, `#${profile.rank_xp} XP`, pillX, pillY, 2, 9, 8, 8) + 14;
  }
  if (sum.unlock_all) {
    drawPill(px, "DEV UNLOCK", pillX, pillY, 2, 13, 15, 7);
  }

  // XP progress bar
  drawText(px, "XP PROGRESS", 56, 276, 2, 7);
  const xpStr = `${fmtNum(xpInto)} / ${fmtNum(xpNeed)} XP`;
  drawText(px, xpStr, 1144 - textWidth(xpStr, 2), 276, 2, 6);
  fillRect(px, 56, 300, 1088, 16, 11);
  strokeRect(px, 56, 300, 1088, 16, 3, 1);
  const fillW = Math.round(1084 * xpRatio);
  if (fillW > 0) {
    fillRect(px, 58, 302, fillW, 12, 4);
    fillRect(px, 58, 302, fillW, 4, 5);
  }

  // Bottom 4 stat cards
  const hasKda = sum.kda !== null && sum.kda !== undefined;
  const topW = Array.isArray(sum.top_weapons) && sum.top_weapons.length > 0 ? sum.top_weapons[0] : null;
  const cards = [
    {
      k: "KILLS",
      v: fmtNum(sum.kills || 0),
      s: hasKda ? `KDA ${Number(sum.kda).toFixed(2)} · ${fmtNum(sum.headshots || 0)} HS` : `${fmtNum(sum.headshots || 0)} HEADSHOTS`,
      accent: 4,
      subColor: hasKda ? 8 : 7,
    },
    {
      k: "WINS",
      v: fmtNum(sum.wins || 0),
      s: `${fmtNum(sum.matches || 0)} MATCHES`,
      accent: 3,
      subColor: 7,
    },
    {
      k: "LONGEST SHOT",
      v: `${Number(sum.longest_shot_m || 0).toFixed(1)} M`,
      s: `BEST STREAK ${fmtNum(sum.best_chain || 0)}`,
      accent: 3,
      subColor: 7,
    },
    {
      k: "TOP WEAPON",
      v: topW ? String(topW.name || topW.id || "NONE") : "NONE YET",
      s: topW ? `${fmtNum(topW.kills || 0)} KILLS` : "PLAY A MATCH",
      accent: 3,
      subColor: 7,
    },
  ];

  const cardW = 254;
  const cardH = 200;
  const cardGap = 24;
  const cardY = 358;
  for (let i = 0; i < cards.length; i++) {
    const cx = 56 + i * (cardW + cardGap);
    const c = cards[i];
    fillRect(px, cx, cardY, cardW, cardH, 2);
    strokeRect(px, cx, cardY, cardW, cardH, 3, 2);
    fillRect(px, cx, cardY, cardW, 4, c.accent);
    drawText(px, c.k, cx + 22, cardY + 28, 2, 7);
    drawTextFit(px, c.v, cx + 22, cardY + 76, 6, cardW - 44, 6);
    drawTextFit(px, c.s, cx + 22, cardY + 150, 2, cardW - 44, c.subColor);
  }

  // Footer
  fillRect(px, 56, 586, 1088, 1, 3);
  drawText(px, "OPEN-SOURCE EXO-SNIPER FPS", 56, 600, 2, 7);
  const footUrl = `WINGSHOT.ONLINE/P/${nameClean}`;
  drawText(px, footUrl, 1144 - textWidth(footUrl, 2), 600, 2, 4);

  // Build scanlines with filter byte 0 per row
  const raw = new Uint8Array(H * (1 + W));
  for (let y = 0; y < H; y++) {
    raw[y * (1 + W)] = 0;
    raw.set(px.subarray(y * W, (y + 1) * W), y * (1 + W) + 1);
  }

  // Compress using native zlib deflate
  const cs = new CompressionStream("deflate");
  const writer = cs.writable.getWriter();
  writer.write(raw);
  writer.close();
  const compressed = new Uint8Array(await new Response(cs.readable).arrayBuffer());

  // Build PNG chunks
  const sig = new Uint8Array([137, 80, 78, 71, 13, 10, 26, 10]);
  const ihdr = new Uint8Array(13);
  ihdr.set(u32be(W), 0);
  ihdr.set(u32be(H), 4);
  ihdr[8] = 8; // bit depth
  ihdr[9] = 3; // indexed color
  ihdr[10] = 0;
  ihdr[11] = 0;
  ihdr[12] = 0;

  const plte = new Uint8Array(PALETTE.length * 3);
  for (let i = 0; i < PALETTE.length; i++) {
    plte[i * 3] = PALETTE[i][0];
    plte[i * 3 + 1] = PALETTE[i][1];
    plte[i * 3 + 2] = PALETTE[i][2];
  }

  const parts = [
    sig,
    pngChunk("IHDR", ihdr),
    pngChunk("PLTE", plte),
    pngChunk("IDAT", compressed),
    pngChunk("IEND", new Uint8Array(0)),
  ];
  const totalLen = parts.reduce((acc, p) => acc + p.length, 0);
  const out = new Uint8Array(totalLen);
  let off = 0;
  for (const p of parts) {
    out.set(p, off);
    off += p.length;
  }
  return out;
}
