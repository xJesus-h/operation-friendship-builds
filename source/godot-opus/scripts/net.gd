extends Node
## Two-player link (Godot high-level multiplayer over ENet). The node must be named "Link" on both ends.
##   HOST  = the agent's game (game.gd): authoritative, owns the one shared clock, judges everything.
##   VAN   = thin client (van_game.gd): gets partner_view (reliable, on join + every restart) and state
##           snapshots (~10 Hz), sends requests (digit / hold / ping / restart) that the host validates.
## The agent_view never leaves the host.

const PORT := 24680
const SNAP_EVERY := 0.1
const RelayPeer := preload("res://scripts/relay_peer.gd")
const RELAY_URL := "wss://chipanik.com/of-relay"   # override: --relay=URL, or [net] relay_url in user://settings.cfg

signal peer_joined
signal peer_left
signal view_received(view: Dictionary, snap: Dictionary)
signal joined
signal join_failed
signal cam_frame(cam: int, jpg: PackedByteArray)
signal room_ready(code: String)  # ONLINE host: the relay gave this room code
signal relay_failed(msg: String) # ONLINE host: the relay is unreachable / refused / lost (the guest gets join_failed / peer_left)

var is_host := false
var game: Node = null            # host: the authoritative game (set by boot on every spawn)
var van: RefCounted = null       # client: the van model (snapshots go into it)
var peer_id := 0                 # host: the van's peer id (one van only)
var snap_t := 0.0
var requests := 0                # host: requests received (tests)
var cam_rx := 0                  # van: live CCTV frames received (tests)
var online := false              # true = over the WebSocket relay (room codes), false = ENet LAN

## `ready_peer`: an ENet server already opened elsewhere (the lobby's role swap opens it before it lets go
## of the old link, so a busy port is reported while both players are still in the lobby).
func host(port := PORT, ready_peer: MultiplayerPeer = null) -> int:
	if ready_peer is RelayPeer:
		return host_online("", ready_peer)
	var peer := ready_peer
	if peer == null:
		var enet := ENetMultiplayerPeer.new()
		var err := enet.create_server(port, 1)
		if err != OK:
			return err
		peer = enet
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

## The relay URL: --relay=URL on the command line, else [net] relay_url in the settings file, else the default.
static func relay_url(cfg_path := "user://settings.cfg") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--relay="):
			return a.substr(8)
	var c := ConfigFile.new()
	if c.load(cfg_path) == OK:
		var u := str(c.get_value("net", "relay_url", "")).strip_edges()
		if u != "":
			return u
	return RELAY_URL

## ONLINE host: open a room on the relay (room_ready gives the code). `ready_peer`: a RelayPeer that already
## opened its room (the lobby's online role swap); it is polled from now on by this node's multiplayer.
func host_online(url: String, ready_peer: MultiplayerPeer = null) -> int:
	var rp = ready_peer
	if rp == null:
		rp = RelayPeer.new()
		var err: int = rp.host(url)
		if err != OK:
			return err
	multiplayer.multiplayer_peer = rp
	is_host = true
	online = true
	rp.room_ready.connect(func(code): room_ready.emit(code))
	rp.failed.connect(func(msg): relay_failed.emit(msg))
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	if rp.room_code != "":
		room_ready.emit.call_deferred(rp.room_code)
	return OK

## ONLINE guest: join a room by its code.
func join_online(url: String, code: String) -> int:
	var rp := RelayPeer.new()
	var err: int = rp.join(url, code)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = rp
	is_host = false
	online = true
	multiplayer.connected_to_server.connect(func(): joined.emit())
	multiplayer.connection_failed.connect(func(): join_failed.emit())
	multiplayer.server_disconnected.connect(func(): peer_left.emit())
	return OK

## ONLINE: why the relay link ended ("" if it didn't / LAN).
func relay_error() -> String:
	var rp = multiplayer.multiplayer_peer
	return rp.error_msg if rp is RelayPeer else ""

## ONLINE: this room's code ("" on LAN or before the relay answered).
func room_code() -> String:
	var rp = multiplayer.multiplayer_peer
	return rp.room_code if rp is RelayPeer else ""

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
