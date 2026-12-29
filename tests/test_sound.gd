extends "res://tests/kit.gd"
## Sound: every event the game asks for has a recording, and a bot match is heard. If the game goes silent again,
## this is where it shows.

const T := 1.0 / 60.0

## Every event name the scripts play (AudioManager's own, the weapon view's, the interface's).
const EVENTS: Array[String] = [
	"shot_shrike", "shot_merlin", "shot_kestrel", "shot_harrier", "shot_peregrine", "shot_shrike_far", "shot_merlin_far", "shot_kestrel_far", "shot_harrier_far", "shot_peregrine_far", "knife_swing", "knife_hit",
	"shot_estalo", "shot_estalo_far", "shot_fagulha", "shot_fagulha_far", "shot_fagulha_rail", "shot_fagulha_rail_far", "shot_acor", "shot_acor_far",
	"shot_brecha", "shot_brecha_far", "shot_virote", "coil_charge", "bolt_stick",
	"acor_lever", "acor_shell", "brecha_pump", "brecha_shell", "virote_crank", "virote_bolt", "estalo_open", "estalo_load", "estalo_close",
	"fagulha_cell_out", "fagulha_cell_in", "rail_vent",
	"bolt", "mag_out", "mag_in", "revolver_cock", "revolver_reload", "dry_fire", "swap_rifle", "swap_knife", "cloth", "shell",
	"scope_in", "scope_out", "hit", "headshot", "kill", "kill_headshot", "bell_toll", "bell_toll_slow", "bomb_siren", "birds_flush", "birds_settle", "bird_flap", "bird_coo", "wind_loop", "footstep_water", "kill_chain_2", "kill_chain_3", "kill_chain_4", "kill_chain_5", "kill_style",
	"damage", "death", "heartbeat", "whiz", "impact", "impact_flesh",
	"footstep_concrete", "footstep_metal", "footstep_wall", "jump", "boost_jump", "land", "land_heavy", "slide",
	"exo_servo_start", "exo_servo_loop", "exo_servo_stop", "exo_burst", "thrust", "exo_tick",
	"grenade_throw", "grenade_bounce", "grenade_flash", "grenade_smoke", "grenade_molly", "grenade_molly_fizzle", "fire_loop",
	"bomb_key", "bomb_planted", "bomb_beep", "bomb_beep_fast", "bomb_alarm", "bomb_defuse", "bomb_defused", "explosion_bomb",
	"round_start", "round_live", "round_win", "round_lose", "match_win", "match_lose", "halftime", "match_point",
	"first_blood", "last_alive", "ui_countdown", "ambience",
	"streak_kite", "streak_stoop", "streak_eyrie", "streak_kite_enemy", "streak_stoop_enemy", "streak_eyrie_enemy",
	"streak_ready_kite", "streak_ready_stoop", "streak_ready_eyrie", "streak_kite_loop", "streak_stoop_loop", "streak_eyrie_loop",
	"streak_kite_end", "streak_stoop_end", "streak_eyrie_end",
	"buy_ok", "buy_fail", "ui_open", "ui_close", "ui_click", "ui_hover", "ui_back", "ui_tab", "ui_operator_select",
	# names older scripts still use
	"weapon_shrike_fire", "weapon_sniper_bolt", "hit_marker", "hit_headshot", "footstep_stone", "exo_boost", "bomb_explode",
	"announcer/match_start", "announcer/you_attack", "announcer/you_defend", "announcer/round_start", "announcer/round_live",
	"announcer/round_win", "announcer/round_lose", "announcer/match_win", "announcer/match_lose", "announcer/halftime",
	"announcer/match_point", "announcer/first_blood", "announcer/last_alive", "announcer/one_v_one",
	"announcer/kill_double", "announcer/kill_triple", "announcer/kill_quad", "announcer/kill_ace",
	"announcer/style_noscope", "announcer/style_quickscope", "announcer/style_wallbang", "announcer/style_knife",
	"announcer/bomb_planted_a", "announcer/bomb_planted_b", "announcer/bomb_defused", "announcer/bomb_exploded", "announcer/bomb_dropped",
	"announcer/time_30", "announcer/time_10", "announcer/count_5", "announcer/count_4", "announcer/count_3", "announcer/count_2", "announcer/count_1",
	"announcer/wingshot", "announcer/round_first", "announcer/round_final", "announcer/style_wallrun",
	"announcer/round_win_strikers", "announcer/round_win_sentinels", "announcer/match_win_strikers", "announcer/match_win_sentinels",
	"wingshot", "clutch",
	"announcer/streak_kite", "announcer/streak_stoop", "announcer/streak_eyrie", "announcer/enemy_kite", "announcer/enemy_stoop", "announcer/enemy_eyrie",
	"announcer/streak_ready_kite", "announcer/streak_ready_stoop", "announcer/streak_ready_eyrie", "announcer/kite_end", "announcer/stoop_end", "announcer/eyrie_end",
]

## What a few bot rounds must make heard, whoever wins.
const HEARD: Array[String] = [
	"footstep_concrete", "jump", "land", "exo_burst", "thrust", "impact", "impact_flesh", "death",
	"round_start", "round_live", "ambience", "announcer/match_start", "announcer/wingshot", "announcer/round_first",
	"announcer/round_live", "announcer/first_blood", "announcer/count_3", "announcer/count_1",
	"announcer/round_win_strikers|announcer/round_win_sentinels", "announcer/match_win_strikers|announcer/match_win_sentinels",
	"grenade_throw", "grenade_bounce", "match_win|match_lose", "round_win|round_lose",
	"shot_shrike|shot_merlin|shot_kestrel|shot_harrier|shot_peregrine|shot_acor|shot_brecha|shot_virote|shot_estalo|shot_fagulha",
]

func test_every_sound_event_has_a_recording() -> void:
	var am: Node = tree.root.get_node("AudioManager")
	var none: Array[String] = []
	for e in EVENTS:
		if not am.has_event(e):
			none.append(e)
	ok(none.is_empty(), "events with no recording: " + ", ".join(none))
	for e: String in am.ALIAS.keys():
		ok(am.has_event(e), "the old name %s leads to a recording" % e)

func test_the_announcer_is_major_in_english_and_never_repeats_a_take() -> void:
	var am: Node = tree.root.get_node("AudioManager")
	var cfg: Node = tree.root.get_node("GameConfig")
	var lang: String = cfg.language
	cfg.language = "en"
	eq(am.announcer_name(), "MAJOR", "the English announcer")
	eq(am.announcer_text("round_first"), "First round. Don't waste it.", "the words of a line with one take")
	var said: Array = []
	var on_say := func(_e: String, who: String, text: String) -> void: said.append([who, text])
	am.announcer_spoke.connect(on_say)
	var last := ""
	for i in 12:
		am.play_announcer("round_live", true) # three takes
		ok(said[-1][1] != "" and said[-1][1] != last, "take %d repeated the one before (%s)" % [i, said[-1][1]])
		last = said[-1][1]
	eq(said[0][0], "MAJOR", "the speaker's name comes with the words")
	cfg.language = "pt"
	eq(am.announcer_name(), "CONDOR", "Portuguese keeps the old voice until MAJOR is recorded in it")
	ok(am.has_event("announcer/round_live"), "and still has its lines")
	cfg.language = lang
	am.announcer_spoke.disconnect(on_say)
	am.call("stop_announcer")

func test_a_bot_match_is_heard() -> void:
	var am: Node = tree.root.get_node("AudioManager")
	var mm: Node = tree.root.get_node("MatchManager")
	seed(5) # the same match every run
	mm.stop_match()
	mm.authority = true
	mm.auto_tick = false
	mm.dedicated = false
	mm.start_match("snd", "ribeira", {"fill_bots": true, "bot_difficulty": "medium", "rounds_to_win": 3, "buy_time": 2.0,
		"round_time": 105.0, "bomb_fuse": 40.0, "max_per_team": 5, "friendly_fire": false})
	# The listener is one of the bots: what a player in its place would hear
	var keep: String = mm.local_id
	mm.local_id = mm.combatants.keys()[0]
	am.reset_log()
	am.call("_on_round_started", 1) # the first round began inside start_match, before the log was cleared
	var ticks := 0
	while mm.phase != "match_end" and ticks < 60 * 150 * 5:
		mm.step(T)
		am.track(T)
		ticks += 1
	mm.local_id = keep
	am.stop_loops()
	eq(mm.phase, "match_end", "the match finished")
	ok(am.missing.is_empty(), "asked for sounds that have no recording: " + str(am.missing.keys()))
	for want in HEARD:
		var any := false
		for e in want.split("|"):
			any = any or am.fired.has(e)
		ok(any, "never heard: " + want)
	var names: Array = am.fired.keys()
	names.sort()
	var line := ""
	for e: String in names:
		line += "%s x%d, " % [e, am.fired[e]]
	note("%d different sound events in %d rounds: %s" % [names.size(), mm.round_number, line.trim_suffix(", ")])
	mm.stop_match()
