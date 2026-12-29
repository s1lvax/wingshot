class_name LoadoutDB
extends RefCounted
## Classes: the guns, attachments and perks a player takes into every mode. What there is to choose from, the five
## classes in the profile, what a class may hold, and what it does to a weapon's numbers. Schemas: docs/CONTRACT-wave2.md

const ATTACHMENTS := {
	"fast_mag": {"name": "Fast Mag", "slot": "mag", "unlock_kills": 25, "desc": "-20% mag size, 35% faster reload",
		"mag_mult": 0.80, "reload_mult": 0.65, "ads_mult": 1.0, "recoil_mult": 1.0},
	"ext_mag": {"name": "Extended Mag", "slot": "mag", "unlock_kills": 50, "desc": "+45% mag size, 40% slower reload",
		"mag_mult": 1.45, "reload_mult": 1.40, "ads_mult": 1.0, "recoil_mult": 1.0},
	"laser": {"name": "Tactical Laser", "slot": "laser", "unlock_kills": 100, "desc": "22% faster ADS, +28% gun kick",
		"mag_mult": 1.0, "reload_mult": 1.0, "ads_mult": 0.78, "recoil_mult": 1.28},
}
const PERKS := {
	"sleight": {"name": "Sleight", "slot": "mobility", "desc": "25% faster reload, 20% faster swap", "reload_mult": 0.75, "swap_mult": 0.80},
	"ghoststep": {"name": "Ghoststep", "slot": "mobility", "desc": "Quieter footsteps, +12% ADS/crouch speed", "footstep_db": -8.0, "ads_move_mult": 1.12},
	"overclock": {"name": "Overclock", "slot": "mobility", "desc": "25% faster thruster recharge", "boost_regen_mult": 1.25},
	"scavenger": {"name": "Scavenger", "slot": "combat", "desc": "+25 HP & +1 mag on kill", "heal_on_kill": 25, "refill_mag_on_kill": true},
	"deadeye": {"name": "Deadeye", "slot": "combat", "desc": "30% less sway & aim punch, +35% breath", "sway_mult": 0.70, "breath_mult": 1.35, "punch_mult": 0.70},
	"tracker": {"name": "Tracker", "slot": "combat", "desc": "Hits reveal enemy for 2.0 s", "reveal_sec": 2.0},
}
const PERK_SLOTS := {"perk1": "mobility", "perk2": "combat"}
const GUN_SLOTS := ["primary", "secondary"]
const PART_SLOTS := ["mag", "laser"]
## What a player without any of it has: every key effective_spec() adds to a weapon's own.
const PLAIN := {"swap_mult": 1.0, "recoil_mult": 1.0, "sway_mult": 1.0, "breath_mult": 1.0, "punch_mult": 1.0, "ads_move_mult": 1.0, "boost_regen_mult": 1.0,
	"footstep_db": 0.0, "heal_on_kill": 0, "refill_mag_on_kill": false, "reveal_sec": 0.0}
const NAME_MAX := 16
const LEGACY_NAMES := ["Recon", "Rusher", "Scout", "Marksman", "Ghost", "Custom 5"]

static func default_classes() -> Array:
	return [
		_preset("Loadout 1", "peregrine", "shrike", "sleight", "tracker"),
		_preset("Loadout 2", "merlin", "shrike", "overclock", "scavenger"),
		_preset("Loadout 3", "peregrine", "shrike", "ghoststep", "deadeye"),
		_preset("Loadout 4", "merlin", "shrike", "ghoststep", "tracker"),
		_preset("Loadout 5", "peregrine", "shrike", "sleight", "scavenger"),
	]

static func _preset(p_name: String, primary: String, secondary: String, perk1: String, perk2: String) -> Dictionary:
	return {"name": p_name, "primary": primary, "secondary": secondary, "melee": "knife",
		"attachments": {"primary": {"mag": "", "laser": ""}, "secondary": {"mag": "", "laser": ""}}, "perk1": perk1, "perk2": perk2}

## The classes in profile["classes"], made whole in place: a screen may keep hold of the array and of each class in it.
## profile["active_class"] is the number of the one in use.
static func ensure_classes(profile: Dictionary) -> Array:
	if not profile.get("classes") is Array:
		profile["classes"] = []
	var classes: Array = profile["classes"]
	var presets := default_classes()
	for i in presets.size():
		if i >= classes.size():
			classes.append(presets[i])
		elif not classes[i] is Dictionary:
			classes[i] = presets[i]
		else:
			_complete(classes[i], presets[i])
			var nm := str((classes[i] as Dictionary).get("name", "")).strip_edges()
			if nm == "" or nm in LEGACY_NAMES:
				classes[i]["name"] = "Loadout %d" % (i + 1)
	var at: Variant = profile.get("active_class")
	profile["active_class"] = clampi(int(at), 0, classes.size() - 1) if at is int or at is float else 0
	return classes

static func _complete(what: Dictionary, like: Dictionary) -> void:
	for k: String in like:
		if typeof(what.get(k)) != typeof(like[k]):
			what[k] = like[k]
		elif like[k] is Dictionary:
			_complete(what[k], like[k])

static func get_active_class(profile: Dictionary) -> Dictionary:
	var classes := ensure_classes(profile)
	return classes[profile["active_class"]]

## A class with only what there is and what fits, as a copy: a wrong gun gives way to the first preset's, a wrong part or
## perk to none. `check_locks`: also without what the profile has not opened yet (a host cannot know that of its guests).
static func sanitize_class(raw: Dictionary, profile: Dictionary, check_locks: bool = true) -> Dictionary:
	var out: Dictionary = default_classes()[0]
	var called := str(raw.get("name", "")).strip_escapes().strip_edges().left(NAME_MAX)
	out["name"] = called if called != "" else "Class"
	for slot: String in GUN_SLOTS:
		var gun: Variant = raw.get(slot)
		if gun is String and WeaponDB.WEAPONS.get(gun, {}).get("slot") == slot and (not check_locks or Progression.is_weapon_unlocked(profile, gun)):
			out[slot] = gun
		for part: String in PART_SLOTS:
			var id: Variant = _dict(_dict(raw.get("attachments")).get(slot)).get(part)
			if id is String and ATTACHMENTS.get(id, {}).get("slot") == part and (not check_locks or Progression.is_attachment_unlocked(profile, out[slot], id)):
				out["attachments"][slot][part] = id
	if raw.get("melee") is String and raw["melee"] == "butterfly" and (not check_locks or Progression.is_butterfly_unlocked(profile)):
		out["melee"] = "butterfly"
	for key: String in PERK_SLOTS:
		var perk_id: Variant = raw.get(key)
		out[key] = perk_id if perk_id is String and PERKS.get(perk_id, {}).get("slot") == PERK_SLOTS[key] else ""
	return out

static func _dict(v: Variant) -> Dictionary:
	return v if v is Dictionary else {}

## The blade in the hand for a class's choice: the Butterfly as soon as the arsenal has it, the Karambit until then.
static func blade(melee: String) -> String:
	return melee if WeaponDB.WEAPONS.has(melee) else "knife"

## A weapon's numbers with what is on it ({mag, laser}) and what its owner knows ([perk1, perk2]): a copy of its entry in
## WeaponDB with PLAIN's keys, "attachments" and "perks" added.
static func effective_spec(weapon_id: String, attach_dict: Dictionary, perks_arr: Array) -> Dictionary:
	var spec: Dictionary = WeaponDB.get_spec(blade(weapon_id) if weapon_id == "butterfly" else weapon_id).duplicate(true)
	spec.merge(PLAIN)
	spec["attachments"] = {"mag": "", "laser": ""}
	spec["perks"] = []
	var mult := {}
	var from: Array[Dictionary] = []
	for part: String in PART_SLOTS:
		var id: Variant = attach_dict.get(part)
		if id is String and ATTACHMENTS.get(id, {}).get("slot") == part and spec["slot"] != "melee":
			spec["attachments"][part] = id
			from.append(ATTACHMENTS[id])
	for id: Variant in perks_arr:
		if id is String and PERKS.has(id) and id not in spec["perks"]:
			spec["perks"].append(id)
			from.append(PERKS[id])
	for f: Dictionary in from:
		for k: String in f:
			if k.ends_with("_mult"):
				mult[k] = float(mult.get(k, 1.0)) * float(f[k])
			elif PLAIN.has(k):
				spec[k] = f[k]
	for k: String in mult:
		if PLAIN.has(k):
			spec[k] = mult[k]
	spec["mag_size"] = maxi(1, roundi(int(spec["mag_size"]) * float(mult.get("mag_mult", 1.0))))
	for k: String in ["reload_time", "reload_start", "reload_shell", "reload_end"]: # (the last three: shell by shell)
		if spec.has(k):
			spec[k] *= float(mult.get("reload_mult", 1.0))
	spec["ads_time"] *= float(mult.get("ads_mult", 1.0))
	spec["draw_block"] *= float(spec["swap_mult"])
	for numbers: Dictionary in [spec, spec.get("charged", {})]:
		for k: String in ["recoil_pitch", "recoil_yaw"]:
			if numbers.has(k):
				numbers[k] *= float(spec["recoil_mult"])
	return spec

## What a player's perks say about one of PLAIN's keys.
static func perk(perks: Array, key: String) -> Variant:
	for id: Variant in perks:
		if id is String and PERKS.get(id, {}).has(key):
			return PERKS[id][key]
	return PLAIN[key]
