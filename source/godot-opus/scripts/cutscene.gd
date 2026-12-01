extends RefCounted
## Mission 1 real-time intro, played in the actual room with the actual Blender models (V5 decision 3).
## 0.0  walk in through the room            (camera behind / beside him)
## 2.4  the ceiling main bursts, water pours (camera looks up)
## 4.3  the pipe comes down and floors him   (camera watches the fall)
## 6.0  pinned under the pipe in the water   (the video's last-frame angle)
## 8.6  camera glides into his eyes -> exactly the first-person gameplay camera; 10.0 handover.

const World := preload("res://scripts/world.gd")
const LEN := 10.0
const JOINTS := ["hips", "spine", "neck", "head", "shoulder_L", "shoulder_R", "elbow_L", "elbow_R", "wrist_L",
	"wrist_R", "hip_L", "hip_R", "knee_L", "knee_R", "ankle_L", "ankle_R"]
## Joint rotations (radians). x = swing forward(-)/back(+), z = spread.
const POSE_STAND := {"shoulder_L": Vector3(0.05, 0, 0.1), "shoulder_R": Vector3(0.05, 0, -0.1),
	"elbow_L": Vector3(-0.25, 0, 0), "elbow_R": Vector3(-0.25, 0, 0)}
## Pinned on his back: arms up on the pipe, right knee raised over it, chin up to look down his body.
const POSE_LIE := {"neck": Vector3(-0.45, 0, 0), "shoulder_L": Vector3(-1.15, 0, 0.2), "shoulder_R": Vector3(-1.0, 0, -0.25),
	"elbow_L": Vector3(-0.35, 0, 0), "elbow_R": Vector3(-0.45, 0, 0), "wrist_L": Vector3(0.4, 0, 0), "wrist_R": Vector3(0.4, 0, 0),
	"hip_L": Vector3(-0.12, 0, 0.05), "knee_L": Vector3(0.15, 0, 0), "hip_R": Vector3(-1.15, 0, -0.08),
	"knee_R": Vector3(1.55, 0, 0), "ankle_L": Vector3(-0.3, 0, 0), "ankle_R": Vector3(-0.1, 0, 0)}
## Camera keys: [time, position, look-at]
const SHOTS := [
	[0.0, Vector3(0.45, 1.75, 1.5), Vector3(2.0, 1.3, 0.0)],
	[2.2, Vector3(1.5, 1.6, 1.25), Vector3(2.9, 1.4, 0.0)],
	[2.6, Vector3(1.8, 1.2, 1.3), Vector3(5.4, 2.85, 0.2)],
	[3.9, Vector3(1.9, 1.15, 1.25), Vector3(4.0, 2.6, 0.0)],
	[4.3, Vector3(1.2, 1.5, -1.8), Vector3(3.0, 1.0, 0.0)],
	[5.7, Vector3(1.3, 1.45, -1.7), Vector3(3.1, 0.35, 0.0)],
	[6.3, Vector3(1.2, 1.8, 0.65), Vector3(2.8, 0.3, -0.15)],
	[8.3, Vector3(1.4, 1.65, 0.6), Vector3(3.0, 0.45, -0.2)],
]
const BURST_T := 2.8
const FALL_T := 4.3
const FALL_LEN := 0.55
const GLIDE_T := 8.3

var game
var body: Node3D
var joints := {}
var cam: Camera3D
var stand_xf: Transform3D
var lie_xf: Transform3D

func _init(g) -> void:
	game = g
	body = g.world.prop("soldier_body", Vector3.ZERO, 0.0, null, 0.006)
	for n in body.find_children("*", "Node3D", true, false):
		if String(n.name) in JOINTS:
			joints[String(n.name)] = n
	# lying on his back, head toward the door, the pipe across his thighs (hips land at x 2.75)
	lie_xf = Transform3D(Basis.from_euler(Vector3(-PI / 2, PI / 2, 0)), Vector3(3.3, 0.33, 0.0))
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

func _pose(a: Dictionary, b: Dictionary, k: float) -> void:
	for j in joints:
		var ra: Vector3 = a.get(j, Vector3.ZERO)
		var rb: Vector3 = b.get(j, Vector3.ZERO)
		joints[j].rotation = ra.lerp(rb, k)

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
		var sw := sin(t * 7.0) * (0.45 if walking else 0.0)
		var p := POSE_STAND.duplicate()
		p["shoulder_L"] = Vector3(sw * 0.8, 0, 0.1)
		p["shoulder_R"] = Vector3(-sw * 0.8, 0, -0.1)
		p["hip_L"] = Vector3(-sw, 0, 0)
		p["hip_R"] = Vector3(sw, 0, 0)
		p["knee_L"] = Vector3(maxf(0.0, sw) * 1.2, 0, 0)
		p["knee_R"] = Vector3(maxf(0.0, -sw) * 1.2, 0, 0)
		if t > 2.6:   # looks up at the bursting main
			p["neck"] = Vector3(0.45 * _ease((t - 2.6) / 0.5), 0, 0)
		xf.origin.y = absf(sin(t * 7.0)) * 0.03 if walking else 0.0
		body.transform = xf
		_pose(p, p, 0.0)
	else:
		# knocked flat: the body swings down onto its back, joints go to the pinned pose
		var k := _ease((t - FALL_T) / FALL_LEN)
		var from := stand_xf
		from.origin = Vector3(2.45, 0, 0.1)
		var q := Quaternion(from.basis).slerp(Quaternion(lie_xf.basis), k)
		body.transform = Transform3D(Basis(q), from.origin.lerp(lie_xf.origin, k))
		_pose(POSE_STAND, POSE_LIE, _ease((t - FALL_T) / (FALL_LEN + 0.6)))
		# a small struggle once pinned
		if t > FALL_T + 1.2:
			joints["shoulder_L"].rotation.x += sin(t * 5.0) * 0.06
			joints["shoulder_R"].rotation.x += sin(t * 5.0 + 1.0) * 0.06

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
