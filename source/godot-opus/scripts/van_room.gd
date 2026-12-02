extends Node3D
## Operation Friendship - the surveillance van interior (Player 2's "special place").
## Painted-comic look: flat toon colours, grown black outlines, teal metal, rusty orange accents.

const AIM := {"neck": ["Neck", "Head"], "arm_L": ["LeftArm", "LeftForeArm"], "fore_L": ["LeftForeArm", "LeftHand"],
	"arm_R": ["RightArm", "RightForeArm"], "fore_R": ["RightForeArm", "RightHand"],
	"thigh_L": ["LeftUpLeg", "LeftLeg"], "shin_L": ["LeftLeg", "LeftFoot"],
	"thigh_R": ["RightUpLeg", "RightLeg"], "shin_R": ["RightLeg", "RightFoot"]}
## Bone directions in the body's own space (+Y up, +Z her front, +X her left).
const POSE_SIT := {"neck": Vector3(0, 0.95, 0.3),
	"arm_L": Vector3(0.25, -0.6, 0.75), "fore_L": Vector3(0.1, -0.25, 1),
	"arm_R": Vector3(-0.25, -0.6, 0.75), "fore_R": Vector3(-0.1, -0.25, 1),
	"thigh_L": Vector3(0, -0.05, 1), "shin_L": Vector3(0, -1, 0.1),
	"thigh_R": Vector3(0, -0.05, 1), "shin_R": Vector3(0, -1, 0.1)}

const TEAL := Color(0.16, 0.36, 0.42)
const TEAL_DARK := Color(0.08, 0.19, 0.24)
const RUST := Color(0.78, 0.36, 0.12)
const RUBBER := Color(0.07, 0.08, 0.09)
const GRIME := Color(0.045, 0.065, 0.065)
const GUNMETAL := Color(0.1, 0.11, 0.13)
const SCREEN_Y := 1.12
const SCREEN_Z := -0.8
const SCREEN_W := 0.62
const SCREEN_H := 0.34875

var cam: Camera3D
var cam_tiles: Array = []         # the 4 CCTV tiles on the left monitor
var operator: Node3D
var screen_vp: SubViewport

var skel: Skeleton3D
var bones: Dictionary = {}
var to_skel: Basis = Basis.IDENTITY
var _spine: int = -1
var _head: int = -1
var _time: float = 0.0
var _mats: Dictionary = {}
var _led_mats: Array[StandardMaterial3D] = []
var _led_cols: Array[Color] = []
var _led_rate: Array[float] = []
var _last_size: Vector3 = Vector3.ONE


# ---------------------------------------------------------------- materials / helpers
func _outline(grow: float) -> StandardMaterial3D:
	var key := "o%.4f" % grow
	if _mats.has(key):
		return _mats[key]
	var o := StandardMaterial3D.new()
	o.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	o.albedo_color = Color.BLACK
	o.cull_mode = BaseMaterial3D.CULL_FRONT
	o.grow = true
	o.grow_amount = grow
	_mats[key] = o
	return o


func mat(col: Color, glow := 0.0, outline := true) -> StandardMaterial3D:
	var key := "%s|%.2f|%s" % [col.to_html(), glow, outline]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.roughness = 1.0
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = glow
	if outline:
		m.next_pass = _outline(0.012)
	_mats[key] = m
	return m


func flat(col: Color) -> StandardMaterial3D:
	var key := "f" + col.to_html()
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	_mats[key] = m
	return m


func box(pos: Vector3, sz: Vector3, col: Color, parent: Node3D = null, glow := 0.0, outline := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat(col, glow, outline)
	mi.position = pos
	(parent if parent else self).add_child(mi)
	return mi


## Flat unshaded box (screens, glows, schematic lines). No outline.
func fbox(pos: Vector3, sz: Vector3, col: Color, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = flat(col)
	mi.position = pos
	(parent if parent else self).add_child(mi)
	return mi


func cyl(pos: Vector3, r: float, h: float, col: Color, parent: Node3D = null, glow := 0.0, r_top := -1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.bottom_radius = r
	cm.top_radius = r if r_top < 0.0 else r_top
	cm.height = h
	cm.radial_segments = 12
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat(col, glow, true)
	mi.position = pos
	(parent if parent else self).add_child(mi)
	return mi


func label(text: String, pos: Vector3, px: int, col: Color, parent: Node3D) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = px
	l.pixel_size = 0.0005
	l.modulate = col
	l.outline_size = 0
	l.position = pos
	parent.add_child(l)
	return l


## Small blinking light with its own material (animated in _process).
func led(pos: Vector3, col: Color, rate: float, parent: Node3D, sz := 0.012) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(sz, sz, 0.004)
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	_led_mats.append(m)
	_led_cols.append(col)
	_led_rate.append(rate)


func omni(pos: Vector3, col: Color, energy: float, rng: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	l.shadow_enabled = false
	add_child(l)
	return l


func _toon(n: Node, grow: float) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var mi := n as MeshInstance3D
		for si in mi.mesh.get_surface_count():
			var src := mi.get_active_material(si) as BaseMaterial3D
			var m := StandardMaterial3D.new()
			if src:
				m.albedo_texture = src.albedo_texture
				m.albedo_color = src.albedo_color
			m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
			m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
			m.roughness = 1.0
			m.next_pass = _outline(grow)
			mi.set_surface_override_material(si, m)
	for c in n.get_children():
		_toon(c, grow)


func _collect_aabb(n: Node, xf: Transform3D, out: Array[AABB]) -> void:
	var t := xf
	if n is Node3D:
		t = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		out.append(t * (n as MeshInstance3D).get_aabb())
	for c in n.get_children():
		_collect_aabb(c, t, out)


# ---------------------------------------------------------------- hero props
## Loads res://art/meshy/van/<name>.glb scaled to height_m with its base on pos (toon + outline),
## or builds a primitive stand-in when the file is missing. Front of the prop = local +Z.
func asset(asset_name: String, pos: Vector3, rot_y: float, height_m: float) -> Node3D:
	var holder := Node3D.new()
	holder.name = asset_name
	holder.position = pos
	holder.rotation.y = rot_y
	add_child(holder)
	var path := "res://art/meshy/van/%s.glb" % asset_name
	if ResourceLoader.exists(path):
		var ps := load(path) as PackedScene
		var inst: Node3D = (ps.instantiate() as Node3D) if ps else null
		if inst:
			var boxes: Array[AABB] = []
			_collect_aabb(inst, inst.transform.affine_inverse(), boxes)
			if not boxes.is_empty():
				var bb := boxes[0]
				for b in boxes:
					bb = bb.merge(b)
				if bb.size.y > 0.0001:
					var s := height_m / bb.size.y
					var c := bb.get_center()
					inst.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * s), -Vector3(c.x, bb.position.y, c.z) * s)
					holder.add_child(inst)
					_toon(inst, 0.012 / s)
					_last_size = bb.size * s
					return holder
			inst.free()
	_last_size = _stand_in(asset_name, height_m, holder)
	return holder


func _stand_in(n: String, h: float, p: Node3D) -> Vector3:
	match n:
		"server_rack":
			box(Vector3(0, h * 0.5, 0), Vector3(0.6, h, 0.3), GUNMETAL, p)
			for i in 7:
				var y := 0.14 + float(i) * (h - 0.2) / 7.0
				var c := TEAL_DARK if i % 2 == 0 else Color(0.14, 0.15, 0.17)
				box(Vector3(0, y, 0.145), Vector3(0.52, (h - 0.2) / 7.0 - 0.03, 0.02), c, p)
				fbox(Vector3(0.12, y, 0.157), Vector3(0.2, 0.012, 0.002), Color(0.02, 0.03, 0.04), p)
			box(Vector3(-0.31, h * 0.6, 0.05), Vector3(0.02, 0.18, 0.04), RUST, p)
			box(Vector3(0.31, h * 0.6, 0.05), Vector3(0.02, 0.18, 0.04), RUST, p)
			return Vector3(0.6, h, 0.3)
		"office_chair":
			for i in 3:
				box(Vector3(0, 0.04, 0), Vector3(0.05, 0.04, 0.58), GUNMETAL, p).rotation.y = float(i) * PI / 3.0
			cyl(Vector3(0, 0.23, 0), 0.03, 0.36, Color(0.3, 0.32, 0.34), p)
			box(Vector3(0, 0.44, 0), Vector3(0.46, 0.08, 0.44), Color(0.13, 0.14, 0.17), p)
			box(Vector3(0, 0.58, -0.24), Vector3(0.06, 0.3, 0.04), GUNMETAL, p)
			box(Vector3(0, h - 0.27, -0.21), Vector3(0.42, 0.52, 0.07), Color(0.13, 0.14, 0.17), p)
			box(Vector3(0.1, h - 0.2, -0.172), Vector3(0.12, 0.06, 0.006), RUST, p, 0.0, false)
			for sx: float in [-1.0, 1.0]:
				box(Vector3(0.25 * sx, 0.56, -0.05), Vector3(0.03, 0.18, 0.03), GUNMETAL, p)
				box(Vector3(0.25 * sx, 0.66, 0), Vector3(0.05, 0.03, 0.24), Color(0.13, 0.14, 0.17), p)
			return Vector3(0.56, h, 0.56)
		"radio_unit":
			box(Vector3(0, h * 0.4, 0), Vector3(0.32, h * 0.8, 0.2), TEAL, p)
			fbox(Vector3(-0.07, h * 0.42, 0.101), Vector3(0.13, h
 * 0.4, 0.002), Color(0.02, 0.03, 0.04), p)
			for i in 3:
				cyl(Vector3(0.04 + float(i) * 0.045, h * 0.42, 0.105), 0.014, 0.012, GUNMETAL, p).rotation.x = PI / 2.0
			box(Vector3(0, h * 0.82, 0), Vector3(0.34, 0.02, 0.21), TEAL_DARK, p)
			cyl(Vector3(-0.13, h * 0.8 + 0.1, -0.06), 0.005, 0.2, GUNMETAL, p)
			return Vector3(0.34, h, 0.21)
		"monitor_rig":
			box(Vector3(0, 0.012, 0), Vector3(0.34, 0.024, 0.16), GUNMETAL, p)
			cyl(Vector3(0, h * 0.5, 0), 0.022, h, Color(0.3, 0.32, 0.34), p)
			box(Vector3(0, h * 0.6, 0.02), Vector3(1.5, 0.04, 0.03), GUNMETAL, p)
			return Vector3(1.5, h, 0.16)
		"equipment_case":
			box(Vector3(0, h * 0.5, 0), Vector3(0.6, h, 0.4), Color(0.12, 0.13, 0.15), p)
			box(Vector3(0, h * 0.72, 0), Vector3(0.62, 0.02, 0.42), GUNMETAL, p)
			for sx: float in [-1.0, 1.0]:
				box(Vector3(0.18 * sx, h * 0.72, 0.21), Vector3(0.05, 0.07, 0.015), RUST, p)
			box(Vector3(0, h * 0.5, 0.215), Vector3(0.16, 0.025, 0.02), GUNMETAL, p)
			return Vector3(0.62, h, 0.42)
		"toolbox":
			box(Vector3(0, h * 0.35, 0), Vector3(0.45, h * 0.7, 0.22), RUST, p)
			box(Vector3(0, h * 0.76, 0), Vector3(0.47, h * 0.12, 0.24), TEAL_DARK, p)
			box(Vector3(0, h * 0.94, 0), Vector3(0.2, h * 0.1, 0.03), GUNMETAL, p)
			box(Vector3(0, h * 0.55, 0.112), Vector3(0.06, 0.05, 0.012), GUNMETAL, p)
			return Vector3(0.47, h, 0.24)
		"coffee_clutter":
			cyl(Vector3(0, h * 0.4, 0), 0.04, h * 0.8, RUST, p)
			cyl(Vector3(0, h * 0.8, 0), 0.033, 0.004, Color(0.15, 0.08, 0.04), p)
			box(Vector3(0.05, h * 0.4, 0), Vector3(0.025, h * 0.4, 0.015), RUST, p)
			cyl(Vector3(0.14, 0.03, 0.05), 0.03, 0.08, Color(0.85, 0.83, 0.75), p).rotation.z = PI / 2.0
			box(Vector3(-0.13, 0.008, 0.03), Vector3(0.1, 0.016, 0.14), Color(0.8, 0.78, 0.7), p).rotation.y = 0.3
			return Vector3(0.36, h, 0.16)
		"headset_stand":
			cyl(Vector3(0, 0.01, 0), 0.06, 0.02, GUNMETAL, p)
			cyl(Vector3(0, h * 0.5, 0), 0.01, h, Color(0.3, 0.32, 0.34), p)
			box(Vector3(0, h, 0), Vector3(0.17, 0.025, 0.04), GUNMETAL, p)
			for sx: float in [-1.0, 1.0]:
				box(Vector3(0.085 * sx, h * 0.72, 0), Vector3(0.035, 0.09, 0.075), RUST, p)
			return Vector3(0.2, h, 0.12)
	box(Vector3(0, h * 0.5, 0), Vector3(h * 0.8, h, h * 0.6), TEAL_DARK, p)
	return Vector3(h * 0.8, h, h * 0.6)


# ---------------------------------------------------------------- build
var _screen_mat: StandardMaterial3D


func build(ui: Control) -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.02, 0.04)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.35, 0.5, 0.6)
	env.ambient_light_energy = 0.6
	we.environment = env
	add_child(we)

	screen_vp = SubViewport.new()
	screen_vp.size = Vector2i(1280, 720)
	screen_vp.transparent_bg = false
	screen_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	screen_vp.gui_disable_input = false
	add_child(screen_vp)
	if ui:
		if ui.get_parent():
			ui.reparent(screen_vp)
		else:
			screen_vp.add_child(ui)
		ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	cam = Camera3D.new()
	cam.near = 0.05
	cam.far = 60.0
	add_child(cam)
	cam.current = true
	var ink := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(2, 2)
	ink.mesh = qm
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://shaders/ink.gdshader")
	sm.render_priority = 127
	ink.material_override = sm
	ink.extra_cull_margin = 16384.0
	ink.position = Vector3(0, 0, -1)
	cam.add_child(ink)

	_build_shell()
	_build_outside()
	_build_desk()
	_build_props()
	_build_lights()
	_seat_operator()
	if is_inside_tree():
		_bind_screen()
	else:
		tree_entered.connect(_bind_screen, CONNECT_ONE_SHOT)
	intro(0.0)


func _bind_screen() -> void:
	_screen_mat.albedo_texture = screen_vp.get_texture()


func _build_shell() -> void:
	box(Vector3(1.7, -0.03, 0), Vector3(3.4, 0.06, 2.0), RUBBER)
	for i in 8:
		box(Vector3(0.2 + float(i) * 0.42, 0.003, 0.15), Vector3(0.04, 0.006, 1.0), GUNMETAL, null, 0.0, false)
	var grime: Array[Vector3] = [Vector3(0.5, 0, 0.5), Vector3(1.4, 0, -0.2), Vector3(2.7, 0, 0.45), Vector3(3.1, 0, -0.1)]
	for g in grime:
		box(Vector3(g.x, 0.002, g.z), Vector3(0.5, 0.004, 0.32), GRIME, null, 0.0, false).rotation.y = g.x * 1.3
	for sz: float in [-1.0, 1.0]:
		box(Vector3(1.7, 0.925, 1.03 * sz), Vector3(3.4, 1.85, 0.06), TEAL)
		box(Vector3(1.7, 0.95, 0.995 * sz), Vector3(3.4, 0.05, 0.02), RUST, null, 0.0, false)
		box(Vector3(1.7, 0.12, 0.99 * sz), Vector3(3.4, 0.24, 0.03), GRIME, null, 0.0, false)
		for i in 8:
			box(Vector3(0.12 + float(i) * 0.45, 0.925, 0.98 * sz), Vector3(0.05, 1.85, 0.04), TEAL_DARK)
	box(Vector3(1.7, 1.88, 0), Vector3(3.4, 0.06, 2.0), TEAL_DARK)
	box(Vector3(1.7, 1.84, 0), Vector3(2.5, 0.02, 0.09), GUNMETAL)
	fbox(Vector3(1.7, 1.828, 0), Vector3(2.4, 0.006, 0.04), Color(0.55, 0.8, 0.85))
	# cab bulkhead + hatch window
	box(Vector3(3.43, 0.925, 0), Vector3(0.06, 1.85, 2.0), TEAL_DARK)
	box(Vector3(3.39, 1.3, 0.3), Vector3(0.03, 0.3, 0.46), RUST)
	fbox(Vector3(3.372, 1.3, 0.3), Vector3(0.004, 0.24, 0.4), Color(0.04, 0.07, 0.13))
	fbox(Vector3(3.369, 1.33, 0.38), Vector3(0.002, 0.03, 0.12), Color(0.5, 0.3, 0.1))
	# rear doors, a little open
	box(Vector3(-0.1, -0.1, 0), Vector3(0.2, 0.1, 2.0), GUNMETAL)
	for sz: float in [-1.0, 1.0]:
		var hinge := Node3D.new()
		hinge.position = Vector3(0, 0, sz)
		hinge.rotation.y = 0.9 * sz
		add_child(hinge)
		box(Vector3(0, 0.925, -0.5 * sz), Vector3(0.05, 1.85, 1.0), TEAL, hinge)
		fbox(Vector3(0.027, 1.35, -0.5 * sz), Vector3(0.004, 0.35, 0.6), Color(0.03, 0.05, 0.09), hinge)
		box(Vector3(0.04, 0.95, -0.88 * sz), Vector3(0.03, 0.2, 0.04), RUST, hinge)
		box(Vector3(0.03, 0.3, -0.5 * sz), Vector3(0.01, 0.4, 0.8), TEAL_DARK, hinge, 0.0, false)


func _build_outside() -> void:
	box(Vector3(-4, -0.5, 0), Vector3(14, 0.1, 16), Color(0.05, 0.07, 0.1), null, 0.0, false)
	fbox(Vector3(-2.6, -0.447, 0.9), Vector3(2.2, 0.004, 0.4), Color(0.5, 0.26, 0.06))
	fbox(Vector3(-4.2, -0.447, -0.6), Vector3(1.2, 0.004, 0.25), Color(0.1, 0.22, 0.26))
	cyl(Vector3(-4.5, 1.3, 1.6), 0.05, 3.6, GUNMETAL)
	fbox(Vector3(-4.3, 3.1, 1.6), Vector3(0.4, 0.08, 0.16), Color(1.0, 0.62, 0.2))
	box(Vector3(-9, 2.5, 0), Vector3(1, 7, 16), Color(0.05, 0.06, 0.09), null, 0.0, false)
	for i in 5:
		fbox(Vector3(-8.49, 1.2 + float(i % 3) * 1.3, -4.0 + float(i) * 2.1), Vector3(0.01, 0.5, 0.4), Color(0.55, 0.4, 0.15) if i % 2 == 0 else Color(0.1, 0.2, 0.25))
	omni(Vector3(-2.4, 2.6, 0.9), Color(1.0, 0.55, 0.15), 2.5, 6.0)


func _monitor(x: float, z: float, rot: float) -> Node3D:
	var p := Node3D.new()
	p.position = Vector3(x, SCREEN_Y, z)
	p.rotation.y = rot
	add_child(p)
	box(Vector3(0, 0, -0.02), Vector3(SCREEN_W + 0.04, SCREEN_H + 0.04, 0.03), GUNMETAL, p)
	box(Vector3(0, 0, -0.06), Vector3(0.1, 0.1, 0.06), GUNMETAL, p)
	fbox(Vector3(0, 0, -0.003), Vector3(SCREEN_W, SCREEN_H, 0.004), Color(0.01, 0.015, 0.02), p)
	return p


func _rect(p: Node3D, c: Vector2, w: float, h: float, col: Color) -> void:
	for s: float in [-1.0, 1.0]:
		fbox(Vector3(c.x, c.y + h * 0.5 * s, 0.003), Vector3(w + 0.004, 0.004, 0.002), col, p)
		fbox(Vector3(c.x + w * 0.5 * s, c.y, 0.003), Vector3(0.004, h, 0.002), col, p)


func _note(pos: Vector3, rot: Vector3, parent: Node3D = null) -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.07, 0.07)
	mi.mesh = q
	mi.material_override = flat(Color(0.98, 0.85, 0.25))
	mi.position = pos
	mi.rotation = rot
	(parent if parent else self).add_child(mi)
	fbox(Vector3(0, 0.01, 0.001), Vector3(0.045, 0.004, 0.001), Color(0.2, 0.15, 0.05), mi)
	fbox(Vector3(-0.005, -0.008, 0.001), Vector3(0.035, 0.004, 0.001), Color(0.2, 0.15, 0.05), mi)


func _build_desk() -> void:
	var wood := Color(0.2, 0.19, 0.2)
	box(Vector3(2.2, 0.73, -0.65), Vector3(2.0, 0.04, 0.6), wood)
	box(Vector3(2.2, 0.73, -0.348), Vector3(2.0, 0.045, 0.012), RUST, null, 0.0, false)
	box(Vector3(1.23, 0.355, -0.65), Vector3(0.04, 0.71, 0.56), GUNMETAL)
	box(Vector3(2.98, 0.355, -0.66), Vector3(0.4, 0.71, 0.54), GUNMETAL)
	for i in 3:
		box(Vector3(2.98, 0.14 + float(i) * 0.22, -0.385), Vector3(0.34, 0.18, 0.02), TEAL_DARK)
		box(Vector3(2.98, 0.14 + float(i) * 0.22, -0.37), Vector3(0.1, 0.02, 0.02), RUST)
	asset("monitor_rig", Vector3(2.2, 0.75, -0.9), 0.0, 0.62)

	# LEFT: CCTV wall
	var ml := _monitor(1.54, -0.7, 0.35)
	var tiles: Array[Color] = [Color(0.2, 0.42, 0.45), Color(0.3, 0.34, 0.36), Color(0.16, 0.3, 0.36), Color(0.28, 0.4, 0.4)]
	for i in 4:
		var c := Vector3(-0.152 + float(i % 2) * 0.304, 0.084 - float(i / 2) * 0.168, 0.002)
		cam_tiles.append(fbox(c, Vector3(0.292, 0.156, 0.002), tiles[i], ml))   # live feed goes here (show_cams)
		label("CAM %d" % (i + 1), c + Vector3(-0.09, 0.055, 0.005), 40, Color(0.85, 1.0, 1.0), ml)
		led(c + Vector3(0.125, 0.058, 0.004), Color(1.0, 0.15, 0.1), 3.0, ml, 0.01)

	# CENTRE: live UI
	var mc := _monitor(2.2, SCREEN_Z, 0.0)
	var scr := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(SCREEN_W, SCREEN_H)
	scr.mesh = q
	_screen_mat = StandardMaterial3D.new()
	_screen_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	scr.material_override = _screen_mat
	scr.position = Vector3(0, 0, 0.002)
	mc.add_child(scr)
	_note(Vector3(0.27, -0.2, 0.0), Vector3(0, 0, 0.12), mc)

	# RIGHT: facility schematic
	var mr := _monitor(2.86, -0.7, -0.35)
	fbox(Vector3(0, 0, 0.001), Vector3(SCREEN_W, SCREEN_H, 0.002), Color(0.03, 0.06, 0.16), mr)
	var line := Color(1.0, 0.55, 0.15)
	_rect(mr, Vector2(-0.14, 0.06), 0.26, 0.14, line)
	_rect(mr, Vector2(0.18, 0.03), 0.12, 0.2, line)
	_rect(mr, Vector2(0.0, -0.11), 0.1, 0.06, line)
	fbox(Vector3(0.055, 0.06, 0.003), Vector3(0.13, 0.004, 0.002), line, mr)
	fbox(Vector3(0.0, -0.045, 0.003), Vector3(0.004, 0.07, 0.002), line, mr)
	fbox(Vector3(-0.2, -0.13, 0.003), Vector3(0.14, 0.004, 0.002), Color(0.2, 0.6, 0.7), mr)
	label("PUMP ROOM", Vector3(-0.14, 0.06, 0.005), 36, line, mr)
	label("LIFT", Vector3(0.18, 0.03, 0.005), 36, line, mr)
	label("DOOR", Vector3(0.0, -0.11, 0.005), 30, line, mr)
	led(Vector3(0.18, -0.04, 0.005), Color(0.3, 1.0, 0.9), 2.0, mr, 0.014)

	# clutter
	box(Vector3(2.2, 0.76, -0.52), Vector3(0.42, 0.02, 0.14), GUNMETAL)
	fbox(Vector3(2.2, 0.771, -0.52), Vector3(0.39, 0.002, 0.11), Color(0.2, 0.22, 0.25))
	box(Vector3(2.53, 0.763, -0.5), Vector3(0.06, 0.026, 0.1), GUNMETAL)
	asset("coffee_clutter", Vector3(1.82, 0.75, -0.46), 0.4, 0.11)
	asset("headset_stand", Vector3(1.5, 0.75, -0.47), 0.5, 0.28)
	var radio := asset("radio_unit", Vector3(3.02, 0.75, -0.62), -0.4, 0.2)
	led(Vector3(0.11, 0.13, _last_size.z * 0.5 + 0.004), Color(1.0, 0.1, 0.08), 4.0, radio, 0.016)
	_note(Vector3(2.62, 0.752, -0.42), Vector3(-PI / 2.0, 0.3, 0))
	_note(Vector3(1.98, 0.752, -0.4), Vector3(-PI / 2.0, -0.2, 0))
	for i in 4:
		var cb := cyl(Vector3(2.1 + float(i) * 0.05, 0.765 + float(i % 2) * 0.012, -0.9 + float(i) * 0.012), 0.008, 1.5, Color(0.03, 0.03, 0.04) if i != 2 else RUST)
		cb.rotation.z = PI / 2.0
	cyl(Vector3(1.4, 0.4, -0.93), 0.012, 0.7, Color(0.03, 0.03, 0.04))
	# desk lamp
	cyl(Vector3(1.3, 0.76, -0.42), 0.05, 0.02, GUNMETAL)
	cyl(Vector3(1.3, 0.9, -0.42), 0.008, 0.28, GUNMETAL).rotation.z = -0.25
	cyl(Vector3(1.36, 1.04, -0.42), 0.06, 0.07, RUST, null, 0.0, 0.025)
	fbox(Vector3(1.36, 1.003, -0.42), Vector3(0.07, 0.004, 0.07), Color(1.0, 0.85, 0.6))


func _build_props() -> void:
	asset("office_chair", Vector3(2.2, 0, -0.05), PI, 1.0)
	var rack := asset("server_rack", Vector3(2.65, 0, 0.82), PI, 1.6)
	var fz := _last_size.z * 0.5 + 0.004
	var cols: Array[Color] = [Color(0.2, 1.0, 0.5), Color(0.2, 0.9, 1.0), Color(1.0, 0.6, 0.15), Color(1.0, 0.15, 0.1)]
	for i in 7:
		for j in 4:
			led(Vector3(-0.22 + float(j) * 0.035, 0.14 + float(i) * 0.2, fz), cols[(i + j * 3) % 4], 1.5 + fmod(float(i) * 1.7 + float(j) * 2.3, 4.0), rack)
	asset("toolbox", Vector3(1.6, 0, 0.78), PI - 0.2, 0.3)
	asset("equipment_case", Vector3(0.75, 0, 0.72), PI + 0.15, 0.4)
	asset("equipment_case", Vector3(0.7, 0, -0.72), 0.1, 0.34)
	# spare jacket on a hook
	box(Vector3(1.1, 1.5, 0.96), Vector3(0.04, 0.04, 0.08), GUNMETAL)
	var jc := Color(0.5, 0.27, 0.12)
	box(Vector3(1.1, 1.15, 0.92), Vector3(0.38, 0.62, 0.1), jc)
	box(Vector3(1.1, 1.45, 0.9), Vector3(0.2, 0.08, 0.12), jc.darkened(0.3))
	for sx: float in [-1.0, 1.0]:
		box(Vector3(1.1 + 0.23 * sx, 1.1, 0.93), Vector3(0.1, 0.56, 0.09), jc.darkened(0.15)).rotation.z = 0.08 * sx
	fbox(Vector3(1.1, 1.15, 0.868), Vector3(0.01, 0.6, 0.002), Color(0.1, 0.06, 0.03))


func _build_lights() -> void:
	box(Vector3(0.12, 1.78, 0), Vector3(0.1, 0.06, 0.2), Color(0.9, 0.12, 0.08), null, 1.5)
	omni(Vector3(0.25, 1.65, 0), Color(1.0, 0.15, 0.1), 1.2, 1.6)
	omni(Vector3(2.2, 1.15, -0.35), Color(0.3, 0.85, 0.9), 1.4, 2.2)
	omni(Vector3(1.36, 0.98, -0.42), Color(1.0, 0.75, 0.45), 0.9, 1.2)
	omni(Vector3(1.9, 1.7, 0.1), Color(0.7, 0.9, 1.0), 0.5, 2.6)


# ---------------------------------------------------------------- operator
func _seat_operator() -> void:
	var path := "res://art/meshy/operator_meshy.glb"
	if not ResourceLoader.exists(path):
		operator = Node3D.new()
		add_child(operator)
		return
	var ps: PackedScene = load(path)
	operator = ps.instantiate() as Node3D
	add_child(operator)
	_toon(operator, 0.008)
	var hip_h := 0.95
	var found := operator.find_children("*", "Skeleton3D", true, false)
	if not found.is_empty():
		skel = found[0] as Skeleton3D
		var xf := Transform3D.IDENTITY
		var n: Node = skel
		while n != operator and n is Node3D:
			xf = (n as Node3D).transform * xf
			n = n.get_parent()
		to_skel = xf.basis.inverse()
		for key: String in AIM:
			var a := skel.find_bone("mixamorig_" + String(AIM[key][0]))
			var b := skel.find_bone("mixamorig_" + String(AIM[key][1]))
			if a >= 0 and b >= 0:
				bones[key] = [a, b]
		_spine = skel.find_bone("mixamorig_Spine")
		_head = skel.find_bone("mixamorig_Head")
		var hips := skel.find_bone("mixamorig_Hips")
		if hips >= 0:
			var hy := (xf * skel.get_bone_global_rest(hips)).origin.y
			hip_h = hy
	# seated in the chair (chair at x 2.2, z -0.05), facing the monitors (-Z); hips at seat height
	operator.rotation.y = PI
	operator.position = Vector3(2.2, 0.56 - hip_h * 0.98, 0.04)
	_pose_frame(0.0)


## Point each posed bone along its body-space direction (parents first). Same method as the intro soldier.
func _pose(p: Dictionary) -> void:
	for key in AIM:
		if not p.has(key) or not bones.has(key):
			continue
		var want: Vector3 = (to_skel * Vector3(p[key]).normalized()).normalized()
		var bi: int = bones[key][0]
		var g := skel.get_bone_global_pose(bi)
		var cur := (skel.get_bone_global_pose(bones[key][1]).origin - g.origin).normalized()
		if cur.dot(want) > 0.9999:
			continue
		var ng := Basis(Quaternion(cur, want)) * g.basis.orthonormalized()
		var pb := skel.get_bone_global_pose(skel.get_bone_parent(bi)).basis.orthonormalized()
		skel.set_bone_pose_rotation(bi, Quaternion((pb.inverse() * ng).orthonormalized()))


## Seated idle: breathing, small typing sway, every ~5 s a glance at the CCTV monitor (to her left).
func _pose_frame(t: float) -> void:
	if skel == null:
		return
	skel.reset_bone_poses()
	var p := POSE_SIT.duplicate()
	var breath := sin(t * 1.6) * 0.03
	p["arm_L"] = POSE_SIT["arm_L"] + Vector3(0, breath + sin(t * 7.0) * 0.015, 0)
	p["arm_R"] = POSE_SIT["arm_R"] + Vector3(0, breath + sin(t * 6.3 + 1.0) * 0.015, 0)
	var cyc := fmod(t, 5.0)
	var look := 0.0
	if cyc > 3.6:
		look = sin((cyc - 3.6) / 1.4 * PI)
	p["neck"] = Vector3(look * 0.45, 0.95, 0.3 - look * 0.1)
	_pose(p)


func _process(delta: float) -> void:
	_time += delta
	_pose_frame(_time)
	for i in _led_mats.size():
		var on := fmod(_time * _led_rate[i] + float(i) * 0.37, 1.0) < 0.55
		_led_mats[i].albedo_color = _led_cols[i] if on else _led_cols[i].darkened(0.75)


## Establishing move 0..4 s: from the open rear doors, past her shoulder, onto the three monitors.
const CAM_KEYS := [
	[0.0, Vector3(-0.9, 1.45, 0.35), Vector3(2.2, 1.1, -0.4)],
	[1.6, Vector3(0.9, 1.5, 0.45), Vector3(2.2, 1.05, -0.6)],
	[3.0, Vector3(2.95, 1.45, 0.62), Vector3(2.15, 1.08, -0.8)],
	[4.0, Vector3(2.85, 1.36, 0.3), Vector3(2.12, 1.1, -0.8)],
]

func intro(t: float) -> void:
	t = clampf(t, 0.0, 4.0)
	var a: Array = CAM_KEYS[0]
	var b: Array = CAM_KEYS[CAM_KEYS.size() - 1]
	for i in CAM_KEYS.size() - 1:
		if t >= float(CAM_KEYS[i][0]) and t <= float(CAM_KEYS[i + 1][0]):
			a = CAM_KEYS[i]
			b = CAM_KEYS[i + 1]
			break
	var span := maxf(0.001, float(b[0]) - float(a[0]))
	var k := clampf((t - float(a[0])) / span, 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k)
	var pos: Vector3 = Vector3(a[1]).lerp(Vector3(b[1]), k)
	var tgt: Vector3 = Vector3(a[2]).lerp(Vector3(b[2]), k)
	cam.fov = lerpf(68.0, 52.0, t / 4.0)
	cam.look_at_from_position(pos, tgt)


func seat_view() -> void:
	intro(4.0)


## Put the LIVE CCTV textures (van_ui.cam_tex) on the left monitor's 4 tiles.
func show_cams(texs: Array) -> void:
	for i in mini(texs.size(), cam_tiles.size()):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_texture = texs[i]
		var q := QuadMesh.new()            # a quad maps the whole frame (a box would split it across faces)
		q.size = Vector2(0.292, 0.156)
		var tile: MeshInstance3D = cam_tiles[i]
		tile.mesh = q
		tile.position.z += 0.0015
		tile.material_override = m
