extends RefCounted
## Mission 1 data for EVERY beat, kept SPLIT the way the two-player game needs it:
##   agent_view   = what the field agent can see inside (physical things)
##   partner_view = what the van operator sees (data: notes, CCTV)
## Only the host compares the two (check_vent / code / check_plate / check_mosaic). Neither player's
## word decides anything. The van client is only ever sent partner_view.
##
##   WATER     agent: which of the 9 pipes is pouring + the serial stencilled on each
##             van:   a keypad; types the serial the agent reads out (host: valve(serial))
##   ELEVATOR  agent: the floor sign + the breaker panel (tags + ON/OFF)
##             van:   the sticky note (which breaker tag to count); code = [floor, count]
##   DOOR      agent: 16 plates (one glyph, one-feature lookalikes), shuffled + each one rotated
##             van:   the 6-symbol order on the door CCTV (upright)
##   MOSAIC    agent: the frame (one of 8 pictures, 6 random holes) + 6 face-down pieces (glyph backs)
##             van:   the finished picture + which glyph goes in which hole

## 16 door symbols = one glyph with 4 two-way features: g_<core>_<crown>_<root>_<arms>.
## name = what the solo bot calls it; decoy = a one-feature neighbour it warns about ("— not X").
## Decoy flips: claw+up -> core, claw+down -> crown, flat+up -> root, flat+down -> arms.
const SYMBOLS := {
	"g_dot_fork_claw_up": {"name": "dot core, fork top, claw base, arms up", "decoy": "g_slit_fork_claw_up"},
	"g_dot_fork_claw_down": {"name": "dot core, fork top, claw base, arms down", "decoy": "g_dot_tee_claw_down"},
	"g_dot_fork_flat_up": {"name": "dot core, fork top, flat base, arms up", "decoy": "g_dot_fork_claw_up"},
	"g_dot_fork_flat_down": {"name": "dot core, fork top, flat base, arms down", "decoy": "g_dot_fork_flat_up"},
	"g_dot_tee_claw_up": {"name": "dot core, tee top, claw base, arms up", "decoy": "g_slit_tee_claw_up"},
	"g_dot_tee_claw_down": {"name": "dot core, tee top, claw base, arms down", "decoy": "g_dot_fork_claw_down"},
	"g_dot_tee_flat_up": {"name": "dot core, tee top, flat base, arms up", "decoy": "g_dot_tee_claw_up"},
	"g_dot_tee_flat_down": {"name": "dot core, tee top, flat base, arms down", "decoy": "g_dot_tee_flat_up"},
	"g_slit_fork_claw_up": {"name": "slit core, fork top, claw base, arms up", "decoy": "g_dot_fork_claw_up"},
	"g_slit_fork_claw_down": {"name": "slit core, fork top, claw base, arms down", "decoy": "g_slit_tee_claw_down"},
	"g_slit_fork_flat_up": {"name": "slit core, fork top, flat base, arms up", "decoy": "g_slit_fork_claw_up"},
	"g_slit_fork_flat_down": {"name": "slit core, fork top, flat base, arms down", "decoy": "g_slit_fork_flat_up"},
	"g_slit_tee_claw_up": {"name": "slit core, tee top, claw base, arms up", "decoy": "g_dot_tee_claw_up"},
	"g_slit_tee_claw_down": {"name": "slit core, tee top, claw base, arms down", "decoy": "g_slit_fork_claw_down"},
	"g_slit_tee_flat_up": {"name": "slit core, tee top, flat base, arms up", "decoy": "g_slit_tee_claw_up"},
	"g_slit_tee_flat_down": {"name": "slit core, tee top, flat base, arms down", "decoy": "g_slit_tee_flat_up"},
}
const PLATE_COUNT := 16
const SEQ_LEN := 6

## Mosaic piece backs. Pairs share a colour so the agent has to describe the SHAPE.
const GLYPHS := {
	"tri_red": "red triangle", "dia_red": "red diamond",
	"circle_blue": "blue circle", "ring_blue": "blue ring",
	"square_green": "green square", "cross_green": "green cross",
	"star_yellow": "yellow star", "arrow_yellow": "yellow arrow",
	"wave_purple": "purple wave", "zig_purple": "purple zigzag",
}
## Mosaic frame: 4 x 3 cells (slot = row * 4 + col). 6 random cells are holes each run.
const COLS := 4
const ROWS := 3
const SLOTS := 12
const HOLES := 6
## The 8 mosaic pictures (drawn by symbol_plate.draw_picture). One is picked per run.
const PICTURES := ["The Watcher", "Twin Moons", "The Landing", "Star Serpent", "The Offering",
	"Eye Pyramid", "Comet Rain", "The Council"]
const PIECE_NAMES := ["A", "B", "C", "D", "E", "F"]
const ROW_NAMES := ["top", "middle", "bottom"]
const COL_NAMES := ["1st", "2nd", "3rd", "4th"]

## Vent serials: built from lookalike characters so reading them out is easy to get wrong.
const SER_A := ["O", "Q", "D", "C", "G"]
const SER_B := ["3", "5", "6", "8"]
const SER_C := ["K", "X", "R", "P"]
const LOOK := {"O": "Q", "Q": "O", "D": "O", "C": "G", "G": "C", "3": "8", "8": "3", "5": "6", "6": "5",
	"K": "X", "X": "K", "R": "P", "P": "R"}
const VENT_COUNT := 9
## Breaker panel (elevator code): 8 breakers, tags L(ift) / P(ump) / F(an).
const BREAKERS := 8
const BUS := {"L": "LIFT", "P": "PUMP", "F": "FAN"}
const CODE_LEN := 2

var agent_view := {}
var partner_view := {}

static func call_text(id: String) -> String:
	var s: Dictionary = SYMBOLS[id]
	if s["decoy"] == "":
		return s["name"]
	return "%s — not %s" % [s["name"], SYMBOLS[s["decoy"]]["name"]]

static func slot_text(slot: int) -> String:
	@warning_ignore("integer_division")
	return "%s row, %s from the left" % [ROW_NAMES[slot / COLS], COL_NAMES[slot % COLS]]

## burst > 0 forces the burst vent number (tests); otherwise random.
func deal(rng: RandomNumberGenerator, burst := 0) -> void:
	var ids: Array = SYMBOLS.keys()
	var plates: Array = ids.duplicate()
	_shuffle(plates, rng)
	var rot: Array = []
	for i in PLATE_COUNT:
		rot.append(rng.randf_range(0.0, TAU))      # every plate sits at a random angle
	var seq: Array = ids.duplicate()
	_shuffle(seq, rng)
	seq = seq.slice(0, SEQ_LEN)
	# mosaic: one of 8 pictures, 6 random holes, 6 of the 10 glyphs, one per hole
	var picture := rng.randi() % PICTURES.size()
	var cells: Array = range(SLOTS)
	_shuffle(cells, rng)
	var holes: Array = cells.slice(0, HOLES)
	holes.sort()
	var glyphs: Array = GLYPHS.keys()
	_shuffle(glyphs, rng)
	glyphs = glyphs.slice(0, HOLES)
	var key := {}
	for i in HOLES:
		key[glyphs[i]] = holes[i]
	var tray: Array = glyphs.duplicate()
	_shuffle(tray, rng)
	agent_view = {"plates": plates, "rot": rot, "tray": tray, "holes": holes, "picture": picture}
	partner_view = {"sequence": seq, "piece_key": key, "picture": picture}
	_deal_vents(rng, burst)
	_deal_lift(rng)

# ---------------------------------------------------------------- water
func _deal_vents(rng: RandomNumberGenerator, burst: int) -> void:
	var used := {}
	var serials: Array = []
	while serials.size() < VENT_COUNT:
		var s := "%s%s-%s" % [SER_A[rng.randi() % SER_A.size()], SER_B[rng.randi() % SER_B.size()], SER_C[rng.randi() % SER_C.size()]]
		if not used.has(s):
			used[s] = true
			serials.append(s)
	var b: int = (burst - 1) if burst > 0 else rng.randi() % VENT_COUNT
	agent_view["vents"] = {"serials": serials, "leak": b}
	partner_view["vents"] = {"chars": [SER_A, SER_B, SER_C]}      # keypad only, nothing secret

## Host rule: is vent n (1-9, the agent's key) the leaking one?
func check_vent(n: int) -> bool:
	return n == burst_vent()

## Host/test helper: the leak vent's number.
func burst_vent() -> int:
	return agent_view["vents"]["leak"] + 1

func leak_serial() -> String:
	return serial_of(burst_vent())

## Host rule: the van typed a serial. 1-9 = the vent in this room with that serial, 0 = no such valve.
func valve(serial: String) -> int:
	return agent_view["vents"]["serials"].find(serial) + 1

# ---------------------------------------------------------------- elevator
func _deal_lift(rng: RandomNumberGenerator) -> void:
	var tags: Array = []
	for i in BREAKERS:
		tags.append(["L", "P", "F"][i % 3])
	_shuffle(tags, rng)
	var count_tag: String = ["L", "P", "F"][rng.randi() % 3]
	var brk: Array = []
	for i in BREAKERS:
		brk.append({"num": i + 1, "tag": tags[i], "on": rng.randf() < 0.5})
	# at least one counted breaker ON, and at least one counted breaker OFF (so the count matters)
	var mine: Array = brk.filter(func(x): return x["tag"] == count_tag)
	mine[0]["on"] = true
	mine[1]["on"] = false
	agent_view["lift"] = {"floor": rng.randi_range(1, 9), "breakers": brk}
	partner_view["lift"] = {"count": count_tag}

func breaker_count() -> int:
	var tag: String = partner_view["lift"]["count"]
	return agent_view["lift"]["breakers"].filter(func(x): return x["tag"] == tag and x["on"]).size()

## Host rule: the 2-digit lift code (needs both views): floor sign, then the counted breakers.
func code() -> Array:
	return [agent_view["lift"]["floor"], breaker_count()]

# ---------------------------------------------------------------- door + mosaic
func check_plate(step: int, plate_idx: int) -> bool:
	return agent_view["plates"][plate_idx] == partner_view["sequence"][step]

## Host-side rule: does the piece the agent holds belong in this slot?
func check_mosaic(piece: int, slot: int) -> bool:
	return partner_view["piece_key"][agent_view["tray"][piece]] == slot

# ---------------------------------------------------------------- van-side helpers (partner_view only)
## The sticky note on the van's dash: which breakers to count (the digit order is fixed).
static func note_text(pv: Dictionary) -> String:
	return "LIFT OVERRIDE:  FLOOR SIGN  ·  HOW MANY %s BREAKERS ARE ON" % BUS[pv["lift"]["count"]]

## The code as the van works it out once the agent has read out the floor sign and the breakers.
## breakers = [{num, tag, on}, ...] as the agent sees them.
static func code_from(pv: Dictionary, floor_n: int, breakers: Array) -> Array:
	var l: Dictionary = pv["lift"]
	var n := 0
	for b in breakers:
		if b["tag"] == l["count"] and b["on"]:
			n += 1
	return [floor_n, n]

# ---------------------------------------------------------------- agent-side helpers (agent_view only)
static func breaker_text(av: Dictionary) -> String:
	var a: Array = []
	for b in av["lift"]["breakers"]:
		a.append("%d%s %s" % [b["num"], b["tag"], "ON" if b["on"] else "off"])
	return "  ".join(a)

func serial_of(n: int) -> String:
	return agent_view["vents"]["serials"][n - 1]

func _shuffle(a: Array, rng: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var t = a[i]
		a[i] = a[j]
		a[j] = t
