extends Node
## Two-player LOBBY state (character selection), synced by the HOST over the existing ENet link (net.gd).
## The node must be named "Lobby" on both ends (sibling of "Link"). Slot 0 = host, slot 1 = guest.
## The host owns the state and is the only judge: the guest sends requests (name / claim / ready), the host
## applies them, then pushes the whole state back. Both screens draw from `st`, so they always agree.
## START (host only) tells the guest how the game begins:
##   "normal" = the host claimed AGENT: the host's machine runs the authoritative game, the guest is the van.
##   "swap"   = the host claimed VAN: the game must run on the agent's machine, so the guest opens an ENet
##              server on `port` and the host re-joins it (boot.gd does the actual swap).
##              ONLINE: the guest opens a new relay room instead and sends its code back with "swap_ok".

const AGENT := "agent"
const VAN := "van"

signal changed                      # st changed (redraw)
signal note(text: String)           # a short message for this player (rejected claim, …)
signal start(mode: String, port: int)   # guest: the host pressed START
signal swap_answer(ok: bool, code: String)   # host: the guest opened (or could not open) the swap server / room
signal left                         # guest: lost the host (left / closed / never found)

var link: Node                      # net.gd
var me := 0                         # my slot: 0 host, 1 guest
var phase := "lobby"                # lobby / starting
var st := {
	"names": ["Player 1", "Player 2"],
	"roles": ["", ""],
	"ready": [false, false],
	"guest_in": false,
	"ip": "127.0.0.1",
	"port": 24680,
	"online": false,                # ONLINE = over the relay with a room code (else LAN by IP)
	"code": "",                     # ONLINE: the room code ("" until the relay answers)
}

func setup_host(l: Node, my_name: String, ip: String, port: int, online := false) -> void:
	link = l
	me = 0
	st["names"][0] = clean_name(my_name, 0)
	st["ip"] = ip
	st["port"] = port
	st["online"] = online
	link.peer_joined.connect(_on_guest_joined)
	link.peer_left.connect(_on_guest_left)

func setup_guest(l: Node, my_name: String, ip: String, port: int, code := "") -> void:
	link = l
	me = 1
	st["names"][1] = clean_name(my_name, 1)
	st["ip"] = ip
	st["port"] = port
	st["online"] = code != ""
	st["code"] = code
	link.joined.connect(func(): act("name", st["names"][1]))
	link.peer_left.connect(_on_lost)
	link.join_failed.connect(_on_lost)

static func clean_name(n: String, slot: int) -> String:
	n = n.strip_edges().replace("\n", " ").left(16)
	return n if n != "" else "Player %d" % (slot + 1)

func is_host() -> bool:
	return me == 0

func other() -> int:
	return 1 - me

func role_owner(role: String) -> int:
	return st["roles"].find(role)

func can_start() -> bool:
	return st["guest_in"] and st["roles"][0] != "" and st["roles"][1] != "" \
		and st["roles"][0] != st["roles"][1] and st["ready"][0] and st["ready"][1]

## This player does something. The host applies it, the guest asks the host.
func act(kind: String, arg = null) -> void:
	if phase != "lobby":
		return
	if is_host():
		_apply(0, kind, arg)
	elif link.connected():
		rq.rpc_id(1, kind, arg)

## HOST: press START. Returns the mode ("normal" / "swap") or "" when not allowed yet.
func begin(swap_port: int) -> String:
	if not is_host() or not can_start() or phase != "lobby":
		return ""
	phase = "starting"
	var mode := "normal" if st["roles"][0] == AGENT else "swap"
	rx_start.rpc_id(link.peer_id, mode, swap_port)
	return mode

## HOST: a START that could not happen (swap refused) — back to picking, nobody ready.
func reopen() -> void:
	phase = "lobby"
	st["ready"] = [false, false]
	_push()

## HOST, ONLINE: the relay opened the room.
func set_code(code: String) -> void:
	st["code"] = code
	_push()

## Guest -> host during a swap: could the guest open its server? ONLINE: `code` = the guest's new room.
func answer_swap(ok: bool, code := "") -> void:
	if not is_host() and link.connected():
		rq.rpc_id(1, "swap_ok" if ok else "swap_fail", code)

# ---------------------------------------------------------------- host side
func _on_guest_joined() -> void:
	st["guest_in"] = true
	_push()

func _on_guest_left() -> void:
	st["guest_in"] = false
	st["names"][1] = "Player 2"
	st["roles"][1] = ""
	st["ready"][1] = false
	st["ready"][0] = false
	if phase == "lobby":
		note.emit("Your friend left the lobby.")
	_push()

@rpc("any_peer", "call_remote", "reliable")
func rq(kind: String, arg) -> void:
	if not is_host() or multiplayer.get_remote_sender_id() != link.peer_id:
		return
	if kind == "swap_ok" or kind == "swap_fail":
		if phase == "starting":
			swap_answer.emit(kind == "swap_ok", str(arg) if arg != null else "")
		return
	if phase == "lobby":
		_apply(1, kind, arg)

func _apply(who: int, kind: String, arg) -> void:
	match kind:
		"name":
			st["names"][who] = clean_name(str(arg), who)
		"claim":
			var role := str(arg)
			if role != AGENT and role != VAN:
				return
			if st["roles"][1 - who] == role:
				_tell(who, "%s already took that card." % st["names"][1 - who])
				_push()          # the guest redraws from the unchanged state
				return
			st["roles"][who] = "" if st["roles"][who] == role else role
			st["ready"][who] = false
		"ready":
			if st["roles"][who] == "":
				_tell(who, "Pick a character card first.")
				_push()
				return
			st["ready"][who] = bool(arg)
		_:
			return
	_push()

func _tell(who: int, text: String) -> void:
	if who == me:
		note.emit(text)
	elif link.peer_id != 0:
		rx_note.rpc_id(link.peer_id, text)

func _push() -> void:
	changed.emit()
	if link and link.peer_id != 0:
		rx_state.rpc_id(link.peer_id, st)

# ---------------------------------------------------------------- guest side
@rpc("authority", "call_remote", "reliable")
func rx_state(s: Dictionary) -> void:
	st = s
	changed.emit()

@rpc("authority", "call_remote", "reliable")
func rx_note(text: String) -> void:
	note.emit(text)

@rpc("authority", "call_remote", "reliable")
func rx_start(mode: String, port: int) -> void:
	phase = "starting"
	start.emit(mode, port)

func _on_lost() -> void:
	if phase == "lobby" and is_inside_tree():
		left.emit()
