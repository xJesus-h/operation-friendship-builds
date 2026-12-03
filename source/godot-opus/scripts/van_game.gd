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

## Remote valve motor: the van's trace line reached the selected valve's motor (or a sweep cut it).
func patch(serial: String) -> void:
	request("patch", serial)

func patch_cut() -> void:
	request("patch_cut")

## Solo VAN only (the scripted agent can't hear you): these clicks are your voice.
func call_plate(id: String) -> void:
	request("call", {"kind": "plate", "value": id})

func call_slot(slot: int) -> void:
	request("call", {"kind": "slot", "value": slot})

func objective() -> String:
	match st():
		"INTRO", "CUTSCENE", "PIPE":
			return "He's pinned. Get ready for the vents"
		"VENTS":
			if snap.get("drill", "") == "valve":
				return "Practice, clock paused: pick TEST, trace the line, turn the wheel"
			return "VENTS: he reads you the pouring pipe's code. Shut it off from the van"
		"ELEVATOR":
			if snap.get("drill", "") == "breaker":
				return "Practice, clock paused: he flips the TEST breaker"
			if not snap.get("code_ok", false):
				return "HACK: he reads you the lights, you tell him which breakers to flip"
			return "HACK: keep the lift brake in the green while he gets the crowbar"
		"DOOR_WALK":
			return "He's heading for the door. Open DOOR"
		"DOOR":
			return "DOOR: tell him the symbol for each of his 4 dials"
		"MOSAIC":
			return "MOSAIC: he describes a symbol, you tell him which hole"
		"WHITEOUT", "COMPLETE":
			return "COMPLETE"
		"FAILED":
			return "SIGNAL LOST"
	return ""
