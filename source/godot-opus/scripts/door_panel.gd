extends Panel
## Agent's close-up of the living door: 16 plates (Simon Says, each plate turned at a random angle),
## then the broken mosaic: a 4 x 3 frame showing one of 8 pictures with 6 empty holes, and 6 face-down
## pieces (agent sees only a coloured glyph). Clicking a piece = picking it up (solo: reading it out).
## Only shows agent_view data. Emits what the agent pressed; game.gd applies the rules.

signal plate_pressed(idx: int)
signal mosaic_place(piece: int, slot: int)
signal mosaic_ask(piece: int)

const Plate := preload("res://scripts/symbol_plate.gd")
const DoorData := preload("res://scripts/door_data.gd")
const C := 88.0    # mosaic cell / piece size
const PC := 90.0   # door plate size (4 x 4)

var title: Label
var grid: GridContainer
var mosaic_root: Control
var plate_btns: Array = []
var slot_btns: Array = []
var piece_btns: Array = []
var tray: Array = []
var selected := -1

func setup(view: Dictionary) -> void:
	position = Vector2(325, 140)
	size = Vector2(630, 440)
	visible = false
	add_theme_stylebox_override("panel", _flat(Color(0.2, 0.19, 0.17), Color(0.2, 0.95, 0.9)))
	tray = view["tray"]
	title = Label.new()
	title.position = Vector2(15, 6)
	title.size = Vector2(600, 28)
	add_child(title)
	grid = GridContainer.new()
	grid.columns = 4
	grid.position = Vector2(127, 40)
	add_child(grid)
	for i in view["plates"].size():
		var b := _btn(grid, PC)
		b.pressed.connect(_on_plate.bind(i))
		var f = _face(b, view["plates"][i], -1, "", PC)
		f.rot = view["rot"][i]
		plate_btns.append(b)
	mosaic_root = Control.new()
	mosaic_root.position = Vector2(14, 44)
	mosaic_root.visible = false
	add_child(mosaic_root)
	var holes: Array = view["holes"]
	for s in DoorData.SLOTS:
		var b := _btn(mosaic_root)
		@warning_ignore("integer_division")
		b.position = Vector2((s % DoorData.COLS) * (C + 2), (s / DoorData.COLS) * (C + 2))
		b.pressed.connect(_on_slot.bind(s))
		var f = _face(b, "", s)
		f.picture = view["picture"]
		f.hole = s in holes             # empty socket: only the picture around it gives a clue
		b.disabled = not f.hole
		slot_btns.append(b)
	for p in tray.size():
		var b := _btn(mosaic_root)
		@warning_ignore("integer_division")
		b.position = Vector2(380 + (p % 2) * (C + 12), (p / 2) * (C + 12))
		b.pressed.connect(_on_piece.bind(p))
		_face(b, "", -1, tray[p])
		var l := Label.new()
		l.text = DoorData.PIECE_NAMES[p]
		l.position = Vector2(4, 0)
		l.add_theme_color_override("font_color", Color.BLACK)
		b.add_child(l)
		piece_btns.append(b)

func _btn(parent: Node, sz := C) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(sz, sz)
	b.size = Vector2(sz, sz)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", _flat(Color(0.72, 0.77, 0.82), Color.BLACK))
	b.add_theme_stylebox_override("hover", _flat(Color(0.85, 0.9, 0.95), Color.BLACK))
	b.add_theme_stylebox_override("pressed", _flat(Color(0.6, 0.65, 0.7), Color.BLACK))
	b.add_theme_stylebox_override("disabled", _flat(Color(0.78, 0.7, 0.5), Color.BLACK))
	b.add_theme_color_override("font_color", Color.BLACK)
	parent.add_child(b)
	return b

func _flat(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(3)
	return sb

func _face(b: Button, sym: String, cell: int, glyph := "", sz := C) -> Control:
	var s := Plate.new()
	s.sym_id = sym
	s.cell = cell
	s.glyph = glyph
	s.size = Vector2(sz, sz)
	s.clip_contents = true
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(s)
	return s

func _on_plate(i: int) -> void:
	plate_pressed.emit(i)

func _on_piece(p: int) -> void:
	selected = p
	mosaic_ask.emit(p)
	for i in piece_btns.size():
		piece_btns[i].modulate = Color(1, 1, 0.5) if i == p else Color.WHITE

func _on_slot(s: int) -> void:
	if selected >= 0:
		mosaic_place.emit(selected, s)

func show_plates(step: int) -> void:
	visible = true
	grid.visible = true
	mosaic_root.visible = false
	title.text = "THE DOOR — press the plates in the order your partner calls.   Step %d of 6" % (step + 1)

func flash_plate(i: int, ok: bool) -> void:
	var b: Button = plate_btns[i]
	b.modulate = Color(0.4, 1, 0.5) if ok else Color(1, 0.2, 0.2)
	var tw := b.create_tween()
	tw.tween_property(b, "modulate", Color.WHITE, 0.6)

func glow_all() -> void:
	title.text = "THE PLATES GLOW. THE DOOR GRINDS OPEN."
	for b in plate_btns:
		b.modulate = Color(1.6, 1.5, 0.8)

func show_mosaic() -> void:
	visible = true
	grid.visible = false
	mosaic_root.visible = true
	title.text = "MOSAIC — pick up a piece, describe its glyph to the van, put it in the hole they name."

func lock_piece(piece: int, slot: int) -> void:
	piece_btns[piece].visible = false
	slot_btns[slot].disabled = true
	for ch in slot_btns[slot].get_children():
		ch.hole = false             # the picture part shows in full colour
		ch.queue_redraw()
	selected = -1

func reject_piece(piece: int) -> void:
	var b: Button = piece_btns[piece]
	b.modulate = Color(1, 0.2, 0.2)
	var tw := b.create_tween()
	tw.tween_property(b, "modulate", Color.WHITE, 0.6)
	selected = -1
