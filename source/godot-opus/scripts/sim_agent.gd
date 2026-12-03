extends RefCounted
## SOLO VAN mode: a scripted field agent playing the (hidden) host game. It reads ONLY door.agent_view,
## reads out what it sees as radio text (placeholder captions, no voice), and acts only on what the van
## "says": the van's CALL clicks (van_request "call") stand in for the van's voice. The host still judges.

const DoorData := preload("res://scripts/door_data.gd")
const World := preload("res://scripts/world.gd")

const ROUTE_T := 24.0            # seconds of HELD lift the crawl / jump / shimmy takes
const REACT := 1.2               # the agent's reaction time to a call

var g: Node                      # host game
var av: Dictionary
var heard: Array = []
var said := {}
var wait := 0.0
var route_t := 0.0
var stuck_said := false
var piece := -1
var placed := {}
var last_lamps := ""
var set_round := -1
var set_dials := {}          # dials set from the van's calls this round
var turning := -1            # the handle the van named, being turned (hold E)
var gauges_said := ""
var gauge_t := 0.0

func _init(game: Node) -> void:
	g = game
	av = game.door.agent_view

func hear(a: Dictionary) -> void:
	heard.append(a)

func radio(t: String) -> void:
	g.radio.append("AGENT: \"%s\"" % t)

func _once(id: String, t: String) -> void:
	if not said.has(id):
		said[id] = true
		radio(t)

func tick(d: float) -> void:
	wait = max(0.0, wait - d)
	var S = g.S
	match g.state:
		S.INTRO, S.CUTSCENE:
			g.skip_intro()
		S.PIPE:
			_once("pipe", "…ugh. I'm pinned under a pipe and the water's rising. Lifting it — talk to me.")
			g.in_e = true
		S.VENTS:
			if g.drill != "":
				_once("practice", "Practice line first: TEST. Trace it and tell me the handle.")
			else:
				_once("vents", "Vent %d is pouring! Which handle?" % (av["vents"]["leak"] + 1))
			_answer("handle")
			# hold E on the named handle until it turns (the host's hold-E rules; e_spent drops it after)
			g.in_e = turning >= 0 and not g.e_spent
			if turning >= 0 and (g.handle_ok or g.e_spent):
				turning = -1
				g.in_e = false
			if g.handle_ok:
				_gauges(d)
		S.ELEVATOR:
			g.in_e = false
			if not g.code_ok:
				g.player.position = World.POS_BREAKERS
				var lamps_now := DoorData.lamps_text(av)
				if lamps_now != last_lamps:
					last_lamps = lamps_now
					radio("Breaker lamps: " + lamps_now)
				_answer("flip")
			_route(d)
		S.DOOR_WALK:
			g.in_e = false
			if not said.has("walk"):
				said["walk"] = true
				wait = 2.0                     # walking up the corridor
			elif wait <= 0.0 and not said.has("touch"):
				said["touch"] = true
				g.player.position = World.POS_DOOR + Vector3(-1.5, 0, 0)
				g.press_interact()
				radio("There's a DOOR. Four stone dials under it, symbols all round them, and a lever. Call me the symbols.")
		S.DOOR:
			_answer("plate")
		S.MOSAIC:
			if piece < 0 or placed.has(piece):
				for p in av["tray"].size():
					if not placed.has(p):
						piece = p
						break
				radio("Piece %s: %s. Where does it go?" % [DoorData.PIECE_NAMES[piece], DoorData.SYMBOLS[av["tray"][piece]]["name"]])
			_answer("slot")
	heard = heard.filter(func(a): return a.get("kind", "") in ["flip", "plate", "slot", "handle"])

## Act on the van's calls for the current beat (one per reaction time).
func _answer(kind: String) -> void:
	if heard.is_empty() or wait > 0.0:
		return
	var a: Dictionary = heard.pop_front()
	if a.get("kind", "") != kind:
		radio("What? I'm not on that.")
		return
	wait = REACT
	match kind:
		"handle":
			if int(a["value"]) < 0 or int(a["value"]) >= World.HANDLE_XS.size():
				return
			turning = int(a["value"])
			g.player.position = Vector3(World.HANDLE_XS[turning], 0, World.BANK_Z - 0.6)
			g.e_spent = false
			radio("On the %s handle — turning it." % DoorData.handle_name(turning))
		"flip":
			g.flip_breaker(int(a["value"]))
		"plate":
			# find the dial holding the called symbol this round, turn it there; lever once all 4 are set
			if set_round != g.door_step:
				set_round = g.door_step
				set_dials.clear()
			var dl: Array = av["rounds"][g.door_step]["dials"]
			for i in dl.size():
				var k: int = dl[i].find(a["value"])
				if k >= 0:
					while g.dial_pos[i] != k:
						g.turn_dial(i, 1)
					set_dials[i] = true
			if set_dials.size() >= dl.size():
				set_dials.clear()
				g.pull_sync()
		"slot":
			if piece >= 0 and g.place_mosaic(piece, int(a["value"])):
				placed[piece] = true
				radio("It's in.")
			else:
				radio("Spat it back out! Wrong hole.")

## Flow cut: call the needles out whenever the picture changes ("1 HIGH, 2 low, 3 green").
func _gauges(d: float) -> void:
	gauge_t += d
	var a: Array = []
	for i in DoorData.GAUGES:
		if g.drill == "" or i == 0:
			var w: String = g.gauge_word(i)
			a.append("%d %s" % [i + 1, w.to_upper() if w != "green" else w])
	var t := "Needles: " + ", ".join(a)
	if t != gauges_said and gauge_t >= REACT:
		gauges_said = t
		gauge_t = 0.0
		radio(t)

## Elevator: side door once LIFT power is on; crawl only while the van holds the lift; then jam.
func _route(d: float) -> void:
	if not g.code_ok:
		return
	if not g.side_open:
		g.player.position = World.POS_SIDE_DOOR + Vector3(0, 0, 1)
		g._do("side")
		radio("Side door's open — going in. HOLD that lift!")
		return
	if not g.has_crowbar:
		if g.lift_held:
			route_t += d
			stuck_said = false
		elif not stuck_said and route_t > 0.0:
			stuck_said = true
			radio("It's slipping — I'm frozen in here! Hold it!")
		g.route_crawled = route_t > ROUTE_T * 0.3
		g.route_jumped = route_t > ROUTE_T * 0.6
		g.route_shimmied = route_t > ROUTE_T * 0.9
		if route_t >= ROUTE_T:
			g.player.position = World.POS_CROWBAR
			g._do("crowbar")
			radio("Got the crowbar. Jamming the lift — keep it held!")
		return
	g.player.position = World.POS_PANEL + Vector3(0, 0, -1)
	g.in_e = true          # hold E; the host only lets the jam progress while the lift is held
