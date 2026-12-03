extends RefCounted
## VAN side model — a THIN CLIENT (V6). It holds only partner_view (what the van is allowed to see) and the
## host's latest snapshot. Every action is a REQUEST to the host: a direct call into the local host game in
## solo VAN mode, an ENet RPC in two-player (net.gd). The host (game.gd) judges everything and owns the one
## shared clock. van_ui.gd draws this.

const DoorData := preload("res://scripts/door_data.gd")

var view: Dictionary = {}
var snap: Dictionary = {}
var send: Callable               # func(kind: String, arg)
var host: Node = null            # solo VAN mode only: the local host game (snapshot pulled each frame)
var solo := false                # solo VAN: CALL buttons stand in for the van's voice to the scripted agent
var holding := false
var sent: Array = []             # every request sent (tests / debugging)

func setup(partner_view: Dictionary, first_snap: Dictionary, send_fn: Callable, local_host: Node = null) -> void:
	view = partner_view
	snap = first_snap
	send = send_fn
	host = local_host
	solo = local_host != null

func set_snap(s: Dictionary) -> void:
	snap = s

## Solo: pull the local host's state. Two-player: snapshots arrive through net.gd.
func poll() -> void:
	if host and is_instance_valid(host):
		snap = host.snapshot()

func st() -> String:
	return snap.get("state", "INTRO")

func time_left() -> float:
	return snap.get("t", 300.0)

func request(kind: String, arg = null) -> void:
	sent.append([kind, arg])
	if send.is_valid():
		send.call(kind, arg)

func hold(on: bool) -> void:
	if on == holding:
		return
	holding = on
	request("hold", on)

func ping() -> void:
	request("ping")

## VENTS: pick the valve the agent read out, toggle a main, drag the crank wheel. The host judges it all.
func select(serial: String) -> void:
	request("select", serial)

func main(m: int) -> void:
	request("main", m)

func crank(rad: float) -> void:
	request("crank", rad)

## Solo VAN only (the scripted agent can't hear you): these clicks are your voice.
func call_plate(id: String) -> void:
	request("call", {"kind": "plate", "value": id})

func call_slot(slot: int) -> void:
	request("call", {"kind": "slot", "value": slot})

func objective() -> String:
	match st():
		"INTRO", "CUTSCENE", "PIPE":
			return "AGENT IS PINNED — get ready: VENTS manifold"
		"VENTS":
			if snap.get("drill", "") == "valve":
				return "PRACTICE (clock stopped): select the TEST valve, drag the wheel round"
			return "VALVE MANIFOLD (VENTS) — agent reads the pouring serial; shut its main, he bleeds, you crank"
		"ELEVATOR":
			if snap.get("drill", "") == "breaker":
				return "PRACTICE (clock stopped): the agent flips the TEST breaker"
			if not snap.get("code_ok", false):
				return "WIRING (HACK) — he calls the lamps, you plan the flips: LIFT full, PUMP empty"
			return "HOLD THE LIFT BRAKE IN THE GREEN (HACK) while the agent crawls to the crowbar"
		"DOOR_WALK":
			return "AGENT HEADING FOR THE DOOR — open the DOOR screen"
		"DOOR":
			return "CALL THE 6-SYMBOL ORDER (DOOR) — his plates are twisted round"
		"MOSAIC":
			return "MOSAIC — he describes a glyph, you tell him which hole (MOSAIC)"
		"WHITEOUT", "COMPLETE":
			return "COMPLETE"
		"FAILED":
			return "SIGNAL LOST"
	return ""
