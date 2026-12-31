extends "res://tests/match_kit.gd"
## The Mythic tier: what it is worth, the vaults that bring it, the skins that are there for every weapon, the trails, kill
## effects, reticles and banners, how all of it is kept and told to the others, and where it shows.

const Wave2 := preload("res://tests/test_ui_wave2.gd") # (its window, and how it measures one)
const SKINS := ["void", "reactive", "damascus", "prismatic"]
const KINDS := {"skin": 4, "trail": 4, "kill": 3, "reticle": 3, "banner": 3}

static func _dice(p_seed: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = p_seed
	return rng

## A career at the top of its levels.
static func _top(more: Dictionary = {}) -> Dictionary:
	return Progression.ensure({"xp": 315650}.merged(more, true))

# ---------- the tier ----------

func test_what_mythic_is_worth() -> void:
	eq([SkinCatalog.RARITY_COLORS["mythic"], SkinCatalog.REFUNDS["mythic"]], [Color("#ff2e63"), 2500], "its colour and what a second one pays")
	eq([UIData.RARITIES[-1], UIData.rarity_color("mythic")], ["mythic", Color("#ff2e63")], "the interface has it on top")
	eq(SkinCatalog.SKINS.keys().filter(func(s: String) -> bool: return SkinCatalog.SKINS[s]["rarity"] == "mythic"), SKINS, "four skins")
	eq(SKINS.map(func(s: String) -> int: return SkinCatalog.SKINS[s]["pattern_id"]), [10, 12, 13, 14], "each with a pattern of its own")
	ok(SKINS.all(func(s: String) -> bool: return SkinCatalog.is_universal(s) and SkinCatalog.is_pack_skin(s)), "all out of packs, for every weapon")
	var by_kind := {}
	for key: String in MythicCatalog.all():
		var kind := key.get_slice(":", 0)
		by_kind[kind] = int(by_kind.get(kind, 0)) + 1
		var it := MythicCatalog.about(kind, key.get_slice(":", 1))
		ok(str(it.get("name", "")) != "" and not "—" in str(it["name"]), key + " has a name")
		ok(MythicCatalog.KINDS.has(kind), key + " is of a kind that has one too")
	eq(by_kind, KINDS, "what there is")
	eq([MythicCatalog.about("trail", "nothing"), MythicCatalog.about("skin", "solar"), MythicCatalog.about("hat", "void")], [{}, {}, {}], "and what there is not")

# ---------- vaults ----------

func test_every_prestige_brings_a_vault() -> void:
	eq(Progression.FIRST_PACKS["vault"], 0, "none to begin with")
	var p := _top()
	eq([p["packs"]["vault"], p["vault_claimed"], p["unlocked_mythics"], p["mythic_equipped"]], [0, 0, [], {"trail": "", "kill": "", "banner": ""}], "a career without a star")
	for star in range(1, 4):
		p["xp"] = 315650
		ok(Progression.prestige_up(p), "prestige %d" % star)
		eq([p["prestige"], p["vault_claimed"], p["packs"]["vault"], p["packs"]["apex"]], [star, star, star, star], "a vault and an apex pack with star %d" % star)
	ok(not Progression.prestige_up(p), "not from level 1")
	eq([p["prestige"], p["packs"]["vault"]], [3, 3], "and nothing for asking")

func test_old_stars_get_theirs_once() -> void:
	var ravn := Progression.ensure({"xp": 9000, "prestige": 1, "packs": {"field": 2, "tactical": 0, "apex": 3}}) # as 0.3.3 saved it
	eq([ravn["packs"], ravn["vault_claimed"]], [{"field": 2, "tactical": 0, "apex": 3, "vault": 1}, 1], "one star from before: one vault")
	ok(SkinCatalog.open_pack(ravn, "vault", _dice(1))["ok"], "which opens")
	for i in 3:
		Progression.ensure(ravn)
	Progression.award_xp(ravn, 500)
	eq([ravn["packs"]["vault"], ravn["vault_claimed"]], [0, 1], "and does not come back")
	eq(Progression.ensure({"prestige": 4, "vault_claimed": 1, "packs": {"vault": 2}})["packs"]["vault"], 5, "three stars that were not paid yet")
	eq(Progression.ensure({"prestige": 1, "vault_claimed": 3, "packs": {"vault": 2}})["packs"]["vault"], 2, "none is taken")
	var hurt := Progression.ensure({"prestige": 0, "vault_claimed": "many", "unlocked_mythics": {}, "mythic_equipped": ["void_ribbon"], "packs": {"vault": -2}})
	eq([hurt["vault_claimed"], hurt["unlocked_mythics"], hurt["mythic_equipped"], hurt["packs"]["vault"]], [0, [], {"trail": "", "kill": "", "banner": ""}, 0], "damaged fields are put right")

func test_the_apex_jackpot() -> void:
	var w: Dictionary = SkinCatalog.PACK_TIERS["apex"]["weights"]
	eq([w.values().reduce(func(a: int, b: int) -> int: return a + b), w["mythic"], w["common"]], [200, 3, 0], "3 in 200, nothing common")
	for tier: String in ["field", "tactical"]:
		eq(int(SkinCatalog.PACK_TIERS[tier]["weights"].get("mythic", 0)), 0, "none in a %s pack" % tier)
	# The same dice give the same packs
	var a := Progression.ensure({"packs": {"apex": 40}})
	var b := Progression.ensure({"packs": {"apex": 40}})
	var one := _dice(2026)
	var two := _dice(2026)
	for i in 40:
		eq(SkinCatalog.open_pack(a, "apex", one), SkinCatalog.open_pack(b, "apex", two), "pack %d" % i)
	eq(a, b, "and the same careers")
	var rng := _dice(7)
	var got := {}
	var p := Progression.ensure({"unlock_all": true, "packs": {"apex": 9000}}) # (all of it a duplicate: nothing to look through)
	for i in 4000:
		for item: Dictionary in SkinCatalog.open_pack(p, "apex", rng)["items"]:
			got[item["rarity"]] = int(got.get(item["rarity"], 0)) + 1
	eq(int(got.get("common", 0)), 0, "still nothing common")
	between(got["mythic"] / 12000.0, 0.0115, 0.0185, "about 1.5 in 100")
	between(got["legendary"] / 12000.0, 0.145, 0.175, "16 in 100 legendary")
	note("apex, 12000 items: %s" % [got])

func test_a_vault_holds_high_things_of_every_kind() -> void:
	var p := Progression.ensure({"packs": {"vault": 600}})
	var rng := _dice(11)
	var tiers := {}
	var kinds := {}
	var paid := 0
	for i in 600:
		var got := SkinCatalog.open_pack(p, "vault", rng)
		eq(got["items"].size(), 3, "three things")
		p["packs"]["vault"] = 600 # (levels reached with the refunds bring other packs, never this one)
		for item: Dictionary in got["items"]:
			eq(item.keys(), ["kind", "id", "name", "rarity", "weapon_id", "color", "duplicate", "xp_refund"], "what a card needs")
			tiers[item["rarity"]] = int(tiers.get(item["rarity"], 0)) + 1
			if item["rarity"] == "mythic":
				kinds[item["kind"]] = int(kinds.get(item["kind"], 0)) + 1
				eq([item["weapon_id"], item["name"], item["color"]], ["", MythicCatalog.about(item["kind"], item["id"])["name"], Color("#ff2e63")], "for all weapons, by its name")
				ok(MythicCatalog.owns(p, item["kind"], item["id"]), "and the player's")
				eq(item["xp_refund"], 2500 if item["duplicate"] else 0, "a second one pays 2500")
			paid += int(item["xp_refund"])
	eq(tiers.keys().filter(func(r: String) -> bool: return r in ["common", "rare"]), [], "epic or better, always")
	between(tiers["mythic"] / 1800.0, 0.26, 0.34, "about 3 in 10 Mythic")
	between(tiers["legendary"] / 1800.0, 0.51, 0.59, "and 55 in 100 legendary")
	eq(kinds.keys().size(), 5, "skins, trails, kill effects, reticles and banners")
	eq(p["unlocked_mythics"].size(), 17, "all of them in the end, each once")
	eq(p["xp"], paid, "the refunds are XP")
	note("vault, 1800 items: %s, of the Mythic ones %s" % [tiers, kinds])

# ---------- there for every weapon ----------

func test_a_mythic_skin_is_there_for_all_twelve() -> void:
	var all: Array = WeaponDB.WEAPONS.keys()
	eq([all.size(), "knife" in all, "butterfly" in all], [12, true, true], "twelve weapons, both blades among them")
	var p := Progression.ensure({})
	for skin: String in SKINS:
		ok(all.all(func(w: String) -> bool: return not SkinCatalog.is_unlocked(p, w, skin)), skin + " is shut at first")
		p["unlocked_mythics"].append("skin:" + skin)
		ok(all.all(func(w: String) -> bool: return SkinCatalog.is_unlocked(p, w, skin)), skin + " opens for all of them at once")
		eq(SkinCatalog.objective_text(p, "peregrine", skin), "", "no kills to make for it")
		for w: String in all:
			p["weapon_skins"][w] = skin
			eq(SkinCatalog.worn(p, w), skin, "%s on %s" % [skin, w])
	ok(not SkinCatalog.is_unlocked(Progression.ensure({"unlocked_skins": ["merlin:void"]}), "merlin", "void"), "it is not opened as a skin of one weapon")
	var was: Dictionary = MatchManager.profile
	MatchManager.profile = p
	for w: String in all:
		eq(WeaponDB.local_finish(w), "prismatic", w + " as it is drawn")
	eq(GameConfig.look()["finishes"].size(), 12, "and as the others see it")
	p["unlocked_mythics"].clear()
	eq(WeaponDB.local_finish("peregrine"), "carbon", "not without having it")
	MatchManager.profile = was
	ok(MythicCatalog.owns(Progression.ensure({"unlock_all": true}), "banner", "event_horizon"), "unlock_all opens the Mythic things too")

# ---------- the paint ----------

static func _paints(root: Node) -> Array[ShaderMaterial]:
	var out: Array[ShaderMaterial] = []
	for m: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for i in m.mesh.get_surface_count():
			var paint := m.get_active_material(i) as ShaderMaterial
			if paint != null and paint.shader.resource_path.ends_with("weapon_skin.gdshader") and not paint in out:
				out.append(paint)
	return out

func test_the_shaders_hold_every_pattern() -> void:
	# (a shader that does not compile has no uniforms at all)
	const NEEDS := {"res://shaders/weapon_skin.gdshader": ["pattern_id", "motion_scale", "killstreak"], "res://scripts/ui/skin.gdshader": ["motion_scale"],
		"res://assets/ui/mythic.gdshader": [], "res://scripts/ui/case.gdshader": ["abyss", "motion_scale"], "res://shaders/case_beam.gdshader": ["prism", "motion_scale"],
		"res://shaders/case_well.gdshader": ["tint", "power", "motion_scale"], "res://shaders/case_disc.gdshader": ["power", "turned", "swallowed"],
		"res://shaders/scope_overlay.gdshader": ["burn", "hot", "moving"], "res://shaders/mythic_kill.gdshader": ["power"],
		"res://shaders/mythic_wake.gdshader": ["style", "ink", "hot", "power", "run", "now", "own", "reach", "left"], "res://shaders/mythic_arc.gdshader": ["ink", "hot", "jag", "run", "now"]}
	for path: String in NEEDS:
		var has := (load(path) as Shader).get_shader_uniform_list().map(func(u: Dictionary) -> String: return u["name"])
		ok(not has.is_empty(), path + " compiles")
		eq(NEEDS[path].filter(func(u: String) -> bool: return not u in has), [], path + " takes all it is told")
	var still := GameConfig.reduce_motion
	var still_cos := GameConfig.static_cosmetics
	GameConfig.reduce_motion = true
	GameConfig.static_cosmetics = false
	for skin: String in SKINS:
		for w: String in WeaponDB.WEAPONS:
			var gun := WeaponDB.get_world_model(w, skin)
			var paints := _paints(gun)
			ok(not paints.is_empty(), "%s on %s" % [skin, w])
			for paint in paints:
				if not eq([paint.get_shader_parameter("pattern_id"), paint.get_shader_parameter("motion_scale")], [SkinCatalog.SKINS[skin]["pattern_id"], 1.0],
						"%s on %s, reduce motion on + static cosmetics off: its pattern keeps swirling" % [skin, w]):
					break
			gun.free()
	# One that is there already follows static_cosmetics, not reduce_motion
	var rifle := WeaponDB.get_world_model("peregrine", "void")
	for pair: Array in [[true, false, 1.0], [false, true, 0.0], [true, true, 0.0], [false, false, 1.0]]:
		GameConfig.reduce_motion = pair[0]
		GameConfig.static_cosmetics = pair[1]
		GameConfig.settings_changed.emit()
		ok(_paints(rifle).all(func(m: ShaderMaterial) -> bool: return m.get_shader_parameter("motion_scale") == pair[2]),
			"motion_scale=%s for reduce_motion=%s static_cosmetics=%s" % [pair[2], pair[0], pair[1]])
	SkinCatalog.apply_skin(rifle, "carbon")
	eq(_paints(rifle).size(), 0, "and comes off again")
	rifle.free()
	GameConfig.reduce_motion = still
	GameConfig.static_cosmetics = still_cos

## A graphics card turns down what passes here, where there is none: a variable in an include that has the name of a uniform
## or a varying of the shader it is put in (Void Dissolve was not to be seen for that).
func test_no_include_takes_a_name_from_its_shader() -> void:
	var given := RegEx.create_from_string("(?m)^\\s*(?:instance |global )?(?:uniform|varying) \\w+ (\\w+)")
	var made := RegEx.create_from_string("\\b(?:float|int|bool|[iu]?vec[234]|mat[234]) (\\w+)\\s*[=;]")
	var function := RegEx.create_from_string("(?ms)^\\w+ (\\w+)\\([^)]*\\) \\{\\n(.*?)^\\}")
	var included := RegEx.create_from_string("(?m)^#include \"(.+)\"")
	var looked := 0
	for dir: String in ["res://shaders", "res://scripts/ui", "res://assets/ui"]:
		for file: String in DirAccess.get_files_at(dir):
			var code := FileAccess.get_file_as_string(dir + "/" + file) if file.ends_with(".gdshader") else ""
			for inc in included.search_all(code):
				var left := function.search_all(FileAccess.get_file_as_string(inc.get_string(1)))
				var used := code # and what it calls, and what that calls
				var found := true
				while found:
					found = false
					for f: RegExMatch in left.duplicate():
						if used.contains(f.get_string(1) + "("):
							used += f.get_string(2)
							left.erase(f)
							found = true
							looked += 1
				var names := made.search_all(used.trim_prefix(code)).map(func(m: RegExMatch) -> String: return m.get_string(1))
				for m in given.search_all(code):
					ok(not m.get_string(1) in names, "%s and %s both have a `%s`" % [file, inc.get_string(1).get_file(), m.get_string(1)])
	ok(looked > 30, "it looked at %d functions" % looked)

func test_a_core_burns_as_hot_as_its_owner_kills() -> void:
	_setup("ffa", {}, [["a", ""], ["b", ""]])
	_arena()
	var was: Dictionary = MatchManager.profile
	MatchManager.profile = Progression.ensure({"unlocked_mythics": ["skin:reactive"], "weapon_skins": {"peregrine": "reactive"}})
	var me: String = mm.local_id
	mm.local_id = "a"
	mm.dedicated = false
	var heat := func(root: Node) -> float: return _paints(root)[0].get_shader_parameter("killstreak")
	var pc: PlayerController = load("res://scripts/player/PlayerController.gd").new()
	tree.root.add_child(pc)
	pc.viewmodel.equip_weapon("peregrine")
	var world := Node3D.new()
	tree.root.add_child(world)
	var body := Avatar.create(world, "b", "veto", "attack")
	body.state.weapon_id = "peregrine"
	body.state.weapon_finish = "reactive"
	Avatar.movie_dt = 0.05 # (no real frames go by here)
	var frame := func() -> void:
		pc.viewmodel.update_viewmodel(0.05, 0.0, 0.0, true, 0.0, false, false)
		body.apply(body.state)
	for i in 30:
		frame.call()
	ok(pc.viewmodel._model.has_meta(SkinCatalog.HEATS), "the rifle in the hands is a Reactive Core")
	for kills: int in [0, 4, 10, 2, 0]:
		mm.combatants["a"]["kill_streak"] = kills
		mm.combatants["b"]["kill_streak"] = kills + 1
		frame.call()
		if kills == 4:
			between(heat.call(pc.viewmodel._model), 0.05, 3.9, "it warms up, it does not jump")
		for i in 60:
			frame.call()
		eq(heat.call(pc.viewmodel._model), float(kills), "in the hands, after %d" % kills)
		eq(heat.call(body._weapon), float(kills + 1), "and on somebody else, who has %d" % (kills + 1))
	Avatar.movie_dt = -1.0
	pc.free()
	world.free()
	var shown := range(0, 160).map(func(i: int) -> float: return SkinCatalog.showcase(i * 0.1))
	eq([shown.min(), shown.max(), shown[0], shown[150]], [0.0, 12.0, 0.0, 0.0], "where nobody plays it goes through all of it and round again")
	mm.stop_match()
	mm.local_id = me
	mm.dedicated = true
	MatchManager.profile = was

# ---------- trails and kill effects ----------

func test_trails_colour_a_shot_and_no_more() -> void:
	for id: String in MythicCatalog.TRAILS:
		var trail: Dictionary = MythicCatalog.TRAILS[id]
		for plain: Color in [Color(0.8, 0.86, 0.9), Color("#ffcf8a"), Color("#dff3f7")]:
			between(FXManager.tinted(plain, trail).get_luminance() / plain.get_luminance(), 0.99, 1.01, id + ": as bright as any other shot")
	eq(FXManager.tinted(Color.RED, {}), Color.RED, "nothing without one")
	_setup("ffa", {}, [["a", ""], ["b", ""]])
	_arena()
	var fx := FXManager.new()
	tree.root.add_child(fx)
	fx.set_process(false)
	var from := Transform3D(Basis.IDENTITY, Vector3(0, 1.5, 0))
	var seen := func() -> Array: return [fx._beam.map(func(b: Dictionary) -> int: return b["kind"]), fx._own.visible]
	mm.combatants["a"]["mythic"] = {"trail": "void_ribbon"}
	mm.playback["active"] = false
	fx.clear_all()
	fx.shot("shrike", from, Vector3(0, 1.5, -40), false, "a")
	fx.shot("shrike", from, Vector3(0, 1.5, -40), true, "a")
	eq(seen.call(), [[], false], "no tracers or wakes outside killcams")
	mm.playback["active"] = true
	for trail: String in ["", "void_ribbon", "solar_arc", "plasma_storm", "ember_wake", "of_nobody"]:
		mm.combatants["a"]["mythic"] = {"trail": trail}
		var style: int = MythicCatalog.about("trail", trail).get("style", 0)
		fx.clear_all()
		fx.shot("shrike", from, Vector3(0, 1.5, -40), false, "a")
		eq(seen.call(), [[0], false], "'%s' for everybody else: the same tracer" % trail)
		eq([fx._beam[0]["w"], fx._beam[0]["speed"]], [FXManager.GUNS["shrike"][1], FXManager.GUNS["shrike"][0]], "as wide and as fast as ever")
		fx.clear_all()
		fx.shot("shrike", from, Vector3(0, 1.5, -40), true, "a")
		eq(seen.call(), [[0], style > 0], "'%s' for the one who shoots: a whirl about it" % trail)
		fx.clear_all()
		fx.shot("peregrine", from, Vector3(0, 1.5, -40), true, "a")
		eq(seen.call(), [[], style > 0], "'%s' behind a round that flies" % trail)
		if style > 0:
			var whirl: ShaderMaterial = fx._own.material_override
			eq([whirl.get_shader_parameter("style"), whirl.get_shader_parameter("own")], [style, FXManager.WAKE_M], "its own, and only the first metres of it")
			ok((-fx._own.global_basis.z).is_equal_approx(Vector3.FORWARD), "along the line of fire")
		for i in 40:
			fx._update_beams(0.02)
			fx._update_own(0.02)
		eq([seen.call(), fx._beams.visible_instance_count], [[[], false], 0], "and it does not stay")
	var calm := GameConfig.static_cosmetics
	var was_rm := GameConfig.reduce_motion
	GameConfig.reduce_motion = true
	GameConfig.static_cosmetics = false
	mm.combatants["a"]["mythic"] = {"trail": "void_ribbon"}
	fx.shot("peregrine", from, Vector3(0, 1.5, -40), true, "a")
	var pose := func() -> Array: return ["reach", "now", "run", "left"].map(func(k: String) -> float: return (fx._own.material_override as ShaderMaterial).get_shader_parameter(k))
	fx._update_own(0.02)
	var live_a: Array = pose.call()
	fx._update_own(0.15)
	var live_b: Array = pose.call()
	ok(live_b[1] > live_a[1], "with reduce_motion only, trail still moves")
	GameConfig.static_cosmetics = true
	fx.shot("peregrine", from, Vector3(0, 1.5, -40), true, "a")
	fx._update_own(0.02)
	var first: Array = pose.call()
	fx._update_own(0.15)
	var later: Array = pose.call()
	GameConfig.reduce_motion = was_rm
	GameConfig.static_cosmetics = calm
	mm.playback["active"] = false
	eq(first.slice(0, 3), later.slice(0, 3), "with static cosmetics it stands still")
	ok(later[3] < first[3], "and only fades")
	fx.free()
	# In the bullet cam every weapon's round can wear every trail
	var cam := BulletCam.new()
	tree.root.add_child(cam)
	for w: String in WeaponDB.WEAPONS:
		if WeaponDB.WEAPONS[w]["slot"] != "melee":
			for trail: Dictionary in MythicCatalog.TRAILS.values():
				var made := cam.build(w, trail)
				eq((made.get_meta("vapour") as Array).size(), 3 if trail["style"] in [2, 3] else 2, "%s with %s: its wake%s" % [w, trail["name"], " and what leaps from it" if trail["style"] in [2, 3] else ""])
				eq((made.get_meta("vapour")[1] as ShaderMaterial).get_shader_parameter("style"), trail["style"], "drawn its own way")
				made.free()
	cam.free()
	mm.stop_match()

func test_kill_effects_are_brief_and_the_killers() -> void:
	_setup("ffa", {}, [["a", ""], ["b", ""], ["c", ""]])
	_arena()
	mm.dedicated = false
	_place("a", Vector3(0, 0, 10))
	_place("b", Vector3.ZERO)
	var fx := FXManager.new()
	tree.root.add_child(fx)
	fx.set_process(false)
	var me: String = mm.local_id
	mm.local_id = "c"
	var lit := func() -> int: return fx._falls.filter(func(f: MeshInstance3D) -> bool: return f.visible).size()
	var fell := func(who: String, by: String) -> void: mm.player_hit.emit(who, by, 100, "body", Vector3.FORWARD, true, "peregrine")
	fell.call("b", "a")
	eq(lit.call(), 0, "nobody has one on")
	for id: String in MythicCatalog.KILLS:
		mm.combatants["a"]["mythic"] = {"kill": id}
		fell.call("b", "a")
		eq([lit.call(), fx._falls[0].get_instance_shader_parameter("style")], [1, MythicCatalog.KILLS[id]["style"]], id + " where they fall")
		between(fx._falls[0].global_position.distance_to(Vector3(0, 1.05, 0)), 0.0, 0.01, "about their middle")
		var sec := 0.0
		while lit.call() > 0 and sec < 2.0:
			fx._update_falls(T)
			sec += T
		between(sec, 0.35, 0.45, id + " is over soon")
	mm.player_hit.emit("b", "a", 40, "body", Vector3.FORWARD, false, "peregrine")
	fell.call("a", "a")
	fell.call("c", "a")
	fell.call("a", "b")
	eq(lit.call(), 0, "not for a hit, a fall of one's own, the one who is looking, or a killer without one")
	for i in 9:
		fell.call("b", "a")
	eq(lit.call(), FXManager.MAX_FALLS, "never more than there are")
	fx.clear_all()
	eq(lit.call(), 0, "and none is left over")
	var still := GameConfig.static_cosmetics
	var was_rm2 := GameConfig.reduce_motion
	GameConfig.reduce_motion = true
	GameConfig.static_cosmetics = false
	fell.call("b", "a")
	fx._update_falls(T)
	var live_k: Vector3 = fx._falls[0].get_instance_shader_parameter("at")
	fx._update_falls(T)
	var live_k2: Vector3 = fx._falls[0].get_instance_shader_parameter("at")
	ok(live_k2.x > live_k.x, "with reduce_motion only, kill effect still plays")
	GameConfig.static_cosmetics = true
	fell.call("b", "a")
	var ks: Array = []
	for i in 10:
		fx._update_falls(T)
		ks.append(fx._falls[0].get_instance_shader_parameter("at"))
	ok(ks.all(func(v: Vector3) -> bool: return v.x == ks[0].x and v.y == 0.0) and (ks[9] as Vector3).z < (ks[0] as Vector3).z, "with static cosmetics one picture, fading")
	GameConfig.reduce_motion = was_rm2
	GameConfig.static_cosmetics = still
	fx.free()
	mm.local_id = me
	mm.stop_match()

# ---------- on, kept and told ----------

func test_what_is_on_is_kept_and_told() -> void:
	var was: Dictionary = MatchManager.profile
	var p := Progression.ensure({"unlocked_mythics": ["trail:void_ribbon", "kill:golden_ash", "banner:event_horizon", "reticle:void_halo"]})
	MatchManager.profile = p
	ok(MythicCatalog.equip(p, "trail", "void_ribbon") and MythicCatalog.equip(p, "kill", "golden_ash") and MythicCatalog.equip(p, "banner", "event_horizon"), "what is the player's goes on")
	eq([MythicCatalog.equip(p, "trail", "solar_arc"), MythicCatalog.equip(p, "trail", "nothing"), MythicCatalog.equip(p, "reticle", "void_halo"), MythicCatalog.equip(p, "hat", "")],
		[false, false, false, false], "nothing else does")
	const ON := {"trail": "void_ribbon", "kill": "golden_ash", "banner": "event_horizon"}
	eq([p["mythic_equipped"], GameConfig.look()["mythic"]], [ON, ON], "and is part of the look")
	# As it travels: out of a match's look into what everybody has of this player
	eq(NetManager.sanitize_look(GameConfig.look())["mythic"], ON, "through the net")
	_setup("ffa", {}, [["a", ""]])
	mm.set_look("a", NetManager.sanitize_look(GameConfig.look()))
	eq(mm.combatants["a"]["mythic"], ON, "into the match")
	eq(mm.build_roster()["players"][0]["mythic"], ON, "and to every guest")
	eq(MythicCatalog.of("a", "trail")["name"], "Void Ribbon", "where it is looked up")
	for bad: Variant in ["void_ribbon", ["void_ribbon"], 7, null, {"trail": "rainbow", "kill": 3, "banner": ["event_horizon"], "hat": "void"}, {"trail": "x".repeat(9000)}]:
		mm.set_look("a", NetManager.sanitize_look({"mythic": bad}))
		eq([mm.combatants["a"]["mythic"], MythicCatalog.of("a", "trail")], [{}, {}], "nonsense from another machine is nothing: %s" % str(bad).left(40))
	mm.stop_match()
	ok(MythicCatalog.equip(p, "kill", ""), "it comes off")
	eq(GameConfig.look()["mythic"], {"trail": "void_ribbon", "banner": "event_horizon"}, "and the others are told")
	p["unlocked_mythics"].erase("trail:void_ribbon")
	eq(GameConfig.look()["mythic"], {"banner": "event_horizon"}, "what is not the player's is not worn")
	# Reticles are chosen for each rifle, and need to be the player's too
	var reticles := UIPrefs.reticles.duplicate()
	UIPrefs.reticles["peregrine"] = "void_halo"
	eq(UIPrefs.reticle("peregrine"), "void_halo", "a Mythic reticle")
	p["unlocked_mythics"].erase("reticle:void_halo")
	eq(UIPrefs.reticle("peregrine"), "mildot", "the plain one without it")
	UIPrefs.reticles = reticles
	MatchManager.profile = was

func test_an_account_brings_all_of_it_back() -> void:
	var kept := {"profile": MatchManager.profile, "path": MatchManager.profile_path, "reticles": UIPrefs.reticles.duplicate()}
	MatchManager.profile_path = "" # (nothing is written)
	var am: Node = tree.root.get_node("AccountManager")
	MatchManager.profile = Progression.ensure({"xp": 40000, "prestige": 2, "vault_claimed": 2, "packs": {"field": 1, "tactical": 0, "apex": 2, "vault": 1},
		"unlocked_mythics": ["skin:void", "trail:void_ribbon", "kill:arc_pulse", "reticle:pulse_range", "banner:obsidian_crown"],
		"mythic_equipped": {"trail": "void_ribbon", "kill": "arc_pulse", "banner": "obsidian_crown"}, "weapon_skins": {"butterfly": "void"}})
	UIPrefs.reticles = {"peregrine": "pulse_range"}
	var out: Dictionary = am.export_bundle()
	var sent: Dictionary = JSON.to_native(JSON.parse_string(JSON.stringify(JSON.from_native(out)))) # as the server keeps it
	const FIELDS := ["packs", "vault_claimed", "unlocked_mythics", "mythic_equipped", "weapon_skins", "prestige"]
	var mine := func() -> Array: return FIELDS.map(func(f: String) -> Variant: return MatchManager.profile[f])
	var before: Array = mine.call().duplicate(true)
	MatchManager.profile = Progression.ensure({})
	UIPrefs.reticles = {}
	am.import_bundle(sent)
	eq(mine.call(), before, "every new field, as it was")
	eq([UIPrefs.reticle("peregrine"), SkinCatalog.worn(MatchManager.profile, "butterfly"), MythicCatalog.worn(MatchManager.profile).size()], ["pulse_range", "void", 3], "and it is all worn again")
	am.import_bundle(sent)
	eq(MatchManager.profile["packs"]["vault"], 1, "a second time brings no second vault")
	var old := {"xp": 40000, "prestige": 2, "packs": {"field": 1, "tactical": 0, "apex": 2}} # an account as 0.3.3 left it
	am.import_bundle({"profile": old})
	eq([MatchManager.profile["packs"]["vault"], MatchManager.profile["vault_claimed"], MatchManager.profile["unlocked_mythics"]], [2, 2, []], "an older account gets a vault for each star")
	am.import_bundle(am.export_bundle())
	eq(MatchManager.profile["packs"]["vault"], 2, "once")
	am.import_bundle({"profile": {"unlocked_mythics": "all", "mythic_equipped": 4, "vault_claimed": []}})
	eq([MatchManager.profile["unlocked_mythics"], MatchManager.profile["mythic_equipped"], MatchManager.profile["vault_claimed"]], [[], {"trail": "", "kill": "", "banner": ""}, 0], "nonsense does no harm")
	am.import_bundle(sent)
	MatchManager.profile = kept["profile"]
	MatchManager.profile_path = kept["path"]
	UIPrefs.reticles = kept["reticles"]

# ---------- where it shows ----------

## The interface test's window, whose failures become this file's.
func _window(at: Vector2i, profile: Dictionary) -> RefCounted:
	var w := Wave2.new()
	w.tree = tree
	w.failures = failures
	w._open(at, profile)
	return w

static func _collector(all_of_it: bool) -> Dictionary:
	var p: Dictionary = Wave2._career()
	p["packs"]["vault"] = 2
	p["prestige"] = 2
	p["vault_claimed"] = 2
	if all_of_it:
		p["unlocked_mythics"] = MythicCatalog.all()
		p["mythic_equipped"] = {"trail": "void_ribbon", "kill": "void_dissolve", "banner": "event_horizon"}
	return p

func test_the_mythic_pages_fit_in_both_windows() -> void:
	for at: Vector2i in Wave2.SIZES:
		for all_of_it: bool in [false, true]:
			var w := _window(at, _collector(all_of_it))
			var m: MainMenu = w._menu()
			var said := "%dx%d%s" % [at.x, at.y, ", with all of it" if all_of_it else ""]
			m.open_view("packs")
			for tier: String in ["field", "tactical", "apex", "vault"]:
				m.packs.show_tier(tier)
				await w._settle(0.04)
				w._fits(m.packs, w._area(m), "%s packs, %s" % [said, tier])
			eq([m.packs.tiles.keys(), m.packs.tiles.values().all(func(t: Control) -> bool: return t.is_visible_in_tree())], [["field", "tactical", "apex", "vault"], true], "four kinds on the rail")
			m.open_view("loadout")
			var page := m.loadout
			for weapon: String in ["peregrine", "shrike", "butterfly"]:
				page._show(weapon)
				if page._tab != "mythic":
					page._mythic_tab.pressed.emit()
				await w._settle(0.04)
				w._fits(page, w._area(m), "%s loadout, Mythic, %s" % [said, weapon])
				eq([page.mythics.size(), page.arts.size(), page._mythic_row.is_visible_in_tree(), page._worn.is_visible_in_tree(), page.numbers.is_visible_in_tree()], [4, 10, true, true, false], "skins under the stage, the rest beside it")
				eq(page.mythics.filter(func(c: PageLoadout.MythicCard) -> bool: return c.locked).size(), 0 if all_of_it else 4, "open or shut")
			page._show("peregrine")
			page._parts_tab.pressed.emit()
			await w._settle(0.04)
			w._fits(page, w._area(m), said + " loadout, seven reticles")
			m.open_view("career")
			await w._settle(0.04)
			w._fits(m.career, w._area(m), said + " career with a banner")
			w._close()

func test_every_mythic_thing_is_revealed_and_put_on() -> void:
	for calm: bool in [false, true]:
		var w := _window(Wave2.SIZES[0], _collector(true))
		UIPrefs.reduce_motion = true
		UIPrefs.static_cosmetics = calm
		MatchManager.profile["mythic_equipped"] = {"trail": "", "kill": "", "banner": ""}
		var page := PagePacks.new()
		w._root.add_child(page)
		UI.full(page)
		page.open()
		page.set_process(false)
		for key: String in ["skin:void", "trail:solar_arc", "kill:arc_pulse", "reticle:sovereign_gold", "banner:obsidian_crown"]:
			var kind := key.get_slice(":", 0)
			var id := key.get_slice(":", 1)
			AudioManager.reset_log()
			page.play({"ok": true, "tier": "vault", "error": "", "items": [
				{"kind": kind, "id": id, "name": MythicCatalog.about(kind, id)["name"], "rarity": "mythic", "weapon_id": "", "color": Color("#ff2e63"), "duplicate": false, "xp_refund": 0},
				{"kind": "skin", "id": "obsidian", "name": "Obsidian", "rarity": "epic", "weapon_id": "acor", "color": Color.WHITE, "duplicate": false, "xp_refund": 0},
				{"kind": "skin", "id": "solar", "name": "Solar", "rarity": "legendary", "weapon_id": "merlin", "color": Color.WHITE, "duplicate": true, "xp_refund": 1000}]})
			if not calm:
				eq(page._charge, PagePacks.GRAND, "a vault takes its time")
				ok(page._turns[2] - page._turns[1] > PagePacks.TURN + PagePacks.HOLD * 0.5, "and holds its breath before the Mythic card")
			for i in 80:
				page.advance(0.1)
			eq([page.phase, page.cards[2].item["id"]], ["done", id], key + " is the last to turn")
			ok(page.cards.all(func(c: PagePacks.Reward) -> bool: return c.turn >= 1.0), "all are open")
			eq(AudioManager.fired.keys().filter(func(k: String) -> bool: return not k.begins_with("ui_")), ["pack_open_vault", "pack_card_mythic"] if calm else ["pack_charge_vault", "kill_chain_2", "kill_chain_3", "kill_chain_4", "kill_chain_5", "pack_open_vault", "pack_card_mythic"], "what is heard of it, a skipped show only its end")
			ok(page.equips[2].text.begins_with("EQUIP") and not page.is_on(page.cards[2].item), key + " can be put on")
			page.equip(2)
			ok(page.is_on(page.cards[2].item), key + " is on")
		eq(WeaponDB.WEAPONS.keys().filter(func(g: String) -> bool: return UIData.skin(g) != "void"), [], "the skin on all twelve")
		eq(MatchManager.profile["mythic_equipped"], {"trail": "solar_arc", "kill": "arc_pulse", "banner": "obsidian_crown"}, "the rest in its place")
		eq(PagePacks.scopes().filter(func(g: String) -> bool: return UIPrefs.reticle(g) != "sovereign_gold"), [], "the reticle on every scope")
		UIPrefs.reticles.clear()
		w._close()
	UIPrefs.reduce_motion = false
	UIPrefs.static_cosmetics = false

func test_a_banner_flies_with_its_owner() -> void:
	var w := _window(Wave2.SIZES[0], _collector(true))
	_setup("ffa", {}, [["a", ""], ["b", ""]])
	mm.combatants["a"]["mythic"] = {"banner": "event_horizon"}
	var frame := KillFrame.new()
	w._root.add_child(frame)
	UI.full(frame)
	for who: Array in [["a", true], ["b", false]]:
		frame.frame({"killer_id": who[0], "killer": who[0], "killer_team": "attack", "victim_id": "b" if who[0] == "a" else "a", "victim": "x", "weapon_id": "peregrine", "distance": 80.0, "medals": [], "tags": []}, true)
		eq(frame._banner.visible, who[1], "the bar of a kill by %s" % who[0])
	w._close()
	# in the line-up at the end: five of the longest names on their banners, with the camera at their side and in front of them
	for heads: Array in [[Vector2(779, 327), Vector2(680, 367), Vector2(1071, 352), Vector2(590, 385), Vector2(1312, 359)],
			[Vector2(1006, 191), Vector2(746, 239), Vector2(1229, 239), Vector2(550, 260), Vector2(1405, 258)]]:
		var cards: Array[Rect2] = []
		for at: Vector2 in heads:
			cards.append(Rect2(at.x - 109, at.y, 218, 63) if cards.size() > 0 else Rect2(at.x - 139, at.y, 278, 74))
		var one := Podium.Tags.spread(cards)
		var two := Podium.Tags.spread(cards, [1, 2])
		eq([one[0], two[0]], [Vector2.ZERO, Vector2.ZERO], "the best stays where they are")
		for n in 21: # from two rows to one
			var there: Array[Rect2] = []
			for i in 5:
				there.append(Rect2(cards[i].position + Podium.Tags.between(two[i], one[i], n / 20.0), cards[i].size))
				eq(there.slice(0, i).filter(there[i].intersects), [], "name %d is over no other, %d of 20 on the way" % [i, n])
				ok(there[i].position.x >= 0.0 and there[i].end.x <= UI.BASE_W_MIN, "name %d is on the screen" % i)

func test_the_shop_shows_what_a_weapon_wears() -> void:
	var w := _window(Wave2.SIZES[0], _collector(true))
	UIData.wear_all("void")
	var shop := BuyMenu.new()
	w._root.add_child(shop)
	MatchManager.start_match("snd", "ribeira")
	shop.open()
	shop._show("merlin")
	eq(shop.cards.values().filter(func(c: BuyMenu.Card) -> bool: return c._pic != null and c._pic.skin != "void"), [], "every card")
	eq(shop._strip._pics.filter(func(p: SkinPic) -> bool: return p.visible and p.skin != "void"), [], "what is carried")
	ok(not shop.stage._model.find_children("*", "MeshInstance3D", true, false).filter(func(m: MeshInstance3D) -> bool: return m.has_meta(SkinCatalog.OWN)).is_empty(), "the weapon on the stage")
	eq(shop._finishes.filter(func(f: PageLoadout.FinishCard) -> bool: return f.chosen), [], "no finish is on")
	shop._pick_finish(shop._finishes[0])
	eq([UIData.skin("merlin"), shop.cards["merlin"]._pic.skin, shop._finishes[0].chosen], ["carbon", "carbon", true], "a finish takes its place, on that weapon")
	eq(UIData.skin("acor"), "void", "and on no other")
	shop.close(true)
	MatchManager.stop_match()
	w._close()
