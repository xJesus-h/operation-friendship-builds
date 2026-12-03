extends Control
## VAN operator's computer (V6, thin client): menu bar (CAMERAS / VENTS / HACK / DOOR / MOSAIC / RADIO),
## one screen at a time, the SHARED timer (host's clock), objective, event log from the host.
## Shows ONLY partner_view + the host snapshot. Every button is a request to the host.
## Mouse driven; Space = HOLD the lift brake, 1-9 = keypad (HACK), P = ping, R = restart when it's over.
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
const TREND_P := ["▼ falling", "▶ steady", "▲ rising"]
const TREND_S := ["▼ clearing", "▶ steady", "▲ RISING"]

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
var vent_rows: Array = []        # one Label row per telemetry line
var vent_calls := {}             # serial -> CALL button (solo only)
var vent_status: Label
var note_lbl: Label
var code_lbl: Label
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
	page.add_child(_lbl("CCTV — LIVE from the agent's facility. Low resolution: you can see where he is and what happens, not the small print — he reads that to you.", 15, C_TEAL.lightened(0.4)))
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

## VENTS: telemetry by SERIAL only (12 lines, some in other rooms). Burst = pressure FALLING + steam RISING.
func _build_vents(page: VBoxContainer) -> void:
	page.add_child(_lbl("LINE TELEMETRY — lines are listed by SERIAL only, and some are in other rooms. A burst line shows pressure FALLING and steam RISING. The agent can read the serial stencilled on each of his 9 vents; he shuts the vent (keys 1-9). Wrong vent: water surges, -0:05.", 16))
	var grid := GridContainer.new()
	grid.columns = 4 if vg.solo else 3
	grid.add_theme_constant_override("h_separation", 34)
	grid.add_theme_constant_override("v_separation", 2)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)
	scroll.add_child(grid)
	var heads := ["SERIAL", "PRESSURE", "STEAM"]
	if vg.solo:
		heads.append("")
	for h in heads:
		grid.add_child(_lbl(h, 16, C_TEAL.lightened(0.4)))
	for r in vg.view["vents"]["rows"]:
		grid.add_child(_lbl(r["serial"], 18, Color.WHITE))
		grid.add_child(_lbl("%d kPa %s" % [r["kpa"], TREND_P[r["p_trend"] + 1]], 16, C_ORANGE if r["p_trend"] < 0 else C_KHAKI))
		grid.add_child(_lbl("%d %% %s" % [r["steam"], TREND_S[r["s_trend"] + 1]], 16, C_ORANGE if r["s_trend"] > 0 else C_KHAKI))
		vent_rows.append(r["serial"])
		if vg.solo:
			var b := _btn("CALL", vg.call_vent.bind(r["serial"]), 14)
			grid.add_child(b)
			vent_calls[r["serial"]] = b
	vent_status = _lbl("", 18, C_ORANGE)
	page.add_child(vent_status)
	if vg.solo:
		page.add_child(_lbl("SOLO: the scripted agent reads his serials on the RADIO. CALL = tell him which line to shut.", 15, C_TEAL.lightened(0.4)))

## HACK: the sticky note, the keypad (3 digits, checked as a whole), then the lift brake.
func _build_hack(page: VBoxContainer) -> void:
	var note := _panel()
	note.add_theme_stylebox_override("panel", _box(Color(0.95, 0.85, 0.35), 3))
	page.add_child(note)
	note_lbl = _lbl(DoorData.note_text(vg.view) + "\n(tags on the breaker panel: L = LIFT · P = PUMP · F = FAN — the agent can see the panel, you can't)", 20, Color.BLACK)
	note.add_child(note_lbl)
	code_lbl = _lbl("_ _ _", 40, Color.WHITE)
	page.add_child(code_lbl)
	var pad := GridContainer.new()
	pad.columns = 10
	pad.add_theme_constant_override("h_separation", 6)
	page.add_child(pad)
	for d in range(0, 10):
		var b := _btn(str(d), vg.digit.bind(d), 24)
		b.custom_minimum_size = Vector2(60, 50)
		pad.add_child(b)
	page.add_child(_lbl("LIFT BRAKE: hold to raise the pressure, let go to bleed it. The lift is HELD only while the marker is in the green. Over the top = the brake burns out. Space works too.", 16))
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

## MOSAIC: the finished picture + which glyph belongs in each hole. Only the agent sees his frame + pieces.
func _build_mosaic(page: VBoxContainer) -> void:
	page.add_child(_lbl("MOSAIC — %s. The agent has six face-down pieces (a coloured glyph on each; pairs share a colour) and a frame with six holes. He describes a glyph, you tell him which hole. Wrong hole: -0:05." % DoorData.PICTURES[vg.view["picture"]].to_upper(), 16))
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
	page.add_child(_lbl("RADIO — two players: talk over your own voice chat (no in-game voice). Solo: the scripted agent's transcript (text placeholder).", 16, C_TEAL.lightened(0.4)))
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
	vent_status.text = "LINE SEALED — water stopping." if sn.get("vent_shut", false) else \
		("Wrong vents shut: %d" % sn.get("wrong_vents", 0) if sn.get("wrong_vents", 0) > 0 else "")
	for s in vent_calls:
		vent_calls[s].disabled = st != "VENTS"
	# hack
	var typed: Array = sn.get("code_in", [])
	var e := ""
	for i in 3:
		e += (str(typed[i]) if i < typed.size() else "_") + " "
	code_lbl.text = "ACCEPTED" if sn.get("code_ok", false) else e
	var lp: float = sn.get("lift_p", 0.0)
	hold_marker.position = Vector2(clamp(lp, 0.0, 1.0) * hold_bar.size.x - 5, -6)
	if sn.get("jammed", false):
		hold_lbl.text = "LIFT JAMMED by the agent — you can let go."
	elif not sn.get("code_ok", false):
		hold_lbl.text = "Brake locked until the code is in."
	else:
		hold_lbl.text = "%s · groans %d · route: %s" % ["LIFT HELD" if sn.get("lift_held", false) else "SLIPPING",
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

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and not ev.echo:
		var k: int = ev.keycode
		if k == KEY_SPACE:
			vg.hold(ev.pressed)
		elif ev.pressed and k >= KEY_0 and k <= KEY_9 and screen == "HACK":
			vg.digit(k - KEY_0)
		elif ev.pressed and k == KEY_P:
			vg.ping()
		elif ev.pressed and k == KEY_R and vg.st() in ["COMPLETE", "FAILED"]:
			if vg.solo and boot and boot.has_method("restart_van"):
				boot.restart_van()
			else:
				vg.request("restart")
