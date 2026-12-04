extends Control
## Start menu + two-player LOBBY with character selection (V6). Cel look = van_ui.gd: dark teal panels,
## black borders, rusty orange accents.
##   MAIN:  PLAY TOGETHER (ONLINE: HOST ONLINE / JOIN ONLINE + room code; LAN: HOST LAN LOBBY / JOIN BY IP) · PLAY SOLO (AGENT / VAN OPERATOR) · QUIT
##   LOBBY: host address, two player slots (names, link status), two character cards with live 3D
##          turntables (click to claim), READY, START (host). Everything drawn from lobby.st (lobby.gd).
## The menu never decides anything: it calls boot (host / join / start / leave) and lobby.act().

const C_BG := Color(0.05, 0.065, 0.07)
const C_PANEL := Color(0.11, 0.16, 0.17)
const C_TEAL := Color(0.25, 0.47, 0.5)
const C_ORANGE := Color(0.9, 0.5, 0.18)
const C_KHAKI := Color(0.72, 0.68, 0.52)
const C_GREEN := Color(0.35, 0.78, 0.4)
const C_RED := Color(0.85, 0.25, 0.18)
const C_TEXT := Color(0.92, 0.9, 0.82)
const CARDS := [
	["agent", "AGENT — inside", "res://art/meshy/soldier_meshy.glb",
		"SEE: the facility up close, first person — the pouring vent, gauges, breakers, plates, the glyph pieces.\nDO: move, lift, turn, press, place. Read out what you see; the game runs on your PC."],
	["van", "VAN OPERATOR — outside", "res://art/meshy/operator_meshy.glb",
		"SEE: live CCTV, the pipe map, the breaker wiring, the door order, the mosaic picture.\nDO: tell the agent what to do, run the pumps, hold the lift brake."],
]

var boot: Node
var lobby: Node
var pages := {}                  # name -> Control (one visible at a time)
var main_msg: Label
var ip_edit: LineEdit
var code_edit: LineEdit
var wait_lbl: Label
# lobby widgets
var addr_lbl: Label
var addr_sub: Label
var status_lbl: Label
var slot_name: Array = []        # [Label/LineEdit, Label/LineEdit]
var slot_state: Array = []       # link status line per slot
var slot_role: Array = []        # role + ready line per slot
var slot_box: Array = []
var name_edit: LineEdit
var card_box := {}               # role -> PanelContainer
var card_claim := {}             # role -> Label
var previews: Array = []         # [pivot, AnimationPlayer, anim name]
var ready_btn: Button
var start_btn: Button
var note_lbl: Label
var anim_t := 0.0

func setup(owner_boot: Node) -> void:
	boot = owner_boot
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = C_BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var stripe := ColorRect.new()          # a rusty band along the top, like a hazard strip on the van
	stripe.color = C_ORANGE.darkened(0.35)
	stripe.set_anchors_preset(Control.PRESET_TOP_WIDE)
	stripe.offset_bottom = 6
	add_child(stripe)
	_build_main()
	_build_wait()

# ---------------------------------------------------------------- styling (same helpers as van_ui.gd)
func _box(col: Color, border := 3, bcol := Color.BLACK) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = col
	s.border_color = bcol
	s.set_border_width_all(border)
	s.set_content_margin_all(10)
	return s

func _lbl(t: String, size := 18, col := C_KHAKI) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _btn(t: String, cb: Callable, size := 22, w := 0.0) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(w, 50)
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", C_TEXT)
	b.add_theme_color_override("font_hover_color", C_ORANGE)
	b.add_theme_color_override("font_disabled_color", Color(0.45, 0.45, 0.42))
	b.add_theme_stylebox_override("normal", _box(C_TEAL.darkened(0.35)))
	b.add_theme_stylebox_override("hover", _box(C_TEAL.darkened(0.15)))
	b.add_theme_stylebox_override("pressed", _box(C_ORANGE.darkened(0.3)))
	b.add_theme_stylebox_override("disabled", _box(Color(0.15, 0.15, 0.15)))
	b.pressed.connect(cb)
	return b

func _edit(t: String, w := 0.0) -> LineEdit:
	var e := LineEdit.new()
	e.text = t
	e.custom_minimum_size = Vector2(w, 44)
	e.add_theme_font_size_override("font_size", 22)
	e.add_theme_color_override("font_color", Color.WHITE)
	e.add_theme_stylebox_override("normal", _box(Color(0.03, 0.04, 0.045), 3))
	e.add_theme_stylebox_override("focus", _box(Color(0.03, 0.04, 0.045), 3, C_ORANGE))
	return e

func _panel(col := C_PANEL) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box(col, 4))
	return p

func _page(page_name: String) -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	pages[page_name] = c
	return c

func _show(page_name: String) -> void:
	for k in pages:
		pages[k].visible = k == page_name
	set_process(page_name == "lobby")

# ---------------------------------------------------------------- main menu
func _build_main() -> void:
	var page := _page("main")
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	col.set_anchors_preset(Control.PRESET_CENTER)
	col.custom_minimum_size = Vector2(600, 0)
	col.grow_horizontal = Control.GROW_DIRECTION_BOTH
	col.grow_vertical = Control.GROW_DIRECTION_BOTH
	page.add_child(col)
	var t := _lbl("OPERATION FRIENDSHIP", 50, C_ORANGE)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(t)
	var st := _lbl("MISSION 1  ·  two-player co-op: one inside, one in the van", 18, C_KHAKI)
	st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(st)
	var p := _panel()
	col.add_child(p)
	var stack := VBoxContainer.new()
	p.add_child(stack)
	# three sub-pages inside the panel: root / together / solo
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	stack.add_child(root)
	var together := VBoxContainer.new()
	together.add_theme_constant_override("separation", 10)
	stack.add_child(together)
	var solo := VBoxContainer.new()
	solo.add_theme_constant_override("separation", 10)
	stack.add_child(solo)
	main_msg = _lbl("", 18, C_ORANGE)
	main_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	main_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var show_sub := func(which: Control):
		for c in [root, together, solo]:
			c.visible = c == which
		main_msg.text = ""
	root.add_child(_btn("PLAY TOGETHER", func(): show_sub.call(together), 26))
	root.add_child(_btn("PLAY SOLO", func(): show_sub.call(solo), 26))
	root.add_child(_btn("QUIT", func(): get_tree().quit(), 26))
	together.add_child(_lbl("PLAY TOGETHER — talk over your own voice chat.", 18, C_TEAL.lightened(0.4)))
	# ONLINE (default): different networks, no router setup — the relay pairs the two by a room code
	together.add_child(_btn("HOST ONLINE  (get a room code)", func(): boot.lobby_host("", true)))
	var orow := HBoxContainer.new()
	orow.add_theme_constant_override("separation", 8)
	together.add_child(orow)
	code_edit = _edit(boot.cfg_get("last_code", ""))
	code_edit.placeholder_text = "friend's room code, e.g. K7Q2XP"
	code_edit.max_length = 6
	code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_edit.text_submitted.connect(func(s): boot.lobby_join_online(s))
	orow.add_child(code_edit)
	orow.add_child(_btn("JOIN ONLINE", func(): boot.lobby_join_online(code_edit.text), 22, 220))
	together.add_child(_lbl("— or on the same network (LAN) —", 15, C_KHAKI))
	together.add_child(_btn("HOST LAN LOBBY", func(): boot.lobby_host(), 18))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	together.add_child(row)
	ip_edit = _edit(boot.cfg_get("last_ip", "127.0.0.1"))
	ip_edit.placeholder_text = "host's IP, e.g. 192.168.1.20"
	ip_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ip_edit.text_submitted.connect(func(s): boot.lobby_join(s))
	row.add_child(ip_edit)
	row.add_child(_btn("JOIN BY IP", func(): boot.lobby_join(ip_edit.text), 18, 220))
	together.add_child(_lbl("Same PC: 127.0.0.1. Either player can pick either character.", 15, C_KHAKI))
	together.add_child(_btn("BACK", func(): show_sub.call(root), 18))
	solo.add_child(_lbl("PLAY SOLO — the other side is played by the computer.", 18, C_TEAL.lightened(0.4)))
	solo.add_child(_btn("AGENT  (bot van operator)", func(): boot.solo("agent")))
	solo.add_child(_btn("VAN OPERATOR  (simulated agent)", func(): boot.solo("van")))
	solo.add_child(_btn("BACK", func(): show_sub.call(root), 18))
	show_sub.call(root)
	col.add_child(main_msg)

func show_main(msg := "") -> void:
	lobby = null
	_show("main")
	main_msg.text = msg

# ---------------------------------------------------------------- wait screen ("Swapping roles…")
func _build_wait() -> void:
	var page := _page("wait")
	wait_lbl = _lbl("", 34, C_ORANGE)
	wait_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	wait_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wait_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	wait_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(wait_lbl)

func show_wait(text: String) -> void:
	wait_lbl.text = text
	_show("wait")

# ---------------------------------------------------------------- lobby
func show_lobby(l: Node, msg := "") -> void:
	if lobby != l:
		if pages.has("lobby"):
			pages["lobby"].queue_free()
			pages.erase("lobby")
		lobby = l
		_build_lobby()
		lobby.changed.connect(refresh)
		lobby.note.connect(func(t): note_lbl.text = t)
	_show("lobby")
	note_lbl.text = msg
	refresh()

func _build_lobby() -> void:
	slot_name.clear()
	slot_state.clear()
	slot_role.clear()
	slot_box.clear()
	card_box.clear()
	card_claim.clear()
	previews.clear()
	var page := _page("lobby")
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 18
	root.offset_right = -18
	root.offset_top = 16
	root.offset_bottom = -14
	root.add_theme_constant_override("separation", 10)
	page.add_child(root)
	# header: title + the address the friend types, big
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	root.add_child(head)
	var tcol := VBoxContainer.new()
	tcol.add_theme_constant_override("separation", 0)
	head.add_child(tcol)
	tcol.add_child(_lbl("LOBBY", 40, C_ORANGE))
	status_lbl = _lbl("", 17, C_KHAKI)
	tcol.add_child(status_lbl)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	var ap := _panel(Color(0.03, 0.04, 0.045))
	head.add_child(ap)
	var acol := VBoxContainer.new()
	acol.add_theme_constant_override("separation", 0)
	ap.add_child(acol)
	addr_sub = _lbl("", 15, C_TEAL.lightened(0.4))
	acol.add_child(addr_sub)
	addr_lbl = _lbl("", 38, Color.WHITE)
	acol.add_child(addr_lbl)
	# body: player slots (left) + character cards
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	root.add_child(body)
	var slots := VBoxContainer.new()
	slots.custom_minimum_size = Vector2(300, 0)
	slots.add_theme_constant_override("separation", 14)
	body.add_child(slots)
	for i in 2:
		var p := _panel()
		p.size_flags_vertical = Control.SIZE_EXPAND_FILL
		slots.add_child(p)
		slot_box.append(p)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		p.add_child(v)
		var you: bool = i == lobby.me
		v.add_child(_lbl(("PLAYER %d · %s" % [i + 1, "HOST" if i == 0 else "GUEST"]) + ("  (you)" if you else ""), 16, C_TEAL.lightened(0.4)))
		if you:
			name_edit = _edit(lobby.st["names"][i])
			name_edit.max_length = 16
			name_edit.placeholder_text = "your name"
			name_edit.text_changed.connect(func(s): lobby.act("name", s))
			name_edit.text_submitted.connect(func(s): _save_name(s); name_edit.release_focus())
			name_edit.focus_exited.connect(func(): _save_name(name_edit.text))
			v.add_child(name_edit)
			slot_name.append(name_edit)
		else:
			var nl := _lbl("", 26, Color.WHITE)
			nl.custom_minimum_size = Vector2(0, 44)
			nl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			v.add_child(nl)
			slot_name.append(nl)
		var s1 := _lbl("", 18, C_GREEN)
		v.add_child(s1)
		slot_state.append(s1)
		var s2 := _lbl("", 20, C_ORANGE)
		v.add_child(s2)
		slot_role.append(s2)
	for c in CARDS:
		body.add_child(_card(c[0], c[1], c[2], c[3]))
	# bottom bar
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 12)
	root.add_child(bar)
	bar.add_child(_btn("LEAVE", func(): boot.lobby_leave(), 20, 150))
	note_lbl = _lbl("", 18, C_ORANGE)
	note_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(note_lbl)
	ready_btn = _btn("READY", func(): lobby.act("ready", not lobby.st["ready"][lobby.me]), 22, 200)
	bar.add_child(ready_btn)
	start_btn = _btn("START", func(): boot.lobby_start(), 24, 200)
	start_btn.visible = lobby.is_host()
	bar.add_child(start_btn)

func _save_name(s: String) -> void:
	boot.cfg_set("name", lobby.clean_name(s, lobby.me))

## One character card: title, live turntable preview, what you see / do, claim state. Click = claim.
func _card(role: String, title: String, mesh_path: String, desc: String) -> Control:
	var p := _panel()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	p.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			lobby.act("claim", role))
	p.mouse_entered.connect(func(): _card_style(role, true))
	p.mouse_exited.connect(func(): _card_style(role, false))
	card_box[role] = p
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)
	v.add_child(_lbl(title, 26, C_ORANGE))
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.custom_minimum_size = Vector2(0, 250)
	svc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(svc)
	svc.add_child(_preview(mesh_path))
	var d := _lbl(desc, 15, C_TEXT)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.custom_minimum_size = Vector2(300, 0)
	v.add_child(d)
	var cl := _lbl("", 20, C_KHAKI)
	cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(cl)
	card_claim[role] = cl
	return p

func _card_style(role: String, hover: bool) -> void:
	if lobby == null or not card_box.has(role):
		return
	var who: int = lobby.role_owner(role)
	var bc := Color.BLACK
	if who == lobby.me:
		bc = C_ORANGE
	elif who >= 0:
		bc = C_TEAL
	elif hover:
		bc = C_KHAKI
	var bgc := C_PANEL.lightened(0.06) if hover and who < 0 else C_PANEL
	(card_box[role] as PanelContainer).add_theme_stylebox_override("panel", _box(bgc, 5 if who >= 0 else 4, bc))

## Live 3D turntable of the character, cel look (toon + black outline, as cutscene.gd).
func _preview(path: String) -> SubViewport:
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.size = Vector2i(420, 260)
	vp.msaa_3d = Viewport.MSAA_2X
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.07, 0.1, 0.11)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.6, 0.62)
	e.ambient_light_energy = 0.7
	env.environment = e
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.7, 0.6, 0)
	sun.light_energy = 1.3
	vp.add_child(sun)
	var rim := DirectionalLight3D.new()
	rim.rotation = Vector3(-0.3, PI + 0.4, 0)
	rim.light_color = C_ORANGE
	rim.light_energy = 0.6
	vp.add_child(rim)
	var floor_disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.55
	cyl.bottom_radius = 0.55
	cyl.height = 0.04
	floor_disc.mesh = cyl
	floor_disc.position.y = -0.02
	var fm := StandardMaterial3D.new()
	fm.albedo_color = C_TEAL.darkened(0.45)
	fm.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	floor_disc.material_override = fm
	vp.add_child(floor_disc)
	var cam := Camera3D.new()
	cam.fov = 30
	cam.position = Vector3(0, 1.0, 4.0)
	cam.rotation.x = -0.06
	vp.add_child(cam)
	var pivot := Node3D.new()
	vp.add_child(pivot)
	if ResourceLoader.exists(path):
		var model: Node3D = (load(path) as PackedScene).instantiate()
		pivot.add_child(model)
		_toon(model)
		var aps := model.find_children("*", "AnimationPlayer", true, false)
		if not aps.is_empty():
			var ap: AnimationPlayer = aps[0]
			var pick := ""
			for a in ap.get_animation_list():
				if "alk" in String(a):
					pick = a
			if pick != "":
				ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
				ap.play(pick)
				previews.append([pivot, ap, pick])
				return vp
		previews.append([pivot, null, ""])
	return vp

static func _toon(n: Node) -> void:
	if n is MeshInstance3D:
		var mi: MeshInstance3D = n
		for si in mi.mesh.get_surface_count():
			var src := mi.get_active_material(si) as BaseMaterial3D
			var m := StandardMaterial3D.new()
			m.albedo_texture = src.albedo_texture if src else null
			m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
			m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
			m.roughness = 1.0
			var o := StandardMaterial3D.new()
			o.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			o.albedo_color = Color.BLACK
			o.cull_mode = BaseMaterial3D.CULL_FRONT
			o.grow = true
			o.grow_amount = 0.008
			m.next_pass = o
			mi.set_surface_override_material(si, m)
	for c in n.get_children():
		_toon(c)

func _process(delta: float) -> void:
	anim_t += delta
	for pv in previews:
		(pv[0] as Node3D).rotation.y = anim_t * 0.45
		var ap: AnimationPlayer = pv[1]
		if ap:
			var alen: float = ap.get_animation(pv[2]).length
			ap.seek(fmod(anim_t * 0.5, alen), true)     # slow walk cycle, in place

func refresh() -> void:
	if lobby == null or not is_instance_valid(lobby) or addr_lbl == null:
		return
	var st: Dictionary = lobby.st
	var host: bool = lobby.is_host()
	var online: bool = st.get("online", false)
	if online:
		addr_lbl.text = st["code"] if st["code"] != "" else "······"
		addr_sub.text = "ROOM CODE — YOUR FRIEND TYPES THIS" if host else "ONLINE ROOM"
	else:
		addr_lbl.text = "%s : %d" % [st["ip"], st["port"]]
		addr_sub.text = "YOUR FRIEND TYPES THIS TO JOIN" if host else "CONNECTED TO THE HOST AT"
	if host and online and st["code"] == "":
		status_lbl.text = "Opening an online room…"
	elif host:
		status_lbl.text = "Your friend is in. Pick your characters." if st["guest_in"] else "Lobby open — waiting for your friend to join…"
	else:
		status_lbl.text = "In the lobby. Pick your characters." if boot.link and boot.link.connected() else "Connecting…"
	for i in 2:
		var present: bool = i == 0 or st["guest_in"]
		var nm = slot_name[i]
		if nm is LineEdit:
			if not nm.has_focus():
				nm.text = st["names"][i]
		else:
			(nm as Label).text = st["names"][i] if present else "—"
		(slot_state[i] as Label).text = ("● connected" if present else "waiting…")
		(slot_state[i] as Label).add_theme_color_override("font_color", C_GREEN if present else C_KHAKI)
		var role: String = st["roles"][i]
		var rt := "no character yet"
		if role != "":
			rt = ("AGENT" if role == "agent" else "VAN OPERATOR") + ("   ✔ READY" if st["ready"][i] else "   not ready")
		(slot_role[i] as Label).text = rt if present else ""
		(slot_role[i] as Label).add_theme_color_override("font_color", C_GREEN if st["ready"][i] else C_ORANGE)
	for c in CARDS:
		var role: String = c[0]
		var who: int = lobby.role_owner(role)
		var cl: Label = card_claim[role]
		if who < 0:
			cl.text = "CLICK TO CLAIM"
			cl.add_theme_color_override("font_color", C_KHAKI)
		elif who == lobby.me:
			cl.text = "YOURS — click to let go"
			cl.add_theme_color_override("font_color", C_ORANGE)
		else:
			cl.text = "TAKEN BY %s" % st["names"][who]
			cl.add_theme_color_override("font_color", C_TEAL.lightened(0.4))
		_card_style(role, false)
	var mine: bool = st["ready"][lobby.me]
	ready_btn.text = "✔ READY" if mine else "READY"
	ready_btn.add_theme_color_override("font_color", C_GREEN if mine else C_TEXT)
	ready_btn.disabled = st["roles"][lobby.me] == ""
	start_btn.disabled = not lobby.can_start()
	if not host and note_lbl.text == "" and lobby.can_start():
		note_lbl.text = "Both ready — waiting for the host to press START."
