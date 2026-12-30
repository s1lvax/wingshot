extends "res://tests/match_kit.gd"
## Classes, attachments, perks, packs and skins: the sums first, then what they do in a match.

func test_what_there_is() -> void:
	eq(LoadoutDB.ATTACHMENTS.keys(), ["fast_mag", "ext_mag", "laser"], "three attachments")
	for id: String in LoadoutDB.ATTACHMENTS:
		eq(LoadoutDB.ATTACHMENTS[id]["unlock_kills"], Progression.ATTACH_UNLOCKS[id], id + ": one number for its kills")
	for slot: String in ["mobility", "combat"]:
		eq(LoadoutDB.PERKS.values().filter(func(p: Dictionary) -> bool: return p["slot"] == slot).size(), 3, "three perks for " + slot)
	var classes := LoadoutDB.default_classes()
	eq(classes.map(func(c: Dictionary) -> String: return c["name"]), ["Loadout 1", "Loadout 2", "Loadout 3", "Loadout 4", "Loadout 5"], "five classes")
	for c: Dictionary in classes:
		eq(LoadoutDB.sanitize_class(c, {}), c, c["name"] + " holds nothing that is locked or wrong")

func test_attachment_sums() -> void:
	var plain: Dictionary = _base("merlin")
	var bare := LoadoutDB.effective_spec("merlin", {}, [])
	for k: String in plain:
		eq(bare[k], plain[k], "nothing on it, nothing changed: " + k)
	eq([bare["sway_mult"], bare["breath_mult"], bare["punch_mult"], bare["footstep_db"], bare["boost_regen_mult"], bare["heal_on_kill"], bare["refill_mag_on_kill"], bare["reveal_sec"]],
		[1.0, 1.0, 1.0, 0.0, 1.0, 0, false, 0.0], "and no perk")
	var fast := LoadoutDB.effective_spec("merlin", {"mag": "fast_mag"}, [])
	eq(fast["mag_size"], 6, "8 rounds are 6 (6.4)")
	_near(fast["reload_time"], 2.0 * 0.65, "35% faster")
	eq(fast["ads_time"], plain["ads_time"], "the scope as before")
	var ext := LoadoutDB.effective_spec("merlin", {"mag": "ext_mag", "laser": ""}, [])
	eq(ext["mag_size"], 12, "8 rounds are 12 (11.6)")
	_near(ext["reload_time"], 2.0 * 1.4, "40% slower")
	var laser := LoadoutDB.effective_spec("merlin", {"mag": "ext_mag", "laser": "laser"}, ["sleight"])
	_near(laser["ads_time"], float(plain["ads_time"]) * 0.78, "22% faster to the eye")
	_near(laser["recoil_pitch"], float(plain["recoil_pitch"]) * 1.28, "28% more kick up")
	_near(laser["recoil_yaw"], float(plain["recoil_yaw"]) * 1.28, "and to the side")
	_near(laser["reload_time"], 2.0 * 1.4 * 0.75, "the magazine and the perk together")
	_near(laser["draw_block"], float(plain["draw_block"]) * 0.8, "20% faster out")
	eq([laser["attachments"], laser["perks"]], [{"mag": "ext_mag", "laser": "laser"}, ["sleight"]], "says what is on it")
	eq(_base("merlin")["mag_size"], 8, "the arsenal itself is not touched")
	eq(LoadoutDB.effective_spec("virote", {"mag": "fast_mag"}, [])["mag_size"], 1, "never fewer than one")
	eq(LoadoutDB.effective_spec("merlin", {"mag": "laser", "laser": "fast_mag"}, ["fast_mag", 7, "sleight", "sleight"])["perks"], ["sleight"], "a part in the wrong slot is nothing, a perk counts once")
	var tube := LoadoutDB.effective_spec("acor", {}, ["sleight"])
	for k: String in ["reload_start", "reload_shell", "reload_end"]:
		_near(tube[k], float(_base("acor")[k]) * 0.75, "round by round: " + k)
	_near(LoadoutDB.effective_spec("fagulha", {"laser": "laser"}, [])["charged"]["recoil_pitch"], float(_base("fagulha")["charged"]["recoil_pitch"]) * 1.28, "the charged shot kicks more too")
	var knife := LoadoutDB.effective_spec("knife", {"mag": "ext_mag", "laser": "laser"}, ["sleight"])
	eq([knife["mag_size"], knife["attachments"]], [1, {"mag": "", "laser": ""}], "nothing goes on a blade")
	eq(LoadoutDB.effective_spec("butterfly", {}, [])["slot"], "melee", "the Butterfly has a blade's numbers before the arsenal knows it")

func _base(id: String) -> Dictionary:
	return tree.root.get_node("WeaponDB").get_spec(id)

func _near(got: float, want: float, what: String) -> void:
	between(got, want - 1e-5, want + 1e-5, what)

func test_perk_sums() -> void:
	var s := LoadoutDB.effective_spec("peregrine", {}, ["ghoststep", "deadeye"])
	eq([s["footstep_db"], s["ads_move_mult"], s["sway_mult"], s["breath_mult"], s["punch_mult"]], [-8.0, 1.12, 0.70, 1.35, 0.70], "Ghoststep and Deadeye")
	s = LoadoutDB.effective_spec("peregrine", {}, ["overclock", "scavenger"])
	eq([s["boost_regen_mult"], s["heal_on_kill"], s["refill_mag_on_kill"], s["reveal_sec"]], [1.25, 25, true, 0.0], "Overclock and Scavenger")
	eq(LoadoutDB.effective_spec("peregrine", {}, ["", "tracker"])["reveal_sec"], 2.0, "Tracker")
	eq([LoadoutDB.perk(["", "tracker"], "reveal_sec"), LoadoutDB.perk(["sleight"], "reveal_sec"), LoadoutDB.perk([], "sway_mult")], [2.0, 0.0, 1.0], "one thing alone")

func test_a_class_is_cleaned() -> void:
	var raw := {"name": "  My\nclass with a very long name ", "primary": "shrike", "secondary": "fagulha", "melee": "butterfly",
		"attachments": {"primary": {"mag": "fast_mag"}, "secondary": {"mag": "ext_mag", "laser": "laser"}}, "perk1": "deadeye", "perk2": "deadeye", "extra": 1}
	var locked_p := {"mastery": {"fagulha": 60.0}}
	var locked_c := LoadoutDB.sanitize_class(raw, locked_p)
	eq([locked_c["primary"], locked_c["secondary"], locked_c["melee"]], ["peregrine", "shrike", "knife"], "locked level-22 Fagulha and Butterfly fall back to level-1 weapons")
	var p := {"mastery": {"fagulha": 60.0}, "xp": 315650}
	var c := LoadoutDB.sanitize_class(raw, p)
	eq(c["name"], "Myclass with a v", "a short name on one line")
	eq([c["primary"], c["secondary"], c["melee"]], ["peregrine", "fagulha", "butterfly"], "a sidearm is no primary; unlocked Fagulha and Butterfly stay")
	eq(c["attachments"], {"primary": {"mag": "", "laser": ""}, "secondary": {"mag": "ext_mag", "laser": ""}}, "only what 60 kills have opened")
	eq([c["perk1"], c["perk2"], c.has("extra")], ["", "deadeye", false], "a perk in its own slot, and nothing else")
	eq(raw["perk1"], "deadeye", "the class that came in is left alone")
	var trusted := LoadoutDB.sanitize_class(raw, {}, false)
	eq([trusted["melee"], trusted["attachments"]["secondary"]], ["butterfly", {"mag": "ext_mag", "laser": "laser"}], "without the locks, as a host sees a guest")
	eq(LoadoutDB.sanitize_class(raw, {"prestige": 1})["melee"], "butterfly", "the Butterfly once it is open")
	for bad: Dictionary in [{}, {"primary": 5, "secondary": null, "melee": [], "attachments": "all", "perk1": {}, "perk2": 3.0}, {"attachments": {"primary": 3, "secondary": {"mag": {}, "laser": []}}}]:
		var clean := LoadoutDB.sanitize_class(bad, {})
		eq(clean.merged({"name": "Loadout 1"}, true), LoadoutDB.default_classes()[0].merged({"perk1": "", "perk2": ""}, true), "nonsense becomes a plain class")

func test_classes_in_the_profile() -> void:
	var p := {}
	var list := LoadoutDB.ensure_classes(p)
	eq([list.size(), p["active_class"]], [5, 0], "made on first use")
	ok(is_same(list, p["classes"]), "the profile's own list")
	list[2]["primary"] = "kestrel"
	list[3].erase("perk2")
	list[4] = "broken"
	p["active_class"] = 2.0
	var held: Dictionary = list[3]
	eq(LoadoutDB.get_active_class(p)["primary"], "kestrel", "the one in use, as it was changed")
	ok(is_same(LoadoutDB.ensure_classes(p)[3], held) and held["perk2"] == "tracker", "completed in place")
	eq(list[4]["name"], "Loadout 5", "a broken one starts over")
	p["active_class"] = 99
	eq(LoadoutDB.get_active_class(p)["name"], "Loadout 5", "a number out of range")
	var legacy := {"classes": [{"name": "Recon"}, {"name": "Rusher"}, {"name": "Scout"}, {"name": "Marksman"}, {"name": "Custom 5"}]}
	var migrated := LoadoutDB.ensure_classes(legacy)
	eq(migrated.map(func(c: Dictionary) -> String: return c["name"]), ["Loadout 1", "Loadout 2", "Loadout 3", "Loadout 4", "Loadout 5"], "legacy preset names migrate to Loadout 1-5")

func test_packs() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var p := Progression.ensure({})
	var r := SkinCatalog.open_pack(p, "field", rng)
	eq([r["ok"], r["tier"], r["items"].size(), p["packs"]["field"]], [true, "field", 3, 0], "one pack, three things")
	for i: Dictionary in r["items"]:
		eq(i.keys(), ["kind", "id", "name", "rarity", "weapon_id", "color", "duplicate", "xp_refund"], "what a card needs")
		eq([SkinCatalog.SKINS[i["id"]]["source"], SkinCatalog.SKINS[i["id"]]["rarity"], i["color"]], ["pack", i["rarity"], SkinCatalog.RARITY_COLORS[i["rarity"]]], "a pack skin of that rarity")
		ok(SkinCatalog.is_unlocked(p, i["weapon_id"], i["id"]), "and it is the player's now")
	eq([SkinCatalog.open_pack(p, "field", rng)["error"], SkinCatalog.open_pack(p, "golden", rng)["error"]], ["No packs", "No such pack"], "none left, none such")
	eq(p["packs"], {"field": 0, "tactical": 0, "apex": 0, "vault": 0}, "and nothing taken")

	# Everything there is, twice over: each skin comes once, the rest comes back as XP
	p["packs"]["apex"] = 400
	p["packs"]["field"] = 400
	var seen := {}
	var back := 0
	for n in 800:
		var tier := "apex" if n < 400 else "field"
		p["packs"][tier] = maxi(1, p["packs"][tier])
		for i: Dictionary in SkinCatalog.open_pack(p, tier, rng)["items"]:
			seen[i["rarity"]] = int(seen.get(i["rarity"], 0)) + (1 if tier == "apex" else 0)
			eq(i["xp_refund"], {"common": 100, "rare": 250, "epic": 500, "legendary": 1000, "mythic": 2500}[i["rarity"]] if i["duplicate"] else 0, "XP only for a duplicate")
			back += int(i["xp_refund"])
	eq(int(seen.get("common", 0)), 0, "an apex pack has nothing common")
	between(float(seen["legendary"]) / 1200.0, 0.13, 0.21, "about 16 in 100 are legendary")
	eq(p["xp"], back, "the refunds are XP")
	var all: Array = p["unlocked_skins"]
	var once := {}
	for s: String in all:
		once[s] = true
	eq(once.size(), all.size(), "no skin twice in the profile")
	eq(all.size(), 6 * tree.root.get_node("WeaponDB").WEAPONS.size(), "all of them in the end")

func test_skins_and_their_locks() -> void:
	eq(SkinCatalog.SKINS.size(), 13, "three finishes, six out of packs and four Mythic ones")
	for id: String in SkinCatalog.SKINS:
		eq(SkinCatalog.SKINS[id].keys(), ["name", "rarity", "source", "base_color", "accent_color", "metallic", "roughness", "pattern_id", "emission_strength"]
			+ (["universal"] if SkinCatalog.is_universal(id) else []), id)
	var p := {"mastery": {"merlin": 100.0}, "unlocked_skins": ["merlin:solar"], "weapon_skins": {"merlin": "solar", "kestrel": "solar", "shrike": "gilt"}}
	var is_open := func(w: String, s: String) -> bool: return SkinCatalog.is_unlocked(p, w, s)
	eq([is_open.call("merlin", "carbon"), is_open.call("merlin", "gilt"), is_open.call("merlin", "ember"), is_open.call("merlin", "solar"), is_open.call("kestrel", "solar"), is_open.call("merlin", "chrome")],
		[true, true, false, true, false, false], "finishes by kills, pack skins by weapon")
	eq([SkinCatalog.worn(p, "merlin"), SkinCatalog.worn(p, "kestrel"), SkinCatalog.worn(p, "shrike"), SkinCatalog.worn({}, "merlin")], ["solar", "", "", ""], "worn: only a pack skin that is open")

func test_paint_goes_on_and_comes_off() -> void:
	var w: Node = tree.root.get_node("WeaponDB")
	var gun: Node3D = w.get_world_model("fagulha", "carbon")
	var body := gun.find_child("body", true, false) as MeshInstance3D
	var fins := gun.find_child("part_fins", true, false) as MeshInstance3D
	var own := body.get_active_material(0)
	SkinCatalog.apply_skin(gun, "obsidian")
	var paint := body.get_active_material(0) as ShaderMaterial
	ok(paint != null and paint.shader.resource_path == "res://shaders/weapon_skin.gdshader", "painted")
	ok(is_same(paint.get_shader_parameter("albedo_map"), own.albedo_texture), "over the weapon's own picture")
	ok(is_same((gun.find_child("part_trigger", true, false) as MeshInstance3D).get_active_material(0), paint), "one material for all its parts")
	ok(fins.get_active_material(0) is BaseMaterial3D, "what glows keeps its own")
	SkinCatalog.apply_skin(gun, "solar")
	ok(body.get_active_material(0) != paint, "another skin over it")
	SkinCatalog.apply_skin(gun, "carbon")
	ok(is_same(body.get_active_material(0), own) and body.get_surface_override_material(0) == null, "carbon gives the original back")
	gun.free()
	gun = load(w.get_model_path("merlin", "gilt")).instantiate()
	SkinCatalog.apply_skin(gun, "gilt")
	ok((gun.find_child("body", true, false) as MeshInstance3D).get_active_material(0) is BaseMaterial3D, "a model that is gilt already stays as it is")
	gun.free()

# --- In a match

const HANDY := {"name": "Handy", "primary": "merlin", "secondary": "estalo", "melee": "knife", "perk1": "sleight", "perk2": "scavenger",
	"attachments": {"primary": {"mag": "fast_mag", "laser": "laser"}, "secondary": {"mag": "ext_mag", "laser": ""}}}
const BARE := {"name": "Bare", "primary": "acor", "secondary": "shrike", "melee": "knife", "perk1": "", "perk2": "",
	"attachments": {"primary": {"mag": "", "laser": ""}, "secondary": {"mag": "", "laser": ""}}}

func _perks(perk1: String, perk2: String) -> Dictionary:
	return BARE.merged({"perk1": perk1, "perk2": perk2}, true)

## Two on open ground, 20 m apart: "a" in this class, "b" in none.
func _duel(mode: String, cls: Dictionary) -> Dictionary:
	_setup(mode, {}, [["a", "attack"], ["b", "defense"]])
	_arena()
	if mode == "snd":
		_to_live()
	for id: String in ["a", "b"]:
		mm._priv[id]["loadout_class"] = {}
	mm.select_class("a", 0, cls)
	mm._prepare_for_round(mm.combatants["a"], 0)
	_place("a", Vector3.ZERO)
	_place("b", Vector3(0, 0, -20))
	mm.combatants["b"]["spawn_shield"] = 0.0
	return mm.combatants["a"]

func _hurt(by: String, who: String, amount: int, weapon: String, zone: String, style: Dictionary = {}) -> void:
	mm._apply_damage(by, who, amount, weapon, style, Vector3.ZERO, zone)

func test_a_class_in_search_and_destroy() -> void:
	_setup("snd", {}, [["a", "attack"], ["b", "defense"]])
	var c: Dictionary = mm.combatants["a"]
	eq(mm.select_class("a", 3, HANDY)["name"], "Handy", "taken")
	eq([c["perks"], c["melee"], c["weapon"], c["ammo"]], [["sleight", "scavenger"], "knife", "shrike", _base("shrike")["mag_size"]], "worn at once in the buy phase; the guns are still to buy")
	c["money"] = 9000
	mm.try_buy("a", "merlin")
	eq([c["weapon"], c["ammo"]], ["merlin", 6], "the rifle of the class comes with its magazine")
	eq(mm.parts_on(c, "merlin"), {"mag": "fast_mag", "laser": "laser"}, "and its laser")
	mm.try_buy("a", "kestrel")
	eq([c["weapon"], c["ammo"]], ["kestrel", _base("kestrel")["mag_size"]], "another rifle has nothing on it")
	mm.try_buy("a", "estalo")
	eq(mm.rounds(c, "secondary")[0], roundi(float(_base("estalo")["mag_size"]) * 1.45), "the sidearm of the class too")
	_to_live()
	mm.select_class("a", 0, BARE)
	eq(c["perks"], ["sleight", "scavenger"], "nobody changes in the middle of a round")
	mm._end_round("attack", "test", 0)
	_until("buy")
	eq([c["perks"], c["attachments"]], [[], {}], "the next round has it")
	eq(mm.select_class("b", 1), {}, "a guest's class has to come from the guest")
	eq(mm.combatants["b"]["perks"], [], "and nothing is made up for them")

func test_a_class_in_the_other_modes() -> void:
	_setup("ffa", {}, [["a", ""], ["b", ""]])
	var c: Dictionary = mm.combatants["a"]
	mm.select_class("a", 0, HANDY)
	eq([c["weapon"], c["perks"]], ["peregrine", []], "free for all: not in the middle of a life")
	mm._prepare_for_round(c, 0)
	eq([c["weapon"], c["ammo"], c["perks"]], ["merlin", 6, ["sleight", "scavenger"]], "the next one has the class's rifle, with its magazine")
	mm.select_class("a", 0, BARE)
	mm._prepare_for_round(c, 0)
	eq([c["weapon"], c["secondary_weapon"]], ["acor", "shrike"], "or its shotgun")
	_setup("oitc", {}, [["a", ""], ["b", ""]])
	c = mm.combatants["a"]
	mm.select_class("a", 0, HANDY)
	mm._prepare_for_round(c, 0)
	eq([c["ammo"], c["reserve"], c["perks"]], [1, 0, ["sleight", "scavenger"]], "one in the chamber stays one")
	_setup("freeplay", {}, [["a", ""]])
	c = mm.combatants["a"]
	mm.select_class("a", 0, HANDY)
	eq([c["primary_weapon"], c["secondary_weapon"], c["ammo"]], ["merlin", "estalo", 6], "free play: both guns, at once")

## The 870 used to turn into the Kairos there.
func test_free_for_all_hands_out_the_class() -> void:
	var slug := {"name": "Slug", "primary": "brecha", "secondary": "fagulha", "melee": "butterfly", "perk1": "ghoststep", "perk2": "tracker",
		"attachments": {"primary": {"mag": "ext_mag", "laser": "laser"}, "secondary": {"mag": "", "laser": "laser"}}}
	var of := func(cls: Dictionary) -> Array:
		var on := {}
		for slot: String in ["primary", "secondary"]:
			on[slot] = (cls["attachments"][slot] as Dictionary).merged({"weapon": cls[slot]})
		return [cls["primary"], cls["primary"], cls["secondary"], cls["melee"], on, [cls["perk1"], cls["perk2"]]]
	_setup("ffa", {"ffa_prep_time": 15.0}, [["a", ""], ["b", ""]])
	_arena()
	var c: Dictionary = mm.combatants["a"]
	var worn := func() -> Array: return [c["weapon"], c["primary_weapon"], c["secondary_weapon"], c["melee"], c["attachments"], c["perks"]]
	var next_life := func() -> void:
		mm._apply_damage("b", "a", 500, "peregrine", {}, Vector3.ZERO, "body")
		mm.request_respawn("a")
		_run(0.05)
	eq(mm.phase, "buy", "the seconds before the match")
	for gun: String in ["acor", "virote", "harrier", "brecha"]:
		mm.select_class("a", 0, slug.merged({"primary": gun}, true))
		eq([c["weapon"], c["ammo"]], [gun, mm.spec_of("a", gun)["mag_size"]], "at once, and loaded: " + gun)
	eq(worn.call(), of.call(slug), "with everything else that is in the class")
	_run(15.1)
	eq([mm.phase, worn.call()], ["live", of.call(slug)], "it is still there as the match starts")
	mm.select_class("a", 0, HANDY)
	eq(worn.call(), of.call(slug), "another one waits for the next life")
	next_life.call()
	eq(worn.call(), of.call(HANDY), "and comes with it, whole")
	mm.select_class("a", 0, slug)
	for life: String in ["back to the 870", "and the 870 stays"]:
		next_life.call()
		eq(worn.call(), of.call(slug), life)

func test_a_class_comes_with_the_look() -> void:
	_setup("ffa", {}, [["a", ""]])
	mm.add_human("p7", "Guest", 7, "", {"level": 23, "class": HANDY.merged({"primary": "nonsense", "melee": "butterfly"}, true), "finishes": {"merlin": "cobalt", "estalo": "gilt", "acor": "chrome", "shrike": 4}})
	var c: Dictionary = mm.combatants["p7"]
	eq([c["perks"], c["melee"], c["attachments"]["primary"]["weapon"]], [["sleight", "scavenger"], "butterfly", "peregrine"], "from the first life on, with a rifle that exists")
	eq([c["finishes"], c["skins"]], [{"merlin": "cobalt", "estalo": "gilt"}, {"merlin": "cobalt"}], "a pack skin is a finish to everybody")
	eq(mm._priv["p7"]["level"], 23, "the level, for the lobby")
	c["active_slot"] = "melee"
	eq(db.get_spec(mm.get_active_weapon(c))["slot"], "melee", "a blade, whether the arsenal has a Butterfly yet or not")
	var row: Dictionary = mm.build_roster()["players"][1]
	for k: String in ["attachments", "perks", "melee", "skins", "finishes"]:
		eq(row[k], c[k], "the others are told: " + k)
	# The roster on a guest's machine: the same numbers there
	var there: Dictionary = mm.spec_of("p7", "estalo")
	mm.apply_roster(mm.build_roster()) # (nothing on the host)
	mm.authority = false
	mm.combatants.erase("p7")
	var roster: Dictionary = JSON.to_native(JSON.parse_string(JSON.stringify(JSON.from_native(mm.build_roster().merged({"players": [row]}, true)))))
	mm.apply_roster(roster)
	eq(mm.spec_of("p7", "estalo"), there, "a guest reckons with the host's numbers")
	mm.authority = true
	mm.set_look("p7", {"class": "all of them", "level": "99", "finishes": []})
	eq([mm._priv["p7"]["level"], mm.combatants["p7"]["skins"]], [0, {}], "nonsense is nothing")

## Counts the steps until `done`.
func _count(keys: Dictionary, done: Callable) -> int:
	var n := 0
	while n < 1200 and not done.call():
		_press("a", keys)
		_step()
		n += 1
	return n

func test_sleight_fast_mag_and_laser_in_the_hand() -> void:
	var took := {}
	for cls: Dictionary in [HANDY.merged({"name": "all"}, true), HANDY.merged({"name": "bare", "perk1": "", "attachments": {}}, true)]:
		var c := _duel("ffa", cls)
		mm._hands_off(c, mm._priv["a"])
		var up := _count({"ads": true}, func() -> bool: return c["ads_progress"] >= 1.0)
		c["ammo"] = 1
		_press("a", {})
		_run(0.5)
		_press("a", {"reload": true})
		_step()
		ok(c["reloading"], "reloading")
		var load := _count({}, func() -> bool: return not c["reloading"])
		mm.give_weapon("a", "estalo")
		_run(1.0)
		_press("a", {"select_slot": "primary"})
		_step()
		took[cls["name"]] = [up, load, float(mm._priv["a"]["sprint_out"]), int(c["ammo"])]
	eq(took["all"][3], 6, "six in the fast magazine")
	eq(took["bare"][3], 8, "eight in the plain one")
	between(float(took["all"][0]) / took["bare"][0], 0.70, 0.86, "the laser: 22%% faster to the eye (%s)" % [took])
	between(float(took["all"][1]) / took["bare"][1], 0.65 * 0.75 - 0.03, 0.65 * 0.75 + 0.03, "Fast Mag and Sleight: half the reload")
	between((took["all"][2] + T) / (took["bare"][2] + T), 0.75, 0.86, "Sleight: 20% faster out of the holster")

## The player's scene tells the arms the plain weapon's times: what is seen has to take as long as the match does.
func test_the_hands_take_as_long_as_the_match() -> void:
	_duel("ffa", HANDY)
	mm.watched_id = "a"
	var spec: Dictionary = mm.spec_of("a", "merlin")
	var rig := ViewmodelRig.new()
	tree.root.add_child(rig)
	rig.equip_weapon("merlin", true)
	rig.equip_weapon("merlin")
	eq(rig._act, "draw", "out it comes")
	_near(rig._act_dur / rig._rate, spec["draw_block"], "in the time of Sleight")
	for told: float in [_base("merlin")["reload_time"], spec["reload_time"]]:
		rig.trigger_reload(told)
		_near(rig._act_dur / rig._rate, spec["reload_time"], "a reload, told %.3f s" % told)
	rig.trigger_reload(1.7)
	_near(rig._act_dur / rig._rate, 1.7, "any other time as it is told")
	rig.free()
	mm.watched_id = ""

func test_ghoststep_and_overclock() -> void:
	var far := {}
	var back := {}
	for perk: String in ["ghoststep", "overclock", ""]:
		_duel("ffa", _perks(perk, ""))
		var b: MoveBody = mm.get_body("a")
		var way := {}
		for how: String in ["crouch", "ads", "run"]:
			_place("a", Vector3(0, 0, 40))
			_press("a", {"forward": 1.0, "crouch": how == "crouch", "ads": how == "ads"})
			_run(1.0)
			var from: float = b.pz
			_run(1.0)
			way[how] = from - b.pz
		far[perk] = way
		_press("a", {})
		_run(1.0)
		b.boost = 0.0
		b.boost_regen_delay = 0.0
		_run(0.5)
		back[perk] = b.boost
	between(far["ghoststep"]["crouch"] / far[""]["crouch"], 1.10, 1.14, "Ghoststep: 12%% faster crouched (%s)" % [far])
	between(far["ghoststep"]["ads"] / far[""]["ads"], 1.10, 1.14, "and aiming")
	_near(far["ghoststep"]["run"], far[""]["run"], "not running")
	between(back["overclock"] / back[""], 1.249, 1.251, "Overclock: the tank fills 25%% faster (%s)" % [back])
	_near(back["ghoststep"], back[""], "and only with Overclock")

func test_scavenger() -> void:
	var c := _duel("snd", _perks("", "scavenger"))
	mm.add_human("b2", "b2", 0, "defense")
	mm._prepare_for_round(mm.combatants["b2"], 1)
	_place("b2", Vector3(60, 0, 60))
	mm._give_gun(c, "merlin", true)
	c["hp"] = 40
	c["ammo"] = 3
	c["reserve"] = 1
	_hurt("a", "b", 200, "merlin", "head")
	eq([c["hp"], c["ammo"], c["reserve"]], [65, 8, 4], "25 health; five rounds of the magazine into the gun, three into the pocket")
	mm._prepare_for_round(mm.combatants["b"], 0)
	c["hp"] = 90
	c["reloading"] = true
	c["reserve"] = 100
	_hurt("a", "b", 200, "merlin", "head")
	eq([c["hp"], c["ammo"], c["reserve"]], [100, 8, 100], "never over 100, and nothing is taken away from a full pocket")
	c = _duel("oitc", _perks("", "scavenger"))
	c["hp"] = 40
	c["ammo"] = 0
	_hurt("a", "b", 200, "shrike", "head")
	eq([c["hp"], c["ammo"], c["reserve"]], [65, 1, 0], "one in the chamber: the one bullet it always gives")
	c = _duel("ffa", _perks("", "deadeye"))
	c["hp"] = 40
	_hurt("a", "b", 200, "peregrine", "head")
	eq(c["hp"], 40, "and only with Scavenger")

func test_deadeye() -> void:
	var got := {}
	for perk: String in ["deadeye", ""]:
		var c := _duel("ffa", _perks("", perk).merged({"primary": "peregrine"}, true))
		var keep: String = mm.local_id
		mm.local_id = "a"
		var punch := Feel.aim_punch_deg("harrier")
		mm.local_id = keep
		_press("a", {"ads": true})
		_run(6.0)
		c["scope_time"] = 6.1
		var sway: float = mm.sway_of(c).length()
		c["breath"] = 1.0
		c["breath_state"] = ""
		var held := _count({"ads": true, "sprint": true}, func() -> bool: return c["breath_state"] == "recovering")
		got[perk] = [punch, sway, held]
	between(got["deadeye"][0] / got[""][0], 0.699, 0.701, "Deadeye: 30%% less aim punch (%s)" % [got])
	between(got["deadeye"][1] / got[""][1], 0.699, 0.701, "30% less sway")
	between(float(got["deadeye"][2]) / got[""][2], 1.33, 1.37, "35% more breath")

func test_tracker() -> void:
	var c := _duel("snd", _perks("", "tracker"))
	mm.add_human("b2", "b2", 0, "defense")
	mm.combatants["b2"]["alive"] = true
	var keep: String = mm.local_id
	var sees := func(who: String) -> bool:
		mm.local_id = who
		return mm.reveals("b")
	mm.local_id = "a"
	_hurt("a", "b", 20, "merlin", "leg")
	eq([mm.reveals("b"), mm.reveals("b2")], [true, false], "the one who was hit shows, nobody else")
	_run(1.9)
	ok(mm.reveals("b"), "for two seconds")
	_run(0.2)
	ok(not mm.reveals("b"), "and no longer")
	_hurt("a", "b", 20, "merlin", "leg")
	_hurt("a", "b", 200, "merlin", "head")
	mm._prepare_for_round(mm.combatants["b"], 0)
	ok(mm.combatants["b"]["alive"] and not mm.reveals("b"), "whoever comes back starts unseen")
	mm.local_id = "b2"
	mm.combatants["b2"]["team"] = "attack"
	_hurt("a", "b", 20, "merlin", "leg")
	ok(not sees.call("b2"), "a team mate sees nothing of it")
	mm.combatants["b"]["hp"] = 100
	c["perks"] = []
	mm.local_id = "a"
	_hurt("a", "b", 20, "merlin", "leg")
	ok(not mm.reveals("b"), "and only with Tracker")
	mm.local_id = keep

## The local player is held to what the profile has opened, and the class is kept there.
func test_my_own_class_and_my_xp() -> void:
	const PATH := "user://test_loadouts_profile.cfg"
	_setup("ffa", {}, [["b", ""]])
	mm.stop_match()
	var keep: String = mm.local_id
	var writes := [0]
	var on_write := func() -> void: writes[0] += 1
	mm.profile_saved.connect(on_write)
	mm.dedicated = false
	mm.local_id = "me"
	var old := ConfigFile.new() # a career from before classes and levels
	old.set_value("profile", "mastery", {"merlin": 30.0})
	old.set_value("profile", "kills", 44)
	old.save(PATH)
	mm.load_profile(PATH)
	eq([mm.profile["kills"], mm.profile["classes"].size(), mm.profile["packs"]["field"], Progression.level_info(mm.profile)["level"]], [44, 5, 1, 1], "an old career goes on, with classes and a first pack")
	var got: Dictionary = mm.select_class("me", 1, HANDY.merged({"melee": "butterfly"}, true))
	eq([got["attachments"], got["melee"]], [{"primary": {"mag": "fast_mag", "laser": ""}, "secondary": {"mag": "", "laser": ""}}, "knife"], "30 kills: the Fast Mag on the Pilum and no more")
	eq([mm.profile["active_class"], mm.profile["classes"][1]["name"], writes[0]], [1, "Handy", 1], "kept and written, without a match too")
	eq(mm.select_class("me", 9), {}, "there is no tenth class")
	mm.profile["unlock_all"] = true
	mm.select_class("me", 1, HANDY.merged({"melee": "butterfly"}, true))
	eq([mm.profile["classes"][1]["melee"], tree.root.get_node("GameConfig").look()["class"]["melee"]], ["butterfly", "butterfly"], "the blade is kept with the class, and told to a host with it")
	mm.select_class("me", 1, HANDY)
	mm.profile["unlock_all"] = false
	mm.start_match("ffa", "ribeira", {"fill_bots": false, "ffa_kills": 2})
	mm.add_human("b", "b", 0)
	var c: Dictionary = mm.combatants["me"]
	eq([c["weapon"], c["ammo"], c["perks"]], ["merlin", 6, ["sleight", "scavenger"]], "the active class from the first life on")
	if mm.phase == "buy": # (free for all has a preparation time on the stage branch)
		mm.phase = "live"
	for i in 2:
		mm._prepare_for_round(mm.combatants["b"], 0)
		mm.combatants["b"]["spawn_shield"] = 0.0
		_hurt("me", "b", 200, "merlin", "head", {"headshot": true})
	_until("match_end")
	var last: Dictionary = mm.profile["last_match_xp"]
	var by := {}
	for i: Dictionary in last["items"]:
		by[i["id"]] = [i["count"], i["xp"]]
	eq([by["kill"], by["headshot"], by["match_complete"], by["match_win"]], [[2, 2 * int(Progression.XP_AWARDS["kill"])], [2, 2 * int(Progression.XP_AWARDS["headshot"])], [1, int(Progression.XP_AWARDS["match_complete"])], [1, int(Progression.XP_AWARDS["match_win"])]], "what the match paid")
	eq(by["medal"][0], mm.profile["medals"].values().reduce(func(n: int, m: int) -> int: return n + m, 0), "every medal once")
	eq(mm.profile["xp"], last["total"], "it is on the account")
	mm.load_profile(PATH)
	eq([mm.profile["xp"], mm.profile["active_class"], mm.profile["last_match_xp"]["total"], mm.profile["kills"]], [last["total"], 1, last["total"], 46], "and in the file")
	mm.profile["unlocked_skins"] = ["merlin:solar"]
	mm.profile["weapon_skins"] = {"merlin": "solar", "kestrel": "solar"}
	eq([db.local_finish("merlin"), db.local_finish("kestrel")], ["solar", "carbon"], "a skin out of a pack is worn like a finish")
	eq(tree.root.get_node("GameConfig").look()["finishes"].get("merlin"), "solar", "and the others are told")
	mm.stop_match()
	mm.profile_saved.disconnect(on_write)
	mm.profile_path = ""
	mm.profile = {}
	mm.local_id = keep
	mm.dedicated = true
	DirAccess.remove_absolute(PATH)
