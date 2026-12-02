extends Node
## Boot: owns the Game node so "R" can throw the whole mission away and rebuild it.
## Headless auto-test: godot --headless --path . -- --poc-test   (alias: --fable-test)

const Game := preload("res://scripts/game.gd")
const AutoTest := preload("res://scripts/autotest.gd")
const World := preload("res://scripts/world.gd")
const VanGame := preload("res://scripts/van_game.gd")
const VanUI := preload("res://scripts/van_ui.gd")
const VanTest := preload("res://scripts/van_autotest.gd")
const VanRoom := preload("res://scripts/van_room.gd")

var game: Node3D
var testing := false
var van: VanGame
var van_ui: Control
var van_room: Node3D
var van_layer: CanvasLayer
var room_t := -1.0          # >= 0 while the van establishing shot plays
var in_room := false        # Tab: look up from the screen into the van

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	testing = "--poc-test" in args or "--fable-test" in args
	if "--van" in args or "--van-test" in args or "--vanshots" in args:
		testing = "--van-test" in args
		restart_van(null, 0, -1, not testing)
		if testing:
			var vt := VanTest.new()
			add_child(vt)
			vt.run.call_deferred(self)
		if "--vanshots" in args:
			_vanshots.call_deferred()
		return
	if args.is_empty():
		_role_menu()      # normal launch: pick a side
		return
	_spawn()
	if "--handshots" in args:
		_handshots.call_deferred()
	if "--routeshots" in args:
		_routeshots.call_deferred()
	if "--corridorshots" in args:
		_corridorshots.call_deferred()
	if "--cutshots" in args:
		_cutshots.call_deferred()
	if "--v5shots" in args:
		_v5shots.call_deferred()
	if "--artshots" in args:
		_artshots.call_deferred()
	if "--shots" in args:
		_shots.call_deferred()
	if testing:
		var t := AutoTest.new()
		add_child(t)
		t.run.call_deferred(self)

func _spawn() -> void:
	game = Game.new()
	game.test_mode = testing
	add_child(game)
	# Mission 1 opens on the intro video (skippable). Tests and dev shot tools start without it.
	var args := OS.get_cmdline_user_args()
	if not testing and not ("--shots" in args or "--handshots" in args or "--routeshots" in args or "--artshots" in args or "--v5shots" in args or "--cutshots" in args or "--corridorshots" in args):
		game.start_cutscene()

func restart() -> void:
	if game:
		remove_child(game)
		game.queue_free()
	_spawn()

## Dev tool: `-- --shots` (needs a display / xvfb) saves build/shot_*.png of a few moments.
func _shots() -> void:
	game.test_mode = true
	game.skip_intro()
	game.tick(0.1)
	await _snap("1_pipe")
	game.in_e = true
	for i in 30:
		game.tick(0.05)
	game.in_e = false
	for i in 300:
		game.tick(0.05)
	game.hold_t = 0.0
	await _snap("1b_water_rising")
	game._do("pipe")
	game.press_vent(game.vent_correct)
	game.side_open = true
	game.has_crowbar = true
	game.hands.crowbar.visible = true
	game.player.position = Vector3(15, 0, 0)
	for i in 60:
		game.tick(0.05)
	await _snap("2_corridor")
	game._do("jam")
	game.player.position = Vector3(22, 0, 0)
	game._do("touch")
	game.tick(0.1)
	game.press_plate(game.door.agent_view["plates"].find(game.door.partner_view["sequence"][0]))
	game.tick(0.1)
	await _snap("3_door")
	for id in game.door.partner_view["sequence"].slice(1):
		game.press_plate(game.door.agent_view["plates"].find(id))
	for i in 40:
		game.tick(0.05)
	var key: Dictionary = game.door.partner_view["piece_key"]
	var tray: Array = game.door.agent_view["tray"]
	for p in 2:
		game.place_mosaic(p, key[tray[p]])
	game.hud.door_panel.piece_btns[2].pressed.emit()
	game.tick(0.1)
	await _snap("4_mosaic")
	get_tree().quit()

## Dev tool: `-- --handshots` saves build/hands_<pose>.png for every hand pose.
func _handshots() -> void:
	game.test_mode = true
	game.skip_intro()
	game._do("pipe")
	game.press_vent(game.vent_correct)
	for i in 40:
		game.tick(0.05)
	game.set_process(false)
	for p in ["idle", "push", "lift", "heave", "crowbar", "point", "pinch"]:
		game.hands.crowbar.visible = p == "crowbar" or p == "heave"
		game.hands.set_pose(p)
		game.hands.effort = 0.8 if p == "lift" or p == "heave" else 0.0
		await _snap("hands_" + p)
	get_tree().quit()

## Dev tool: `-- --routeshots` saves build/shot_route_*.png (duct, jump, shimmy, alcove).
func _routeshots() -> void:
	game.test_mode = true
	game.skip_intro()
	game._do("pipe")
	game.press_vent(game.vent_correct)
	game.side_open = true
	for i in 20:
		game.tick(0.05)
	game.player.position = Vector3(15.0, 0, -3.5)
	game.player.rotation.y = -PI / 2
	game.tick(0.1)
	await _snap("route_1_duct_standing")
	game.player.position = Vector3(16.4, 0, -3.5)
	game.in_crouch = true
	for i in 20:
		game.tick(0.05)
	await _snap("route_2_duct_crouched")
	game.in_crouch = false
	game.player.position = Vector3(18.9, 0, -3.5)
	for i in 10:
		game.tick(0.05)
	await _snap("route_3_pipe")
	game.jump()
	for i in 4:
		game.tick(0.05)
	await _snap("route_4_jumping")
	game.player.position = Vector3(20.6, 0, -4.45)
	game.route_crawled = true
	game.route_jumped = true
	game.tick(0.05)
	game._do("shimmy")
	game.in_move = Vector2(1, 0)
	for i in 15:
		game.tick(0.05)
	game.in_move = Vector2.ZERO
	await _snap("route_5_shimmy")
	get_tree().quit()

## Dev tool: `-- --artshots` saves the three V4 art-acceptance shots (compare to frames h_01/h_03/h_04).
func _artshots() -> void:
	game.test_mode = true
	game.skip_intro()
	for i in 60:
		game.tick(0.05)
	# 1. doorway walk-in: just outside the doorway, looking into the room
	game.player.position = Vector3(-0.55, 0, 0.2)
	game.player.rotation.y = -PI / 2 + 0.12
	game.cam.position.y = 1.55
	game.cam.rotation.x = -0.05
	game.hands.visible = false
	game.hud.visible = false
	game.set_process(false)
	await _snap("art_1_doorway")
	# 2. pinned under the pipe (what the video ends on, wider)
	game.hands.visible = true
	game.hud.visible = true
	game.player.position = World.POS_START
	game.player.rotation.y = -PI / 2 + 0.35
	game.cam.position.y = 0.8
	game.cam.rotation.x = -0.12
	await _snap("art_2_pinned")
	# 3. hands on the pipe = the handover frame
	game.player.rotation.y = -PI / 2
	game.cam.rotation.x = game.CUT_PITCH
	game.hands.set_pose("push")
	await _snap("art_3_hands_on_pipe")
	get_tree().quit()

## Dev tool: `-- --v5shots` — V5 acceptance shots from POS_START, pinned (compare with the cutscene's last frame).
func _v5shots() -> void:
	game.test_mode = true
	game.skip_intro()
	for i in 80:
		game.tick(0.05)
	game.set_process(false)
	game.player.rotation.y = -PI / 2 + 0.12
	game.cam.rotation.x = 0.42           # looking up at the ducts, like the video's last frame
	game.hands.set_pose("lift")
	game.hands.effort = 0.6
	await _snap("v5_1_match_angle")
	game.player.rotation.y = -PI / 2
	game.cam.rotation.x = game.CUT_PITCH  # the gameplay handover view (looking down at pipe, legs, hands)
	game.hands.set_pose("push")
	game.hands.effort = 0.0
	await _snap("v5_2_handover")
	game.player.rotation.y = -PI / 2 + 0.55
	game.cam.rotation.x = 0.1             # looking left: fire, lockers, alarm lamp
	await _snap("v5_3_left")
	get_tree().quit()

## Dev tool: `-- --cutshots` — frames of the real-time intro + the first gameplay frame.
func _cutshots() -> void:
	game.test_mode = true
	game.start_cutscene()
	var t := 0.0
	for stop in [1.2, 3.3, 4.75, 7.2, 9.3, 10.1]:
		while t < stop:
			game.tick(0.05)
			t += 0.05
		await _snap("cut_%04.1f" % stop)
	get_tree().quit()

## Dev tool: `-- --corridorshots` — the corridor after the corridor pass.
func _corridorshots() -> void:
	game.test_mode = true
	game.skip_intro()
	game._do("pipe")
	game.press_vent(game.vent_correct)
	for i in 30:
		game.tick(0.05)
	game.set_process(false)
	game.hands.visible = false
	game.player.position = Vector3(11.0, 0, 0.0)
	game.player.rotation.y = -PI / 2
	game.cam.rotation.x = 0.0
	await _snap("corridor_1_down")
	game.player.position = Vector3(16.2, 0, -0.8)
	game.player.rotation.y = PI + 0.25
	await _snap("corridor_2_elevator")
	get_tree().quit()

func _snap(shot_name: String) -> void:
	for i in 12:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("build/shot_%s.png" % shot_name)

# ---------------------------------------------------------------- two sides
## Start menu: AGENT (inside, 3D) or VAN OPERATOR (outside, CCTV screen). Same project, two scenes.
func _role_menu() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.065, 0.07)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.add_theme_constant_override("separation", 18)
	layer.add_child(box)
	var t := Label.new()
	t.text = "OPERATION FRIENDSHIP — MISSION 1"
	t.add_theme_font_size_override("font_size", 40)
	t.add_theme_color_override("font_color", Color(0.9, 0.5, 0.18))
	box.add_child(t)
	for pair in [["AGENT  (inside the facility)", "agent"], ["VAN OPERATOR  (CCTV, outside)", "van"]]:
		var b := Button.new()
		b.text = pair[0]
		b.custom_minimum_size = Vector2(520, 70)
		b.add_theme_font_size_override("font_size", 26)
		b.pressed.connect(_pick.bind(pair[1], layer))
		box.add_child(b)
	box.position = Vector2(640 - 260, 220)

func _pick(side: String, layer: CanvasLayer) -> void:
	layer.queue_free()
	if side == "agent":
		_spawn()
	else:
		restart_van()

func restart_van(door = null, burst := 0, seed_value := -1, with_cameras := true) -> void:
	if van_layer:
		van_layer.queue_free()
	if van_room:
		van_room.queue_free()
		van_room = null
	van = VanGame.new()
	van.setup(door, burst, seed_value)
	van_layer = CanvasLayer.new()
	add_child(van_layer)
	van_ui = VanUI.new()
	van_layer.add_child(van_ui)
	van_ui.setup(van, self, with_cameras and not testing)
	if with_cameras and not testing:
		# the operator's van: establishing shot onto her monitors, then the screen goes full-screen
		van_room = VanRoom.new()
		add_child(van_room)
		van_room.build(van_ui)
		room_t = 0.0
		in_room = true

func _process(delta: float) -> void:
	if room_t >= 0.0 and van_room:
		room_t += delta
		van_room.intro(room_t)
		if room_t >= 4.6:
			room_t = -1.0
			_set_room(false)

## true = look at the van (UI on the centre monitor), false = UI full-screen to play.
func _set_room(on: bool) -> void:
	if van_room == null:
		return
	in_room = on
	van_ui.reparent(van_room.screen_vp if on else van_layer, false)
	van_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if on:
		van_room.seat_view()
		van_room.cam.make_current()

func _unhandled_key_input(ev: InputEvent) -> void:
	if van_room and room_t < 0.0 and ev.pressed and not ev.echo and (ev as InputEventKey).keycode == KEY_TAB:
		_set_room(not in_room)

## Dev tool: `-- --vanshots` (xvfb) — one screenshot per van screen.
func _vanshots() -> void:
	for i in 30:
		await get_tree().process_frame
	for s in VanUI.SCREENS:
		van_ui.show_screen(s)
		van_ui.cam_t = 1.0
		await _snap("van_" + s.to_lower())
	get_tree().quit()
