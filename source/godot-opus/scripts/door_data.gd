extends RefCounted
## Mission 1 data for EVERY beat, kept SPLIT the way the two-player game needs it:
##   agent_view   = what the field agent can see inside (physical things)
##   partner_view = what the van operator sees (data: notes, CCTV)
## Only the host compares the two (check_vent / valve / solved / tripped / check_plate / check_mosaic). Neither player's
## word decides anything. The van client is only ever sent partner_view.
##
##   WATER     agent: which of the 9 pipes is pouring + the serial stencilled on each
##             van:   serials per MAIN + each main's bleed tap; selects the valve, shuts its main, cranks
##   ELEVATOR  agent: 8 breaker lamps (ON/off) he flips; the floor sign is decoration
##             van:   bus per breaker (L/P/F) + 2 jumpers, sees only meters(); goal: LIFT all on, PUMP all off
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
	var mains: Array = []
	var bleed: Array = []
	for m in 3:
		mains.append(serials.slice(m * 3, m * 3 + 3))
		bleed.append(serials[m * 3 + rng.randi() % 3])
	partner_view["vents"] = {"mains": mains, "bleed": bleed}      # one random bleed tap per main

## Vent index i (0-8) hangs off main i/3 (= world duct column).
static func main_of(i: int) -> int:
	@warning_ignore("integer_division")
	return i / 3

## Host rule: is vent n (1-9, the agent's key) the leaking one?
func check_vent(n: int) -> bool:
	return n == burst_vent()

## Host/test helper: the leak vent's number.
func burst_vent() -> int:
	return agent_view["vents"]["leak"] + 1

func leak_serial() -> String:
	return serial_of(burst_vent())

## Host rule: the van selected a serial. 1-9 = the vent in this room with that serial, 0 = no such valve.
func valve(serial: String) -> int:
	return agent_view["vents"]["serials"].find(serial) + 1

# ---------------------------------------------------------------- elevator
func _deal_lift(rng: RandomNumberGenerator) -> void:
	var tags: Array = []
	for i in BREAKERS:
		tags.append(["L", "P", "F"][i % 3])
	_shuffle(tags, rng)
	# tags = 3 L, 3 P, 2 F (i % 3 over 8)
	var idx: Array = range(BREAKERS)
	_shuffle(idx, rng)
	partner_view["lift"] = {"bus": tags, "jumpers": [[idx[0], idx[1]], [idx[2], idx[3]]]}
	agent_view["lift"] = {"floor": rng.randi_range(1, 9), "lamps": []}
	while true:
		var lamps: Array = []
		for i in BREAKERS:
			lamps.append(rng.randf() < 0.5)
		agent_view["lift"]["lamps"] = lamps
		if not tripped() and _min_flips() >= 3:
			break

## Fewest flips that solve the current lamps (flips commute, so each breaker is flipped 0 or 1 times).
func _min_flips() -> int:
	var start: Array = agent_view["lift"]["lamps"].duplicate()
	var best := BREAKERS
	for mask in 1 << BREAKERS:
		var n := 0
		for i in BREAKERS:
			if mask & (1 << i):
				flip(i)
				n += 1
		if solved():
			best = mini(best, n)
		agent_view["lift"]["lamps"] = start.duplicate()
	return best

## Host rule: the agent flips breaker i (0-based); a jumper source drags its partner along.
func flip(i: int) -> void:
	var lamps: Array = agent_view["lift"]["lamps"]
	lamps[i] = not lamps[i]
	for j in partner_view["lift"]["jumpers"]:
		if j[0] == i:
			lamps[j[1]] = not lamps[j[1]]

## All the van ever sees of the panel: per bus [lamps on, total].
func meters() -> Dictionary:
	var m := {"L": [0, 0], "P": [0, 0], "F": [0, 0]}
	for i in BREAKERS:
		var c: Array = m[partner_view["lift"]["bus"][i]]
		c[1] += 1
		if agent_view["lift"]["lamps"][i]:
			c[0] += 1
	return m

func solved() -> bool:
	var m := meters()
	return m["L"][0] == m["L"][1] and m["P"][0] == 0

func tripped() -> bool:
	var m := meters()
	return m["L"][0] * 2 > m["L"][1] and m["P"][0] * 2 > m["P"][1]

# ---------------------------------------------------------------- door + mosaic
func check_plate(step: int, plate_idx: int) -> bool:
	return agent_view["plates"][plate_idx] == partner_view["sequence"][step]

## Host-side rule: does the piece the agent holds belong in this slot?
func check_mosaic(piece: int, slot: int) -> bool:
	return partner_view["piece_key"][agent_view["tray"][piece]] == slot

# ---------------------------------------------------------------- agent-side helpers (agent_view only)
static func lamps_text(av: Dictionary) -> String:
	var a: Array = []
	for i in BREAKERS:
		a.append("%d %s" % [i + 1, "ON" if av["lift"]["lamps"][i] else "off"])
	return "  ".join(a)

# ---------------------------------------------------------------- vent serial by number (1-9)

func serial_of(n: int) -> String:
	return agent_view["vents"]["serials"][n - 1]

func _shuffle(a: Array, rng: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var t = a[i]
		a[i] = a[j]
		a[j] = t
