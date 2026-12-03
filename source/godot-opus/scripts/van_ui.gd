extends Control
## VAN operator's computer (V6, thin client): menu bar (CAMERAS / VENTS / HACK / DOOR / MOSAIC / RADIO),
## one screen at a time, the SHARED timer (host's clock), objective, event log from the host.
## Shows ONLY partner_view + the host snapshot. Every button is a request to the host.
## Mouse driven (drag the CRANK wheel round in circles on VENTS); Space = HOLD the lift brake (HACK), P = ping, R = restart when it's over.
## Look: cel-style flat panels, black borders, teal metal + rusty orange + khaki to match the soldier/room.

const VanGame := preload("res://scripts/van_game.gd")
const World := preload("res://scripts/world.gd")
const DoorData := preload("res://scripts/door_data.gd")
const Plate := preload("res://scripts/symbol_plate.gd")
const Game := preload("res://scripts/game.gd")
const SCREENS := ["CAMERAS", "VENTS", "HACK", "DOOR", "MOSAIC", "RADIO"]
const C_BG := Color(0.05, 0.065, 0.07)
const C_PANEL := Color(0.11, 0.16, 0.17)
const C_TEAL := Color(0.25, 0.47, 0.5)
const C_ORANGE := Color(0.9, 0.5, 0.18)
const C_KHAKI := Color(0.72, 0.68, 0.52)
const C_GREEN := Color(0.35, 0.78, 0.4)
const C_RED := Color(0.85, 0.25, 0.18)

var vg: VanGame
var boot: Node
var screen := "VENTS"
var menu := {}
var pages := {}
var timer_lbl: Label
var obj_lbl: Label
var log_lbl: Label
var ping_lbl: Label
var cam_views: Array = []
var cam_t := 0.0
var cam_live := true
# per-screen widgets
var vent_steps: Label
var valve_btns := {}             # serial -> valve button on the manifold
var main_btns: Array = []        # MAIN A/B/C shut-off levers (hit areas over the drawing)
var pipes: Pipes                 # the drawn manifold
var link_lbl: Label
var tracer: Tracer               # patch-in trace game, shown until the picked valve's motor is patched in
var crank_wheel: Wheel
var test_btn: Button
var vent_status: Label
var hack_steps: Label
var meter_lbl: Label
var wiring: Wiring
var hold_bar: ColorRect
var hold_green: ColorRect
var hold_marker: ColorRect
var hold_lbl: Label
var hold_btn: Button
var door_syms: Array = []        # the 6 symbols in order (CCTV)
var plate_calls := {}            # symbol id -> CALL button (solo only)
var door_lbl: Label
var cells: Array = []            # 12 mosaic cells (Plate)
var cell_btns := {}              # slot -> the hole cell's CALL button (solo only)
var mosaic_lbl: Label
var radio_lbl: Label
var ping_btn: Button
var end_lbl: Label
var seen_ping := 0
var ping_t := 0.0

func setup(game: VanGame, owner_boot: Node, with_cameras := true) -> void:
	vg = game
	boot = owner_boot
	cam_live = with_cameras
	seen_ping = vg.snap.get("agent_ping", 0)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	show_screen("VENTS")
	refresh()

# ---------------------------------------------------------------- styling helpers
func _box(col: Color, border := 3, bcol := Color.BLACK) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = col
	s.border_color = bcol
	s.set_border_width_all(border)
	s.set_content_margin_all(8)
	return s

func _lbl(t: String, size := 18, col := C_KHAKI) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if t.length() > 50:      # only long text wraps; short labels in rows/grids must not
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l

func _btn(t: String, cb: Callable, size := 18) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func(): Audio.play("key_beep" if t.length() == 1 and t.is_valid_int() else "ui_click", -6.0, "UI", 0.0))
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", Color(0.92, 0.9, 0.82))
	b.add_theme_color_override("font_hover_color", C_ORANGE)
	b.add_theme_stylebox_override("normal", _box(C_TEAL.darkened(0.35)))
	b.add_theme_stylebox_override("hover", _box(C_TEAL.darkened(0.15)))
	b.add_theme_stylebox_override("pressed", _box(C_ORANGE.darkened(0.3)))
	b.add_theme_stylebox_override("disabled", _box(Color(0.15, 0.15, 0.15)))
	b.pressed.connect(cb)
	return b

## The "what do I do now" line at the top of a page.
func _now_lbl() -> Label:
	var l := _lbl("", 21, Color.WHITE)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l

## An invisible click area over a drawn part (pipe, lever, breaker); it only shows an ink outline on hover.
func _hit(r: Rect2, cb: Callable) -> Button:
	var b := Button.new()
	b.position = r.position
	b.size = r.size
	b.focus_mode = Control.FOCUS_NONE
	b.flat = true
	var e := StyleBoxEmpty.new()
	var h := StyleBoxFlat.new()
	h.bg_color = Color(1, 1, 1, 0.07)
	h.border_color = C_ORANGE
	h.set_border_width_all(3)
	h.set_corner_radius_all(8)
	for st in ["normal", "pressed", "disabled", "hover_pressed"]:
		b.add_theme_stylebox_override(st, e)
	b.add_theme_stylebox_override("hover", h)
	b.pressed.connect(func(): Audio.play("ui_click", -6.0, "UI", 0.0))
	b.pressed.connect(cb)
	return b

func _panel() -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box(C_PANEL, 4))
	return p

func _plate(sz: float) -> Control:
	var p = Plate.new()
	p.custom_minimum_size = Vector2(sz, sz)
	p.size = Vector2(sz, sz)
	p.clip_contents = true
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p

# ---------------------------------------------------------------- layout
func _build() -> void:
	var bg := ColorRect.new()
	bg.color = C_BG
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 12
	root.offset_top = 10
	root.offset_right = -12
	root.offset_bottom = -10
	root.add_theme_constant_override("separation", 8)
	add_child(root)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	root.add_child(bar)
	bar.add_child(_lbl("VAN OPS", 22, C_ORANGE))
	for s in SCREENS:
		var b := _btn(s, show_screen.bind(s))
		menu[s] = b
		bar.add_child(b)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(sp)
	ping_lbl = _lbl("", 20, C_RED)
	bar.add_child(ping_lbl)
	timer_lbl = _lbl("5:00", 30, Color.WHITE)
	bar.add_child(timer_lbl)
	obj_lbl = _lbl("", 18, C_ORANGE)
	root.add_child(obj_lbl)
	var area := _panel()
	area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(area)
	var stack := Control.new()
	area.add_child(stack)
	for s in SCREENS:
		var page := VBoxContainer.new()
		page.set_anchors_preset(Control.PRESET_FULL_RECT)
		page.add_theme_constant_override("separation", 8)
		stack.add_child(page)
		pages[s] = page
	_build_cameras(pages["CAMERAS"])
	_build_vents(pages["VENTS"])
	_build_hack(pages["HACK"])
	_build_door(pages["DOOR"])
	_build_mosaic(pages["MOSAIC"])
	_build_radio(pages["RADIO"])
	var lp := _panel()
	lp.custom_minimum_size = Vector2(0, 92)
	lp.clip_contents = true
	root.add_child(lp)
	log_lbl = _lbl("", 16, Color(0.8, 0.85, 0.8))
	log_lbl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	log_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lp.add_child(log_lbl)
	end_lbl = _lbl("", 64, Color.BLACK)
	end_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	end_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	end_lbl.visible = false
	var white := StyleBoxFlat.new()
	white.bg_color = Color(1, 1, 1, 0.92)
	end_lbl.add_theme_stylebox_override("normal", white)
	add_child(end_lbl)

func show_screen(s: String) -> void:
	if screen != s and screen != "":
		Audio.play("radio_crackle" if s == "RADIO" else "ui_click", -10.0, "UI", 0.0)
	screen = s
	for k in pages:
		pages[k].visible = k == s
		(menu[k] as Button).add_theme_color_override("font_color", C_ORANGE if k == s else Color(0.92, 0.9, 0.82))

## CAMERAS: LIVE feeds from the real cameras in the agent's world (streamed by the host, see cctv.gd).
const CAM_NAMES := ["CAM 1 · PUMP ROOM", "CAM 2 · CORRIDOR", "CAM 3 · LIFT LOBBY", "CAM 4 · THE DOOR"]
var cam_tex: Array = []          # ImageTexture per camera
var cam_age: Array = [99.0, 99.0, 99.0, 99.0]
var cam_status: Array = []       # "● LIVE" / "NO SIGNAL" labels
var cam_frames := 0

func _build_cameras(page: VBoxContainer) -> void:
	page.add_child(_lbl("Live cameras on the agent. They're blurry on purpose: you can see where he is, but he has to read the small print to you.", 15, C_TEAL.lightened(0.4)))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	page.add_child(grid)
	for i in CAM_NAMES.size():
		var box := Control.new()
		box.custom_minimum_size = Vector2(470, 200)
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.size_flags_vertical = Control.SIZE_EXPAND_FILL
		box.clip_contents = true
		grid.add_child(box)
		var bg := ColorRect.new()
		bg.color = Color(0.02, 0.03, 0.03)
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		box.add_child(bg)
		var tr := TextureRect.new()
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		var it := ImageTexture.new()
		tr.texture = it
		box.add_child(tr)
		cam_tex.append(it)
		cam_views.append(tr)
		var tag := _lbl(CAM_NAMES[i], 15, Color.WHITE)
		tag.position = Vector2(8, 4)
		box.add_child(tag)
		var st := _lbl("NO SIGNAL", 15, C_RED)
		st.position = Vector2(8, 24)
		box.add_child(st)
		cam_status.append(st)

## A live frame arrived (network or solo in-process).
func show_frame(i: int, jpg: PackedByteArray) -> void:
	if i < 0 or i >= cam_tex.size():
		return
	var img := Image.new()
	if img.load_jpg_from_buffer(jpg) != OK:
		return
	var it: ImageTexture = cam_tex[i]
	if it.get_size() == Vector2(img.get_size()):
		it.update(img)
	else:
		it.set_image(img)
	cam_age[i] = 0.0
	cam_frames += 1

func _tick_cams(delta: float) -> void:
	for i in cam_status.size():
		cam_age[i] += delta
		var live: bool = cam_age[i] < 2.0
		var lb: Label = cam_status[i]
		lb.text = ("● REC  LIVE" if fmod(Time.get_ticks_msec() / 1000.0, 1.0) < 0.6 else "   REC  LIVE") if live else "NO SIGNAL"
		if i == 0 and live and vg.st() == "VENTS":
			lb.text = "JAMMED — ask him what's pouring"
		lb.add_theme_color_override("font_color", C_RED if not live else Color(1, 0.3, 0.25))

## VENTS: a drawn pipe schematic laid out like the room (3 mains x 3 pipes, codes only, no water), main shut-offs,
## bleed taps, gauges. Beside it the REMOTE VALVE MOTOR: trace a line into the picked valve's motor, then crank.
func _build_vents(page: VBoxContainer) -> void:
	vent_steps = _now_lbl()
	page.add_child(vent_steps)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	page.add_child(row)
	var v: Dictionary = vg.view["vents"]
	pipes = Pipes.new()
	pipes.mains = v["mains"]
	pipes.bleed = v["bleed"]
	pipes.custom_minimum_size = Pipes.SIZE
	row.add_child(pipes)
	for m in 3:
		var mb := _hit(Pipes.lever_rect(m), vg.main.bind(m))
		mb.tooltip_text = "Main %s: shut off / turn on" % "ABC"[m]
		pipes.add_child(mb)
		main_btns.append(mb)
		for k in 3:
			var s: String = v["mains"][m][k]
			var b := _hit(Pipes.pipe_rect(m, k), vg.select.bind(s))
			b.toggle_mode = true
			b.tooltip_text = "Pick valve %s" % s
			pipes.add_child(b)
			valve_btns[s] = b
			if vg.solo and s == v["bleed"][m]:
				var bb := _hit(Pipes.tap_rect(m, k), func(): vg.request("call", {"kind": "bleed", "value": s}))
				bb.tooltip_text = "Tell him to bleed this tap"
				pipes.add_child(bb)
	pipes.solo = vg.solo
	# the remote valve motor: hacked control line -> trace game -> crank
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 4)
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(side)
	side.add_child(_lbl("Remote valve motor", 20, C_ORANGE))
	link_lbl = _lbl("", 15, C_KHAKI)
	side.add_child(link_lbl)
	var slot := Control.new()
	slot.custom_minimum_size = Vector2(340, 258)
	side.add_child(slot)
	tracer = Tracer.new()
	tracer.size = Vector2(340, 258)
	tracer.on_done = func(): vg.patch(tracer.target)
	tracer.on_cut = func(): vg.patch_cut()
	slot.add_child(tracer)
	crank_wheel = Wheel.new()
	crank_wheel.size = Vector2(340, 258)
	crank_wheel.on_turn = vg.crank
	slot.add_child(crank_wheel)
	test_btn = _btn("TEST", vg.select.bind(Game.TEST_VALVE), 20)
	test_btn.toggle_mode = true
	test_btn.position = Vector2(0, 0)
	test_btn.size = Vector2(86, 40)
	slot.add_child(test_btn)
	vent_status = _lbl("", 16, C_ORANGE)
	vent_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vent_status.custom_minimum_size = Vector2(330, 0)
	side.add_child(vent_status)
	page.add_child(_lbl("Shut a pipe's main before you crank it.  A gauge in the red bursts a pipe (−0:05).  The wrong valve floods a good pipe.", 15, C_KHAKI.darkened(0.15)))

## HACK: the breaker wiring drawn as a diagram (8 breakers -> Lift / Pump / Fan buses, jumpers), then the lift brake.
func _build_hack(page: VBoxContainer) -> void:
	hack_steps = _now_lbl()
	page.add_child(hack_steps)
	wiring = Wiring.new()
	wiring.bus = vg.view["lift"]["bus"]
	wiring.jumpers = vg.view["lift"]["jumpers"]
	wiring.custom_minimum_size = Wiring.SIZE
	page.add_child(wiring)
	if vg.solo:
		for i in DoorData.BREAKERS:
			var b := _hit(Wiring.breaker_rect(i), func(): vg.request("call", {"kind": "flip", "value": i + 1}))
			b.tooltip_text = "Tell him to flip %d" % (i + 1)
			wiring.add_child(b)
	meter_lbl = _lbl("", 17, C_KHAKI)
	page.add_child(meter_lbl)
	page.add_child(_lbl("Lift brake: hold HOLD (or Space) to push, let go to ease off. Keep the orange marker in the green.", 16, C_ORANGE))
	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 16)
	page.add_child(brow)
	var barbox := Panel.new()
	barbox.add_theme_stylebox_override("panel", _box(Color(0.18, 0.2, 0.2), 4))
	barbox.custom_minimum_size = Vector2(700, 50)
	barbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	brow.add_child(barbox)
	hold_bar = ColorRect.new()
	hold_bar.color = Color(0, 0, 0, 0)
	hold_bar.position = Vector2(4, 4)
	hold_bar.size = Vector2(692, 42)
	barbox.add_child(hold_bar)
	hold_green = ColorRect.new()
	hold_green.color = C_GREEN.darkened(0.2)
	hold_green.position = Vector2(4 + Game.LIFT_LO * 692, 4)
	hold_green.size = Vector2((Game.LIFT_HI - Game.LIFT_LO) * 692, 42)
	barbox.add_child(hold_green)
	var hot := ColorRect.new()
	hot.color = C_RED.darkened(0.25)
	hot.position = Vector2(4 + Game.LIFT_HI * 692, 4)
	hot.size = Vector2((1.0 - Game.LIFT_HI) * 692, 42)
	barbox.add_child(hot)
	hold_marker = ColorRect.new()
	hold_marker.color = C_ORANGE
	hold_marker.size = Vector2(12, 60)
	barbox.add_child(hold_marker)
	hold_btn = _btn("HOLD", func(): pass, 26)
	hold_btn.button_down.connect(func(): vg.hold(true))
	hold_btn.button_up.connect(func(): vg.hold(false))
	hold_btn.custom_minimum_size = Vector2(180, 58)
	brow.add_child(hold_btn)
	hold_lbl = _lbl("", 18, C_KHAKI)
	hold_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hold_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hold_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	brow.add_child(hold_lbl)

## DOOR: the door camera shows this round's 4 target symbols (upright), one big dial each.
## Pop-up: one target symbol huge, so the van can describe every detail. Click to close.
var door_pop: PanelContainer
var door_pop_plate

func _door_zoom(i: int) -> void:
	if door_pop == null:
		door_pop = PanelContainer.new()
		var sb := _box(Color(0.93, 0.9, 0.8), 6)
		sb.set_content_margin_all(20)
		door_pop.add_theme_stylebox_override("panel", sb)
		door_pop.position = Vector2(390, 90)
		add_child(door_pop)
		var v := VBoxContainer.new()
		door_pop.add_child(v)
		v.add_child(_lbl("", 22, Color.BLACK))
		door_pop_plate = _plate(420)
		door_pop_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(door_pop_plate)
		v.add_child(_lbl("click to close", 14, Color(0.3, 0.3, 0.3)))
		door_pop.gui_input.connect(func(ev): if ev is InputEventMouseButton and ev.pressed: door_pop.visible = false)
	door_pop.get_child(0).get_child(0).text = "DIAL %d" % [i + 1]
	door_pop_plate.sym_id = door_syms[i].sym_id
	door_pop_plate.queue_redraw()
	door_pop.visible = true

func _build_door(page: VBoxContainer) -> void:
	door_lbl = _now_lbl()
	page.add_child(door_lbl)
	page.add_child(_lbl("Tell him which symbol each dial points at, then he pulls the lever. Every symbol has a lookalike, so describe it exactly. Wrong pull: −0:10.", 15, C_KHAKI))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	page.add_child(row)
	var tg: Array = vg.view["targets"][0]
	var big := 190 if not vg.solo else 124
	for i in tg.size():
		var col := VBoxContainer.new()
		row.add_child(col)
		var n := _lbl("Dial %d" % [i + 1], 18, Color.WHITE)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(n)
		var ring := PanelContainer.new()
		var sb := _box(Color(0.93, 0.9, 0.8), 5)
		sb.set_corner_radius_all(big)
		sb.set_content_margin_all(big * 0.1)
		ring.add_theme_stylebox_override("panel", sb)
		col.add_child(ring)
		var p = _plate(big * 0.8)
		p.sym_id = tg[i]
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE   # let the ring take the click
		ring.add_child(p)
		door_syms.append(p)
		ring.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		ring.gui_input.connect(func(ev): if ev is InputEventMouseButton and ev.pressed: _door_zoom(i))
	if vg.solo:
		page.add_child(_lbl("Solo: click each dial's symbol below to call it. He pulls the lever after 4 calls.", 14, C_TEAL.lightened(0.4)))
		var grid := GridContainer.new()
		grid.columns = 14
		grid.add_theme_constant_override("h_separation", 4)
		grid.add_theme_constant_override("v_separation", 4)
		page.add_child(grid)
		for id in DoorData.SYMBOLS.keys():
			var b := Button.new()
			b.custom_minimum_size = Vector2(56, 56)
			b.focus_mode = Control.FOCUS_NONE
			b.tooltip_text = DoorData.SYMBOLS[id]["name"]
			b.add_theme_stylebox_override("normal", _box(Color(0.93, 0.9, 0.8), 3))
			b.add_theme_stylebox_override("hover", _box(Color(1, 0.85, 0.6), 3, C_ORANGE))
			b.add_theme_stylebox_override("pressed", _box(C_ORANGE, 3))
			b.add_theme_stylebox_override("disabled", _box(Color(0.5, 0.5, 0.48), 3))
			b.pressed.connect(vg.call_plate.bind(id))
			var p = _plate(48)
			p.position = Vector2(4, 4)
			p.sym_id = id
			b.add_child(p)
			grid.add_child(b)
			plate_calls[id] = b

## MOSAIC: the finished picture + which symbol belongs in each hole. Only the agent sees his frame + pieces.
func _build_mosaic(page: VBoxContainer) -> void:
	mosaic_lbl = _now_lbl()
	page.add_child(mosaic_lbl)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	page.add_child(row)
	var frame := PanelContainer.new()
	var fb := _box(Color(0.06, 0.05, 0.04), 5)
	fb.set_content_margin_all(6)
	frame.add_theme_stylebox_override("panel", fb)
	row.add_child(frame)
	var grid := GridContainer.new()
	grid.columns = DoorData.COLS
	grid.add_theme_constant_override("h_separation", 3)
	grid.add_theme_constant_override("v_separation", 3)
	frame.add_child(grid)
	var key: Dictionary = vg.view["piece_key"]
	var by_slot := {}
	for gl in key:
		by_slot[key[gl]] = gl
	for s in DoorData.SLOTS:
		var p = _plate(112)
		p.picture = vg.view["picture"]
		p.cell = s
		p.key_glyph = by_slot.get(s, "")
		cells.append(p)
		if vg.solo and by_slot.has(s):
			var b := Button.new()
			b.custom_minimum_size = Vector2(112, 112)
			b.focus_mode = Control.FOCUS_NONE
			b.flat = true
			b.pressed.connect(vg.call_slot.bind(s))
			b.add_child(p)
			grid.add_child(b)
			cell_btns[s] = b
		else:
			grid.add_child(p)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	info.add_child(_lbl(DoorData.PICTURES[vg.view["picture"]].capitalize(), 26, C_ORANGE))
	info.add_child(_lbl("He holds a piece and describes its symbol. Find that symbol in a hole here and tell him where it is (\"top row, second from the left\"). Wrong hole: −0:05.", 16, C_KHAKI))
	if vg.solo:
		info.add_child(_lbl("Solo: he reads each piece on the RADIO. Click the hole it belongs in.", 14, C_TEAL.lightened(0.4)))

## RADIO: two-player = your own voice chat; solo = the scripted agent's transcript. PING (limited).
func _build_radio(page: VBoxContainer) -> void:
	page.add_child(_lbl("RADIO — playing with a friend? Talk over your own voice chat (the game has none). Playing solo? The agent's lines show up here.", 16, C_TEAL.lightened(0.4)))
	ping_btn = _btn("PING THE AGENT", vg.ping, 20)
	page.add_child(ping_btn)
	radio_lbl = _lbl("", 18, C_KHAKI)
	radio_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	radio_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(radio_lbl)

# ---------------------------------------------------------------- per frame
func _process(delta: float) -> void:
	if vg == null:
		return
	vg.poll()
	refresh()
	ping_t = max(0.0, ping_t - delta)
	_tick_cams(delta)

func refresh() -> void:
	var sn: Dictionary = vg.snap
	var st := vg.st()
	var t := int(ceil(vg.time_left()))
	@warning_ignore("integer_division")
	timer_lbl.text = "%d:%02d" % [t / 60, t % 60]
	timer_lbl.add_theme_color_override("font_color", C_RED if vg.time_left() < 60 else Color.WHITE)
	obj_lbl.text = vg.objective()
	log_lbl.text = "\n".join(sn.get("log", []).slice(-5))
	if sn.get("agent_ping", 0) > seen_ping:
		seen_ping = sn["agent_ping"]
		ping_t = 2.5
		Audio.play("ping", 0.0, "UI", 0.0)
	ping_lbl.text = "◉ AGENT PING" if ping_t > 0.0 else ""
	# vents
	vent_steps.text = _steps_text(sn) if st == "VENTS" else ("Valve shut. On to the lift (HACK)." if sn.get("vent_shut", false) else "Wait for him to reach the vents.")
	var vents_on := st == "VENTS"
	var sel: String = sn.get("sel", "")
	var patched: bool = sel != "" and sn.get("patched", "") == sel
	pipes.sel = sel
	pipes.open_m = sn.get("mains", [true, true, true])
	pipes.pressure = sn.get("pressure", [0.0, 0.0, 0.0])
	pipes.modulate = Color.WHITE if vents_on else Color(0.6, 0.6, 0.6)
	pipes.queue_redraw()
	for m in 3:
		main_btns[m].disabled = not vents_on
	for s in valve_btns:
		valve_btns[s].set_pressed_no_signal(s == sel)
		valve_btns[s].disabled = not vents_on
	test_btn.visible = sn.get("drill", "") == "valve" and sel != Game.TEST_VALVE
	test_btn.set_pressed_no_signal(sel == Game.TEST_VALVE)
	var tracing := vents_on and sel != "" and not patched
	if tracer.target != sel or not tracing:
		tracer.reset(sel)
	tracer.visible = tracing
	tracer.cost = sn.get("drill", "") == ""
	crank_wheel.visible = not tracing
	crank_wheel.live = vents_on and patched
	crank_wheel.progress = sn.get("crank", 0.0)
	crank_wheel.serial = sel if patched else ""
	var ang: float = sn.get("crank", 0.0) * Game.CRANK_RAD
	if ang != crank_wheel.angle or crank_wheel.live:
		crank_wheel.angle = ang
		crank_wheel.queue_redraw()
	if not vents_on:
		link_lbl.text = "Offline until he's at the vents."
	elif sel == "":
		link_lbl.text = "Pick a valve on the pipes to tap its control line."
	elif not patched:
		link_lbl.text = "Tapping %s: drag the line from VAN to its MOTOR." % sel
	else:
		link_lbl.text = "Patched in to %s. Drag the wheel round clockwise." % sel
	link_lbl.add_theme_color_override("font_color", C_GREEN if patched and vents_on else C_KHAKI)
	vent_status.text = "Valve closed. The water's stopping." if sn.get("vent_shut", false) else \
		("He's bleeding main %s.  " % "ABC"[sn["bleeding"]] if sn.get("bleeding", -1) >= 0 else "") + \
		("Pipes burst: %d" % sn.get("vent_bursts", 0) if sn.get("vent_bursts", 0) > 0 else "")
	# hack
	hack_steps.text = _steps_text(sn) if st == "ELEVATOR" and not sn.get("code_ok", false) else \
		("Lift power is on. Keep the brake in the green while he crawls." if sn.get("code_ok", false) and not sn.get("jammed", false) else "")
	var me: Dictionary = sn.get("meters", {})
	if me.has("L"):
		meter_lbl.text = "Lift %d of %d on    Pump %d of %d on    Fan %d of %d on    Panel trips: %d    (Too much Lift and Pump at once trips it, −0:05.)" % [
			me["L"][0], me["L"][1], me["P"][0], me["P"][1], me["F"][0], me["F"][1], sn.get("trips", 0)]
		wiring.meters = me
		wiring.queue_redraw()
	if sn.get("code_ok", false):
		meter_lbl.text = "LIFT POWER ON. The side door's unlocked. Now hold the brake."
	var lp: float = sn.get("lift_p", 0.0)
	hold_marker.position = Vector2(4 + clamp(lp, 0.0, 1.0) * hold_bar.size.x - 6, -5)
	if sn.get("jammed", false):
		hold_lbl.text = "He's jammed the lift. You can let go."
	elif not sn.get("code_ok", false):
		hold_lbl.text = "The brake works once the lift has power."
	else:
		hold_lbl.text = "%s    Creaks: %d    He's %s" % ["Holding it." if sn.get("lift_held", false) else "SLIPPING!",
			sn.get("groans", 0), _route_text(sn.get("route", []))]
	# door
	var step: int = sn.get("door_step", 0)
	var open: bool = sn.get("door_open", false)
	var tg: Array = vg.view["targets"][min(step, vg.view["targets"].size() - 1)]
	for i in door_syms.size():
		if door_syms[i].sym_id != tg[i]:
			door_syms[i].sym_id = tg[i]
			door_syms[i].queue_redraw()
		door_syms[i].modulate = Color(0.5, 1.0, 0.55) if open else Color.WHITE
	door_lbl.text = "Door open." if open else ("Read him the 4 symbols. Sync %d of 4    Wrong pulls: %d" % [step + 1, sn.get("wrong_plates", 0)] if st == "DOOR" else "The door cam wakes up when he gets there.")
	for id in plate_calls:
		plate_calls[id].disabled = st != "DOOR"
	# mosaic
	var filled: Array = sn.get("mosaic", [])
	for p in cells:
		var d: bool = p.cell in filled
		if d != p.done:
			p.done = d
			p.queue_redraw()
	mosaic_lbl.text = "Guide his pieces into the holes. %d of 10 in    Wrong holes: %d" % [filled.size(), sn.get("rejects", 0)] if st == "MOSAIC" or filled.size() > 0 else "The mosaic comes after the door."
	# radio
	radio_lbl.text = "\n".join(sn.get("radio", []).slice(-8))
	ping_btn.text = "PING THE AGENT (%d left)" % sn.get("van_pings", 0)
	ping_btn.disabled = sn.get("van_pings", 0) <= 0
	if st == "COMPLETE" or st == "WHITEOUT" or st == "FAILED":
		end_lbl.visible = true
		end_lbl.text = "SIGNAL LOST\nR to restart" if st == "FAILED" else "LAST WEEK"
	else:
		end_lbl.visible = false

func _route_text(r: Array) -> String:
	if r.size() < 4:
		return "—"
	if r[3]:
		return "crowbar in hand"
	if r[2]:
		return "past the gap"
	if r[1]:
		return "over the pipe"
	if r[0]:
		return "through the duct"
	return "not started"

## The host's tutorial step card for the current beat: just the step to do now, and how far along you are.
func _steps_text(sn: Dictionary) -> String:
	var all: Array = sn.get("steps", [])
	for i in all.size():
		if not all[i][1]:
			return "○ %s    (step %d of %d)" % [all[i][0], i + 1, all.size()]
	return "✓ " + all[-1][0] if not all.is_empty() else ""

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and not ev.echo:
		var k: int = ev.keycode
		if k == KEY_SPACE:
			vg.hold(ev.pressed)
		elif ev.pressed and k == KEY_P:
			vg.ping()
		elif ev.pressed and k == KEY_R and vg.st() in ["COMPLETE", "FAILED"]:
			if vg.solo and boot and boot.has_method("restart_van"):
				boot.restart_van()
			else:
				vg.request("restart")

# ---------------------------------------------------------------- drawn parts (ink outlines, flat fills)
const INK := Color(0.03, 0.03, 0.03)
const PAPER := Color(0.93, 0.9, 0.8)

## Base for the drawn parts: ink-outlined lines, boxes, text and the faint console grid.
class Ink extends Control:
	func _ink_line(ci: CanvasItem, a: Vector2, b: Vector2, col: Color, w: float) -> void:
		ci.draw_line(a, b, INK, w + 6)
		ci.draw_circle(a, (w + 6) / 2, INK)
		ci.draw_circle(b, (w + 6) / 2, INK)
		ci.draw_line(a, b, col, w)

	func _ink_rect(ci: CanvasItem, r: Rect2, col: Color, b := 3.0) -> void:
		ci.draw_rect(r.grow(b), INK)
		ci.draw_rect(r, col)

	func _text(ci: Control, at: Vector2, t: String, sz: int, col: Color, w := 0.0) -> void:
		ci.draw_string(ci.get_theme_default_font(), at, t, HORIZONTAL_ALIGNMENT_CENTER if w > 0.0 else HORIZONTAL_ALIGNMENT_LEFT, w if w > 0.0 else -1.0, sz, col)

	func _grid(ci: Control, sz: Vector2, bg: Color) -> void:
		ci.draw_rect(Rect2(Vector2.ZERO, sz), INK)
		ci.draw_rect(Rect2(Vector2(4, 4), sz - Vector2(8, 8)), bg)
		var gc := Color(0.25, 0.47, 0.5, 0.16)
		for x in range(28, int(sz.x) - 4, 28):
			ci.draw_line(Vector2(x, 4), Vector2(x, sz.y - 4), gc, 1)
		for y in range(28, int(sz.y) - 4, 28):
			ci.draw_line(Vector2(4, y), Vector2(sz.x - 4, y), gc, 1)

## The VENTS manifold, laid out like the room: supply -> 3 mains (shut-off lever + gauge) -> 3 pipes each,
## a hand-wheel valve and code tag per pipe, one bleed tap per main. No water: only the agent sees that.
class Pipes extends Ink:
	const SIZE := Vector2(862, 368)
	var mains: Array = []
	var bleed: Array = []
	var sel := ""
	var open_m: Array = [true, true, true]
	var pressure: Array = [0.0, 0.0, 0.0]
	var solo := false

	static func px(m: int, k: int) -> float:
		return 66.0 + m * 284.0 + k * 90.0

	static func lever_rect(m: int) -> Rect2:
		return Rect2(px(m, 1) - 42, 42, 84, 84)

	static func pipe_rect(m: int, k: int) -> Rect2:
		return Rect2(px(m, k) - 44, 154, 88, 206)

	static func tap_rect(m: int, k: int) -> Rect2:
		return Rect2(px(m, k) + 4, 234, 42, 50)

	func _draw() -> void:
		_grid(self, SIZE, Color(0.08, 0.12, 0.13))
		_ink_line(self, Vector2(10, 26), Vector2(SIZE.x - 10, 26), Color(0.55, 0.6, 0.6), 14)    # supply
		for m in 3:
			var on: bool = open_m[m]
			var x0 := px(m, 0) - 52
			var dx := px(m, 1)
			var live := Color(0.3, 0.58, 0.6) if on else Color(0.32, 0.34, 0.34)
			_ink_line(self, Vector2(dx, 26), Vector2(dx, 140), live if on else Color(0.55, 0.6, 0.6), 14)
			_ink_line(self, Vector2(px(m, 0), 140), Vector2(px(m, 2), 140), live, 14)
			# main letter + state chip
			_text(self, Vector2(x0 + 2, 94), "ABC"[m], 52, PAPER)
			_ink_rect(self, Rect2(x0 + 4, 102, 50, 22), Color(0.35, 0.78, 0.4) if on else Color(0.85, 0.25, 0.18))
			_text(self, Vector2(x0 + 4, 119), "ON" if on else "OFF", 16, INK, 50)
			# shut-off lever: handle along the pipe = on, across = off
			var c := Vector2(dx, 84)
			draw_circle(c, 26, INK)
			draw_circle(c, 21, Color(0.72, 0.68, 0.52))
			var hd := Vector2.UP if on else Vector2.RIGHT
			_ink_line(self, c, c + hd * 40, Color(0.25, 0.47, 0.5) if on else Color(0.85, 0.25, 0.18), 10)
			draw_circle(c + hd * 40, 10, INK)
			draw_circle(c + hd * 40, 6, PAPER)
			draw_circle(c, 6, INK)
			# gauge: goes red near bursting
			var p: float = pressure[m]
			var g := Vector2(x0 + 236, 80)
			draw_circle(g, 31, INK)
			draw_circle(g, 26, Color(0.85, 0.25, 0.18) if p > 0.8 else PAPER)
			draw_arc(g, 20, deg_to_rad(135 + 270 * 0.8), deg_to_rad(405), 8, Color(0.85, 0.25, 0.18), 6)
			for t in 6:
				var ta := deg_to_rad(135 + 54 * t)
				draw_line(g + Vector2.from_angle(ta) * 17, g + Vector2.from_angle(ta) * 24, INK, 2)
			draw_line(g, g + Vector2.from_angle(deg_to_rad(135 + 270 * clampf(p, 0, 1))) * 22, INK, 4)
			draw_circle(g, 4, INK)
			_text(self, Vector2(g.x - 50, 128), "if shut, %s fills" % "ABC"[(m + 1) % 3], 13, Color(0.72, 0.68, 0.52), 100)
			for k in 3:
				var x := px(m, k)
				var s: String = mains[m][k]
				var picked := s == sel
				var col := Color(0.9, 0.5, 0.18) if picked else live
				_ink_line(self, Vector2(x, 140), Vector2(x, 296), col, 14)
				# hand-wheel valve
				var w := Vector2(x, 196)
				draw_circle(w, 17, INK)
				draw_circle(w, 13, Color(0.85, 0.25, 0.18) if picked else Color(0.72, 0.68, 0.52))
				for a in 3:
					draw_line(w, w + Vector2.from_angle(a * TAU / 3 + 0.4) * 12, INK, 3)
				draw_circle(w, 4, INK)
				if s == bleed[m]:      # bleed tap: a spigot sticking out of the pipe
					_ink_rect(self, Rect2(x + 8, 248, 22, 8), Color(0.72, 0.68, 0.52), 3)
					_ink_rect(self, Rect2(x + 24, 256, 8, 10), Color(0.72, 0.68, 0.52), 3)
					_text(self, Vector2(x + 2, 284), "bleed", 13, PAPER, 46)
				# outlet grille
				draw_colored_polygon(PackedVector2Array([Vector2(x - 22, 314), Vector2(x + 22, 314), Vector2(x + 13, 296), Vector2(x - 13, 296)]), INK)
				for sl in 3:
					draw_line(Vector2(x - 15 + sl * 2, 301 + sl * 4), Vector2(x + 15 - sl * 2, 301 + sl * 4), Color(0.4, 0.42, 0.42), 2)
				# code tag (click it or the pipe)
				_ink_rect(self, Rect2(x - 40, 322, 80, 32), Color(0.9, 0.5, 0.18) if picked else PAPER)
				_text(self, Vector2(x - 40, 346), s, 20, INK, 80)

## HACK: 8 numbered breakers, each wired down to its bus (Lift / Pump / Fan); jumpers drawn as orange wires.
class Wiring extends Ink:
	const SIZE := Vector2(1216, 250)
	const BUS_Y := {"L": 168.0, "P": 198.0, "F": 228.0}
	const BUS_COL := {"L": Color(0.3, 0.7, 0.75), "P": Color(0.85, 0.25, 0.18), "F": Color(0.72, 0.68, 0.52)}
	const GOAL := {"L": "all ON", "P": "all OFF", "F": "any"}
	var bus: Array = []
	var jumpers: Array = []
	var meters: Dictionary = {}

	static func bx(i: int) -> float:
		return 170.0 + i * 100.0

	static func breaker_rect(i: int) -> Rect2:
		return Rect2(bx(i) - 32, 62, 64, 74)

	func _draw() -> void:
		_grid(self, SIZE, Color(0.08, 0.12, 0.13))
		for i in bus.size():
			var y: float = BUS_Y[bus[i]]
			_ink_line(self, Vector2(bx(i), 136), Vector2(bx(i), y), BUS_COL[bus[i]], 5)
		for b in ["L", "P", "F"]:
			var y: float = BUS_Y[b]
			_text(self, Vector2(18, y + 8), {"L": "Lift", "P": "Pump", "F": "Fan"}[b], 22, BUS_COL[b])
			_ink_line(self, Vector2(100, y), Vector2(930, y), BUS_COL[b], 10)
			var on: int = meters.get(b, [0, 0])[0]
			var n: int = meters.get(b, [0, 0])[1]
			var met: bool = n > 0 and ((b == "L" and on == n) or (b == "P" and on == 0))
			_text(self, Vector2(950, y + 7), GOAL[b], 19, Color(0.35, 0.78, 0.4) if met else PAPER)
			for k in n:     # lamp meter: how many of this bus's breakers are on
				var r := Rect2(1050 + k * 30, y - 10, 20, 20)
				_ink_rect(self, r, BUS_COL[b] if k < on else Color(0.15, 0.17, 0.17), 3)
		for i in bus.size():
			var y: float = BUS_Y[bus[i]]
			draw_circle(Vector2(bx(i), y), 9, INK)
			draw_circle(Vector2(bx(i), y), 5, BUS_COL[bus[i]])
			var r := breaker_rect(i)
			_ink_rect(self, r, PAPER, 4)
			draw_rect(Rect2(r.position.x, r.end.y - 12, r.size.x, 12), BUS_COL[bus[i]])
			_text(self, Vector2(r.position.x, r.position.y + 44), str(i + 1), 34, INK, r.size.x)
		for j in jumpers.size():      # j[0] also flips j[1]
			var a := Vector2(bx(jumpers[j][0]), 62)
			var b := Vector2(bx(jumpers[j][1]), 62)
			var h := 22.0 + 24.0 * j
			var pts := PackedVector2Array()
			for t in 21:
				pts.append(a.lerp(b, t / 20.0) - Vector2(0, h * sin(PI * t / 20.0)))
			draw_polyline(pts, INK, 10)
			draw_polyline(pts, Color(0.95, 0.6, 0.2), 5)
			draw_colored_polygon(PackedVector2Array([b + Vector2(-9, -12), b + Vector2(9, -12), b + Vector2(0, 2)]), INK)
			draw_circle(a, 6, INK)
			var mid := a.lerp(b, 0.5) - Vector2(0, h)
			var t := "%d flips %d too" % [jumpers[j][0] + 1, jumpers[j][1] + 1]
			_ink_rect(self, Rect2(mid.x - 60, mid.y - 9, 120, 18), Color(0.95, 0.6, 0.2), 2)
			_text(self, Vector2(mid.x - 60, mid.y + 6), t, 14, INK, 120)

## Patch-in: drag a signal line from the VAN tap-in point to the picked valve's MOTOR through the control board,
## round the firewall blocks, dodging security sweeps (bars sliding along the corridors, a turning scanner). Touch one: line cut.
## Runs on the van; the host only hears "patch" (accepted if it's the selected valve) or "patch_cut" (−0:03 live).
class Tracer extends Ink:
	const A := Vector2(30, 129)
	const B := Vector2(312, 129)
	const WALLS := [Rect2(92, 78, 18, 174), Rect2(170, 6, 18, 172), Rect2(248, 6, 18, 96), Rect2(248, 156, 18, 96)]
	const PULSES := [[110.0, 170.0, 120.0, 0.0], [266.0, 334.0, 165.0, 0.5]]     # sweep bars: corridor x from/to, speed px/s, phase
	const HUB := Vector2(218, 129)
	const SCAN_R := 64.0
	const SCAN_W := 0.55        # half-width of the scanner beam (rad)
	const SAFE := [Vector2(30, 129), Vector2(50, 40), Vector2(140, 40), Vector2(140, 215), Vector2(218, 215), Vector2(218, 150), Vector2(257, 129), Vector2(312, 129)]
	var on_done: Callable
	var on_cut: Callable
	var target := ""
	var cost := true
	var hazards_on := true      # tests switch the sweeps off to trace the SAFE path deterministically
	var pts: PackedVector2Array = []
	var dragging := false
	var finished := false
	var t := 0.0
	var flash := 0.0

	func reset(s: String) -> void:
		if target == s and pts.is_empty() and not finished:
			return
		target = s
		pts.clear()
		dragging = false
		finished = false

	func pulse_pos(i: int) -> Vector2:
		var p: Array = PULSES[i]
		var span := 230.0
		var d := fmod(t * p[2] + p[3] * span * 2.0, span * 2.0)
		return Vector2((p[0] + p[1]) / 2.0, 14 + (d if d < span else span * 2.0 - d))

	func scan_angle() -> float:
		return t * 2.1

	func hits(q: Vector2) -> bool:
		if not Rect2(8, 8, size.x - 16, size.y - 16).has_point(q):
			return true
		for w in WALLS:
			if w.grow(4).has_point(q):
				return true
		if not hazards_on:
			return false
		for i in PULSES.size():
			if q.x > PULSES[i][0] and q.x < PULSES[i][1] and absf(q.y - pulse_pos(i).y) < 11:
				return true
		var d := q - HUB
		return d.length() < SCAN_R + 4 and absf(wrapf(d.angle() - scan_angle(), -PI, PI)) < SCAN_W

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		if hazards_on:
			t += delta
		flash = maxf(0.0, flash - delta)
		if dragging and not pts.is_empty() and hits(pts[-1]):
			_cut()
		queue_redraw()

	func _cut() -> void:
		pts.clear()
		dragging = false
		flash = 0.6
		Audio.play("buzz_wrong", -6.0, "UI", 0.0)
		if on_cut.is_valid():
			on_cut.call()

	func _gui_input(ev: InputEvent) -> void:
		if finished:
			return
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			if not ev.pressed:
				dragging = false
			elif pts.is_empty() and ev.position.distance_to(A) < 26:
				pts.append(A)
				dragging = true
			elif not pts.is_empty() and ev.position.distance_to(pts[-1]) < 26:
				dragging = true
		elif ev is InputEventMouseMotion and dragging:
			var from: Vector2 = pts[-1]
			var n := maxi(1, int(from.distance_to(ev.position) / 4.0))
			for k in range(1, n + 1):
				var q := from.lerp(ev.position, float(k) / n)
				if hits(q):
					_cut()
					return
			if ev.position.distance_to(from) > 5:
				pts.append(ev.position)
			if ev.position.distance_to(B) < 22:
				finished = true
				dragging = false
				Audio.play("chime_ok", -6.0, "UI", 0.0)
				if on_done.is_valid():
					on_done.call()

	func _draw() -> void:
		_grid(self, size, Color(0.06, 0.11, 0.1))
		for w in WALLS:    # firewall blocks
			_ink_rect(self, w, Color(0.2, 0.25, 0.26), 3)
			for y in range(int(w.position.y) + 6, int(w.end.y) - 4, 14):
				draw_line(Vector2(w.position.x + 2, y + 6), Vector2(w.end.x - 2, y), Color(0.85, 0.25, 0.18, 0.5), 2)
		for i in PULSES.size():     # security sweeps: a bar sliding up and down its corridor
			var y := pulse_pos(i).y
			_ink_rect(self, Rect2(PULSES[i][0] + 3, y - 5, PULSES[i][1] - PULSES[i][0] - 6, 10), Color(0.95, 0.3, 0.2), 3)
		var pa := PackedVector2Array([HUB])     # scanner beam
		for k in 9:
			pa.append(HUB + Vector2.from_angle(scan_angle() - SCAN_W + SCAN_W * 2 * k / 8.0) * SCAN_R)
		draw_colored_polygon(pa, Color(0.95, 0.3, 0.2, 0.45))
		draw_arc(HUB, SCAN_R, 0, TAU, 40, Color(0.85, 0.25, 0.18, 0.35), 2)
		draw_circle(HUB, 8, INK)
		draw_circle(HUB, 5, Color(0.95, 0.3, 0.2))
		# tap-in point and the valve motor
		draw_circle(A, 16, INK)
		draw_circle(A, 12, Color(0.3, 0.7, 0.75))
		_text(self, A + Vector2(-26, 32), "VAN", 14, PAPER, 52)
		draw_circle(B, 18, INK)
		draw_circle(B, 14, Color(0.72, 0.68, 0.52))
		for k in 3:
			draw_line(B, B + Vector2.from_angle(k * TAU / 3 + t * 3.0) * 11, INK, 3)
		_text(self, B + Vector2(-36, -26), "MOTOR", 13, PAPER, 72)
		_text(self, B + Vector2(-36, 38), target, 14, Color(0.9, 0.5, 0.18), 72)
		if pts.size() > 1:
			draw_polyline(pts, INK, 10)
			draw_polyline(pts, Color(0.95, 0.6, 0.2), 5)
		if not pts.is_empty():
			draw_circle(pts[-1], 7, INK)
			draw_circle(pts[-1], 4, PAPER)
		if flash > 0.0:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.85, 0.2, 0.15, flash * 0.5))
			_text(self, Vector2(0, size.y / 2 + 10), "LINE CUT  −0:03" if cost else "LINE CUT", 26, Color.WHITE, size.x)

## REMOTE VALVE MOTOR: the van's wheel drives the patched-in valve's motor over the hacked control line. Drag round
## it clockwise; each bit of turn goes to the host as radians. It turns with the host's crank progress.
class Wheel extends Ink:
	var on_turn: Callable
	var angle := 0.0
	var progress := 0.0
	var live := false
	var serial := ""
	var _last := INF

	func _gui_input(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			_last = (ev.position - size / 2).angle() if ev.pressed else INF
		elif ev is InputEventMouseMotion and _last != INF:
			var a: float = (ev.position - size / 2).angle()
			var da := wrapf(a - _last, -PI, PI)     # screen y is down: + = clockwise
			_last = a
			if da > 0.0:
				on_turn.call(da)

	func _draw() -> void:
		var c := size / 2
		var r := 96.0
		var dim := Color(1, 1, 1) if live else Color(0.55, 0.55, 0.55)
		# progress ring: 4 turns
		draw_arc(c, r + 13, 0, TAU, 64, INK, 12)
		if progress > 0.0:
			draw_arc(c, r + 13, -PI / 2, -PI / 2 + TAU * progress, 64, Color(0.35, 0.78, 0.4), 7)
		for k in 4:
			var d := Vector2.from_angle(-PI / 2 + k * TAU / 4)
			draw_line(c + d * (r + 6), c + d * (r + 20), INK, 3)
		draw_circle(c, r + 4, INK)
		draw_circle(c, r, Color(0.9, 0.5, 0.18) * dim)
		draw_circle(c, r - 16, INK)
		draw_circle(c, r - 21, Color(0.11, 0.16, 0.17))
		for k in 3:
			var d := Vector2.from_angle(angle + k * TAU / 3)
			draw_line(c, c + d * (r - 8), INK, 16)
			draw_line(c, c + d * (r - 10), Color(0.25, 0.47, 0.5) * dim, 9)
		var knob := c + Vector2.from_angle(angle) * (r - 8)
		draw_circle(knob, 13, INK)
		draw_circle(knob, 9, Color(0.72, 0.68, 0.52) * dim)
		draw_circle(c, 18, INK)
		draw_circle(c, 13, Color(0.25, 0.47, 0.5) * dim)
		# motor + link: the rotor spins with the wheel, the signal bars light once patched in
		var m := Vector2(size.x - 26, 34)
		_ink_rect(self, Rect2(m - Vector2(20, 16), Vector2(40, 32)), Color(0.72, 0.68, 0.52) * dim, 3)
		draw_circle(m, 11, INK)
		for k in 3:
			draw_line(m, m + Vector2.from_angle(angle * 3.0 + k * TAU / 3) * 9, Color(0.9, 0.5, 0.18), 3)
		for k in 3:
			var bh := 6.0 + k * 6.0
			_ink_rect(self, Rect2(size.x - 44 + k * 13, 82 - bh, 8, bh), Color(0.35, 0.78, 0.4) if live else Color(0.25, 0.27, 0.27), 2)
		_text(self, Vector2(size.x - 64, 106), "link" if live else "no link", 13, Color(0.72, 0.68, 0.52), 64)
		_text(self, Vector2(size.x - 64, size.y - 36), "%d/4" % int(floor(progress * 4.0 + 0.001)), 24, Color.WHITE, 64)
		_text(self, Vector2(size.x - 64, size.y - 16), "turns", 13, Color(0.72, 0.68, 0.52), 64)
