extends Node
## Two-player link (Godot high-level multiplayer over ENet). The node must be named "Link" on both ends.
##   HOST  = the agent's game (game.gd): authoritative, owns the one shared clock, judges everything.
##   VAN   = thin client (van_game.gd): gets partner_view (reliable, on join + every restart) and state
##           snapshots (~10 Hz), sends requests (digit / hold / ping / restart) that the host validates.
## The agent_view never leaves the host.

const PORT := 24680
const SNAP_EVERY := 0.1

signal peer_joined
signal peer_left
signal view_received(view: Dictionary, snap: Dictionary)
signal joined
signal join_failed
signal cam_frame(cam: int, jpg: PackedByteArray)

var is_host := false
var game: Node = null            # host: the authoritative game (set by boot on every spawn)
var van: RefCounted = null       # client: the van model (snapshots go into it)
var peer_id := 0                 # host: the van's peer id (one van only)
var snap_t := 0.0
var requests := 0                # host: requests received (tests)
var cam_rx := 0                  # van: live CCTV frames received (tests)

## `ready_peer`: an ENet server already opened elsewhere (the lobby's role swap opens it before it lets go
## of the old link, so a busy port is reported while both players are still in the lobby).
func host(port := PORT, ready_peer: ENetMultiplayerPeer = null) -> int:
	var peer := ready_peer
	if peer == null:
		peer = ENetMultiplayerPeer.new()
		var err := peer.create_server(port, 1)
		if err != OK:
			return err
	multiplayer.multiplayer_peer = peer
	is_host = true
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	return OK

func join(ip: String, port := PORT) -> int:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, port)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	is_host = false
	multiplayer.connected_to_server.connect(func(): joined.emit())
	multiplayer.connection_failed.connect(func(): join_failed.emit())
	multiplayer.server_disconnected.connect(func(): peer_left.emit())
	return OK

func close() -> void:
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = null

func connected() -> bool:
	return peer_id != 0 if is_host else (multiplayer.multiplayer_peer != null
		and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED)

## Host: the other player's address as this machine sees it (the lobby's role swap joins it).
func peer_address() -> String:
	var mp := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if not is_host or peer_id == 0 or mp == null:
		return ""
	var pp := mp.get_peer(peer_id)
	return pp.get_remote_address() if pp else ""

## The LAN address to tell the van player (first private IPv4), else localhost.
static func lan_ip() -> String:
	for a in IP.get_local_addresses():
		if a.begins_with("192.168.") or a.begins_with("10.") or (a.begins_with("172.") and a.count(".") == 3):
			return a
	return "127.0.0.1"

# ---------------------------------------------------------------- host side
func _on_peer_connected(id: int) -> void:
	if peer_id != 0:
		multiplayer.multiplayer_peer.disconnect_peer(id)      # one van per game
		return
	peer_id = id
	peer_joined.emit()

func _on_peer_disconnected(id: int) -> void:
	if id == peer_id:
		peer_id = 0
		peer_left.emit()

## Send the van what it is allowed to see (call after every spawn / restart).
func send_view() -> void:
	if is_host and peer_id != 0 and game:
		rx_view.rpc_id(peer_id, game.door.partner_view, game.snapshot())

func push_snap() -> void:
	if is_host and peer_id != 0 and game and is_instance_valid(game):
		snap_t = 0.0
		rx_snap.rpc_id(peer_id, game.snapshot())

func _process(delta: float) -> void:
	if is_host and peer_id != 0:
		snap_t += delta
		if snap_t >= SNAP_EVERY:
			push_snap()

@rpc("any_peer", "call_remote", "reliable")
func rx_req(kind: String, arg) -> void:
	if not is_host or multiplayer.get_remote_sender_id() != peer_id or game == null:
		return
	requests += 1
	game.van_request(kind, arg)       # the host validates; the van only learns the result from snapshots
	push_snap()

# ---------------------------------------------------------------- van side
## Used as the van model's send Callable.
func request(kind: String, arg = null) -> void:
	if not is_host and connected():
		rx_req.rpc_id(1, kind, arg)

@rpc("authority", "call_remote", "reliable")
func rx_view(view: Dictionary, snap: Dictionary) -> void:
	view_received.emit(view, snap)

@rpc("authority", "call_remote", "unreliable_ordered")
func rx_snap(snap: Dictionary) -> void:
	if van:
		van.set_snap(snap)

# ---------------------------------------------------------------- live CCTV (host -> van), channel 2
## Host: one JPEG frame from one of the real cameras in the agent's world (cctv.gd calls this).
func send_cam(cam: int, jpg: PackedByteArray) -> void:
	if is_host and peer_id != 0:
		rx_cam.rpc_id(peer_id, cam, jpg)

@rpc("authority", "call_remote", "unreliable_ordered", 2)
func rx_cam(cam: int, jpg: PackedByteArray) -> void:
	cam_rx += 1
	cam_frame.emit(cam, jpg)
