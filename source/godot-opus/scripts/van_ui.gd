extends Control
## VAN operator's computer (V6, thin client): menu bar (CAMERAS / VENTS / HACK / DOOR / MOSAIC / RADIO),
## one screen at a time, the SHARED timer (host's clock), objective, event log from the host.
## Shows ONLY partner_view + the host snapshot. Every button is a request to the host.
## Mouse driven (hover a pipe on the VENTS map to trace it, drag the pump sliders); Space = HOLD the lift brake (HACK), P = ping, R = restart when it's over.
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
var pipe_map: PipeMap            # the tangled vent -> handle map (hover traces a pipe)
var handle_btns: Array = []      # solo only: click a handle to call it
var pumps: Pumps                 # the 3 remote pump sliders (no needles: only the agent sees those)
var vent_note: Label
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
	if door_pop:
		door_pop.visible = false   # the pop-up sits on the root; don't let it follow you to other tabs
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
		lb.add_theme_color_override("font_color", C_RED if not live else Color(1, 0.3, 0.25))

## VENTS: the pipe map (9 numbered vents down to the 6 wall handles, tangled; hover a pipe to light it up) and
## the 3 remote pump sliders. No water and no needles here: only the agent sees which vent pours and the gauges.
func _build_vents(page: VBoxContainer) -> void:
	vent_steps = _now_lbl()
	page.add_child(vent_steps)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	page.add_child(row)
	pipe_map = PipeMap.new()
	pipe_map.route = vg.view["vents"]
	pipe_map.custom_minimum_size = PipeMap.SIZE
	pipe_map.layout()
	row.add_child(pipe_map)
	if vg.solo:
		for h in DoorData.HANDLES.size():
			var b := _hit(PipeMap.handle_rect(h), vg.call_handle.bind(h))
			b.tooltip_text = "Tell him: the %s handle" % DoorData.handle_name(h)
			pipe_map.add_child(b)
			handle_btns.append(b)
	pumps = Pumps.new()
	pumps.custom_minimum_size = Pumps.SIZE
	pumps.on_change = vg.pump
	row.add_child(pumps)
	vent_note = _lbl("", 15, C_KHAKI.darkened(0.15))
	page.add_child(vent_note)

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
	page.add_child(_lbl("Tell him which symbol each dial points at, then he pulls the lever. Every symbol has a lookalike, so describe it exactly. Wrong pull: −0:10. Click a symbol to blow it up.", 15, C_KHAKI))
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
	vent_steps.text = _steps_text(sn) if st == "VENTS" else ("Line sealed. On to the lift (HACK)." if sn.get("vent_shut", false) else "Wait for him to reach the vents.")
	var vents_on := st == "VENTS"
	var practice: bool = sn.get("drill", "") == "vents"
	var live: bool = vents_on and sn.get("handle_ok", false)
	if pipe_map.practice != practice:
		pipe_map.practice = practice
		pipe_map.layout()
	pipe_map.modulate = Color.WHITE if vents_on else Color(0.6, 0.6, 0.6)
	for b in handle_btns:
		b.disabled = not vents_on or live
	if pumps.live != live or pumps.only_first != practice:
		pumps.live = live
		pumps.only_first = practice
		pumps.queue_redraw()
	if practice:
		vent_note.text = "Practice: a wrong handle is free."
	elif sn.get("wrong_handles", 0) > 0:
		vent_note.text = "Wrong handles: %d (−0:05 each)" % sn["wrong_handles"]
	else:
		vent_note.text = "Wrong handle: another vent bursts, −0:05. Only he sees the needles: he calls each one high / low / green."
	# hack
	hack_steps.text	# hack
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
			if door_pop:
				door_pop.visible = false   # new round: the open pop-up would show an old symbol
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

## VENTS map: each numbered vent's pipe drops, runs across, drops again and runs into one of the 6 handles. The
## route is dealt (partner_view: drop column, upper run, lower run per pipe), so the pipes cross on every run.
## Runs and drops never share a line, so every crossing is a clean over / under. Hover a pipe to light it end to
## end. Practice: one TEST pipe into one of two handles, past a capped dead line.
class PipeMap extends Ink:
	const SIZE := Vector2(820, 404)
	const TAG_Y := 10.0
	const HANDLE_Y := 340.0
	const PIPE := Color(0.3, 0.58, 0.6)
	const LIT := Color(0.95, 0.55, 0.18)
	var route: Dictionary = {}
	var practice := false
	var paths: Array = []                    # [tag text, handle, points]
	var dead := PackedVector2Array()         # practice: the capped line
	var hover := -1

	static func vx(i: int) -> float:
		return 70.0 + i * 85.0

	static func hx(h: int) -> float:
		return 85.0 + h * 130.0

	static func handle_rect(h: int) -> Rect2:
		return Rect2(hx(h) - 60, HANDLE_Y - 28, 120, 84)

	## 9 drop columns, clear of every vent drop and every handle's lines.
	static func mids() -> Array:
		var c: Array = []
		for x in range(26, int(SIZE.x) - 26, 2):
			var ok := true
			for i in 9:
				ok = ok and absf(x - vx(i)) > 22
			for h in 6:
				ok = ok and absf(x - hx(h)) > 34
			if ok:
				c.append(float(x))
		var out: Array = []
		for k in 9:
			out.append(c[int(round(k * (c.size() - 1) / 8.0))])
		return out

	static func path(x0: float, y1: float, mx: float, y2: float, x1: float) -> PackedVector2Array:
		return PackedVector2Array([Vector2(x0, TAG_Y + 34), Vector2(x0, y1), Vector2(mx, y1), Vector2(mx, y2),
			Vector2(x1, y2), Vector2(x1, HANDLE_Y - 24)])

	func layout() -> void:
		paths.clear()
		dead = PackedVector2Array()
		hover = -1
		var m := mids()
		if practice:
			var pr: Dictionary = route["practice"]
			var to: int = pr["to"]
			var other: int = pr["handles"][0] if pr["handles"][0] != to else pr["handles"][1]
			# the TEST pipe heads away from its handle first, then doubles back over the dead line
			paths.append(["T", to, path(vx(4), 126.0, m[0] if hx(to) > SIZE.x / 2 else m[8], 250.0, hx(to))])
			dead = PackedVector2Array([Vector2(hx(other), HANDLE_Y - 24), Vector2(hx(other), 224.0), Vector2(m[4], 224.0),
				Vector2(m[4], 100.0), Vector2(m[4] + 60.0, 100.0)])
		else:
			var to: Array = route["to"]
			var used := {}
			for i in to.size():
				var h: int = to[i]
				var slot := 0.0 if to.count(h) == 1 else (12.0 if used.has(h) else -12.0)
				used[h] = true
				paths.append([str(i + 1), h, path(vx(i), 74.0 + route["y1"][i] * 13.0, m[route["mid"][i]],
					198.0 + route["y2"][i] * 13.0, hx(h) + slot)])
		queue_redraw()

	func _pipe(pts: PackedVector2Array, col: Color, w: float) -> void:
		for k in pts.size() - 1:
			draw_line(pts[k], pts[k + 1], INK, w + 6)
		for p in pts:
			draw_circle(p, (w + 6) / 2, INK)
		for k in pts.size() - 1:
			draw_line(pts[k], pts[k + 1], col, w)
		for p in pts:
			draw_circle(p, w / 2, col)

	func _gui_input(ev: InputEvent) -> void:
		if not ev is InputEventMouseMotion:
			return
		var best := -1
		var bd := 12.0
		for k in paths.size():
			var pts: PackedVector2Array = paths[k][2]
			if Rect2(pts[0].x - 26, TAG_Y, 52, 34).has_point(ev.position):
				best = k
				break
			for j in pts.size() - 1:
				var dd: float = ev.position.distance_to(Geometry2D.get_closest_point_to_segment(ev.position, pts[j], pts[j + 1]))
				if dd < bd:
					bd = dd
					best = k
		if best != hover:
			hover = best
			queue_redraw()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_MOUSE_EXIT and hover != -1:
			hover = -1
			queue_redraw()

	func _draw() -> void:
		_grid(self, SIZE, Color(0.08, 0.12, 0.13))
		if not dead.is_empty():
			_pipe(dead, Color(0.36, 0.38, 0.38), 7.0)
			_ink_rect(self, Rect2(dead[-1] - Vector2(4, 11), Vector2(12, 22)), Color(0.36, 0.38, 0.38))
		for k in paths.size():
			if k != hover:
				_pipe(paths[k][2], PIPE, 7.0)
		if hover >= 0:
			_pipe(paths[hover][2], LIT, 9.0)
		for k in paths.size():
			var x: float = paths[k][2][0].x
			_ink_rect(self, Rect2(x - 26, TAG_Y, 52, 34), LIT if k == hover else PAPER)
			_text(self, Vector2(x - 26, TAG_Y + 26), paths[k][0], 24, INK, 52)
		for h in DoorData.HANDLES.size():
			var in_play: bool = not practice or h in route["practice"]["handles"]
			_handle(Vector2(hx(h), HANDLE_Y), h, in_play, hover >= 0 and paths[hover][1] == h)

	## The handle as the agent sees it on the wall: colour + shape, and its name (never colour alone).
	func _handle(c: Vector2, h: int, in_play: bool, lit: bool) -> void:
		var col: Color = World.HANDLE_COLS[h] if in_play else Color(0.3, 0.32, 0.32)
		if lit:
			draw_circle(c, 31, LIT)
		match String(DoorData.HANDLES[h][1]):
			"circle":
				draw_circle(c, 23, INK)
				draw_circle(c, 18, col)
				draw_circle(c, 8, INK)
			"square":
				_ink_rect(self, Rect2(c - Vector2(17, 17), Vector2(34, 34)), col, 5)
			_:
				draw_colored_polygon(PackedVector2Array([c + Vector2(0, -27), c + Vector2(25, 18), c + Vector2(-25, 18)]), INK)
				draw_colored_polygon(PackedVector2Array([c + Vector2(0, -19), c + Vector2(18, 13), c + Vector2(-18, 13)]), col)
		_text(self, Vector2(c.x - 62, c.y + 48), DoorData.handle_name(h), 16, LIT if lit else (PAPER if in_play else Color(0.45, 0.47, 0.47)), 124)

## 3 remote pumps: drag a slider up or down, every move goes to the host as a request. No needles on this side:
## the agent reads his gauges back ("1 high, 3 low") and you nudge. Only pump 1 runs in the practice.
class Pumps extends Ink:
	const SIZE := Vector2(380, 404)
	const TOP := 96.0
	const BOT := 316.0
	var on_change: Callable
	var val := [0.5, 0.5, 0.5]
	var sent := [-1, -1, -1]
	var live := false
	var only_first := false
	var drag := -1

	static func px(i: int) -> float:
		return 74.0 + i * 116.0

	func is_live(i: int) -> bool:
		return live and (i == 0 or not only_first)

	func set_value(i: int, v: float) -> void:
		val[i] = clampf(v, 0.0, 1.0)
		var q := int(round(val[i] * 200.0))        # don't flood the link: send only real moves
		if q != sent[i] and on_change.is_valid():
			sent[i] = q
			on_change.call(i, val[i])
		queue_redraw()

	func _gui_input(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			drag = -1
			if ev.pressed:
				for i in 3:
					if is_live(i) and absf(ev.position.x - px(i)) < 44 and ev.position.y > TOP - 30 and ev.position.y < BOT + 30:
						drag = i
						set_value(i, inverse_lerp(BOT, TOP, ev.position.y))
		elif ev is InputEventMouseMotion and drag >= 0:
			set_value(drag, inverse_lerp(BOT, TOP, ev.position.y))

	func _draw() -> void:
		_grid(self, SIZE, Color(0.08, 0.12, 0.13))
		_text(self, Vector2(18, 34), "Remote pumps", 21, C_ORANGE)
		_text(self, Vector2(18, 60), "Live: he calls each needle, you drag" if live else "Offline until he cuts the flow", 15, C_GREEN if live else C_KHAKI)
		for i in 3:
			var on := is_live(i)
			var x := px(i)
			_ink_rect(self, Rect2(x - 7, TOP, 14, BOT - TOP), Color(0.04, 0.05, 0.05), 3)
			for t in 11:
				var y := lerpf(BOT, TOP, t / 10.0)
				draw_line(Vector2(x - 26, y), Vector2(x - 14 if t % 5 else x - 32, y), Color(0.5, 0.55, 0.5) if on else Color(0.3, 0.32, 0.32), 2)
			var ky := lerpf(BOT, TOP, val[i])
			_ink_rect(self, Rect2(x - 30, ky - 16, 60, 32), C_ORANGE if on else Color(0.32, 0.33, 0.32), 3)
			_text(self, Vector2(x - 30, ky + 8), str(int(round(val[i] * 100.0))), 20, INK, 60)
			_text(self, Vector2(x - 56, BOT + 44), "PUMP %d" % (i + 1), 19, PAPER if on else Color(0.45, 0.47, 0.47), 112)
			_text(self, Vector2(x - 56, BOT + 66), "gauge %d" % (i + 1), 14, C_KHAKI if on else Color(0.4, 0.42, 0.42), 112)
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
