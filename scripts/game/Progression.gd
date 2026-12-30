class_name Progression
extends RefCounted
## Career XP, levels and prestige, the packs they bring, and what a weapon's own kills open. Plain sums on the profile
## dictionary (MatchManager.profile); whoever changes a profile saves it. Schemas: docs/CONTRACT-wave2.md

const MAX_LEVEL := 60
const XP_FIRST := 1000 # from level 1 to 2
const XP_STEP := 150   # and so much more for each level after that
const XP_AWARDS := {"kill": 45, "headshot": 20, "longshot": 30, "noscope": 35, "wallbang": 35, "medal": 25, "match_complete": 200, "match_win": 350}
const XP_NAMES := {"kill": "Kill", "headshot": "Headshot", "longshot": "Longshot", "noscope": "No-scope", "wallbang": "Wallbang", "medal": "Medal",
	"match_complete": "Match complete", "match_win": "Victory"}
const ATTACH_UNLOCKS := {"fast_mag": 25, "ext_mag": 50, "laser": 100}
const WEAPON_UNLOCK_LEVELS := {
	"peregrine": 1, "merlin": 1, "shrike": 1, "knife": 1,
	"acor": 3, "estalo": 5, "kestrel": 8, "brecha": 12,
	"butterfly": 15, "harrier": 18, "fagulha": 22, "virote": 28,
}
const BUTTERFLY_CAREER_LEVEL := 15
const BUTTERFLY_FLYING_KILLS := 25
const TITLES := ["Fledgling", "Talon", "Raptor", "Stoop", "Apex", "Wingshot"]
const FIRST_PACKS := {"field": 1, "tactical": 0, "apex": 0, "vault": 0} # what a new career starts with

## Gives a new or an older profile what it lacks and puts right what is damaged. What was earned is never touched. Every
## prestige is worth one Prestige Vault: those not handed out yet, a new star's or an old career's, are given here.
static func ensure(profile: Dictionary) -> Dictionary:
	for k: String in ["xp", "prestige", "vault_claimed"]:
		profile[k] = _count(profile.get(k))
	if not profile.get("packs") is Dictionary:
		profile["packs"] = FIRST_PACKS.duplicate()
	for tier: String in FIRST_PACKS:
		profile["packs"][tier] = _count(profile["packs"].get(tier))
	if profile["prestige"] > profile["vault_claimed"]:
		profile["packs"]["vault"] += profile["prestige"] - profile["vault_claimed"]
		profile["vault_claimed"] = profile["prestige"]
	for k: String in ["unlocked_skins", "unlocked_mythics"]:
		if not profile.get(k) is Array:
			profile[k] = []
	for k: String in ["last_match_xp", "weapon_skins", "weapon_stats", "mythic_equipped"]:
		if not profile.get(k) is Dictionary:
			profile[k] = {}
	for k: String in MythicCatalog.WORN:
		if not profile["mythic_equipped"].get(k) is String:
			profile["mythic_equipped"][k] = ""
	profile["unlock_all"] = bool(profile.get("unlock_all", false)) if profile.get("unlock_all") is bool else false
	return profile

static func is_unlock_all(profile: Dictionary) -> bool:
	return bool(profile.get("unlock_all", false))

## A number of something from a file or a server: whole, never below zero. (Three thirds of a kill are one.)
static func _count(v: Variant) -> int:
	return maxi(0, int(v + 0.0001)) if v is int or v is float else int(v is bool and v)

# ---------- the career ----------

## XP from a level to the next.
static func xp_for(level: int) -> int:
	return XP_FIRST + XP_STEP * (level - 1)

## `into` of `need` XP towards the next level (all of it at the top), `tier` 0 to 5 and its `title`.
static func level_info(profile: Dictionary) -> Dictionary:
	var xp := _count(profile.get("xp"))
	var level := 1
	var into := xp
	while level < MAX_LEVEL and into >= xp_for(level):
		into -= xp_for(level)
		level += 1
	var need := xp_for(mini(level, MAX_LEVEL - 1))
	var tier := (level - 1) / 10
	return {"level": level, "prestige": _count(profile.get("prestige")), "xp": xp, "into": into if level < MAX_LEVEL else need, "need": need,
		"tier": tier, "title": TITLES[tier], "next_unlock": _next_unlock(profile, level)}

## The next thing on the way up: {level, id, name}.
static func _next_unlock(profile: Dictionary, level: int) -> Dictionary:
	for l in range(level + 1, MAX_LEVEL + 1):
		for w: String in WEAPON_UNLOCK_LEVELS:
			if int(WEAPON_UNLOCK_LEVELS[w]) == l and not _weapon_at(profile, w, level):
				var label: String = WeaponDB.WEAPONS.get(w, {}).get("name", w.capitalize())
				if w == "butterfly":
					label = "Butterfly Knife"
				return {"level": l, "id": w, "name": label}
		if pack_at(l) != "":
			return {"level": l, "id": pack_at(l), "name": pack_at(l).capitalize() + " Pack"}
	return {"level": MAX_LEVEL, "id": "prestige", "name": "Prestige"}

## The pack a level brings, "" for none.
static func pack_at(level: int) -> String:
	return "apex" if level % 20 == 0 else ("tactical" if level % 10 == 0 else ("field" if level % 5 == 0 else ""))

## Back to level 1 with a star, an apex pack and a Prestige Vault. Only from the top.
static func prestige_up(profile: Dictionary) -> bool:
	ensure(profile)
	if level_info(profile)["level"] < MAX_LEVEL:
		return false
	profile["prestige"] += 1
	profile["xp"] = 0
	profile["packs"]["apex"] += 1
	ensure(profile) # (the vault of the new star)
	return true

## Adds XP, and the pack of every level reached with it.
static func award_xp(profile: Dictionary, amount: int, reason: String = "") -> Dictionary:
	ensure(profile)
	var before_weapons := {}
	for w: String in WEAPON_UNLOCK_LEVELS:
		before_weapons[w] = is_weapon_unlocked(profile, w)
	var before: int = level_info(profile)["level"]
	profile["xp"] += maxi(0, amount)
	var after: int = level_info(profile)["level"]
	var packs: Array[String] = []
	for l in range(before + 1, after + 1):
		if pack_at(l) != "":
			packs.append(pack_at(l))
			profile["packs"][pack_at(l)] += 1
	var unlocks: Array[String] = []
	for w: String in WEAPON_UNLOCK_LEVELS:
		if not before_weapons[w] and is_weapon_unlocked(profile, w):
			unlocks.append(w)
	return {"amount": maxi(0, amount), "reason": reason, "level_before": before, "level_after": after, "packs_earned": packs, "unlocks": unlocks}

## A finished match. `stats` counts what XP_AWARDS names ({"kill": 12, "headshot": 3, "match_win": 1, ...}). Its
## "weapon_kills", {weapon: what the match added to its mastery}, is not paid again: it tells what those kills opened.
static func award_match_xp(profile: Dictionary, stats: Dictionary) -> Dictionary:
	ensure(profile)
	var items: Array = []
	var total := 0
	for id: String in XP_AWARDS:
		var n := _count(stats.get(id))
		if n > 0:
			items.append({"id": id, "name": XP_NAMES[id], "count": n, "xp": n * XP_AWARDS[id]})
			total += n * int(XP_AWARDS[id])
	var by_weapon: Dictionary = stats.get("weapon_kills", {})
	var by_stats: Dictionary = stats.get("weapon_stats", {}) if stats.get("weapon_stats") is Dictionary else {}
	var before := profile.duplicate(true)
	for w: String in by_weapon:
		before["mastery"][w] = float(before.get("mastery", {}).get(w, 0.0)) - float(by_weapon[w])
	if stats.has("flying") and before.get("medals") is Dictionary:
		var fm := _count(stats.get("flying"))
		var ab := _count(before["medals"].get("airborne"))
		var take_ab := mini(ab, fm)
		before["medals"]["airborne"] = ab - take_ab
		var wr := _count(before["medals"].get("wallrun_kill"))
		before["medals"]["wallrun_kill"] = maxi(0, wr - (fm - take_ab))
	for w: String in by_stats:
		var add_map: Dictionary = by_stats[w] if by_stats[w] is Dictionary else {}
		if before["weapon_stats"].get(w) is Dictionary:
			for st: String in add_map:
				before["weapon_stats"][w][st] = maxi(0, _count(before["weapon_stats"][w].get(st)) - _count(add_map[st]))
		if before.get("kills_by_weapon") is Dictionary and add_map.has("kills"):
			before["kills_by_weapon"][w] = maxi(0, _count(before["kills_by_weapon"].get(w)) - _count(add_map["kills"]))
	var got := award_xp(profile, total, "match")
	var unlocks: Array[String] = []
	for w: String in WEAPON_UNLOCK_LEVELS:
		if is_weapon_unlocked(profile, w) and not is_weapon_unlocked(before, w):
			unlocks.append(w)
	var touched := {}
	for w: String in by_weapon:
		touched[w] = true
	for w: String in by_stats:
		touched[w] = true
	for w: String in touched:
		for a: String in ATTACH_UNLOCKS:
			if _takes_parts(w) and is_attachment_unlocked(profile, w, a) and not is_attachment_unlocked(before, w, a):
				unlocks.append("%s:%s" % [w, a])
		for skin: String in SkinCatalog.SKINS:
			if skin != "carbon" and SkinCatalog.is_unlocked(profile, w, skin) and not SkinCatalog.is_unlocked(before, w, skin):
				unlocks.append("%s:%s" % [w, skin])
	var out := {"total": total, "items": items, "level_before": got["level_before"], "level_after": got["level_after"],
		"prestige_before": profile["prestige"], "prestige_after": profile["prestige"], "packs_earned": got["packs_earned"], "unlocks": unlocks}
	profile["last_match_xp"] = out.duplicate(true)
	return out

# ---------- weapons & stats ----------

static func weapon_unlock_level(weapon_id: String) -> int:
	return int(WEAPON_UNLOCK_LEVELS.get(weapon_id, 1))

static func is_weapon_unlocked(profile: Dictionary, weapon_id: String) -> bool:
	if weapon_id == "butterfly":
		return is_butterfly_unlocked(profile)
	return _weapon_at(profile, weapon_id, level_info(profile)["level"])

static func _weapon_at(profile: Dictionary, weapon_id: String, level: int) -> bool:
	if weapon_id == "butterfly":
		return _butterfly_at(profile, level)
	return is_unlock_all(profile) or _count(profile.get("prestige")) > 0 or level >= weapon_unlock_level(weapon_id)

static func flying_kills(profile: Dictionary) -> int:
	var medals: Variant = profile.get("medals")
	var medals_flying := 0
	if medals is Dictionary:
		medals_flying = _count(medals.get("airborne")) + _count(medals.get("wallrun_kill"))
	var all_ws: Variant = profile.get("weapon_stats")
	var stats_flying := 0
	if all_ws is Dictionary:
		for w: String in all_ws:
			var ws: Variant = all_ws[w]
			if ws is Dictionary:
				stats_flying += maxi(_count(ws.get("flying")), _count(ws.get("aerial")) + _count(ws.get("wallrun")))
	return maxi(medals_flying, stats_flying)

static func weapon_stat(profile: Dictionary, weapon_id: String, stat: String) -> int:
	var all_ws: Variant = profile.get("weapon_stats")
	var ws: Dictionary = all_ws.get(weapon_id, {}) if all_ws is Dictionary and all_ws.get(weapon_id) is Dictionary else {}
	var v := _count(ws.get(stat))
	if stat == "kills":
		var kbw: Variant = profile.get("kills_by_weapon")
		var raw_k := _count(kbw.get(weapon_id)) if kbw is Dictionary else 0
		return maxi(v, maxi(raw_k, weapon_kills(profile, weapon_id)))
	if stat == "flying":
		return maxi(v, _count(ws.get("aerial")) + _count(ws.get("wallrun")))
	return v

## Kills with a weapon as its finishes count them: a bot is a third of one (WeaponDB.BOT_KILL_SHARE).
static func weapon_kills(profile: Dictionary, weapon_id: String) -> int:
	for k: String in ["mastery", "kills_by_weapon"]: # (the second for a profile older than mastery)
		var by: Variant = profile.get(k)
		if by is Dictionary and by.has(weapon_id):
			return _count(by[weapon_id])
	return 0

## A gun does, a blade does not.
static func _takes_parts(weapon_id: String) -> bool:
	return WeaponDB.WEAPONS.get(weapon_id, {}).get("slot", "melee") != "melee"

## 0 to 3: how many attachments its kills have opened.
static func weapon_level(profile: Dictionary, weapon_id: String) -> int:
	return ATTACH_UNLOCKS.keys().filter(func(a: String) -> bool: return is_attachment_unlocked(profile, weapon_id, a)).size()

## {id, need, have}. The knife's is the Butterfly (flying kills). `id` "" = nothing left to open.
static func next_weapon_unlock(profile: Dictionary, weapon_id: String) -> Dictionary:
	if weapon_id == "knife" and not is_butterfly_unlocked(profile):
		return {"id": "butterfly", "need": BUTTERFLY_FLYING_KILLS, "have": flying_kills(profile)}
	var have := weapon_kills(profile, weapon_id)
	if _takes_parts(weapon_id):
		for a: String in ATTACH_UNLOCKS:
			if have < ATTACH_UNLOCKS[a]:
				return {"id": a, "need": ATTACH_UNLOCKS[a], "have": have}
	return {"id": "", "need": 0, "have": have}

static func is_attachment_unlocked(profile: Dictionary, weapon_id: String, attach_id: String) -> bool:
	return ATTACH_UNLOCKS.has(attach_id) and (is_unlock_all(profile) or weapon_kills(profile, weapon_id) >= ATTACH_UNLOCKS[attach_id])

## Once open it stays open: prestige takes the level back, not the knife.
static func is_butterfly_unlocked(profile: Dictionary) -> bool:
	return _butterfly_at(profile, level_info(profile)["level"])

static func _butterfly_at(profile: Dictionary, level: int) -> bool:
	return is_unlock_all(profile) or level >= BUTTERFLY_CAREER_LEVEL or _count(profile.get("prestige")) > 0 or flying_kills(profile) >= BUTTERFLY_FLYING_KILLS
