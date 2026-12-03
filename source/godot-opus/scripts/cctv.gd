extends Node
## LIVE CCTV — real security cameras inside the agent's world, rendered on the HOST (the agent's game)
## and streamed to the van as JPEG frames in real time (net.gd channel 2, so they never hold up the game data).
## Solo VAN: the same frames go straight to the van UI in-process.
## The agent is seen on camera as his full body (the Meshy soldier) — hidden from his own first-person view.
## Low resolution on purpose: the feeds show WHERE he is and WHAT happens, but serials / breakers / floor sign
## are unreadable on camera, so the co-op information split still holds.

const Cutscene := preload("res://scripts/cutscene.gd")
const SHOTS := [
	["CAM 1 · PUMP ROOM", Vector3(0.4, 2.7, 3.6), Vector3(5.0, 0.4, -0.5)],
	["CAM 2 · CORRIDOR", Vector3(10.0, 2.6, 1.4), Vector3(16.0, 1.0, 0.0)],
	["CAM 3 · LIFT LOBBY", Vector3(13.0, 2.6, 0.8), Vector3(20.0, 1.0, 1.6)],
	["CAM 4 · THE DOOR", Vector3(16.0, 2.4, -0.5), Vector3(22.0, 1.2, -1.0)],
]
const W := 384
const H := 216
const FRAMES_PER_SEC := 12.0     # round-robin over 4 cameras = 3 fps per camera (LAN)
const QUALITY := 0.6
const ONLINE_FPS := 8.0          # over the internet relay: 2 fps per camera, smaller JPEGs
const ONLINE_QUALITY := 0.5
const AVATAR_LAYER := 2          # visual layer bit for the agent's body (not drawn by his own camera)

var game: Node
var fps := FRAMES_PER_SEC
var quality := QUALITY
var sink: Callable               # func(cam_index: int, jpg: PackedByteArray)
var vps: Array[SubViewport] = []
var avatar: Node3D
var anim: AnimationPlayer
var t := 0.0
var next := 0
var pending := -1
var frames := 0
var _last_pos := Vector3.ZERO

## `online`: the frames go over the internet relay, so send fewer and smaller ones.
func setup(g: Node, out: Callable, online := false) -> void:
	game = g
	if online:
		fps = ONLINE_FPS
		quality = ONLINE_QUALITY
	sink = out
	var w3d: World3D = g.get_viewport().find_world_3d()
	for i in SHOTS.size():
		var vp := SubViewport.new()
		vp.size = Vector2i(W, H)
		vp.world_3d = w3d
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(vp)
		var c := Camera3D.new()
		c.fov = 72
		vp.add_child(c)
		var dir: Vector3 = (Vector3(SHOTS[i][2]) - Vector3(SHOTS[i][1])).normalized()
		c.near = 0.05
		c.look_at_from_position(Vector3(SHOTS[i][1]) + dir * 0.22, SHOTS[i][2])   # lens just in front of the housing
		c.current = true
		vps.append(vp)
		_mount(SHOTS[i][1], SHOTS[i][2])
	_make_avatar()

## A real camera on the wall the agent can see (housing + blinking red tally light).
func _mount(pos: Vector3, target: Vector3) -> void:
	var w = game.world
	var housing: MeshInstance3D = w.box(pos, Vector3(0.12, 0.1, 0.24), Color(0.12, 0.13, 0.14), true)
	housing.look_at(target)
	w.box(Vector3(0.035, 0.035, -0.125), Vector3(0.03, 0.03, 0.02), Color(1, 0.1, 0.05), false, 3.0, housing)

func _make_avatar() -> void:
	avatar = Cutscene.MESHY.instantiate()
	game.world.add_child(avatar)
	anim = avatar.find_children("*", "AnimationPlayer", true, false)[0]
	if game.get("cut") and game.cut.has_method("_toon"):
		game.cut._toon(avatar)
	for mi in avatar.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).layers = AVATAR_LAYER
	game.cam.cull_mask &= ~AVATAR_LAYER
	_last_pos = game.player.global_position

func _process(delta: float) -> void:
	if game == null or not is_instance_valid(game):
		return
	_update_avatar(delta)
	if pending >= 0:
		_send(pending)
		pending = -1
	t += delta
	if t >= 1.0 / fps:
		t = 0.0
		pending = next
		vps[next].render_target_update_mode = SubViewport.UPDATE_ONCE
		next = (next + 1) % vps.size()

func _send(i: int) -> void:
	var img: Image = vps[i].get_texture().get_image()
	if i == 0 and game.state == game.S.VENTS:
		img = _static()   # pump-room cam jammed during the vents: only the agent may see which pipe pours
	if img == null or img.is_empty():
		# headless (tests / dedicated host without a GPU): a tiny frame keeps the pipe honest
		img = Image.create(8, 8, false, Image.FORMAT_RGB8)
		img.fill(Color(0.1, 0.2 + 0.1 * i, 0.2))
	var jpg := img.save_jpg_to_buffer(quality)
	frames += 1
	if sink.is_valid():
		sink.call(i, jpg)

## The agent's body for the cameras: follows the player, faces where he looks, walks when he moves.
func _update_avatar(delta: float) -> void:
	var p: Node3D = game.player
	var in_intro: bool = game.get("cut") != null and game.cut.body != null and game.cut.body.visible
	avatar.visible = not in_intro
	var eye: float = game.cam.global_position.y
	var pos := Vector3(p.global_position.x, maxf(0.0, eye - 1.72), p.global_position.z)
	avatar.global_position = pos
	avatar.rotation.y = p.rotation.y + PI
	var speed := Vector2(pos.x - _last_pos.x, pos.z - _last_pos.z).length() / maxf(delta, 0.001)
	_last_pos = pos
	if speed > 0.35:
		if anim.current_animation != "Walking":
			anim.play("Walking")
		anim.speed_scale = clampf(speed / 1.3, 0.6, 1.8)
	elif anim.is_playing():
		anim.pause()

## Grey snow for a jammed camera.
func _static() -> Image:
	var img := Image.create(64, 36, false, Image.FORMAT_RGB8)
	for y in 36:
		for x in 64:
			var v := randf() * 0.35
			img.set_pixel(x, y, Color(v, v, v))
	return img
