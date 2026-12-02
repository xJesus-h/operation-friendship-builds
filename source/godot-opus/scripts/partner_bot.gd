extends RefCounted
## SOLO operator (stand-in for the van player when you play the agent alone). Text captions only
## (placeholder; in two-player the van talks over the players' own voice chat and this bot is off).
## It only ever reads DoorData.partner_view, it only "hears" what the agent reads out (agent reports:
## the solo stand-in for the agent's voice), and it acts ONLY through game.van_request(), the exact
## requests a van player sends over the network. The host judges every one of them.

const DoorData := preload("res://scripts/door_data.gd")

const WAKE := "Hey — HEY! Open your eyes! Can you hear me? You're pinned and the water's coming in FAST. Do NOT pass out on me!"
const WATER_PINNED := "It's at your chin — LIFT that pipe! Hold it, push, NOW!"
const PIPE := "You're out — good, GOOD. Nine vents over you, one of them is pouring. Read me its serial and I'll close the valve!"
const VENT_CALL := "Which pipe is pouring? Read me the serial — press 1-9 on that vent's number."
const WATER_STANDING := "It's up to your chest! Find that serial — GO!"
const VENT_WRONG := "That wasn't it — I opened the wrong valve, another pipe's blown! Read it again, slower!"
const VENT_RIGHT := "THAT'S it — water's stopping! Don't celebrate. Corridor. MOVE."
const ELEVATOR := "Elevator's dropping! I can override it but I need a 2-digit code. My note: %s. Read me the floor sign by the lift and the breaker panel by the side door!"
const CODE_IN := "Code's in — side door's unlocked. I'm on the lift brake: move while it's HELD, freeze when it slips!"
const CODE_BAD := "Keypad says no — I'll re-check your numbers…"
const CRAWL := "Down — get down, there's a duct. Crawl it, slow."
const JUMP := "Pipe across — jump it. Don't think, just jump."
const JUMP_FAIL := "Up — you're okay. Again. Jump it."
const SHIMMY := "Sideways now. Back to the wall. Nearly there."
const CROWBAR := "Got it? Good. Jam it in — now. I'll keep the brake on."
const BANGING := "…hear that? Fists on the doors up there. They know you're down here. Keep moving."
const DOOR := "Wait. Stop. What IS that? It's not on the plans — it's not on ANY plans. …It's lighting up. Hand on it. Slowly."
const DOOR_WRONG := "NO — it reset! Back to the start, from the top. Listen to me!"
const DOOR_OPEN := "It's moving — it's OPENING!"
const MOSAIC := "It's open — a frame behind it, six holes, six pieces face down. I've got the finished picture. Tell me the glyph on each piece."
const MOSAIC_ASK := "%s? …checking my key… That one goes %s."
const MOSAIC_YES := "Yes — locked."
const MOSAIC_NO := "NO — not there! Cost us five. %s goes %s."

const DIGIT_GAP := 0.6        # seconds between the bot's keypad presses
const HOLD_ON := 0.55         # brake pressure the bot keeps between (inside the green)
const HOLD_OFF := 0.7

var view: Dictionary
var heard := {}               # what the agent has read out: floor, breakers
var typing: Array = []
var type_t := 0.0
var holding := false
var valve := ""                # serial the agent read out, waiting to be keyed in
var valve_t := 0.0

func _init(partner_view: Dictionary) -> void:
	view = partner_view

## The agent read something out (solo: pressing E on the sign/panel stands in for the agent's voice).
func hear(kind: String, value) -> void:
	if kind == "serial":
		valve = str(value)
		valve_t = 0.0
		return
	heard[kind] = value
	if heard.has("floor") and heard.has("breakers") and typing.is_empty():
		typing = DoorData.code_from(view, heard["floor"], heard["breakers"])
		type_t = 0.0

## Called from game.tick() in solo mode. Only van requests, nothing else.
func tick(g, d: float) -> void:
	if not typing.is_empty() and not g.code_ok:
		type_t += d
		if type_t >= DIGIT_GAP:
			type_t = 0.0
			g.van_request("digit", typing.pop_front())
	if valve != "":
		valve_t += d
		if valve_t >= DIGIT_GAP * 3:
			var s := valve
			valve = ""
			g.van_request("valve", s)
	if g.code_ok and not g.jammed and g.state == g.S.ELEVATOR:
		var want: bool = g.lift_p < HOLD_ON or (holding and g.lift_p < HOLD_OFF)
		if want != holding:
			holding = want
			g.van_request("hold", want)
	elif holding:
		holding = false
		g.van_request("hold", false)

func lift_call() -> String:
	return ELEVATOR % DoorData.note_text(view)

## The call-out for the step the agent is ON. It always names the NEXT symbol needed.
func door_call(step: int) -> String:
	var seq: Array = view["sequence"]
	if step <= 0:
		var a: Array = []
		for i in 4:
			a.append(DoorData.call_text(seq[i]))
		return ". ".join(a) + ". Go, go, before it loops!"
	var need: String = DoorData.call_text(seq[step])
	if step == seq.size() - 1:
		return "LAST ONE — %s! Hit it!" % need
	var then: String = DoorData.call_text(seq[step + 1])
	return "YES — %d down! Next: %s. Then %s." % [step, need, then]

## The agent described a glyph; the operator looks it up in HIS key and names the hole.
func describe_glyph(glyph: String) -> String:
	return MOSAIC_ASK % [DoorData.GLYPHS[glyph].capitalize(), DoorData.slot_text(view["piece_key"][glyph])]

func vent_call() -> String:
	return VENT_CALL

func confirm_mosaic(glyph: String, ok: bool) -> String:
	return MOSAIC_YES if ok else MOSAIC_NO % [DoorData.GLYPHS[glyph].capitalize(), DoorData.slot_text(view["piece_key"][glyph])]
