extends "res://tests/kit.gd"
## Accounts, classes, packs, career, match XP and the lobby: each screen is built as the game builds it, opened and used,
## with a career in it and at both sizes of window. Whatever the match code has of all this is behind it; what it has not
## is played by the interface's own tables (UIData).

const SIZES := [Vector2i(1600, 900), Vector2i(1280, 720)]
const LONG := "WWWWWWWWWWWWWWWWWW" # the widest name there can be: 18 letters
const GOT := {"ok": true, "tier": "tactical", "error": "", "items": [
	{"kind": "skin", "id": "azulejo", "name": "Azulejo", "rarity": "legendary", "weapon_id": "peregrine", "color": Color.WHITE, "duplicate": false, "xp_refund": 0},
	{"kind": "skin", "id": "hazard", "name": "Hazard", "rarity": "common", "weapon_id": "shrike", "color": Color.WHITE, "duplicate": true, "xp_refund": 100},
	{"kind": "skin", "id": "obsidian", "name": "Obsidian", "rarity": "epic", "weapon_id": "acor", "color": Color.WHITE, "duplicate": false, "xp_refund": 0}]}

## What the account autoload does, without a server.
class Account extends Node:
	signal auth_changed(logged_in: bool, username: String)
	signal sync_finished(ok: bool, msg: String)
	var server_url := ""
	var who := ""
	var asked: Array = []
	var brings: Dictionary = {} # the career that is kept with it
	var slow := false # it has not answered yet
	func is_logged_in() -> bool: return who != ""
	func current_username() -> String: return who
	func get_status() -> String: return "synced" if who != "" else "offline"
	func register(u: String, p: String) -> void: _enter("register", u, p)
	func login(u: String, p: String) -> void: _enter("login", u, p)
	func _enter(how: String, u: String, p: String) -> void:
		asked.append([how, u])
		if slow:
			return
		if p != "correct horse":
			sync_finished.emit(false, "Wrong name or password")
			return
		who = u
		auth_changed.emit(true, who)
		MatchManager.profile = brings
		sync_finished.emit(true, "Synced")
	func logout() -> void:
		who = ""
		auth_changed.emit(false, "")
	func save_cloud() -> void:
		asked.append(["save", who])
		sync_finished.emit(true, "Synced")
	func load_cloud() -> void: pass

var _view: SubViewport
var _root: Control
var _kept: Dictionary = {}

# ---------- a window with the interface in it ----------

func _open(at: Vector2i = SIZES[0], profile: Dictionary = _career()) -> void:
	_kept = {"profile": MatchManager.profile, "scale": UI.scale, "still": UIPrefs.reduce_motion, "name": GameConfig.player_name}
	MatchManager.profile = profile
	GameConfig.player_name = LONG
	UIPrefs.reduce_motion = true # everything is in its place at once
	var s := minf(at.y / UI.BASE_H, at.x / UI.BASE_W_MIN) # as GameUI does it
	UI.set_scale(s)
	_view = SubViewport.new()
	_view.size = at
	tree.root.add_child(_view)
	_root = Control.new()
	_root.theme = UI.make_theme()
	_root.scale = Vector2(s, s)
	_root.size = Vector2(at) / s
	_view.add_child(_root)

func _close() -> void:
	_view.free()
	MatchManager.stop_match()
	MatchManager.profile = _kept["profile"]
	GameConfig.player_name = _kept["name"]
	UI.set_scale(_kept["scale"])
	UIPrefs.reduce_motion = _kept["still"]
	UIData._mem = {"classes": [], "active": 0}

func _menu() -> MainMenu:
	var m := MainMenu.new()
	_root.add_child(m)
	m.open_home()
	return m

func _settle(sec: float = 0.16) -> void:
	await tree.create_timer(sec).timeout
	await tree.process_frame

## Some hundred matches in: parts, skins, packs and levels to show, and some that are still shut.
static func _career() -> Dictionary:
	var p: Dictionary = (load("res://scripts/ui/UITour.gd").CAREER as Dictionary).duplicate(true)
	(p["mastery"] as Dictionary).merge({"merlin": 260.0, "peregrine": 130.0, "acor": 55.0, "brecha": 25.0, "virote": 7.0, "shrike": 101.0, "estalo": 12.0, "fagulha": 49.0, "knife": 3.0}, true)
	p["kills_by_weapon"] = {"merlin": 260, "peregrine": 130, "acor": 55, "brecha": 25, "virote": 7, "shrike": 101, "estalo": 12, "fagulha": 49, "knife": 3}
	p.merge({"xp": 21000, "prestige": 0, "packs": {"field": 3, "tactical": 1, "apex": 12}, "unlocked_skins": ["peregrine:azulejo", "acor:obsidian", "shrike:hazard"], "weapon_skins": {}}, true)
	return p

## Everything that shows lies inside `area`, with all it paints; and nothing to be pressed lies over another such thing.
func _fits(top: Control, area: Rect2, where: String) -> void:
	var taps: Array[Control] = []
	for c: Control in [top] + top.find_children("*", "Control", true, false):
		if not c.is_visible_in_tree() or c.size.x <= 0.0 or c.size.y <= 0.0:
			continue
		var at := c.get_global_transform()
		var box := at * Rect2(Vector2.ZERO, c.size)
		var name := "%s: %s" % [where, _name(c)]
		ok(area.grow(1.0).encloses(box), "%s reaches out of its page, %s of %s" % [name, box, area])
		if not (c is Glass or c is Slab): # (their glass throws a shadow around them)
			RenderingServer.canvas_item_set_custom_rect(c.get_canvas_item(), false) # else it tells the size and not the paint
			var paint := RenderingServer.debug_canvas_item_get_rect(c.get_canvas_item())
			if paint.has_area(): # (a letter's own margin is up to three units wide)
				ok(area.grow(3.0).encloses(at * paint), "%s paints outside its page, %s of %s" % [name, at * paint, area])
				ok(not c is Tile or Rect2(Vector2.ZERO, c.size).grow(3.0).encloses(paint), "%s paints beyond its card, %s of %s" % [name, paint, c.size])
		ok(c.get_combined_minimum_size().x <= c.size.x + 0.5 and c.get_combined_minimum_size().y <= c.size.y + 0.5, "%s is smaller than what is in it" % name)
		if c is BaseButton:
			for o in taps:
				ok(not (o.get_global_transform() * Rect2(Vector2.ZERO, o.size)).grow(-1.0).intersects(box.grow(-1.0)), "%s lies over %s" % [name, _name(o)])
			taps.append(c)
	note("%s: %d buttons" % [where, taps.size()])

static func _name(c: Control) -> String:
	var kind: String = (c.get_script() as Script).get_global_name() if c.get_script() != null else ""
	return "%s '%s'" % [kind if kind != "" else c.get_class(), c.get("id") if c.get("id") != null else (c.get("text") if c.get("text") != null else c.name)]

func _area(m: MainMenu) -> Rect2:
	return m._area.get_global_transform() * Rect2(Vector2.ZERO, m._area.size)

# ---------- both windows ----------

func test_every_screen_fits_in_both_windows() -> void:
	for at: Vector2i in SIZES:
		_open(at)
		var win := Rect2(Vector2.ZERO, at)
		var m := _menu()
		var said := "%dx%d" % [at.x, at.y]
		await _settle()
		_fits(m._plate, win, said + " home, account")
		for id: String in ["play", "loadout", "packs", "career", "multiplayer", "settings", "credits", "lobby"]:
			m.open_view(id)
			await _settle()
			_fits(m._pages[id], _area(m), "%s %s" % [said, id])
			if id == "play":
				m.play._solo_btn.pressed.emit()
				await _settle()
				_fits(m.play, _area(m), "%s play solo" % said)
				m.play._modes["freeplay"].pressed.emit()
				await _settle()
				_fits(m.play, _area(m), "%s play freeplay" % said)
				m.play._online_btn.pressed.emit()
				await _settle()
		_fits(m._chip.get_parent(), win, said + " tabs")
		m.lobby.state = LobbyRoom.read(_crowd(), MatchManager.local_id)
		m.lobby._roster.state = m.lobby.state
		await _settle(0.0)
		_fits(m.lobby, _area(m), said + " lobby of sixteen")
		m.open_view("loadout")
		m.loadout._skins_tab.pressed.emit()
		await _settle()
		_fits(m.loadout, _area(m), said + " skin grid")
		_fits(m._frame, win, said + " loadout tabs")
		for c in m.loadout.skins:
			ok(UI.text_w("cond", c.objective, 15) <= c.size.x - 28, c.id + " objective fits at full size")
		m.loadout._parts_tab.pressed.emit()
		for id: String in ["fagulha", "butterfly"]: # no scope; no parts
			m.loadout._show(id)
			await _settle()
			_fits(m.loadout, _area(m), "%s loadout, %s" % [said, id])
		m.open_view("packs")
		m.packs.play(GOT)
		await _settle()
		_fits(m.packs, _area(m), said + " packs, open")
		m.open_account()
		await _settle()
		_fits(m.account, win, said + " account")
		_close()

static func _crowd() -> Dictionary:
	var s := {"status": "waiting", "mode": "ffa", "map_id": "freight", "countdown": 0.0, "votes": {}, "players": []}
	for i in 16:
		var id := "p%d" % (i + 1)
		s["votes"][id] = ["ribeira", "freight", "sandgate"][i % 3]
		s["players"].append({"id": id, "name": LONG, "level": 60 - i, "operator": ["veto", "radar"][i % 2], "ready": i % 3 != 1, "host": i == 0})
	return s

func test_the_end_of_a_match_fits_in_both_windows() -> void:
	for at: Vector2i in SIZES:
		_open(at)
		var board := Scoreboard.new()
		_root.add_child(board)
		MatchManager.start_match("ffa", "ribeira")
		board._before = UIData.before_match()
		board.open_end(MatchManager.local_combatant()["name"])
		board._paid.play({"total": 5000, "items": range(9).map(func(i: int) -> Dictionary: return {"id": "kill", "name": ["Kill", "Match complete"][i % 2], "count": 21, "xp": 2100}),
			"packs": ["field", "tactical", "apex"], "unlocks": ["merlin:fast_mag", "butterfly"], "xp": 21000, "prestige": 1}) # as much as one can bring
		await _settle()
		_fits(board, Rect2(Vector2.ZERO, at), "%dx%d end of a match" % [at.x, at.y])
		var paid := board._paid.get_global_rect()
		ok(not paid.intersects(board._actions.get_global_rect()), "the report lies over the buttons")
		ok(not paid.intersects(board.band.get_global_transform() * board.band.strip()), "the report lies over the result") if board.band.has_method("strip") else null
		_close()

# ---------- the account ----------

func _with_account() -> Account:
	var real := tree.root.get_node_or_null("AccountManager")
	if real != null:
		real.name = "AccountManagerAside"
	var a := Account.new()
	a.name = "AccountManager"
	tree.root.add_child(a)
	return a

func _without_account(a: Account) -> void:
	a.free()
	var real := tree.root.get_node_or_null("AccountManagerAside")
	if real != null:
		real.name = "AccountManager"

func test_the_account_window() -> void:
	eq(AccountModal.fault("ab", "secret1") != "", true, "a name of two letters")
	eq(AccountModal.fault("a b c", "secret1") != "", true, "a name with spaces")
	eq(AccountModal.fault(LONG + "W", "secret1") != "", true, "a name of nineteen")
	eq(AccountModal.fault("Tia_Alzira", "12345") != "", true, "a password of five")
	eq(AccountModal.fault("Tia_Alzira", "123456"), "", "a good pair")
	var a := _with_account()
	_open()
	a.brings = _career()
	a.brings["packs"] = {"field": 9, "tactical": 0, "apex": 0}
	var m := _menu()
	m.open_view("packs")
	await _settle()
	m.open_account()
	await _settle()
	var w := m.account
	ok(w.visible and w._form.visible and not w._held.visible, "signed out it shows the form")
	ok(w.secret.secret, "the password is hidden")
	w._tab_new.pressed.emit()
	ok(w.making and w._tab_new.chosen and not w._tab_in.chosen, "Register is chosen")
	w.user.text = "ab"
	w.submit()
	eq([w.banner.mood, a.asked.size()], [-1, 0], "a bad name is said here and not sent")
	w.user.text = "Tia_Alzira"
	w.secret.text = "wrong one"
	w._tab_in.pressed.emit()
	w.submit()
	eq([w.banner.mood, a.asked, w.visible and w._form.visible], [-1, [["login", "Tia_Alzira"]], true], "a wrong password")
	ok(not w._go.disabled, "and another try")
	w.secret.text = "correct horse"
	w.submit()
	await _settle()
	eq([w.banner.mood, w._held.visible, w._form.visible, w.secret.text], [1, true, false, ""], "signed in")
	eq([UIData.signed_in(), UIData.player_name(), UIData.sync_state()[0]], [true, "Tia_Alzira", "SYNCED"], "what the pill says")
	_fits(w, Rect2(Vector2.ZERO, SIZES[0]), "account, signed in")
	w._sync.pressed.emit()
	eq([a.asked[-1], w.banner.mood], [["save", "Tia_Alzira"], 1], "Sync now")
	w.log_out()
	eq([UIData.signed_in(), w._form.visible, w.banner.mood], [false, true, 1], "logged out")
	eq(m.packs.tiles["field"].count, 3, "the page under it stands as it was")
	w.close()
	await _settle()
	ok(not w.visible, "Play offline closes it")
	eq(m.packs.tiles["field"].count, 9, "and now shows the career that came with the account")
	m.open_view("multiplayer")
	await _settle()
	GameConfig.player_name = "Tia_Alzira"
	GameConfig.settings_changed.emit()
	eq(m.multi._name.text, "Tia_Alzira", "the callsign an account brings is on the page")
	m.open_view("loadout")
	await _settle()
	a.who = "Tia_Alzira"
	m.open_account()
	await _settle()
	var two := InputEventKey.new()
	two.physical_keycode = KEY_2
	two.pressed = true
	_view.push_input(two)
	eq(UIData.active_class(), 0, "the page under the window hears no keys")
	a.who = ""
	w.close()
	m.open_view("packs")
	await _settle()
	a.slow = true
	m.open_account()
	w.secret.text = "correct horse"
	w.submit()
	w.close()
	await _settle()
	m.open_account()
	ok(not w._go.disabled, "closed before the answer came, it can be asked again")
	a.slow = false
	w.secret.text = "wrong one"
	for i in 2: # the first time in the frame in which the window puts it on the name: they must not fight over it
		w.secret.grab_focus()
		await _settle()
	for k: Key in [KEY_ENTER, KEY_X]:
		var key := InputEventKey.new()
		key.keycode = k
		key.physical_keycode = k
		key.unicode = 120 if k == KEY_X else 0
		key.pressed = true
		_view.push_input(key)
	eq([w.banner.mood, w.secret.text.contains("x")], [-1, true], "after a wrong password the next one is typed at once")
	w.close()
	m.open_home()
	await _settle()
	a.brings = _career()
	a.login("Tia_Alzira", "correct horse")
	await _settle()
	eq([m._card.id, is_same(m._career, MatchManager.profile)], ["packs", true], "home shows the career that has come, and still its card")
	_close()
	_without_account(a)

func test_primary_and_secondary_navigation() -> void:
	_open()
	var m := _menu()
	await _settle()
	eq(m._tabs.keys(), ["play", "loadout", "packs", "career", "settings"], "five primary tabs")
	eq(m._nav.keys(), m._tabs.keys() + ["quit"], "home has the same five destinations")
	for pair in [["play", "multiplayer"], ["loadout", "operators"], ["settings", "credits"]]:
		m.open_view(pair[0])
		ok(m._sections[pair[1]].is_visible_in_tree(), "section available from " + pair[0])
		m._sections[pair[1]].pressed.emit()
		await _settle()
		eq([m._view, m._tabs[pair[0]].on, m._sections[pair[1]].chosen], [pair[1], true, true], "secondary route")
		m.back()
		eq(m._view, pair[0], "back to parent")
		m.open_view(pair[1])
		m.open_home()
		await _settle()
		ok(m._nav[pair[0]].has_focus(), "home focuses parent of " + pair[1])
	m.open_view("lobby")
	ok(m._tabs["play"].on, "lobby belongs to play")
	m.lobby.loadout.emit()
	m.open_view("operators")
	m.back()
	m.back()
	eq(m._view, "lobby", "operators preserves lobby return")
	m.back()
	eq(m._view, "multiplayer", "lobby returns to servers")
	_close()

func test_play_online_hides_map_picker_and_solo_shows_it() -> void:
	_open()
	var m := _menu()
	m.open_view("play")
	await _settle()
	ok(m.play.is_online(), "online by default")
	eq([m.play._map_row.visible, m.play._level.visible, m.play._go.text], [false, false, "FIND LOBBY"], "online hides map picker and bot level")
	m.play._solo_btn.pressed.emit()
	await _settle()
	eq([m.play.is_online(), m.play._map_row.visible, m.play._level.visible, m.play._go.text], [false, true, true, "DEPLOY"], "solo shows map picker and bot level")
	m.open_home()
	await _settle()
	eq(m._card.go.text, "DEPLOY", "home card follows solo")
	m.open_view("play")
	await _settle()
	m.play._modes["freeplay"].pressed.emit()
	await _settle()
	eq([m.play.is_online(), m.play._map_row.visible, m.play._kind.visible, m.play._go.text], [false, true, true, "DEPLOY"], "free play shows map picker and targets")
	m.play._online_btn.pressed.emit()
	await _settle()
	eq([m.play.is_online(), m.play.mode != "freeplay", m.play._map_row.visible, m.play._go.text], [true, true, false, "FIND LOBBY"], "returning to online restores competitive mode and hides map picker")
	m.open_home()
	await _settle()
	eq(m._card.go.text, "FIND LOBBY", "home card follows online")
	_close()

func test_pointer_motion_leaves_the_menu_and_map_still() -> void:
	_open()
	UIPrefs.reduce_motion = false
	var m := _menu()
	await _settle(0.5)
	var sheen: Variant = UI.surface("glass").get_shader_parameter("look")
	for id in ["", "play"]:
		if id != "":
			m.open_view(id)
			await _settle(0.6)
		for point: Vector2 in [Vector2(12, 12), Vector2(1570, 860)]:
			var move := InputEventMouseMotion.new()
			move.position = point
			_view.push_input(move)
			await _settle()
			eq(m._flat.position, Vector2.ZERO, "flat menu position")
			ok(m.view.stage.still, "the backstage camera does not track the pointer")
			eq(m.view.stage._look, Vector2.ZERO, "no camera offset")
			ok(not m.play._hero.is_processing(), "map does not pan each frame")
			eq(UI.surface("glass").get_shader_parameter("look"), sheen, "fixed glass sheen")
	_close()

# ---------- the classes ----------

static func _xp_at(level: int) -> int:
	var xp := 0
	for i in range(1, level):
		xp += Progression.xp_for(i)
	return xp

func test_flying_kills_and_unlock_all() -> void:
	_open(SIZES[0], {"xp": 0, "mastery": {"knife": 100}, "medals": {"airborne": 20, "wallrun_kill": 4}})
	var p := UIData.profile()
	eq(UIData.butterfly_goal(), "LVL 15 / 25 FLYING KILLS", "the two unlock routes")
	eq([UIData.flying_kills(), UIData.butterfly_open(), UIData.weapon_open("butterfly")], [24, false, false], "ordinary melee kills do not count")
	p["medals"]["wallrun_kill"] = 5
	ok(UIData.butterfly_open() and UIData.weapon_open("butterfly"), "25 flying kills unlock the butterfly")
	p["medals"] = {}
	p["xp"] = _xp_at(15)
	ok(UIData.butterfly_open(), "level 15 alone unlocks it too")
	p["xp"] = 0
	for flag in [false, true]:
		p["unlock_all"] = flag
		eq([UIData.butterfly_open(), UIData.weapon_open("virote"), UIData.attachment_open("merlin", "laser"),
			UIData.skin_open("merlin", "solar"), UI.finish_unlocked("merlin", "ember"), UI.finish_need("merlin", "ember") == 0],
			[flag, flag, flag, flag, flag, flag], "unlock_all reaches every gate")
	_close()

func test_buy_menu_weapon_levels() -> void:
	_open(SIZES[0], {"xp": 0})
	var shop := BuyMenu.new()
	_root.add_child(shop)
	for mode in ["snd", "ffa", "freeplay"]:
		MatchManager.start_match(mode, "ribeira")
		shop.open()
		eq(shop.cards["harrier"].why, "" if mode == "freeplay" else "LVL 18", mode + " card")
		eq(shop.cards["harrier"].locked, mode != "freeplay", mode + " lock")
		var orders := []
		var collect := func(id: String) -> void: orders.append(id)
		shop.buy_requested.connect(collect)
		shop._buy("harrier")
		eq(orders, ["harrier"] if mode == "freeplay" else [], mode + " order")
		shop.buy_requested.disconnect(collect)
		shop.close(true)
		MatchManager.stop_match()
		await _settle(0.0)
	_close()

func test_skin_objectives_in_both_views() -> void:
	_open(SIZES[0], {"xp": 0, "weapon_stats": {"peregrine": {"aerial": 12, "wallrun": 8, "ground": 5, "slide": 9, "noscope": 4, "longshot": 6}}})
	var page := PageLoadout.new()
	_root.add_child(page)
	UI.full(page)
	page.open()
	await _settle()
	ok(page._parts_row.is_visible_in_tree() and not page._skin_grid.visible, "parts first")
	page._skins_tab.pressed.emit()
	ok(not page._parts_row.visible and page._skin_grid.is_visible_in_tree(), "skins have a separate grid")
	var goals := {"solar": "12 / 20 AERIAL KILLS", "azulejo": "8 / 15 WALL-RUN KILLS", "hazard": "5 / 20 GROUND KILLS",
		"cobalt": "9 / 15 SLIDE KILLS", "aurora": "4 / 15 NO-SCOPE KILLS", "crimson": "6 / 10 LONGSHOT KILLS"}
	for card in page.skins:
		eq(card.goal, SkinCatalog.objective_progress(UIData.profile(), "peregrine", card.id), "progress on " + card.id)
		if goals.has(card.id):
			card.grab_focus()
			eq(card.objective, goals[card.id], "card for " + card.id)
			eq(page._skin_line.objective, goals[card.id] + "   OR PACK", "preview for " + card.id)
	page._show("knife")
	eq(UIData.skin_objective_text("knife", "azulejo"), "0 / 8 WALL-RUN KILLS", "melee uses its own goal")
	_close()

func test_five_classes_for_every_mode() -> void:
	_open()
	var page := PageLoadout.new()
	_root.add_child(page)
	UI.full(page)
	page.open()
	await _settle()
	eq([page.classes.size(), page.skins.size(), page.perks.size(), page.parts.size()], [5, 12, 6, 5], "classes, skins, perks, parts with the two empty ones")
	for i in 5:
		page.use_class(i)
		eq([UIData.active_class(), page.classes[i].chosen, page._shown], [i, true, UIData.class_now()["primary"]], "class %d" % i)
	page.use_class(0)
	page.carry("merlin")
	eq([UIData.class_now()["primary"], page.cards["merlin"].chosen], ["merlin", true], "the rifle of the class")
	for p in page.parts: # all three are open on this one: 260 kills
		if p.id == "fast_mag" or p.id == "laser":
			page.fit_part(p)
	eq(UIData.parts(UIData.class_now(), "primary"), {"mag": "fast_mag", "laser": "laser"}, "both parts on it")
	eq([UIData.weapon_unlock_level("virote"), page.cards["virote"].locked], [28, true], "Virote opens at career level 28")
	page.carry("virote")
	eq(UIData.class_now()["primary"], "merlin", "previewing a locked weapon does not equip it")
	eq(UIData.parts(UIData.class_now(), "primary"), {"mag": "fast_mag", "laser": "laser"}, "rejection keeps both attachments")
	UIData.profile()["xp"] = _xp_at(28)
	page.carry("virote") # seven kills: nothing is open on it
	eq([UIData.class_now()["primary"], page.cards["virote"].locked], ["virote", false], "level 28 equips it")
	eq(UIData.parts(UIData.class_now(), "primary"), {"mag": "", "laser": ""}, "parts that are not open come off")
	for p in page.parts:
		eq(p.locked, p.id != "", "%s on a weapon with seven kills" % p.id)
		page.fit_part(p)
	eq(UIData.parts(UIData.class_now(), "primary"), {"mag": "", "laser": ""}, "and cannot be put on")
	for r in page.perks:
		if r.id in ["overclock", "deadeye"]:
			page.learn(r)
	eq(UIData.class_perks(UIData.class_now()), ["overclock", "deadeye"], "one perk of each kind")
	var open_knife := UIData.butterfly_open()
	page.carry("butterfly")
	eq(UIData.class_now()["melee"], "butterfly" if open_knife else "knife", "the knife that folds, by level or kills")
	page.use_class(1)
	page.use_class(0)
	eq(UIData.class_now()["primary"], "virote", "a class keeps what was put in it")
	_close()

func test_skins_and_their_locks() -> void:
	_open()
	var page := PageLoadout.new()
	_root.add_child(page)
	UI.full(page)
	page.open()
	page._show("peregrine")
	await _settle()
	var shut := page.skins.filter(func(c: PageLoadout.SkinCard) -> bool: return c.locked).map(func(c: PageLoadout.SkinCard) -> String: return c.id)
	ok("solar" in shut and "aurora" in shut and not "azulejo" in shut and not "carbon" in shut, "shut on the KAIROS: %s" % [shut])
	for c in page.skins:
		if c.id == "solar" or c.id == "azulejo":
			page.wear(c)
	eq(UIData.skin("peregrine"), "azulejo", "the one from a pack is worn, the shut one is not")
	eq(UIData.skin("merlin") == "azulejo", false, "on that weapon only")
	eq(page.cards["peregrine"]._pic.skin, "azulejo", "its card shows it")
	UIData.wear("shrike", "hazard") # as the packs page does it
	page.open()
	eq(page.cards["shrike"]._pic.skin, "hazard", "one put on elsewhere shows here too")
	MatchManager.profile = _career() # the game loads the career after the menu has been built
	page.open()
	eq([page.cards["peregrine"]._pic.skin, page.cards["shrike"]._pic.skin], [UIData.skin("peregrine"), UIData.skin("shrike")], "and another career shows its own")
	var kept := GameConfig.finishes
	GameConfig.finishes = {"peregrine": "gilt"}
	UIData.profile()["weapon_skins"]["peregrine"] = "carbon"
	eq(UIData.skin("peregrine"), "gilt", "only skins from packs lie over a finish")
	UIData.wear("peregrine", "azulejo")
	UIData.take_off("peregrine") # as a finish picked in the buy menu does (UI.set_finish, which also saves the settings: not in a test)
	eq(UIData.skin("peregrine"), "gilt", "and come off for one")
	GameConfig.finishes = {"peregrine": "ember"}
	eq(UIData.skin("peregrine"), "carbon", "a finish its kills have not opened is not worn")
	GameConfig.finishes = kept
	for id: String in UIData.skins():
		ok(UIData.rarity_of(id) in UIData.RARITIES and UIData.skin_name(id) != "", "%s has a name and a rarity" % id)
	_close()

func test_parts_change_the_numbers() -> void:
	_open()
	var better := func(on: Dictionary, perks: Array = []) -> Dictionary:
		var out := {}
		for r: Dictionary in UIData.stats("merlin", on, perks):
			between(r["share"], 0.0, 1.0, "%s stays on its bar" % r["label"])
			if r["better"] != 0:
				out[r["label"]] = r["better"]
		return out
	eq(better.call({}), {}, "a bare weapon")
	eq(better.call({"mag": "fast_mag"}), {"Mag": -1, "Reload": 1}, "Fast Mag")
	eq(better.call({"mag": "ext_mag"}), {"Mag": 1, "Reload": -1}, "Extended Mag")
	eq(better.call({"laser": "laser"}), {"ADS": 1, "Recoil": -1}, "Laser")
	eq(better.call({}, ["sleight", ""]), {"Reload": 1, "Swap": 1}, "Sleight")
	var page := PageLoadout.new()
	_root.add_child(page)
	page.open()
	for p in page.parts:
		if p.id == "ext_mag":
			page._try(p)
	eq([page.numbers.rows[0]["better"], str(page._notes._spec["mag_size"])], [1, page.numbers.rows[0]["value"]], "the magazine on the picture is the one in the numbers")
	_close()

# ---------- packs ----------

func test_a_pack_opens() -> void:
	_open()
	UIPrefs.reduce_motion = false
	var page := PagePacks.new()
	_root.add_child(page)
	UI.full(page)
	page.open()
	await _settle()
	page.set_process(false) # the clock of the show is turned by hand
	eq([PagePacks.waiting(), page.tier, page.phase], [16, "apex", "idle"], "what lies there")
	page._on_prestige()
	eq(page._prestige.text, "CONFIRM", "prestige asks once more")
	page.open()
	eq([page._prestige.text, page._sure], ["PRESTIGE", 0.0], "and asks again whoever comes back later")
	page.play(GOT)
	eq([page.phase, page.tier], ["show", "tactical"], "it begins")
	between(page.theatre.lid, -0.001, 0.001, "shut")
	page.advance(PagePacks.CHARGE * 0.9)
	between(page.theatre.charge, 0.5, 1.0, "it lights up")
	eq(page.theatre.glow, UIData.rarity_color("legendary"), "as far as the best thing in it")
	eq(page.cards.all(func(c: PagePacks.Reward) -> bool: return c.modulate.a == 0.0), true, "nothing is out yet")
	page.advance(PagePacks.CHARGE * 0.1 + PagePacks.LID)
	between(page.theatre.lid, 0.9, 1.1, "the lid is up")
	var turned := func() -> Array: return page.cards.map(func(c: PagePacks.Reward) -> bool: return c.turn >= 1.0)
	eq(turned.call(), [false, false, false], "the cards lie face down")
	page.advance(page.length() - page._clock - 0.4)
	eq(turned.call(), [true, true, false], "the best one is the last")
	eq(page.cards.map(func(c: PagePacks.Reward) -> String: return c.item["rarity"]), ["common", "epic", "legendary"], "in that order")
	page.advance(1.0)
	eq([page.phase, turned.call()], ["done", [true, true, true]], "all three")
	eq(page.cards[0].item["xp_refund"], 100, "a duplicate pays")
	page.equip(1)
	eq([UIData.skin("acor"), page.equips[1].text], ["obsidian", "EQUIPPED"], "Equip")
	page.play(GOT)
	page.skip()
	eq([page.phase, turned.call()], ["done", [true, true, true]], "Skip")
	if UIData.script_of("skins") != null: # a real one, with the game's own dice
		page.show_tier("field")
		page._go.pressed.emit()
		eq([page.phase, page._items.size(), UIData.pack_count("field")], ["show", 3, 2], "a pack of the game's")
		page.skip()
	_close()

func test_the_next_pack() -> void:
	eq([2, 5, 10, 7].map(func(l: int) -> String: return UIData.pack_at(l)), ["field", "tactical", "apex", ""], "what a level brings")
	eq(UIData.next_pack({"level": 7, "into": 50, "need": 100})["level"], 8, "after 7")
	between(UIData.next_pack({"level": 7, "into": 50, "need": 100})["share"], 0.74, 0.76, "three quarters from 6 to 8")
	eq(UIData.next_pack({"level": UIData.max_level(), "into": 0, "need": 1}), {}, "none at the top")

# ---------- the career ----------

func test_the_career_page() -> void:
	for p: Dictionary in [_career(), {}]: # an old hand, and somebody who starts the game for the first time
		_open(SIZES[0], p)
		var page := PageCareer.new()
		_root.add_child(page)
		UI.full(page)
		page.open()
		await _settle()
		var l := UIData.level()
		between(l["level"], 1, UIData.max_level(), "level")
		between(UIData.level_share(l), 0.0, 1.0, "its bar")
		_close()
	_open()
	eq([UIData.weapon_level("virote"), UIData.weapon_level("brecha"), UIData.weapon_level("acor"), UIData.weapon_level("merlin")], [0, 1, 2, 3], "weapon levels at 7, 25, 55 and 260 kills")
	_close()

# ---------- what a match pays ----------

func test_what_a_match_pays() -> void:
	_open()
	var before := UIData.before_match()
	eq(UIData.match_report(before)["total"], 0, "nothing yet")
	var p := UIData.profile()
	if UIData.script_of("progression") != null:
		UIData.script_of("progression").call("award_match_xp", p, {"kill": 21, "headshot": 9, "match_complete": 1, "match_win": 1, "weapon_kills": {}})
	else:
		p["kills_by_weapon"]["merlin"] += 21
		p["headshots"] += 9
		p["matches"]["ffa"] = int(p["matches"].get("ffa", 0)) + 1
		p["wins"]["ffa"] = int(p["wins"].get("ffa", 0)) + 1
	var got := UIData.match_report(before)
	ok(got["items"].size() >= 4, "a line each for kills, headshots, the match and the win: %s" % [got["items"]])
	eq(got["items"].reduce(func(a: int, i: Dictionary) -> int: return a + int(i["xp"]), 0), got["total"], "the lines add up")
	between(got["total"], 21 * 100, 6000, "and are worth something")
	_close()

func test_the_report_runs_up_to_a_new_level() -> void:
	_open()
	UIPrefs.reduce_motion = false
	var paid := Scoreboard.XpReport.new()
	_root.add_child(paid)
	paid.size.x = Scoreboard.XpReport.WIDE
	var levels: Array = []
	paid.level_up.connect(func(info: Dictionary) -> void: levels.append(int(info["level"])))
	var xp := 0
	while int(UIData.level({"xp": xp})["level"]) < 6:
		xp += 50
	paid.set_process(false)
	paid.play({"total": 400, "items": [{"id": "kill", "name": "Kill", "count": 4, "xp": 400}], "packs": ["field"], "unlocks": ["merlin:fast_mag"], "xp": xp, "prestige": 0})
	paid.set_process(false)
	eq([int(paid._at_xp()["level"]), levels], [5, []], "it begins where the match began")
	while paid._t < paid.length():
		paid._process(1.0 / 60.0)
	eq([int(paid._at_xp()["level"]), levels], [6, [6]], "the new level is said once")
	eq(paid._things(), [["pack", "field"], ["part", "merlin", "fast_mag"]], "what came with it")
	await _settle(0.0)
	_close()

# ---------- the lobby ----------

func test_a_lobby_is_read_as_it_comes() -> void:
	var s := LobbyRoom.read(_crowd(), "p2")
	eq([s["players"].size(), s["votes"], s["mine"]], [16, {"ribeira": 6, "freight": 5, "sandgate": 5}, "freight"], "who voted for what")
	eq(s["players"].filter(func(p: Dictionary) -> bool: return p["me"]).map(func(p: Dictionary) -> String: return p["id"]), ["p2"], "me")
	eq(LobbyRoom.ahead(s), "ribeira", "the most votes")
	eq(LobbyRoom.ahead(LobbyRoom.read({"map_id": "sandgate", "votes": {"p1": "ribeira", "p2": "sandgate"}}, "p1")), "sandgate", "a draw goes to the one that is set")
	eq(LobbyRoom.ahead(LobbyRoom.read({"map_id": "sandgate"}, "p1")), "sandgate", "no votes")
	eq(LobbyRoom.read({"votes": {"freight": 3}}, "p1")["votes"], {"freight": 3}, "votes that are counted already")

func test_ready_vote_and_start() -> void:
	_open()
	var m := _menu()
	m.play.mode = "ffa"
	m.play.map_id = "ribeira"
	m.open_view("lobby")
	await _settle()
	var room := m.lobby
	eq([room.state["players"].size(), room.leads(), room.is_counting()], [1, true, false], "alone in it, and the one who starts")
	room.vote("freight")
	eq([room.maps["freight"].votes, room.maps["freight"].chosen, room.maps["freight"].leads, room.maps["ribeira"].leads], [1, true, true, false], "a vote")
	room.set_match("snd")
	eq([room.state["mode"], room.modes["snd"].chosen, m.play.mode], ["snd", true, "snd"], "another mode")
	room.start()
	between(room.state["countdown"], 4.5, 5.0, "five seconds")
	eq([room.start_btn.text, room.modes["ffa"].fixed], ["CANCEL", true], "while they run")
	room.start()
	eq([room.is_counting(), room.start_btn.text], [false, "START"], "taken back")
	room.toggle_ready()
	eq([room._me()["ready"], room.ready_btn.text], [true, "NOT READY"], "ready")
	if LobbyRoom._live():
		eq(room.is_counting(), true, "everybody is ready: it starts by itself")
		room.start()
	else:
		var gone := [0]
		room.launch.connect(func() -> void: gone[0] += 1)
		room.start()
		for i in 60:
			room._process(0.1)
		eq([gone[0], room.is_counting(), m.play.map_id], [1, false, "freight"], "at nought the match begins, once, on the map that was voted for")
	room.loadout.emit()
	eq(m._view, "loadout", "to the loadout")
	m.back()
	eq(m._view, "lobby", "and back")
	_close()

func test_a_guest_only_votes() -> void:
	_open()
	var m := _menu()
	m.open_view("lobby")
	await _settle()
	var room := m.lobby
	NetManager.is_connected_client = true
	if LobbyRoom._live():
		MatchManager.lobby_state["players"] = [{"id": "p1", "name": "Host", "level": 3, "operator": "veto", "ready": true, "host": true}, {"id": "p9", "name": "Me", "level": 4, "operator": "radar", "ready": false, "host": false}]
		var was := MatchManager.local_id
		MatchManager.local_id = "p9"
		room.refresh()
		eq([room.leads(), room.start_btn.visible, room.modes["snd"].fixed], [false, false, true], "mode and start are the host's")
		MatchManager.lobby_state["players"][1]["host"] = true
		room.refresh()
		eq([room.leads(), room.start_btn.visible, room.modes["snd"].fixed], [true, true, false], "but the first on a server has them")
		MatchManager.local_id = was
	else:
		room.refresh()
		eq([room.leads(), room.start_btn.visible, room.modes["snd"].fixed], [false, false, true], "mode and start are the host's")
	NetManager.is_connected_client = false
	_close()
