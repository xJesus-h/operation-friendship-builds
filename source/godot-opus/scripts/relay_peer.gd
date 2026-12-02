extends MultiplayerPeerExtension
## ONLINE transport: Godot high-level multiplayer through the WebSocket relay (relay/of_relay.py), so two
## players on different networks (NAT / CGNAT / hotspot) need no router setup. Works on desktop and web.
## Host = peer id 1, guest = peer id 2. Binary messages: [channel u8][transfer_mode u8][payload].
## Congestion: UNRELIABLE / UNRELIABLE_ORDERED packets are DROPPED while more than CONGEST_BYTES are
## waiting to go out, so live CCTV frames can never back up the game data (reliable packets always go).

signal room_ready(code: String)     # host: the relay opened a room
signal failed(msg: String)          # unreachable relay, bad code, room full, lost connection, host left

const PROTO := 1
const CONGEST_BYTES := 256 * 1024
const MAX_MSG := 4 * 1024 * 1024
const CONNECT_TIMEOUT := 10.0

var ws := WebSocketPeer.new()
var room_code := ""
var error_msg := ""
var dropped := 0                    # unreliable packets dropped under congestion (tests / debug)
var congest_bytes := CONGEST_BYTES

var _server := false
var _code := ""                     # guest: the code to join
var _status := CONNECTION_DISCONNECTED
var _paired := false
var _hello_sent := false
var _t0 := 0
var _queue: Array = []              # [[from, channel, mode, payload], ...]
var _target := 0
var _channel := 0
var _mode := TRANSFER_MODE_RELIABLE
var _refuse := false

func _init() -> void:
	ws.inbound_buffer_size = MAX_MSG + 1024
	ws.outbound_buffer_size = MAX_MSG + 1024
	ws.max_queued_packets = 8192
	ws.heartbeat_interval = 5.0     # idle lobby / receive-only guest: keeps NAT open and lets TCP notice a dead link

## Open a room on the relay (this side = peer 1). Watch room_ready / failed.
func host(url: String) -> Error:
	_server = true
	return _open(url)

## Join a room by code (this side = peer 2).
func join(url: String, code: String) -> Error:
	_server = false
	_code = code.strip_edges().to_upper()
	return _open(url)

func _open(url: String) -> Error:
	var err := ws.connect_to_url(url)
	if err != OK:
		error_msg = "Can't reach the online relay (%s)." % url
		return err
	_status = CONNECTION_CONNECTING
	_t0 = Time.get_ticks_msec()
	return OK

func _fail(msg: String) -> void:
	var was_paired := _paired
	if error_msg == "":
		error_msg = msg
	_paired = false
	if _status != CONNECTION_DISCONNECTED:
		_status = CONNECTION_DISCONNECTED
		ws.close()
		if was_paired:
			peer_disconnected.emit(2 if _server else 1)
		failed.emit(error_msg)

# ---------------------------------------------------------------- MultiplayerPeerExtension
func _poll() -> void:
	if _status == CONNECTION_DISCONNECTED:
		return
	ws.poll()
	var state := ws.get_ready_state()
	if state == WebSocketPeer.STATE_CONNECTING:
		if Time.get_ticks_msec() - _t0 > CONNECT_TIMEOUT * 1000.0:
			_fail("Can't reach the online relay. Check your internet connection (or play over LAN).")
		return
	if state == WebSocketPeer.STATE_OPEN and not _hello_sent:
		_hello_sent = true
		var hello := {"op": "host", "v": PROTO} if _server else {"op": "join", "code": _code, "v": PROTO}
		ws.send_text(JSON.stringify(hello))
	while ws.get_available_packet_count() > 0:
		var pkt := ws.get_packet()
		if ws.was_string_packet():
			_on_control(pkt.get_string_from_utf8())
			if _status == CONNECTION_DISCONNECTED:
				return
		elif _paired and pkt.size() >= 2:
			_queue.append([2 if _server else 1, pkt[0], pkt[1], pkt.slice(2)])
	if ws.get_ready_state() == WebSocketPeer.STATE_CLOSED:
		if not _hello_sent:
			_fail("Can't reach the online relay. Check your internet connection (or play over LAN).")
		elif not _server and ws.get_close_reason() == "room closed":
			_fail("Your friend closed the room.")   # peer_left frame is dropped with the close (see below)
		elif (_server and room_code == "") or (not _server and not _paired):
			# Godot drops queued packets once the socket leaves OPEN, so an error frame that lands in the
			# same poll as the close never reaches _on_control; the close reason still survives.
			var why := ws.get_close_reason()
			if why == "error":
				# the relay's msg text went with the dropped frame; a refused join is a wrong/closed code (or a full room)
				why = "The online relay refused the connection." if _server else "No room %s (wrong code, closed, or already full)." % _code
			_fail(why if why != "" else "The online relay closed the connection.")
		else:
			_fail("Lost the connection to the online relay.")

func _on_control(text: String) -> void:
	var m = JSON.parse_string(text)
	if not (m is Dictionary):
		return
	match str(m.get("op", "")):
		"room":
			room_code = str(m.get("code", ""))
			_status = CONNECTION_CONNECTED
			room_ready.emit(room_code)
		"joined":
			_paired = true
			_status = CONNECTION_CONNECTED
			peer_connected.emit(1)
		"peer_joined":
			if _server and not _paired:
				_paired = true
				peer_connected.emit(2)
		"peer_left":
			if _server:
				if _paired:
					_paired = false
					_queue.clear()
					peer_disconnected.emit(2)
			else:
				_fail("Your friend closed the room.")
		"error":
			_fail(str(m.get("msg", "The online relay refused the connection.")))

func _get_available_packet_count() -> int:
	return _queue.size()

func _get_packet_script() -> PackedByteArray:
	if _queue.is_empty():
		return PackedByteArray()
	return _queue.pop_front()[3]

func _get_packet_peer() -> int:
	return _queue[0][0] if not _queue.is_empty() else 0

func _get_packet_channel() -> int:
	return _queue[0][1] if not _queue.is_empty() else 0

func _get_packet_mode() -> TransferMode:
	return (_queue[0][2] as TransferMode) if not _queue.is_empty() else TRANSFER_MODE_RELIABLE

func _put_packet_script(buf: PackedByteArray) -> Error:
	if not _paired or ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return ERR_UNCONFIGURED
	var other := 2 if _server else 1
	if _target == 3 - other or _target == -other or (_target > 0 and _target != other):
		return OK                       # addressed to nobody on this link
	if _mode != TRANSFER_MODE_RELIABLE and ws.get_current_outbound_buffered_amount() > congest_bytes:
		dropped += 1                    # live data (CCTV / snapshots) is worthless late: drop it
		return OK
	var out := PackedByteArray([_channel, _mode])
	out.append_array(buf)
	return ws.send(out, WebSocketPeer.WRITE_MODE_BINARY)

func _set_transfer_channel(c: int) -> void:
	_channel = c

func _get_transfer_channel() -> int:
	return _channel

func _set_transfer_mode(m: TransferMode) -> void:
	_mode = m

func _get_transfer_mode() -> TransferMode:
	return _mode

func _set_target_peer(p: int) -> void:
	_target = p

func _get_unique_id() -> int:
	return 1 if _server else 2

func _is_server() -> bool:
	return _server

func _get_connection_status() -> ConnectionStatus:
	return _status

func _close() -> void:
	error_msg = ""
	_paired = false
	_queue.clear()
	_status = CONNECTION_DISCONNECTED
	ws.close()

func _disconnect_peer(p: int, _force: bool) -> void:
	if not _server and p == 1:
		_close()
	# host: the relay allows one guest per room, so there is never a second one to kick

func _get_max_packet_size() -> int:
	return MAX_MSG - 16

func _is_server_relay_supported() -> bool:
	return false

func _set_refuse_new_connections(on: bool) -> void:
	_refuse = on

func _is_refusing_new_connections() -> bool:
	return _refuse
