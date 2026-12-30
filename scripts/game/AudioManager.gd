extends Node
## Every sound in the game. Other scripts name an event (`play_2d("hit")`); this file knows which recording that is,
## and it listens to the match itself: shots, hits, feet, the exo suit, grenades, the bomb, the announcer.
## So a sound is wired in one place, and `fired` / `missing` say what was asked for (tests/test_sound.gd reads them;
## `--sound-log` on the command line prints every event as it plays).

## Event name -> recording in assets/audio/sfx (without the take number). A name not listed is its own recording.
const ALIAS := {
	"weapon_shrike_fire": "gun_shrike", "weapon_merlin_fire": "gun_merlin", "weapon_kestrel_fire": "gun_kestrel",
	"weapon_harrier_fire": "gun_harrier", "weapon_peregrine_fire": "gun_peregrine",
	# The second set of recordings (tools/audio/gen_shots.mjs, shot_master.py), each with one made from far away
	"shot_shrike": "gun_shrike", "shot_merlin": "gun_merlin", "shot_kestrel": "gun_kestrel",
	"shot_harrier": "gun_harrier", "shot_peregrine": "gun_peregrine",
	"shot_shrike_far": "gun_shrike_far", "shot_merlin_far": "gun_merlin_far", "shot_kestrel_far": "gun_kestrel_far",
	"shot_harrier_far": "gun_harrier_far", "shot_peregrine_far": "gun_peregrine_far",
	# The five newer weapons (tools/audio/weapon_takes.py); the crossbow is not heard from far away
	"shot_acor": "gun_acor", "shot_brecha": "gun_brecha", "shot_virote": "gun_virote", "shot_estalo": "gun_estalo",
	"shot_fagulha": "gun_fagulha", "shot_fagulha_rail": "gun_rail",
	"shot_acor_far": "gun_acor_far", "shot_brecha_far": "gun_brecha_far", "shot_estalo_far": "gun_estalo_far",
	"shot_fagulha_far": "gun_fagulha_far", "shot_fagulha_rail_far": "gun_rail_far",
	"weapon_shrike_reload": "revolver_reload", "weapon_shrike_cock": "revolver_cock",
	"weapon_sniper_reload": "mag_out", "weapon_sniper_bolt": "bolt",
	"hit_marker": "hit", "hit_headshot": "headshot",
	"grenade_flash": "flashbang", "grenade_smoke": "smoke", "grenade_molly": "molly_break", "grenade_molly_fizzle": "smoke",
	"bomb_explode": "explosion_bomb", "ui_buy": "buy_ok",
	"footstep_stone": "footstep_concrete", "footstep_jump": "jump", "footstep_land": "land",
	"exo_slide": "slide", "exo_boost": "exo_burst", "exo_wallrun": "wallrun_start", "thrust": "exo_thrust_loop",
	# Real recordings in place of the synthesised ones (tools/audio/real_sounds.sh); the old files stay in the folder
	"birds_flush": "pigeons_flush", "birds_settle": "pigeons_settle", "bird_flap": "pigeon_flap", "bird_coo": "pigeon_coo",
	"exo_servo_start": "wallrun_start", "exo_servo_loop": "wallrun_loop", "exo_servo_stop": "wallrun_stop",
	# The bullet cam: its drop is made here (_make_drop), the rest is slowed down (see bullet_cam)
	"bullet_air": "wind_loop", "bullet_pass": "whiz", "bullet_thud": "land_heavy",
	# EMP reuses mastered Eyrie pulse audio until bespoke EMP recordings are added
	"streak_emp": "streak_eyrie", "streak_emp_enemy": "streak_eyrie_enemy", "streak_ready_emp": "streak_ready_eyrie",
	"streak_emp_loop": "streak_eyrie_loop", "streak_emp_end": "streak_eyrie_end",
}
## Mix level of each recording in dB (the browser game's table, plus the new exo sounds). Others play at -12.
const LEVEL := {
	"gun_shrike": -12, "gun_merlin": -10, "gun_kestrel": -11, "gun_harrier": -9, "gun_peregrine": -13,
	"gun_shrike_far": -4, "gun_merlin_far": 3, "gun_kestrel_far": 3, "gun_harrier_far": 0, "gun_peregrine_far": -2,
	"gun_acor": -7.7, "gun_brecha": -10, "gun_virote": -12.5, "gun_estalo": -7.9, "gun_fagulha": -12, "gun_rail": -12.3,
	"gun_acor_far": 0, "gun_brecha_far": 1, "gun_estalo_far": -2, "gun_fagulha_far": -4, "gun_rail_far": -6,
	"acor_lever": -13, "acor_shell": -14, "brecha_pump": -18, "brecha_shell": -14, "virote_crank": -12, "virote_bolt": -13,
	"estalo_open": -11, "estalo_close": -12, "fagulha_cell_out": -19, "fagulha_cell_in": -15,
	"coil_charge": -23, "rail_vent": -14, "bolt_stick": -7,
	"bolt": -15, "shell": -24, "dry_fire": -14, "scope_in": -19, "scope_out": -21, "cloth": -24, "mag_out": -16, "mag_in": -14,
	"swap_rifle": -17, "swap_knife": -17, "knife_swing": -11, "knife_hit": -8,
	"hit": -9, "headshot": -8.5, "kill": -8, "kill_headshot": -8, "kill_style": -14, "damage": -8, "death": -7, "heartbeat": -13,
	"kill_chain_2": -12.5, "kill_chain_3": -14, "kill_chain_4": -12, "kill_chain_5": -8.5, # (each a little louder than the one before)
	"footstep_concrete": -11, "footstep_metal": -10, "footstep_wall": -9, "land": -10, "land_heavy": -10, "slide": -9.5,
	"jump": -15, "boost_jump": -11,
	"wind_loop": -12, "bell_toll": -7, "bell_toll_slow": -7, "bomb_siren": -9, "birds_flush": -4, "footstep_water": -6, "exo_burst": -9, "exo_thrust_loop": -14, "exo_thrust_stop": -11, "exo_tick": -16, "exo_servo_start": -11, "exo_servo_stop": -13, "exo_servo_loop": -15,
	"pigeons_flush": -5, "pigeons_settle": -8, "pigeon_flap": -9, "pigeon_coo": -16,
	"wallrun_start": -10, "wallrun_loop": -17, "wallrun_stop": -11,
	"bomb_beep": -10, "bomb_beep_fast": -9, "bomb_key": -13, "bomb_planted": -9, "bomb_defuse": -9, "bomb_defused": -9, "bomb_alarm": -12,
	"explosion_bomb": 0, "flashbang": -3, "smoke": -12, "molly_break": -6, "fire_loop": -12,
	"grenade_bounce": -12, "grenade_throw": -16,
	"whiz": -8, "impact": -12, "impact_flesh": -11,
	"round_start": -14, "round_live": -12, "round_win": -12, "round_lose": -12, "match_win": -11, "match_lose": -11,
	"halftime": -16, "match_point": -12, "first_blood": -12, "last_alive": -12, "clutch": -12,
	"streak_ready": -12, "streak_kite": -16, "streak_stoop": -15, "streak_eyrie": -12, "streak_emp": -11, "streak_enemy": -11,
	"streak_kite_enemy": -17, "streak_stoop_enemy": -14, "streak_eyrie_enemy": -13, "streak_ready_kite": -11, "streak_ready_stoop": -9, "streak_ready_eyrie": -16,
	"streak_kite_end": -15, "streak_stoop_end": -15, "streak_eyrie_end": -13,
	"buy_ok": -16, "buy_fail": -17, "ui_countdown": -16, "ambience": -26,
	"pack_charge_vault": -12, "pack_open_vault": -12, "pack_card_mythic": -16,
}

## The whole mix: every level above is added to this. Lower it to turn everything but the voices and the music down.
const MIX := 8.0
const VOICE_MIX := -4.0
const FOE_FEET := 3.0 # everybody else's steps, slides and landings over your own: they are what you listen for
## Rifle and revolver shots go out through two buses: "Shots" (the crack and the body, its peaks clipped) and
## "ShotTail" (the same shot thrown back by the streets). The tail carries further than the crack, so a far shot is
## mostly its echo. SHOT_BOOST is added to every shot's own level.
const SHOT_BOOST := 0.0
const SHOT_BUS_DB := -4.0 # both shot buses: the one number for "guns louder / quieter"; keeps them under the limiter
const SHOT_TAIL := -1.0
## Metres over which another player's shot turns from the close recording into the distant one.
const SHOT_NEAR_M := 35.0
const SHOT_FAR_M := 80.0
## No thruster is heard longer than this, whatever its player is said to be doing (0.7 s, in a killcam at 0.4 of the speed).
const BURN_MAX := 2.5

## The announcer's sets, best first: a language a set does not have falls back to the next (Portuguese has only the
## old voice so far). GameConfig.announcer_dry picks the MAJOR set without its loudspeaker effect.
const ANNOUNCER_SETS: Array[String] = ["announcer_major", "announcer"]
const ANNOUNCER_DRY_SET := "announcer_major_dry"
const ANNOUNCER_NAMES := {"announcer_major": "MAJOR", "announcer_major_dry": "MAJOR", "announcer": "CONDOR"}

## The announcer started a line: who speaks and the exact words of the take that is playing (for subtitles).
signal announcer_spoke(event: String, speaker: String, text: String)
signal wet_step(pos: Vector3) # a foot came down in tide water (for the splash)

var log_events: bool = false
## What has been asked for since `reset_log()`: event -> times played, and events that had no recording.
var fired: Dictionary = {}
var missing: Dictionary = {}

var _sfx_bank: Dictionary = {}
var _announcer_bank: Dictionary = {"en": {}, "pt": {}}
var _announcer_dry: Dictionary = {"en": {}, "pt": {}}
var _announcer_set: Dictionary = {"en": "announcer", "pt": "announcer"}
var _words: Dictionary = {}      # recording path -> the words spoken in it
var _last_take: Dictionary = {}  # event -> the take played last, so the next one differs
var _music_player: AudioStreamPlayer
var _announcer_player: AudioStreamPlayer
var _ui_pool: Array[AudioStreamPlayer] = []
var _ui_idx: int = 0
var _pool3: Array[AudioStreamPlayer3D] = []
var _idx3: int = 0
var _announcer_queue: Array[String] = []
var _loops: Dictionary = {}   # name -> AudioStreamPlayer or AudioStreamPlayer3D
var _tracks: Dictionary = {}  # player id -> what they were doing last frame
var _heard_as: String = "" # whose ears, and "@" while a killcam has the screen
var _was_active: bool = false
var _beep_t: float = 0.0
var _alarm: bool = false
var _heart_t: float = 0.0
var _wind: float = 0.0
var _tick_t: float = 0.0
var _last_timer: float = 0.0
var _round_kills: int = 0
var _chain: int = 0
var _chain_t: float = 0.0
var _last_alive_said: bool = false
var _streak_loop: String = ""
var _ready_streak: String = ""
var _half_now: bool = false
var _round: int = 0
var _final_round: bool = false
var _coo_t: float = 6.0
var _coo_rng := RandomNumberGenerator.new() # its own dice: the match's must roll the same with or without sound

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_buses()
	_music_player = AudioStreamPlayer.new()
	add_child(_music_player)
	_announcer_player = AudioStreamPlayer.new()
	_announcer_player.finished.connect(_play_next_announcer)
	add_child(_announcer_player)
	for i in 16:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_ui_pool.append(p)
	for i in 32:
		var p3 := AudioStreamPlayer3D.new()
		p3.unit_size = 7.0
		add_child(p3)
		_pool3.append(p3)
	_scan_audio_dir("res://assets/audio/sfx", _sfx_bank)
	for lang: String in ["en", "pt"]:
		for set_name in ANNOUNCER_SETS:
			_scan_audio_dir("res://assets/audio/%s/%s" % [set_name, lang], _announcer_bank[lang])
			if not _announcer_bank[lang].is_empty():
				_announcer_set[lang] = set_name
				break
		_scan_audio_dir("res://assets/audio/%s/%s" % [ANNOUNCER_DRY_SET, lang], _announcer_dry[lang])
	for file: String in ["manifest.json", "announcer_major.manifest.en.json"]:
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/audio/" + file))
		if parsed is Dictionary:
			for ev: Dictionary in parsed.get("events", {}).values():
				for line: Variant in ev.get("lines", []):
					if line is Dictionary:
						_words["res://assets/audio/" + str(line.get("file", ""))] = str(line.get("text", ""))
	_sfx_bank["bullet_drop"] = [_make_drop()]
	log_events = "--sound-log" in OS.get_cmdline_user_args()

func _build_buses() -> void:
	if AudioServer.get_bus_index("Shots") >= 0:
		return
	# Nothing leaves the game over full scale, however many shots land in one frame
	var limit := AudioEffectHardLimiter.new()
	limit.ceiling_db = -1.5 # (of the samples: between them a crack still rises up to 1 dB higher)
	AudioServer.add_bus_effect(0, limit)
	var body := AudioEffectLowShelfFilter.new()
	body.cutoff_hz = 120.0
	body.gain = 1.6 # about +4 dB under 120 Hz: the thump
	var crack := AudioEffectHighShelfFilter.new()
	crack.cutoff_hz = 3200.0
	crack.gain = 1.4 # about +3 dB over 3.2 kHz: the crack
	# Only the tips of the crack are clipped here. Louder than this and every gun ends up the same size
	var clip := AudioEffectDistortion.new()
	clip.mode = AudioEffectDistortion.MODE_CLIP
	clip.drive = 0.0
	clip.keep_hf_hz = 20500.0
	clip.post_gain = -0.8
	_add_bus("Shots", [body, crack, clip])
	var slap := AudioEffectDelay.new()
	slap.dry = 0.0
	slap.tap1_delay_ms = 130.0
	slap.tap1_level_db = -3.0
	slap.tap2_delay_ms = 310.0
	slap.tap2_level_db = -8.0
	var street := AudioEffectReverb.new()
	street.room_size = 0.85
	street.damping = 0.45
	street.spread = 1.0
	street.hipass = 0.15
	street.dry = 0.35
	street.wet = 0.65
	var dull := AudioEffectLowPassFilter.new()
	dull.cutoff_hz = 3800.0
	_add_bus("ShotTail", [slap, street, dull])

func _add_bus(bus_name: String, effects: Array) -> void:
	var i := AudioServer.bus_count
	AudioServer.add_bus(i)
	AudioServer.set_bus_name(i, bus_name)
	AudioServer.set_bus_send(i, "Master")
	AudioServer.set_bus_volume_db(i, SHOT_BUS_DB)
	for fx: AudioEffect in effects:
		AudioServer.add_bus_effect(i, fx)

func _scan_audio_dir(dir_path: String, bank: Dictionary) -> void:
	# The folder lists "name.ogg.import" in an exported game and "name.ogg" in the editor: both give the same key
	if not DirAccess.dir_exists_absolute(dir_path):
		return
	for fname in DirAccess.get_files_at(dir_path):
		var clean := fname.trim_suffix(".import").trim_suffix(".remap")
		var ext := clean.get_extension().to_lower()
		if ext != "mp3" and ext != "wav" and ext != "ogg":
			continue
		var base := clean.get_basename()
		var key := base
		var idx := base.rfind("_")
		if idx > 0 and base.substr(idx + 1).is_valid_int():
			key = base.substr(0, idx)
		var full := dir_path + "/" + clean
		if not ResourceLoader.exists(full):
			continue
		var stream: AudioStream = load(full)
		if stream == null:
			continue
		if not bank.has(key):
			bank[key] = []
		if not bank[key].has(stream):
			bank[key].append(stream)

func reset_log() -> void:
	fired.clear()
	missing.clear()

func _note(event: String, found: bool, where: String) -> void:
	if found:
		fired[event] = int(fired.get(event, 0)) + 1
	else:
		missing[event] = int(missing.get(event, 0)) + 1
	if log_events:
		print("SOUND %-24s %s%s" % [event, where, "" if found else "   (NO RECORDING)"])

## The recording for an event (a random take), or null. Everything that plays a sound effect comes through here.
func _pick_sfx(event_key: String, where: String = "") -> AudioStream:
	if event_key == "":
		return null
	var arr: Array = _sfx_bank.get(ALIAS.get(event_key, event_key), [])
	_note(event_key, not arr.is_empty(), where)
	return _take(event_key, arr)

## One take of several at random, never the one played last.
func _take(key: String, arr: Array) -> AudioStream:
	if arr.is_empty():
		return null
	var i := randi() % arr.size()
	if arr.size() > 1 and i == int(_last_take.get(key, -1)):
		i = (i + 1 + randi() % (arr.size() - 1)) % arr.size()
	_last_take[key] = i
	return arr[i]

func _db(event_key: String, extra: float) -> float:
	return float(LEVEL.get(ALIAS.get(event_key, event_key), -12)) + MIX + extra + linear_to_db(maxf(0.001, GameConfig.sfx_volume))

## A sound with no place: the interface, and everything the local player does or is told.
## `volume_db` is added to the event's own mix level.
func play_2d(event_key: String, volume_db: float = 0.0, pitch_jitter: float = 0.04, bus: String = "Master", pitch: float = 1.0) -> void:
	var stream := _pick_sfx(event_key)
	if stream == null:
		return
	var p := _ui_pool[_ui_idx]
	_ui_idx = (_ui_idx + 1) % _ui_pool.size()
	p.stream = stream
	p.bus = bus
	p.volume_db = _db(event_key, volume_db)
	p.pitch_scale = pitch * randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	p.play()

## A sound at a place in the world, heard by distance and direction.
## `unit` is the distance in metres at which it is heard at its full level.
func play_3d(event_key: String, world_pos: Vector3, volume_db: float = 0.0, max_dist: float = 75.0, unit: float = 7.0, bus: String = "Master", pitch: float = 1.0) -> void:
	var stream := _pick_sfx(event_key, "at (%.0f %.0f %.0f)" % [world_pos.x, world_pos.y, world_pos.z])
	if stream == null:
		return
	var p := _pool3[_idx3]
	_idx3 = (_idx3 + 1) % _pool3.size()
	p.stream = stream
	p.bus = bus
	p.unit_size = unit
	p.volume_db = _db(event_key, volume_db)
	p.max_db = minf(3.0, p.volume_db - 2.0) if bus == "Shots" and not event_key.ends_with("_far") else 3.0 # a shot beside you never beats your own
	# Distance dulls every sound but the bomb's: its last beeps are all treble and were gone at 12 m. Beside you it does not scream
	var bomb := event_key.begins_with("bomb_")
	p.attenuation_filter_cutoff_hz = 20500.0 if bomb else 5000.0
	if bomb: p.max_db = minf(3.0, p.volume_db + 3.0)
	p.max_distance = max_dist
	p.pitch_scale = pitch * randf_range(0.95, 1.05)
	p.global_position = world_pos
	p.play()

## A sound that goes on until it is switched off: `loop("servo:p1", "exo_servo_loop", true)`, then `false`.
## With a position it sits in the world (call again to move it, or to change its level and pitch).
func loop(loop_name: String, event_key: String, on: bool, volume_db: float = 0.0, world_pos: Variant = null, pitch: float = 1.0) -> void:
	var p: Node = _loops.get(loop_name)
	if not on:
		if p != null:
			p.queue_free()
			_loops.erase(loop_name)
		return
	if p != null:
		if world_pos != null:
			p.set("global_position", world_pos)
		p.set("volume_db", _db(event_key, volume_db)) # a loop can swell and fade while it plays
		p.set("pitch_scale", pitch)
		return
	var stream := _pick_sfx(event_key, "loop " + loop_name)
	if stream == null:
		return
	stream = stream.duplicate() # its own copy: the coils are also heard once, and would never stop there
	stream.set("loop", true)
	p = AudioStreamPlayer.new() if world_pos == null else AudioStreamPlayer3D.new()
	add_child(p)
	if world_pos != null:
		p.set("unit_size", 5.0)
		p.set("max_distance", 45.0)
		p.set("global_position", world_pos)
	p.set("stream", stream)
	p.set("volume_db", _db(event_key, volume_db))
	p.set("pitch_scale", pitch)
	p.call("play")
	_loops[loop_name] = p

## The bullet cam. `flying`: the camera has left the muzzle with the round; else it has struck, or (`quiet`) it is all over.
func bullet_cam(flying: bool, quiet: bool = false) -> void:
	loop("bullet_air", "bullet_air", flying, 3.0, null, 1.7)
	if flying:
		play_2d("bullet_drop", 0.0, 0.0)
		play_2d("bullet_pass", 0.0, 0.0, "Master", 0.36) # the whistle of a round going by, drawn out
	elif not quiet:
		play_2d("bullet_thud", 7.0, 0.0, "Master", 0.72)
		play_2d("bullet_drop", -4.0, 0.0, "Master", 1.7)

## The floor going out from under the picture: a low note that falls from 82 to 27 Hz and dies away.
static func _make_drop() -> AudioStreamWAV:
	var rate := 22050
	var data := PackedByteArray()
	data.resize(int(rate * 1.5) * 2)
	var turn := 0.0
	for i in data.size() / 2:
		var t := float(i) / rate
		turn += (27.0 + 55.0 * exp(-t * 4.0)) / rate
		var loud := minf(t / 0.006, 1.0) * exp(-t * 2.6) * minf((1.5 - t) / 0.1, 1.0)
		data.encode_s16(i * 2, int(tanh(sin(turn * TAU) * 1.8) * loud * 30000.0)) # (driven a little, so small speakers have something of it)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	return wav

func stop_loops() -> void:
	for n: String in _loops.keys():
		_loops[n].queue_free()
	_loops.clear()

## The announcer says a line when the one before is done (at most three wait; the rest are dropped).
## `urgent` cuts in at once: the countdown cannot wait its turn.
func play_announcer(event_key: String, urgent: bool = false) -> void:
	# Bomb and side lines belong to Search and Destroy: no other mode ever hears them
	if MatchManager.mode != "snd" and (event_key.begins_with("you_") or event_key.begins_with("bomb_") or event_key.contains("strikers")
			or event_key.contains("sentinels") or event_key == "halftime" or event_key.begins_with("round_") or event_key == "match_point"):
		return
	var lang := GameConfig.language if _announcer_bank.has(GameConfig.language) else "en"
	var found: bool = _announcer_bank[lang].has(event_key)
	_note("announcer/" + event_key, found, "")
	if not found:
		return
	if urgent:
		_announcer_queue.clear()
		_announcer_queue.append(event_key)
		_play_next_announcer()
		return
	if _announcer_queue.size() >= 3:
		return
	_announcer_queue.append(event_key)
	if not _announcer_player.playing:
		_play_next_announcer()

func _play_next_announcer() -> void:
	if _announcer_queue.is_empty():
		return
	var key: String = _announcer_queue.pop_front()
	var lang := GameConfig.language if _announcer_bank.has(GameConfig.language) else "en"
	var dry: bool = GameConfig.announcer_dry and _announcer_dry[lang].has(key)
	var stream := _take("announcer/" + key, _announcer_dry[lang][key] if dry else _announcer_bank[lang].get(key, []))
	if stream == null:
		return
	_announcer_player.stream = stream
	_announcer_player.volume_db = linear_to_db(maxf(0.001, GameConfig.voice_volume)) + VOICE_MIX
	_announcer_player.play()
	announcer_spoke.emit(key, announcer_name(), str(_words.get(stream.resource_path, "")))

func stop_announcer() -> void:
	_announcer_queue.clear()
	_announcer_player.stop()

## Who the announcer is in the language being spoken ("MAJOR" in English, "CONDOR" where only the old voice exists).
func announcer_name() -> String:
	var lang := GameConfig.language if _announcer_bank.has(GameConfig.language) else "en"
	return str(ANNOUNCER_NAMES.get(_announcer_set[lang], "MAJOR"))

## The words of an announcer line when it has exactly one take ("" otherwise: use `announcer_spoke` for those).
func announcer_text(event_key: String) -> String:
	var lang := GameConfig.language if _announcer_bank.has(GameConfig.language) else "en"
	var arr: Array = _announcer_bank[lang].get(event_key, [])
	return str(_words.get(arr[0].resource_path, "")) if arr.size() == 1 else ""

func play_music(track_name: String, loop_it: bool = true) -> void:
	var path := "res://assets/audio/music/%s.mp3" % track_name
	var found := ResourceLoader.exists(path)
	_note("music/" + track_name, found, "")
	if not found:
		return
	var stream: AudioStream = load(path)
	stream.set("loop", loop_it)
	_music_player.stream = stream
	_music_player.volume_db = linear_to_db(maxf(0.001, GameConfig.music_volume)) - 7.0
	_music_player.play()

func stop_music() -> void:
	_music_player.stop()

# ---------------------------------------------------------------------------------------------
# The match, heard
# ---------------------------------------------------------------------------------------------

## Called by MatchManager as it starts (it loads after this node).
func wire(mm: Node) -> void:
	mm.match_started.connect(func(_m: String, _id: String) -> void:
		stop_music()
		_tracks.clear())
	mm.announcement.connect(func(title: String, _sub: String, _accent: String) -> void:
		if title == "HALF-TIME": _half_now = true)
	mm.round_started.connect(_on_round_started)
	mm.phase_changed.connect(_on_phase_changed)
	mm.outro_step.connect(_on_outro_step)
	mm.shot_fired.connect(_on_shot_fired)
	mm.bolt_stuck.connect(func(_id: String, pos: Vector3, _dir: Vector3, _normal: Vector3, _look: String) -> void:
		if not mm.playback["active"]: play_3d("bolt_stick", pos, 0.0, 40.0))
	mm.dry_fired.connect(func(id: String) -> void:
		if id == mm.local_id: play_2d("dry_fire")
		else: play_3d("dry_fire", mm.combatants[id]["pos"], 0.0, 15.0))
	mm.hit_confirmed.connect(_on_hit_confirmed)
	mm.kill_logged.connect(_on_kill_logged)
	mm.milestone_reached.connect(_on_milestone)
	# While a killcam has the screen its own moment is heard, not the match that goes on underneath
	var twice := {"player_hit": _on_player_hit, "heavy_started": _on_heavy_started, "grenade_thrown": _on_grenade_thrown, "grenade_bounced": _on_grenade_bounced, "explosion": _on_explosion}
	for sig: String in twice:
		mm.connect(sig, func(...args: Array) -> void:
			if not mm.playback["active"]: twice[sig].callv(args))
	mm.playback_event.connect(func(sig: String, args: Array) -> void:
		if twice.has(sig): twice[sig].callv(args))
	mm.fire_updated.connect(func(gid: int, cells: PackedVector3Array, _left: float) -> void:
		loop("fire:%d" % gid, "fire_loop", false)
		if not cells.is_empty():
			loop("fire:%d" % gid, "fire_loop", true, 0.0, cells[0] + Vector3(0, 0.4, 0)))
	mm.birds_flushed.connect(func(_perch: int, pos: Vector3, _by: String) -> void:
		play_3d("birds_flush", pos, 0.0, 70.0))
	mm.birds_returned.connect(func(perch: int) -> void:
		if mm.map != null and perch < mm.map.perches.size(): play_3d("birds_settle", mm.map.perches[perch], 0.0, 45.0))
	mm.bomb_state_changed.connect(_on_bomb_state)
	mm.weapon_picked_up.connect(func(id: String, _w: String) -> void:
		if id == _who():
			play_2d("swap_rifle", -6.0)
		elif mm.combatants.has(id):
			play_3d("swap_rifle", mm.combatants[id]["pos"], -10.0, 24.0))
	mm.streak_used.connect(_on_streak_used)
	mm.match_ended.connect(_on_match_ended)

func _team() -> String:
	return str(MatchManager.local_combatant().get("team", ""))

## Whose ears these are: whoever the camera is looking through, the local player otherwise.
func _who() -> String:
	return MatchManager.watched_id if MatchManager.watched_id != "" else MatchManager.local_id

func _on_round_started(round_num: int) -> void:
	var mm := MatchManager
	_round_kills = 0
	_last_alive_said = false
	_alarm = false
	_round = round_num
	for n: String in _loops.keys():
		if n.begins_with("fire:"):
			loop(n, "", false)
	play_2d("round_start")
	if round_num == 1:
		play_2d("wingshot")
		play_announcer("wingshot")
		play_announcer("match_start")
	if mm.mode != "snd":
		return
	var point: int = int(mm.config["rounds_to_win"]) - 1
	_final_round = mm.score_attack == point and mm.score_defense == point
	if round_num == 1 or _half_now:
		if _half_now:
			play_2d("halftime")
			play_announcer("halftime")
		_half_now = false
		play_announcer("you_attack" if _team() == "attack" else "you_defend")
	elif _final_round:
		play_2d("match_point")
		play_announcer("round_final")
	elif maxi(mm.score_attack, mm.score_defense) == point:
		play_2d("match_point")
		play_announcer("match_point")
	else:
		play_announcer("round_start")

func _on_phase_changed(phase: String) -> void:
	var mm := MatchManager
	if phase == "live" and mm.mode == "snd":
		play_2d("round_live")
		play_announcer("round_first" if _round == 1 else "round_live")
	elif phase == "round_end":
		loop("defuse", "", false)

## The result is heard as the play ends (a client knows who won from the outro's own info, not before).
func _on_outro_step(step: String, _seconds: float, info: Dictionary) -> void:
	if step != ("blast" if info.get("reason", "") == "explosion" else "fade"):
		return
	var mm := MatchManager
	var teams: bool = mm.mode == "snd"
	var won: bool = info["winner"] == (_team() if teams else mm.local_id)
	play_2d("round_win" if won else "round_lose")
	if not teams:
		return # the announcer's lines are about rounds; the match has its own at the end
	if won and _last_alive_said and bool(mm.local_combatant().get("alive", false)):
		play_2d("clutch")
	# Who took it on even rounds, how it went for you on odd ones: both sets of lines get heard
	if _round % 2 == 0:
		play_announcer("round_win_strikers" if info["winner"] == "attack" else "round_win_sentinels", true)
	else:
		play_announcer("round_win" if won else "round_lose", true)

func _on_match_ended(winner: String, _summary: Array) -> void:
	var me: Dictionary = MatchManager.local_combatant()
	var won: bool = winner == me.get("team", "") or winner == me.get("name", "")
	stop_loops()
	play_2d("match_win" if won else "match_lose")
	if winner == "attack" or winner == "defense":
		play_announcer("match_win_strikers" if winner == "attack" else "match_win_sentinels", true)
		play_announcer("match_win" if won else "match_lose")
	else:
		play_announcer("match_win" if won else "match_lose", true)
	play_music("sting_victory_01" if won else "sting_defeat_01", false)

func _ears() -> Vector3:
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		return cam.global_position
	return MatchManager.local_combatant().get("pos", Vector3.ZERO) + Vector3(0, 1.6, 0)

func _on_shot_fired(shooter_id: String, weapon_id: String, from: Vector3, to: Vector3, info: Dictionary) -> void:
	if MatchManager.playback["active"] and not info.get("replay", false):
		return
	var mine := shooter_id == _who()
	var is_blade: bool = WeaponDB.get_spec(weapon_id).get("slot", "") == "melee"
	var quiet: bool = is_blade or info.get("silent", false) # heard from near by only
	var key := "knife_swing" if is_blade else "shot_" + weapon_id + ("_rail" if info.get("charge", 0.0) > 0.0 else "")
	if info.get("heavy", false):
		pass # (its swing was heard on the way, see _on_heavy_started)
	elif quiet:
		if mine: play_2d(key)
		else: play_3d(key, from, 0.0, 30.0)
	elif mine:
		play_2d(key, SHOT_BOOST, 0.04, "Shots")
		play_2d(key, SHOT_TAIL, 0.04, "ShotTail")
	else:
		var far := smoothstep(SHOT_NEAR_M, SHOT_FAR_M, from.distance_to(_ears()))
		if far < 0.98:
			play_3d(key, from, SHOT_BOOST + linear_to_db(sqrt(1.0 - far)), 220.0, 22.0, "Shots")
			play_3d(key, from, SHOT_TAIL + linear_to_db(sqrt(1.0 - far)), 260.0, 34.0, "ShotTail")
		if far > 0.02:
			play_3d(key + "_far", from, SHOT_BOOST + linear_to_db(sqrt(far)), 260.0, 34.0, "Shots")
	if key.ends_with("_rail"):
		_say(mine, "rail_vent", from, 0.0, 30.0) # the coils blow off their heat (its hiss begins a moment into the recording)
	var spec: Dictionary = WeaponDB.get_spec(weapon_id)
	if not mine and spec.has("bolt_at") and from.distance_to(_ears()) < 22.0: # the lever or the pump of somebody near by; the local weapon plays its own
		get_tree().create_timer(float(spec["bolt_at"])).timeout.connect(_hands.bind(str(spec["sfx_bolt"]), from))
	if is_blade:
		if str(info.get("hit_id", "")) != "" and not mine:
			play_3d("butterfly_hit" if weapon_id == "butterfly" else "knife_hit", to, 0.0, 30.0)
		return
	if str(info.get("hit_id", "")) == "" and str(info.get("stop_look", "")) != "" and not info.get("ridden", false):
		play_3d("impact", to, 0.0, 45.0)
	if not mine and not quiet:
		# A bullet that passes close by is heard passing
		var ears := _ears()
		var seg := to - from
		var u := clampf((ears - from).dot(seg) / maxf(0.001, seg.length_squared()), 0.0, 1.0)
		if u > 0.05 and from.distance_to(ears) > 6.0 and (from + seg * u).distance_to(ears) < 2.5:
			play_2d("whiz")

## The knife's heavy cut is heard as the arm comes forward, a moment before the blade lands.
func _on_heavy_started(id: String) -> void:
	await get_tree().create_timer(0.28).timeout
	var c: Dictionary = MatchManager.shown(id)
	if c.get("alive", false):
		_say(id == _who(), "knife_swing", c["pos"] + Vector3(0, 1.4, 0), 0.0, 30.0)

func _on_player_hit(victim_id: String, _attacker_id: String, _amount: int, _zone: String, _dir: Vector3, killed: bool, _weapon: String) -> void:
	var c: Dictionary = MatchManager.shown(victim_id)
	if c.is_empty():
		return
	if victim_id == _who():
		play_2d("death" if killed else "damage")
	else:
		play_3d("impact_flesh", c["pos"] + Vector3(0, 1.1, 0), 0.0, 40.0)
		if killed:
			play_3d("death", c["pos"] + Vector3(0, 1.0, 0), 0.0, 45.0)

func _on_grenade_thrown(_id: int, _type: String, owner_id: String, pos: Vector3) -> void:
	if owner_id == _who(): play_2d("grenade_throw")
	else: play_3d("grenade_throw", pos, 0.0, 25.0)

func _on_grenade_bounced(_id: int, pos: Vector3, speed: float) -> void:
	if speed > 1.2: play_3d("grenade_bounce", pos, clampf(speed - 8.0, -12.0, 3.0), 35.0)

func _on_explosion(type: String, pos: Vector3, _r: float) -> void:
	if type == "bomb": play_3d("explosion_bomb", pos, 6.0, 160.0)
	else: play_3d("grenade_" + type, pos, 0.0, 80.0)

func _on_hit_confirmed(_target_id: String, _damage: int, killed: bool, style: Dictionary) -> void:
	play_2d("headshot" if style.get("headshot", false) else "hit", -6.0 if killed else 0.0) # (a kill has its own confirm, on the same frame)

func _on_kill_logged(entry: Dictionary) -> void:
	var mm := MatchManager
	_round_kills += 1
	var mine := str(entry["killer_id"]) == mm.local_id and str(entry["killer_id"]) != ""
	if mine:
		# Your kill: the confirm, louder for a chain, and the announcer on what made it special
		var tags: Array = entry.get("tags", [])
		_chain = _chain + 1 if _chain_t > 0.0 else 1
		_chain_t = 4.5
		# A headshot kill has its own, sharper sound; chains keep theirs
		play_2d("kill_headshot" if entry.get("headshot", false) and _chain < 2 else ("kill" if _chain < 2 else "kill_chain_%d" % mini(5, _chain)))
		if _chain >= 2:
			play_announcer(["kill_double", "kill_triple", "kill_quad", "kill_ace" if mm.mode == "snd" else "wingshot"][mini(5, _chain) - 2]) # (an ace is a whole team down)
		elif tags.has("MIDAIR"):
			play_2d("wingshot")
			play_announcer("wingshot")
		elif tags.has("WALLRUN"):
			play_2d("kill_style")
			play_announcer("style_wallrun")
		else:
			for tag: String in ["NOSCOPE", "QUICKSCOPE", "WALLBANG", "MELEE"]:
				if tags.has(tag):
					play_2d("kill_style")
					play_announcer({"NOSCOPE": "style_noscope", "QUICKSCOPE": "style_quickscope", "WALLBANG": "style_wallbang", "MELEE": "style_knife"}[tag])
					break
	if _round_kills == 1 and str(entry["killer_id"]) != "":
		play_2d("first_blood")
		if not mine or _chain < 2:
			play_announcer("first_blood")
	if mm.mode != "snd" or _last_alive_said:
		return
	var me: Dictionary = mm.local_combatant()
	if me.is_empty() or not me["alive"]:
		return
	var mates := 0
	var foes := 0
	for id: String in mm.combatants.keys():
		var c: Dictionary = mm.combatants[id]
		if c["alive"]:
			if c["team"] == me["team"]: mates += 1
			else: foes += 1
	if mates == 1 and foes > 0:
		_last_alive_said = true
		play_2d("last_alive")
		play_announcer("one_v_one" if foes == 1 else "last_alive")

func _on_bomb_state(state: String, pos: Vector3, site: String, _time_left: float) -> void:
	if state == "planted":
		_beep_t = 0.0
		_alarm = false
		play_3d("bomb_planted", pos, 3.0, 120.0)
		play_announcer("bomb_planted_" + site.to_lower())
	elif state == "defused":
		play_3d("bomb_defused", pos, -2.0, 120.0)
		play_announcer("bomb_defused")
	elif state == "exploded":
		play_announcer("bomb_exploded")
	elif state == "dropped" and _team() == "attack":
		play_announcer("bomb_dropped")

## Your milestone: a stinger, and MAJOR at thirty (the only recording that names a tier is "WINGSHOT!").
func _on_milestone(tier: int, player: String) -> void:
	if player != MatchManager.local_id:
		return
	play_2d("kill_style")
	if tier == 30:
		play_announcer("wingshot")

func _on_streak_used(id: String, streak: String) -> void:
	var c: Dictionary = MatchManager.combatants.get(id, {})
	if c.is_empty():
		return
	if id == MatchManager.local_id or (MatchManager.mode == "snd" and c["team"] == _team()):
		play_2d("streak_" + streak)
		if has_event("announcer/streak_" + streak):
			play_announcer("streak_" + streak)
	else:
		play_2d("streak_%s_enemy" % streak)
		if has_event("announcer/enemy_" + streak):
			play_announcer("enemy_" + streak)

func _process(delta: float) -> void:
	if MatchManager.active and not MatchManager.dedicated:
		track(delta * float(MatchManager.playback["speed"]) if MatchManager.bullet_cam_active else delta) # (no feet run on while the picture hangs)
	elif _was_active:
		_was_active = false
		stop_loops()
		_tracks.clear()

## Once a frame while a match runs: what can only be heard by watching the players (feet, the exo suit, reloads,
## the bomb's beep, the clock). Tests call it once a step.
func track(delta: float) -> void:
	var mm := MatchManager
	if not _was_active:
		_was_active = true
		loop("ambience", "ambience", true)
	_chain_t = maxf(0.0, _chain_t - delta)
	var ears := _who() + ("@" if mm.playback["active"] else "")
	if ears != _heard_as: # a cut to other eyes, to the past or back: no step, landing or loop carries over
		_heard_as = ears
		for id: String in _tracks.keys():
			_quiet(id)
		_tracks.clear()
	for id: String in mm.combatants.keys():
		var c: Dictionary = mm.shown(id)
		if not c.is_empty():
			_track_player(id, c, id == _who(), delta)
	for id: String in _tracks.keys():
		if not mm.combatants.has(id):
			_quiet(id)
			_tracks.erase(id)

	# Pigeons on a perch nearby: a coo now and then, sometimes one shifting its wings
	_coo_t -= delta
	if _coo_t <= 0.0 and mm.map != null:
		_coo_t = _coo_rng.randf_range(5.0, 11.0)
		var near: Array[Vector3] = []
		for i in mm.map.perches.size():
			if not mm.birds.has(i) and mm.map.perches[i].distance_squared_to(_ears()) < 35.0 * 35.0:
				near.append(mm.map.perches[i])
		if not near.is_empty():
			play_3d("bird_flap" if _coo_rng.randf() < 0.25 else "bird_coo", near[_coo_rng.randi() % near.size()], 0.0, 35.0)

	# The bomb: a beep that quickens, an alarm at the end
	if mm.phase == "bomb_planted":
		var fuse: float = mm.bomb["fuse"]
		_beep_t -= delta
		if _beep_t <= 0.0:
			_beep_t = clampf(fuse / 40.0, 0.12, 1.0)
			play_3d("bomb_beep_fast" if fuse < 10.0 else "bomb_beep", mm.bomb["pos"], -6.0 if fuse < 10.0 else -2.0, 70.0) # (up to eight a second)
		if fuse < 5.0 and not _alarm:
			_alarm = true
			play_3d("bomb_alarm", mm.bomb["pos"], 0.0, 90.0)
	# The clock
	var timer: float = mm.phase_timer
	# A hand-cranked siren somewhere in the town, rising to the end; it stops with the bomb
	loop("siren", "bomb_siren", mm.mode == "snd" and mm.phase == "bomb_planted" and timer <= 10.0, -9.0)
	if mm.mode == "snd":
		if mm.phase == "live":
			# The church bell over the roofs: once at thirty seconds, a slower, lower toll at ten
			if _last_timer > 30.0 and timer <= 30.0:
				play_announcer("time_30")
				play_2d("bell_toll", -6.0)
			elif _last_timer > 10.0 and timer <= 10.0:
				play_announcer("time_10")
				play_2d("bell_toll_slow", -6.0)
		elif mm.phase == "buy" and timer < 3.05 and floorf(_last_timer) != floorf(timer) and _last_timer > timer:
			play_2d("ui_countdown")
		# The last five seconds of the round and of the bomb, counted out loud
		if (mm.phase == "live" or mm.phase == "bomb_planted") and timer <= 5.0 and timer > 0.0 and _last_timer > timer \
				and ceilf(_last_timer) != ceilf(timer) and ceilf(timer) <= 5.0:
			play_announcer("count_%d" % int(ceilf(timer)), true)
	_last_timer = timer

	# The local player's own streaks
	var me: Dictionary = mm.local_combatant()
	var ready: String = me.get("ready_streak", "") if not me.is_empty() else ""
	if ready != _ready_streak:
		if ready != "":
			play_2d("streak_ready_" + ready)
			if has_event("announcer/streak_ready_" + ready):
				play_announcer("streak_ready_" + ready)
		_ready_streak = ready
	var running: String = me.get("active_streak", "") if not me.is_empty() and me["alive"] else ""
	if running != _streak_loop:
		if _streak_loop != "":
			loop("streak", "", false)
			play_2d("streak_%s_end" % _streak_loop)
			if has_event("announcer/" + _streak_loop + "_end"):
				play_announcer(_streak_loop + "_end")
		if running != "":
			loop("streak", "streak_%s_loop" % running, true, -8.0)
		_streak_loop = running

func _quiet(id: String) -> void:
	loop("servo:" + id, "", false)
	loop("thrust:" + id, "", false)
	loop("charge:" + id, "", false)
	if id == MatchManager.local_id:
		loop("defuse", "", false)
		loop("wind", "", false) # it whistled on over a body that had stopped

## Somebody else's hands at work on a weapon. Beside you it is as loud and as bright as in your own (3 dB up: what a 3D sound
## gives away to the two ears). Left alone it came up to +3 dB whatever its level: a mate's pump over your own shot.
func _hands(key: String, pos: Vector3) -> void:
	play_3d(key, pos, 0.0, 22.0)
	if pos.distance_to(_ears()) < 4.0:
		var p := _pool3[_idx3 - 1]
		p.max_db = minf(3.0, p.volume_db + 3.0)
		p.attenuation_filter_cutoff_hz = 20500.0 # (it dulls by level, not only by distance)

func _say(mine: bool, key: String, pos: Vector3, db: float = 0.0, dist: float = 32.0) -> void:
	if mine:
		play_2d(key, db, 0.08)
	else:
		play_3d(key, pos, db, dist)

func _track_player(id: String, c: Dictionary, mine: bool, delta: float) -> void:
	var t: Dictionary = _tracks.get(id, {})
	if t.is_empty():
		t = {"state": "grounded", "step": 0.0, "vy": 0.0, "thrust": false, "lit": 0.0, "burn": 0.0, "alive": false, "reloading": false, "held": "", "ammo": 0, "ads": 0.0, "key_t": 0.0, "bomb": false, "defusing": false, "defuse_t": 0.0}
		_tracks[id] = t
	if not c["alive"]:
		if t["alive"]:
			_quiet(id)
			t["alive"] = false
		return
	var pos: Vector3 = c["pos"]
	var vel: Vector3 = c["vel"]
	var state: String = c["move_state"]
	if not t["alive"]:
		t["alive"] = true
		t["state"] = state
		t["thrust"] = c["thrusting"] # (a cut into the middle of a burn does not light it again)
		t["lit"] = 0.0
		t["burn"] = 0.0
		t["reloading"] = c["reloading"]
		t["step"] = 0.0
	if not mine and pos.distance_squared_to(_ears()) > 60.0 * 60.0:
		_quiet(id)
		t["state"] = state
		return
	var speed := Vector2(vel.x, vel.z).length()
	var wall := state.begins_with("wallrun")
	var was: String = t["state"]
	var was_wall := was.begins_with("wallrun")
	var feet := 0.0 if mine else FOE_FEET

	if state != was:
		if wall and not was_wall:
			_say(mine, "exo_servo_start", pos)
		elif was_wall and not wall:
			_say(mine, "exo_servo_stop", pos)
			if vel.y > 2.0:
				_say(mine, "boost_jump", pos) # kicked off the wall
		if state == "sliding":
			_say(mine, "slide", pos, feet)
		elif state == "airborne" and (was == "grounded" or was == "sliding") and vel.y > 2.0:
			_say(mine, "jump", pos)
		elif (state == "grounded" or state == "sliding") and was == "airborne":
			# How hard: the speed the feet came down at, from the frame before
			var impact: float = -float(t["vy"])
			_say(mine, "land_heavy" if impact > 12.0 else "land", pos, feet + clampf((impact - 8.0) * 0.5, -6.0, 4.0))
			t["step"] = 0.0
		t["state"] = state
	t["vy"] = vel.y
	# The servo's whine for as long as the wall-run lasts
	loop("servo:" + id, "exo_servo_loop", wall, 0.0, null if mine else pos)

	# Thrusters: a valve snaps open, the burn swells in behind it and follows the climb, the valve drops shut; a tick when
	# the meter is nearly out. The burn fades by itself after BURN_MAX: the line may go dead in the middle of one
	var thrusting: bool = c["thrusting"]
	if thrusting and not t["thrust"]:
		t["lit"] = 0.0
		_say(mine, "exo_burst", pos, 0.0 if mine else 5.0, 45.0) # (so short a sound needs it, to be heard as far off as it should)
	elif t["thrust"] and not thrusting and t["lit"] > 0.08:
		_say(mine, "exo_thrust_stop", pos, 0.0, 30.0)
	t["thrust"] = thrusting
	t["lit"] += delta
	var lit: bool = thrusting and t["lit"] < BURN_MAX
	var burn := move_toward(t["burn"], lerpf(0.4, 1.0, clampf(vel.y / MoveSim.THRUST_TOP_VY, 0.0, 1.0)) if lit else 0.0, delta / (0.07 if lit else 0.12))
	t["burn"] = burn
	loop("thrust:" + id, "exo_thrust_loop", burn > 0.0 and GameConfig.sfx_volume > 0.0, linear_to_db(burn) + (0.0 if mine else 2.0), null if mine else pos, lerpf(0.86, 1.06, burn))
	if mine:
		# Wind past the ears, rising with the speed above a sprint
		var fx := clampf((speed - MoveSim.SPRINT_SPEED) / (MoveSim.MAX_EXO_HORIZ_SPEED - MoveSim.SPRINT_SPEED), 0.0, 1.0)
		_wind = lerpf(_wind, fx if bool(c["alive"]) else 0.0, minf(1.0, delta * 4.0))
		loop("wind", "wind_loop", _wind > 0.04, lerpf(-22.0, 0.0, _wind))
		_tick_t -= delta
		if thrusting and float(c["boost"]) < 30.0 and _tick_t <= 0.0:
			_tick_t = 0.07 + float(c["boost"]) / 30.0 * 0.16
			play_2d("exo_tick", 0.0, 0.0)

	# Feet: a step every stride, and strides lengthen with speed, so the rhythm follows how fast you go
	if (state == "grounded" or wall) and speed > 1.2:
		t["step"] += speed * delta
		var stride := Feel.stride(speed, c["crouching"], wall)
		if t["step"] >= stride:
			t["step"] = 0.0
			var surface := "footstep_wall"
			if not wall:
				var look: String = MatchManager.map.floor_look(pos) if MatchManager.map != null else ""
				surface = "footstep_metal" if look == "metal" or look == "rust" else "footstep_concrete"
			var soft := -7.0 if c["crouching"] else clampf((speed - MoveSim.SPRINT_SPEED) * 2.2, -8.0, 0.0) # a walk is quiet
			if not wall and float(MatchManager.map_state["tide"]) > 0.0 and MatchManager.map.water_depth(pos, float(MatchManager.map_state["tide"])) > 0.03:
				# In the tide: loud, and crouching does not hide it
				_say(mine, "footstep_water", pos, -4.0 if mine else 0.0, 40.0)
				wet_step.emit(pos)
			else:
				_say(mine, surface, pos, feet + soft + float(LoadoutDB.perk(c["perks"], "footstep_db")), 28.0)

	# Reloads of the others (the local weapon plays its own, stage by stage): a magazine as it begins and, where the weapon
	# has a sound for it, as it is done; a tube with every round that goes in
	var held: String = MatchManager.get_active_weapon(c)
	var rounds := int(c["ammo"])
	if not mine:
		var spec: Dictionary = WeaponDB.get_spec(held)
		var by_round := spec.has("reload_shell")
		var key := ""
		if t["reloading"] and t["held"] == held and rounds > int(t["ammo"]):
			key = str(spec["sfx_reload"] if by_round else spec.get("sfx_loaded", ""))
		elif c["reloading"] and not t["reloading"] and not by_round:
			key = str(spec["sfx_reload"])
		if key != "":
			_hands(key, pos + Vector3(0, 1.2, 0))
	t["reloading"] = c["reloading"]
	t["held"] = held
	t["ammo"] = rounds
	# The coils of a rail pistol, rising as they fill
	var charge: float = c["charge"]
	loop("charge:" + id, "coil_charge", charge > 0.0, lerpf(-10.0, 0.0, charge), null if mine else pos, lerpf(0.8, 2.0, charge))

	# The bomb's keys while planting or defusing, plus a subtle defuse start cue and soft periodic hold tick
	var defusing: float = float(c["defusing"])
	var working: float = maxf(float(c["planting"]), defusing)
	var sound_pos: Vector3 = MatchManager.bomb["pos"] if (MatchManager.bomb.get("status", "") == "planted" and defusing > 0.0) else pos
	if working > 0.0:
		t["key_t"] -= delta
		if t["key_t"] <= 0.0:
			t["key_t"] = 0.32
			if mine:
				play_2d("bomb_key", 0.0, 0.08)
			else:
				play_3d("bomb_key", sound_pos, 0.0, 36.0, 9.0)
	if defusing > 0.0:
		if not t["defusing"]:
			if mine:
				play_2d("bomb_defuse", 0.0, 0.04)
			else:
				play_3d("bomb_defuse", sound_pos, -2.0, 48.0, 12.0)
			t["defuse_t"] = 1.15
		else:
			t["defuse_t"] -= delta
			if t["defuse_t"] <= 0.0:
				t["defuse_t"] = 1.15
				var pitch := lerpf(1.0, 1.18, defusing)
				if mine:
					play_2d("bomb_defuse", -4.0, 0.03, "Master", pitch)
				else:
					play_3d("bomb_defuse", sound_pos, -6.0, 42.0, 10.0, "Master", pitch)
	else:
		t["defuse_t"] = 0.0
	t["defusing"] = defusing > 0.0
	t["bomb"] = working > 0.0

	if mine:
		var ads: float = c["ads_progress"]
		if WeaponDB.is_scoped(MatchManager.get_active_weapon(c)):
			if ads >= 0.5 and t["ads"] < 0.5: play_2d("scope_in")
			elif ads < 0.5 and t["ads"] >= 0.5: play_2d("scope_out")
		t["ads"] = ads
		_heart_t -= delta
		if int(c["hp"]) <= 30 and _heart_t <= 0.0:
			_heart_t = 0.85
			play_2d("heartbeat", 0.0, 0.0)

## True when an event has a recording behind it.
func has_event(event_key: String) -> bool:
	if event_key.begins_with("announcer/"):
		return _announcer_bank["en"].has(event_key.trim_prefix("announcer/")) and _announcer_bank["pt"].has(event_key.trim_prefix("announcer/"))
	return _sfx_bank.has(ALIAS.get(event_key, event_key))
