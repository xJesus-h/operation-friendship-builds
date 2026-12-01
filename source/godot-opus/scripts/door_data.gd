extends RefCounted
## Living-door data, kept SPLIT the way the real two-player game needs it:
##   agent_view   = what the field agent can see (16 plates on the door, face-down mosaic
##                  pieces showing only a coloured glyph, the frame's faint outlines)
##   partner_view = what the van partner sees on CCTV (the Simon Says order, and the
##                  piece key: which glyph is which part of the picture — but NOT where
##                  in the frame that part goes)
## The game rules (check_plate / check_mosaic) compare the two. Neither player's word
## decides anything. For multiplayer, send partner_view to the van client only.

## All 16 symbols are on the door every run (4 x 4). No sun, no cogs.
## name = what the partner calls it; decoy = the lookalike he warns about ("— not X").
const SYMBOLS := {
	"spiral_plain": {"name": "Plain Spiral Eye", "decoy": "spiral_no_notch"},
	"spiral_dots": {"name": "Spiral Eye with two dots", "decoy": "spiral_plain"},
	"spiral_flipped": {"name": "Flipped Spiral Eye", "decoy": "spiral_plain"},
	"spiral_line": {"name": "Spiral Eye with the extra line", "decoy": "spiral_dots"},
	"spiral_no_notch": {"name": "Spiral Eye missing its notch", "decoy": "spiral_plain"},
	"alien_squinty": {"name": "Squinty Moustache", "decoy": "alien_wide"},
	"alien_wide": {"name": "Wide Eyes", "decoy": "alien_squinty"},
	"alien_tent_down": {"name": "Tentacles Down", "decoy": "alien_tent_up"},
	"alien_tent_up": {"name": "Tentacles Up", "decoy": "alien_tent_down"},
	"alien_three": {"name": "Three Eyes", "decoy": "alien_dot"},
	"alien_antenna": {"name": "One Antenna", "decoy": ""},
	"alien_smiley": {"name": "Smiley", "decoy": "alien_frowny"},
	"alien_frowny": {"name": "Frowny", "decoy": "alien_smiley"},
	"alien_dot": {"name": "Dot Forehead", "decoy": "alien_three"},
	"planet": {"name": "Striped Planet", "decoy": ""},
	"ufo": {"name": "UFO Disc", "decoy": ""},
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
## What each cell of the picture shows (cell = frame slot, 3 x 2, left->right, top->bottom).
const CELL_NAMES := ["the striped planet", "the alien's head", "the UFO",
	"the spiral eye", "the alien's mouth", "the blue stones"]
const SLOT_NAMES := ["top left", "top middle", "top right", "bottom left", "bottom middle", "bottom right"]
const PIECE_NAMES := ["A", "B", "C", "D", "E", "F"]

var agent_view := {}
var partner_view := {}

static func call_text(id: String) -> String:
	var s: Dictionary = SYMBOLS[id]
	if s["decoy"] == "":
		return s["name"]
	return "%s — not %s" % [s["name"], SYMBOLS[s["decoy"]]["name"]]

func deal(rng: RandomNumberGenerator) -> void:
	var ids: Array = SYMBOLS.keys()
	var plates: Array = ids.duplicate()
	_shuffle(plates, rng)
	var seq: Array = ids.duplicate()
	_shuffle(seq, rng)
	seq = seq.slice(0, SEQ_LEN)
	# mosaic: 6 of the 10 glyphs, each secretly stuck on one cell of the picture
	var glyphs: Array = GLYPHS.keys()
	_shuffle(glyphs, rng)
	glyphs = glyphs.slice(0, 6)
	var cells: Array = [0, 1, 2, 3, 4, 5]
	_shuffle(cells, rng)
	var key := {}
	for i in 6:
		key[glyphs[i]] = cells[i]
	var tray: Array = glyphs.duplicate()
	_shuffle(tray, rng)
	agent_view = {"plates": plates, "tray": tray}
	partner_view = {"sequence": seq, "piece_key": key}

func check_plate(step: int, plate_idx: int) -> bool:
	return agent_view["plates"][plate_idx] == partner_view["sequence"][step]

## Host-side rule: does the piece the agent holds belong in this slot?
func check_mosaic(piece: int, slot: int) -> bool:
	return partner_view["piece_key"][agent_view["tray"][piece]] == slot

func _shuffle(a: Array, rng: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var t = a[i]
		a[i] = a[j]
		a[j] = t
