extends RefCounted
## Mission 1 data for EVERY beat, kept SPLIT the way the two-player game needs it:
##   agent_view   = what the field agent can see inside (physical things)
##   partner_view = what the van operator sees (data: notes, CCTV)
## Only the host compares the two (right_handle / solved / tripped / check_sync / check_mosaic). Neither player's
## word decides anything. The van client is only ever sent partner_view. `rig` (pump -> gauge wiring) is host only.
##
##   WATER     agent: which of the 9 numbered vents pours, the 6 wall handles, 3 pressure gauges (needles)
##             van:   the tangled pipe map vent -> handle, 3 pump sliders (no needles)
##   ELEVATOR  agent: 8 breaker lamps (ON/off) he flips; the floor sign is decoration
##             van:   bus per breaker (L/P/F) + 2 jumpers, sees only meters(); goal: LIFT all on, PUMP all off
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

const VENT_COUNT := 9
## The 6 valve handles on the wall, left to right: colour + shape (shape keeps it colour-blind safe).
const HANDLES := [["red", "circle"], ["amber", "square"], ["green", "triangle"], ["blue", "circle"],
	["purple", "square"], ["pink", "triangle"]]
const GAUGES := 3
## Breaker panel (elevator code): 8 breakers, tags L(ift) / P(ump) / F(an).
const BREAKERS := 8
const BUS := {"L": "LIFT", "P": "PUMP", "F": "FAN"}

var agent_view := {}
var partner_view := {}
var rig := {}          # host only: per gauge, pump -> needle scale (signed) + where the needle spikes to

static func handle_name(h: int) -> String:
	return "%s %s" % HANDLES[h]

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
## Every vent's pipe runs to one handle (each handle gets 1-2). mid/y1/y2 = the pipe's dealt route ranks
## (which drop column, which upper / lower run) so the van's map is tangled differently every run.
## Practice: one TEST pipe to one of two handles. Gauges: a signed scale and a spike side per gauge.
func _deal_vents(rng: RandomNumberGenerator, burst: int) -> void:
	var to: Array = range(HANDLES.size())
	var extra: Array = range(HANDLES.size())
	_shuffle(extra, rng)
	to.append_array(extra.slice(0, VENT_COUNT - HANDLES.size()))
	_shuffle(to, rng)
	var route := {"to": to}
	for k in ["mid", "y1", "y2"]:
		var r: Array = range(VENT_COUNT)
		_shuffle(r, rng)
		route[k] = r
	var pair: Array = range(HANDLES.size())
	_shuffle(pair, rng)
	route["practice"] = {"handles": pair.slice(0, 2), "to": pair[rng.randi() % 2]}
	var b: int = (burst - 1) if burst > 0 else rng.randi() % VENT_COUNT
	agent_view["vents"] = {"leak": b}
	partner_view["vents"] = route
	rig = {"k": [], "start": []}
	for i in GAUGES:
		rig["k"].append(rng.randf_range(0.9, 1.6) * (1.0 if rng.randi() % 2 else -1.0))
		rig["start"].append(rng.randf_range(0.15, 0.25) if rng.randi() % 2 else rng.randf_range(0.75, 0.85))

## Host/test helper: the pouring vent's number (1-9).
func burst_vent() -> int:
	return agent_view["vents"]["leak"] + 1

## Host rule: the handle that shuts the pouring vent (practice: the TEST pipe's handle).
func right_handle(practice := false) -> int:
	var v: Dictionary = partner_view["vents"]
	return v["practice"]["to"] if practice else v["to"][agent_view["vents"]["leak"]]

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

# ---------------------------------------------------------------- agent-side helpers (agent_view only)
static func lamps_text(av: Dictionary) -> String:
	var a: Array = []
	for i in BREAKERS:
		a.append("%d %s" % [i + 1, "ON" if av["lift"]["lamps"][i] else "off"])
	return "  ".join(a)

func _shuffle(a: Array, rng: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var t = a[i]
		a[i] = a[j]
		a[j] = t
