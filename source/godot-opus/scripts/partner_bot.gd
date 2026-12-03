extends RefCounted
## Scripted van partner (single-player stand-in). Text only. It is the ONLY thing that
## reads DoorData.partner_view. Replace with the van player's screen / bot partner later.

const DoorData := preload("res://scripts/door_data.gd")

const WAKE := "Hey — HEY! Open your eyes! Can you hear me? You're pinned and the water's coming in FAST. Do NOT pass out on me!"
const WATER_PINNED := "It's at your chin — LIFT that pipe! Hold it, push, NOW!"
const PIPE := "You're out — good, GOOD. Nine vents over you, one of them's the burst main. Hang on — pulling the fault log!"
const VENT_CALL := "Fault log says VENT %d — the %s %s one. Water's coming out of it. Shut it!"
const WATER_STANDING := "It's up to your chest! Pick a vent — any vent — GO!"
const VENT_ONE := "Vent one—"
const VENT_WRONG := "No! Wrong vent — it's still coming! Next one!"
const VENT_RIGHT := "THAT'S it — water's stopping! Don't celebrate. Corridor. MOVE."
const ELEVATOR := "Elevator's dropping — it's coming DOWN on you! Side door, machine room, find something to jam it. GO!"
const CRAWL := "Down — get down, there's a duct. Crawl it, slow."
const JUMP := "Pipe across — jump it. Don't think, just jump."
const JUMP_FAIL := "Up — you're okay. Again. Jump it."
const SHIMMY := "Sideways now. Back to the wall. Nearly there."
const CROWBAR := "Got it? Good. Jam it in — now."
const BANGING := "…hear that? Fists on the doors up there. They know you're down here. Keep moving."
const DOOR := "Wait. Stop. What IS that? It's not on the plans — it's not on ANY plans. …It's lighting up. Hand on it. Slowly."
const DOOR_WRONG := "NO — wrong one! That cost us ten seconds. Listen to me!"
const DOOR_OPEN := "It's moving — it's OPENING!"
const MOSAIC := "It's open — there's a frame behind it, six pieces, face down. I've got the picture on my feed but I can't see your frame. Tell me what's on the back of each piece."
const MOSAIC_ASK := "%s? …checking… That's %s. Find its outline in the frame."
const MOSAIC_YES := "Yes — that's %s. Locked."
const MOSAIC_NO := "NO — that's not where %s goes! Cost us five. Look at the outlines!"

var view: Dictionary

func _init(partner_view: Dictionary) -> void:
	view = partner_view

## The call-out for the step the agent is ON. It always names the NEXT symbol needed,
## so a loop or a wrong press never sends the agent back to symbol 1.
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

## The agent read out a glyph; the partner looks it up in HIS key and names the picture part.
## He never says where it goes — only the agent can see the frame.
func describe_glyph(glyph: String) -> String:
	var name: String = DoorData.GLYPHS[glyph]
	return MOSAIC_ASK % [name.capitalize(), DoorData.CELL_NAMES[view["piece_key"][glyph]]]

## The burst vent as the operator reads it off his fault log: number, colour, shape.
func vent_call(info: Dictionary) -> String:
	return VENT_CALL % [info["num"], info["colour"], info["shape"]]

func confirm_mosaic(glyph: String, ok: bool) -> String:
	var what: String = DoorData.CELL_NAMES[view["piece_key"][glyph]]
	return MOSAIC_YES % what if ok else MOSAIC_NO % what
