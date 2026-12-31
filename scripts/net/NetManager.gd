extends Node
## Multiplayer transport. The host (a player's game or a dedicated server) runs the match in MatchManager and is
## the only one that decides hits, money and rounds. Clients send their keys and draw what the host says.
##
##   host:      NetManager.host_game(port)            then MatchManager.start_match(...)
##   join:      NetManager.join_game(address, port)   the match arrives by itself (also mid-match)
##   dedicated: godot --headless -- --server --port N [--mode snd|ffa] [--map ribeira]
##
## Traffic: keys up 60 times a second (unreliable, last three each time), the world down 30 times a second
## (unreliable), names/money/loadouts when they change and every game event once (reliable).

signal connection_status_changed(status: String)
signal peer_list_changed
## A client joined a host and has its player. Main builds the world on MatchManager.match_started.
signal joined_host
## The host went away or could not be reached. The match is over for this client.
signal connection_lost(reason: String)
## The host runs another version, so this client left again before anything was exchanged. Comes instead of connection_lost.
signal version_mismatch(host_version: String)

const DEFAULT_PORT := 7777
const MAX_CLIENTS := 15
## The world goes out every this many simulation ticks (2 = 30 times a second).
const SNAPSHOT_EVERY := 2
const BANLIST_RELOAD_SEC := 15.0
const RATE_STRIKE_LIMIT := 5
const RATE_STRIKE_WINDOW_SEC := 10.0
const LOOK_KEYS: Array[String] = ["attack", "defense", "finishes", "mythic", "level", "class"]
const LOBBY_ACTIONS: Array[String] = ["ready", "vote", "start", "config", "switch_team"]

var is_hosting: bool = false
var is_connected_client: bool = false
var last_address: String = "" # where join_game went last, to come back to after an update
var last_port: int = DEFAULT_PORT
var version: String = Boot.version()
var connected_peers: Dictionary = {} # peer_id -> {"name": String}
## Counters for measuring: bytes are not known to the engine per call, so packets are counted.
var snapshots_sent: int = 0
var snapshots_received: int = 0

var _last_sent_tick: int = -1
var _wired: bool = false
var _rate_buckets: Dictionary = {} # peer_id -> {kind: Array[float]}
var _rate_strikes: Dictionary = {} # peer_id -> Array[float]
var _banned_ips: Dictionary = {}   # ip -> true
var _banlist_checked_at: float = -999.0

func _ready() -> void:
	process_physics_priority = 10 # after MatchManager has stepped
	GameConfig.settings_changed.connect(tell_look) # (a finish was put on)

func _wire() -> void:
	if _wired:
		return
	_wired = true
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_ok)
	multiplayer.connection_failed.connect(_on_connected_fail)
	multiplayer.server_disconnected.connect(_on_server_gone)
	# Two versions number their calls differently, so they must know of each other before the first one is made
	multiplayer.auth_callback = _on_version
	multiplayer.peer_authenticating.connect(func(id: int) -> void: multiplayer.send_auth(id, version.to_utf8_buffer()))

func host_game(port: int = DEFAULT_PORT, dedicated: bool = false) -> bool:
	close_network()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_CLIENTS)
	if err != OK:
		connection_status_changed.emit("Could not host on port %d" % port)
		return false
	_wire()
	multiplayer.multiplayer_peer = peer
	is_hosting = true
	MatchManager.authority = true
	MatchManager.dedicated = dedicated
	MatchManager.local_id = "p1"
	if not dedicated:
		connected_peers[1] = {"name": GameConfig.player_name}
	connection_status_changed.emit("Hosting on port %d" % port)
	peer_list_changed.emit()
	return true

func join_game(address: String, port: int = DEFAULT_PORT) -> bool:
	close_network()
	last_address = address
	last_port = port
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, port)
	if err != OK:
		connection_status_changed.emit("Could not connect to %s:%d" % [address, port])
		return false
	_wire()
	multiplayer.multiplayer_peer = peer
	is_connected_client = true
	connection_status_changed.emit("Connecting to %s:%d..." % [address, port])
	return true

func close_network() -> void:
	var was_client := is_connected_client
	var was_host := is_hosting
	if multiplayer.multiplayer_peer != null and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	is_hosting = false
	is_connected_client = false
	connected_peers.clear()
	_last_sent_tick = -1
	if was_client:
		MatchManager.end_client()
	elif was_host and not MatchManager.active: # (a match is stopped by whoever leaves it)
		MatchManager.stop_match() # the lobby goes too: it would start a match by itself
	peer_list_changed.emit()

func get_local_lan_ip() -> String:
	for net: String in ["192.168.", "10.", "172."]: # (172. last: it is often only a bridge inside this machine)
		for ip in IP.get_local_addresses():
			if ip.begins_with(net):
				return ip
	return "127.0.0.1"

## Both sides say their version before anything else. The same: go on. Another one: the client leaves, and the host drops
## whoever does not (the engine does, three seconds later).
func _on_version(id: int, said: PackedByteArray) -> void:
	var theirs := said.slice(0, 16).get_string_from_ascii()
	if theirs == version:
		multiplayer.complete_auth(id)
	elif not is_hosting:
		_leave_other_version.call_deferred(theirs) # not from inside the engine's own reading of the packets

func _leave_other_version(theirs: String) -> void:
	close_network()
	connection_status_changed.emit("Host runs version %s" % theirs)
	version_mismatch.emit(theirs)

# ---- Host side ----

func _on_peer_connected(id: int) -> void:
	if is_hosting:
		if MatchManager.dedicated and multiplayer.multiplayer_peer is ENetMultiplayerPeer:
			load_banlist()
			var enet_peer := (multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(id)
			if enet_peer != null and _banned_ips.has(enet_peer.get_remote_address()):
				(multiplayer.multiplayer_peer as ENetMultiplayerPeer).disconnect_peer(id)
				return
		connected_peers[id] = {"name": "Player %d" % id}
		peer_list_changed.emit()
		_steady(id)

## Loading the match stalls a new machine, and the line looks bad for seconds after it. Pictures are never held back for
## that, and asking often keeps the measure fresh: what gets lost comes again at once, not a second later. Both sides.
func _steady(id: int) -> void:
	var line := (multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(id)
	line.throttle_configure(5000, 32, 0)
	line.ping_interval(100)
	line.set_timeout(0, 15000, 30000) # a slow machine that freezes for ten seconds while it loads stays in (it was out after eight)

func _on_peer_disconnected(id: int) -> void:
	if not is_hosting:
		return
	_rate_buckets.erase(id)
	_rate_strikes.erase(id)
	connected_peers.erase(id)
	MatchManager.remove_player("p%d" % id)
	peer_list_changed.emit()

# ---- Hardening: rate limits, sanitization, IP banlist ----

static func sanitize_name(raw: String) -> String:
	var out := ""
	for i in raw.length():
		var code := raw.unicode_at(i)
		if code >= 32 and code != 127:
			out += raw[i]
	out = out.strip_edges().left(18)
	return out if out != "" else "Player"

static func _clean_value(v: Variant, depth: int = 0) -> Variant:
	if v is bool or v is int or v == null:
		return v
	if v is float:
		return 0.0 if (is_nan(v) or is_inf(v)) else v
	if v is String:
		return v.strip_escapes().left(24)
	if depth >= 4:
		return null
	if v is Dictionary:
		var out := {}
		var count := 0
		for k: Variant in v:
			if count >= 24:
				break
			var ks := str(k).strip_escapes().left(24)
			out[ks] = _clean_value(v[k], depth + 1)
			count += 1
		return out
	return null

static func sanitize_look(raw: Dictionary) -> Dictionary:
	var out := {}
	for k: String in LOOK_KEYS:
		if raw.has(k):
			out[k] = _clean_value(raw[k], 0)
	return out

static func valid_inputs(packed: Array) -> bool:
	if packed.size() > 4:
		return false
	for item: Variant in packed:
		if not (item is Array) or (item as Array).size() > 16:
			return false
		for el: Variant in item:
			if el is float and (is_nan(el) or is_inf(el)):
				return false
			if el is String and (el as String).length() > 24:
				return false
			if not (el == null or el is bool or el is int or el is float or el is String):
				return false
	return true

static func valid_lobby_action(action: String, args: Array) -> bool:
	if not (action in LOBBY_ACTIONS) or args.size() > 4:
		return false
	for a: Variant in args:
		if a is float and (is_nan(a) or is_inf(a)):
			return false
		if a is String and (a as String).length() > 32:
			return false
		if not (a == null or a is bool or a is int or a is float or a is String):
			return false
	return true

static func parse_banlist(text: String) -> Dictionary:
	var bans := {}
	for line: String in text.split("\n"):
		var clean := line.split("#", true, 1)[0].strip_edges()
		if clean != "":
			bans[clean] = true
	return bans

func load_banlist(path: String = "") -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if path == "" and now - _banlist_checked_at < BANLIST_RELOAD_SEC:
		return
	_banlist_checked_at = now
	var target := path
	if target == "":
		target = OS.get_environment("WINGSHOT_BANLIST")
	if target == "" and MatchManager.dedicated and FileAccess.file_exists("/opt/wingshot/banlist.txt"):
		target = "/opt/wingshot/banlist.txt"
	if target != "" and FileAccess.file_exists(target):
		_banned_ips = NetManager.parse_banlist(FileAccess.get_file_as_string(target))
	elif target == "":
		_banned_ips = {}

func _rate_ok(peer: int, kind: String, limit: int, window_sec: float, now_override: float = -1.0) -> bool:
	var now := now_override if now_override >= 0.0 else Time.get_ticks_msec() / 1000.0
	var per_peer: Dictionary = _rate_buckets.get_or_add(peer, {})
	var times: Array = per_peer.get_or_add(kind, [])
	while not times.is_empty() and now - float(times[0]) > window_sec:
		times.pop_front()
	if times.size() >= limit:
		var strikes: Array = _rate_strikes.get_or_add(peer, [])
		while not strikes.is_empty() and now - float(strikes[0]) > RATE_STRIKE_WINDOW_SEC:
			strikes.pop_front()
		strikes.append(now)
		if strikes.size() >= RATE_STRIKE_LIMIT and peer > 1 and multiplayer.multiplayer_peer != null:
			multiplayer.multiplayer_peer.disconnect_peer(peer)
		return false
	times.append(now)
	return true

## Client -> host: here I am. The host gives it a player, mid-match too.
@rpc("any_peer", "call_remote", "reliable")
func _hello(player_name: String, preferred_team: String, look: Dictionary) -> void:
	if not is_hosting:
		return
	var peer := multiplayer.get_remote_sender_id()
	if not _rate_ok(peer, "hello", 3, 5.0):
		return
	var id := "p%d" % peer
	if MatchManager.combatants.has(id):
		return
	var safe_name := NetManager.sanitize_name(player_name)
	var safe_team := preferred_team if preferred_team in ["", "attack", "defense", "ffa"] else ""
	var c: Dictionary = MatchManager.add_human(id, safe_name, peer, safe_team, NetManager.sanitize_look(look))
	connected_peers[peer] = {"name": c["name"]}
	peer_list_changed.emit()
	# A dedicated server starts playing when its first player arrives, unless it keeps a lobby
	if MatchManager.dedicated and not MatchManager.active and MatchManager.lobby_state["status"] == "idle":
		MatchManager.start_match(str(MatchManager.config["mode"]), str(MatchManager.config["map_id"]))
	_welcome.rpc_id(peer, id, MatchManager.build_roster())
	_lobby.rpc_id(peer, MatchManager.lobby_state)
	if c["alive"]: # (nobody was listening there yet when it happened)
		send_event(peer, "spawn_facing", [c["yaw"]])
		send_event(peer, "spawned", [id])
	# Fires already burning (events only go out when a fire changes)
	for gid: int in MatchManager.fires:
		send_event(peer, "fire_updated", [gid, MatchManager.fires[gid]["cells"], MatchManager.fires[gid]["remaining"]])
	MatchManager.take_roster_dirty()
	_roster.rpc(MatchManager.build_roster())

@rpc("any_peer", "call_remote", "reliable")
func _look(look: Dictionary) -> void:
	var peer := multiplayer.get_remote_sender_id()
	if is_hosting and _rate_ok(peer, "look", 6, 5.0):
		MatchManager.set_look("p%d" % peer, NetManager.sanitize_look(look))

@rpc("any_peer", "call_remote", "unreliable_ordered")
func _inputs(packed: Array) -> void:
	var peer := multiplayer.get_remote_sender_id()
	if is_hosting and _rate_ok(peer, "inputs", 95, 1.0) and NetManager.valid_inputs(packed):
		MatchManager.receive_inputs("p%d" % peer, packed)

@rpc("any_peer", "call_remote", "reliable")
func _buy(item: String) -> void:
	var peer := multiplayer.get_remote_sender_id()
	if is_hosting and _rate_ok(peer, "buy", 25, 5.0):
		MatchManager.try_buy("p%d" % peer, item.strip_escapes().left(24))

@rpc("any_peer", "call_remote", "reliable")
func _respawn() -> void:
	var peer := multiplayer.get_remote_sender_id()
	if is_hosting and _rate_ok(peer, "respawn", 10, 5.0):
		MatchManager.request_respawn("p%d" % peer)

## Client -> host: my class. My own machine has looked at what is unlocked; the host takes only what there is.
@rpc("any_peer", "call_remote", "reliable")
func _class(class_idx: int, class_data: Dictionary) -> void:
	var peer := multiplayer.get_remote_sender_id()
	if is_hosting and _rate_ok(peer, "class", 10, 5.0):
		var cleaned: Variant = _clean_value(class_data, 0)
		if cleaned is Dictionary:
			MatchManager.select_class("p%d" % peer, class_idx, cleaned)

@rpc("any_peer", "call_remote", "reliable")
func _lobby_action(action: String, args: Array) -> void:
	var peer := multiplayer.get_remote_sender_id()
	if is_hosting and _rate_ok(peer, "lobby_action", 12, 5.0) and NetManager.valid_lobby_action(action, args):
		MatchManager.receive_lobby_action("p%d" % peer, action, args)

@rpc("any_peer", "call_remote", "reliable")
func _team_order(order: String) -> void:
	var peer := multiplayer.get_remote_sender_id()
	if is_hosting and _rate_ok(peer, "team_order", 6, 5.0) and order in MatchManager.TEAM_ORDER_IDS:
		MatchManager.issue_team_order("p%d" % peer, order)

@rpc("any_peer", "call_remote", "reliable")
func _switch_team() -> void:
	var peer := multiplayer.get_remote_sender_id()
	if is_hosting and _rate_ok(peer, "switch_team", 4, 5.0):
		MatchManager.switch_team("p%d" % peer)

@rpc("any_peer", "call_remote", "reliable")
func _chat_req(scope: String, text: String) -> void:
	var peer := multiplayer.get_remote_sender_id()
	if is_hosting and _rate_ok(peer, "chat", 5, 5.0) and scope in ["all", "team"]:
		MatchManager.receive_chat_from("p%d" % peer, scope, text)

func broadcast_chat(sender_id: String, sender_name: String, team: String, scope: String, text: String) -> void:
	var live := multiplayer.get_peers()
	for peer: int in connected_peers.keys():
		if peer != 1 and live.has(peer):
			_chat_msg.rpc_id(peer, sender_id, sender_name, team, scope, text)

func send_chat_to(peer: int, sender_id: String, sender_name: String, team: String, scope: String, text: String) -> void:
	if connected_peers.has(peer) and multiplayer.get_peers().has(peer):
		_chat_msg.rpc_id(peer, sender_id, sender_name, team, scope, text)

func _peer_ready(peer: int) -> bool:
	if not multiplayer.get_peers().has(peer):
		return false
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		var ep := (multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(peer)
		return ep != null and ep.get_state() == ENetPacketPeer.STATE_CONNECTED
	return true

## Host: the lobby as it stands now, to every guest.
func tell_lobby(state: Dictionary) -> void:
	if is_hosting:
		for peer: int in multiplayer.get_peers():
			if _peer_ready(peer):
				_lobby.rpc_id(peer, state)

func _physics_process(_delta: float) -> void:
	if not is_hosting or connected_peers.is_empty():
		return
	var remote := 0
	for peer: int in connected_peers.keys():
		if peer != 1:
			remote += 1
	if remote == 0:
		return
	if MatchManager.take_roster_dirty():
		var roster := MatchManager.build_roster()
		for peer: int in connected_peers.keys():
			if peer != 1 and _peer_ready(peer):
				_roster.rpc_id(peer, roster)
	var t: int = MatchManager.tick
	if t == _last_sent_tick or t % SNAPSHOT_EVERY != 0 or not MatchManager.active:
		return
	_last_sent_tick = t
	var snap: Array = MatchManager.build_snapshot()
	for peer: int in connected_peers.keys():
		if peer == 1 or not _peer_ready(peer):
			continue
		_snap.rpc_id(peer, snap, MatchManager.build_owner_state("p%d" % peer))
		snapshots_sent += 1

func broadcast_event(sig: String, args: Array, except_peer: int = 0) -> void:
	for peer: int in connected_peers.keys():
		if peer != 1 and peer != except_peer and _peer_ready(peer):
			_event.rpc_id(peer, sig, args)

func send_event(peer: int, sig: String, args: Array) -> void:
	if connected_peers.has(peer) and _peer_ready(peer):
		_event.rpc_id(peer, sig, args)

# ---- Client side ----

func _on_connected_ok() -> void:
	_steady(1)
	connection_status_changed.emit("Connected")
	var acct := get_node_or_null("/root/AccountManager")
	var pname: String = GameConfig.player_name
	if acct != null and acct.has_method("is_logged_in") and bool(acct.call("is_logged_in")):
		var u := str(acct.call("current_username")).strip_edges()
		if u != "":
			pname = u
			GameConfig.player_name = u
	_hello.rpc_id(1, pname, "", GameConfig.look())

## Another operator or finish was chosen while connected (waiting in the host's lobby, mostly).
func tell_look() -> void:
	if is_connected_client and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_look.rpc_id(1, GameConfig.look())

func _on_connected_fail() -> void:
	close_network()
	connection_status_changed.emit("Connection failed")
	connection_lost.emit("Could not reach the host")

func _on_server_gone() -> void:
	close_network()
	connection_status_changed.emit("The host closed the match")
	connection_lost.emit("The host closed the match")

@rpc("authority", "call_remote", "reliable")
func _welcome(my_id: String, roster: Dictionary) -> void:
	MatchManager.begin_client(my_id)
	MatchManager.apply_roster(roster)
	joined_host.emit()

@rpc("authority", "call_remote", "reliable")
func _roster(roster: Dictionary) -> void:
	if is_connected_client and not MatchManager.authority:
		MatchManager.apply_roster(roster)

@rpc("authority", "call_remote", "unreliable_ordered")
func _snap(snap: Array, owner_state: Array) -> void:
	if is_connected_client and not MatchManager.authority:
		snapshots_received += 1
		MatchManager.apply_snapshot(snap, owner_state)

@rpc("authority", "call_remote", "reliable")
func _event(sig: String, args: Array) -> void:
	if is_connected_client and not MatchManager.authority:
		MatchManager.receive_event(sig, args)

@rpc("authority", "call_remote", "reliable")
func _lobby(state: Dictionary) -> void:
	if is_connected_client:
		MatchManager.receive_lobby(state)

func send_class(class_idx: int, class_data: Dictionary) -> void:
	if is_connected_client and multiplayer.get_peers().has(1): # (not there yet: it goes along with the look)
		_class.rpc_id(1, class_idx, LoadoutDB.sanitize_class(class_data, MatchManager.profile))

# In the lobby, by whoever plays on this machine: a guest asks the host, a host (or somebody offline) simply does it
func send_lobby_ready(ready: bool) -> void:
	_ask_lobby("ready", [ready])

func send_lobby_vote(map_id: String) -> void:
	_ask_lobby("vote", [map_id])

func send_lobby_start() -> void:
	_ask_lobby("start", [])

func send_lobby_config(mode: String, map_id: String) -> void:
	_ask_lobby("config", [mode, map_id])

func _ask_lobby(action: String, args: Array) -> void:
	if not is_connected_client:
		MatchManager.receive_lobby_action(MatchManager.local_id, action, args)
	elif multiplayer.get_peers().has(1):
		_lobby_action.rpc_id(1, action, args)

func send_inputs(packed: Array) -> void:
	if is_connected_client and multiplayer.multiplayer_peer != null \
			and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_inputs.rpc_id(1, packed)

func send_buy(item: String) -> void:
	if is_connected_client:
		_buy.rpc_id(1, item)

func send_respawn() -> void:
	if is_connected_client:
		_respawn.rpc_id(1)

func send_team_order(order: String) -> void:
	if is_connected_client and order in MatchManager.TEAM_ORDER_IDS and multiplayer.get_peers().has(1):
		_team_order.rpc_id(1, order)

func send_switch_team() -> void:
	if is_connected_client and multiplayer.get_peers().has(1):
		_switch_team.rpc_id(1)

func send_chat(scope: String, text: String) -> void:
	if is_connected_client and scope in ["all", "team"] and multiplayer.get_peers().has(1):
		_chat_req.rpc_id(1, scope, text)

@rpc("authority", "call_remote", "reliable")
func _chat_msg(sender_id: String, sender_name: String, team: String, scope: String, text: String) -> void:
	if is_connected_client and not MatchManager.authority:
		MatchManager.receive_chat_client(sender_id, sender_name, team, scope, text)
