extends Node3D
## The basement: one room (x 0..10) + one corridor (x 10..24), built from flat-colour
## boxes/cylinders in code. No physics — walkable() is a set of rectangles.

const POS_START := Vector3(2.5, 0, 0)
const POS_SIDE_DOOR := Vector3(13.6, 0, -2.0)
const POS_CROWBAR := Vector3(23.3, 0, -3.6)
# V3 crowbar route: machinery room -> crawl duct -> jump pipe -> shimmy gap -> alcove
const DUCT := [15.6, 18.6, -3.8, -3.2]          # crouch only (low ceiling)
const JUMP_ROOM := [18.5, 20.9, -4.6, -2.4]
const PIPE_BAND := [19.9, 20.3]                 # fallen pipe across the whole jump room
const GAP := [20.4, 22.85, -4.6, -4.3]          # shimmy only (machinery vs back wall)
const ALCOVE := [22.8, 23.75, -4.6, -2.4]
const HATCH := [22.85, 23.3, -2.6, -1.5]        # crowbar pries it open, back to the corridor
const POS_DUCT_IN := Vector3(15.6, 0, -3.5)
const POS_GAP_IN := Vector3(20.7, 0, -4.45)
const POS_PANEL := Vector3(20.0, 0, 1.9)
const POS_ELEV := Vector3(18.0, 0, 2.0)
const POS_DOOR := Vector3(23.8, 0, 0)

var env: Environment
var water: MeshInstance3D
var pipe: Node3D
var vent_info: Array = []    # {num, shape, colour, pos} per vent — what the agent can see on it
var sprinklers: Array = []
var smoke: Array = []
var alarm_light: OmniLight3D
var fire_light: OmniLight3D
var elev_light: OmniLight3D
var elev_doors: Array = []
var elev_indicator: MeshInstance3D
var side_door: MeshInstance3D
var crowbar: MeshInstance3D
var panel: MeshInstance3D
var jammed_bar: MeshInstance3D
var living_door: Node3D
var dials: Array = []       # 4 ring-lock dial pivots (spin about X), 5 glyph sprites each
var dial_ang: Array = [0.0, 0.0, 0.0, 0.0]
var sync_lights: Array = []
var lever: Node3D
var lever_kick := 0.0       # set to 1 on a pull; eases back
var door_light: OmniLight3D
var white_light: OmniLight3D
var hatch: MeshInstance3D
var red_lamp: OmniLight3D
var fire_lights: Array = []
var smoke_cols: Array = []
var alarm_light2: OmniLight3D
var flames: Array = []     # billboard flame quads (flicker)
var embers: Array = []
var ripples: Array = []    # expanding rings on the water around each pour
const HERO_GROW := 0.035   # thicker outline on hero props (pipe, door, hands, crowbar)
const RUST := Color(0.72, 0.42, 0.24)
const TEAL_WALL := Color(0.36, 0.55, 0.58)
# fires: corridor x2, by the lockers (back left) x2, small ones on the right x1 (as in the cutscene)
const FIRE_POINTS := [Vector3(11.0, 0.05, 1.5), Vector3(11.4, 0.05, 1.15), Vector3(7.3, 0.05, -2.9), Vector3(7.9, 0.05, -2.4), Vector3(6.6, 0.05, 3.2)]
const PROP_DIR := "res://art/props/%s.glb"
const PIPE_POS := Vector3(3.15, 0.4, -0.5)
# Nine vents: three duct runs overhead (rows, nearest first), three vents each (left -> right).
# ID = number + shape + colour; every shape/colour pair is used once (Latin square).
const DUCT_XS := [3.4, 5.4, 7.4]
const VENT_Z := [-1.6, 0.0, 1.6]
const VENT_SHAPES := [["round", "square", "octagon"], ["square", "octagon", "round"], ["octagon", "round", "square"]]
const VENT_COLOURS := [["yellow", "green", "white"], ["white", "yellow", "green"], ["green", "white", "yellow"]]
const ID_COLOURS := {"yellow": Color(0.95, 0.78, 0.1), "green": Color(0.2, 0.75, 0.3), "white": Color(0.92, 0.92, 0.9)}
const VENT_Y := 2.45
const WaterShader := preload("res://shaders/water.gdshader")
const FlameShader := preload("res://shaders/flame.gdshader")
const SmokeShader := preload("res://shaders/smoke.gdshader")
const WallShader := preload("res://shaders/wall.gdshader")
const PropPaint := preload("res://shaders/prop_paint.gdshader")
const StoneGrime := preload("res://shaders/stone_grime.gdshader")
const GlowFlicker := preload("res://shaders/glow_flicker.gdshader")
# V5b: surfaces painted with the cutscene's own artwork (crops of the video frames, art/tex/)
const TEX := {
	"wall": preload("res://art/tex/wall.png"), "ceiling": preload("res://art/tex/ceiling.png"),
	"floor": preload("res://art/tex/floor.png"), "duct": preload("res://art/tex/duct.png"),
	"pipe_rust": preload("res://art/tex/pipe_rust.png"), "lockers": preload("res://art/tex/lockers.png"),
	"sign": preload("res://art/tex/sign.png"),
}
# Blender material name -> [texture, triplanar scale (repeats per metre), tint]
const PROP_TEX := {
	"duct_teal": ["duct", 1.2, Color(1.6, 1.6, 1.6)], "duct_band": ["duct", 1.2, Color(1.1, 1.15, 1.2)],
	"pipe_rust": ["pipe_rust", 1.6, Color(1, 1, 1)], "locker_blue": ["lockers", 0.55, Color(1, 1, 1)],
	"locker_dark": ["lockers", 0.55, Color(0.7, 0.7, 0.75)], "rust_dark": ["pipe_rust", 2.5, Color(0.6, 0.5, 0.45)],
}
var pours: Array = []      # falling water columns from the burst main
var drops: Array = []      # chunks of water falling down each column
var splashes: Array = []   # foam rings where the columns hit the surface
const POUR_POINTS := [Vector3(3.4, 0, 0.0), Vector3(4.4, 0, -1.2), Vector3(6.4, 0, 0.9)]

## Walls/floor/ceiling: toon-lit grime shader (patches, waterline, rust streaks, scuffs).
func wall_mat(col: Color, streaks := true, tex := "wall") -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = WallShader
	m.set_shader_parameter("base", col)
	m.set_shader_parameter("streaks", 1.0 if streaks else 0.0)
	m.set_shader_parameter("paint", TEX[tex])
	return m

func mat(col: Color, outline := false, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.roughness = 1.0
	if col.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = glow
	if outline:
		var o := StandardMaterial3D.new()
		o.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		o.albedo_color = Color.BLACK
		o.cull_mode = BaseMaterial3D.CULL_FRONT
		o.grow = true
		o.grow_amount = 0.025
		m.next_pass = o
	return m

func box(pos: Vector3, sz: Vector3, col: Color, outline := false, glow := 0.0, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = wall_mat(col) if col == TEAL_WALL else mat(col, outline, glow)
	mi.position = pos
	(parent if parent else self).add_child(mi)
	return mi

## Thicker black outline for hero props.
func hero(mi: MeshInstance3D) -> MeshInstance3D:
	var m: StandardMaterial3D = mi.material_override
	if m.next_pass:
		m.next_pass.grow_amount = HERO_GROW
	return mi

func label(text: String, pos: Vector3, rot_y: float, col: Color, size := 64, parent: Node3D = null) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.modulate = col
	l.outline_size = 0
	l.position = pos
	l.rotation.y = rot_y
	(parent if parent else self).add_child(l)
	return l

func cyl(pos: Vector3, radius: float, h: float, col: Color, outline := false, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = h
	cm.radial_segments = 8
	mi.mesh = cm
	mi.material_override = mat(col, outline)
	mi.position = pos
	(parent if parent else self).add_child(mi)
	return mi

func light(pos: Vector3, col: Color, energy: float, rng: float, shadows := false) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.shadow_enabled = shadows
	l.position = pos
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	add_child(l)
	return l

func build() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.02, 0.04)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.4, 0.55, 0.65)
	env.ambient_light_energy = 0.55   # darker grade; painted surfaces carry their own light
	env.fog_enabled = true
	env.fog_light_color = Color(0.12, 0.11, 0.11)
	env.fog_density = 0.05
	we.environment = env
	add_child(we)
	# comic ink lines over everything (depth edges)
	var ink := MeshInstance3D.new()
	ink.mesh = QuadMesh.new()
	var im := ShaderMaterial.new()
	im.shader = preload("res://shaders/ink.gdshader")
	im.render_priority = 127
	ink.material_override = im
	ink.extra_cull_margin = 16384.0
	ink.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ink)

	var wall := TEAL_WALL
	box(Vector3(12, -0.1, 0), Vector3(24, 0.2, 10), Color(0.22, 0.34, 0.36)).material_override = wall_mat(Color(0.22, 0.34, 0.36), false, "floor")
	box(Vector3(12, 3.1, 0), Vector3(24, 0.2, 10), Color(0.2, 0.32, 0.38)).material_override = wall_mat(Color(0.2, 0.32, 0.38), false, "ceiling")
	# west wall with the doorway the agent walked in through (now blocked behind him)
	box(Vector3(-0.1, 1.5, -2.85), Vector3(0.2, 3, 4.3), wall)
	box(Vector3(-0.1, 1.5, 2.85), Vector3(0.2, 3, 4.3), wall)
	box(Vector3(-0.1, 2.6, 0), Vector3(0.2, 0.8, 1.4), wall)
	box(Vector3(8, 1.5, -5.1), Vector3(16, 3, 0.2), wall)
	box(Vector3(5, 1.5, 5.1), Vector3(10, 3, 0.2), wall)
	box(Vector3(17, 1.5, 3.5), Vector3(14, 3, 3), wall)       # solid behind elevator wall
	box(Vector3(11, 1.5, -3.5), Vector3(2, 3, 3), wall)
	# V3 route shell: back wall, corridor wall with hatch, east wall
	box(Vector3(20, 1.5, -5.1), Vector3(8, 3, 0.2), wall)
	box(Vector3(19.425, 1.5, -2.1), Vector3(6.85, 3, 0.2), wall)
	box(Vector3(23.65, 1.5, -2.1), Vector3(0.7, 3, 0.2), wall)
	box(Vector3(23.075, 2.6, -2.1), Vector3(0.45, 0.8, 0.2), wall)
	box(Vector3(24.1, 1.5, -3.6), Vector3(0.2, 3, 2.8), wall)
	hatch = box(Vector3(23.075, 1.1, -2.1), Vector3(0.45, 2.2, 0.12), Color(0.85, 0.5, 0.15), true)
	# crawl duct under fallen pipes: walls, low ceiling, end caps
	box(Vector3(15.8, 1.5, -4.425), Vector3(0.2, 3, 1.15), wall)
	box(Vector3(15.8, 1.5, -2.675), Vector3(0.2, 3, 0.95), wall)
	box(Vector3(15.8, 2.05, -3.5), Vector3(0.2, 1.9, 0.7), wall)
	var duct := Color(0.5, 0.52, 0.55)
	box(Vector3(17.2, 1.5, -3.92), Vector3(2.6, 3, 0.1), duct, true)
	box(Vector3(17.2, 1.5, -3.08), Vector3(2.6, 3, 0.1), duct, true)
	box(Vector3(17.2, 1.15, -3.5), Vector3(2.6, 0.1, 0.8), duct, true)
	for zx in [[16.3, 0.0], [17.1, 0.5], [17.9, -0.4]]:
		var fp := cyl(Vector3(zx[0], 1.3, -3.5), 0.12, 1.2, Color(0.6, 0.35, 0.2), true)
		fp.rotation = Vector3(PI / 2, zx[1], 0)
	box(Vector3(18.45, 1.5, -4.45), Vector3(0.1, 3, 1.06), wall)
	box(Vector3(18.45, 1.5, -2.65), Vector3(0.1, 3, 0.86), wall)
	box(Vector3(18.45, 2.1, -3.5), Vector3(0.1, 1.8, 0.85), wall)
	light(Vector3(17.2, 0.8, -3.5), Color(1, 0.6, 0.3), 0.6, 3)
	# jump room: a fallen pipe from wall to wall
	var jp := cyl(Vector3(20.1, 0.2, -3.5), 0.2, 2.6, Color(0.95, 0.75, 0.1), true)
	jp.rotation.x = PI / 2
	for i in 5:   # black hazard bands so it reads at a glance
		var hb := cyl(Vector3(20.1, 0.2, -4.5 + i * 0.5), 0.21, 0.15, Color(0.08, 0.08, 0.08))
		hb.rotation.x = PI / 2
	light(Vector3(19.7, 2.4, -3.5), Color(0.9, 0.9, 0.7), 0.9, 5)
	# machinery block, leaves a narrow gap along the back wall
	box(Vector3(21.85, 1.3, -3.3), Vector3(1.9, 2.6, 2.0), Color(0.3, 0.5, 0.35), true)
	for i in 4:
		box(Vector3(21.1 + i * 0.5, 1.8, -4.31), Vector3(0.2, 0.2, 0.04), Color(1, 0.3, 0.2), false, 2.0)
	# alcove with the crowbar on a crate
	box(Vector3(23.4, 0.4, -3.4), Vector3(0.6, 0.8, 0.8), Color(0.45, 0.35, 0.22), true)
	light(Vector3(23.3, 2.4, -3.5), Color(0.9, 0.9, 0.7), 0.9, 4)
	box(Vector3(12.5, 1.5, -2.1), Vector3(1, 3, 0.2), wall)
	box(Vector3(15.1, 1.5, -2.1), Vector3(1.8, 3, 0.2), wall)
	box(Vector3(13.6, 2.6, -2.1), Vector3(1.2, 0.8, 0.2), wall)
	box(Vector3(24.1, 1.5, 0), Vector3(0.2, 3, 4), Color(1, 1, 1), false, 2.0)  # white behind the door

	# water (ankle deep), sprinklers, smoke
	water = box(Vector3(12, 0.3, 0), Vector3(24, 0.02, 10), Color(0.32, 0.5, 0.44, 0.62))
	var wm := ShaderMaterial.new()     # rippled, reflective-looking flood water (dark teal)
	wm.shader = WaterShader
	water.material_override = wm
	# three duct runs (Blender model), nine vents from three prototypes, numbers stencilled on the duct
	for row in 3:
		prop("duct_run", Vector3(DUCT_XS[row], VENT_Y, 0), -PI / 2)
		for col in 3:
			var num: int = row * 3 + col + 1
			var shape: String = VENT_SHAPES[row][col]
			var cname: String = VENT_COLOURS[row][col]
			var pos := Vector3(DUCT_XS[row], VENT_Y - 0.25, VENT_Z[col])
			var v := prop("vent_" + shape, pos, PI / 2 * float(num % 2))
			_recolour(v, "ring", ID_COLOURS[cname])
			for side in [-1.0, 1.0]:   # big number stencilled on both sides of the duct
				var l := label(str(num), Vector3(DUCT_XS[row] + side * 0.556, VENT_Y, VENT_Z[col]), side * PI / 2,
					Color(0.9, 0.93, 0.97), 96)
				l.pixel_size = 0.004
				l.outline_size = 14
				l.outline_modulate = Color(0.05, 0.1, 0.2)
				l.shaded = true
			vent_info.append({"num": num, "shape": shape, "colour": cname, "pos": pos})
	for p in [Vector3(1.5, 1.5, -2), Vector3(4, 1.5, 2.5), Vector3(6.5, 1.5, -1), Vector3(8.5, 1.5, 3), Vector3(5, 1.5, -3.5)]:
		sprinklers.append(cyl(p, 0.03, 2.9, Color(0.6, 0.85, 1.0, 0.6)))
	for i in 6:
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(3.5, 2.0)
		q.mesh = qm
		var sm := StandardMaterial3D.new()
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.albedo_color = Color(0.08, 0.08, 0.09, 0.3)
		sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		q.material_override = sm
		q.position = Vector3(3 + i * 3.5, 2.0 + 0.3 * (i % 2), -1.5 + (i % 3) * 1.5)
		add_child(q)
		smoke.append(q)

	# the burst main in the ceiling: split pipe + three columns of water pouring down
	var main := cyl(Vector3(5.5, 2.86, 0.2), 0.14, 9.0, RUST, true)
	main.rotation.z = PI / 2
	for fx in [1.5, 5.8, 9.0]:
		var fl := cyl(Vector3(fx, 2.85, 0.2), 0.23, 0.1, Color(0.6, 0.33, 0.2), true)
		fl.rotation.z = PI / 2
	var wheel := cyl(Vector3(5.8, 2.55, 0.2), 0.14, 0.04, Color(0.7, 0.15, 0.12), true)   # valve wheel
	wheel.rotation.x = 0.3
	var wcol := Color(0.42, 0.48, 0.3, 0.6)      # murky green-brown, like the painted cutscene
	for pp in POUR_POINTS:
		if pp != POUR_POINTS[0]:
			box(Vector3(pp.x, 2.7, pp.z), Vector3(0.4, 0.12, 0.4), Color(0.6, 0.35, 0.2), true)   # split flange
		var col := cyl(Vector3(pp.x, 1.5, pp.z), 0.09, 2.6, wcol)
		col.material_override.emission_enabled = true
		col.material_override.emission = Color(0.3, 0.34, 0.2)
		col.material_override.emission_energy_multiplier = 0.35
		pours.append(col)
		for j in 4:
			drops.append(box(Vector3(pp.x, 2.6 - j * 0.65, pp.z), Vector3(0.16, 0.25, 0.16), Color(0.75, 0.9, 1.0, 0.75)))
		var sp := cyl(Vector3(pp.x, 0.3, pp.z), 0.35, 0.04, Color(0.9, 0.97, 1.0, 0.7))
		splashes.append(sp)
		for j in 2:
			var rg := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = 0.92
			tm.outer_radius = 1.0
			tm.rings = 24
			tm.ring_segments = 4
			rg.mesh = tm
			var rm := StandardMaterial3D.new()
			rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			rm.albedo_color = Color(0.85, 0.95, 1.0, 0.6)
			rg.material_override = rm
			rg.position = Vector3(pp.x, 0.3, pp.z)
			rg.set_meta("phase", j * 0.5)
			add_child(rg)
			ripples.append(rg)

	# burst pipe lying across the agent (Blender model: rust, flanges + bolts, split on top)
	pipe = Node3D.new()
	pipe.position = PIPE_POS      # angled across the legs: flange end comes close on the right, as in the video
	pipe.rotation.y = 0.45
	add_child(pipe)
	prop("burst_pipe", Vector3.ZERO, PI / 2, pipe, 0.02)

	# lights: alarm (room), fire down the hall
	# cutscene look: teal-blue room, red only as a local alarm glow (short range, falls off fast)
	alarm_light = light(Vector3(5, 2.6, 0), Color(1, 0.22, 0.16), 2.2, 5.5)
	alarm_light2 = light(Vector3(17, 2.6, 0), Color(1, 0.22, 0.16), 2.2, 5)
	alarm_light.omni_attenuation = 2.0
	alarm_light2.omni_attenuation = 2.0
	red_lamp = light(Vector3(3.5, 2.15, -4.5), Color(1, 0.18, 0.12), 2.6, 4.5, true)   # the alarm lamp, left wall
	red_lamp.omni_attenuation = 1.6
	light(Vector3(6.0, 2.2, 4.3), Color(0.35, 0.75, 0.85), 1.6, 11, true)          # cool teal, right side
	light(Vector3(2.0, 2.4, 0.0), Color(0.45, 0.7, 0.8), 0.9, 9)                  # teal fill over the pipe
	for i in FIRE_POINTS.size():
		var p: Vector3 = FIRE_POINTS[i]
		var big: float = [1.0, 1.0, 1.6, 1.3, 0.8][i]
		for layer in 2:
			var q := MeshInstance3D.new()
			var qm := QuadMesh.new()
			qm.size = Vector2(0.9, 1.4) * big * (1.0 - layer * 0.25)
			q.mesh = qm
			var fm := ShaderMaterial.new()
			fm.shader = FlameShader
			fm.set_shader_parameter("seed", float(i * 3 + layer))
			q.material_override = fm
			q.position = p + Vector3(layer * 0.15, qm.size.y * 0.5 - 0.05, layer * 0.12)
			q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(q)
			flames.append(q)
		if i >= 2:   # a light that moves with each room fire
			var fl := light(p + Vector3(0, 0.7, 0), Color(1, 0.5, 0.15), 1.6 * big, 5.0, i == 2)
			fl.set_meta("c", p + Vector3(0, 0.7, 0))
			fire_lights.append(fl)
		if i == 2 or i == 4:   # smoke rising from the fires
			for k in 3:
				var sq := MeshInstance3D.new()
				var sqm := QuadMesh.new()
				sqm.size = Vector2(1.6, 1.6) * big
				sq.mesh = sqm
				var smm := ShaderMaterial.new()
				smm.shader = SmokeShader
				smm.set_shader_parameter("seed", float(i * 5 + k))
				sq.material_override = smm
				sq.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				sq.position = p + Vector3(0, 1.2, 0)
				sq.set_meta("c", p)
				sq.set_meta("phase", k / 3.0)
				add_child(sq)
				smoke_cols.append(sq)
	for i in 10:
		for fp in [FIRE_POINTS[0], FIRE_POINTS[2]]:
			var em := box(fp, Vector3(0.04, 0.04, 0.04), Color(1, 0.6, 0.15), false, 4.0)
			em.set_meta("c", fp)
			embers.append(em)
	fire_light = light(Vector3(11.2, 1.2, 1.2), Color(1, 0.5, 0.15), 2.5, 9)

	# side door + machinery room + crowbar
	side_door = box(Vector3(13.6, 1.1, -2.1), Vector3(1.2, 2.2, 0.12), Color(0.85, 0.5, 0.15), true)
	box(Vector3(12.9, 0.75, -4.3), Vector3(0.8, 1.5, 1.0), Color(0.3, 0.5, 0.35), true)
	crowbar = hero(box(Vector3(23.4, 0.83, -3.4), Vector3(0.05, 0.05, 0.7), Color(0.85, 0.15, 0.15), true))
	light(Vector3(14, 2.5, -3.5), Color(0.9, 0.9, 0.7), 1.0, 5)

	# elevator + machinery panel
	# corridor pass: detailed elevator (Blender); its two door panels are the game's elev_doors
	var ed := prop("elevator_door", Vector3(18.0, 0, 1.93), PI)
	elev_doors = [ed.find_child("door_L", true, false), ed.find_child("door_R", true, false)]
	elev_indicator = box(Vector3(18.0, 2.62, 1.80), Vector3(0.12, 0.06, 0.02), Color(1, 0.85, 0.2), false, 2.0)
	elev_light = light(Vector3(18, 2, 1), Color(1, 0.85, 0.3), 0.0, 6)
	panel = box(POS_PANEL + Vector3(0, 1.3, 0), Vector3(0.6, 0.8, 0.15), Color(0.2, 0.2, 0.22), true)
	box(Vector3(0, 0.25, -0.08), Vector3(0.5, 0.08, 0.02), Color(1, 0.85, 0.1), false, 0.0, panel)
	jammed_bar = box(POS_PANEL + Vector3(0, 1.2, -0.3), Vector3(0.05, 0.05, 0.7), Color(0.85, 0.15, 0.15), true)
	jammed_bar.rotation.x = 0.5
	jammed_bar.visible = false

	# the living door: stepped stone frame around a recessed slab, 16 cold metal plates
	# local space: floor y = -1.4, ceiling y = 1.6, wall face x = 0.15, front limit x = -0.25
	living_door = Node3D.new()
	living_door.position = Vector3(23.85, 1.4, 0)
	add_child(living_door)
	var stone := Color(0.56, 0.56, 0.55)
	var dark := Color(0.36, 0.36, 0.36)
	var teal := Color(0.2, 0.95, 0.9)
	# static concrete frame (world space, stays put when the slab opens): z -2..2, y 0..3, backs at x = 24
	for i in 5:   # corbelled jambs, stepping out towards the walls, a teal groove on each step
		var d := 0.3 + i * 0.06
		for s in [-1.0, 1.0]:
			hero(box(Vector3(24.0 - d / 2, 1.3, s * (1.19 + i * 0.18)), Vector3(d, 2.6, 0.18), dark if i % 2 else stone, true))
			box(Vector3(24.0 - d, 1.3, s * (1.125 + i * 0.18)), Vector3(0.01, 2.6, 0.015), teal, false, 2.0)
	hero(box(Vector3(23.55, 2.8, 0), Vector3(0.3, 0.4, 4.0), stone, true))   # lintel; the slab + plates slide up behind it (x > 23.7)
	box(Vector3(23.39, 2.8, 0), Vector3(0.02, 0.32, 3.8), dark, true)   # sunk band on the lintel face
	box(Vector3(23.4, 2.62, 0), Vector3(0.01, 0.015, 3.8), teal, false, 2.0)
	for u in 9:   # step-fret (greca): three stairs + a hook per unit, [z, y, w, h] from the unit's corner
		for r in [[0.04, 0.04, 0.08, 0.08], [0.12, 0.08, 0.08, 0.16], [0.2, 0.12, 0.08, 0.24], [0.3, 0.22, 0.12, 0.04], [0.34, 0.15, 0.04, 0.1]]:
			box(Vector3(23.365, 2.68 + r[1], -1.78 + u * 0.4 + r[0]), Vector3(0.03, r[3], r[2]), stone, true)
	for s in [-1.0, 1.0]:   # rows of carved glyph blocks down two of the jamb steps
		for j in [2, 4]:
			for k in 7:
				box(Vector3(23.69 - j * 0.06, 0.55 + k * 0.3, s * (1.19 + j * 0.18)), Vector3(0.02, 0.2, 0.1), dark, true)
				box(Vector3(23.675 - j * 0.06, 0.55 + k * 0.3, s * (1.19 + j * 0.18)), Vector3(0.02, 0.07, 0.05), stone, true)
	for i in 3:   # stepped base plinth in front of the slab (slab rises behind it)
		var d := 0.14 + i * 0.13
		hero(box(Vector3(23.8 - d / 2, 0.18 - i * 0.06, 0), Vector3(d, 0.36 - i * 0.12, 3.3 + i * 0.3), stone if i % 2 else dark, true))
	# moving slab (under living_door), edges tucked into the jambs
	hero(box(Vector3(0.05, -0.1, 0), Vector3(0.2, 2.6, 2.24), stone, true, 0.0, living_door))
	for k in 8:   # ring relief above the plates, glowing core
		var a := k * TAU / 8.0
		box(Vector3(-0.08, 0.9 + sin(a) * 0.13, cos(a) * 0.13), Vector3(0.06, 0.07, 0.07), dark, true, 0.0, living_door).rotation.x = a
	box(Vector3(-0.07, 0.9, 0), Vector3(0.04, 0.08, 0.08), teal, false, 2.5, living_door)
	for s in [-1.0, 1.0]:   # veins: out from the ring, down both sides of the plates
		box(Vector3(-0.055, 0.9, s * 0.61), Vector3(0.02, 0.04, 0.82), teal, false, 2.5, living_door)
		box(Vector3(-0.055, -0.09, s * 1.02), Vector3(0.02, 2.02, 0.04), teal, false, 2.5, living_door)
	box(Vector3(-0.055, -1.08, 0), Vector3(0.02, 0.04, 2.08), teal, false, 2.5, living_door)   # groove under the plates
	box(Vector3(-0.051, -0.18, 0), Vector3(0.002, 1.7, 1.94), dark, false, 0.0, living_door)   # recessed panel behind the dials
	_ring_lock(stone, dark, teal)
	_gate(stone, dark, teal)
	door_light = light(Vector3(23.0, 1.5, 0), Color(0.7, 0.85, 0.85), 1.0, 8)
	_dress()
	white_light = light(Vector3(23.2, 1.5, 0), Color(1, 1, 1), 0.0, 14)

## Ring lock on the slab: 4 dials (5 wedges each, pointer on top), 4 sync lights, a lever.
func _ring_lock(stone: Color, dark: Color, teal: Color) -> void:
	for i in 4:
		var z := -0.75 + i * 0.5
		var pv := Node3D.new()
		pv.position = Vector3(-0.07, -0.15, z)
		living_door.add_child(pv)
		var disc := cyl(Vector3.ZERO, 0.21, 0.05, stone, true, pv)
		disc.mesh.radial_segments = 20
		disc.rotation.z = PI / 2   # axis along X, face towards the agent (-X)
		var rim := cyl(Vector3(0.01, 0, 0), 0.235, 0.04, dark, true, pv)
		rim.rotation.z = PI / 2
		for k in 5:
			var th := k * TAU / 5.0
			var ln := box(Vector3(-0.026, cos(th + PI / 5) * 0.105, sin(th + PI / 5) * 0.105), Vector3(0.004, 0.21, 0.008), Color(0.05, 0.05, 0.08), false, 0.0, pv)
			ln.rotation.x = th + PI / 5
			var sp := Sprite3D.new()
			sp.shaded = false
			sp.position = Vector3(-0.03, cos(th) * 0.13, sin(th) * 0.13)
			sp.rotation = Vector3(0, -PI / 2, -th)   # upright pointing out from the hub, turns with the dial
			pv.add_child(sp)
		box(Vector3(-0.1, 0.06, z), Vector3(0.03, 0.05, 0.05), teal, false, 2.5, living_door)   # fixed pointer above the dial
		dials.append(pv)
		sync_lights.append(box(Vector3(-0.07, 0.42, -0.36 + i * 0.24), Vector3(0.04, 0.1, 0.1), dark, true, 0.0, living_door))
	lever = Node3D.new()
	lever.position = Vector3(-0.08, -0.72, 0)
	living_door.add_child(lever)
	box(Vector3(0.02, 0, 0), Vector3(0.06, 0.14, 0.22), dark, true, 0.0, lever)
	hero(box(Vector3(-0.12, 0.12, 0), Vector3(0.24, 0.05, 0.05), Color(0.85, 0.5, 0.15), true, 0.0, lever))
	box(Vector3(-0.25, 0.12, 0), Vector3(0.07, 0.09, 0.09), Color(0.85, 0.5, 0.15), true, 0.0, lever)

## Serpent gate dressing (static, world space): feathered serpents up both outer jambs,
## an alien face on the lintel, two weathered alien heads + rubble at the base. Box-built, ink outlined.
func _gate(stone: Color, dark: Color, teal: Color) -> void:
	for s in [-1.0, 1.0]:
		for k in 12:   # body: a chain of boxes snaking up the outer jamb
			var y := 0.45 + k * 0.19
			var zz: float = s * (1.62 + sin(k * 0.9) * 0.1)
			box(Vector3(23.38, y, zz), Vector3(0.12, 0.17, 0.15), stone if k % 2 else dark, true)
			if k % 3 == 1:   # feather tufts
				box(Vector3(23.36, y, zz + s * 0.12), Vector3(0.06, 0.05, 0.12), teal, false, 1.2)
		var hz: float = s * 1.62   # serpent head at the base, jaw open
		hero(box(Vector3(23.3, 0.3, hz), Vector3(0.3, 0.2, 0.26), stone, true))
		box(Vector3(23.12, 0.17, hz), Vector3(0.16, 0.06, 0.22), dark, true)
		box(Vector3(23.18, 0.36, hz), Vector3(0.02, 0.04, 0.2), teal, false, 2.0)   # eye slit
		_alien_head(Vector3(23.05, 0.0, s * 1.15), s, stone, dark, teal)
	# lintel: alien face, big slanted eyes
	hero(box(Vector3(23.33, 2.82, 0), Vector3(0.08, 0.36, 0.34), stone, true))
	box(Vector3(23.33, 2.98, 0), Vector3(0.08, 0.1, 0.46), stone, true)
	for e in [-1.0, 1.0]:
		var ey := box(Vector3(23.28, 2.86, e * 0.09), Vector3(0.02, 0.06, 0.14), dark, false)
		ey.rotation.x = e * 0.45
		box(Vector3(23.27, 2.86, e * 0.09), Vector3(0.01, 0.02, 0.05), teal, false, 2.0)
	_gate_age(stone, dark, teal)

## Make the gate sit in the facility: grimy stone, tired flickering teal, conduits and cables
## run into the frame, and a rubble/dust trail on the water in front. Visual only.
func _gate_age(stone: Color, dark: Color, teal: Color) -> void:
	var nodes: Array = get_children()
	for n in living_door.get_children():   # the slab and its long teal veins (not sync lights, pointers or the core)
		if n is MeshInstance3D and n.material_override is StandardMaterial3D and n.mesh is BoxMesh:
			var c: Color = n.material_override.albedo_color
			if c == stone or (c == teal and n.mesh.size[n.mesh.size.max_axis_index()] > 0.5):
				nodes.append(n)
	for n in nodes:
		if not (n is MeshInstance3D and n.material_override is StandardMaterial3D):
			continue
		var gp: Vector3 = n.global_position
		if gp.x < 22.6 or abs(gp.z) > 2.3:
			continue
		var m: StandardMaterial3D = n.material_override
		var sm := ShaderMaterial.new()
		if m.albedo_color == stone or m.albedo_color == dark:
			sm.shader = StoneGrime
			sm.set_shader_parameter("base", m.albedo_color.darkened(0.3))   # sit in the dark corridor grade
		elif m.albedo_color == teal and m.emission_enabled:
			sm.shader = GlowFlicker
			sm.set_shader_parameter("col", teal)
			sm.set_shader_parameter("energy", m.emission_energy_multiplier * 0.4)
		else:
			continue
		sm.next_pass = m.next_pass   # keep the ink outline
		n.material_override = sm
	var pipe := Color(0.42, 0.4, 0.36)
	for s in [-1.0, 1.0]:
		cyl(Vector3(23.42, 1.45, s * 1.98), 0.05, 2.9, pipe, true)          # conduit up the outer jamb
		for y in [0.5, 1.4, 2.3]:
			box(Vector3(23.47, y, s * 1.98), Vector3(0.06, 0.05, 0.14), RUST, true)   # brackets
		for k in 2:   # cable pair along the ceiling into the lintel, ends in a junction box
			var cb := cyl(Vector3(21.6, 2.93 - k * 0.07, s * (0.75 + k * 0.08)), 0.022, 3.5, Color(0.08, 0.08, 0.09), false)
			cb.rotation.z = PI / 2
		box(Vector3(23.38, 2.88, s * 0.8), Vector3(0.08, 0.16, 0.2), Color(0.45, 0.47, 0.5), true)
	var sag := cyl(Vector3(23.3, 2.4, -1.45), 0.02, 0.9, Color(0.08, 0.08, 0.09), false)   # one loose cable hanging off the lintel
	sag.rotation.x = 0.35
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	for k in 14:   # rubble poking out of the flood, thickest at the gate
		var x := rng.randf_range(21.4, 23.25)
		var sz := rng.randf_range(0.04, 0.09) * (0.6 + (x - 21.4) * 0.35)
		var r := box(Vector3(x, 0.27, rng.randf_range(-1.3, 1.3)), Vector3(sz, sz, sz * 1.3), Color(0.3, 0.29, 0.27) if k % 3 else Color(0.22, 0.21, 0.2), true)
		r.rotation = Vector3(rng.randf(), rng.randf(), rng.randf())
	for k in 6:   # stone dust floating on the water
		var d := box(Vector3(rng.randf_range(21.8, 23.2), 0.315, rng.randf_range(-1.0, 1.0)), Vector3(rng.randf_range(0.3, 0.7), 0.004, rng.randf_range(0.2, 0.5)), Color(0.3, 0.29, 0.27, 0.3))
		d.rotation.y = rng.randf() * PI

## A half-ruined stone alien head on the floor: tall cranium of cubes with chunks missing.
func _alien_head(o: Vector3, s: float, stone: Color, dark: Color, teal: Color) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7 if s > 0 else 11   # fixed ruin pattern, same every run
	box(o + Vector3(0, 0.1, 0), Vector3(0.3, 0.2, 0.22), dark, true)   # plinth
	for row in 4:
		var w := 0.14 + row * 0.05   # cranium widens upwards
		for c in 3:
			if row >= 2 and rng.randf() < 0.3:
				continue   # broken chunk
			box(o + Vector3(0, 0.28 + row * 0.11, (c - 1) * w / 3.0), Vector3(0.18, 0.11, w / 3.0), stone if (row + c) % 2 else dark, true)
	for e in [-1.0, 1.0]:
		var ey := box(o + Vector3(-0.1, 0.4, e * 0.05), Vector3(0.02, 0.05, 0.08), Color(0.05, 0.05, 0.08), false)
		ey.rotation.x = e * 0.5
	if s > 0:
		box(o + Vector3(-0.1, 0.41, 0.05), Vector3(0.01, 0.02, 0.03), teal, false, 1.5)   # one eye still faintly lit
	for k in 5:   # rubble
		var r := box(o + Vector3(rng.randf_range(-0.35, -0.05), 0.04, rng.randf_range(-0.25, 0.25)), Vector3.ONE * rng.randf_range(0.05, 0.1), stone, true)
		r.rotation = Vector3(rng.randf(), rng.randf(), rng.randf())

## Each dial's 5 glyphs for this round (agent_view.rounds[r].dials).
func dial_glyphs(ids: Array) -> void:
	for i in dials.size():
		var sps: Array = dials[i].get_children().filter(func(n): return n is Sprite3D)
		for k in sps.size():
			var tex: Texture2D = load("res://art/symbols/%s.svg" % [ids[i][k]])
			sps[k].texture = tex
			sps[k].pixel_size = 0.14 / tex.get_width()   # big enough to read from the door

## New round: whirl every dial two turns.
func spin_dials() -> void:
	for i in dial_ang.size():
		dial_ang[i] += TAU * 2.0

## What a ray hits on the ring lock: dial 0-3, 4 = the lever, -1 = nothing (nearest hit wins).
func ring_lock_pick(from: Vector3, dir: Vector3) -> int:
	var to := from + dir.normalized() * 6.0
	var spots: Array = dials.map(func(d): return [d.global_position, 0.24])
	spots.append([lever.to_global(Vector3(-0.15, 0.12, 0)), 0.16])
	var best := -1
	var best_d := INF
	for i in spots.size():
		var hit := Geometry3D.segment_intersects_sphere(from, to, spots[i][0], spots[i][1])
		if hit.size() > 0 and from.distance_to(hit[0]) < best_d:
			best_d = from.distance_to(hit[0])
			best = i
	return best

## Per frame: ease dials to their wedge, light the syncs, ease the lever back.
func animate_dials(pos: Array, syncs: int, open: bool, k: float) -> void:
	for i in dials.size():
		dial_ang[i] = lerp(dial_ang[i], -pos[i] * TAU / 5.0, k)
		dials[i].rotation.x = dial_ang[i]
		sync_lights[i].material_override.albedo_color = Color(1, 0.95, 0.5) if open or i < syncs else Color(0.36, 0.36, 0.36)
	lever_kick = lerp(lever_kick, 0.0, k * 0.5)
	lever.rotation.z = -lever_kick * 0.9

## Pouring water: columns wobble, chunks fall and loop, foam rings pulse on the surface.
func animate_pour(t: float, on: bool, level: float) -> void:
	for i in pours.size():
		var c: MeshInstance3D = pours[i]
		c.visible = on
		var h: float = 2.7 - level
		var jet := 2.6 if i == 0 else 1.0      # column 0 = the leaking vent: a fat jet you can't miss
		c.scale = Vector3((1.0 + sin(t * 17.0 + i) * 0.25) * jet, h / 2.6, (1.0 + cos(t * 13.0 + i) * 0.25) * jet)
		c.position.y = level + h * 0.5
		var sp: MeshInstance3D = splashes[i]
		sp.visible = on
		sp.position.y = level + 0.02
		var s := (1.0 + 0.6 * sin(t * 9.0 + i * 2.0)) * (2.0 if i == 0 else 1.0)
		sp.scale = Vector3(s, 1, s)
	for r in ripples.size():
		var rg: MeshInstance3D = ripples[r]
		rg.visible = on
		var ph := fposmod(t * 0.8 + float(rg.get_meta("phase")) + r * 0.11, 1.0)
		var rad := 0.3 + ph * 1.3
		rg.scale = Vector3(rad, 0.02, rad)
		rg.position.y = level + 0.015
		rg.material_override.albedo_color.a = 0.65 * (1.0 - ph)
	for j in drops.size():
		var dr: MeshInstance3D = drops[j]
		dr.visible = on
		var top := 2.65
		var span: float = max(0.1, top - level)
		var f := fposmod(t * 1.6 + (j % 4) * 0.25 + j * 0.07, 1.0)
		dr.position.y = top - f * span
		var big := 1.8 if j < 4 else 1.0       # drops 0-3 fall in the leak's jet
		dr.scale = Vector3((1.0 - f * 0.4) * big, 1.0 + f * 1.2, (1.0 - f * 0.4) * big)

## The cutscene's set dressing: blue door frame, blocked entry, fuse box, PIPELINE stencil,
## DANGER signs, lockers, crates, ceiling cables, grime band and rust drips. Flat colour only.
func _dress() -> void:
	var blue := Color(0.15, 0.3, 0.55)
	# doorway frame + the blocked way in
	box(Vector3(0.02, 1.1, -0.75), Vector3(0.12, 2.3, 0.12), blue, true)
	box(Vector3(0.02, 1.1, 0.75), Vector3(0.12, 2.3, 0.12), blue, true)
	box(Vector3(0.02, 2.25, 0), Vector3(0.12, 0.12, 1.62), blue, true)
	box(Vector3(-1.8, 1.5, -0.8), Vector3(3.4, 3, 0.15), TEAL_WALL)
	box(Vector3(-1.8, 1.5, 0.8), Vector3(3.4, 3, 0.15), TEAL_WALL)
	box(Vector3(-1.8, 2.95, 0), Vector3(3.4, 0.1, 1.6), Color(0.14, 0.22, 0.27))
	for r in [[-1.0, 0.35, 0.2, 0.9, 0.6, 0.6, 0.3], [-1.3, 0.9, -0.2, 0.7, 0.5, 0.7, -0.4], [-1.6, 1.4, 0.1, 1.0, 0.4, 0.5, 0.6]]:
		var rb := box(Vector3(r[0], r[1], r[2]), Vector3(r[3], r[4], r[5]), Color(0.38, 0.34, 0.3), true)
		rb.rotation.z = r[6]
	var cb := cyl(Vector3(-1.2, 1.9, 0), 0.12, 1.4, RUST, true)
	cb.rotation.x = PI / 2
	cb.rotation.z = 0.4
	light(Vector3(-1.0, 1.0, 0), Color(1, 0.35, 0.15), 0.8, 2.5)
	# fuse box + red alarm lamp beside the doorway, PIPELINE stencils
	box(Vector3(0.06, 1.5, -1.5), Vector3(0.12, 0.5, 0.35), Color(0.55, 0.57, 0.6), true)
	box(Vector3(0.12, 1.55, -1.5), Vector3(0.02, 0.12, 0.1), Color(0.9, 0.2, 0.15), false, 2.0)
	box(Vector3(0.08, 2.5, -1.5), Vector3(0.12, 0.14, 0.14), Color(1, 0.15, 0.1), true, 4.0)
	label("PIPELINE", Vector3(0.02, 1.0, -2.6), PI / 2, Color(0.85, 0.3, 0.3, 0.85), 110)
	label("PIPELINE", Vector3(9.98, 1.6, -2.5), -PI / 2, Color(0.85, 0.3, 0.3, 0.7), 90)
	label("PIPELINE  B-2", Vector3(15.0, 2.2, -1.99), 0.0, Color(0.9, 0.9, 0.85, 0.6), 70)
	# corridor DANGER sign (corridor pass comes later)
	var plate := box(Vector3(20.5, 1.9, 1.99), Vector3(0.7, 0.45, 0.03), Color(0.95, 0.8, 0.15), true)
	plate.rotation.y = PI
	label("DANGER", Vector3(0, 0.08, 0.02), 0.0, Color(0.7, 0.08, 0.05), 40, plate)
	label("HIGH PRESSURE", Vector3(0, -0.1, 0.02), 0.0, Color.BLACK, 24, plate)
	# V5 pipe room, re-laid from the cutscene's last frame (Blender models):
	prop("lockers", Vector3(9.55, 0, -3.1), -PI / 2)                 # back-left, one door ajar
	prop("debris_crate", Vector3(6.9, 0.0, -3.4), 0.6)                # broken crate + debris by the fire
	prop("debris_crate", Vector3(6.4, 0.0, 3.4), 2.2)                 # debris under the small flames, right
	prop("fuse_alarm", Vector3(3.5, 0, -4.99), 0.0)                   # fuse box + red alarm lamp, left wall
	painted_sign(Vector3(5.4, 1.75, -4.97), 0.0)                       # DANGER / PIPELINE, left wall (art from the video)
	painted_sign(Vector3(6.2, 1.8, 4.97), PI)                          # DANGER / PIPELINE, right wall
	painted_sign(Vector3(0.03, 1.7, -2.0), PI / 2)                     # beside the doorway, as in the walk-in shot
	label("PIPELINE", Vector3(2.0, 1.15, -4.97), 0.0, Color(0.8, 0.3, 0.3, 0.8), 110)   # stencil on the left wall
	# Muse's props (Blender, 2 Dec 2026)
	prop("crate_ammo", Vector3(1.5, 0, 3.7), -0.25)                    # by the doorway, as in the walk-in shot
	prop("crate_ammo_open", Vector3(1.3, 0, -3.9), 0.35)
	prop("debris_pack", Vector3(5.7, 0, -2.4), 0.8)                    # rubble by the fire
	prop("cable_tray", Vector3(2.6, 2.78, -3.9), 0.0)                  # origin = ceiling mount point
	prop("cable_tray", Vector3(7.2, 2.78, 3.9), 0.0)
	prop("wall_pipes", Vector3(2.4, 1.15, -4.82), 0.0)                 # along the left wall
	prop("fire_extinguisher", Vector3(0.8, 0.95, 4.86), PI)            # beside the doorway (not in the intro shots)
	prop("floor_drain", Vector3(4.6, 0.001, 1.2), 0.0)                 # under the flood water
	prop("bucket_mop", Vector3(9.0, 0, 4.2), 2.4)                      # back-right corner (not in the intro shots)
	# corridor pass (V5g): same kit as the pipe room — lockers, crates, debris, pipes, trays, signs, alarm
	prop("lockers", Vector3(12.3, 0, 1.75), PI)
	prop("crate_ammo", Vector3(15.6, 0, 1.62), PI + 0.15)
	prop("crate_ammo_open", Vector3(21.6, 0, -1.55), 0.2)
	prop("debris_pack", Vector3(11.8, 0, 0.6), 1.9)
	prop("debris_crate", Vector3(16.3, 0, -1.35), 2.6)
	prop("wall_pipes", Vector3(19.4, 1.45, -1.84), 0.0)
	prop("wall_pipes", Vector3(14.6, 1.9, 1.84), PI)
	prop("cable_tray", Vector3(13.2, 2.78, -1.2), 0.0)
	prop("cable_tray", Vector3(20.4, 2.78, 1.1), 0.0)
	prop("fuse_alarm", Vector3(21.2, 0, -1.99), 0.0)
	painted_sign(Vector3(16.1, 1.7, -1.97), 0.0)
	painted_sign(Vector3(22.4, 1.75, 1.97), PI)
	# ceiling cables
	for cz in [-3.6, -2.4, 3.3]:
		var cab := cyl(Vector3(5.0, 2.97, cz), 0.025, 10.0, Color(0.05, 0.05, 0.06))
		cab.rotation.z = PI / 2
	for cz in [-1.55, 1.55]:
		var cab := cyl(Vector3(17.0, 2.95, cz), 0.03, 14.0, Color(0.05, 0.05, 0.06))
		cab.rotation.z = PI / 2
	# (grime, waterline, rust streaks and scuffs now come from the wall shader)

## Recolour every mesh whose name starts with `part` (the vent's ID ring).
func _recolour(n: Node, part: String, col: Color) -> void:
	for c in n.find_children(part + "*", "MeshInstance3D", true, false):
		for si in c.mesh.get_surface_count():
			var m: Material = c.get_surface_override_material(si)
			if m is StandardMaterial3D:
				(m as StandardMaterial3D).albedo_color = col

## The burst vent: water pours out of it (pour column 0 moves under that vent).
func set_burst_vent(index: int) -> void:
	var p: Vector3 = vent_info[index]["pos"]
	pours[0].position = Vector3(p.x, pours[0].position.y, p.z)
	var jm: StandardMaterial3D = pours[0].material_override     # brighter, whiter jet than the murky ceiling pours
	jm.albedo_color = Color(0.78, 0.9, 0.95, 0.8)
	jm.emission = Color(0.55, 0.7, 0.75)
	for j in 4:
		drops[j].position = Vector3(p.x, drops[j].position.y, p.z)
	splashes[0].position = Vector3(p.x, splashes[0].position.y, p.z)
	for j in 2:
		ripples[j].position = Vector3(p.x, ripples[j].position.y, p.z)

## The agent turned a wrong handle: a vent on that line bursts too (pour column 1 moves under it; one extra is enough).
func burst_extra(index: int) -> void:
	if pours.size() < 2:
		return
	var p: Vector3 = vent_info[index]["pos"]
	pours[1].position = Vector3(p.x, pours[1].position.y, p.z)
	for j in range(4, 8):
		drops[j].position = Vector3(p.x, drops[j].position.y, p.z)
	splashes[1].position = Vector3(p.x, splashes[1].position.y, p.z)
	for j in range(2, 4):
		ripples[j].position = Vector3(p.x, ripples[j].position.y, p.z)

## A sign plate showing the DANGER / PIPELINE sign painted in the cutscene.
func painted_sign(pos: Vector3, rot_y: float) -> void:
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.62, 0.57)
	q.mesh = qm
	var m := StandardMaterial3D.new()
	m.albedo_texture = TEX["sign"]
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.emission_enabled = true
	m.emission_texture = TEX["sign"]
	m.emission_energy_multiplier = 0.4
	q.material_override = m
	q.position = pos
	q.rotation.y = rot_y
	add_child(q)

## Load a Blender prop (.glb) and turn its flat colours into cel-shaded toon + black outline.
func prop(name: String, pos: Vector3, rot_y := 0.0, parent: Node3D = null, grow := 0.014) -> Node3D:
	var ps: PackedScene = load(PROP_DIR % name)
	var n: Node3D = ps.instantiate()
	n.position = pos
	n.rotation.y = rot_y
	(parent if parent else self).add_child(n)
	_toonify(n, grow, not name.begins_with("vent"))   # vents keep their gameplay colours
	return n

## Art theme matched to the Meshy soldier: pull a flat colour halfway to a muted olive/khaki of the same brightness.
static func soldier_grade(col: Color, k := 0.5) -> Color:
	var l := col.get_luminance()
	var olive := Color(l * 1.08, l * 1.05, l * 0.86, col.a)
	return col.lerp(olive, k)

const NO_OUTLINE := ["vent_text", "rust", "streak", "slit", "grime", "worn", "label", "door_line", "t1", "t2", "t3", "gash", "dent"]

func _toonify(n: Node, grow: float, grade := false) -> void:
	if n is MeshInstance3D:
		var mi: MeshInstance3D = n
		var outline := true
		for pre in NO_OUTLINE:
			if String(mi.name).begins_with(pre):
				outline = false
		for si in mi.mesh.get_surface_count():
			var src := mi.get_active_material(si)
			var col := Color(0.5, 0.5, 0.5)
			var nm := ""
			if src is BaseMaterial3D:
				col = (src as BaseMaterial3D).albedo_color.srgb_to_linear()   # back to the values set in Blender
				nm = src.resource_name
			if nm == "stencil":
				col = Color(0.82, 0.88, 0.95)     # pale stencil so VENT 1/2/3 reads on the painted duct
			var m := mat(col, outline, 3.0 if "glow" in nm else 0.0)
			if PROP_TEX.has(nm):   # paint it with the cutscene's artwork; keep the black outline pass
				var pt: Array = PROP_TEX[nm]
				var sm := ShaderMaterial.new()
				sm.shader = PropPaint
				sm.set_shader_parameter("paint", TEX[pt[0]])
				sm.set_shader_parameter("scale", float(pt[1]))
				sm.set_shader_parameter("tint", pt[2])
				if outline:
					sm.next_pass = m.next_pass
					m.next_pass.grow_amount = grow
				mi.set_surface_override_material(si, sm)
				continue
			if outline:
				m.next_pass.grow_amount = grow
			mi.set_surface_override_material(si, m)
	for c in n.get_children():
		_toonify(c, grow, grade)

## Fire: flames flicker in scale (same wobble as the pours), embers rise and loop.
func animate_fire(t: float) -> void:
	for i in flames.size():
		var f: MeshInstance3D = flames[i]
		f.scale = Vector3.ONE    # the flame shader animates itself
	for fl in fire_lights:       # the light moves and flickers with the flames
		var c0: Vector3 = fl.get_meta("c")
		fl.position = c0 + Vector3(sin(t * 7.0) * 0.12, sin(t * 11.0) * 0.08, cos(t * 9.0) * 0.12)
		fl.light_energy = 1.4 + sin(t * 13.0) * 0.35 + sin(t * 23.0) * 0.2
	for sq in smoke_cols:        # smoke rises, drifts, fades, loops
		var c1: Vector3 = sq.get_meta("c")
		var ph := fposmod(t * 0.12 + float(sq.get_meta("phase")), 1.0)
		sq.position = c1 + Vector3(sin(t * 0.4 + ph * 6.0) * 0.3, 0.9 + ph * 2.0, cos(t * 0.3) * 0.2)
		sq.scale = Vector3.ONE * (0.7 + ph * 0.9)
		sq.material_override.set_shader_parameter("fade", sin(ph * PI))
	for j in embers.size():
		var e: MeshInstance3D = embers[j]
		var f2 := fposmod(t * 0.45 + j * 0.13, 1.0)
		var c: Vector3 = e.get_meta("c")
		e.position = Vector3(c.x + sin(j * 2.3 + t) * 0.35, 0.4 + f2 * 2.2, c.z + cos(j * 1.7) * 0.3)
		e.visible = f2 < 0.9

## Rectangles the agent may stand in (xmin, xmax, zmin, zmax).
## crouch: duct allowed. shimmy: gap allowed. hatch_open: alcove <-> corridor.
func walkable(p: Vector3, side_open: bool, crouch := false, shimmy := false, hatch_open := false) -> bool:
	var rects := [[0.3, 10.0, -4.7, 4.7], [9.7, 23.3, -1.7, 1.7]]
	if side_open:
		rects.append([13.25, 13.95, -2.6, -1.5])
		rects.append([12.3, 15.7, -4.7, -2.3])
		rects.append(JUMP_ROOM)
		rects.append(ALCOVE)
		if crouch:
			rects.append(DUCT)
		if shimmy:
			rects.append(GAP)
		if hatch_open:
			rects.append(HATCH)
	for r in rects:
		if p.x >= r[0] and p.x <= r[1] and p.z >= r[2] and p.z <= r[3]:
			return true
	return false

# ---------------------------------------------------------------- V6 co-op: agent-side physical clues
# (new, separate from the room build above: valve bank + gauges, vent steam, floor sign, breaker panel)
const POS_FLOOR_SIGN := Vector3(16.9, 0, 1.0)     # where the agent stands to read the floor sign
const POS_BREAKERS := Vector3(11.4, 0, -1.0)      # ...and the lift breaker panel
var steam: Array = []                              # steam clouds on the dry vents

## The valve bank on the right-hand wall: 6 handles (colour + shape), each piped up into the ceiling, and
## 3 pressure gauges mounted on the lines above them (needle + green band). Only the agent ever sees these.
const BANK_Z := 4.98                               # wall face; the bank faces the room (-z)
const HANDLE_XS := [5.25, 4.75, 4.25, 3.75, 3.25, 2.75]    # left to right as he faces the wall (+z): x falls
const HANDLE_Y := 1.15
const GAUGE_XS := [5.0, 4.0, 3.0]
const GAUGE_Y := 1.85
const HANDLE_COLS := [Color(0.86, 0.17, 0.13), Color(0.97, 0.64, 0.08), Color(0.2, 0.7, 0.3),
	Color(0.18, 0.44, 0.92), Color(0.58, 0.3, 0.85), Color(0.97, 0.45, 0.72)]
const GREEN_LO := 0.42
const GREEN_HI := 0.58
const DIAL_SWEEP := 2.3                            # needle angle either side of straight up at 0 / 1
var handles: Array = []      # the turning part of each handle (spins about the wall normal)
var needles: Array = []      # needle pivot per gauge

## A node on the wall facing the room: local +z = toward the agent, local +x = his right.
func _on_wall(x: float, y: float, dz: float) -> Node3D:
	var n := Node3D.new()
	n.position = Vector3(x, y, BANK_Z - dz)
	n.rotation.y = PI
	add_child(n)
	return n

func valve_bank(names: Array) -> void:
	var plate := box(Vector3(4.0, 1.6, BANK_Z + 0.01), Vector3(3.3, 1.9, 0.04), Color.WHITE)
	plate.material_override = wall_mat(Color(0.34, 0.36, 0.35), true)      # grimy steel, same shader as the walls
	for r in [[4.0, 2.55, 3.4, 0.07], [4.0, 0.65, 3.4, 0.07]]:
		box(Vector3(r[0], r[1], BANK_Z - 0.02), Vector3(r[2], r[3], 0.05), Color(0.16, 0.17, 0.17), true)
	var hdr := cyl(Vector3(4.0, 2.78, BANK_Z - 0.1), 0.07, 3.0, RUST, true)    # header main the six lines feed
	hdr.rotation.z = PI / 2
	for i in HANDLE_XS.size():
		var x: float = HANDLE_XS[i]
		cyl(Vector3(x, (HANDLE_Y + 2.78) / 2, BANK_Z - 0.1), 0.045, 2.78 - HANDLE_Y, RUST, true)
		var stub := cyl(Vector3(x, HANDLE_Y, BANK_Z - 0.14), 0.065, 0.2, Color(0.4, 0.42, 0.42), true)
		stub.rotation.x = PI / 2
		var root := _on_wall(x, HANDLE_Y, 0.26)
		var turn := Node3D.new()
		root.add_child(turn)
		var col: Color = HANDLE_COLS[i]
		var mi := MeshInstance3D.new()
		match String(names[i][1]):
			"circle":
				var tm := TorusMesh.new()
				tm.inner_radius = 0.08
				tm.outer_radius = 0.13
				mi.mesh = tm
				mi.rotation.x = PI / 2
			"square":
				var bm := BoxMesh.new()
				bm.size = Vector3(0.22, 0.22, 0.05)
				mi.mesh = bm
			_:
				var pm := PrismMesh.new()
				pm.size = Vector3(0.27, 0.24, 0.05)
				mi.mesh = pm
		mi.material_override = mat(col, true)
		hero(mi)
		turn.add_child(mi)
		box(Vector3(0, 0, 0.03), Vector3(0.2, 0.035, 0.03), Color(0.12, 0.12, 0.13), false, 0.0, turn)   # spoke: the turn reads
		var hub := cyl(Vector3(0, 0, 0.04), 0.035, 0.05, Color(0.2, 0.2, 0.21), true, turn)
		hub.rotation.x = PI / 2
		handles.append(turn)
		var tag := _on_wall(x, HANDLE_Y + 0.3, 0.17)            # painted name tag over the handle, in front of its pipe: never colour alone
		box(Vector3.ZERO, Vector3(0.44, 0.2, 0.02), Color(0.86, 0.82, 0.7), true, 0.0, tag)
		box(Vector3(0, 0.085, 0.012), Vector3(0.44, 0.03, 0.005), col, false, 0.0, tag)
		var l := label("%s\n%s" % [String(names[i][0]).to_upper(), String(names[i][1]).to_upper()], Vector3(0, -0.012, 0.015), 0.0, Color(0.08, 0.08, 0.08), 26, tag)
		l.pixel_size = 0.0027
		l.line_spacing = -6
	for g in GAUGE_XS.size():
		var root := _on_wall(GAUGE_XS[g], GAUGE_Y, 0.2)
		var rim := cyl(Vector3.ZERO, 0.25, 0.07, Color(0.22, 0.23, 0.22), true, root)
		rim.rotation.x = PI / 2
		hero(rim)
		var face := cyl(Vector3(0, 0, 0.03), 0.215, 0.02, Color(0.9, 0.86, 0.74), false, root)
		face.rotation.x = PI / 2
		(face.mesh as CylinderMesh).radial_segments = 32
		for k in 36:     # the scale: red ends, green band, dark ticks between
			var v := (k + 0.5) / 36.0
			var a := lerpf(-DIAL_SWEEP, DIAL_SWEEP, v)
			var zone := v > GREEN_LO and v < GREEN_HI or v < 0.12 or v > 0.88
			var c := Color(0.2, 0.68, 0.3) if v > GREEN_LO and v < GREEN_HI else (Color(0.82, 0.2, 0.14) if zone else Color(0.25, 0.25, 0.24))
			var seg := box(Vector3(sin(a), cos(a), 0) * 0.165 + Vector3(0, 0, 0.045), Vector3(0.03, 0.05 if zone else 0.025, 0.006), c, false, 0.0, root)
			seg.rotation.z = -a
		var num := label(str(g + 1), Vector3(0, -0.105, 0.05), 0.0, Color(0.1, 0.1, 0.1), 40, root)
		num.pixel_size = 0.004
		var pivot := Node3D.new()
		pivot.position = Vector3(0, 0, 0.055)
		root.add_child(pivot)
		var nd := box(Vector3(0, 0.075, 0), Vector3(0.024, 0.19, 0.01), Color(0.06, 0.06, 0.07), true, 0.0, pivot)
		hero(nd)
		cyl(Vector3(0, 0, 0.01), 0.028, 0.03, Color(0.1, 0.1, 0.1), true, pivot).rotation.x = PI / 2
		needles.append(pivot)
	set_needles([0.0, 0.0, 0.0])

## Needle positions 0..1 (host state, agent screen only).
func set_needles(v: Array) -> void:
	for g in needles.size():
		needles[g].rotation.z = -lerpf(-DIAL_SWEEP, DIAL_SWEEP, clampf(v[g], 0.0, 1.0))

## Thin steam on the eight dry vents (atmosphere only); the leaking one gets the water jet instead.
func vent_steam(leak: int) -> void:
	# soft round puffs (radial-gradient texture), two per vent, instead of flat slabs
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.45, Color(1, 1, 1, 0.55))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 128
	tex.height = 128
	for i in vent_info.size():
		if i == leak:
			continue
		for k in 2:
			var q := MeshInstance3D.new()
			var qm := QuadMesh.new()
			qm.size = Vector2(1.3, 1.3) if k == 0 else Vector2(0.95, 1.1)
			q.mesh = qm
			var sm := StandardMaterial3D.new()
			sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			sm.albedo_texture = tex
			sm.albedo_color = Color(0.82, 0.88, 0.9, 0.35)
			sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			q.material_override = sm
			q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			q.position = vent_info[i]["pos"] + (Vector3(0, -0.6, 0) if k == 0 else Vector3(0.15, -1.05, 0.1))
			add_child(q)
			steam.append(q)
	set_burst_vent(leak)

func animate_steam(t: float, thin: bool) -> void:
	for i in steam.size():
		var q: MeshInstance3D = steam[i]
		q.material_override.albedo_color.a = (0.22 if thin else 0.35) + sin(t * 2.0 + i * 1.3) * 0.08
		q.scale = Vector3.ONE * (1.0 + sin(t * 1.4 + i) * 0.08)

## Floor sign by the lift: one digit of the lift code (the van can't see it).
func floor_sign(n: int) -> void:
	var plate := box(Vector3(16.9, 1.95, 1.98), Vector3(0.9, 0.55, 0.03), Color(0.15, 0.2, 0.3), true)
	plate.rotation.y = PI
	label("SUBLEVEL", Vector3(0, 0.12, 0.02), 0.0, Color(0.9, 0.9, 0.85), 30, plate)
	label(str(n), Vector3(0, -0.1, 0.02), 0.0, Color(1, 0.85, 0.2), 64, plate)

## Lift breaker panel on the corridor wall: 8 numbered breakers, lamp lit = ON. No bus tags: only the van has
## the wiring. set_lamps() relights them after every flip.
var lamp_meshes: Array = []
func breaker_panel(lamps: Array) -> void:
	var pan := box(Vector3(11.4, 1.45, -1.97), Vector3(1.3, 0.8, 0.06), Color(0.5, 0.52, 0.5), true)
	label("BREAKERS", Vector3(0, 0.33, 0.04), 0.0, Color.BLACK, 24, pan)
	for i in lamps.size():
		@warning_ignore("integer_division")
		var lp := Vector3(-0.45 + (i % 4) * 0.3, 0.12 - (i / 4) * 0.3, 0.04)
		box(lp, Vector3(0.09, 0.12, 0.03), Color(0.15, 0.15, 0.16), false, 0.0, pan)
		lamp_meshes.append(box(lp + Vector3(0, 0.1, 0.01), Vector3(0.05, 0.035, 0.02), Color.WHITE, false, 0.0, pan))
		label(str(i + 1), lp + Vector3(0, -0.11, 0.01), 0.0, Color.BLACK, 20, pan)
	set_lamps(lamps)
	# TEST breaker (key 0): first-run practice, wired to nothing
	var tp := box(Vector3(12.25, 1.45, -1.97), Vector3(0.3, 0.5, 0.06), Color(0.85, 0.7, 0.2), true)
	label("TEST", Vector3(0, 0.17, 0.04), 0.0, Color.BLACK, 20, tp)
	box(Vector3(0, -0.02, 0.04), Vector3(0.09, 0.12, 0.03), Color(0.15, 0.15, 0.16), false, 0.0, tp)
	test_lamp_mesh = box(Vector3(0, 0.08, 0.05), Vector3(0.05, 0.035, 0.02), Color.WHITE, false, 0.0, tp)
	label("0", Vector3(0, -0.14, 0.05), 0.0, Color.BLACK, 20, tp)
	test_lamp(false)

var test_lamp_mesh: MeshInstance3D
func test_lamp(on: bool) -> void:
	var m: StandardMaterial3D = test_lamp_mesh.material_override
	m.albedo_color = Color(1, 0.75, 0.2) if on else Color(0.12, 0.14, 0.12)
	m.emission_enabled = on
	m.emission = Color(1, 0.75, 0.2)

func set_lamps(lamps: Array) -> void:
	for i in lamp_meshes.size():
		var m: StandardMaterial3D = lamp_meshes[i].material_override
		m.albedo_color = Color(0.3, 1, 0.4) if lamps[i] else Color(0.12, 0.14, 0.12)
		m.emission_enabled = lamps[i]
		m.emission = Color(0.3, 1, 0.4)
		m.emission_energy_multiplier = 2.0
