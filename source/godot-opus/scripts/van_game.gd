extends RefCounted
## VAN side (outside player, the CCTV operator) — rules only. van_ui.gd draws it.
## Built from Muse's van concept (4-handover-van-side.md), in the SAME project as the inside game,
## reading the same door_data.gd (one source of truth: partner_view is what the van is allowed to see).
## tick(delta) is the only time source, like the inside game, so the auto-test can drive it.
## Agent lines are text captions = PLACEHOLDER until the real second player is wired in (multiplayer is held).

const DoorData := preload("res://scripts/door_data.gd")

enum S { VENTS, HACK_CODE, HACK_HOLD, DOOR_ORDER, DOOR_MOSAIC, COMPLETE, FAILED }
const START_TIME := 300.0
const VENT_COUNT := 9
const BREAKERS := 8
const IDLE_STALL := 8.0          # no hold for 8 s -> the lift groans and slips one hold
const HOLDS_NEEDED := 3
const HOLD_MIN := 0.5            # a clean hold lasts at least this long, released inside the green
const MARKER_SPEED := 0.6
const HOLD_SLOW := 0.3           # the marker crawls while you hold
const PEN_VENT := 5.0
const BONUS_VENT := 30.0
const PEN_DIGIT := 5.0
const PEN_SYMBOL := 10.0
const PEN_CALL := 5.0

var state := S.VENTS
var time_left := START_TIME
var rng := RandomNumberGenerator.new()
var door: DoorData
var log_lines: Array = []

# VENTS — each: {n, pressure (-1 falling / 0 steady / 1 rising), steam (0 low / 1 rising), fault}
var vent_correct := 1
var vents: Array = []
var fault_code := ""
# HACK
var code: Array = []             # [lift-lobby floor sign (CAMERAS), sticky-note floor (RADIO), live breakers (POWER)]
var entered: Array = []
var breakers: Array = []
var marker := 0.0
var marker_dir := 1.0
var green := Vector2(0.38, 0.62)
var holding := false
var hold_t := 0.0
var holds_done := 0
var idle_t := 0.0
var groans := 0
# DOOR
var seq: Array = []
var candidates: Array = []
var placed: Array = []
var radio_lines: Array = []      # what the RADIO screen shows (agent + dash notes)
var stills: Array = []           # camera stills of the door (CAMERAS screen)
var readbacks: Array = []        # {piece, glyph, slot, true_slot}
var rb := 0
var misread := -1
var confirmed := 0

func setup(door_data: DoorData = null, burst_vent := 0, seed_value := -1) -> void:
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	door = door_data
	if door == null:
		door = DoorData.new()
		door.deal(rng)
	vent_correct = burst_vent if burst_vent > 0 else rng.randi_range(1, VENT_COUNT)
	_make_vents()
	_make_hack()
	_make_door()
	say("VAN ONLINE. Agent is pinned in the pump room. Find the burst vent.")

func say(t: String) -> void:
	log_lines.append(t)
	if log_lines.size() > 40:
		log_lines.pop_front()

func objective() -> String:
	match state:
		S.VENTS: return "FIND THE BURST VENT AND SHUT IT  (VENTS + RADIO)"
		S.HACK_CODE: return "HACK THE LIFT: 3-DIGIT CODE  (CAMERAS · RADIO · POWER)"
		S.HACK_HOLD: return "HOLD THE LIFT: 3 CLEAN HOLDS IN THE GREEN  (HACK)"
		S.DOOR_ORDER: return "REBUILD THE 6-SYMBOL ORDER  (RADIO + CAMERA STILLS)"
		S.DOOR_MOSAIC: return "CHECK THE AGENT'S MOSAIC READ-BACKS  (DOOR)"
		S.COMPLETE: return "COMPLETE"
	return "TIME UP"

func _penalty(sec: float, why: String) -> void:
	time_left = maxf(0.0, time_left - sec)
	say("%s  (-0:%02d)" % [why, int(sec)])

# ---------------------------------------------------------------- VENTS
func _make_vents() -> void:
	var faults := ["F-1", "F-2", "F-3", "F-4"]
	fault_code = faults[rng.randi() % faults.size()]
	var others := faults.filter(func(f): return f != fault_code)
	vents.clear()
	for n in range(1, VENT_COUNT + 1):
		var p: int = [1, 0, 1, -1][rng.randi() % 4]
		var st := rng.randi() % 2
		if p == -1 and st == 1:
			st = 0
		vents.append({"n": n, "pressure": p, "steam": st, "fault": others[rng.randi() % others.size()]})
	var c := vent_correct - 1
	vents[c] = {"n": vent_correct, "pressure": -1, "steam": 1, "fault": fault_code}
	# decoys: same fault code (pressure rising), pressure falling (steam low), steam rising (pressure steady)
	var pool := range(VENT_COUNT).filter(func(i): return i != c)
	_shuffle(pool)
	vents[pool[0]]["fault"] = fault_code
	vents[pool[0]]["pressure"] = 1
	vents[pool[0]]["steam"] = 1
	vents[pool[1]]["pressure"] = -1
	vents[pool[1]]["steam"] = 0
	vents[pool[2]]["pressure"] = 0
	vents[pool[2]]["steam"] = 1
	radio_lines.append("AGENT: \"Panel by the door's flashing a fault — %s. Water's coming in FAST.\"" % fault_code)

func shut_vent(n: int) -> bool:
	if state != S.VENTS:
		return false
	if n == vent_correct:
		time_left += BONUS_VENT
		say("VENT %d SHUT. Pressure dropping — water stopping. (+0:30)" % n)
		state = S.HACK_CODE
		return true
	_penalty(PEN_VENT, "VENT %d shut — wrong vent, water still rising" % n)
	return false

# ---------------------------------------------------------------- HACK
func _make_hack() -> void:
	code = [rng.randi_range(1, 9), rng.randi_range(1, 9), rng.randi_range(2, 7)]
	var live := range(BREAKERS)
	_shuffle(live)
	live = live.slice(0, code[2])
	breakers.clear()
	for i in BREAKERS:
		breakers.append(i in live)
	radio_lines.append("DASH NOTE (sticky): \"LIFT HOLD — FLOOR %d. Don't lose this.\"" % code[1])

func press_digit(d: int) -> bool:
	if state != S.HACK_CODE:
		return false
	if d == code[entered.size()]:
		entered.append(d)
		if entered.size() == 3:
			say("CODE %d-%d-%d ACCEPTED. Lift answering — HOLD it." % [code[0], code[1], code[2]])
			state = S.HACK_HOLD
		return true
	entered.clear()
	_penalty(PEN_DIGIT, "Wrong digit — code reset")
	return false

func in_green() -> bool:
	return marker >= green.x and marker <= green.y

func hold_down() -> void:
	if state != S.HACK_HOLD or holding:
		return
	holding = true
	hold_t = 0.0
	idle_t = 0.0

func hold_up() -> void:
	if state != S.HACK_HOLD or not holding:
		return
	holding = false
	idle_t = 0.0
	if hold_t >= HOLD_MIN and in_green():
		holds_done += 1
		say("Clean hold %d/%d." % [holds_done, HOLDS_NEEDED])
		var w := (green.y - green.x) * 0.8           # tighter each time
		var mid := rng.randf_range(0.25 + w / 2.0, 0.75 - w / 2.0)
		green = Vector2(mid - w / 2.0, mid + w / 2.0)
		if holds_done >= HOLDS_NEEDED:
			say("LIFT HELD. Agent's through. Next: the door.")
			state = S.DOOR_ORDER
	else:
		say("Hold slipped — %s." % ("too short" if hold_t < HOLD_MIN else "out of the green"))

func _tick_hold(delta: float) -> void:
	marker += marker_dir * MARKER_SPEED * (HOLD_SLOW if holding else 1.0) * delta
	if marker > 1.0:
		marker = 1.0
		marker_dir = -1.0
	elif marker < 0.0:
		marker = 0.0
		marker_dir = 1.0
	if holding:
		hold_t += delta
		if not in_green() and hold_t > 0.05:
			holding = false
			say("Hold slipped — out of the green.")
	else:
		idle_t += delta
		if idle_t >= IDLE_STALL:
			idle_t = 0.0
			groans += 1
			holds_done = maxi(0, holds_done - 1)
			say("[ELEVATOR GROAN] The lift drops a little — %d/%d holds." % [holds_done, HOLDS_NEEDED])

# ---------------------------------------------------------------- DOOR
func sym_name(id: String) -> String:
	return DoorData.SYMBOLS[id]["name"]

func _make_door() -> void:
	seq = door.partner_view["sequence"].duplicate()
	candidates = seq.duplicate()
	_shuffle(candidates)
	placed = ["", "", "", "", "", ""]
	# 5 of the 6 positions are told; the 5th is the only symbol left (deduction, as in Muse's design)
	stills.append("STILL 1 — first plate to light: %s" % sym_name(seq[0]))
	radio_lines.append("AGENT: \"The %s lit straight after the %s.\"" % [sym_name(seq[1]), sym_name(seq[0])])
	stills.append("STILL 2 — third plate: %s" % sym_name(seq[2]))
	radio_lines.append("AGENT: \"Fourth was the %s.\"" % DoorData.call_text(seq[3]))
	radio_lines.append("AGENT: \"Last one to light was the %s.\"" % sym_name(seq[5]))
	# mosaic read-backs: the agent reads where he puts each piece; one is misread (wrong slot)
	var tray: Array = door.agent_view["tray"]
	var key: Dictionary = door.partner_view["piece_key"]
	misread = rng.randi() % tray.size()
	for i in tray.size():
		var true_slot: int = key[tray[i]]
		var said := true_slot
		if i == misread:
			said = (true_slot + 1 + rng.randi() % 5) % 6
		readbacks.append({"piece": DoorData.PIECE_NAMES[i], "glyph": tray[i], "slot": said, "true_slot": true_slot})

func place_symbol(id: String) -> bool:
	if state != S.DOOR_ORDER:
		return false
	var k := placed.find("")
	if seq[k] == id:
		placed[k] = id
		if placed.find("") == -1:
			say("ORDER LOCKED: the agent presses the plates. Mosaic next.")
			state = S.DOOR_MOSAIC
			say(readback_text())
		return true
	_penalty(PEN_SYMBOL, "Slot %d: %s is wrong — slot stays empty" % [k + 1, sym_name(id)])
	return false

func readback_text() -> String:
	if rb >= readbacks.size():
		return ""
	var r: Dictionary = readbacks[rb]
	return "AGENT: \"Piece %s, the %s — going %s.\"" % [r["piece"], DoorData.GLYPHS[r["glyph"]], DoorData.SLOT_NAMES[r["slot"]]]

## Operator's call on the current read-back: CONFIRM (true) or REFUSE (false).
func answer(confirm: bool) -> bool:
	if state != S.DOOR_MOSAIC:
		return false
	var r: Dictionary = readbacks[rb]
	var right: bool = r["slot"] == r["true_slot"]
	if confirm != right:
		_penalty(PEN_CALL, "Wrong call on piece %s" % r["piece"])
		return false
	if confirm:
		confirmed += 1
		rb += 1
		if confirmed >= readbacks.size():
			say("MOSAIC COMPLETE. White out...  LAST WEEK.")
			state = S.COMPLETE
		else:
			say(readback_text())
	else:
		r["slot"] = r["true_slot"]
		say("REFUSED. AGENT: \"Moving it — %s.\"" % DoorData.SLOT_NAMES[r["slot"]])
	return true

# ---------------------------------------------------------------- clock
func tick(delta: float) -> void:
	if state == S.COMPLETE or state == S.FAILED:
		return
	time_left -= delta
	if time_left <= 0.0:
		time_left = 0.0
		state = S.FAILED
		say("TIME UP. Signal lost.")
		return
	if state == S.HACK_HOLD:
		_tick_hold(delta)

func _shuffle(a: Array) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var t = a[i]
		a[i] = a[j]
		a[j] = t
