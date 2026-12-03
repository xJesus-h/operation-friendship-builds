extends Panel
## Agent's close-up of the living door: the RING LOCK (4 dials x 5 symbols; turn each dial with its
## arrows, pull the lever to sync; 4 syncs), then the broken mosaic: a 4 x 3 frame showing one of 8
## pictures with 10 empty holes, and 10 pieces, each showing a door symbol. Clicking a piece = picking
## it up (solo: reading it out). Only shows agent_view data. Emits what the agent did; game.gd judges.

signal dial_turned(i: int, dir: int)
signal sync_pulled
signal mosaic_place(piece: int, slot: int)
signal mosaic_ask(piece: int)

const Plate := preload("res://scripts/symbol_plate.gd")
const Dial := preload("res://scripts/dial_face.gd")
const DoorData := preload("res://scripts/door_data.gd")
const C := 88.0    # mosaic cell size
const PZ := 64.0   # mosaic piece size
const DZ := 148.0  # dial size

var title: Label
var dial_root: Control
var dials: Array = []
var lights: Array = []
var lever: Button
var mosaic_root: Control
var slot_btns: Array = []
var piece_btns: Array = []
var tray: Array = []
var selected := -1
var zoom: Control       # one dial popped up big
var zoom_dial
var zoom_pick
var zoom_lbl: Label
var zoom_i := -1
var zoom_btns: Array = []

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
	dial_root = Control.new()
	add_child(dial_root)
	var rd: Dictionary = view["rounds"][0]
	for i in DoorData.DIALS:
		var x := 9.0 + i * (DZ + 6)
		var d := Dial.new()
		d.ids = rd["dials"][i]
		d.pos = rd["start"][i]
		d.angle = d.target_angle()
		d.position = Vector2(x, 44)
		d.size = Vector2(DZ, DZ)
		d.mouse_filter = Control.MOUSE_FILTER_STOP
		d.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		d.gui_input.connect(func(ev): if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT: open_zoom(i))
		dial_root.add_child(d)
		dials.append(d)
		for k in 2:
			var b := _btn(dial_root, 56)
			b.text = ["◀", "▶"][k]
			b.position = Vector2(x + 14 + k * 64, 200)
			b.pressed.connect(_on_turn.bind(i, [-1, 1][k]))
	for k in DoorData.SYNCS:
		var l := ColorRect.new()
		l.size = Vector2(22, 22)
		l.position = Vector2(255 + k * 32, 280)
		l.color = Color(0.25, 0.27, 0.28)
		dial_root.add_child(l)
		lights.append(l)
	lever = _btn(dial_root, 60)
	lever.size = Vector2(240, 60)
	lever.position = Vector2(195, 330)
	lever.text = "PULL THE LEVER — SYNC"
	lever.pressed.connect(func(): sync_pulled.emit())
	_build_zoom()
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
		var b := _btn(mosaic_root, PZ)
		@warning_ignore("integer_division")
		b.position = Vector2(380 + (p % 3) * (PZ + 6), (p / 3) * (PZ + 6))
		b.pressed.connect(_on_piece.bind(p))
		_face(b, tray[p], -1, PZ)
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

func _face(b: Button, sym: String, cell: int, sz := C) -> Control:
	var s := Plate.new()
	s.sym_id = sym
	s.cell = cell
	s.size = Vector2(sz, sz)
	s.clip_contents = true
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(s)
	return s

## Pop-up: one dial big, its pick shown large beside it.
func _build_zoom() -> void:
	zoom = Panel.new()
	zoom.size = size
	zoom.visible = false
	zoom.add_theme_stylebox_override("panel", _flat(Color(0.14, 0.13, 0.12), Color(0.2, 0.95, 0.9)))
	add_child(zoom)
	zoom_dial = Dial.new()
	zoom_dial.position = Vector2(14, 34)
	zoom_dial.size = Vector2(390, 390)
	zoom_dial.mouse_filter = Control.MOUSE_FILTER_IGNORE
	zoom.add_child(zoom_dial)
	zoom_lbl = Label.new()
	zoom_lbl.position = Vector2(15, 6)
	zoom.add_child(zoom_lbl)
	for k in 2:
		var b := _btn(zoom, 90)
		b.text = ["◀", "▶"][k]
		b.add_theme_font_size_override("font_size", 40)
		b.position = Vector2(420 + k * 100, 40)
		b.pressed.connect(func(): if zoom_i >= 0: _on_turn(zoom_i, [-1, 1][k]))
		zoom_btns.append(b)
	var t := Label.new()
	t.text = "UNDER THE ARROW:"
	t.position = Vector2(420, 150)
	zoom.add_child(t)
	zoom_pick = Plate.new()
	zoom_pick.position = Vector2(440, 176)
	zoom_pick.size = Vector2(150, 150)
	zoom.add_child(zoom_pick)
	var back := _btn(zoom, 50)
	back.size = Vector2(190, 50)
	back.position = Vector2(420, 370)
	back.text = "◀ ALL DIALS"
	back.pressed.connect(close_zoom)

func open_zoom(i: int) -> void:
	zoom_i = i
	zoom.visible = true
	_sync_zoom(true)

func close_zoom() -> void:
	zoom_i = -1
	zoom.visible = false

func _sync_zoom(snap := false) -> void:
	if zoom_i < 0:
		return
	var d = dials[zoom_i]
	zoom_dial.ids = d.ids
	zoom_dial.pos = d.pos
	if snap:
		zoom_dial.angle = zoom_dial.target_angle()
	zoom_dial.queue_redraw()
	zoom_pick.sym_id = d.ids[d.pos]
	zoom_pick.queue_redraw()
	zoom_lbl.text = "DIAL %d — turn it till the van's symbol is under the arrow" % [zoom_i + 1]

func _on_turn(i: int, dir: int) -> void:
	dial_turned.emit(i, dir)

func _on_piece(p: int) -> void:
	selected = p
	mosaic_ask.emit(p)
	for i in piece_btns.size():
		piece_btns[i].modulate = Color(1, 1, 0.5) if i == p else Color.WHITE

func _on_slot(s: int) -> void:
	if selected >= 0:
		mosaic_place.emit(selected, s)

func show_dials(step: int, pos: Array) -> void:
	visible = true
	dial_root.visible = true
	mosaic_root.visible = false
	set_dials(pos)
	_title(step)

func _title(step: int) -> void:
	title.text = "RING LOCK — sync %d of %d.  Click a dial to zoom in.  TAB: hands on the 3D lock" % [step + 1, DoorData.SYNCS]
	for k in lights.size():
		lights[k].color = Color(0.2, 0.95, 0.9) if k < step else Color(0.25, 0.27, 0.28)

func set_dials(pos: Array) -> void:
	for i in dials.size():
		dials[i].pos = pos[i]
		dials[i].queue_redraw()
	_sync_zoom()

## After a sync: new symbols on every dial, and the dials whirl into their new start positions.
func new_round(rd: Dictionary, step: int, pos: Array) -> void:
	for i in dials.size():
		dials[i].ids = rd["dials"][i]
		dials[i].pos = pos[i]
		dials[i].spin()
	_sync_zoom(true)
	_title(step)

func flash_wrong() -> void:
	for d in dials:
		d.modulate = Color(1, 0.3, 0.3)
		d.create_tween().tween_property(d, "modulate", Color.WHITE, 0.6)

func glow_all() -> void:
	title.text = "ALL FOUR RINGS LOCK. THE DOOR GRINDS OPEN."
	for l in lights:
		l.color = Color(0.2, 0.95, 0.9)
	for d in dials:
		d.modulate = Color(1.6, 1.5, 0.8)

func show_mosaic() -> void:
	close_zoom()
	visible = true
	dial_root.visible = false
	mosaic_root.visible = true
	title.text = "MOSAIC — describe a piece's symbol; the van names its hole."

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
