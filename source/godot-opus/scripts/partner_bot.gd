extends RefCounted
## SOLO operator (stand-in for the van player when you play the agent alone). Text captions only
## (placeholder; in two-player the van talks over the players' own voice chat and this bot is off).
## It only ever reads DoorData.partner_view, it only "hears" what the agent reads out (agent reports:
## the solo stand-in for the agent's voice), and it acts ONLY through game.van_request(), the exact
## requests a van player sends over the network. The host judges every one of them.

const DoorData := preload("res://scripts/door_data.gd")
const World := preload("res://scripts/world.gd")

const WAKE := "Hey — HEY! Open your eyes! Can you hear me? You're pinned and the water's coming in FAST. Do NOT pass out on me!"
const WATER_PINNED := "It's at your chin — LIFT that pipe! Hold it, push, NOW!"
const PIPE := "You're out — good, GOOD. Nine vents over you, one of them is pouring. Tell me which and I'll trace its line!"
const VENT_CALL := "Which vent is pouring? Call me its number — press 1-9."
const HANDLE := "Vent %d… tracing its pipe on my map… it runs to the %s handle. Right-hand wall — HOLD E on it!"
const PUMPS := "Flow's cut, but the line's spiking! I'm dragging the pumps — watch the needles: high, low or green?"
const PUMPS_HOLD := "Hold it… hold it… all three needles in the green…"
const WATER_STANDING := "It's up to your chest! Which vent — GO!"
const VENT_WRONG := "That wasn't it — wrong handle, another vent's blown! Check the number, call it again!"
const VENT_RIGHT := "THAT'S it — water's stopping! Don't celebrate. Corridor. MOVE."
const ELEVATOR := "Elevator's dropping! I've got the panel wiring: get to the breakers by the side door and read me the lamps (1-8)."
const FLIPS := "Got your lamps. Flip %s — in that order, or the master trips."
const CODE_IN := "Lift power's on — side door's unlocked. I'm on the lift brake: move while it's HELD, freeze when it slips!"
const CODE_BAD := "Master tripped — panel reset! Read me the lamps again…"
const CRAWL := "Down — get down, there's a duct. Crawl it, slow."
const JUMP := "Pipe across — jump it. Don't think, just jump."
const JUMP_FAIL := "Up — you're okay. Again. Jump it."
const SHIMMY := "Sideways now. Back to the wall. Nearly there."
const CROWBAR := "Got it? Good. Jam it in — now. I'll keep the brake on."
const BANGING := "…hear that? Fists on the doors up there. They know you're down here. Keep moving."
const DOOR := "Wait. Stop. What IS that? It's not on the plans — it's not on ANY plans. …It's lighting up. Hand on it. Slowly."
const DOOR_WRONG := "NO — a dial's off! Same symbols. Check each one against what I said."
const DOOR_OPEN := "It's moving — it's OPENING!"
const MOSAIC := "It's open — a frame behind it, ten holes, ten pieces face down. I've got the finished picture. Tell me the symbol on each piece."
const MOSAIC_ASK := "%s? …checking my key… That one goes %s."
const MOSAIC_YES := "Yes — locked."
const MOSAIC_NO := "NO — not there! Cost us five. %s goes %s."

const DIGIT_GAP := 0.6        # seconds between the bot's keypad presses
const HOLD_ON := 0.55         # brake pressure the bot keeps between (inside the green)
const HOLD_OFF := 0.7

var view: Dictionary
var holding := false
var vent := 0                  # the vent number the agent called, waiting to be traced on the map
var vent_t := 0.0
var pump_dir := [1.0, 1.0, 1.0] # which way the bot thinks each pump moves its needle (flips at the end stops)
var green_said := false
const PUMP_SPEED := 0.12        # slider travel per second while easing a pump
var plan_line := ""            # the flips the bot calls once it has the lamps

func _init(partner_view: Dictionary) -> void:
	view = partner_view

## The agent read something out (solo: keys 1-9 at the vents / flips at the panel stand in for his voice).
func hear(kind: String, value) -> void:
	if kind == "vent":
		vent = int(value)
		vent_t = 0.0
	elif kind == "lamps":
		var p := plan(view, value)
		plan_line = FLIPS % ", ".join(p.map(func(i): return str(i + 1))) if not p.is_empty() else ""

## Called from game.tick() in solo mode. Only van requests, nothing else.
func tick(g, d: float) -> void:
	if plan_line != "" and g.state == g.S.ELEVATOR and not g.code_ok and g.near(World.POS_BREAKERS, 1.6) and g.dialog_hold <= 0.0:
		g.say(plan_line, 6.0)
		plan_line = ""
	if vent > 0 and g.state == g.S.VENTS:
		vent_t += d
		if vent_t >= DIGIT_GAP * 3:          # traces the called vent's pipe on ITS map (partner_view)
			g.say(HANDLE % [vent, DoorData.handle_name(view["vents"]["to"][vent - 1]).to_upper()], 8.0)
			vent = 0
	if g.state == g.S.VENTS and g.handle_ok:
		_ease_pumps(g, d)
	if g.code_ok and not g.jammed and g.state == g.S.ELEVATOR:
		var want: bool = g.lift_p < HOLD_ON or (holding and g.lift_p < HOLD_OFF)
		if want != holding:
			holding = want
			g.van_request("hold", want)
	elif holding:
		holding = false
		g.van_request("hold", false)

## Flow cut: the bot drags each pump by what the agent would call for its needle (high / low / green).
## shortcut: reads g.gauge_word() as the solo agent's voice; it can't tell a pump's direction, so it learns it
## at the end stops (a pump pushed to 0 or 1 without reaching green runs the other way next).
func _ease_pumps(g, d: float) -> void:
	var all := true
	for i in g.pump.size():
		var w: String = g.gauge_word(i)
		if w == "green" or (g.drill != "" and i > 0):
			continue
		all = false
		var v: float = g.pump[i] + pump_dir[i] * (1.0 if w == "low" else -1.0) * PUMP_SPEED * d
		if v <= 0.0 or v >= 1.0:
			pump_dir[i] = -pump_dir[i]
		g.van_request("pump", [i, clampf(v, 0.0, 1.0)])
	if all and not green_said:
		green_said = true
		g.say(PUMPS_HOLD, 3.0)
	green_said = green_said and all

func lift_call() -> String:
	return ELEVATOR

## Which breakers to flip (0-based), in an order that never trips the master. view = partner_view only;
## lamps = what the agent read out.
static func plan(pv: Dictionary, lamps: Array) -> Array:
	var bus: Array = pv["lift"]["bus"]
	var jumpers: Array = pv["lift"]["jumpers"]
	var sim := func(ls: Array, i: int) -> Array:
		var r := ls.duplicate()
		r[i] = not r[i]
		for j in jumpers:
			if j[0] == i:
				r[j[1]] = not r[j[1]]
		return r
	var good := func(ls: Array, want_solved: bool) -> bool:
		var c := {"L": [0, 0], "P": [0, 0], "F": [0, 0]}
		for i in ls.size():
			c[bus[i]][1] += 1
			if ls[i]:
				c[bus[i]][0] += 1
		if want_solved:
			return c["L"][0] == c["L"][1] and c["P"][0] == 0
		return not (c["L"][0] * 2 > c["L"][1] and c["P"][0] * 2 > c["P"][1])
	var best: Array = []
	for mask in 1 << lamps.size():
		var ls := lamps.duplicate()
		var set: Array = []
		for i in lamps.size():
			if mask & (1 << i):
				ls = sim.call(ls, i)
				set.append(i)
		if good.call(ls, true) and (best.is_empty() or set.size() < best.size()):
			best = set
	# order: greedily pick a next flip that doesn't trip
	var ls2 := lamps.duplicate()
	var order: Array = []
	var left := best.duplicate()
	while not left.is_empty():
		var picked := -1
		for i in left:
			if good.call(sim.call(ls2, i), false):
				picked = i
				break
		if picked < 0:
			picked = left[0]
		ls2 = sim.call(ls2, picked)
		order.append(picked)
		left.erase(picked)
	return order

## The call-out for the step the agent is ON. It always names the NEXT symbol needed.
func door_call(step: int) -> String:
	if step >= view["targets"].size():
		return ""
	var t: Array = view["targets"][step]
	var a: Array = []
	for i in t.size():
		a.append("%d) %s" % [i + 1, DoorData.SYMBOLS[t[i]]["name"]])   # names only: 4 lookalike warnings overflow the dialog box
	return "Dials — " + "   ".join(a) + ".  Lever!"

## The agent described a glyph; the operator looks it up in HIS key and names the hole.
func describe_glyph(glyph: String) -> String:
	return MOSAIC_ASK % [String(DoorData.SYMBOLS[glyph]["name"]).capitalize(), DoorData.slot_text(view["piece_key"][glyph])]

func vent_call() -> String:
	return VENT_CALL

func confirm_mosaic(glyph: String, ok: bool) -> String:
	return MOSAIC_YES if ok else MOSAIC_NO % [String(DoorData.SYMBOLS[glyph]["name"]).capitalize(), DoorData.slot_text(view["piece_key"][glyph])]
