class_name Hud
extends Control
## Everything on screen during play. Lays out the parts, feeds them from MatchManager and the player's
## state, and owns the full-screen effects: scope glass, flash, damage, low health, announcements.

signal scope_changed(scoped: bool, scope_type: String)

var map: UIMap
var cam: Camera3D
## Set true by the weapon code if it draws its own scope picture: this HUD then leaves the glass alone.
var external_scope := false

var top: HudParts.Top
var radar: HudParts.Radar
var vitals: HudParts.Vitals
var weapon: HudParts.Weapon
var thruster: HudParts.Thruster
var center: HudParts.Center
var markers: HudParts.Markers
var feed: HudParts.Feed
var call_out: HudParts.Call
var prompt: HudParts.Prompt
var eyes: HudParts.Eyes
var orders: HudParts.Orders
var orders_floor_y := 0.0
var team_cash: HudParts.TeamCash
var chat: ChatBox
var countdown := HudParts.Countdown.new()
var letterbox := HudParts.Letterbox.new()
var _riding := false # the bullet cam has the picture

var _scope: ColorRect
var _scope_mat: ShaderMaterial
var _flash: ColorRect
var _hurt: TextureRect
var _low: TextureRect
var _sub: PanelContainer
var _sub_who: Label
var _sub_text: Label
var _sub_tween: Tween
var _perf_label: Label
var _perf_acc := 0.0

var _state: Dictionary = {}
var _flash_a := 0.0
var _hurt_a := 0.0
var _last_hp := 100
var _scoped := false
var _dead := false
var _streak_was: Dictionary = {}
## Looking through a team-mate's eyes: the sights, the health and the rounds are theirs.
var watching := false:
	set(v):
		if v != watching:
			watching = v
			_power()
## A killcam, the end of a round or the shop has the screen: the display is off, only the sights of whoever is watched stay.
var away := false:
	set(v):
		if v == away:
			return
		away = v
		_power()
		if not v:
			Motion.to(center, "modulate:a", 1.0, 0.15)
			if not _held.is_empty():
				call_out.say.callv(_held)
				_held = []
		else:
			orders.open = false
## The seconds before a free for all have the screen: the display comes on as the match does.
var counting := false:
	set(v):
		if v != counting:
			counting = v
			_power()
## The scoreboard is held open over it: only your own health and weapon stay lit.
var covered := false:
	set(v):
		if v != covered:
			covered = v
			markers.hushed = v
			if v:
				orders.open = false
			queue_redraw()
			for c: Control in [_upper, center]:
				Motion.to(c, "modulate:a", 0.0 if v else 1.0, 0.1)
			_sub.position.y += 158.0 if v else -158.0 # the announcer's words, clear of the medals
var _held: Array = [] # words that came meanwhile: said when the display is back
var _lit: Dictionary = {} # the blocks that are on
var _objective_key := ""
var _objective_tween: Tween
var _callout_acc := 0.0
var _hurt_at := -1000 # ms
var _heard := 0 # pictures of the match the host has sent so far
var _silence := 0.0
var _rig: Control # instruments anchored to the viewport
var _upper: Control # and what of it the scoreboard takes the place of

const HALF_BEAT := 1.0 / 60.0 # the instruments repaint 30 times a second, half of them on each half beat
var _beat := 0.0
var _odd := false
var _since := 0.0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## Behind everything it shows: the board has to be read on a bright street too.
func _draw() -> void:
	if covered:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.020, 0.023, 0.028, 0.45))

func _ready() -> void:
	UI.full(self)
	UI.only_when_shown(self)
	# full-screen layers, back to front
	_scope = ColorRect.new()
	_scope_mat = ShaderMaterial.new()
	_scope_mat.shader = load("res://assets/ui/scope.gdshader")
	_scope.material = _scope_mat
	_scope.visible = false
	_add_full(_scope)
	_low = _vignette(Color(0.55, 0.04, 0.05, 0.0))
	_hurt = _vignette(Color(0.9, 0.1, 0.1, 0.0))
	markers = HudParts.Markers.new()
	_add_full(markers)
	center = HudParts.Center.new()
	_add_full(center)
	_add_full(countdown)

	_rig = Control.new()
	_add_full(_rig)
	_upper = Control.new()
	_add_full(_upper)
	_upper.reparent(_rig, false)
	top = HudParts.Top.new()
	_place(top, Control.PRESET_CENTER_TOP, Vector2(-252, 18), Vector2(504, 58))
	radar = HudParts.Radar.new()
	_place(radar, Control.PRESET_TOP_LEFT, Vector2(28, 28), Vector2(184, 184))
	feed = HudParts.Feed.new()
	_place(feed, Control.PRESET_TOP_RIGHT, Vector2(-448, 32), Vector2(420, 150))
	vitals = HudParts.Vitals.new()
	_place(vitals, Control.PRESET_BOTTOM_LEFT, Vector2(28, -164), Vector2(268, 136))
	weapon = HudParts.Weapon.new()
	_place(weapon, Control.PRESET_BOTTOM_RIGHT, Vector2(-380, -182), Vector2(352, 154))
	thruster = HudParts.Thruster.new()
	_place(thruster, Control.PRESET_CENTER_BOTTOM, Vector2(-106, -46), Vector2(212, 24))
	eyes = HudParts.Eyes.new()
	_place(eyes, Control.PRESET_CENTER_BOTTOM, Vector2(-400, -124), Vector2(800, 92))
	call_out = HudParts.Call.new()
	_place(call_out, Control.PRESET_CENTER_TOP, Vector2(-400, 212), Vector2(800, 70)) # under the slot for medals and milestones
	prompt = HudParts.Prompt.new()
	_place(prompt, Control.PRESET_CENTER_BOTTOM, Vector2(-300, -152), Vector2(600, 64))
	orders = HudParts.Orders.new()
	add_child(orders)
	UI.full(orders)
	team_cash = HudParts.TeamCash.new()
	_place(team_cash, Control.PRESET_TOP_LEFT, Vector2(28, 246), Vector2(264, 146))
	chat = ChatBox.new(false)
	_place(chat, Control.PRESET_BOTTOM_LEFT, Vector2(28, -396), Vector2(440, 210))
	for c: Control in [top, radar, feed, vitals, weapon, thruster, eyes, call_out, prompt, orders, team_cash, chat]:
		c.reparent(_rig if c in [vitals, weapon] else _upper, false)
	for c: Control in [top, radar, feed, vitals, weapon, thruster, eyes, markers, orders, team_cash]:
		c.visible = false

	resized.connect(_fit_markers, CONNECT_DEFERRED) # after the panels have moved
	_fit_markers()

	_build_subtitle()

	_perf_label = Label.new()
	_perf_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_perf_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_perf_label.add_theme_font_override("font", UI.font("cond"))
	_perf_label.add_theme_font_size_override("font_size", 13)
	_perf_label.add_theme_color_override("font_color", Color(UI.TEXT, 0.85))
	_perf_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	_perf_label.add_theme_constant_override("shadow_offset_x", 1)
	_perf_label.add_theme_constant_override("shadow_offset_y", 1)
	_place(_perf_label, Control.PRESET_TOP_RIGHT, Vector2(-340, 8), Vector2(312, 20))
	_perf_label.visible = GameConfig.show_fps != "off"

	_flash = ColorRect.new()
	_flash.color = Color(1, 0.99, 0.96, 0)
	_add_full(_flash)
	_flash.visible = false
	_add_full(letterbox)

	MatchManager.state_changed.connect(_on_state)
	MatchManager.kill_logged.connect(_on_kill)
	MatchManager.announcement.connect(_on_announcement)
	MatchManager.bomb_state_changed.connect(_on_bomb)
	# the announcer's own words, as the take that is playing says them
	AudioManager.announcer_spoke.connect(func(_event: String, speaker: String, text: String) -> void:
		if is_visible_in_tree():
			subtitle(speaker, text))
	MatchManager.match_started.connect(func(_m: String, _map: String) -> void: Badges.tally.clear())
	MatchManager.round_started.connect(func(_r: int) -> void: orders.clear())
	MatchManager.team_order_issued.connect(_on_team_order)
	MatchManager.medal_earned.connect(medal)
	MatchManager.milestone_reached.connect(milestone)
	if MatchManager.has_signal("hit_confirmed"):
		MatchManager.connect("hit_confirmed", _on_hit_confirmed)
	if MatchManager.has_signal("local_player_hit"):
		MatchManager.connect("local_player_hit", _on_local_hit)
	MatchManager.playback_event.connect(_on_playback_event)

## The panels the site markers slide round: minimap with its words, health and cash, score, streaks, weapon.
func _fit_markers() -> void:
	markers.solid.clear()
	for r: Rect2 in [radar.get_rect().grow_side(SIDE_BOTTOM, 50), vitals.get_rect(), top.get_rect(), weapon.get_rect()]:
		markers.solid.append(r.grow_individual(24, 35, 24, 22)) # the metres hang under a marker, so more above a panel

func _add_full(c: Control) -> void:
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	UI.full(c)

func _vignette(col: Color) -> TextureRect:
	var t := TextureRect.new()
	t.texture = UI.tex("vignette")
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.modulate = col
	t.visible = false
	_add_full(t)
	return t

func _place(c: Control, preset: int, offset: Vector2, sz: Vector2) -> void:
	add_child(c)
	c.set_anchors_preset(preset)
	c.position = Vector2.ZERO
	c.offset_left = offset.x
	c.offset_top = offset.y
	c.offset_right = offset.x + sz.x
	c.offset_bottom = offset.y + sz.y

# ---------- small composed pieces ----------

func _build_subtitle() -> void:
	_sub = PanelContainer.new()
	_sub.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sub.draw.connect(func() -> void: UI.draw_strip(_sub, Rect2(-60, -5, _sub.size.x + 120, _sub.size.y + 10), 0.9))
	add_child(_sub)
	_sub.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_sub.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_sub.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_sub.offset_bottom = -188
	_sub.offset_top = -188
	var row := UI.hbox(10)
	_sub.add_child(row)
	_sub_who = UI.label("", "cap", UI.ACCENT)
	row.add_child(_sub_who)
	_sub_text = UI.label("", "body", UI.TEXT)
	row.add_child(_sub_text)
	_sub.visible = false

# ---------- public ----------

## `later`: the loading picture is still over it, the display comes on (`away`) as that leaves.
func open(p_map: UIMap, later: bool = false) -> void:
	map = p_map
	radar.map = map
	markers.map = map
	feed.clear()
	_streak_was.clear()
	_dead = false
	_last_hp = 100
	_hurt_a = 0.0
	_flash_a = 0.0
	_flash.color.a = 0.0
	call_out.visible = false
	_sub.visible = false
	orders.clear()
	_on_state()
	_held = []
	_lit.clear()
	covered = false
	away = later
	_power()

func set_dead(dead: bool) -> void:
	_dead = dead
	if dead:
		orders.open = false
	_power()
	center.set_aim(center.ads, center.scoped, dead)

## Which blocks are on: all of them in your own eyes, a team-mate's health and weapon in theirs, the score and the kill
## feed in the moment after your death, none in a killcam, from the end of a round to the start of the next and in the
## seconds before a free for all.
func _power() -> void:
	var on: Array = []
	if not away and not counting:
		on = [top, feed]
		if not _dead:
			on += [radar, vitals, weapon, thruster, markers]
			if MatchManager.mode == "snd" or MatchManager.tutorial:
				on.append(orders)
		elif watching:
			on += [radar, vitals, weapon, eyes]
	for c: Control in [radar, top, feed, vitals, weapon, thruster, eyes, markers, orders]:
		var lit := c in on
		if lit == _lit.get(c, false):
			continue
		_lit[c] = lit
		# Keep live values legible on spawn and when switching spectator targets.
		if lit:
			c.show()
			Motion.to(c, "modulate:a", 1.0, 0.10)
		else:
			var tw := Motion.tween(c, "modulate:a")
			tw.tween_property(c, "modulate:a", 0.0, 0.09)
			tw.tween_callback(c.hide)
	prompt.modulate.a = 1.0 if not _dead and not away else 0.0
	if _dead or away:
		_low.visible = false

## The last points and medals stay over the greying picture; this ends them too.
func quiet() -> void:
	Motion.to(center, "modulate:a", 0.0, 0.12)
	call_out.visible = false

func announce(title: String, sub: String = "", color: Color = UI.TEXT, hold: float = 2.0, icon: String = "") -> void:
	if HudParts.Countdown.due(): # (the seconds say it all)
		return
	if away:
		_held = [title, sub, color, hold, icon]
	else:
		call_out.say(title, sub, color, hold, icon)

func streak_banner(streak_id: String, friendly: bool) -> void:
	for s: Dictionary in WeaponDB.STREAKS:
		if s["id"] == streak_id:
			announce(str(s["name"]).to_upper(), "FRIENDLY" if friendly else "ENEMY", UI.ACCENT if friendly else UI.DANGER, 2.4, "streak-" + streak_id)

## One spoken line, bottom centre. Call it with the words actually spoken.
func subtitle(speaker: String, text: String, hold: float = 2.6) -> void:
	if text == "":
		return
	_sub_who.text = speaker
	_sub_text.text = text
	if _sub_tween != null:
		_sub_tween.kill()
	_sub.visible = true
	_sub.modulate.a = 0.0
	_sub.reset_size()
	_sub.position.x = (size.x - _sub.size.x) * 0.5
	_sub_tween = create_tween()
	_sub_tween.tween_property(_sub, "modulate:a", 1.0, UI.EASE)
	_sub_tween.tween_interval(hold)
	_sub_tween.tween_property(_sub, "modulate:a", 0.0, 0.3)
	_sub_tween.tween_callback(func() -> void: _sub.visible = false)

func hit(killed: bool, headshot: bool, wallbang: bool = false) -> void:
	center.hit(killed, headshot, wallbang)

func _on_hit_confirmed(_target: String, _damage: int, killed: bool, style: Dictionary) -> void:
	center.hit(killed, bool(style.get("headshot", false)), bool(style.get("wallbang", false)))

func _on_playback_event(sig: String, args: Array) -> void:
	if sig != "player_hit":
		return
	var pb: Dictionary = MatchManager.playback
	if not bool(pb.get("active", false)) or str(pb.get("kind", "")) != "killcam":
		return
	if args.size() < 6 or str(args[1]) != str(pb.get("watch_id", "")):
		return
	var killed := bool(args[5])
	var headshot := str(args[3]) == "head"
	var wallbang := killed and "WALLBANG" in (pb.get("tags", []) as Array)
	center.modulate.a = 1.0
	center.hit(killed, headshot, wallbang)

## A hit on the local player, with what the match knows about it (asked for in g/CONTRACT-ui.md).
func _on_local_hit(info: Dictionary) -> void:
	if info.get("wallbang", false):
		center.through_cover()

func flash(intensity: float) -> void:
	_flash_a = maxf(_flash_a, intensity)

## A hit on you. With a position the HUD shows where it came from.
func damage(from_pos: Variant = null, through_cover: bool = false) -> void:
	_hurt_a = 0.55
	_hurt_at = Time.get_ticks_msec()
	if from_pos is Vector3:
		center.damage_from(from_pos, through_cover)

func set_camera(p_cam: Camera3D) -> void:
	cam = p_cam
	center.cam = p_cam
	markers.cam = p_cam

## The player's state, every frame. Only the sights follow at once; the instruments read it on their own beat.
func update_player(s: Dictionary) -> void:
	_state = s
	var scoped: bool = s["scoped"] and (not _dead or watching)
	center.set_aim(s["ads_progress"], scoped, (_dead and not watching) or not s["hip_crosshair"])
	center.set_charge(s["charge"], s["weapon_id"])
	if scoped != _scoped:
		_scoped = scoped
		_scope.visible = scoped and not external_scope
		if scoped:
			_scope_mat.set_shader_parameter("heavy", 1.0 if s["scope_type"] == "heavy" else 0.0)
		markers.faded = scoped
		scope_changed.emit(scoped, str(s["scope_type"]))

func _read_state() -> void:
	var s := _state
	if s.is_empty():
		return
	var me := HudParts.local()
	if _dead:
		if watching:
			var mate: Dictionary = MatchManager.shown(str(s["watching"]))
			vitals.set_state(int(s["watch_hp"]), 0, 0, false, false, false)
			weapon.set_state(s, 0, true)
			var mates := MatchManager.combatants.values().filter(func(c: Dictionary) -> bool: return c["alive"] and c["team"] == me.get("team", "") and c["id"] != me.get("id", "")).size()
			eyes.set_state(str(s["watch_name"]).to_upper(), UI.team_color(str(mate.get("team", ""))) if not UI.solo() else UI.TEXT, mates > 1)
		return
	var hp := int(s["hp"])
	if hp < _last_hp and Time.get_ticks_msec() - _hurt_at > 100:
		damage()
	_last_hp = hp
	var snd := MatchManager.mode == "snd"
	team_cash.visible = snd and MatchManager.phase == "buy" and not away and not covered
	if team_cash.visible:
		team_cash.sync()
	vitals.set_state(hp, int(s.get("armor", 0)), -1 if UI.freeplay() else int(s["money"]), not UI.solo(),
		snd and MatchManager.bomb_state == "carried" and MatchManager.bomb_carrier_id == MatchManager.local_id, snd and s["has_kit"], int(me.get("lives", 3)) if UI.oitc() else -1)
	center.set_breath(float(me.get("breath", -1.0)), str(me.get("breath_state", "")) == "recovering")
	weapon.set_state(s, int(me.get("streak_score", 0)), false)
	thruster.set_state(float(s["boost_ratio"]), bool(s["boost_recharging"]), s["active_streak"] == "stoop", MatchManager.emp_time_against(me))
	_low.visible = hp > 0 and hp <= 30 and not away
	if _low.visible:
		_low.modulate.a = 0.24 + (0.0 if Motion.still() else 0.30 * HudParts.knock(Time.get_ticks_msec() * 0.0016))
	_update_prompt(s)

func _update_prompt(s: Dictionary) -> void:
	var use := UI.action_key("interact")
	if float(s["plant_progress"]) > 0.0:
		var need := MatchManager.PLANT_TIME_SEC * (1.0 - float(s["plant_progress"]))
		prompt.set_state("", "PLANTING", float(s["plant_progress"]), need, "bomb", "", MatchManager.mode == "snd" and MatchManager.phase_timer < need + 1.0)
	elif float(s["defuse_progress"]) > 0.0:
		var total: float = MatchManager.DEFUSE_TIME_KIT if s["has_kit"] else MatchManager.DEFUSE_TIME_NORMAL
		var need := total * (1.0 - float(s["defuse_progress"]))
		prompt.set_state("", "DEFUSING", float(s["defuse_progress"]), need, "defuse_kit" if s["has_kit"] else "bomb", "KIT" if s["has_kit"] else "", MatchManager.bomb_timer < need + 1.0)
	elif bool(s["can_plant"]):
		prompt.set_state(use, "PLANT")
	elif bool(s["can_defuse"]):
		prompt.set_state(use, "DEFUSE")
	elif float(s.get("pickup_progress", 0.0)) > 0.0:
		var prog := float(s["pickup_progress"])
		prompt.set_state("", "PICKING UP " + str(s.get("pickup_weapon_name", "")).to_upper(), prog, MatchManager.PICKUP_TIME_SEC * (1.0 - prog))
	elif bool(s.get("can_pickup_weapon", false)):
		prompt.set_state(use, "HOLD TO PICK UP " + str(s.get("pickup_weapon_name", "")).to_upper())
	elif MatchManager.mode == "snd" and MatchManager.phase == "buy":
		prompt.set_state(UI.action_key("buy_menu"), "BUY")
	else:
		prompt.set_state("", "")

func _objective_text() -> String:
	var me := HudParts.local()
	if MatchManager.mode != "snd" or not me.get("alive", true):
		return ""
	var atk: bool = me.get("team", "attack") == "attack"
	match MatchManager.phase:
		"live":
			if not atk:
				return "HOLD A AND B"
			if MatchManager.bomb_state == "dropped":
				return "GET THE BOMB"
			return "PLANT A OR B" if MatchManager.bomb_carrier_id == MatchManager.local_id else "ESCORT THE BOMB"
		"bomb_planted":
			return "DEFEND THE BOMB" if atk else "DEFUSE AT %s" % MatchManager.bomb_site_name
	return ""

# ---------- match events ----------

func _on_state() -> void:
	if not MatchManager.active:
		return
	top.refresh()
	var obj := _objective_text()
	if obj != _objective_key:
		_objective_key = obj
		radar.objective = obj
		radar.objective_a = 1.0
		# said once, then out of the way
		if _objective_tween != null:
			_objective_tween.kill()
		_objective_tween = create_tween()
		_objective_tween.tween_interval(4.0)
		_objective_tween.tween_property(radar, "objective_a", 0.0, 0.6)
	# streaks going up, yours or theirs
	var my_team: String = HudParts.local().get("team", "")
	for c: Dictionary in MatchManager.combatants.values():
		var now: String = c["active_streak"]
		if now != "" and _streak_was.get(c["id"], "") != now and is_visible_in_tree():
			streak_banner(now, c["id"] == MatchManager.local_id or (not UI.solo() and c["team"] == my_team))
		_streak_was[c["id"]] = now

## The match's medal_earned(id, player) and milestone_reached(tier, player): shown for the local player only.
func medal(id: String, player: String) -> void:
	Badges.add(player, id)
	if player == MatchManager.local_id and is_visible_in_tree():
		center.medal(id)

func milestone(tier: int, player: String) -> void:
	if player == MatchManager.local_id and is_visible_in_tree() and Badges.tier_index(tier) >= 0:
		center.milestone(Badges.tier_index(tier))

func _on_kill(e: Dictionary) -> void:
	feed.push(e)
	if e["killer"] == HudParts.local().get("name", "") and e["victim"] != e["killer"]:
		# the trick bonus: cash in Search and Destroy (beside the cash pop-up), score everywhere else
		var bonus := int(e.get("bonus", 0))
		var points := "+%d" % int(e.get("score", 100))
		if bonus > 0:
			if MatchManager.mode == "snd":
				vitals.bonus(bonus)
			else:
				points += "  +%d" % bonus
		center.kill_note(points)

## The match's own centre-screen words, as it sends them. Long explanations are left out.
func _on_announcement(title: String, sub: String, accent: String) -> void:
	if not is_visible_in_tree():
		return
	if title == "":
		subtitle("", sub)
		return
	if sub.length() > 16:
		sub = ""
	if title == "FREE PLAY" and map != null: # the clock's place says that already
		title = map.title.to_upper()
	announce(title, sub.to_upper(), Color(accent) if accent != "" else UI.TEXT, 2.4 if accent != "" else 1.6)

func _on_bomb(state: String, _pos: Vector3, _site: String, _left: float) -> void:
	if state == "dropped" and is_visible_in_tree():
		announce("BOMB DROPPED", "", UI.ACCENT, 1.4)

func _on_team_order(sender_id: String, team: String, order: String) -> void:
	if team != HudParts.local().get("team", ""):
		return
	var meta := {}
	for o: Dictionary in MatchManager.TEAM_ORDERS:
		if o["id"] == order:
			meta = o
			break
	if meta.is_empty():
		return
	var label := str(meta["label"])
	var ack := str(meta["ack"])
	var sender_name := str(MatchManager.combatants.get(sender_id, {}).get("name", "TEAM"))
	orders.set_active(label)
	if is_visible_in_tree():
		subtitle(sender_name.to_upper(), "%s  ·  %s" % [label, ack])
		AudioManager.play_2d("ui_tab", -12.0)

func _consume_input() -> void:
	var vp := get_viewport()
	if vp != null:
		vp.set_input_as_handled()

func _input(event: InputEvent) -> void:
	if not MatchManager.active or (MatchManager.mode != "snd" and not MatchManager.tutorial) or not (MatchManager.phase in ["buy", "live", "bomb_planted"]):
		orders.open = false
		return
	if _dead or away or covered or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		orders.open = false
		return
	_handle_order_event(event)

func _handle_order_event(event: InputEvent) -> bool:
	if not MatchManager.active or (MatchManager.mode != "snd" and not MatchManager.tutorial) or not (MatchManager.phase in ["buy", "live", "bomb_planted"]):
		orders.open = false
		return false
	if event.is_action_pressed("team_orders") and not event.is_echo():
		orders.begin_wheel(true)
		_consume_input()
		return true
	if event.is_action_released("team_orders"):
		if orders.open and orders.hold_mode:
			var oid := orders.selected_order_id()
			if oid != "":
				MatchManager.issue_team_order(MatchManager.local_id, oid)
			orders.open = false
			_consume_input()
			return true
	if not orders.open:
		return false
	if event is InputEventMouseMotion:
		if orders.drag((event as InputEventMouseMotion).relative) and orders.selected >= 0 and is_visible_in_tree():
			AudioManager.play_2d("ui_tab", -22.0)
		_consume_input()
		return true
	if event is InputEventMouseButton and event.pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var oid := orders.selected_order_id()
		if oid != "":
			MatchManager.issue_team_order(MatchManager.local_id, oid)
		orders.open = false
		_consume_input()
		return true
	if event is InputEventKey and event.pressed and not event.echo:
		var kc := (event as InputEventKey).physical_keycode if (event as InputEventKey).physical_keycode != 0 else (event as InputEventKey).keycode
		var idx: int = kc - KEY_1
		if idx >= 0 and idx < MatchManager.TEAM_ORDERS.size():
			MatchManager.issue_team_order(MatchManager.local_id, str(MatchManager.TEAM_ORDERS[idx]["id"]))
			orders.open = false
			_consume_input()
			return true
	if event.is_action_pressed("pause") or (event is InputEventMouseButton and event.pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT):
		orders.open = false
		_consume_input()
		return true
	return false

# ---------- per frame: only what moves ----------

func _process(delta: float) -> void:
	var riding: bool = MatchManager.bullet_cam_active
	letterbox.metres = ceili(float(MatchManager.playback["shot"].get("left", 0.0))) if riding else 0
	if riding != _riding:
		_riding = riding
		Motion.to(letterbox, "drawn", 1.0 if riding else 0.0, 0.35)
	if _flash_a > 0.0:
		_flash_a = maxf(0.0, _flash_a - delta * 0.45)
		_flash.color.a = _flash_a
		_flash.visible = _flash_a > 0.0
	if _hurt_a > 0.0:
		_hurt_a = maxf(0.0, _hurt_a - delta * 1.3)
		_hurt.modulate.a = _hurt_a
		_hurt.visible = _hurt_a > 0.0
	center.tick(delta)
	counting = HudParts.Countdown.due()
	countdown.follow(not away and not covered, delta)
	if call_out.visible:
		call_out.tick(delta)
	if orders.visible:
		orders.tick(delta)
		if orders.open and orders.hold_mode and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not Input.is_action_pressed("team_orders"):
			var oid := orders.selected_order_id()
			if oid != "":
				MatchManager.issue_team_order(MatchManager.local_id, oid)
			orders.open = false
	if markers.visible:
		markers.track()
	if thruster.visible:
		thruster.tick(delta)
	_perf_acc += delta
	if _perf_acc >= 0.25:
		_perf_acc = 0.0
		_update_perf()
	_since += delta
	_beat += delta
	orders.top_y = radar.position.y + radar.size.y + 30.0 + (28.0 * radar.objective_a if radar.objective != "" else 0.0)
	if team_cash.visible:
		orders.top_y = team_cash.position.y + team_cash.tall() + 8.0
	if orders_floor_y > 0.0:
		orders.top_y = maxf(orders.top_y, orders_floor_y)
	if _beat < HALF_BEAT:
		return
	_beat = fmod(_beat, HALF_BEAT)
	_odd = not _odd
	if _odd:
		_read_state()
		_listen(_since)
		top.refresh()
		vitals.tick(_since)
		feed.tick(_since)
		_callout_acc += _since
		_since = 0.0
		return
	if not radar.visible or cam == null or not is_instance_valid(cam):
		return
	var fwd := -cam.global_transform.basis.z
	radar.follow(cam.global_position, wrapf(rad_to_deg(atan2(fwd.x, -fwd.z)), 0.0, 360.0))
	if _callout_acc > 0.2 and map != null:
		_callout_acc = 0.0
		radar.callout = map.callout_at(cam.global_position - Vector3(0, 1.4, 0)).to_upper()

## Joined, and nothing has come from the host for a second: the clock's line says so.
func _listen(delta: float) -> void:
	_silence = _silence + delta if NetManager.is_connected_client and NetManager.snapshots_received == _heard else 0.0
	_heard = NetManager.snapshots_received
	top.lost = _silence > 1.0

func _update_perf() -> void:
	if _perf_label == null:
		return
	var mode := GameConfig.show_fps
	_perf_label.visible = mode != "off"
	if not _perf_label.visible:
		return
	var fps := Engine.get_frames_per_second()
	if mode == "fps":
		_perf_label.text = "%d FPS" % fps
		return
	var ms := 1000.0 / maxf(float(fps), 1.0)
	var parts: Array[String] = ["%d FPS" % fps, "%.1f MS" % ms]
	if GameConfig.upscaler == "fsr2":
		parts.append("FSR 2.2 %d%%" % roundi(GameConfig.render_scale * 100.0))
	elif GameConfig.upscaler == "fsr1" and GameConfig.render_scale < 0.99:
		parts.append("FSR 1.0 %d%%" % roundi(GameConfig.render_scale * 100.0))
	if NetManager.is_connected_client and multiplayer.multiplayer_peer is ENetMultiplayerPeer \
			and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		var p := (multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(1)
		if p != null:
			parts.append("%d PING" % int(p.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)))
	_perf_label.text = "  |  ".join(parts)
