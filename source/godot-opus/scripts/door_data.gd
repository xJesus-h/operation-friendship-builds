extends RefCounted
## Mission 1 data for EVERY beat, kept SPLIT the way the two-player game needs it:
##   agent_view   = what the field agent can see inside (physical things)
##   partner_view = what the van operator sees (data: telemetry, notes, CCTV)
## Only the host compares the two (check_vent / code / check_plate / check_mosaic). Neither player's
## word decides anything. The van client is only ever sent partner_view.
##
##   WATER     agent: the serial stencilled on each of the 9 vents (by vent number 1-9)
##             van:   pressure/steam telemetry listed ONLY by serial (12 lines: 9 here + 3 in other rooms)
##   ELEVATOR  agent: the floor sign + the breaker panel (tags + ON/OFF)
##             van:   the sticky note (one digit, the digit ORDER and which breaker tag to count)
##   DOOR      agent: the ring lock, 4 dials x 5 of the 20 dealt symbols (pool of 40, 5 families), turning
##             van:   one target symbol per dial for each of the 4 syncs (upright)
##   MOSAIC    agent: the frame (one of 8 pictures, 10 random holes) + 10 pieces, each showing a door symbol
##             van:   the finished picture + which symbol goes in which hole

## 40 door symbols in 5 families (id prefix before the first "_"); 20 are dealt onto the wall.
## name = what the solo bot calls it; decoy = a one-feature neighbour it warns about ("— not X").
const SYMBOLS := {
	"bird_dot_shut_plain": {"name": "bird, dot eye, beak shut, plain crest", "decoy": "bird_slit_shut_plain"},
	"bird_slit_shut_plain": {"name": "bird, slit eye, beak shut, plain crest", "decoy": "bird_dot_shut_plain"},
	"bird_dot_open_plain": {"name": "bird, dot eye, beak open, plain crest", "decoy": "bird_slit_open_plain"},
	"bird_slit_open_plain": {"name": "bird, slit eye, beak open, plain crest", "decoy": "bird_dot_open_plain"},
	"bird_dot_shut_tipped": {"name": "bird, dot eye, beak shut, tipped crest", "decoy": "bird_dot_shut_plain"},
	"bird_slit_open_tipped": {"name": "bird, slit eye, beak open, tipped crest", "decoy": "bird_slit_open_plain"},
	"bird_bare": {"name": "bird, dot eye, beak shut, no crest", "decoy": "bird_dot_shut_plain"},
	"bird_closed": {"name": "bird, eyes closed, beak shut, plain crest", "decoy": "bird_dot_shut_plain"},
	"serpent_dot_fork_rattle": {"name": "serpent, dot eye, forked tongue, rattle tail", "decoy": "serpent_slit_fork_rattle"},
	"serpent_slit_fork_rattle": {"name": "serpent, slit eye, forked tongue, rattle tail", "decoy": "serpent_dot_fork_rattle"},
	"serpent_dot_line_rattle": {"name": "serpent, dot eye, straight tongue, rattle tail", "decoy": "serpent_slit_line_rattle"},
	"serpent_slit_line_rattle": {"name": "serpent, slit eye, straight tongue, rattle tail", "decoy": "serpent_dot_line_rattle"},
	"serpent_dot_fork_tuft": {"name": "serpent, dot eye, forked tongue, feather tail", "decoy": "serpent_dot_fork_rattle"},
	"serpent_slit_line_tuft": {"name": "serpent, slit eye, straight tongue, feather tail", "decoy": "serpent_slit_line_rattle"},
	"serpent_bare": {"name": "serpent, dot eye, forked tongue, rattle tail, no head feathers", "decoy": "serpent_dot_fork_rattle"},
	"serpent_closed": {"name": "serpent, eyes closed, forked tongue, rattle tail", "decoy": "serpent_dot_fork_rattle"},
	"grey_dot_ring_plain": {"name": "grey alien, dot eyes, ring forehead mark", "decoy": "grey_slit_ring_plain"},
	"grey_slit_ring_plain": {"name": "grey alien, slit eyes, ring forehead mark", "decoy": "grey_dot_ring_plain"},
	"grey_dot_dot_plain": {"name": "grey alien, dot eyes, dot forehead mark", "decoy": "grey_slit_dot_plain"},
	"grey_slit_dot_plain": {"name": "grey alien, slit eyes, dot forehead mark", "decoy": "grey_dot_dot_plain"},
	"grey_dot_ring_antennae": {"name": "grey alien, dot eyes, ring forehead mark, antennae", "decoy": "grey_dot_ring_plain"},
	"grey_slit_dot_antennae": {"name": "grey alien, slit eyes, dot forehead mark, antennae", "decoy": "grey_slit_dot_plain"},
	"grey_bare": {"name": "grey alien, dot eyes, no forehead mark", "decoy": "grey_dot_ring_plain"},
	"grey_closed": {"name": "grey alien, eyes closed, ring forehead mark", "decoy": "grey_dot_ring_plain"},
	"capybara_dot_whiskers_bare": {"name": "capybara, dot eye, whiskers", "decoy": "capybara_slit_whiskers_bare"},
	"capybara_slit_whiskers_bare": {"name": "capybara, slit eye, whiskers", "decoy": "capybara_dot_whiskers_bare"},
	"capybara_dot_clean_bare": {"name": "capybara, dot eye, no whiskers", "decoy": "capybara_slit_clean_bare"},
	"capybara_slit_clean_bare": {"name": "capybara, slit eye, no whiskers", "decoy": "capybara_dot_clean_bare"},
	"capybara_dot_whiskers_orange": {"name": "capybara, dot eye, whiskers, orange on head", "decoy": "capybara_dot_whiskers_bare"},
	"capybara_slit_clean_orange": {"name": "capybara, slit eye, no whiskers, orange on head", "decoy": "capybara_slit_clean_bare"},
	"capybara_bare": {"name": "capybara, dot eye, whiskers, no ear", "decoy": "capybara_dot_whiskers_bare"},
	"capybara_closed": {"name": "capybara, eyes closed, whiskers", "decoy": "capybara_dot_whiskers_bare"},
	"alien_dot_fork_up": {"name": "alien totem, dot core, forked crown, arms up", "decoy": "alien_slit_fork_up"},
	"alien_slit_fork_up": {"name": "alien totem, slit core, forked crown, arms up", "decoy": "alien_dot_fork_up"},
	"alien_dot_tee_up": {"name": "alien totem, dot core, tee crown, arms up", "decoy": "alien_slit_tee_up"},
	"alien_slit_tee_up": {"name": "alien totem, slit core, tee crown, arms up", "decoy": "alien_dot_tee_up"},
	"alien_dot_fork_down": {"name": "alien totem, dot core, forked crown, arms down", "decoy": "alien_dot_fork_up"},
	"alien_slit_tee_down": {"name": "alien totem, slit core, tee crown, arms down", "decoy": "alien_slit_tee_up"},
	"alien_bare": {"name": "alien totem, dot core, forked crown, arms up, no side dots", "decoy": "alien_dot_fork_up"},
	"alien_closed": {"name": "alien totem, bar core, forked crown, arms up", "decoy": "alien_dot_fork_up"},
}
const FAMILIES := ["bird", "serpent", "grey", "capybara", "alien"]
const PLATE_COUNT := 20
## THE RING LOCK: 4 dials x 5 wedges hold the 20 dealt symbols. The van sees one target per dial;
## the agent turns each dial until its target sits under the pointer, then pulls the lever (a SYNC).
## After every sync the 20 symbols reshuffle across the dials and the dials spin. 4 syncs open the door.
const DIALS := 4
const WEDGES := 5
const SYNCS := 4

## Mosaic frame: 4 x 3 cells (slot = row * 4 + col). 10 random cells are holes; each piece is a door symbol.
const COLS := 4
const ROWS := 3
const SLOTS := 12
const HOLES := 10
## The 8 mosaic pictures (drawn by symbol_plate.draw_picture). One is picked per run.
const PICTURES := ["The Watcher", "Twin Moons", "The Landing", "Star Serpent", "The Offering",
	"Eye Pyramid", "Comet Rain", "The Council"]
const PIECE_NAMES := ["A", "B", "C", "D", "E", "F", "G", "H", "I", "J"]
const ROW_NAMES := ["top", "middle", "bottom"]
const COL_NAMES := ["1st", "2nd", "3rd", "4th"]

## Vent serials: built from lookalike characters so reading them out is easy to get wrong.
const SER_A := ["O", "Q", "D", "C", "G"]
const SER_B := ["3", "5", "6", "8"]
const SER_C := ["K", "X", "R", "P"]
const LOOK := {"O": "Q", "Q": "O", "D": "O", "C": "G", "G": "C", "3": "8", "8": "3", "5": "6", "6": "5",
	"K": "X", "X": "K", "R": "P", "P": "R"}
const VENT_COUNT := 9
const GHOSTS := 3
## Breaker panel (elevator code): 12 breakers, tags L(ift) / P(ump) / F(an).
const BREAKERS := 12
const BUS := {"L": "LIFT", "P": "PUMP", "F": "FAN"}
const CODE_PARTS := ["floor", "note", "breakers"]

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
	# the 20 symbols: start at 4 per family, 3 random moves; every family 2..6, grey + alien never below 4
	var counts := {}
	for f: String in FAMILIES:
		counts[f] = 4
	var moves := 0
	while moves < 3:
		var src: String = FAMILIES[rng.randi() % FAMILIES.size()]
		var dst: String = FAMILIES[rng.randi() % FAMILIES.size()]
		var low := 4 if src in ["grey", "alien"] else 2
		if src == dst or counts[src] <= low or counts[dst] >= 6:
			continue
		counts[src] -= 1
		counts[dst] += 1
		moves += 1
	var plates: Array = []
	for f: String in FAMILIES:
		var fam: Array = SYMBOLS.keys().filter(func(id: String): return id.get_slice("_", 0) == f)
		_shuffle(fam, rng)
		plates.append_array(fam.slice(0, counts[f]))
	_shuffle(plates, rng)
	# ring lock: per sync, the 20 symbols split across the 4 dials, a start position per dial
	# (never already on target) and one target per dial
	var rounds: Array = []
	var targets: Array = []
	for r in SYNCS:
		var mix: Array = plates.duplicate()
		_shuffle(mix, rng)
		var dials: Array = []
		var start: Array = []
		var tgt: Array = []
		for i in DIALS:
			var d: Array = mix.slice(i * WEDGES, (i + 1) * WEDGES)
			var t := rng.randi() % WEDGES
			dials.append(d)
			tgt.append(d[t])
			start.append((t + 1 + rng.randi() % (WEDGES - 1)) % WEDGES)
		rounds.append({"dials": dials, "start": start})
		targets.append(tgt)
	# mosaic: one of 8 pictures, 10 random holes, 10 of the 20 symbols as the pieces, one per hole
	var picture := rng.randi() % PICTURES.size()
	var cells: Array = range(SLOTS)
	_shuffle(cells, rng)
	var holes: Array = cells.slice(0, HOLES)
	holes.sort()
	var pieces: Array = plates.duplicate()
	_shuffle(pieces, rng)
	pieces = pieces.slice(0, HOLES)
	var key := {}
	for i in HOLES:
		key[pieces[i]] = holes[i]
	var tray: Array = pieces.duplicate()
	_shuffle(tray, rng)
	agent_view = {"plates": plates, "rounds": rounds, "tray": tray, "holes": holes, "picture": picture}
	partner_view = {"targets": targets, "piece_key": key, "picture": picture}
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
	# ghosts: lines in other rooms whose serial is ONE lookalike character away from a serial in here.
	# Ghost 0 is the burst serial's twin and carries the same burst signature.
	var ghosts: Array = []
	var bases: Array = [b]
	var others: Array = range(VENT_COUNT).filter(func(i): return i != b)
	_shuffle(others, rng)
	bases.append_array(others.slice(0, GHOSTS - 1))
	for bi in bases:
		var g := _twin(serials[bi], used, rng)
		used[g] = true
		ghosts.append(g)
	var rows: Array = []
	for i in VENT_COUNT:
		rows.append(_row(serials[i], rng))
	for g in ghosts:
		rows.append(_row(g, rng))
	_signature(rows[b], true, rng)
	_signature(rows[VENT_COUNT], true, rng)                 # the burst twin (other room)
	# decoys: pressure falling only / steam rising only
	var pool: Array = others.slice(GHOSTS - 1)
	_signature(rows[pool[0]], false, rng)
	rows[pool[0]]["p_trend"] = -1
	rows[pool[1]]["s_trend"] = 1
	rows[VENT_COUNT + 1]["s_trend"] = 1
	_shuffle(rows, rng)
	agent_view["vents"] = {"serials": serials}
	partner_view["vents"] = {"rows": rows}

func _row(serial: String, rng: RandomNumberGenerator) -> Dictionary:
	return {"serial": serial, "kpa": rng.randi_range(380, 520), "p_trend": [0, 1, 0][rng.randi() % 3],
		"steam": rng.randi_range(4, 30), "s_trend": [0, -1, 0][rng.randi() % 3]}

func _signature(r: Dictionary, burst: bool, rng: RandomNumberGenerator) -> void:
	r["p_trend"] = -1 if burst else 1
	r["s_trend"] = 1 if burst else 0
	r["kpa"] = rng.randi_range(150, 260) if burst else r["kpa"]
	r["steam"] = rng.randi_range(55, 90) if burst else r["steam"]

## One character swapped for its lookalike, not already used.
func _twin(s: String, used: Dictionary, rng: RandomNumberGenerator) -> String:
	var spots: Array = [0, 1, 3]
	_shuffle(spots, rng)
	for k in spots:
		var t := s
		t[k] = LOOK[s[k]]
		if not used.has(t):
			return t
	var u := s                  # all three twins taken: change two characters
	u[0] = LOOK[s[0]]
	u[3] = LOOK[s[3]]
	return u

static func is_burst(r: Dictionary) -> bool:
	return r["p_trend"] == -1 and r["s_trend"] == 1

## Host rule: is vent n (1-9, the agent's key) the burst one?
func check_vent(n: int) -> bool:
	if n < 1 or n > VENT_COUNT:
		return false
	var serial: String = agent_view["vents"]["serials"][n - 1]
	for r in partner_view["vents"]["rows"]:
		if r["serial"] == serial:
			return is_burst(r)
	return false

## Host/test helper: the burst vent's number.
func burst_vent() -> int:
	for n in range(1, VENT_COUNT + 1):
		if check_vent(n):
			return n
	return 0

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
	var order: Array = CODE_PARTS.duplicate()
	_shuffle(order, rng)
	agent_view["lift"] = {"floor": rng.randi_range(1, 9), "breakers": brk}
	partner_view["lift"] = {"note": rng.randi_range(1, 9), "order": order, "count": count_tag}

func breaker_count() -> int:
	var tag: String = partner_view["lift"]["count"]
	return agent_view["lift"]["breakers"].filter(func(x): return x["tag"] == tag and x["on"]).size()

## Host rule: the 3-digit lift code (needs both views).
func code() -> Array:
	var c: Array = []
	for part in partner_view["lift"]["order"]:
		match part:
			"floor": c.append(agent_view["lift"]["floor"])
			"note": c.append(partner_view["lift"]["note"])
			"breakers": c.append(breaker_count())
	return c

# ---------------------------------------------------------------- door + mosaic
## Host rule: in sync round r, is every dial turned so its target sits under the pointer?
func check_sync(r: int, pos: Array) -> bool:
	for i in DIALS:
		if agent_view["rounds"][r]["dials"][i][pos[i]] != partner_view["targets"][r][i]:
			return false
	return true

## Host/test helper: the wedge each dial must point at in round r.
func solution(r: int) -> Array:
	var out: Array = []
	for i in DIALS:
		out.append(agent_view["rounds"][r]["dials"][i].find(partner_view["targets"][r][i]))
	return out

## Which dials are wrong (host only; the agent hears only how many).
func wrong_dials(r: int, pos: Array) -> int:
	var n := 0
	for i in DIALS:
		if agent_view["rounds"][r]["dials"][i][pos[i]] != partner_view["targets"][r][i]:
			n += 1
	return n

## Host-side rule: does the piece the agent holds belong in this slot?
func check_mosaic(piece: int, slot: int) -> bool:
	return partner_view["piece_key"][agent_view["tray"][piece]] == slot

# ---------------------------------------------------------------- van-side helpers (partner_view only)
## The serials whose telemetry shows the burst signature (one is in the agent's room, one is not).
static func burst_serials(pv: Dictionary) -> Array:
	var out: Array = []
	for r in pv["vents"]["rows"]:
		if is_burst(r):
			out.append(r["serial"])
	return out

## The sticky note on the van's dash: digit order, the van's own digit, which breakers to count.
static func note_text(pv: Dictionary) -> String:
	var l: Dictionary = pv["lift"]
	var parts: Array = []
	for p in l["order"]:
		match p:
			"floor": parts.append("FLOOR SIGN")
			"note": parts.append(str(l["note"]))
			"breakers": parts.append("HOW MANY %s BREAKERS ARE ON" % BUS[l["count"]])
	return "LIFT OVERRIDE:  " + "  ·  ".join(parts)

## The code as the van works it out once the agent has read out the floor sign and the breakers.
## breakers = [{num, tag, on}, ...] as the agent sees them.
static func code_from(pv: Dictionary, floor_n: int, breakers: Array) -> Array:
	var l: Dictionary = pv["lift"]
	var n := 0
	for b in breakers:
		if b["tag"] == l["count"] and b["on"]:
			n += 1
	var c: Array = []
	for p in l["order"]:
		c.append({"floor": floor_n, "note": l["note"], "breakers": n}[p])
	return c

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
