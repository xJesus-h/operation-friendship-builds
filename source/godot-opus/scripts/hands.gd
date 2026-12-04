extends Node3D
## First-person hands, always at the bottom of the frame. Child of the camera.
## Low-poly but jointed: sleeve, cuff, palm, thumb (2 joints), 4 fingers (2 joints each).
## Index finger curls on its own so the agent can POINT and PRESS.
## Poses are lerped; effort (0..1) drives lifts/heaves; moving adds a walk bob.

## Pose = [position (right hand; left is mirrored), rot x (pitch), rot z (roll),
##         finger curl, index curl, thumb curl]
## A pose name ending in "/L" is the left hand's own pose (otherwise right is mirrored).
const POSES := {
	"idle":    [Vector3(0.28, -0.25, -0.55), -0.10, 0.20, 0.55, 0.45, 0.35],
	"ready":   [Vector3(0.25, -0.22, -0.52), -0.05, 0.10, 0.35, 0.25, 0.20],
	"lowered": [Vector3(0.36, -0.62, -0.40), -0.40, 0.25, 0.45, 0.40, 0.30],   # out of the way (reading a wall up close)
	"push":    [Vector3(0.19, -0.13, -0.54),  0.25, 0.40, 0.05, 0.05, 0.05],
	"lift":    [Vector3(0.17, -0.15, -0.52),  0.55, 0.25, 1.25, 1.25, 1.00],
	"heave":   [Vector3(0.22, -0.24, -0.55),  0.30, 0.10, 1.45, 1.45, 1.10],
	"crowbar": [Vector3(0.24, -0.22, -0.55),  0.10, 0.05, 1.40, 1.40, 1.10],
	"crowbar/L": [Vector3(0.08, -0.19, -0.80), 0.15, -0.3, 1.40, 1.40, 1.10],
	"point":   [Vector3(0.18, -0.19, -0.55), -0.05, 0.10, 1.45, 0.00, 1.00],
	"point/L": [Vector3(-0.30, -0.27, -0.58), -0.10, -0.25, 0.70, 0.60, 0.40],
	"pinch":   [Vector3(0.20, -0.19, -0.55),  0.00, 0.30, 1.30, 0.55, 0.65],
	"crouch":  [Vector3(0.26, -0.25, -0.48), -0.45, 0.35, 0.25, 0.20, 0.20],
	"jump":    [Vector3(0.38, -0.14, -0.45), -0.30, 0.60, 0.15, 0.10, 0.10],
	"shimmy":  [Vector3(0.20, -0.10, -0.42),  1.40, 0.10, 0.10, 0.05, 0.30],
	"shimmy/L": [Vector3(-0.30, -0.16, -0.44), 1.30, -0.1, 0.15, 0.10, 0.30],
	"pinch/L": [Vector3(-0.30, -0.27, -0.58), -0.10, -0.25, 0.60, 0.50, 0.40],
}
const SKIN := Color(0.93, 0.70, 0.54)
const KNUCKLE := Color(0.82, 0.58, 0.44)
const SLEEVE := Color(0.42, 0.47, 0.3)      # olive uniform, as in the cutscene
const PATCH := Color(0.6, 0.62, 0.42)
const CUFF := Color(0.12, 0.13, 0.1)        # cuff strap
const GLOVE := Color(0.16, 0.17, 0.15)      # fingerless gloves

var pose := "idle"
var shake := 0.0
var effort := 0.0     # 0..1, set by the game during holds
var moving := false   # set by the game while walking
var pulse_t := 0.0
var t := 0.0
var hands: Array = []      # [right, left]
var fingers: Array = []    # per hand: [[base, tip] x4] ; index is fingers[h][0]
var thumbs: Array = []     # per hand: [base, tip]
var crowbar: MeshInstance3D

func _seg(world, parent: Node3D, pos: Vector3, sz: Vector3, col: Color) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = pos
	parent.add_child(pivot)
	world.hero(world.box(Vector3(0, 0, -sz.z * 0.5), sz, col, true, 0.0, pivot))
	return pivot

const ARM_MODEL := "res://art/props/fp_arm.glb"   # Blender model of the cutscene soldier's arm + glove
const PART_GROW := 0.0035                         # outline width for the small hand parts

## Pull a named part group out of the arm model and put it on a joint of the rig.
func _take(model: Node, part: String, parent: Node3D, pos := Vector3.ZERO) -> Node3D:
	var n: Node3D = model.find_child(part, true, false)
	n.get_parent().remove_child(n)
	parent.add_child(n)
	n.transform = Transform3D(Basis(), pos)
	return n

func _pivot(parent: Node3D, pos: Vector3) -> Node3D:
	var p := Node3D.new()
	p.position = pos
	parent.add_child(p)
	return p

func build(world) -> void:
	var arm_scene: PackedScene = load(ARM_MODEL)
	for sx in [1.0, -1.0]:
		var h := Node3D.new()
		add_child(h)
		var model: Node3D = arm_scene.instantiate()
		world._toonify(model, PART_GROW)
		for part in ["sleeve", "wrist", "palm"]:
			_take(model, part, h)
		if sx > 0.0:   # "OPERATION FRIENDSHIP" unit patch, as on the cutscene soldier's sleeve
			var pt := Label3D.new()
			pt.text = "OPERATION\nFRIENDSHIP"
			pt.font_size = 28
			pt.pixel_size = 0.0004
			pt.modulate = Color(0.75, 0.75, 0.62)
			pt.outline_size = 0
			pt.shaded = true
			pt.position = Vector3(0, 0.0575, 0.3)
			pt.rotation = Vector3(-PI / 2, 0, 0)
			h.add_child(pt)
		var fl: Array = []
		for i in 4:
			var x: float = (-0.036 + i * 0.024) * sx   # i=0 is the index (thumb side)
			var length: float = [0.05, 0.055, 0.052, 0.042][i]
			var base := _pivot(h, Vector3(x, 0, -0.06))
			_take(model, "f%d_base" % i, base)
			var tip := _pivot(base, Vector3(0, 0, -length))
			_take(model, "f%d_tip" % i, tip)
			fl.append([base, tip])
		fingers.append(fl)
		var tb := _pivot(h, Vector3(-0.055 * sx, -0.005, -0.02))
		tb.rotation.y = 0.55 * sx
		_take(model, "thumb_base", tb)
		var tt := _pivot(tb, Vector3(0, 0, -0.045))
		_take(model, "thumb_tip", tt)
		thumbs.append([tb, tt])
		hands.append(h)
		model.queue_free()
	crowbar = world.hero(world.box(Vector3(0, -0.04, -0.2), Vector3(0.03, 0.03, 0.75), Color(0.85, 0.15, 0.15), true, 0.0, hands[0]))
	crowbar.visible = false
	for i in 2:   # start in place, no swoop-in on the first frame
		_apply(i, 1.0)

func set_pose(p: String, shaking := 0.0) -> void:
	pose = p
	shake = shaking

## A press / jab / grab: short forward reach. In "point" it is a fingertip press.
func pulse() -> void:
	pulse_t = 0.25

func _pose_for(i: int) -> Array:
	if i == 1 and POSES.has(pose + "/L"):
		return POSES[pose + "/L"]
	var p: Array = POSES[pose]
	if i == 1:
		var v: Vector3 = p[0]
		return [Vector3(-v.x, v.y, v.z), p[1], -float(p[2]), p[3], p[4], p[5]]
	return p

func _apply(i: int, k: float) -> void:
	var p: Array = _pose_for(i)
	var target: Vector3 = p[0]
	# breathing at rest, bob + sway while walking
	target.y += sin(t * 1.7 + i) * 0.006
	if moving:
		target.y += abs(sin(t * 8.0)) * 0.018
		target.x += sin(t * 8.0 + i * PI) * 0.01
	# effort: lifts rise, heaves pull down hard
	if pose == "lift":
		target += Vector3(0, 0.14 * effort, -0.04 * effort)
	elif pose == "heave":
		target += Vector3(0, -0.08 * effort, 0.03 * effort)
	if pulse_t > 0.0 and i == 0:
		var f: float = sin(pulse_t / 0.25 * PI)
		target += Vector3(-0.03, 0.03, -0.14) * f if pose == "point" else Vector3(-0.08, 0.05, -0.12) * f
	if shake > 0.0:
		target += Vector3(randf() - 0.5, randf() - 0.5, 0) * shake
	var h: Node3D = hands[i]
	h.position = h.position.lerp(target, k)
	h.rotation.x = lerp(h.rotation.x, float(p[1]) - (0.25 * effort if pose == "lift" else 0.0), k)
	h.rotation.z = lerp(h.rotation.z, float(p[2]), k)
	for f in 4:
		var curl: float = p[4] if f == 0 else p[3]
		curl += f * 0.04   # pinky curls a touch more: hands look less like mittens
		var seg: Array = fingers[i][f]
		seg[0].rotation.x = lerp(seg[0].rotation.x, -curl * 0.65, k)
		seg[1].rotation.x = lerp(seg[1].rotation.x, -curl * 0.8, k)
	thumbs[i][0].rotation.x = lerp(thumbs[i][0].rotation.x, -float(p[5]) * 0.5, k)
	thumbs[i][1].rotation.x = lerp(thumbs[i][1].rotation.x, -float(p[5]) * 0.7, k)

func _process(d: float) -> void:
	t += d
	pulse_t = max(0.0, pulse_t - d)
	var k: float = min(1.0, d * 12.0)
	for i in 2:
		_apply(i, k)
