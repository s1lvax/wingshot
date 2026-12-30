class_name UIData
extends RefCounted
## The interface's one door to accounts, progression, skins, classes and the lobby. Each is asked only if the game has
## it; until then the tables here, the same in short, stand in for it. No other screen knows the difference.

const GOOD := Color("#7dbb6c") # ready, synced, a better number: the one colour this adds to the kit

const SCRIPTS := {
	"progression": "res://scripts/game/Progression.gd",
	"skins": "res://scripts/game/SkinCatalog.gd",
	"classes": "res://scripts/game/LoadoutDB.gd",
}
const MAX_LEVEL := 60
const BUTTERFLY_LEVEL := 15
const BUTTERFLY_FLYING_KILLS := 25
const WEAPON_LEVELS := {"acor": 3, "estalo": 5, "kestrel": 8, "brecha": 12, "butterfly": 15, "harrier": 18, "fagulha": 22, "virote": 28}
const RARITIES := ["common", "rare", "epic", "legendary", "mythic"]
const RARITY_COLORS := {"common": Color("#a9b0b4"), "rare": Color("#4c94dc"), "epic": Color("#a468e0"), "legendary": Color("#ffae2e"), "mythic": Color("#ff2e63")}
const SKINS := {
	"carbon": {"name": "Carbon", "rarity": "common", "source": "mastery", "base_color": Color("#2c2f33"), "accent_color": Color("#ffae2e")},
	"gilt": {"name": "Gilt", "rarity": "rare", "source": "mastery", "base_color": Color("#c9a24a"), "accent_color": Color("#f4ead0")},
	"ember": {"name": "Ember", "rarity": "epic", "source": "mastery", "base_color": Color("#b5492c"), "accent_color": Color("#ff9a3c")},
	"hazard": {"name": "Hazard", "rarity": "common", "source": "pack", "base_color": Color("#c99a1e"), "accent_color": Color("#17181a")},
	"ivory": {"name": "Ivory", "rarity": "common", "source": "pack", "base_color": Color("#d9d0bb"), "accent_color": Color("#7c6a4c")},
	"cobalt": {"name": "Cobalt", "rarity": "rare", "source": "pack", "base_color": Color("#23509f"), "accent_color": Color("#bcd3f2")},
	"relic": {"name": "Relic", "rarity": "rare", "source": "pack", "base_color": Color("#55705f"), "accent_color": Color("#b98a4e")},
	"obsidian": {"name": "Obsidian", "rarity": "epic", "source": "pack", "base_color": Color("#1a1822"), "accent_color": Color("#8f78d8")},
	"crimson": {"name": "Crimson", "rarity": "epic", "source": "pack", "base_color": Color("#7d1524"), "accent_color": Color("#e8d9c6")},
	"azulejo": {"name": "Azulejo", "rarity": "legendary", "source": "pack", "base_color": Color("#e9e8e1"), "accent_color": Color("#265caa")},
	"solar": {"name": "Solar", "rarity": "legendary", "source": "pack", "base_color": Color("#e08a1c"), "accent_color": Color("#fff0b8")},
	"aurora": {"name": "Aurora", "rarity": "legendary", "source": "pack", "base_color": Color("#1b5660"), "accent_color": Color("#8ff0c2")},
	"void": {"name": "Dark Matter", "rarity": "mythic", "source": "pack", "base_color": Color("#0d0818"), "accent_color": Color("#a64dff"), "universal": true},
	"kintsugi": {"name": "Kintsugi Azulejo", "rarity": "mythic", "source": "pack", "base_color": Color("#efe8d6"), "accent_color": Color("#1c4aa6"), "universal": true},
	"reactive": {"name": "Reactive Core", "rarity": "mythic", "source": "pack", "base_color": Color("#3b4048"), "accent_color": Color("#35dcff"), "universal": true},
	"damascus": {"name": "Liquid Damascus", "rarity": "mythic", "source": "pack", "base_color": Color("#141316"), "accent_color": Color("#e0a63c"), "universal": true},
	"prismatic": {"name": "Prismatic Titanium", "rarity": "mythic", "source": "pack", "base_color": Color("#c9d2e4"), "accent_color": Color("#8fe3ff"), "universal": true},
}
const PACKS := {
	"field": {"name": "Field", "accent": Color("#8fae7a"), "weights": {"common": 70, "rare": 24, "epic": 5, "legendary": 1}},
	"tactical": {"name": "Tactical", "accent": Color("#4c94dc"), "weights": {"common": 40, "rare": 42, "epic": 14, "legendary": 4}},
	"apex": {"name": "Apex", "accent": Color("#c2497a"), "weights": {"common": 0, "rare": 89, "epic": 76, "legendary": 32, "mythic": 3}},
	"vault": {"name": "Prestige Vault", "accent": Color("#ff2e63"), "weights": {"common": 0, "rare": 0, "epic": 15, "legendary": 55, "mythic": 30}},
}
const ATTACHMENTS := {
	"fast_mag": {"name": "Fast Mag", "slot": "mag", "unlock_kills": 25, "mag_mult": 0.80, "reload_mult": 0.65, "ads_mult": 1.0, "recoil_mult": 1.0},
	"ext_mag": {"name": "Ext Mag", "slot": "mag", "unlock_kills": 50, "mag_mult": 1.45, "reload_mult": 1.40, "ads_mult": 1.0, "recoil_mult": 1.0},
	"laser": {"name": "Laser", "slot": "laser", "unlock_kills": 100, "mag_mult": 1.0, "reload_mult": 1.0, "ads_mult": 0.78, "recoil_mult": 1.28},
}
const PERKS := {
	"sleight": {"name": "Sleight", "slot": "mobility", "desc": "25% faster reload, 20% faster swap", "reload_mult": 0.75, "swap_mult": 0.80},
	"ghoststep": {"name": "Ghoststep", "slot": "mobility", "desc": "Quieter footsteps, +12% ADS/crouch speed"},
	"overclock": {"name": "Overclock", "slot": "mobility", "desc": "25% faster thruster recharge"},
	"scavenger": {"name": "Scavenger", "slot": "combat", "desc": "+25 HP & +1 mag on kill"},
	"deadeye": {"name": "Deadeye", "slot": "combat", "desc": "30% less sway & aim punch, +35% breath"},
	"tracker": {"name": "Tracker", "slot": "combat", "desc": "Hits reveal enemy for 2.0 s"},
}
const CLASSES := [
	["Loadout 1", "peregrine", "shrike", "sleight", "tracker"], ["Loadout 2", "merlin", "shrike", "overclock", "scavenger"],
	["Loadout 3", "peregrine", "shrike", "ghoststep", "deadeye"], ["Loadout 4", "merlin", "shrike", "ghoststep", "tracker"],
	["Loadout 5", "peregrine", "shrike", "sleight", "scavenger"],
]

static var _scripts: Dictionary = {}
static var _mem := {"classes": [], "active": 0} # the classes while nothing in the game keeps them
static var _frozen: Dictionary = {} # a profile that cannot be written, and the copy that is used in its place
static var _thawed: Dictionary = {}

# ---------- what the game has ----------

## One of the game's scripts, null while it is not there.
static func script_of(what: String) -> Variant:
	if not _scripts.has(what):
		_scripts[what] = load(SCRIPTS[what]) if ResourceLoader.exists(SCRIPTS[what]) else null
	return _scripts[what]

static func _table(what: String, constant: String, instead: Variant) -> Variant:
	var s: Variant = script_of(what)
	var v: Variant = s.get(constant) if s != null else null
	return instead if v == null else v

static func skins() -> Dictionary: return _table("skins", "SKINS", SKINS)
static func pack_tiers() -> Dictionary: return _table("skins", "PACK_TIERS", PACKS)
static func attachments() -> Dictionary: return _table("classes", "ATTACHMENTS", ATTACHMENTS)
static func perks() -> Dictionary: return _table("classes", "PERKS", PERKS)
static func max_level() -> int: return int(_table("progression", "MAX_LEVEL", MAX_LEVEL))
static func butterfly_level() -> int: return int(_table("progression", "BUTTERFLY_CAREER_LEVEL", BUTTERFLY_LEVEL))
static func butterfly_kills() -> int: return int(_table("progression", "BUTTERFLY_FLYING_KILLS", BUTTERFLY_FLYING_KILLS))

static func rarity_color(rarity: String) -> Color:
	var v: Variant = (_table("skins", "RARITY_COLORS", RARITY_COLORS) as Dictionary).get(rarity, UI.MUTED)
	return v if v is Color else Color(str(v))

static func rarity_of(skin: String) -> String:
	return str(skins().get(skin, {}).get("rarity", "common"))

static func skin_name(skin: String) -> String:
	return str(skins().get(skin, {}).get("name", skin)).to_upper()

## The profile, with the fields the later systems keep in it.
static func profile() -> Dictionary:
	var p := UI.profile()
	if p.is_read_only():
		if not is_same(p, _frozen):
			_frozen = p
			_thawed = p.duplicate(true)
		p = _thawed
	if script_of("progression") != null and not p.has("xp"):
		script_of("progression").call("ensure", p)
	return p

# ---------- level, packs ----------

## {level, prestige, xp, into, need, tier, title, next_unlock}
static func level(p: Dictionary = profile()) -> Dictionary:
	if script_of("progression") != null:
		return script_of("progression").call("level_info", p)
	var xp := int(p["xp"]) if p.has("xp") else Rank.points(p)
	var r := Rank.at(xp)
	return {"level": r["level"], "prestige": 0, "xp": xp, "into": r["into"], "need": r["need"], "tier": r["tier"], "title": r["name"], "next_unlock": {}}

## How far into its level: 0 to 1.
static func level_share(info: Dictionary) -> float:
	return clampf(float(info["into"]) / maxf(float(info["need"]), 1.0), 0.0, 1.0)

static func can_prestige() -> bool:
	return int(level()["level"]) >= max_level() and script_of("progression") != null

static func prestige_up() -> void:
	script_of("progression").call("prestige_up", profile())
	MatchManager.save_profile()

static func pack_count(tier: String) -> int:
	return int((profile().get("packs", {}) as Dictionary).get(tier, 0))

## The pack a level brings; "" for the levels that bring none.
static func pack_at(lvl: int) -> String:
	if script_of("progression") != null:
		return str(script_of("progression").call("pack_at", lvl))
	return "apex" if lvl % 20 == 0 else ("tactical" if lvl % 10 == 0 else ("field" if lvl % 5 == 0 else ""))

## {tier, level, share}: the next pack on the way up, {} at the top.
static func next_pack(info: Dictionary = level()) -> Dictionary:
	var now := int(info["level"])
	var from := now
	while from > 1 and pack_at(from) == "":
		from -= 1
	for l in range(now + 1, max_level() + 1):
		if pack_at(l) != "":
			return {"tier": pack_at(l), "level": l, "share": (now - from + level_share(info)) / float(l - from)}
	return {}

## {ok, tier, items, error}
static func open_pack(tier: String) -> Dictionary:
	if script_of("skins") == null or pack_count(tier) <= 0:
		return {"ok": false, "tier": tier, "items": [], "error": "NO PACKS"}
	var got: Dictionary = script_of("skins").call("open_pack", profile(), tier)
	if got.get("ok", false):
		MatchManager.save_profile()
	return got

# ---------- what a match brought ----------

const PAY := {"Kill": 100, "Headshot": 25, "No scope": 50, "Wallbang": 50, "Match": 250, "Victory": 500} # what Rank.points counts

static func _career() -> Dictionary:
	var p := profile()
	var sum := func(key: String) -> int: return (p.get(key, {}) as Dictionary).values().reduce(func(a: int, b: Variant) -> int: return a + int(b), 0)
	return {"Kill": sum.call("kills_by_weapon"), "Headshot": int(p.get("headshots", 0)), "No scope": int(p.get("noscopes", 0)), "Wallbang": int(p.get("wallbangs", 0)),
		"Match": sum.call("matches"), "Victory": sum.call("wins")}

## To be kept when a match begins, for match_report() at its end.
static func before_match() -> Dictionary:
	return {"last": profile().get("last_match_xp", {}), "career": _career()}

## {total, items: [{name, count, xp}], packs: [tier], unlocks: ["butterfly", "merlin:fast_mag"], xp: what there is now}
static func match_report(before: Dictionary) -> Dictionary:
	var out := {"total": 0, "items": [], "packs": [], "unlocks": [], "xp": int(level()["xp"]), "prestige": int(level()["prestige"])}
	if script_of("progression") != null:
		var last: Variant = profile().get("last_match_xp")
		if last is Dictionary and last.has("total") and not is_same(last, before.get("last")):
			out.merge({"total": int(last["total"]), "items": last.get("items", []), "packs": last.get("packs_earned", []), "unlocks": last.get("unlocks", [])}, true)
		return out
	var now := _career()
	for k: String in PAY:
		var n := int(now[k]) - int(before.get("career", now)[k])
		if n > 0:
			out["items"].append({"name": k, "count": n, "xp": n * PAY[k]})
			out["total"] += n * PAY[k]
	return out

# ---------- weapons ----------

## What goes in a slot of a class: primary, secondary, melee.
static func arsenal(slot: String) -> Array:
	match slot:
		"primary": return UI.arsenal("sniper") + UI.arsenal("precision")
		"secondary": return UI.arsenal("sidearm")
	var blades := UI.arsenal("melee")
	return blades if "butterfly" in blades else blades + ["butterfly"]

static func slot_of(wid: String) -> String:
	for s: String in ["primary", "secondary"]:
		if wid in arsenal(s):
			return s
	return "melee"

## Its name as short as a card needs it.
static func gun_name(wid: String) -> String:
	return UI.weapon_name(wid).trim_suffix(" KNIFE")

static func part_name(aid: String) -> String:
	return "NONE" if aid == "" else str(ATTACHMENTS.get(aid, attachments()[aid])["name"]).to_upper()

static func kills(wid: String) -> int:
	return int(script_of("progression").call("weapon_kills", profile(), wid)) if script_of("progression") != null else int(UI.mastery_kills(wid))

static func weapon_level(wid: String) -> int:
	if script_of("progression") != null:
		return int(script_of("progression").call("weapon_level", profile(), wid))
	var n := kills(wid)
	return attachments().values().filter(func(a: Dictionary) -> bool: return n >= int(a["unlock_kills"])).size()

static func attachment_open(wid: String, aid: String) -> bool:
	if aid == "" or profile().get("unlock_all", false):
		return true
	if script_of("progression") != null:
		return script_of("progression").call("is_attachment_unlocked", profile(), wid, aid)
	return kills(wid) >= int(attachments()[aid]["unlock_kills"])

static func flying_kills() -> int:
	if script_of("progression") != null:
		return script_of("progression").call("flying_kills", profile())
	var medals: Dictionary = profile().get("medals", {})
	return int(medals.get("airborne", 0)) + int(medals.get("wallrun_kill", 0))

static func butterfly_goal() -> String:
	return "LVL %d / %d FLYING KILLS" % [butterfly_level(), butterfly_kills()]

static func butterfly_open() -> bool:
	if profile().get("unlock_all", false):
		return true
	if script_of("progression") != null:
		return script_of("progression").call("is_butterfly_unlocked", profile())
	return int(level()["level"]) >= butterfly_level() or flying_kills() >= butterfly_kills()

static func weapon_unlock_level(wid: String) -> int:
	if script_of("progression") != null:
		return script_of("progression").call("weapon_unlock_level", wid)
	return WEAPON_LEVELS.get(wid, 1)

static func weapon_open(wid: String) -> bool:
	if profile().get("unlock_all", false):
		return true
	if script_of("progression") != null:
		return script_of("progression").call("is_weapon_unlocked", profile(), wid)
	return butterfly_open() if wid == "butterfly" else int(level()["level"]) >= weapon_unlock_level(wid)

static func skin_objective(wid: String, skin: String) -> Dictionary:
	if script_of("skins") != null:
		return script_of("skins").call("objective_progress", profile(), wid, skin)
	var need := UI.finish_need(wid, skin)
	return {"stat": "mastery", "label": "KILLS", "have": kills(wid), "need": need, "done": skin_open(wid, skin)}

static func skin_objective_text(wid: String, skin: String) -> String:
	if script_of("skins") != null:
		return script_of("skins").call("objective_text", profile(), wid, skin)
	var goal := skin_objective(wid, skin)
	return "%d / %d KILLS" % [goal["have"], goal["need"]] if goal["need"] > 0 else ""

static func skin_open(wid: String, skin: String) -> bool:
	if profile().get("unlock_all", false):
		return true
	if script_of("skins") != null:
		return script_of("skins").call("is_unlocked", profile(), wid, skin)
	if skins()[skin]["source"] == "mastery":
		return UI.finish_unlocked(wid, skin)
	return "%s:%s" % [wid, skin] in profile().get("unlocked_skins", [])

## The skin a weapon wears: one from a pack, or the finish under it.
static func skin(wid: String) -> String:
	var worn := str((profile().get("weapon_skins", {}) as Dictionary).get(wid, ""))
	if skins().get(worn, {}).get("source") == "pack" and skin_open(wid, worn):
		return worn
	return UI.finish(wid) if skin_open(wid, UI.finish(wid)) else "carbon"

static func wear(wid: String, skin_id: String) -> void:
	if skin_id in WeaponDB.FINISHES:
		UI.set_finish(wid, skin_id)
		return
	var p := profile()
	if not p.get("weapon_skins") is Dictionary:
		p["weapon_skins"] = {}
	p["weapon_skins"][wid] = skin_id
	GameConfig.settings_changed.emit() # the others are told what this player wears
	MatchManager.save_profile()

## One skin on everything there is to carry: a Mythic one is for all of them.
static func wear_all(skin_id: String) -> void:
	var p := profile()
	if not p.get("weapon_skins") is Dictionary:
		p["weapon_skins"] = {}
	for wid: String in WeaponDB.WEAPONS:
		p["weapon_skins"][wid] = skin_id
	GameConfig.settings_changed.emit()
	MatchManager.save_profile()

static func universal(skin_id: String) -> bool:
	return skins().get(skin_id, {}).get("universal", false)

## Something Mythic of the player's: a skin, a trail, a kill effect, a reticle or a banner.
static func mythic_open(kind: String, id: String) -> bool:
	return MythicCatalog.owns(profile(), kind, id)

## The trail, the kill effect or the banner that is on, "" for none.
static func mythic_on(kind: String) -> String:
	return MythicCatalog.worn(profile()).get(kind, "")

static func wear_mythic(kind: String, id: String) -> void:
	if MythicCatalog.equip(profile(), kind, id):
		GameConfig.settings_changed.emit()
		MatchManager.save_profile()

## What came from a pack comes off a weapon, and its finish shows.
static func take_off(wid: String) -> void:
	var worn: Variant = profile().get("weapon_skins")
	if worn is Dictionary and worn.erase(wid):
		MatchManager.save_profile()

## A weapon from the side. The butterfly's pictures lie with the interface's own.
static func pic(wid: String, skin_id: String = "carbon") -> Texture2D:
	var fin := skin_id if skin_id in WeaponDB.FINISHES else "carbon"
	if wid == "butterfly":
		for f: String in ["butterfly_" + fin, "butterfly"]:
			var t := UI.icon("res://assets/ui/weapons/%s.png" % f)
			if t != null:
				return t
	return UI.weapon_pic(wid, fin)

## The numbers of a weapon with what is on it and what its owner knows.
static func spec(wid: String, attach: Dictionary = {}, with_perks: Array = []) -> Dictionary:
	if script_of("classes") != null and WeaponDB.WEAPONS.has(wid):
		return script_of("classes").call("effective_spec", wid, attach, with_perks)
	var s: Dictionary = WeaponDB.get_spec(wid if WeaponDB.WEAPONS.has(wid) else "knife").duplicate()
	for aid: String in attach.values():
		if ATTACHMENTS.has(aid):
			var a: Dictionary = ATTACHMENTS[aid]
			s["mag_size"] = maxi(1, roundi(s["mag_size"] * float(a["mag_mult"])))
			s["reload_time"] *= a["reload_mult"]
			s["ads_time"] *= a["ads_mult"]
			s["recoil_pitch"] *= a["recoil_mult"]
	if "sleight" in with_perks:
		s["reload_time"] *= PERKS["sleight"]["reload_mult"]
		s["draw_block"] *= PERKS["sleight"]["swap_mult"]
	return s

const NUMBERS := [ # key, label, less is better, how it is written, for a blade too
	["mag_size", "Mag", false, "%d", false], ["reload_time", "Reload", true, "%.2f", false], ["ads_time", "ADS", true, "%.2f", false],
	["recoil_pitch", "Recoil", true, "%.1f", false], ["draw_block", "Swap", true, "%.2f", true], ["cycle_time", "Cycle", true, "%.2f", true],
	["damage_body", "Body", false, "%d", true], ["damage_head", "Head", false, "%d", true], ["move_speed_mult", "Move", false, "%d", true],
]
const ROOM := 1.45 # the scale of a bar reaches this far beyond the arsenal's own best and worst: what parts can do to it

## A weapon as a class carries it against the bare one: [{label, value, gain, share, bare, better}]. Longer is always better.
static func stats(wid: String, attach: Dictionary = {}, with_perks: Array = []) -> Array:
	var now := spec(wid, attach, with_perks)
	var bare := spec(wid)
	var slot := slot_of(wid)
	var out: Array = []
	for n: Array in NUMBERS:
		if slot == "melee" and not n[4]:
			continue
		var most := 0.0
		for other: String in arsenal(slot):
			most = maxf(most, float(spec(other)[n[0]]))
		var top := maxf(most * ROOM, 0.0001)
		var unit: float = {"recoil_pitch": rad_to_deg(1.0), "move_speed_mult": 100.0}.get(n[0], 1.0)
		var a := float(now[n[0]])
		var b := float(bare[n[0]])
		var d := (a - b) * unit
		out.append({"label": n[1], "value": _written(n[3], a * unit), "gain": "" if absf(d) < 0.005 else ("+" if d > 0.0 else "-") + _written(n[3], absf(d)),
			"share": 1.0 - a / top if n[2] else a / top, "bare": 1.0 - b / top if n[2] else b / top,
			"better": 0 if absf(d) < 0.005 else (1 if (d < 0.0) == n[2] else -1)})
	return out

static func _written(how: String, v: float) -> String:
	return how % (roundi(v) if how == "%d" else v)

# ---------- classes ----------

static func classes() -> Array:
	var p := profile()
	var s: Variant = script_of("classes")
	if s != null:
		var kept: Variant = s.call("ensure_classes", p)
		if kept is Array:
			return kept
		for key: String in ["classes", "loadout_classes", "custom_classes"]:
			if p.get(key) is Array:
				return p[key]
	if _mem["classes"].is_empty():
		_mem["classes"] = CLASSES.map(func(c: Array) -> Dictionary:
			return {"name": c[0], "primary": c[1], "secondary": c[2], "melee": "knife", "perk1": c[3], "perk2": c[4],
				"attachments": {"primary": {"mag": "", "laser": ""}, "secondary": {"mag": "", "laser": ""}}})
	return _mem["classes"]

static func _active_key(p: Dictionary) -> String:
	for key: String in ["active_class", "class_index", "active_class_index"]:
		if p.has(key):
			return key
	return ""

static func active_class() -> int:
	var p := profile()
	var key := _active_key(p)
	return clampi(int(p[key]) if key != "" else int(_mem["active"]), 0, maxi(classes().size() - 1, 0))

static func set_active_class(i: int) -> void:
	var p := profile()
	classes()
	var key := _active_key(p)
	if key != "":
		p[key] = i
	_mem["active"] = i
	tell_class()

static func class_now() -> Dictionary:
	return classes()[active_class()]

## The parts on a class's primary or secondary: {mag, laser}. A blade has none.
static func parts(c: Dictionary, slot: String) -> Dictionary:
	return (c.get("attachments", {}) as Dictionary).get(slot, {"mag": "", "laser": ""})

static func class_perks(c: Dictionary) -> Array:
	return [str(c.get("perk1", "")), str(c.get("perk2", ""))]

## The class has changed: the match code keeps it and tells the host.
static func tell_class() -> void:
	if MatchManager.has_method("select_class"):
		MatchManager.call("select_class", MatchManager.local_id, active_class(), class_now())
	else:
		MatchManager.save_profile()

# ---------- the account: it takes up by itself whatever is saved ----------

static func account() -> Node:
	return (Engine.get_main_loop() as SceneTree).root.get_node_or_null("AccountManager")

static func signed_in() -> bool:
	return account() != null and account().call("is_logged_in")

static func player_name() -> String:
	return str(account().call("current_username")) if signed_in() else GameConfig.player_name

## [word, colour]: how the account stands with the cloud.
static func sync_state() -> Array:
	if not signed_in():
		return ["OFFLINE", UI.DIM]
	var s := str(account().call("get_status")).to_lower()
	if "error" in s or "fail" in s or "offline" in s or "unreach" in s:
		return ["NOT SYNCED", UI.DANGER]
	if "syncing" in s or "saving" in s or "loading" in s or "busy" in s or "pending" in s:
		return ["SYNCING", UI.MUTED]
	return ["SYNCED", GOOD]

# ---------- small helpers of the screens ----------

## A weapon's kills as a bar with a notch where each part opens, and the part under it, `wide`: lit once it is open. The
## knife's leads to the one that folds.
static func draw_notches(ci: CanvasItem, r: Rect2, wid: String, t: float, wide: float = 40.0) -> void:
	var got := flying_kills() if wid == "knife" else kills(wid)
	var goals := {"butterfly": butterfly_kills()} if wid == "knife" else {}
	if slot_of(wid) != "melee":
		for a: String in attachments():
			goals[a] = int(attachments()[a]["unlock_kills"])
	var most := float(goals.values().max()) if not goals.is_empty() else 1.0
	ci.draw_rect(r, Color(1, 1, 1, 0.12))
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(got * t / most, 0.0, 1.0), r.size.y)), UI.TEXT)
	for a: String in goals:
		var on: bool = attachment_open(wid, a) if a != "butterfly" else butterfly_open()
		var x: float = r.position.x + r.size.x * float(goals[a]) / most
		var at := clampf(x - wide * 0.5, r.position.x, r.end.x - wide)
		var box := Rect2(at, r.end.y + 6, wide, wide * 0.55)
		ci.draw_rect(Rect2(minf(x - 1.0, r.end.x - 2.0), r.position.y - 3, 2, r.size.y + 6), UI.ACCENT if on else Color(UI.TEXT, 0.5))
		if a == "butterfly":
			draw_knife(ci, box.grow_side(SIDE_LEFT, wide * 1.2), 1.1 if on else 0.4)
		else:
			Glyphs.draw_part(ci, a, box, 1.1 if on else 0.4)
		UI.draw_num(ci, "num", Vector2(at, box.end.y + 14), str(goals[a]), 14, UI.ACCENT if on else UI.MUTED, HORIZONTAL_ALIGNMENT_RIGHT if x + 1.0 > r.end.x else HORIZONTAL_ALIGNMENT_CENTER, wide)

## The knife that folds: its picture, or its outline while there is none.
static func draw_knife(ci: CanvasItem, box: Rect2, lit: float) -> void:
	if pic("butterfly") != null:
		PageLoadout.draw_fit(ci, pic("butterfly"), box, Color(lit, lit, lit))
	else:
		Glyphs.draw(ci, "butterfly", box.get_center(), minf(box.size.y * 0.6, box.size.x * 0.13), Color(UI.TEXT, minf(lit, 1.0) * 0.8))

## The first of these sounds the game has. A screen can ask for one that is still to be recorded.
static func sound(keys: Array, db: float = -8.0) -> void:
	for k: String in keys:
		if AudioManager.has_event(k):
			AudioManager.play_2d(k, db)
			return

## The size at which a text fits a width: `size` or less.
static func fit(kind: String, text: String, size: int, width: float) -> int:
	while size > 10 and UI.text_w(kind, text, size) > width:
		size -= 1
	return size

## UI.draw_text for words that come from somewhere else: smaller if they are long, cut if they are longer still.
static func draw_fit(ci: CanvasItem, kind: String, pos: Vector2, text: String, size: int, color: Color, width: float, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	UI.draw_text(ci, kind, pos, text, fit(kind, text, size, width), color, align, width)
