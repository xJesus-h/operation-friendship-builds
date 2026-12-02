extends RefCounted
## Mission 1 real-time intro, played in the actual room with the actual Blender models (V5 decision 3).
## 0.0  walk in through the room            (camera behind / beside him)
## 2.4  the ceiling main bursts, water pours (camera looks up)
## 4.3  the pipe comes down and floors him   (camera watches the fall)
## 6.0  pinned under the pipe in the water   (the video's last-frame angle)
## 8.6  camera glides into his eyes -> exactly the first-person gameplay camera; 10.0 handover.

const World := preload("res://scripts/world.gd")
const LEN := 10.0
const MESHY := preload("res://art/meshy/soldier_meshy.glb")   # Meshy soldier, Mixamo rig (Walking / Running)
## Bones aimed by the poses: key -> [bone, child it points at]. Parent-first order.
const AIM := {"neck": ["Neck", "Head"], "arm_L": ["LeftArm", "LeftForeArm"], "fore_L": ["LeftForeArm", "LeftHand"],
	"arm_R": ["RightArm", "RightForeArm"], "fore_R": ["RightForeArm", "RightHand"],
	"thigh_L": ["LeftUpLeg", "LeftLeg"], "shin_L": ["LeftLeg", "LeftFoot"],
	"thigh_R": ["RightUpLeg", "RightLeg"], "shin_R": ["RightLeg", "RightFoot"]}
## Poses = bone directions in the body's own space (+Y up, +Z his front, +X his left).
const POSE_STAND := {"neck": Vector3(0, 1, 0.08), "arm_L": Vector3(0.2, -1, 0.02), "fore_L": Vector3(0.08, -1, 0.15),
	"arm_R": Vector3(-0.2, -1, 0.02), "fore_R": Vector3(-0.08, -1, 0.15),
	"thigh_L": Vector3(0.04, -1, 0), "shin_L": Vector3(0.02, -1, -0.03), "thigh_R": Vector3(-0.04, -1, 0), "shin_R": Vector3(-0.02, -1, -0.03)}
## Pinned on his back: arms up on the pipe, right knee raised over it, chin up to look down his body.
const POSE_LIE := {"neck": Vector3(0, 0.7, 0.7), "arm_L": Vector3(0.3, -0.35, 0.9), "fore_L": Vector3(0.05, -0.6, 0.8),
	"arm_R": Vector3(-0.3, -0.4, 0.88), "fore_R": Vector3(-0.05, -0.65, 0.75),
	"thigh_L": Vector3(0.06, -1, 0.08), "shin_L": Vector3(0.02, -1, 0.04), "thigh_R": Vector3(-0.06, -0.45, 0.9), "shin_R": Vector3(0, -1, -0.2)}
## Camera keys: [time, position, look-at]
const SHOTS := [
	[0.0, Vector3(0.05, 1.7, 0.6), Vector3(3.0, 1.25, -0.1)],      # over his shoulder, walking in (cutscene frame 1)
	[2.2, Vector3(0.9, 1.65, 0.65), Vector3(3.6, 1.3, 0.0)],
	[2.6, Vector3(1.8, 1.2, 1.3), Vector3(5.4, 2.85, 0.2)],
	[3.9, Vector3(1.9, 1.15, 1.25), Vector3(4.0, 2.6, 0.0)],
	[4.3, Vector3(1.2, 1.5, -1.8), Vector3(3.0, 1.0, 0.0)],
	[5.7, Vector3(1.3, 1.45, -1.7), Vector3(3.1, 0.35, 0.0)],
	[6.3, Vector3(2.05, 1.05, -1.0), Vector3(3.0, 0.35, 0.25)],     # low by his head, down his body to the pipe (last frame)
	[8.3, Vector3(1.9, 1.1, -0.8), Vector3(3.0, 0.4, 0.15)],
]
const BURST_T := 2.8
const FALL_T := 4.3
const FALL_LEN := 0.55
const GLIDE_T := 8.3

var game
var body: Node3D
var skel: Skeleton3D
var anim: AnimationPlayer
var bones := {}      # pose key -> [bone idx, child idx]
var to_skel: Basis   # body-space direction -> skeleton space
var cam: Camera3D
var stand_xf: Transform3D
var lie_xf: Transform3D

func _init(g) -> void:
	game = g
	body = MESHY.instantiate()
	g.world.add_child(body)
	skel = body.find_children("*", "Skeleton3D", true, false)[0]
	anim = body.find_children("*", "AnimationPlayer", true, false)[0]
	for k in AIM:
		bones[k] = [skel.find_bone("mixamorig_" + AIM[k][0]), skel.find_bone("mixamorig_" + AIM[k][1])]
	var rel := Transform3D.IDENTITY
	var n: Node = skel
	while n != body:
		rel = (n as Node3D).transform * rel
		n = n.get_parent()
	to_skel = rel.basis.orthonormalized().inverse()
	_toon(body)
	var hips := rel * skel.get_bone_global_rest(skel.find_bone("mixamorig_Hips")).origin
	# lying on his back, head toward the door, the pipe across his thighs (hips land at x 2.75)
	var lb := Basis.from_euler(Vector3(-PI / 2, PI / 2, 0))
	lie_xf = Transform3D(lb, Vector3(2.75, 0.17, 0.0) - lb * hips)
	stand_xf = Transform3D(Basis.from_euler(Vector3(0, PI / 2, 0)), Vector3(1.0, 0, 0.1))
	body.visible = false
	cam = Camera3D.new()
	cam.fov = 62
	cam.near = 0.05
	g.add_child(cam)

func start() -> void:
	body.visible = true
	game.hud.visible = false
	cam.make_current()
	update(0.0)

func finish() -> void:
	body.visible = false
	game.hud.visible = true
	game.world.pipe.position = World.PIPE_POS
	game.world.pipe.rotation = Vector3(0, 0.45, 0)
	game.cam.make_current()

static func _ease(x: float) -> float:
	x = clamp(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)

## Cel shading + black outline, same look as the Blender props (keeps Meshy's colour texture).
func _toon(n: Node) -> void:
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

## Point each posed bone along its direction, blending pose a -> b by k. Parents first.
func _pose(a: Dictionary, b: Dictionary, k: float) -> void:
	for key in AIM:
		if not (a.has(key) or b.has(key)):
			continue
		var da: Vector3 = Vector3(a.get(key, b.get(key))).normalized()
		var db: Vector3 = Vector3(b.get(key, da)).normalized()
		var want := (to_skel * da.slerp(db, k)).normalized()
		var bi: int = bones[key][0]
		var g := skel.get_bone_global_pose(bi)
		var cur := (skel.get_bone_global_pose(bones[key][1]).origin - g.origin).normalized()
		if cur.dot(want) > 0.9999:
			continue
		var ng := Basis(Quaternion(cur, want)) * g.basis.orthonormalized()
		var pb := skel.get_bone_global_pose(skel.get_bone_parent(bi)).basis.orthonormalized()
		skel.set_bone_pose_rotation(bi, Quaternion((pb.inverse() * ng).orthonormalized()))

func update(t: float) -> void:
	_update_body(t)
	_update_pipe(t)
	_update_camera(t)

func _update_body(t: float) -> void:
	if t < FALL_T:
		# walk in: stride from the doorway side to just short of the pipe's landing spot
		var k := _ease(t / 2.4)
		var xf := stand_xf
		xf.origin = stand_xf.origin.lerp(Vector3(2.45, 0, 0.1), k)
		var walking := t < 2.4
		if walking:
			anim.assigned_animation = "Walking"
			anim.seek(fmod(t, anim.current_animation_length), true)
		else:
			skel.reset_bone_poses()
			_pose(POSE_STAND, POSE_STAND, 0.0)
		if t > 2.6:   # looks up at the bursting main
			_pose({"neck": Vector3(0, 1, 0.08)}, {"neck": Vector3(0, 0.85, -0.5)}, _ease((t - 2.6) / 0.5))
		body.transform = xf
	else:
		# knocked flat: the body swings down onto its back, joints go to the pinned pose
		var k := _ease((t - FALL_T) / FALL_LEN)
		var from := stand_xf
		from.origin = Vector3(2.45, 0, 0.1)
		var q := Quaternion(from.basis).slerp(Quaternion(lie_xf.basis), k)
		body.transform = Transform3D(Basis(q), from.origin.lerp(lie_xf.origin, k))
		skel.reset_bone_poses()
		var lie := POSE_LIE.duplicate()
		if t > FALL_T + 1.2:   # a small struggle once pinned
			lie["arm_L"] = POSE_LIE["arm_L"] + Vector3(0, sin(t * 5.0) * 0.12, 0)
			lie["arm_R"] = POSE_LIE["arm_R"] + Vector3(0, sin(t * 5.0 + 1.0) * 0.12, 0)
		_pose(POSE_STAND, lie, _ease((t - FALL_T) / (FALL_LEN + 0.6)))

func _update_pipe(t: float) -> void:
	var pipe: Node3D = game.world.pipe
	var rest := World.PIPE_POS
	if t < FALL_T:
		pipe.position = rest + Vector3(0.35, 2.25, 0.0)       # still up in the ceiling run
		pipe.rotation = Vector3(0.0, 0.45, 0.0)
		if t > BURST_T:   # it shudders once the main bursts
			pipe.position += Vector3(sin(t * 60.0) * 0.01, sin(t * 47.0) * 0.012, 0)
	else:
		var k := clampf((t - FALL_T) / FALL_LEN, 0.0, 1.0)
		var y := (1.0 - k * k) * 2.25                          # falls, accelerating
		if k >= 1.0:   # a short bounce as it lands on him
			var b := t - FALL_T - FALL_LEN
			y = maxf(0.0, sin(b * 14.0) * 0.08 * exp(-b * 6.0))
		pipe.position = rest + Vector3(0.35 * (1.0 - k), y, 0.0)
		pipe.rotation = Vector3(0.25 * (1.0 - k), 0.45, 0.0)

func _update_camera(t: float) -> void:
	if t >= GLIDE_T:
		# glide from the last shot into the first-person camera: same place, same view at the handover
		var last: Array = SHOTS[SHOTS.size() - 1]
		var from := Transform3D(Basis(), last[1]).looking_at(last[2], Vector3.UP)
		var k := _ease((t - GLIDE_T) / (LEN - GLIDE_T - 0.4))
		var to: Transform3D = game.cam.global_transform
		cam.global_transform = Transform3D(Basis(Quaternion(from.basis).slerp(Quaternion(to.basis), k)), from.origin.lerp(to.origin, k))
		cam.fov = lerpf(62.0, game.cam.fov, k)
		body.visible = k < 0.7     # don't fly through his own head on the way in
		return
	var i := 0
	while i < SHOTS.size() - 1 and t >= float(SHOTS[i + 1][0]):
		i += 1
	var a: Array = SHOTS[i]
	var b: Array = SHOTS[min(i + 1, SHOTS.size() - 1)]
	var span := float(b[0]) - float(a[0])
	var k := _ease((t - float(a[0])) / span) if span > 0.0 else 0.0
	var pos: Vector3 = (a[1] as Vector3).lerp(b[1], k)
	var look: Vector3 = (a[2] as Vector3).lerp(b[2], k)
	if t > FALL_T and t < FALL_T + 0.5:   # impact shake
		pos += Vector3(randf() - 0.5, randf() - 0.5, 0) * 0.05
	cam.global_transform = Transform3D(Basis(), pos).looking_at(look, Vector3.UP)
