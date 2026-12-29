class_name LanBeacon
extends Node
## Finds games on the local network. A host says "I am here" once a second on a UDP port; everyone in the
## multiplayer screen listens. Nothing else about networking lives here: joining still goes through NetManager.

signal found_changed

const PORT := 47810
const MAGIC := "WINGSHOT1"

var found: Dictionary = {} # ip -> {name, players, seen}
var _tx: PacketPeerUDP
var _rx: PacketPeerUDP
var listening := false

func listen(on: bool) -> void:
	listening = on
	if on and _rx == null:
		_rx = PacketPeerUDP.new()
		if _rx.bind(PORT) != OK:
			_rx = null # another copy of the game on this machine has the port
	elif not on and _rx != null:
		_rx.close()
		_rx = null

func _ready() -> void:
	var second := Timer.new()
	second.autostart = true
	second.timeout.connect(_beat)
	add_child(second)

func _beat() -> void:
	if NetManager.is_hosting:
		if _tx == null:
			_tx = PacketPeerUDP.new()
			_tx.set_broadcast_enabled(true)
			_tx.set_dest_address("255.255.255.255", PORT)
		_tx.put_packet(("%s|%s|%d" % [MAGIC, GameConfig.player_name, NetManager.connected_peers.size()]).to_utf8_buffer())
	elif _tx != null:
		_tx.close()
		_tx = null
	if _rx == null:
		return
	var changed := false
	while _rx.get_available_packet_count() > 0:
		var parts := _rx.get_packet().get_string_from_utf8().split("|")
		var ip := _rx.get_packet_ip()
		if parts.size() >= 3 and parts[0] == MAGIC and ip != "":
			changed = changed or not found.has(ip)
			found[ip] = {"name": parts[1].left(18), "players": int(parts[2]), "seen": Time.get_ticks_msec()}
	for ip: String in found.keys():
		if Time.get_ticks_msec() - int(found[ip]["seen"]) > 4000:
			found.erase(ip)
			changed = true
	if changed:
		found_changed.emit()
