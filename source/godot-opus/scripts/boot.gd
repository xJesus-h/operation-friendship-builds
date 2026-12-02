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
const Net := preload("res://scripts/net.gd")
const SimAgent := preload("res://scripts/sim_agent.gd")
const Cctv := preload("res://scripts/cctv.gd")
const NetTest := preload("res://scripts/net_autotest.gd")

var game: Node3D
var testing := false
var van: VanGame
var van_ui: Control
var van_room: Node3D
var van_layer: CanvasLayer
var room_t := -1.0          # >= 0 while the van establishing shot plays
var in_room := false        # Tab: look up from the screen into the van
var coop_mode := false      # true = the van is a real player (host side): the solo bot stays off
var link: Node = null       # net.gd (ENet) when hosting or joining
var solo_vp: SubViewport    # solo VAN: the hidden local host game lives in here (not rendered)
var solo_game: Node3D
var room_shown := false     # the van-room intro plays once per launch
var wait_layer: CanvasLayer

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	testing = "--poc-test" in args or "--fable-test" in args
	if "--net-test" in args:
		testing = true
		var nt := NetTest.new()
		add_child(nt)
		nt.run.call_deferred(self)
		return
	if "--host" in args:
		host_game()
		return
	for a in args:
		if a.begins_with("--join"):
			join_game(a.get_slice("=", 1) if "=" in a else "127.0.0.1")
			return
	if "--van" in args or "--van-test" in args or "--vanshots" in args:
		testing = "--van-test" in args
		restart_van(-1, not testing)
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
	game.coop = coop_mode
	add_child(game)
	if link:
		link.game = game
		link.send_view()          # the van gets the new run's partner_view (never agent_view)
		_add_cctv(game, link.send_cam)   # live CCTV from the agent's world to the van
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
## Start menu: AGENT hosts (shows LAN IP + port), VAN OPERATOR joins (IP field), plus the two solo modes.
func _role_menu() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.065, 0.07)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	layer.add_child(box)
	var t := Label.new()
	t.text = "OPERATION FRIENDSHIP — MISSION 1"
	t.add_theme_font_size_override("font_size", 40)
	t.add_theme_color_override("font_color", Color(0.9, 0.5, 0.18))
	box.add_child(t)
	var ip := LineEdit.new()
	ip.text = "127.0.0.1"
	ip.custom_minimum_size = Vector2(520, 44)
	ip.add_theme_font_size_override("font_size", 22)
	for pair in [["AGENT  — HOST a two-player game", "host"], ["VAN OPERATOR  — JOIN the agent at this IP:", "join"],
			["SOLO AGENT  (bot operator)", "agent"], ["SOLO VAN OPERATOR  (simulated agent)", "van"]]:
		var b := Button.new()
		b.text = pair[0]
		b.custom_minimum_size = Vector2(620, 58)
		b.add_theme_font_size_override("font_size", 24)
		b.pressed.connect(func(): _pick(pair[1], layer, ip.text))
		box.add_child(b)
		if pair[1] == "join":
			box.add_child(ip)
	var hint := Label.new()
	hint.text = "Two players: talk over your own voice chat. Same PC works too (127.0.0.1)."
	hint.add_theme_color_override("font_color", Color(0.72, 0.68, 0.52))
	box.add_child(hint)
	box.position = Vector2(640 - 310, 120)

func _pick(side: String, layer: CanvasLayer, ip := "127.0.0.1") -> void:
	layer.queue_free()
	match side:
		"agent":
			_spawn()
		"van":
			restart_van()
		"host":
			host_game()
		"join":
			join_game(ip)

func _banner(text: String) -> void:
	if wait_layer:
		wait_layer.queue_free()
	wait_layer = CanvasLayer.new()
	add_child(wait_layer)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.065, 0.07)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	wait_layer.add_child(bg)
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 30)
	l.add_theme_color_override("font_color", Color(0.9, 0.5, 0.18))
	l.position = Vector2(120, 260)
	wait_layer.add_child(l)

## AGENT = HOST. Waits for the van, then the mission starts (one shared clock on this machine).
func host_game(port := Net.PORT) -> void:
	coop_mode = true
	link = Net.new()
	link.name = "Link"
	add_child(link)
	if link.host(port) != OK:
		_banner("Could not open port %d — is another game already hosting?" % port)
		return
	_banner("HOSTING — tell the van operator your IP:  %s   (port %d)\nSame PC: 127.0.0.1\n\nWaiting for the van to join…" % [Net.lan_ip(), port])
	link.peer_joined.connect(_on_van_joined)
	link.peer_left.connect(func():
		if game:
			game.set_caption("[VAN LINK LOST — waiting for them to rejoin]", 6.0))

func _on_van_joined() -> void:
	print("HOST: van joined")
	if wait_layer:
		wait_layer.queue_free()
		wait_layer = null
	if game == null:
		_spawn()
	else:
		link.send_view()     # van rejoined mid-run

## VAN = CLIENT. Everything it shows comes from the host.
func join_game(ip: String, port := Net.PORT) -> void:
	link = Net.new()
	link.name = "Link"
	add_child(link)
	_banner("Joining %s:%d…" % [ip, port])
	if link.join(ip, port) != OK:
		_banner("Could not start the connection to %s." % ip)
		return
	link.join_failed.connect(func(): _banner("No agent found at %s:%d. Is the agent hosting?" % [ip, port]))
	link.peer_left.connect(func(): _banner("The agent's game closed. (Link lost)"))
	link.view_received.connect(_on_view)
	link.cam_frame.connect(_on_cam_frame)

func _on_view(view: Dictionary, snap: Dictionary) -> void:
	print("VAN: got the run's partner_view (state %s, %.0f s left)" % [snap.get("state", "?"), snap.get("t", 0.0)])
	if wait_layer:
		wait_layer.queue_free()
		wait_layer = null
	van = VanGame.new()
	van.setup(view, snap, link.request)
	link.van = van
	_make_van(not testing)

## SOLO VAN: a hidden local host game + the scripted agent; the van UI is the exact same thin client.
func restart_van(seed_value := -1, with_cameras := true) -> void:
	if solo_vp:
		solo_vp.queue_free()
	solo_vp = SubViewport.new()
	solo_vp.own_world_3d = true
	solo_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	solo_vp.size = Vector2i(64, 64)
	add_child(solo_vp)
	solo_game = Game.new()
	solo_game.test_mode = true        # boot ticks it; no keyboard, no mouse capture
	solo_game.coop = true             # the human is the van: the solo bot stays off
	solo_game.seed_value = seed_value
	solo_vp.add_child(solo_game)
	solo_game.sim = SimAgent.new(solo_game)
	solo_game.skip_intro()
	van = VanGame.new()
	van.setup(solo_game.door.partner_view, solo_game.snapshot(), solo_game.van_request, solo_game)
	_make_van(with_cameras and not testing)
	_add_cctv(solo_game, _on_cam_frame)     # solo van: the same live frames, in-process
	if "--vancams" in OS.get_cmdline_user_args():   # dev: open straight on the CCTV screen
		van_ui.show_screen("CAMERAS")

func _make_van(with_room: bool) -> void:
	if van_layer:
		van_layer.queue_free()
	if van_room:
		van_room.queue_free()
		van_room = null
	van_layer = CanvasLayer.new()
	add_child(van_layer)
	van_ui = VanUI.new()
	van_layer.add_child(van_ui)
	van_ui.setup(van, self, with_room)
	if with_room:
		# the operator's van: establishing shot onto her monitors (first time), then the screen goes full-screen
		van_room = VanRoom.new()
		add_child(van_room)
		van_room.build(van_ui)
		van_room.show_cams(van_ui.cam_tex)      # the CCTV monitor in the van shows the same live feeds
		in_room = true
		if room_shown:
			room_t = -1.0
			_set_room(false)
		else:
			room_shown = true
			room_t = 0.0

func _process(delta: float) -> void:
	if solo_game and is_instance_valid(solo_game) and not testing:
		solo_game.tick(delta)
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


# ---------------------------------------------------------------- live CCTV
func _add_cctv(g: Node, out: Callable) -> void:
	var c := Cctv.new()
	c.name = "Cctv"
	g.add_child(c)
	c.setup(g, out)

func _on_cam_frame(i: int, jpg: PackedByteArray) -> void:
	if van_ui and is_instance_valid(van_ui):
		van_ui.show_frame(i, jpg)
