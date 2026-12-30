class_name MythicCatalog
extends RefCounted
## What is Mythic and is not paint: bullet trails, kill effects, scope reticles and banners. Each opens once, for good and
## for every weapon, as the five Mythic skins do: "trail:void_ribbon", "skin:void" in profile["unlocked_mythics"]. A trail, a
## kill effect and a banner are put on in profile["mythic_equipped"] and everyone sees them (GameConfig.look); a reticle is
## chosen for each rifle like any other. None of them changes what a weapon does, or how well anybody is seen.
## Schemas: docs/CONTRACT-wave2.md

## `color` is the thing's own, `hot` where it burns brightest. `style`: how its shader draws it, from 1.
const TRAILS := {
	"void_ribbon": {"name": "Void Ribbon", "color": Color("#8b3dff"), "hot": Color("#ff4fc8"), "style": 1},
	"solar_arc": {"name": "Solar Gold Arc", "color": Color("#ff9a1f"), "hot": Color("#ffe9a3"), "style": 2},
	"plasma_storm": {"name": "Plasma Storm", "color": Color("#3a5bff"), "hot": Color("#6ff2ff"), "style": 3},
	"ember_wake": {"name": "Ember Wake", "color": Color("#ff2f1c"), "hot": Color("#fff0dc"), "style": 4},
}
const KILLS := {
	"void_dissolve": {"name": "Void Dissolve", "color": Color("#8b3dff"), "hot": Color("#ff4fc8"), "style": 1},
	"golden_ash": {"name": "Golden Ash", "color": Color("#ffb23d"), "hot": Color("#ffe9a3"), "style": 2},
	"arc_pulse": {"name": "Arc Pulse", "color": Color("#3a8bff"), "hot": Color("#8ff6ff"), "style": 3},
}
const RETICLES := {
	"void_halo": {"name": "Void Halo", "color": Color("#b56bff"), "hot": Color("#ff62d0"), "style": 1},
	"sovereign_gold": {"name": "Sovereign Gold", "color": Color("#ffbf47"), "hot": Color("#fff0c2"), "style": 2},
	"pulse_range": {"name": "Pulse Rangefinder", "color": Color("#3fe0ff"), "hot": Color("#d8fbff"), "style": 3},
}
const BANNERS := {
	"event_horizon": {"name": "Event Horizon", "color": Color("#a04dff"), "hot": Color("#ffb14a"), "style": 1},
	"sovereign_crest": {"name": "Sovereign Crest", "color": Color("#ffbf47"), "hot": Color("#fff0c2"), "style": 2},
	"obsidian_crown": {"name": "Obsidian Crown", "color": Color("#6f7cff"), "hot": Color("#ff5a7a"), "style": 3},
}
const TABLES := {"trail": TRAILS, "kill": KILLS, "reticle": RETICLES, "banner": BANNERS}
const KINDS := {"skin": "Weapon Skin", "trail": "Bullet Trail", "kill": "Kill Effect", "reticle": "Scope Reticle", "banner": "Banner"}
const WORN := ["trail", "kill", "banner"] # what is put on in profile["mythic_equipped"]

## Everything Mythic there is, as the profile writes it: "kind:id".
static func all() -> Array[String]:
	var out: Array[String] = []
	for skin: String in SkinCatalog.SKINS:
		if SkinCatalog.is_universal(skin):
			out.append("skin:" + skin)
	for kind: String in TABLES:
		for id: String in TABLES[kind]:
			out.append("%s:%s" % [kind, id])
	return out

## What a thing is called, its colours and its style; {} for one there is not.
static func about(kind: String, id: String) -> Dictionary:
	if kind == "skin":
		return SkinCatalog.SKINS[id] if SkinCatalog.is_universal(id) else {}
	return TABLES.get(kind, {}).get(id, {})

static func owns(profile: Dictionary, kind: String, id: String) -> bool:
	if about(kind, id).is_empty():
		return false
	var have: Variant = profile.get("unlocked_mythics")
	return Progression.is_unlock_all(profile) or (have is Array and "%s:%s" % [kind, id] in have)

## Puts on a trail, a kill effect or a banner that is the player's; "" takes it off. False if it cannot be.
static func equip(profile: Dictionary, kind: String, id: String) -> bool:
	if not kind in WORN or (id != "" and not owns(profile, kind, id)):
		return false
	Progression.ensure(profile)["mythic_equipped"][kind] = id
	return true

## What the profile has on and may wear: {trail, kill, banner}, without the empty ones.
static func worn(profile: Dictionary) -> Dictionary:
	var on := known(profile.get("mythic_equipped"))
	for kind: String in on.keys():
		if not owns(profile, kind, on[kind]):
			on.erase(kind)
	return on

## The same from another machine: only what exists counts, whatever was sent.
static func known(asked: Variant) -> Dictionary:
	var out := {}
	if asked is Dictionary:
		for kind: String in WORN:
			if asked.get(kind) is String and TABLES[kind].has(asked[kind]):
				out[kind] = asked[kind]
	return out

## The reticle a scope shows: the one asked for, or the plain one while a Mythic one is not the player's.
static func reticle(profile: Dictionary, asked: String) -> String:
	return asked if not RETICLES.has(asked) or owns(profile, "reticle", asked) else "mildot"

## What a player of the match has on of one kind (its entry in the table), {} for nothing.
static func of(id: String, kind: String) -> Dictionary:
	return about(kind, MatchManager.combatants.get(id, {}).get("mythic", {}).get(kind, ""))
