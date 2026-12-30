extends "res://tests/kit.gd"
## The career: XP, levels, packs, prestige, and what a weapon's kills open.

func test_a_profile_is_made_whole() -> void:
	var p := Progression.ensure({})
	eq([p["xp"], p["prestige"], p["packs"], p["unlocked_skins"], p["last_match_xp"], p["weapon_skins"]],
		[0, 0, {"field": 1, "tactical": 0, "apex": 0, "vault": 0}, [], {}, {}], "an empty profile")
	var old := {"kills": 40, "mastery": {"merlin": 12.0}, "xp": 5200.0, "prestige": 2.0, "packs": {"field": 0, "apex": -3}, "unlocked_skins": ["merlin:solar"], "weapon_skins": null}
	var same := Progression.ensure(old)
	ok(is_same(old, same), "the profile itself, not a copy")
	eq([old["xp"], old["prestige"], old["packs"], old["unlocked_skins"], old["weapon_skins"], old["kills"]],
		[5200, 2, {"field": 0, "apex": 0, "tactical": 0, "vault": 2}, ["merlin:solar"], {}, 40], "an older one keeps what it has, and gets the vaults of its two stars")
	eq(Progression.ensure(old.duplicate(true)), old, "a second time changes nothing")
	eq(Progression.level_info({})["level"], 1, "level 1 without a profile")
	eq(Progression.level_info({"xp": "much", "prestige": null})["xp"], 0, "nonsense counts as nothing")

func test_levels() -> void:
	eq([Progression.xp_for(1), Progression.xp_for(2), Progression.xp_for(59)], [1000, 1150, 9700], "XP to the next level")
	var sum := 0
	for l in range(1, Progression.MAX_LEVEL):
		eq(Progression.level_info({"xp": sum})["level"], l, "level %d begins at %d" % [l, sum])
		sum += Progression.xp_for(l)
		eq(Progression.level_info({"xp": sum - 1})["level"], l, "one XP short of level %d" % (l + 1))
	eq(sum, 315650, "the whole way up")
	var top := Progression.level_info({"xp": sum + 99999, "prestige": 3})
	eq([top["level"], top["into"], top["need"], top["tier"], top["title"], top["prestige"]], [60, 9700, 9700, 5, "Wingshot", 3], "the top is full")
	eq(top["next_unlock"], {"level": 60, "id": "prestige", "name": "Prestige"}, "only prestige is left")
	var some := Progression.level_info({"xp": 1000 + 1150 + 37})
	eq([some["level"], some["into"], some["need"], some["tier"], some["title"]], [3, 37, 1300, 0, "Fledgling"], "in the middle of level 3")
	eq(some["next_unlock"], {"level": 5, "id": "estalo", "name": "DB-45"}, "the nearest thing")
	for t in 6:
		eq(Progression.level_info(_at(t * 10 + 1))["title"], Progression.TITLES[t], "ten levels to a title")
	eq(Progression.level_info(_at(14))["next_unlock"]["id"], "butterfly", "the Butterfly is next at 14")
	eq(Progression.level_info(_at(14).merged({"prestige": 1}))["next_unlock"]["id"], "field", "not once it is open")

## A profile that has just reached a level.
func _at(level: int) -> Dictionary:
	var xp := 0
	for l in range(1, level):
		xp += Progression.xp_for(l)
	return {"xp": xp}

func test_packs_come_with_levels() -> void:
	var p := Progression.ensure({})
	var r := Progression.award_xp(p, 999)
	eq([r["level_before"], r["level_after"], r["packs_earned"], r["unlocks"]], [1, 1, [], []], "not there yet")
	r = Progression.award_xp(p, 1, "test")
	eq([r["level_before"], r["level_after"], r["packs_earned"], r["reason"]], [1, 2, [], "test"], "level 2 brings no pack")
	eq(p["packs"]["field"], 1, "keeps the starter field pack")
	r = Progression.award_xp(p, int(_at(21)["xp"]) - 1000)
	eq([r["level_before"], r["level_after"]], [2, 21], "many levels at once")
	eq(r["packs_earned"], ["field", "tactical", "field", "apex"], "packs arrive at levels 5, 10, 15 and 20")
	eq(r["unlocks"], ["acor", "estalo", "kestrel", "brecha", "butterfly", "harrier"], "levels 3, 5, 8, 12, 15 and 18 open weapons")
	eq(p["packs"], {"field": 3, "tactical": 1, "apex": 1, "vault": 0}, "all of them kept")
	r = Progression.award_xp(p, -500)
	eq([r["amount"], p["xp"]], [0, _at(21)["xp"]], "XP is never taken")
	r = Progression.award_xp(p, int(_at(29)["xp"]) - int(p["xp"]))
	eq(r["unlocks"], ["fagulha", "virote"], "levels 22 and 28 open Fagulha and Virote, once")
	eq(Progression.award_xp(p, 5000)["unlocks"], [], "and not again")

func test_prestige() -> void:
	var p := Progression.ensure(_at(59))
	ok(not Progression.prestige_up(p), "not before the top")
	eq(p["prestige"], 0, "nothing changed")
	Progression.award_xp(p, 9700)
	var apex: int = p["packs"]["apex"]
	ok(Progression.prestige_up(p), "at level 60")
	eq([p["prestige"], p["xp"], p["packs"]["apex"], p["packs"]["vault"], Progression.level_info(p)["level"]], [1, 0, apex + 1, 1, 1], "a star, an apex pack, a vault, level 1 again")
	ok(Progression.is_butterfly_unlocked(p), "the Butterfly is not taken back")
	ok(Progression.is_weapon_unlocked(p, "virote"), "nor are weapons unlocked by level")
	eq(Progression.award_xp(p, int(_at(5)["xp"]))["packs_earned"], ["field"], "the levels bring packs again at level 5")

func test_a_match_pays() -> void:
	var p := Progression.ensure({"mastery": {"merlin": 27.0, "shrike": 3.0}})
	var r := Progression.award_match_xp(p, {"kill": 12, "headshot": 3, "noscope": 1, "medal": 2, "match_complete": 1, "match_win": true, "weapon_kills": {"merlin": 9.0, "shrike": 3.0}, "deaths": 7})
	eq(r["total"], 540 + 60 + 35 + 50 + 200 + 350, "the sum of it")
	eq(r["items"].map(func(i: Dictionary) -> Array: return [i["id"], i["count"], i["xp"]]),
		[["kill", 12, 540], ["headshot", 3, 60], ["noscope", 1, 35], ["medal", 2, 50], ["match_complete", 1, 200], ["match_win", 1, 350]], "line by line, without the empty ones")
	eq([r["level_before"], r["level_after"], r["prestige_before"], r["prestige_after"], r["packs_earned"], p["xp"]], [1, 2, 0, 0, [], 1235], "one level up, no pack at level 2")
	eq(r["unlocks"], ["merlin:fast_mag"], "the Pilum went from 18 to 27 kills")
	eq(p["last_match_xp"], r, "kept for the end screen")
	r["items"].clear()
	eq(p["last_match_xp"]["items"].size(), 6, "as a copy")
	eq(Progression.award_match_xp(Progression.ensure({}), {})["total"], 0, "a match with nothing in it")

func test_weapon_kills_open_attachments() -> void:
	var p := {"mastery": {"merlin": 24.9, "kestrel": 25.0, "acor": 50.0, "harrier": 100.0, "shrike": 25.0 - 1e-9}}
	eq(["merlin", "kestrel", "acor", "harrier", "virote"].map(func(w: String) -> int: return Progression.weapon_level(p, w)), [0, 1, 2, 3, 0], "weapon levels")
	eq(Progression.weapon_kills(p, "merlin"), 24, "whole kills")
	eq(Progression.weapon_kills(p, "shrike"), 25, "seventy-five bots are twenty-five")
	eq(Progression.weapon_kills({"kills_by_weapon": {"merlin": 7}}, "merlin"), 7, "a profile without mastery")
	eq(Progression.next_weapon_unlock(p, "kestrel"), {"id": "ext_mag", "need": 50, "have": 25}, "what comes next")
	eq(Progression.next_weapon_unlock(p, "harrier"), {"id": "", "need": 0, "have": 100}, "nothing left")
	eq(Progression.next_weapon_unlock(p, "knife"), {"id": "butterfly", "need": 25, "have": 0}, "the knife leads to the Butterfly via flying kills")
	ok(Progression.is_attachment_unlocked(p, "kestrel", "fast_mag") and not Progression.is_attachment_unlocked(p, "kestrel", "ext_mag"), "one open, one not")
	ok(not Progression.is_attachment_unlocked(p, "harrier", "silencer"), "nothing the game has not got")

func test_the_butterfly() -> void:
	ok(not Progression.is_butterfly_unlocked({}), "locked at first")
	ok(not Progression.is_butterfly_unlocked(_at(14)), "at 14")
	ok(Progression.is_butterfly_unlocked(_at(15)), "level 15")
	ok(not Progression.is_butterfly_unlocked({"mastery": {"knife": 50.0}}), "knife kills alone do not unlock the Butterfly")
	ok(not Progression.is_butterfly_unlocked({"medals": {"airborne": 20, "wallrun_kill": 4}}), "24 flying kills")
	ok(Progression.is_butterfly_unlocked({"medals": {"airborne": 20, "wallrun_kill": 5}}), "25 flying kills from medals")
	ok(Progression.is_butterfly_unlocked({"weapon_stats": {"peregrine": {"aerial": 15, "wallrun": 10}}}), "25 flying kills from weapon stats")
	var p := Progression.ensure({"medals": {"airborne": 26}})
	eq(Progression.award_match_xp(p, {"kill": 2, "flying": 2})["unlocks"], ["butterfly"], "opened in this match")
	eq(Progression.award_match_xp(p, {"kill": 1, "flying": 1})["unlocks"], [], "not in the next")

func test_weapon_unlock_levels() -> void:
	var p1 := _at(1)
	for w: String in ["peregrine", "merlin", "shrike", "knife"]:
		ok(Progression.is_weapon_unlocked(p1, w), w + " open at level 1")
	for w: String in ["acor", "estalo", "kestrel", "brecha", "butterfly", "harrier", "fagulha", "virote"]:
		ok(not Progression.is_weapon_unlocked(p1, w), w + " locked at level 1")
	eq(Progression.level_info(p1)["next_unlock"]["id"], "acor", "level 3 Acor is next at level 1")
	eq(Progression.level_info(_at(2))["next_unlock"]["id"], "acor", "Acor is next at level 2")
	for w: String in Progression.WEAPON_UNLOCK_LEVELS:
		var req: int = Progression.weapon_unlock_level(w)
		if req > 1:
			ok(not Progression.is_weapon_unlocked(_at(req - 1), w), "%s locked at %d" % [w, req - 1])
			ok(Progression.is_weapon_unlocked(_at(req), w), "%s open at %d" % [w, req])

func test_skin_objectives_and_unlock_all() -> void:
	var p := Progression.ensure({"weapon_stats": {"peregrine": {"ground": 20, "kills": 35, "slide": 15, "headshot": 20, "quickscope": 15, "longshot": 10, "wallrun": 15, "aerial": 20, "noscope": 15}}})
	for s: String in ["carbon", "hazard", "ivory", "cobalt", "relic", "obsidian", "crimson", "azulejo", "solar", "aurora"]:
		ok(SkinCatalog.is_unlocked(p, "peregrine", s), "peregrine " + s + " unlocked by objective")
	ok(not SkinCatalog.is_unlocked(p, "peregrine", "gilt"), "gilt still needs 100 mastery kills")
	var partial := Progression.ensure({"weapon_stats": {"peregrine": {"aerial": 7, "longshot": 4}, "knife": {"flying": 10, "slide": 14, "kills": 40}}})
	eq(SkinCatalog.objective_text(partial, "peregrine", "solar"), "7 / 20 AERIAL KILLS", "solar objective text")
	eq(SkinCatalog.objective_text(partial, "peregrine", "crimson"), "4 / 10 LONGSHOT KILLS", "crimson sniper objective text")
	ok(SkinCatalog.is_unlocked(partial, "knife", "relic") and SkinCatalog.is_unlocked(partial, "knife", "crimson"), "melee relic and crimson")
	ok(not SkinCatalog.is_unlocked(partial, "knife", "obsidian"), "melee obsidian needs 15 slide kills")
	var pack_only := Progression.ensure({"unlocked_skins": ["peregrine:aurora"]})
	ok(SkinCatalog.is_unlocked(pack_only, "peregrine", "aurora"), "pack unlock shortcut works")
	var ua := Progression.ensure({"unlock_all": true})
	ok(Progression.is_weapon_unlocked(ua, "virote") and Progression.is_butterfly_unlocked(ua), "unlock_all opens all weapons")
	ok(Progression.is_attachment_unlocked(ua, "virote", "laser"), "unlock_all opens all attachments")
	ok(SkinCatalog.is_unlocked(ua, "virote", "aurora") and SkinCatalog.is_unlocked(ua, "knife", "ember"), "unlock_all opens all skins")
	# Skin unlock reported in match unlocks when objective completes
	var m := Progression.ensure({"weapon_stats": {"peregrine": {"longshot": 10}}})
	var mr := Progression.award_match_xp(m, {"kill": 1, "weapon_stats": {"peregrine": {"kills": 1, "longshot": 1}}})
	ok("peregrine:crimson" in mr["unlocks"], "completed skin objective reported in match unlocks")
