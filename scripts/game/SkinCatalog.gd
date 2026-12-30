class_name SkinCatalog
extends RefCounted
## Weapon skins: the three finishes that a weapon's own kills open, nine more out of packs, five Mythic ones that move, the
## packs themselves, and the paint that puts a skin on a model. A skin belongs to one weapon, "merlin:solar"; a Mythic one is
## `universal`: opened once it is there for all twelve (MythicCatalog). Schemas: docs/CONTRACT-wave2.md

const RARITY_COLORS := {"common": Color("#a9b0b4"), "rare": Color("#4c94dc"), "epic": Color("#a468e0"), "legendary": Color("#ffae2e"), "mythic": Color("#ff2e63")}
const REFUNDS := {"common": 100, "rare": 250, "epic": 500, "legendary": 1000, "mythic": 2500} # XP for what the player already has

## pattern_id: 0 plain, 1 bars, 2 veins, 3 lines, 4 patina, 5 broken glass, 6 splinters, 7 tiles, 8 rays, 9 curtains;
## Mythic, and moving: 10 dark matter, 11 mended porcelain, 12 a core that heats with its owner's kills, 13 forged ripples, 14 opal
const SKINS := {
	"carbon": {"name": "Carbon", "rarity": "common", "source": "mastery", "base_color": Color("#2c2f33"), "accent_color": Color("#ffae2e"),
		"metallic": 0.60, "roughness": 0.55, "pattern_id": 0, "emission_strength": 0.0},
	"gilt": {"name": "Gilt", "rarity": "rare", "source": "mastery", "base_color": Color("#c9a24a"), "accent_color": Color("#f4ead0"),
		"metallic": 1.0, "roughness": 0.28, "pattern_id": 0, "emission_strength": 0.0},
	"ember": {"name": "Ember", "rarity": "epic", "source": "mastery", "base_color": Color("#b5492c"), "accent_color": Color("#ff9a3c"),
		"metallic": 0.85, "roughness": 0.42, "pattern_id": 0, "emission_strength": 0.0},
	"hazard": {"name": "Hazard", "rarity": "common", "source": "pack", "base_color": Color("#c99a1e"), "accent_color": Color("#17181a"),
		"metallic": 0.10, "roughness": 0.60, "pattern_id": 1, "emission_strength": 0.0},
	"ivory": {"name": "Ivory", "rarity": "common", "source": "pack", "base_color": Color("#d9d0bb"), "accent_color": Color("#7c6a4c"),
		"metallic": 0.0, "roughness": 0.42, "pattern_id": 2, "emission_strength": 0.0},
	"cobalt": {"name": "Cobalt", "rarity": "rare", "source": "pack", "base_color": Color("#23509f"), "accent_color": Color("#bcd3f2"),
		"metallic": 0.95, "roughness": 0.30, "pattern_id": 3, "emission_strength": 0.0},
	"relic": {"name": "Relic", "rarity": "rare", "source": "pack", "base_color": Color("#55705f"), "accent_color": Color("#b98a4e"),
		"metallic": 0.55, "roughness": 0.62, "pattern_id": 4, "emission_strength": 0.0},
	"obsidian": {"name": "Obsidian", "rarity": "epic", "source": "pack", "base_color": Color("#1a1822"), "accent_color": Color("#8f78d8"),
		"metallic": 0.20, "roughness": 0.10, "pattern_id": 5, "emission_strength": 0.5},
	"crimson": {"name": "Crimson", "rarity": "epic", "source": "pack", "base_color": Color("#7d1524"), "accent_color": Color("#e8d9c6"),
		"metallic": 0.45, "roughness": 0.34, "pattern_id": 6, "emission_strength": 0.0},
	"azulejo": {"name": "Azulejo", "rarity": "legendary", "source": "pack", "base_color": Color("#e9e8e1"), "accent_color": Color("#265caa"),
		"metallic": 0.0, "roughness": 0.14, "pattern_id": 7, "emission_strength": 0.0},
	"solar": {"name": "Solar", "rarity": "legendary", "source": "pack", "base_color": Color("#e08a1c"), "accent_color": Color("#fff0b8"),
		"metallic": 0.95, "roughness": 0.26, "pattern_id": 8, "emission_strength": 1.2},
	"aurora": {"name": "Aurora", "rarity": "legendary", "source": "pack", "base_color": Color("#1b5660"), "accent_color": Color("#8ff0c2"),
		"metallic": 0.90, "roughness": 0.20, "pattern_id": 9, "emission_strength": 0.6},
	"void": {"name": "Dark Matter", "rarity": "mythic", "source": "pack", "base_color": Color("#0d0818"), "accent_color": Color("#a64dff"),
		"metallic": 0.90, "roughness": 0.16, "pattern_id": 10, "emission_strength": 1.0, "universal": true},
	"kintsugi": {"name": "Kintsugi Azulejo", "rarity": "mythic", "source": "pack", "base_color": Color("#efe8d6"), "accent_color": Color("#1c4aa6"),
		"metallic": 0.0, "roughness": 0.10, "pattern_id": 11, "emission_strength": 1.0, "universal": true},
	"reactive": {"name": "Reactive Core", "rarity": "mythic", "source": "pack", "base_color": Color("#3b4048"), "accent_color": Color("#35dcff"),
		"metallic": 0.95, "roughness": 0.34, "pattern_id": 12, "emission_strength": 1.0, "universal": true},
	"damascus": {"name": "Liquid Damascus", "rarity": "mythic", "source": "pack", "base_color": Color("#141316"), "accent_color": Color("#e0a63c"),
		"metallic": 1.0, "roughness": 0.24, "pattern_id": 13, "emission_strength": 1.0, "universal": true},
	"prismatic": {"name": "Prismatic Titanium", "rarity": "mythic", "source": "pack", "base_color": Color("#c9d2e4"), "accent_color": Color("#8fe3ff"),
		"metallic": 1.0, "roughness": 0.15, "pattern_id": 14, "emission_strength": 1.0, "universal": true},
}
## `weights`: how often each rarity comes, out of their sum.
const PACK_TIERS := {
	"field": {"name": "Field Pack", "desc": "3 skins", "accent": Color("#8fae7a"), "weights": {"common": 70, "rare": 24, "epic": 5, "legendary": 1}},
	"tactical": {"name": "Tactical Pack", "desc": "3 skins, better odds", "accent": Color("#4c94dc"), "weights": {"common": 40, "rare": 42, "epic": 14, "legendary": 4}},
	"apex": {"name": "Apex Pack", "desc": "3 skins, rare or better", "accent": Color("#c2497a"), "weights": {"common": 0, "rare": 89, "epic": 76, "legendary": 32, "mythic": 3}},
	"vault": {"name": "Prestige Vault", "desc": "3 items, epic or better", "accent": Color("#ff2e63"), "weights": {"common": 0, "rare": 0, "epic": 15, "legendary": 55, "mythic": 30}},
}
const PACK_ITEMS := 3

const GLOWING := ["part_fins", "part_core", "part_cell"] # the Fagulha drives the light of these through their own material
const OWN := &"skin_own" # meta of a painted mesh: surface -> the override it had before
const HEATS := &"skin_heats" # meta of a model in Reactive Core: the materials that feed() tells of kills

static var _moving: Array[WeakRef] = [] # the materials in Mythic paint, wherever they are: they stand still with reduce_motion

static func objective_for(weapon_id: String, skin_id: String) -> Dictionary:
	if skin_id == "carbon" or not SKINS.has(skin_id):
		return {}
	var spec: Dictionary = WeaponDB.WEAPONS.get(weapon_id, {})
	var is_melee := str(spec.get("slot", "")) == "melee"
	var is_sniper := str(spec.get("category", "")) == "sniper"
	var is_precision := str(spec.get("category", "")) == "precision"
	match skin_id:
		"hazard": return {"stat": "ground", "need": 10 if is_melee else 20, "label": "GROUND KILLS"}
		"ivory": return {"stat": "kills", "need": 15 if is_melee else 35, "label": "KILLS"}
		"cobalt": return {"stat": "slide", "need": 8 if is_melee else 15, "label": "SLIDE KILLS"}
		"relic":
			return {"stat": "flying", "need": 10, "label": "FLYING KILLS"} if is_melee else {"stat": "headshot", "need": 20, "label": "HEADSHOTS"}
		"gilt", "ember":
			for step: Array in WeaponDB.MASTERY.get(weapon_id, []):
				if step[0] == skin_id:
					return {"stat": "mastery", "need": int(step[1]), "label": "KILLS"}
			return {}
		"obsidian":
			if is_melee:
				return {"stat": "slide", "need": 15, "label": "SLIDE KILLS"}
			return {"stat": "quickscope", "need": 15, "label": "QUICKSCOPE KILLS"} if is_sniper else {"stat": "headshot", "need": 35, "label": "HEADSHOTS"}
		"crimson":
			if is_melee:
				return {"stat": "kills", "need": 40, "label": "KILLS"}
			return {"stat": "longshot", "need": 10, "label": "LONGSHOT KILLS"} if (is_sniper or is_precision) else {"stat": "headshot", "need": 30, "label": "HEADSHOTS"}
		"azulejo": return {"stat": "wallrun", "need": 8 if is_melee else 15, "label": "WALL-RUN KILLS"}
		"solar": return {"stat": "aerial", "need": 10 if is_melee else 20, "label": "AERIAL KILLS"}
		"aurora":
			if is_melee:
				return {"stat": "flying", "need": 15, "label": "FLYING KILLS"}
			return {"stat": "noscope", "need": 15, "label": "NO-SCOPE KILLS"} if is_sniper else {"stat": "aerial", "need": 25, "label": "AERIAL KILLS"}
	return {}

static func objective_progress(profile: Dictionary, weapon_id: String, skin_id: String) -> Dictionary:
	if skin_id == "carbon":
		return {"stat": "", "label": "", "have": 0, "need": 0, "done": true}
	var obj := objective_for(weapon_id, skin_id)
	if obj.is_empty():
		return {"stat": "", "label": "", "have": 0, "need": 0, "done": false}
	var stat: String = obj["stat"]
	var need: int = int(obj["need"])
	var have: int = Progression.weapon_kills(profile, weapon_id) if stat == "mastery" else Progression.weapon_stat(profile, weapon_id, stat)
	return {"stat": stat, "label": obj["label"], "have": have, "need": need, "done": have >= need}

static func objective_text(profile: Dictionary, weapon_id: String, skin_id: String) -> String:
	var p := objective_progress(profile, weapon_id, skin_id)
	if int(p["need"]) <= 0:
		return ""
	return "%d / %d %s" % [mini(int(p["have"]), int(p["need"])), int(p["need"]), str(p["label"])]

static func is_unlocked(profile: Dictionary, weapon_id: String, skin_id: String) -> bool:
	if not SKINS.has(skin_id):
		return false
	if skin_id == "carbon" or Progression.is_unlock_all(profile):
		return true
	if is_universal(skin_id):
		return MythicCatalog.owns(profile, "skin", skin_id)
	if is_pack_skin(skin_id):
		var have: Variant = profile.get("unlocked_skins")
		if have is Array and "%s:%s" % [weapon_id, skin_id] in have:
			return true
	return bool(objective_progress(profile, weapon_id, skin_id)["done"])

## The pack skin put on a weapon (profile["weapon_skins"]) if it is open, "" when its mastery finish shows.
static func worn(profile: Dictionary, weapon_id: String) -> String:
	var on: Variant = profile.get("weapon_skins")
	var skin: Variant = on.get(weapon_id) if on is Dictionary else null
	return skin if skin is String and is_pack_skin(skin) and is_unlocked(profile, weapon_id, skin) else ""

static func is_pack_skin(skin_id: String) -> bool:
	return SKINS.get(skin_id, {}).get("source") == "pack"

## Opened once, it is there for every weapon.
static func is_universal(skin_id: String) -> bool:
	return SKINS.get(skin_id, {}).get("universal", false)

## Opens one pack: {ok, tier, items, error}. What is new goes into profile["unlocked_skins"], or what is Mythic into
## profile["unlocked_mythics"]; the rest comes back as XP. An item's `weapon_id` is "" when it is for all of them.
static func open_pack(profile: Dictionary, tier: String, rng: RandomNumberGenerator = null) -> Dictionary:
	Progression.ensure(profile)
	if not PACK_TIERS.has(tier) or profile["packs"][tier] <= 0:
		return {"ok": false, "tier": tier, "items": [], "error": "No packs" if PACK_TIERS.has(tier) else "No such pack"}
	if rng == null:
		rng = RandomNumberGenerator.new() # (seeds itself)
	profile["packs"][tier] -= 1
	var weights: Dictionary = PACK_TIERS[tier]["weights"]
	var items: Array = []
	for i in PACK_ITEMS:
		var rarity: String = weights.keys()[rng.rand_weighted(PackedFloat32Array(weights.values()))]
		if rarity == "mythic": # any of them: a skin, a trail, a kill effect, a reticle, a banner
			var key: String = MythicCatalog.all()[rng.randi() % MythicCatalog.all().size()]
			var kind := key.get_slice(":", 0)
			var id := key.get_slice(":", 1)
			var had := MythicCatalog.owns(profile, kind, id)
			if had:
				Progression.award_xp(profile, REFUNDS[rarity], "duplicate")
			else:
				profile["unlocked_mythics"].append(key)
			items.append({"kind": kind, "id": id, "name": MythicCatalog.about(kind, id)["name"], "rarity": rarity, "weapon_id": "", "color": RARITY_COLORS[rarity],
				"duplicate": had, "xp_refund": REFUNDS[rarity] if had else 0})
			continue
		var skins := SKINS.keys().filter(func(s: String) -> bool: return is_pack_skin(s) and SKINS[s]["rarity"] == rarity)
		var skin: String = skins[rng.randi() % skins.size()]
		var weapon: String = WeaponDB.WEAPONS.keys()[rng.randi() % WeaponDB.WEAPONS.size()]
		var again := is_unlocked(profile, weapon, skin)
		if again:
			Progression.award_xp(profile, REFUNDS[rarity], "duplicate")
		else:
			profile["unlocked_skins"].append("%s:%s" % [weapon, skin])
		items.append({"kind": "skin", "id": skin, "name": SKINS[skin]["name"], "rarity": rarity, "weapon_id": weapon, "color": RARITY_COLORS[rarity],
			"duplicate": again, "xp_refund": REFUNDS[rarity] if again else 0})
	return {"ok": true, "tier": tier, "items": items, "error": ""}

## Paints every mesh under `root` in a skin; "carbon" (or no such skin) gives them back their own materials. A model that
## is baked in that finish already (peregrine_gilt.glb) stays as it is, and so do glass and the parts in GLOWING.
## `glare`: 1 for the interface's own stage, whose pictures bear more of a Mythic paint's light than those of a map.
static func apply_skin(root: Node, skin_id: String, glare: float = 0.3) -> void:
	var meshes := root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		meshes.append(root)
	root.remove_meta(HEATS)
	var painted := {} # a material of the weapon -> the same in this skin: its parts go on sharing one
	var long := 0.0
	for mesh: MeshInstance3D in meshes:
		long = maxf(long, mesh.get_aabb().get_longest_axis_size())
	for mesh: MeshInstance3D in meshes:
		if mesh.has_meta(OWN):
			var own: Dictionary = mesh.get_meta(OWN)
			for s: int in own:
				mesh.set_surface_override_material(s, own[s])
			mesh.remove_meta(OWN)
		if skin_id == "carbon" or not SKINS.has(skin_id) or String(mesh.name) in GLOWING:
			continue
		var had := {}
		for s in mesh.get_surface_override_material_count():
			var m := mesh.get_active_material(s) as BaseMaterial3D
			if m == null or m.albedo_texture == null or m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or m.resource_name.ends_with("_" + skin_id):
				continue
			if not painted.has(m):
				painted[m] = _paint(m, SKINS[skin_id])
				painted[m].set_shader_parameter("unit", clampf(long * 0.14, 0.055 if is_universal(skin_id) else 0.08, 0.16)) # (a sidearm takes a smaller pattern than a rifle)
				painted[m].set_shader_parameter("glare", glare)
			had[s] = mesh.get_surface_override_material(s)
			mesh.set_surface_override_material(s, painted[m])
		if not had.is_empty():
			mesh.set_meta(OWN, had)
			mesh.set_instance_shader_parameter("part_at", WeaponView.local_xform(root, mesh).origin if mesh != root else Vector3.ZERO)
	if skin_id == "void":
		for p: ShaderMaterial in painted.values():
			p.set_shader_parameter("heart", _heart(root))
	if skin_id == "reactive":
		root.set_meta(HEATS, painted.values())
	if is_universal(skin_id):
		if not GameConfig.settings_changed.is_connected(_hold_still):
			GameConfig.settings_changed.connect(_hold_still)
		_moving.append_array(painted.values().map(func(p: ShaderMaterial) -> WeakRef: return weakref(p)))
		_hold_still()

## Where in a weapon Dark Matter has its hole: over the magazine of a gun, in the middle of a blade. Not so in the Karambit,
## which is curved, the XM-9 Rail, which has its cell there, and the TAC-15: each is known by a part that only it has.
const HEARTS := {"anchor_ring": Vector3(0.0, -0.002, -0.082), "part_cell": Vector3(0.0, 0.060, 0.008), "part_carriage": Vector3(0.0, 0.052, -0.040)}

static func _heart(root: Node) -> Vector3:
	for part: String in HEARTS:
		if root.find_child(part, true, false) != null:
			return HEARTS[part]
	var at := {}
	for n: String in ["anchor_mag", "anchor_muzzle", "anchor_trigger", "anchor_tip"]:
		var node := root.find_child(n, true, false) as Node3D
		at[n] = WeaponView.local_xform(root, node).origin if node != null else Vector3.ZERO
	if at["anchor_tip"] != Vector3.ZERO:
		return at["anchor_trigger"].lerp(at["anchor_tip"], 0.5)
	return Vector3(0.0, (at["anchor_mag"].y + at["anchor_muzzle"].y) * 0.5, at["anchor_mag"].z if at["anchor_mag"].z < 0.0 else -0.10)

## The Mythic paint keeps swirling unless static_cosmetics is turned on.
static func _hold_still() -> void:
	_moving = _moving.filter(func(w: WeakRef) -> bool: return w.get_ref() != null)
	var scale := 0.0 if GameConfig.static_cosmetics else 1.0
	for w in _moving:
		(w.get_ref() as ShaderMaterial).set_shader_parameter("motion_scale", scale)

## Tells a model in Reactive Core how many its owner has killed in this life. Any other skin has no use for it.
static func feed(root: Node, streak: float) -> void:
	if is_instance_valid(root) and root.has_meta(HEATS):
		for p: ShaderMaterial in root.get_meta(HEATS):
			p.set_shader_parameter("killstreak", streak)

## The kills to show a Reactive Core with where nobody is playing: it warms up, burns, and cools down again (every 15 s).
static func showcase(sec: float) -> float:
	const STEPS := [0.0, 3.6, 7.0, 12.0]
	var x := fposmod(sec, 15.0) / 3.75
	return lerpf(STEPS[int(x) % 4], STEPS[(int(x) + 1) % 4], smoothstep(0.62, 1.0, fposmod(x, 1.0)))

## The skin's paint over a material's own maps (a glTF's: roughness in green, metal in blue): no picture is added.
static func _paint(m: BaseMaterial3D, skin: Dictionary) -> ShaderMaterial:
	var p := ShaderMaterial.new()
	p.shader = load("res://shaders/weapon_skin.gdshader")
	var maps := {"albedo_map": m.albedo_texture, "normal_map": m.normal_texture if m.normal_enabled else null, "rough_map": m.roughness_texture,
		"metal_map": m.metallic_texture, "ao_map": m.ao_texture if m.ao_enabled else null, "glow_map": m.emission_texture if m.emission_enabled else null}
	for k: String in maps:
		if maps[k] != null:
			p.set_shader_parameter(k, maps[k])
	p.set_shader_parameter("own", Vector4(m.roughness, m.metallic, m.normal_scale, m.emission_energy_multiplier))
	for k: String in ["base_color", "accent_color", "metallic", "roughness", "pattern_id", "emission_strength"]:
		p.set_shader_parameter(k, skin[k])
	return p
