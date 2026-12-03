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
var main_btns: Array = []        # MAIN A/B/C open/shut toggles
var press_bars: Array = []       # pressure bar per main
var crank_wheel: Wheel
var test_btn: Button
var crank_bar: ProgressBar
var vent_status: Label
var hack_steps: Label
var meter_lbl: Label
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
		lb.add_theme_color_override("font_color", C_RED if not live else Color(1, 0.3, 0.25))

## VENTS: valve manifold. 3 mains x 3 valves (serials only), each main's BLEED tap, pressure gauges.
## The agent sees which pipe pours; the van sees the plumbing. Select valve -> shut its main -> agent bleeds
## the main it overflows into -> drag the CRANK wheel round till the seized valve turns.
func _build_vents(page: VBoxContainer) -> void:
	vent_steps = _lbl("", 17, Color(0.85, 0.95, 0.9))
	vent_steps.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # filled later, so _lbl's length test misses it
	vent_steps.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(vent_steps)
	var grid := HBoxContainer.new()
	grid.add_theme_constant_override("separation", 40)
	page.add_child(grid)
	var v: Dictionary = vg.view["vents"]
	for m in 3:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 6)
		grid.add_child(col)
		col.add_child(_lbl("MAIN %s" % "ABC"[m], 22, C_ORANGE))
		var mb := _btn("OPEN", vg.main.bind(m), 18)
		mb.custom_minimum_size = Vector2(220, 40)
		col.add_child(mb)
		main_btns.append(mb)
		var pb := ProgressBar.new()
		pb.max_value = 1.0
		pb.show_percentage = false
		pb.custom_minimum_size = Vector2(220, 16)
		col.add_child(pb)
		press_bars.append(pb)
		col.add_child(_lbl("if shut, water backs up into %s" % "ABC"[Game.overflow_of(m)], 14, C_KHAKI))
		for s: String in v["mains"][m]:
			var row := HBoxContainer.new()
			col.add_child(row)
			var b := _btn(s, vg.select.bind(s), 22)
			b.toggle_mode = true
			b.custom_minimum_size = Vector2(120, 44)
			row.add_child(b)
			valve_btns[s] = b
			if s == v["bleed"][m]:
				if vg.solo:
					row.add_child(_btn("Bleed tap: tell him", func(): vg.request("call", {"kind": "bleed", "value": s}), 14))
				else:
					row.add_child(_lbl("BLEED", 16, C_TEAL.lightened(0.4)))
	var crow := HBoxContainer.new()
	crow.add_theme_constant_override("separation", 20)
	page.add_child(crow)
	test_btn = _btn("TEST", vg.select.bind(Game.TEST_VALVE), 22)
	test_btn.toggle_mode = true
	test_btn.custom_minimum_size = Vector2(120, 44)
	crow.add_child(test_btn)
	crank_wheel = Wheel.new()
	crank_wheel.custom_minimum_size = Vector2(150, 150)
	crank_wheel.on_turn = vg.crank
	crow.add_child(crank_wheel)
	var side := VBoxContainer.new()   # beside the wheel: the page is too short to stack these below it
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	crow.add_child(side)
	side.add_child(_lbl("Drag the wheel round in circles, clockwise.\n4 full turns close the valve you picked.", 17))
	crank_bar = ProgressBar.new()
	crank_bar.max_value = 1.0
	crank_bar.show_percentage = false
	crank_bar.custom_minimum_size = Vector2(500, 16)
	side.add_child(crank_bar)
	side.add_child(_lbl("A valve won't budge while its main is on. If a gauge hits red, a pipe bursts (-0:05). Close the wrong valve and you flood a good pipe.", 15))
	vent_status = _lbl("", 18, C_ORANGE)
	side.add_child(vent_status)

## HACK: the panel wiring (which bus each breaker feeds + jumpers), live bus meters, then the lift brake.
func _build_hack(page: VBoxContainer) -> void:
	hack_steps = _lbl("", 17, Color(0.85, 0.95, 0.9))
	hack_steps.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # filled later, so _lbl's length test misses it
	hack_steps.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(hack_steps)
	var l: Dictionary = vg.view["lift"]
	var wiring := _panel()
	wiring.add_theme_stylebox_override("panel", _box(Color(0.95, 0.85, 0.35), 3))
	page.add_child(wiring)
	var buses: Array = []
	for bus in ["L", "P", "F"]:
		var nums: Array = []
		for i in DoorData.BREAKERS:
			if l["bus"][i] == bus:
				nums.append(str(i + 1))
		buses.append("%s: %s" % [DoorData.BUS[bus].capitalize(), ", ".join(nums)])
	var jtxt: Array = []
	for j in l["jumpers"]:
		jtxt.append("%d also flips %d" % [j[0] + 1, j[1] + 1])
	wiring.add_child(_lbl("THE WIRING — get every Lift breaker on and every Pump breaker off.\n" + "     ".join(buses) +
		"\nCareful, some are linked: " + ";  ".join(jtxt) + "\nToo much Lift and Pump on at once trips the panel (it resets, -0:05). Only he can see the lights.", 19, Color.BLACK))
	meter_lbl = _lbl("", 26, Color.WHITE)
	page.add_child(meter_lbl)
	if vg.solo:
		var row := HFlowContainer.new()   # wraps, so 12 buttons can't push the page off the right edge
		page.add_child(row)
		row.add_child(_lbl("Tell him to flip: ", 16))
		for i in DoorData.BREAKERS:
			row.add_child(_btn(str(i + 1), func(): vg.request("call", {"kind": "flip", "value": i + 1}), 18))
	page.add_child(_lbl("LIFT BRAKE — hold the button (or Space) to build pressure, let go to ease off. Keep the marker in the green to hold the lift. Too high and the brake burns out.", 16))
	var barbox := Control.new()
	barbox.custom_minimum_size = Vector2(900, 46)
	page.add_child(barbox)
	hold_bar = ColorRect.new()
	hold_bar.color = Color(0.18, 0.2, 0.2)
	hold_bar.size = Vector2(900, 46)
	barbox.add_child(hold_bar)
	hold_green = ColorRect.new()
	hold_green.color = C_GREEN.darkened(0.2)
	hold_green.position = Vector2(Game.LIFT_LO * 900, 0)
	hold_green.size = Vector2((Game.LIFT_HI - Game.LIFT_LO) * 900, 46)
	barbox.add_child(hold_green)
	hold_marker = ColorRect.new()
	hold_marker.color = C_ORANGE
	hold_marker.size = Vector2(10, 58)
	barbox.add_child(hold_marker)
	hold_btn = _btn("HOLD", func(): pass, 24)
	hold_btn.button_down.connect(func(): vg.hold(true))
	hold_btn.button_up.connect(func(): vg.hold(false))
	hold_btn.custom_minimum_size = Vector2(200, 56)
	page.add_child(hold_btn)
	hold_lbl = _lbl("", 18, C_KHAKI)
	page.add_child(hold_lbl)

## DOOR: the door camera shows this round's 4 target symbols (upright), one per dial.
func _build_door(page: VBoxContainer) -> void:
	page.add_child(_lbl("DOOR CAM — ring lock. Tell the agent which symbol each of his 4 dials must point at, then have him pull the lever. Every symbol has a lookalike: describe them exactly. 4 syncs open the door; after each sync the dials reshuffle. Wrong pull: -0:10, same symbols.", 16))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	page.add_child(row)
	var tg: Array = vg.view["targets"][0]
	for i in tg.size():
		var col := VBoxContainer.new()
		row.add_child(col)
		col.add_child(_lbl("DIAL %d" % [i + 1], 18, Color.WHITE))
		var bg := _panel()
		col.add_child(bg)
		var p = _plate(120)
		p.sym_id = tg[i]
		bg.add_child(p)
		door_syms.append(p)
	door_lbl = _lbl("", 20, C_ORANGE)
	page.add_child(door_lbl)
	if vg.solo:
		page.add_child(_lbl("SOLO: CALL each dial's symbol; the scripted agent pulls the lever after 4 calls:", 15, C_TEAL.lightened(0.4)))
		var grid := GridContainer.new()
		grid.columns = 8
		page.add_child(grid)
		var ids: Array = DoorData.SYMBOLS.keys()
		for id in ids:
			var b := Button.new()
			b.custom_minimum_size = Vector2(70, 70)
			b.focus_mode = Control.FOCUS_NONE
			b.tooltip_text = DoorData.SYMBOLS[id]["name"]
			b.pressed.connect(vg.call_plate.bind(id))
			var p = _plate(70)
			p.sym_id = id
			b.add_child(p)
			grid.add_child(b)
			plate_calls[id] = b

## MOSAIC: the finished picture + which symbol belongs in each hole. Only the agent sees his frame + pieces.
func _build_mosaic(page: VBoxContainer) -> void:
	page.add_child(_lbl("MOSAIC — %s. The agent has ten pieces, each showing a door symbol, and a frame with ten holes. He describes the symbol, you tell him which hole. Wrong hole: -0:05." % DoorData.PICTURES[vg.view["picture"]].to_upper(), 16))
	var grid := GridContainer.new()
	grid.columns = DoorData.COLS
	grid.add_theme_constant_override("h_separation", 2)
	grid.add_theme_constant_override("v_separation", 2)
	page.add_child(grid)
	var key: Dictionary = vg.view["piece_key"]
	var by_slot := {}
	for gl in key:
		by_slot[key[gl]] = gl
	for s in DoorData.SLOTS:
		var p = _plate(110)
		p.picture = vg.view["picture"]
		p.cell = s
		p.key_glyph = by_slot.get(s, "")
		cells.append(p)
		if vg.solo and by_slot.has(s):
			var b := Button.new()
			b.custom_minimum_size = Vector2(110, 110)
			b.focus_mode = Control.FOCUS_NONE
			b.flat = true
			b.pressed.connect(vg.call_slot.bind(s))
			b.add_child(p)
			grid.add_child(b)
			cell_btns[s] = b
		else:
			grid.add_child(p)
	mosaic_lbl = _lbl("", 18, C_ORANGE)
	page.add_child(mosaic_lbl)
	if vg.solo:
		page.add_child(_lbl("SOLO: the agent reads each piece on the RADIO; click the hole it belongs in.", 15, C_TEAL.lightened(0.4)))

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
	vent_steps.text = _steps_text(sn) if st == "VENTS" else ""
	var mains: Array = sn.get("mains", [true, true, true])
	var pr: Array = sn.get("pressure", [0.0, 0.0, 0.0])
	for m in 3:
		main_btns[m].text = "ON — click to shut" if mains[m] else "OFF — click to turn on"
		main_btns[m].disabled = st != "VENTS"
		press_bars[m].value = pr[m]
		press_bars[m].modulate = C_RED if pr[m] > 0.8 else Color.WHITE
	for s in valve_btns:
		valve_btns[s].set_pressed_no_signal(s == sn.get("sel", ""))
		valve_btns[s].disabled = st != "VENTS"
	test_btn.visible = sn.get("drill", "") == "valve"
	test_btn.set_pressed_no_signal(sn.get("sel", "") == Game.TEST_VALVE)
	crank_wheel.modulate = Color.WHITE if st == "VENTS" else Color(0.5, 0.5, 0.5)
	var ang: float = sn.get("crank", 0.0) * Game.CRANK_RAD
	if ang != crank_wheel.angle:
		crank_wheel.angle = ang
		crank_wheel.queue_redraw()
	crank_bar.value = sn.get("crank", 0.0)
	vent_status.text = "Valve closed — the water's stopping." if sn.get("vent_shut", false) else \
		("Pipes burst: %d" % sn.get("vent_bursts", 0) if sn.get("vent_bursts", 0) > 0 else "") + \
		("   He's bleeding main %s" % "ABC"[sn["bleeding"]] if sn.get("bleeding", -1) >= 0 else "")
	# hack
	hack_steps.text = _steps_text(sn) if st == "ELEVATOR" else ""
	var me: Dictionary = sn.get("meters", {})
	if me.has("L"):
		meter_lbl.text = "Lift %d of %d on    Pump %d of %d on    Fan %d of %d    panel trips: %d" % [me["L"][0], me["L"][1], me["P"][0], me["P"][1],
			me["F"][0], me["F"][1], sn.get("trips", 0)]
	if sn.get("code_ok", false):
		meter_lbl.text = "LIFT POWER ON — the side door's unlocked. Now hold the brake."
	var lp: float = sn.get("lift_p", 0.0)
	hold_marker.position = Vector2(clamp(lp, 0.0, 1.0) * hold_bar.size.x - 5, -6)
	if sn.get("jammed", false):
		hold_lbl.text = "He's jammed the lift. You can let go."
	elif not sn.get("code_ok", false):
		hold_lbl.text = "The brake won't work until the lift has power."
	else:
		hold_lbl.text = "%s · creaks: %d · he's %s" % ["Holding it" if sn.get("lift_held", false) else "SLIPPING!",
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
	door_lbl.text = "DOOR OPEN" if open else ("Agent at the door — sync %d of 4 · wrong pulls: %d" % [step + 1, sn.get("wrong_plates", 0)] if st == "DOOR" else "")
	for id in plate_calls:
		plate_calls[id].disabled = st != "DOOR"
	# mosaic
	var filled: Array = sn.get("mosaic", [])
	for p in cells:
		var d: bool = p.cell in filled
		if d != p.done:
			p.done = d
			p.queue_redraw()
	mosaic_lbl.text = "Pieces in: %d / 10 · wrong holes: %d" % [filled.size(), sn.get("rejects", 0)] if st == "MOSAIC" or filled.size() > 0 else ""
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

## The host's tutorial step card for the current beat.
func _steps_text(sn: Dictionary) -> String:
	var a: Array = []
	for s in sn.get("steps", []):
		a.append(("✓ " if s[1] else "○ ") + s[0])
	return "   ".join(a)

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

## CRANK wheel (ink/cel, box-built look): drag round it clockwise; each bit of turn goes to the host as radians.
## It turns with the host's crank progress, so a seized valve's wheel stays put.
class Wheel extends Control:
	var on_turn: Callable
	var angle := 0.0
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
		var r := minf(c.x, c.y) - 6
		draw_circle(c, r + 4, Color.BLACK)
		draw_circle(c, r, Color(0.9, 0.5, 0.18))
		draw_circle(c, r - 14, Color.BLACK)
		draw_circle(c, r - 18, Color(0.11, 0.16, 0.17))
		for k in 3:
			var d := Vector2.from_angle(angle + k * TAU / 3)
			draw_line(c, c + d * (r - 8), Color.BLACK, 14)
			draw_line(c, c + d * (r - 10), Color(0.25, 0.47, 0.5), 8)
		var knob := c + Vector2.from_angle(angle) * (r - 7)
		draw_circle(knob, 11, Color.BLACK)
		draw_circle(knob, 8, Color(0.72, 0.68, 0.52))
		draw_circle(c, 16, Color.BLACK)
		draw_circle(c, 12, Color(0.25, 0.47, 0.5))
