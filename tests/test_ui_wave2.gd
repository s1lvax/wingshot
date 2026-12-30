extends "res://tests/kit.gd"
## Accounts, classes, packs, career, match XP and the lobby: each screen is built as the game builds it, opened and used,
## with a career in it and at both sizes of window. Whatever the match code has of all this is behind it; what it has not
## is played by the interface's own tables (UIData).

const SIZES := [Vector2i(1600, 900), Vector2i(1280, 720)]
const LONG := "WWWWWWWWWWWWWWWWWW" # the widest name there can be: 18 letters
const GOT := {"ok": true, "tier": "tactical", "error": "", "items": [
	{"kind": "skin", "id": "solar", "name": "Solar", "rarity": "legendary", "weapon_id": "peregrine", "color": Color.WHITE, "duplicate": false, "xp_refund": 0},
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
	func load_cloud() -> void:
		asked.append(["sync", who])
		sync_finished.emit(true, "Synced")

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
	p.merge({"xp": 21000, "prestige": 0, "packs": {"field": 3, "tactical": 1, "apex": 12}, "unlocked_skins": ["peregrine:cobalt", "acor:obsidian", "shrike:hazard"], "weapon_skins": {}}, true)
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
		_fits(m._frame, win, said + " home, account")
		for id: String in ["play", "loadout", "operators", "packs", "career", "lobby"]:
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
			if id == "packs":
				for group: String in PagePacks.GALLERIES:
					m.packs.select(group)
					await _settle(0.04)
					_fits(m.packs, _area(m), said + " vault " + group)
			if id == "career":
				for section: String in PageCareer.SECTIONS:
					m.career.select(section)
					await _settle(0.04)
					_fits(m.career, _area(m), said + " career " + section)
		for drawer: String in MainMenu.DRAWERS:
			m.open_view(drawer)
			await _settle()
			_fits(m._overlay, win, said + " drawer " + drawer)
			if drawer == "settings":
				for i in SettingsPanel.SECTIONS.size():
					m.settings.show_section(i)
					await _settle(0.04)
					_fits(m._overlay, win, said + " settings " + SettingsPanel.SECTIONS[i])
			m.back()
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
			ok(UI.text_w("cond", c.objective, 15) <= m.loadout._skin_line.size.x * 0.5, c.id + " objective fits at full size")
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

## The rail opens every slot of the loadout, and what opens fits.
func test_every_loadout_view_fits_in_both_windows() -> void:
	for at: Vector2i in SIZES:
		_open(at)
		var m := _menu()
		m.open_view("loadout")
		var page := m.loadout
		var shows := func(what: String, weapon: String, open: String, under: Control) -> void:
			await _settle()
			_fits(page, _area(m), "%dx%d loadout, %s" % [at.x, at.y, what])
			eq(page.slots.keys().filter(func(s: String) -> bool: return page.slots[s].chosen), [open], what + ": the open card of the rail")
			eq(page._shown, weapon, what + ": on the stage")
			var trays: Array = page._shelves.values() + [page._parts_row, page._skin_grid, page._reticle_box, page._deck]
			eq(trays.filter(func(t: Control) -> bool: return t.is_visible_in_tree()), [under], what + ": one tray and no other")
			eq(page.stage.is_visible_in_tree(), true, what + ": the stage")
		var kit := UIData.class_now().duplicate(true)
		var gun: String = kit["primary"]
		await shows.call("primary weapons", gun, "primary", page._shelves["primary"])
		page._parts_tab.pressed.emit()
		await shows.call("attachments", gun, "primary", page._parts_row)
		ok(page._optic_tab.visible, "a scoped rifle has a reticle")
		page._optic_tab.pressed.emit()
		await shows.call("reticles", gun, "primary", page._reticle_box)
		eq(page._reticles.size(), 7, "standard and mythic reticles")
		page._skins_tab.pressed.emit()
		await shows.call("skins", gun, "primary", page._skin_grid)
		page.slots["secondary"].pressed.emit()
		await shows.call("secondary weapons", kit["secondary"], "secondary", page._shelves["secondary"])
		page._parts_tab.pressed.emit()
		await shows.call("secondary attachments", kit["secondary"], "secondary", page._parts_row)
		ok(not page._optic_tab.visible and not page._reticle_box.visible, "a sidearm has none")
		page.slots["melee"].pressed.emit()
		await shows.call("blades", kit["melee"], "melee", page._shelves["melee"])
		eq([page._guns_tab.text, page._parts_tab.visible], ["BLADES", false], "a blade has no attachments")
		page._show("butterfly")
		await shows.call("butterfly", "butterfly", "melee", page._shelves["melee"])
		page._skins_tab.pressed.emit()
		await shows.call("skins of a blade", "butterfly", "melee", page._skin_grid)
		for key: String in ["perk1", "perk2"]:
			page.slots[key].pressed.emit()
			await shows.call(key, "butterfly", key, page._deck)
			ok(not page._guns_tab.visible and not page._skins_tab.visible, "no tabs over the perks")
			eq(m.get_viewport().gui_get_focus_owner().get("id"), kit[key], "the focus is on the equipped perk")
		eq(UIData.class_now(), kit, "looking round changes nothing")
		page.perks[2].pressed.emit()
		eq([UIData.class_now()["perk1"], page.slots["perk1"].chosen], [page.perks[2].id, true], "a press on a perk puts it in the loadout")
		page.slots["primary"].pressed.emit()
		await shows.call("back to the primary", gun, "primary", page._shelves["primary"])
		var two := InputEventKey.new()
		two.physical_keycode = KEY_2
		two.pressed = true
		_view.push_input(two)
		eq([UIData.active_class(), page.classes[1].chosen, page._shown], [1, true, UIData.class_now()["primary"]], "the key 2 takes the second loadout")
		_close()
	for id: String in UIData.perks():
		ok(UI.icon("res://assets/ui/perks/perk_%s.png" % id) != null, id + " has its picture")

static func _crowd() -> Dictionary:
	var s := {"status": "waiting", "mode": "ffa", "map_id": "freight", "countdown": 0.0, "votes": {}, "players": []}
	for i in 16:
		var id := "p%d" % (i + 1)
		s["votes"][id] = ["ribeira", "freight", "sandgate"][i % 3]
		s["players"].append({"id": id, "name": LONG, "level": 60 - i, "operator": ["veto", "radar"][i % 2], "host": i == 0})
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
	eq([a.asked[-1], w.banner.mood], [["sync", "Tia_Alzira"], 1], "Sync now")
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
	eq([m._view, is_same(m._career, MatchManager.profile)], ["play", true], "Play stays home with the career that came")
	_close()
	_without_account(a)

func _press_escape() -> void:
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	_view.push_input(esc)

func _click_beside() -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = Vector2(8, 8)
	click.global_position = click.position
	click.pressed = true
	_view.push_input(click)

func test_mandatory_account_gate() -> void:
	for at: Vector2i in SIZES:
		var said := "%dx%d required account" % [at.x, at.y]
		var a := _with_account()
		_open(at)
		a.brings = _career()
		var m := MainMenu.new()
		_root.add_child(m)
		var w := m.account
		ok(not w.required, "a run without a screen asks nobody")
		m.open_account()
		await _settle()
		_click_beside()
		await _settle()
		ok(not w.visible, "not required, a click beside it closes it")
		m.open_account()
		await _settle()
		_press_escape()
		await _settle()
		ok(not w.visible, "and so does Escape")
		w.required = true
		m.open_home()
		await _settle()
		ok(w.visible and w._form.visible, "home asks for it by itself")
		var held := func(when: String) -> void:
			eq([w._offline.visible, w._quit.visible, w._title.visible, w._hints.visible, w._hints_held.visible], [false, true, true, false, true], when + ": quit, and no play offline")
			for way: Callable in [w.close, _press_escape, _click_beside]:
				way.call()
				await _settle()
				ok(w.visible and w.is_open, "%s: %s does not close it" % [when, way.get_method()])
		await held.call("signed out")
		ok(w.user.has_focus(), "the name has the focus")
		w.user.release_focus()
		await held.call("with no line in use")
		_fits(w, Rect2(Vector2.ZERO, at), said)
		var deployed := []
		m.deploy.connect(func(mode: String, _map: String) -> void: deployed.append(mode))
		m.open_view("play")
		m.play._solo_btn.pressed.emit()
		m._quick_start()
		m._deploy()
		m._find_lobby("ffa", "")
		eq([m._view, deployed, MatchManager.active, MatchManager.lobby_state["status"] == "countdown"], ["", [], false, false], "no page and no match behind it")
		w.user.text = "Tia_Alzira"
		w.secret.text = "wrong one"
		w.submit()
		eq([w.banner.mood, w.is_open], [-1, true], "a wrong password")
		_fits(w, Rect2(Vector2.ZERO, at), said + ", refused")
		w.secret.text = "correct horse"
		w.submit()
		await _settle()
		ok(not w.visible, "signed in: it goes")
		eq([m._view, m.play._go.has_focus(), is_same(m._career, MatchManager.profile)], ["play", true, true], "and leaves the menu, with the career that came")
		m.open_view("lobby")
		await _settle()
		eq(m._view, "lobby", "every page opens now")
		m.open_account()
		await _settle()
		eq([w._held.visible, w._quit.visible, w._title.visible], [true, false, false], "signed in it is the old window")
		_fits(w, Rect2(Vector2.ZERO, at), said + ", signed in")
		w.close()
		await _settle()
		ok(not w.visible, "which closes")
		a.logout()
		await _settle()
		eq([w.visible, m._view, MatchManager.lobby_state["status"] == "countdown"], [true, "", false], "logged out: it is back, and the lobby is left")
		await held.call("logged out")
		a.login("Tia_Alzira", "correct horse")
		a.logout()
		await _settle()
		ok(w.visible, "thrown out while it was still fading: it is back")
		_close()
		_without_account(a)

func test_mandatory_update_gate() -> void:
	for at: Vector2i in SIZES:
		var said := "%dx%d required update" % [at.x, at.y]
		_open(at)
		var m := MainMenu.new()
		_root.add_child(m)
		m.open_home()
		await _settle()
		Boot.flag_update("99.0.0")
		await _settle()
		ok(m.update_modal.holds() and m.update_modal.is_open and m.update_modal.visible, said + ": update modal opens")
		m.open_view("play")
		await _settle()
		eq(m._view, "", said + ": blocks opening play")
		_press_escape()
		await _settle()
		ok(m.update_modal.is_open and m.update_modal.visible, said + ": escape does not dismiss")
		_fits(m.update_modal, Rect2(Vector2.ZERO, at), said)
		Boot.clear_update()
		m.update_modal.hide_modal()
		_close()

func test_primary_and_secondary_navigation() -> void:
	_open()
	var m := _menu()
	await _settle()
	eq(m._tabs.keys(), ["play", "loadout", "operators", "packs", "career"], "five primary tabs")
	eq([m._view, m._tabs["packs"].text], ["play", "VAULT"], "Play is home and cases live in Vault")
	for id: String in m._tabs:
		m._tabs[id].pressed.emit()
		await _settle()
		ok(m._tabs[id].chosen, "tab follows " + id)
		eq(m._pages.keys().filter(func(k: String) -> bool: return m._pages[k].is_visible_in_tree()), [id], "one page")
	m.open_home()
	m.play._lobby.grab_focus()
	m.play._lobby.pressed.emit()
	await _settle()
	eq([m._drawer, m._view], ["multiplayer", "play"], "directory above Play")
	_press_escape()
	await _settle()
	ok(m.play._lobby.has_focus(), "focus returns to Lobby")
	m._settings.grab_focus()
	m._settings.pressed.emit()
	await _settle()
	ok(m.settings.is_ancestor_of(_view.gui_get_focus_owner()), "settings owns focus")
	_press_escape()
	await _settle()
	ok(m._settings.has_focus(), "focus returns to Settings")
	_press_escape()
	eq(m._drawer, "quit", "Escape offers native quit")
	m.back()
	m.open_view("lobby")
	ok(m._tabs["play"].chosen, "lobby belongs to play")
	m.lobby.loadout.emit()
	m.open_view("operators")
	m.back()
	eq(m._view, "lobby", "operators preserves lobby return")
	m.back()
	eq(m._view, "play", "leave returns to Play")
	_close()

func test_play_online_intel_is_separate_from_solo_and_votes() -> void:
	_open()
	var m := _menu()
	await _settle()
	var page := m.play
	ok(page.is_online(), "online by default")
	eq([page._map_row.visible, page._level.visible, page._go.text], [true, false, "QUICK JOIN"], "rotation previews and mode only")
	var before := page.map_id
	page._maps["aftermath"].pressed.emit()
	eq([page.intel, page.preview_id(), page.map_id, MatchManager.lobby_state["votes"]], [true, "aftermath", before, {}], "intel does not pick or vote")
	m.back()
	ok(not page.intel, "Escape closes intel first")
	page._solo_btn.pressed.emit()
	page._maps["aftermath"].pressed.emit()
	eq([page.is_online(), page.map_id, page._level.visible, page._go.text], [false, "aftermath", true, "DEPLOY"], "solo map and difficulty")
	page._modes["freeplay"].pressed.emit()
	eq([page.is_online(), page._map_row.visible, page._kind.visible, page._go.text], [false, true, true, "DEPLOY"], "free play shows map picker and targets")
	page._online_btn.pressed.emit()
	eq([page.is_online(), page.mode, page._go.text], [true, "snd", "QUICK JOIN"], "competitive mode restored")
	page._modes["ffa"].pressed.emit()
	var requested := []
	page.find_lobby.connect(func(mode: String, map_id: String) -> void: requested.append([mode, map_id]))
	page._go.pressed.emit()
	eq(requested, [["ffa", ""]], "Quick Join sends only the selected mode")
	eq([m._view, m.lobby.state["votes"]], ["lobby", {}], "votes only begin in room")
	_close()

func test_pointer_motion_leaves_the_menu_and_map_still() -> void:
	_open()
	UIPrefs.reduce_motion = false
	var m := _menu()
	await _settle(0.5)
	var sheen: Variant = UI.surface("glass").get_shader_parameter("look")
	for id in ["play", "operators"]:
		if id != "":
			m.open_view(id)
			await _settle(0.6)
		for point: Vector2 in [Vector2(12, 12), Vector2(1570, 860)]:
			var move := InputEventMouseMotion.new()
			move.position = point
			_view.push_input(move)
			await _settle()
			eq(m._flat.position, Vector2.ZERO, "flat menu position")
			if id == "operators":
				ok(m.view.stage.still, "the backstage camera does not track the pointer")
				eq(m.view.stage._look, Vector2.ZERO, "no camera offset")
			else:
				ok(m.view.stage == null, "Play uses static map art")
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

func test_the_shop_has_the_blades_and_fits_in_both_windows() -> void:
	for at: Vector2i in SIZES:
		_open(at, {"xp": 0})
		var shop := BuyMenu.new()
		_root.add_child(shop)
		for side: String in ["attack", "defense", "freeplay"]:
			var free := side == "freeplay"
			var where := "shop, %s, %s" % [side, at]
			MatchManager.profile["unlock_all"] = false
			MatchManager.start_match("freeplay" if free else "snd", "ribeira")
			var me := MatchManager.local_combatant()
			if not free:
				me["team"] = side
			shop.open()
			await _settle()
			_fits(shop, Rect2(Vector2.ZERO, at), where)
			var foot := 0.0
			for id: String in shop.cards:
				eq(shop.cards[id].is_visible_in_tree(), (free or not id.begins_with("streak_")) and (side == "defense" or id != "defuse_kit"), "%s: %s" % [where, id])
				if shop.cards[id].is_visible_in_tree():
					foot = maxf(foot, shop.cards[id].get_global_rect().end.y)
			ok(foot < shop._strip.get_global_rect().position.y, "%s: the cards end above what you carry, %s" % [where, foot])
			# The blades: one worn, the other to be earned, but for free play
			var other: BuyMenu.Card = shop.cards["butterfly"]
			var orders := []
			var collect := func(id: String) -> void: orders.append(id)
			shop.buy_requested.connect(collect)
			shop._buy("butterfly")
			shop._buy("knife")
			eq([other.why, other.locked, shop.cards["knife"].why, orders], ["" if free else "LVL 15", not free, "EQUIPPED", ["butterfly"] if free else []], where + ": the lock")
			MatchManager.profile["unlock_all"] = true
			shop.refresh()
			shop._show("butterfly")
			eq([other.why, shop._go.visible, shop._go.label, shop._go.price], ["", true, "TAKE" if free else "EQUIP", ""], where + ": open, and free")
			eq(shop._stats._rows.map(func(r: Array) -> String: return r[0]), ["Cycle", "Body", "Move"], where + ": with the numbers a blade has, and no magazine")
			var money: int = me["money"]
			MatchManager.try_buy(MatchManager.local_id, "butterfly")
			shop.refresh()
			eq([other.why, other.chosen, shop.cards["knife"].why, shop.cards["knife"].chosen, shop._strip._slots[2], me["money"]], ["EQUIPPED", true, "", false, "butterfly", money], where + ": swapped, down to slot 3")
			shop.buy_requested.disconnect(collect)
			shop.close(true)
			MatchManager.stop_match()
			await _settle(0.0)
		MatchManager.start_match("ffa", "ribeira")
		shop.open()
		await _settle()
		_fits(shop, Rect2(Vector2.ZERO, at), "shop, ffa, %s" % at)
		eq(shop._ffa_box.position.y, 0.0, "free for all: nothing of the shop holds a place above the loadouts")
		_close()
	var panel := HudParts.Weapon.new()
	for id: String in ["knife", "butterfly", "shrike"]:
		panel.s = {"weapon_id": id}
		eq(panel._blade(), id != "shrike", "in the HUD without rounds: " + id)
	panel.free()

func test_skin_objectives_in_both_views() -> void:
	_open(SIZES[0], {"xp": 0, "weapon_stats": {"peregrine": {"aerial": 12, "wallrun": 8, "ground": 5, "slide": 9, "noscope": 4, "longshot": 6}}})
	var page := PageLoadout.new()
	_root.add_child(page)
	UI.full(page)
	page.open()
	await _settle()
	page._parts_tab.pressed.emit()
	ok(page._parts_row.is_visible_in_tree() and not page._skin_grid.visible, "attachments have a tab")
	page._skins_tab.pressed.emit()
	ok(not page._parts_row.visible and page._skin_grid.is_visible_in_tree(), "skins have a separate grid")
	var goals := {"solar": "12 / 20 AERIAL KILLS", "hazard": "5 / 20 GROUND KILLS",
		"cobalt": "9 / 15 SLIDE KILLS", "crimson": "6 / 10 LONGSHOT KILLS"}
	for card in page.skins:
		eq(card.goal, SkinCatalog.objective_progress(UIData.profile(), "peregrine", card.id), "progress on " + card.id)
		if goals.has(card.id):
			card.grab_focus()
			eq(card.objective, goals[card.id], "card for " + card.id)
			eq(page._skin_line.objective, goals[card.id] + "   OR PACK", "preview for " + card.id)
	page._show("knife")
	eq(UIData.skin_objective_text("knife", "cobalt"), "0 / 8 SLIDE KILLS", "melee uses its own goal")
	_close()

func test_five_classes_for_every_mode() -> void:
	_open()
	var page := PageLoadout.new()
	_root.add_child(page)
	UI.full(page)
	page.open()
	await _settle()
	eq([page.classes.size(), page.skins.size(), page.perks.size(), page.parts.size()], [5, 9, 6, 5], "classes, skins, perks, parts with the two empty ones")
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

## The mouse crosses other weapons on its way to the parts of this one.
func test_a_weapon_changes_with_a_press_only() -> void:
	_open()
	var page := PageLoadout.new()
	_root.add_child(page)
	UI.full(page)
	page.open()
	await _settle()
	var now := func() -> Array: return [page._shown, page.numbers.weapon, UIData.class_now()["primary"], UIData.parts(UIData.class_now(), "primary")]
	var both := {"mag": "fast_mag", "laser": "laser"}
	page.cards["merlin"].pressed.emit()
	for p in page.parts:
		if p.id in both.values():
			p.pressed.emit()
	eq(now.call(), ["merlin", "merlin", "merlin", both], "pressed: on the stage and in the class, then its parts")
	var rows: Array = page.numbers.rows
	for slot: String in ["primary", "secondary", "melee", "perk1"]:
		page.slots[slot].pressed.emit()
		await _settle(0.0)
		var was := [page._shown, UIData.class_now().duplicate(true)]
		for tab: Button in [page._parts_tab, page._guns_tab]: # the weapons last: they take off what a part has tried on
			tab.pressed.emit()
			for c: Tile in page.parts + page.cards.values() + page.perks:
				if c.is_visible_in_tree():
					c.mouse_entered.emit()
					await _settle(0.0)
					eq([c.has_focus(), page._shown, UIData.class_now()], [true] + was, "%s: the mouse over %s" % [slot, c.id])
	page.slots["primary"].pressed.emit()
	await _settle(0.0)
	eq([now.call(), page.numbers.rows], [["merlin", "merlin", "merlin", both], rows], "nothing has changed, and what was tried on is off again")
	page.cards["virote"].pressed.emit()
	eq(now.call(), ["virote", "virote", "merlin", both], "a locked one is only looked at")
	page._parts_tab.pressed.emit()
	for p in page.parts:
		p.mouse_entered.emit()
		await _settle(0.0)
		p.pressed.emit()
	eq(now.call(), ["virote", "virote", "merlin", both], "and stays while its parts are looked at; the gun of the class keeps its own")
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
	ok("solar" in shut and not "cobalt" in shut and not "carbon" in shut, "shut on the KAIROS: %s" % [shut])
	for c in page.skins:
		if c.id == "solar" or c.id == "cobalt":
			page.wear(c)
	eq(UIData.skin("peregrine"), "cobalt", "the one from a pack is worn, the shut one is not")
	eq(UIData.skin("merlin") == "cobalt", false, "on that weapon only")
	eq(page.cards["peregrine"]._pic.skin, "cobalt", "its card shows it")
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
	UIData.wear("peregrine", "cobalt")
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
	eq([page.numbers.rows[0]["better"], str(page.numbers.spec["mag_size"])], [1, page.numbers.rows[0]["value"]], "the magazine on the picture is the one in the numbers")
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
	eq([5, 10, 20, 7].map(func(l: int) -> String: return UIData.pack_at(l)), ["field", "tactical", "apex", ""], "what a level brings")
	eq(UIData.next_pack({"level": 7, "into": 50, "need": 100})["level"], 10, "after 7")
	between(UIData.next_pack({"level": 7, "into": 50, "need": 100})["share"], 0.49, 0.51, "halfway from 5 to 10")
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
	between(got["total"], 21 * int(Progression.XP_AWARDS["kill"]), 6000, "and are worth something")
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

func test_vote_and_start_now() -> void:
	_open()
	var m := _menu()
	m.play.mode = "ffa"
	m.play.map_id = "ribeira"
	m.open_view("lobby")
	await _settle()
	var room := m.lobby
	eq([room.state["players"].size(), room.leads(), room.is_counting()], [1, true, true], "alone in it, the one who leads, and the seconds run by themselves")
	eq([room.start_btn.text, room.start_btn.disabled, room.modes["snd"].fixed], ["START NOW", false, false], "who leads need not wait")
	ok(room.maps["ribeira"].has_focus(), "the keys begin at the maps")
	eq(room._bar.next, "RIBEIRA", "where it goes")
	room.vote("freight")
	eq([room.maps["freight"].votes, room.maps["freight"].chosen, room.maps["freight"].leads, room.maps["ribeira"].leads, room._bar.next], [1, true, true, false, "DRYDOCK"], "a vote")
	room.set_match("snd")
	eq([room.state["mode"], room.modes["snd"].chosen, m.play.mode], ["snd", true, "snd"], "another mode")
	AudioManager.reset_log()
	for left: float in [19.0, 8.0, 5.4, 4.9, 4.2, 3.9, 0.4]:
		MatchManager.lobby_state["countdown"] = left
		room._process(0.1)
	eq(AudioManager.fired.get("ui_countdown", 0), 3, "heard in the last five seconds only, each of them once")
	between(room._bar._full, 0.5, 1.0, "the bar runs up")
	MatchManager.lobby_state["countdown"] = 16.0
	room.start()
	between(room.state["countdown"], 2.9, 3.0, "three seconds")
	eq([room.start_btn.disabled, room.modes["ffa"].fixed], [true, true], "in which nothing is changed any more")
	room.set_match("ffa")
	eq([room.state["mode"], m.play.mode], ["snd", "snd"], "nor by the keys")
	_close()

## On one's own it would start a match over whatever page is open by then.
func test_a_lobby_closes_behind_who_leaves_it() -> void:
	_open()
	var m := _menu()
	m.open_view("lobby")
	await _settle()
	m.lobby.loadout.emit()
	await _settle()
	m.open_view("operators")
	await _settle()
	m.back()
	await _settle()
	eq([m._view, MatchManager.lobby_state["status"]], ["lobby", "countdown"], "to the loadout and back: it goes on")
	m.open_view("career")
	await _settle()
	eq(MatchManager.lobby_state["status"], "idle", "to another page: closed")
	m.open_view("lobby")
	await _settle()
	m.open_home()
	m.open_view("lobby") # (as the game does it after a match)
	await _settle()
	eq(MatchManager.lobby_state["status"], "countdown", "through the menu and straight on into it: open")
	m.open_home()
	await _settle()
	eq(MatchManager.lobby_state["status"], "idle", "home: closed")
	m.open_view("lobby")
	NetManager.is_hosting = true
	m.open_view("career")
	await _settle()
	eq(MatchManager.lobby_state["status"], "countdown", "others wait in a host's: it goes on")
	NetManager.close_network()
	eq(MatchManager.lobby_state["status"], "idle", "until it stops hosting")
	_close()

func test_a_guest_only_votes() -> void:
	_open()
	var m := _menu()
	m.open_view("lobby")
	await _settle()
	var room := m.lobby
	NetManager.is_connected_client = true
	MatchManager.lobby_state["players"] = [{"id": "p1", "name": "Host", "level": 3, "operator": "veto", "host": true}, {"id": "p9", "name": "Me", "level": 4, "operator": "radar", "host": false}]
	var was := MatchManager.local_id
	MatchManager.local_id = "p9"
	room.refresh()
	eq([room.leads(), room.start_btn.visible, room.modes["snd"].fixed], [false, false, true], "mode and start are the host's")
	MatchManager.lobby_state["players"][1]["host"] = true
	room.refresh()
	eq([room.leads(), room.start_btn.visible, room.modes["snd"].fixed], [true, true, false], "but the first on a server has them")
	MatchManager.local_id = was
	NetManager.is_connected_client = false
	_close()

func test_snd_tab_scoreboard_hides_enemy_weapons_and_shows_all_players_equally() -> void:
	_open()
	var board := Scoreboard.new()
	_root.add_child(board)
	MatchManager.start_match("snd", "ribeira", {"fill_bots": true})
	var my_team: String = MatchManager.local_combatant().get("team", "attack")
	board.open_tab()
	await _settle()
	var atk_show: bool = board._tables[0].show_weapons
	var def_show: bool = board._tables[1].show_weapons
	eq([atk_show, def_show], [my_team == "attack", my_team == "defense"], "S&D Tab hides opposing team weapons only")
	ok(board._tables[0].rows.any(func(r: Dictionary) -> bool: return bool(r.get("is_bot", false))), "the fixture includes computer-controlled players")
	var source := FileAccess.get_file_as_string("res://scripts/ui/Scoreboard.gd")
	ok(not source.contains("is_bot") and not source.contains('"BOT"'), "no scoreboard path can label or style bots separately")
	board.open_end("attack")
	await _settle()
	board._turn(false)
	await _settle()
	eq([board._tables[0].show_weapons, board._tables[1].show_weapons], [true, true], "match end reveals both teams weapons")
	MatchManager.start_match("ffa", "ribeira", {"fill_bots": true})
	board.close()
	board.open_tab()
	await _settle()
	eq([board._tables[0].show_weapons, board._tables[1].show_weapons], [true, true], "FFA Tab keeps all weapons visible")
	MatchManager.stop_match()
	_close()

func test_hud_team_orders_and_teammate_markers() -> void:
	_open()
	var hud: Hud = load("res://scripts/ui/Hud.gd").new()
	_root.add_child(hud)
	MatchManager.start_match("snd", "ribeira", {"fill_bots": true})
	MatchManager.phase = "live"
	var cam := Camera3D.new()
	_root.add_child(cam)
	cam.global_position = Vector3(0, 1.6, 8)
	cam.look_at(Vector3(0, 1.2, 0), Vector3.UP)
	hud.open(UIMap.of("ribeira"))
	hud.set_camera(cam)
	# Ensure a friendly bot stands directly in front of the camera and an enemy stands beside it
	var my_team: String = MatchManager.local_combatant().get("team", "attack")
	var mate_id := ""
	var foe_id := ""
	for id: String in MatchManager.combatants:
		if id == MatchManager.local_id:
			continue
		var cb: Dictionary = MatchManager.combatants[id]
		if cb["team"] == my_team and mate_id == "":
			mate_id = id
		elif cb["team"] != my_team and foe_id == "":
			foe_id = id
	var mate_node := Node3D.new()
	_root.add_child(mate_node)
	mate_node.global_position = Vector3(-1, 0, 0)
	var foe_node := Node3D.new()
	_root.add_child(foe_node)
	foe_node.global_position = Vector3(1, 0, 0)
	for id: String in MatchManager.combatants:
		MatchManager.combatants[id]["alive"] = id in [MatchManager.local_id, mate_id, foe_id]
	MatchManager.combatants[mate_id]["node"] = mate_node
	MatchManager.combatants[foe_id]["node"] = foe_node
	hud.markers.track()
	var shown_mates: Array = hud.markers._mates.filter(func(m: Control) -> bool: return m.visible)
	eq(shown_mates.size(), 1, "only friendly teammate gets an overhead marker, not enemy")
	# Orders menu opens in S&D and dispatches team_order_issued
	var heard := []
	var on_ord := func(s: String, t: String, o: String) -> void: heard.append([s, t, o])
	MatchManager.team_order_issued.connect(on_ord)
	var ev_v := InputEventKey.new()
	ev_v.physical_keycode = KEY_V
	ev_v.keycode = KEY_V
	ev_v.pressed = true
	# Dummy display server ignores MOUSE_MODE_CAPTURED, so test the handler directly after verifying the action exists
	ok(InputMap.has_action("team_orders"), "team_orders action registered")
	eq(UI.action_key("team_orders"), "MMB", "team_orders defaults to middle mouse button")
	hud._handle_order_event(ev_v)
	ok(not hud.orders.open, "unbound V no longer forces team orders wheel")
	var mmb_open := InputEventMouseButton.new()
	mmb_open.button_index = MOUSE_BUTTON_MIDDLE
	mmb_open.pressed = true
	hud._handle_order_event(mmb_open)
	ok(hud.orders.open and hud.orders.hold_mode, "MMB opens S&D team orders wheel")
	var ev_1 := InputEventKey.new()
	ev_1.physical_keycode = KEY_1
	ev_1.keycode = KEY_1
	ev_1.pressed = true
	hud._handle_order_event(ev_1)
	ok(not hud.orders.open, "choosing 1 closes orders wheel")
	eq(heard, [[MatchManager.local_id, my_team, "go_a"]], "1 dispatches go_a")
	eq(hud.orders.active_label, "GO A", "HUD displays active order tag")
	# Middle mouse hold -> drag -> release command wheel
	heard.clear()
	var mmb_down := InputEventMouseButton.new()
	mmb_down.button_index = MOUSE_BUTTON_MIDDLE
	mmb_down.pressed = true
	var mmb_up := InputEventMouseButton.new()
	mmb_up.button_index = MOUSE_BUTTON_MIDDLE
	mmb_up.pressed = false
	var drag_up := InputEventMouseMotion.new()
	drag_up.relative = Vector2(0, -60)
	var drag_ul := InputEventMouseMotion.new()
	drag_ul.relative = Vector2(-60, 0)
	hud._handle_order_event(mmb_down)
	ok(hud.orders.open and hud.orders.hold_mode, "MMB press opens wheel in hold mode")
	eq(hud.orders.selected, -1, "wheel starts in center cancel deadzone")
	hud._handle_order_event(drag_up)
	eq(hud.orders.selected_order_id(), "mid", "dragging up selects TAKE MID")
	hud._handle_order_event(drag_ul)
	eq(hud.orders.selected_order_id(), "go_a", "dragging up-left selects GO A")
	hud._handle_order_event(mmb_up)
	ok(not hud.orders.open, "MMB release closes wheel")
	eq(heard, [[MatchManager.local_id, my_team, "go_a"]], "MMB release dispatches selected GO A order")
	eq(hud.orders.active_label, "GO A", "HUD shows released wheel order")
	# Drag to economy sector then right-click cancels without sending
	heard.clear()
	var drag_down := InputEventMouseMotion.new()
	drag_down.relative = Vector2(0, 70)
	var rmb := InputEventMouseButton.new()
	rmb.button_index = MOUSE_BUTTON_RIGHT
	rmb.pressed = true
	hud._handle_order_event(mmb_down)
	hud._handle_order_event(drag_down)
	eq(hud.orders.selected_order_id(), "half_buy", "dragging down selects HALF BUY")
	hud._handle_order_event(rmb)
	ok(not hud.orders.open and heard.is_empty(), "right click cancels wheel without sending order")
	# Orders menu stays closed in FFA
	MatchManager.start_match("ffa", "ribeira", {"fill_bots": true})
	MatchManager.phase = "live"
	hud._handle_order_event(mmb_down)
	ok(not hud.orders.open, "orders wheel does not open in FFA")
	MatchManager.team_order_issued.disconnect(on_ord)
	MatchManager.stop_match()
	_close()

func test_normal_killcam_shows_hitmarker_and_final_does_not() -> void:
	_open()
	var hud := Hud.new()
	_root.add_child(hud)
	await _settle()
	var old_pb: Dictionary = MatchManager.playback.duplicate(true)
	MatchManager.playback = {"active": true, "kind": "killcam", "watch_id": "killer", "tags": ["WALLBANG"]}
	hud.center._hit_t = 0.0
	hud._on_playback_event("player_hit", ["victim", "killer", 120, "head", Vector3.FORWARD, true, "harrier"])
	ok(hud.center._hit_t > 0.0, "normal killcam shows hitmarker on killer's hit")
	eq([hud.center._hit_head, hud.center._hit_wall], [true, true], "normal killcam preserves headshot and wallbang hitmarker flags")
	hud.center._hit_t = 0.0
	MatchManager.playback["kind"] = "final"
	hud._on_playback_event("player_hit", ["victim", "killer", 120, "head", Vector3.FORWARD, true, "harrier"])
	eq(hud.center._hit_t, 0.0, "final cinematic killcam does not draw normal hitmarker")
	MatchManager.playback = old_pb
	_close()

func test_career_rechecks_prestige_and_finds_the_account() -> void:
	_open()
	var page := PageCareer.new()
	_root.add_child(page)
	UI.full(page)
	page.select("Prestige")
	page._on_prestige()
	ok(page._prestige.disabled and page._sure == 0, "locked below 60")
	UIData.profile()["xp"] = _xp_at(60)
	page.select("Prestige")
	page._on_prestige()
	eq(page._prestige.text, "CONFIRM", "prestige asks once more")
	UIData.profile()["xp"] = 0
	page._on_prestige()
	eq(UIData.level()["prestige"], 0, "level rechecked before a prestige")
	page.open()
	eq(page._sure, 0, "no confirmation carries over")
	_close()
