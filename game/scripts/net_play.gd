class_name NetPlay
extends Node
## Delay-based 1v1 over ENet. Host is always P1; the joiner is P2.
## Each machine samples its local pad as P1 bindings and ships the bitmask.

signal linked
signal dropped(why: String)
signal fight_go(id0: String, id1: String, alts: Array)
signal pick_rx(side: int, fid: String, alt: int)

const PORT := 7777
const DELAY := 3

var hosting := false
var live := false
var peer: ENetMultiplayerPeer
var local_in: Dictionary = {}
var remote_in: Dictionary = {}
var last_local := 0
var last_remote := 0
var pending_local: Dictionary = {}  # side -> [id, alt]
var pending_remote: Dictionary = {}

func host_game() -> String:
	close()
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, 1)
	if err != OK:
		dropped.emit("Could not host on port %d" % PORT)
		return ""
	multiplayer.multiplayer_peer = peer
	hosting = true
	live = false
	multiplayer.peer_connected.connect(_on_peer)
	multiplayer.peer_disconnected.connect(_on_lost)
	return _local_ip()

func join_game(ip: String) -> void:
	close()
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, PORT)
	if err != OK:
		dropped.emit("Could not reach " + ip)
		return
	multiplayer.multiplayer_peer = peer
	hosting = false
	live = false
	multiplayer.connected_to_server.connect(_on_joined)
	multiplayer.server_disconnected.connect(_on_server_lost)
	multiplayer.connection_failed.connect(_on_fail)

func close() -> void:
	live = false
	local_in.clear()
	remote_in.clear()
	pending_local.clear()
	pending_remote.clear()
	if multiplayer.peer_connected.is_connected(_on_peer):
		multiplayer.peer_connected.disconnect(_on_peer)
	if multiplayer.peer_disconnected.is_connected(_on_lost):
		multiplayer.peer_disconnected.disconnect(_on_lost)
	if multiplayer.connected_to_server.is_connected(_on_joined):
		multiplayer.connected_to_server.disconnect(_on_joined)
	if multiplayer.server_disconnected.is_connected(_on_server_lost):
		multiplayer.server_disconnected.disconnect(_on_server_lost)
	if multiplayer.connection_failed.is_connected(_on_fail):
		multiplayer.connection_failed.disconnect(_on_fail)
	if peer != null:
		peer.close()
		peer = null
	multiplayer.multiplayer_peer = null

func _on_peer(_id: int) -> void:
	live = true
	linked.emit()
	flush_pick()

func _on_joined() -> void:
	live = true
	linked.emit()
	flush_pick()

func flush_pick() -> void:
	var side := 0 if hosting else 1
	if pending_local.has(side):
		var p = pending_local[side]
		rpc("rx_pick", side, String(p[0]), int(p[1]))
	_try_start()

func _on_lost(_id: int = 1) -> void:
	live = false
	dropped.emit("Opponent disconnected")

func _on_server_lost() -> void:
	_on_lost(1)

func _on_fail() -> void:
	live = false
	dropped.emit("Connection failed")

func send_pick(fid: String, alt: int) -> void:
	pending_local[0 if hosting else 1] = [fid, alt]
	_try_start()
	if live:
		rpc("rx_pick", 0 if hosting else 1, fid, alt)

@rpc("any_peer", "reliable")
func rx_pick(side: int, fid: String, alt: int) -> void:
	pending_remote[side] = [fid, alt]
	pick_rx.emit(side, fid, alt)
	_try_start()

func _try_start() -> void:
	var a = pending_local.get(0, pending_remote.get(0, null))
	var b = pending_local.get(1, pending_remote.get(1, null))
	if a == null or b == null:
		return
	if hosting:
		rpc("rx_go", String(a[0]), String(b[0]), [int(a[1]), int(b[1])])
		rx_go(String(a[0]), String(b[0]), [int(a[1]), int(b[1])])

@rpc("authority", "reliable")
func rx_go(id0: String, id1: String, alts: Array) -> void:
	pending_local.clear()
	pending_remote.clear()
	fight_go.emit(id0, id1, alts)

func push_input(tick: int, mask: int) -> void:
	last_local = mask
	local_in[tick + DELAY] = mask
	if live:
		rpc("rx_input", tick + DELAY, mask)

@rpc("any_peer", "unreliable")
func rx_input(tick: int, mask: int) -> void:
	last_remote = mask
	remote_in[tick] = mask

func pair(tick: int) -> Array:
	# seed the delay window with neutrals
	if tick < DELAY:
		return [0, 0]
	var mine: int = int(local_in.get(tick, last_local))
	var theirs: int = int(remote_in.get(tick, last_remote))
	if hosting:
		return [mine, theirs]
	return [theirs, mine]

func _local_ip() -> String:
	for a in IP.get_local_addresses():
		var s := String(a)
		if s.begins_with("192.168.") or s.begins_with("10.") or s.begins_with("172."):
			return s
	for a in IP.get_local_addresses():
		var s2 := String(a)
		if s2.find(":") < 0 and s2 != "127.0.0.1":
			return s2
	return "127.0.0.1"
