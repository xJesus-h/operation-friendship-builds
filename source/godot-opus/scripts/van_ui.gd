extends Control
## VAN operator's computer: menu bar (CAMERAS / VENTS / POWER / RADIO / HACK / DOOR), one screen at a time,
## timer, objective, event log. Mouse driven; Space = HOLD, 1-9 = keypad on HACK, R = restart.
## Look: cel-style flat panels, black borders, teal metal + rusty orange + khaki to match the soldier/room.
## CCTV wall renders the REAL room (world.gd) on 4 low-rate cameras — labelled NOT LINKED: in two-player
## the feeds must come from the agent's game (held until multiplayer is approved).

const VanGame := preload("res://scripts/van_game.gd")
const World := preload("res://scripts/world.gd")
const DoorData := preload("res://scripts/door_data.gd")
const SCREENS := ["CAMERAS", "VENTS", "POWER", "RADIO", "HACK", "DOOR"]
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
var cam_views: Array = []
var cam_t := 0.0
var cam_live := true
# per-screen widgets refreshed every frame
var vent_rows: Array = []
var breaker_rects: Array = []
var radio_lbl: Label
var code_lbl: Label
var hold_bar: ColorRect
var hold_green: ColorRect
var hold_marker: ColorRect
var hold_lbl: Label
var slot_lbls: Array = []
var cand_btns := {}
var mosaic_lbls: Array = []
var rb_lbl: Label
var end_lbl: Label

func setup(game: VanGame, owner_boot: Node, with_cameras := true) -> void:
	vg = game
	boot = owner_boot
	cam_live = with_cameras
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	show_screen("VENTS")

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
	# top bar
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
	timer_lbl = _lbl("5:00", 30, Color.WHITE)
	bar.add_child(timer_lbl)
	obj_lbl = _lbl("", 18, C_ORANGE)
	root.add_child(obj_lbl)
	# page area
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
	_build_power(pages["POWER"])
	_build_radio(pages["RADIO"])
	_build_hack(pages["HACK"])
	_build_door(pages["DOOR"])
	# log
	var lp := _panel()
	lp.custom_minimum_size = Vector2(0, 118)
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
	screen = s
	for k in pages:
		pages[k].visible = k == s
		(menu[k] as Button).add_theme_color_override("font_color", C_ORANGE if k == s else Color(0.92, 0.9, 0.82))

## CAMERAS: 4 feeds of the real room + the door stills (clues).
func _build_cameras(page: VBoxContainer) -> void:
	page.add_child(_lbl("CCTV — room render, 1 fps · NOT LINKED to the agent yet (needs two-player)", 15, C_TEAL.lightened(0.4)))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	page.add_child(grid)
	var shots := [
		["CAM 1 · PUMP ROOM", Vector3(0.4, 2.7, 3.6), Vector3(5.0, 0.4, -0.5), ""],
		["CAM 2 · CEILING VENTS", Vector3(1.0, 1.4, 0.0), Vector3(6.0, 3.0, 0.0), ""],
		["CAM 3 · LIFT LOBBY", Vector3(13.0, 2.6, 0.8), Vector3(20.0, 1.0, 1.6), "FLOOR SIGN: %d" % vg.code[0]],
		["CAM 4 · DOOR (stills)", Vector3(16.0, 2.4, -0.5), Vector3(22.0, 1.2, -1.0), "\n".join(vg.stills)],
	]
	var first: SubViewport = null
	for i in shots.size():
		var box := Control.new()
		box.custom_minimum_size = Vector2(470, 200)
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.size_flags_vertical = Control.SIZE_EXPAND_FILL
		grid.add_child(box)
		var svc := SubViewportContainer.new()
		svc.stretch = true
		svc.set_anchors_preset(Control.PRESET_FULL_RECT)
		box.add_child(svc)
		var svp := SubViewport.new()
		svp.size = Vector2i(480, 220)
		svp.render_target_update_mode = SubViewport.UPDATE_ONCE
		svc.add_child(svp)
		if first == null:
			svp.own_world_3d = true
			if cam_live:
				var w := World.new()
				svp.add_child(w)
				w.build()
			first = svp
		else:
			svp.world_3d = first.find_world_3d()
		var cam := Camera3D.new()
		cam.fov = 70
		svp.add_child(cam)
		cam.position = shots[i][1]
		cam.look_at_from_position(shots[i][1], shots[i][2])
		cam.current = true
		cam_views.append(svp)
		var tag := _lbl(shots[i][0], 15, Color.WHITE)
		tag.position = Vector2(8, 4)
		box.add_child(tag)
		if shots[i][3] != "":
			var note := _lbl(shots[i][3], 16, C_ORANGE)
			note.position = Vector2(8, 28)
			note.size = Vector2(450, 120)
			box.add_child(note)

## VENTS: 9 readouts. Burst = pressure FALLING + steam RISING; the fault code comes over the RADIO.
func _build_vents(page: VBoxContainer) -> void:
	page.add_child(_lbl("VENT TELEMETRY — a burst vent shows pressure FALLING and steam RISING. Fault code: ask the RADIO.", 17))
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 26)
	grid.add_theme_constant_override("v_separation", 4)
	page.add_child(grid)
	for h in ["VENT", "PRESSURE", "STEAM", "FAULT", ""]:
		grid.add_child(_lbl(h, 16, C_TEAL.lightened(0.4)))
	for v in vg.vents:
		var p: int = v["pressure"]
		grid.add_child(_lbl("VENT %d" % v["n"], 18, Color.WHITE))
		grid.add_child(_lbl(["▼ falling", "▶ steady", "▲ rising"][p + 1], 18, [C_ORANGE, C_KHAKI, C_KHAKI][p + 1]))
		grid.add_child(_lbl(["low", "RISING"][v["steam"]], 18, [C_KHAKI, C_ORANGE][v["steam"]]))
		grid.add_child(_lbl(v["fault"], 18, C_KHAKI))
		var b := _btn("SHUT %d" % v["n"], _shut.bind(v["n"]), 15)
		grid.add_child(b)
		vent_rows.append(b)

func _shut(n: int) -> void:
	vg.shut_vent(n)

## POWER: lift bus breakers. Live count = 3rd digit of the lift code.
func _build_power(page: VBoxContainer) -> void:
	page.add_child(_lbl("POWER — LIFT BUS BREAKERS (green = live)", 18))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	page.add_child(row)
	for i in vg.BREAKERS:
		var col := VBoxContainer.new()
		row.add_child(col)
		var r := ColorRect.new()
		r.custom_minimum_size = Vector2(70, 120)
		r.color = C_GREEN if vg.breakers[i] else Color(0.25, 0.25, 0.25)
		col.add_child(r)
		col.add_child(_lbl("B%d" % (i + 1), 16, Color.WHITE))
		breaker_rects.append(r)
	page.add_child(_lbl("Main pumps: OFFLINE · Fans: OFFLINE · Lift bus: PARTIAL", 16, C_ORANGE))

## RADIO: agent transcript + notes on the dash.
func _build_radio(page: VBoxContainer) -> void:
	page.add_child(_lbl("RADIO — channel 2 · transcript (text placeholder, no voice)", 16, C_TEAL.lightened(0.4)))
	radio_lbl = _lbl("\n\n".join(vg.radio_lines), 20, C_KHAKI)
	page.add_child(radio_lbl)

## HACK: keypad, then the hold bar.
func _build_hack(page: VBoxContainer) -> void:
	page.add_child(_lbl("LIFT HACK — digit 1: lift-lobby floor sign (CAMERAS) · digit 2: floor on the sticky note (RADIO) · digit 3: live breakers on the lift bus (POWER). Wrong digit resets.", 17))
	code_lbl = _lbl("_ _ _", 40, Color.WHITE)
	page.add_child(code_lbl)
	var pad := GridContainer.new()
	pad.columns = 9
	pad.add_theme_constant_override("h_separation", 6)
	page.add_child(pad)
	for d in range(1, 10):
		var b := _btn(str(d), _digit.bind(d), 24)
		b.custom_minimum_size = Vector2(60, 50)
		pad.add_child(b)
	page.add_child(_lbl("HOLD: press and keep holding while the marker is in the green, let go before it leaves (Space works too). Leave it 8 s and the lift slips.", 16))
	var barbox := Control.new()
	barbox.custom_minimum_size = Vector2(900, 46)
	page.add_child(barbox)
	hold_bar = ColorRect.new()
	hold_bar.color = Color(0.18, 0.2, 0.2)
	hold_bar.size = Vector2(900, 46)
	barbox.add_child(hold_bar)
	hold_green = ColorRect.new()
	hold_green.color = C_GREEN.darkened(0.2)
	barbox.add_child(hold_green)
	hold_marker = ColorRect.new()
	hold_marker.color = C_ORANGE
	hold_marker.size = Vector2(10, 58)
	barbox.add_child(hold_marker)
	var hb := _btn("HOLD", func(): pass, 24)
	hb.button_down.connect(func(): vg.hold_down())
	hb.button_up.connect(func(): vg.hold_up())
	hb.custom_minimum_size = Vector2(200, 56)
	page.add_child(hb)
	hold_lbl = _lbl("", 18, C_KHAKI)
	page.add_child(hold_lbl)

func _digit(d: int) -> void:
	vg.press_digit(d)

## DOOR: rebuild the order, then confirm/refuse the agent's mosaic read-backs.
func _build_door(page: VBoxContainer) -> void:
	page.add_child(_lbl("DOOR — 1) Rebuild the 6-symbol order from the RADIO + camera stills (one is left over). Wrong symbol: -0:10.", 17))
	var slots := HBoxContainer.new()
	slots.add_theme_constant_override("separation", 6)
	page.add_child(slots)
	for i in 6:
		var p := _panel()
		p.custom_minimum_size = Vector2(150, 64)
		var l := _lbl("%d\n—" % (i + 1), 15, Color.WHITE)
		p.add_child(l)
		slots.add_child(p)
		slot_lbls.append(l)
	var cands := HBoxContainer.new()
	cands.add_theme_constant_override("separation", 6)
	page.add_child(cands)
	for id in vg.candidates:
		var b := _btn(vg.sym_name(id), _place.bind(id), 15)
		cands.add_child(b)
		cand_btns[id] = b
	page.add_child(_lbl("2) MOSAIC — only you see the finished picture. Check each read-back: CONFIRM or REFUSE.", 17))
	var pic := GridContainer.new()
	pic.columns = 3
	pic.add_theme_constant_override("h_separation", 6)
	pic.add_theme_constant_override("v_separation", 6)
	page.add_child(pic)
	var key: Dictionary = vg.door.partner_view["piece_key"]
	var by_cell := {}
	for g in key:
		by_cell[key[g]] = g
	for c in 6:
		var p := _panel()
		p.custom_minimum_size = Vector2(300, 56)
		var l := _lbl("%s: %s\npiece: %s" % [DoorData.SLOT_NAMES[c], DoorData.CELL_NAMES[c], DoorData.GLYPHS[by_cell[c]]], 15, C_KHAKI)
		p.add_child(l)
		pic.add_child(p)
		mosaic_lbls.append(l)
	rb_lbl = _lbl("", 20, Color.WHITE)
	rb_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(rb_lbl)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	page.add_child(row)
	row.add_child(_btn("CONFIRM", func(): vg.answer(true), 22))
	row.add_child(_btn("REFUSE", func(): vg.answer(false), 22))

func _place(id: String) -> void:
	vg.place_symbol(id)

# ---------------------------------------------------------------- per frame
func _process(delta: float) -> void:
	if vg == null:
		return
	if boot == null or not boot.get("testing"):
		vg.tick(delta)
	refresh()
	cam_t += delta
	if cam_t >= 1.0 and screen == "CAMERAS":
		cam_t = 0.0
		for v in cam_views:
			v.render_target_update_mode = SubViewport.UPDATE_ONCE

func refresh() -> void:
	var t := int(ceil(vg.time_left))
	timer_lbl.text = "%d:%02d" % [t / 60, t % 60]
	timer_lbl.add_theme_color_override("font_color", C_RED if vg.time_left < 60 else Color.WHITE)
	obj_lbl.text = vg.objective()
	var tail: Array = vg.log_lines.slice(maxi(0, vg.log_lines.size() - 5))
	log_lbl.text = "\n".join(tail)
	for b in vent_rows:
		b.disabled = vg.state != VanGame.S.VENTS
	var e := ""
	for i in 3:
		e += (str(vg.entered[i]) if i < vg.entered.size() else "_") + " "
	code_lbl.text = e
	var w := hold_bar.size.x
	hold_green.position = Vector2(vg.green.x * w, 0)
	hold_green.size = Vector2((vg.green.y - vg.green.x) * w, hold_bar.size.y)
	hold_marker.position = Vector2(vg.marker * w - 5, -6)
	hold_lbl.text = "Holds %d/%d · groans %d%s" % [vg.holds_done, vg.HOLDS_NEEDED, vg.groans,
		"" if vg.state == VanGame.S.HACK_HOLD else "  (locked until the code is in)"]
	for i in 6:
		slot_lbls[i].text = "%d\n%s" % [i + 1, vg.sym_name(vg.placed[i]) if vg.placed[i] != "" else "—"]
	for id in cand_btns:
		cand_btns[id].disabled = vg.state != VanGame.S.DOOR_ORDER or id in vg.placed
	rb_lbl.text = vg.readback_text() if vg.state == VanGame.S.DOOR_MOSAIC else ""
	if vg.state == VanGame.S.COMPLETE or vg.state == VanGame.S.FAILED:
		end_lbl.visible = true
		end_lbl.text = "LAST WEEK" if vg.state == VanGame.S.COMPLETE else "SIGNAL LOST\nR to restart"

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and not ev.echo:
		var k: int = ev.keycode
		if k == KEY_SPACE:
			if ev.pressed:
				vg.hold_down()
			else:
				vg.hold_up()
		elif ev.pressed and k >= KEY_1 and k <= KEY_9 and screen == "HACK":
			vg.press_digit(k - KEY_0)
		elif ev.pressed and k == KEY_R and boot and boot.has_method("restart_van"):
			boot.restart_van()
