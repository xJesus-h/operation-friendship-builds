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
const Lobby := preload("res://scripts/lobby.gd")
const MenuUI := preload("res://scripts/menu_ui.gd")
const LobbyTest := preload("res://scripts/lobby_autotest.gd")
const OnlineTest := preload("res://scripts/online_autotest.gd")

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
# start menu + lobby (menu_ui.gd / lobby.gd)
var embedded := false       # lobby test: an extra Boot inside a test branch (ignores the command line)
var cfg_path := "user://settings.cfg"
var menu: Control
var menu_layer: CanvasLayer
var lobby: Node
var lobby_port := Net.PORT  # the role swap uses lobby_port + 1
var lobby_ip := ""          # guest: the host's address (back to it if a role swap fails)
var swap_wait := 10.0       # s to reach the agent after a role swap (the agent side waits twice that)
var swap_join_port := 0     # test hook: join this port instead after a swap (= unreachable agent)
var swap_gen := 0           # bumps on every swap attempt / leave, so stale swap timeouts do nothing
var lobby_online := false   # this lobby runs over the internet relay (room code), not LAN
var lobby_code := ""        # guest, ONLINE: the room code it joined
var relay_override := ""    # test hook: relay URL (else Net.relay_url: --relay=URL / settings / default)

func _ready() -> void:
	if embedded:
		return
	var args := OS.get_cmdline_user_args()
	if "--lobby-test" in args:
		testing = true
		var lt := LobbyTest.new()
		add_child(lt)
		lt.run.call_deferred(self)
		return
	if "--online-test" in args:
		testing = true
		var ot := OnlineTest.new()
		add_child(ot)
		ot.run.call_deferred(self)
		return
	if "--lobbyshots" in args:
		_lobbyshots.call_deferred()
		return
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
		_main_menu()      # normal launch: main menu -> lobby / solo
		return
	_spawn()
	if "--handshots" in args:
		_handshots.call_deferred()
	if "--routeshots" in args:
		_routeshots.call_deferred()
	if "--corridorshots" in args:
		_corridorshots.call_deferred()
	if "--doorshots" in args:
		_doorshots.call_deferred()
	if "--cutshots" in args:
		_cutshots.call_deferred()
	if "--minishots" in args:
		_minishots.call_deferred()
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
		_add_cctv(game, link.send_cam, link.online)   # live CCTV from the agent's world to the van
	# Mission 1 opens on the intro video (skippable). Tests and dev shot tools start without it.
	var args := OS.get_cmdline_user_args()
	if not testing and not ("--shots" in args or "--handshots" in args or "--routeshots" in args or "--artshots" in args or "--v5shots" in args or "--cutshots" in args or "--corridorshots" in args or "--minishots" in args or "--doorshots" in args):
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
	game.seal_vents()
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
	game.solve_dials()
	game.pull_sync()
	for i in 20:
		game.tick(0.05)
	await _snap("3_door")
	for r in 3:
		game.solve_dials()
		game.pull_sync()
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
	game.seal_vents()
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
	game.seal_vents()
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
	game.seal_vents()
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

## Dev tool: `-- --minishots` — the vents (pipe map, pumps, valve bank + gauges) + breaker wiring, agent view and
## the van screen (co-op, first run).
func _minishots() -> void:
	game.test_mode = true
	game.coop = true
	game.skip_intro()
	game._do("pipe")
	game.tick(0.1)
	game.set_process(false)
	var v := VanGame.new()
	v.setup(game.door.partner_view, game.snapshot(), game.van_request, game)
	var layer := CanvasLayer.new()
	layer.layer = 100     # over the agent HUD
	add_child(layer)
	var ui := VanUI.new()
	layer.add_child(ui)
	ui.setup(v, self, false)
	await _snap("mini_van_vents_practice")
	game.turn_handle(game.door.right_handle(true))     # practice: TEST handle, then pump 1 into the green
	ui.pumps.set_value(0, game.pump_target(0))
	for i in 60:
		game.tick(0.05)
	var leak: int = game.vent_correct
	var rh: int = game.door.right_handle()
	v.poll()
	ui.refresh()
	ui.pipe_map.hover = leak - 1                         # the van traces the pouring vent's pipe
	ui.pipe_map.queue_redraw()
	await _snap("mini_van_vents_map")
	layer.visible = false
	game.hands.visible = false
	game.hud.dialog_lbl.text = ""   # shot skips the intro; clear its leftover wake line
	var vp: Vector3 = game.world.vent_info[leak - 1]["pos"]
	game.player.position = Vector3(vp.x - 2.6, 0, vp.z + 0.4)
	game.tick(0.1)
	game.cam.look_at(vp + Vector3(0, -0.5, 0))
	await _snap("mini_agent_vents_pour")
	game.hands.visible = true
	game.player.position = Vector3(World.HANDLE_XS[rh], 0, 3.45)
	game.in_e = true
	game.tick(0.8)                                       # half way through the hold: the handle is turning
	game.cam.look_at(Vector3(4.0, 1.5, World.BANK_Z))
	await _snap("mini_agent_handles")
	game.tick(0.8)
	game.in_e = false
	game.player.position = Vector3(4.0, 0, 3.4)          # steps back to read all three gauges
	for i in 10:
		game.tick(0.05)
	game.cam.look_at(Vector3(4.0, 1.6, World.BANK_Z))
	await _snap("mini_agent_gauges")
	layer.visible = true
	ui.pumps.set_value(0, game.pump_target(0))           # van mid-balance: pump 1 in, 2 and 3 still out
	ui.pumps.set_value(1, 0.3)
	ui.refresh()
	await _snap("mini_van_vents_pumps")
	for i in 3:
		ui.pumps.set_value(i, game.pump_target(i))
	for i in 60:
		game.tick(0.05)                                  # sealed -> lift beat, TEST breaker practice
	layer.visible = false
	game.hands.visible = false
	game.player.position = World.POS_BREAKERS + Vector3(0.3, 0, 0.6)
	game.tick(0.1)
	game.cam.look_at(Vector3(11.75, 1.45, -1.97))
	await _snap("mini_agent_breakers")
	game.flip_breaker(0)
	game.flip_breaker(2)
	game.tick(0.1)
	layer.visible = true
	ui.show_screen("HACK")
	await _snap("mini_van_hack")
	get_tree().quit()

## Dev tool: `-- --doorshots` — the ring-lock gate, one sync, the agent's dial panel and 5 mosaic pictures.
func _doorshots() -> void:
	game.test_mode = true
	game.skip_intro()
	game._do("pipe")
	game.seal_vents()
	for i in 30:
		game.tick(0.05)
	game.set_process(false)
	game.hands.visible = false
	game.player.position = Vector3(22.0, 0, 0.0)
	game.player.rotation.y = -PI / 2
	game.cam.rotation.x = 0.0
	await _snap("door_wall")
	game.player.position = Vector3(19.5, 0, 0.0)
	await _snap("door_gate")
	game.player.position = Vector3(22.0, 0, 0.0)
	game.drill = ""
	game._do("touch")   # real DOOR HUD, not the breaker practice card
	game.tick(0.05)
	game.solve_dials()
	game.pull_sync()   # one sync lit, dials reshuffled
	game.world.animate_dials(game.dial_pos, game.door_step, false, 1.0)
	await _snap("door_sync1")
	game.hud.door_panel.show_dials(game.door_step, game.dial_pos)
	game.hud.door_panel.visible = true
	await _snap("door_panel")
	game.hud.door_panel.open_zoom(0)
	await _snap("door_zoom")
	game.hud.door_panel.close_zoom()
	for pic in [0, 2, 4, 5, 7]:
		for b in game.hud.door_panel.slot_btns:
			b.get_child(0).picture = pic
			b.get_child(0).queue_redraw()
		game.hud.door_panel.show_mosaic()
		await _snap("mosaic_%d" % pic)
	game.hud.door_panel.visible = false
	var v := VanGame.new()     # the van's DOOR + MOSAIC screens (solo van: call buttons shown)
	v.setup(game.door.partner_view, game.snapshot(), game.van_request, game)
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	var ui := VanUI.new()
	layer.add_child(ui)
	ui.setup(v, self, false)
	ui.show_screen("DOOR")
	await _snap("door_van")
	ui._door_zoom(0)
	await _snap("door_van_zoom")
	ui.door_pop.visible = false
	game.state = game.S.MOSAIC
	ui.show_screen("MOSAIC")
	await _snap("mosaic_van")
	get_tree().quit()

func _snap(shot_name: String) -> void:
	for i in 12:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("build/shot_%s.png" % shot_name)

# ---------------------------------------------------------------- two sides
## Start menu (menu_ui.gd): PLAY TOGETHER -> lobby with character selection, PLAY SOLO, QUIT.
func _main_menu(msg := "") -> void:
	swap_gen += 1
	_drop_lobby()
	_drop_link()
	coop_mode = false
	_show_menu().show_main(msg)

func _show_menu() -> Control:
	if wait_layer:
		wait_layer.queue_free()
		wait_layer = null
	if menu == null or not is_instance_valid(menu):
		menu_layer = CanvasLayer.new()
		menu_layer.layer = 5
		add_child(menu_layer)
		menu = MenuUI.new()
		menu_layer.add_child(menu)
		menu.setup(self)
	return menu

func _close_menu() -> void:
	if menu_layer and is_instance_valid(menu_layer):
		menu_layer.queue_free()
	menu_layer = null
	menu = null

func solo(side: String) -> void:
	_close_menu()
	if side == "agent":
		_spawn()
	else:
		restart_van()

func cfg_get(key: String, def = null):
	var c := ConfigFile.new()
	c.load(cfg_path)
	return c.get_value("player", key, def)

func cfg_set(key: String, value) -> void:
	var c := ConfigFile.new()
	c.load(cfg_path)
	c.set_value("player", key, value)
	c.save(cfg_path)

func relay_url() -> String:
	return relay_override if relay_override != "" else Net.relay_url(cfg_path)

func _new_link() -> Node:
	_drop_link()
	link = Net.new()
	link.name = "Link"
	add_child(link)
	return link

func _drop_link() -> void:
	if link and is_instance_valid(link):
		link.close()
		remove_child(link)
		link.queue_free()
	link = null

func _drop_lobby() -> void:
	if lobby and is_instance_valid(lobby):
		remove_child(lobby)
		lobby.queue_free()
	lobby = null

## Test / dev: drop every connection and screen this Boot owns.
func shutdown() -> void:
	swap_gen += 1
	_drop_lobby()
	_drop_link()
	_close_menu()

# ---------------------------------------------------------------- lobby (host = slot 0, guest = slot 1)
## `online`: open a room on the internet relay (the friend types its code) instead of a LAN server.
func lobby_host(msg := "", online := false) -> void:
	swap_gen += 1
	lobby_online = online
	_drop_lobby()
	_new_link()
	if online:
		if link.host_online(relay_url()) != OK:
			_main_menu("Could not reach the online relay (%s)." % relay_url())
			return
	elif link.host(lobby_port) != OK:
		_main_menu("Could not open port %d — is another game already hosting on this PC?" % lobby_port)
		return
	lobby = Lobby.new()
	lobby.name = "Lobby"
	add_child(lobby)
	lobby.setup_host(link, cfg_get("name", "Player 1"), Net.lan_ip(), lobby_port, online)
	if online:
		link.room_ready.connect(lobby.set_code)
		link.relay_failed.connect(_on_relay_failed, CONNECT_DEFERRED)
	lobby.swap_answer.connect(_on_swap_answer, CONNECT_DEFERRED)   # never drop the link inside its own poll
	_show_menu().show_lobby(lobby, msg)

func lobby_join(ip: String, msg := "") -> void:
	swap_gen += 1
	ip = ip.strip_edges()
	if ip == "":
		ip = "127.0.0.1"
	cfg_set("last_ip", ip)
	lobby_ip = ip
	lobby_online = false
	_drop_lobby()
	_new_link()
	lobby = Lobby.new()
	lobby.name = "Lobby"
	add_child(lobby)
	lobby.setup_guest(link, cfg_get("name", "Player 2"), ip, lobby_port)
	if link.join(ip, lobby_port) != OK:
		_main_menu("Could not start a connection to %s." % ip)
		return
	lobby.left.connect(func(): _main_menu("No lobby at %s:%d any more — the host left, or isn't hosting." % [ip, lobby_port]), CONNECT_DEFERRED)
	_guest_lobby_signals(msg)

## ONLINE guest: join the friend's room on the relay by its code.
func lobby_join_online(code: String, msg := "") -> void:
	swap_gen += 1
	code = code.strip_edges().to_upper().replace(" ", "")
	if code == "":
		_main_menu("Type your friend's room code first.")
		return
	cfg_set("last_code", code)
	lobby_code = code
	lobby_online = true
	_drop_lobby()
	_new_link()
	lobby = Lobby.new()
	lobby.name = "Lobby"
	add_child(lobby)
	lobby.setup_guest(link, cfg_get("name", "Player 2"), "", 0, code)
	if link.join_online(relay_url(), code) != OK:
		_main_menu("Could not reach the online relay (%s)." % relay_url())
		return
	lobby.left.connect(func():
		var why: String = link.relay_error() if link else ""
		_main_menu(why if why != "" else "Lost room %s — your friend left." % code), CONNECT_DEFERRED)
	_guest_lobby_signals(msg)

func _guest_lobby_signals(msg: String) -> void:
	lobby.start.connect(_on_lobby_start, CONNECT_DEFERRED)
	link.view_received.connect(_on_view)     # the game began (or was already running): this side is the van
	link.cam_frame.connect(_on_cam_frame)
	_show_menu().show_lobby(lobby, msg)

func lobby_leave() -> void:
	_main_menu()

## HOST pressed START (both cards claimed, both ready).
func lobby_start() -> void:
	if lobby == null:
		return
	var mode: String = lobby.begin(lobby_port + 1)
	if mode == "normal":
		print("LOBBY: start (host = agent)")
		_drop_lobby()
		_close_menu()
		coop_mode = true
		link.peer_joined.connect(_on_van_joined)
		link.peer_left.connect(_on_van_lost)
		_spawn()                  # the existing host flow: game + send_view + CCTV
	elif mode == "swap":
		print("LOBBY: start (swap: the guest is the agent)")
		swap_gen += 1
		menu.show_wait("Swapping roles…\nThe game runs on the agent's PC — moving the link there.")
		var gen := swap_gen
		get_tree().create_timer(swap_wait).timeout.connect(func():
			if gen == swap_gen:
				_swap_failed_host("your friend's PC didn't answer"))

## HOST (van) during a swap: the guest opened its server / online room (ok) or could not (stay in the lobby).
func _on_swap_answer(ok: bool, code := "") -> void:
	if lobby == null or link == null:   # deferred: the host may have left the lobby meanwhile
		return
	if not ok:
		swap_gen += 1
		lobby.reopen()
		var why := "your friend couldn't open a new online room" if lobby_online else "your friend's PC couldn't open port %d" % (lobby_port + 1)
		_show_menu().show_lobby(lobby, "Role swap failed: %s. Try again, or take the AGENT card yourself." % why)
		return
	swap_gen += 1             # the answer came: its own timeout is void
	if lobby_online:
		var g := swap_gen
		_drop_lobby()
		_drop_link()
		join_game("", 0, func(): if g == swap_gen: _swap_failed_host("couldn't join room %s" % code), code)
		_show_menu().show_wait("Swapping roles…\nJoining the agent's room %s." % code)
		get_tree().create_timer(swap_wait).timeout.connect(func():
			if g == swap_gen:
				_swap_failed_host("couldn't join room %s" % code))
		return
	var ip: String = link.peer_address()
	var port: int = swap_join_port if swap_join_port > 0 else lobby_port + 1
	var gen := swap_gen
	_drop_lobby()
	_drop_link()
	join_game(ip, port, func(): if gen == swap_gen: _swap_failed_host("couldn't reach %s:%d" % [ip, port]))
	_show_menu().show_wait("Swapping roles…\nJoining the agent at %s." % ip)
	get_tree().create_timer(swap_wait).timeout.connect(func():
		if gen == swap_gen:
			_swap_failed_host("couldn't reach %s:%d (firewall?)" % [ip, port]))

func _swap_failed_host(why: String) -> void:
	print("LOBBY: swap failed on the host side: ", why)
	_drop_link()
	if lobby_online:
		lobby_host("Role swap failed: %s. New room — give your friend the new code." % why, true)
	else:
		lobby_host("Role swap failed: %s. Back in the lobby — your friend will rejoin." % why)

## GUEST: the host pressed START.
func _on_lobby_start(mode: String, port: int) -> void:
	if mode == "normal":
		if menu and lobby:        # (rx_view may already have built the van: this handler is deferred)
			menu.show_wait("Starting — the agent's game is loading…")
		return                    # rx_view -> _on_view builds the van
	if lobby == null:
		return
	swap_gen += 1
	var gen := swap_gen
	_show_menu().show_wait("Swapping roles…\nYou're the AGENT: the game runs on your PC.")
	if lobby_online:
		_swap_online_guest(gen)
		return
	var srv := ENetMultiplayerPeer.new()
	if srv.create_server(port, 1) != OK:
		lobby.answer_swap(false)
		lobby.phase = "lobby"
		_show_menu().show_lobby(lobby, "Role swap failed: couldn't open port %d on your PC. Ask the host to take the AGENT card, or try again." % port)
		return
	lobby.answer_swap(true)
	await get_tree().create_timer(0.3).timeout      # let the answer leave before the lobby link goes
	if gen != swap_gen:
		srv.close()
		return
	_drop_lobby()
	_drop_link()
	host_game(port, srv)
	_show_menu().show_wait("Swapping roles…\nYou're the AGENT: waiting for the van to connect.")
	get_tree().create_timer(swap_wait * 2.0).timeout.connect(func():
		if gen == swap_gen:
			print("LOBBY: swap failed on the guest side")
			_drop_link()
			coop_mode = false
			lobby_join(lobby_ip, "Role swap failed: your friend couldn't reach your PC (firewall?). Back in the lobby."))

## GUEST (becomes the AGENT), ONLINE swap: open a new relay room, send its code over the old link, host there.
func _swap_online_guest(gen: int) -> void:
	var rp = Net.RelayPeer.new()
	var ok: bool = rp.host(relay_url()) == OK
	var t0 := Time.get_ticks_msec()
	while ok and rp.room_code == "" and rp.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED \
			and Time.get_ticks_msec() - t0 < swap_wait * 1000.0:
		rp.poll()                 # not this tree's multiplayer peer yet: poll it by hand
		await get_tree().process_frame
	if gen != swap_gen or lobby == null:
		rp.close()
		return
	if not ok or rp.room_code == "":
		rp.close()
		lobby.answer_swap(false)
		lobby.phase = "lobby"
		_show_menu().show_lobby(lobby, "Role swap failed: couldn't open a new online room. Ask the host to take the AGENT card, or try again.")
		return
	lobby.answer_swap(true, rp.room_code)
	await get_tree().create_timer(0.3).timeout      # let the answer leave before the lobby link goes
	if gen != swap_gen:
		rp.close()
		return
	_drop_lobby()
	_drop_link()
	host_game(0, rp)
	_show_menu().show_wait("Swapping roles…\nYou're the AGENT: waiting for the van to join room %s." % rp.room_code)
	get_tree().create_timer(swap_wait * 2.0).timeout.connect(func():
		if gen == swap_gen:
			print("LOBBY: online swap failed on the guest side")
			_main_menu("Role swap failed: your friend couldn't join your room. They have opened a new room — ask for its code."))

## ONLINE host: the relay is gone (unreachable / refused / lost).
func _on_relay_failed(msg: String) -> void:
	print("RELAY: ", msg)
	if lobby and lobby.is_host():
		_main_menu(msg)
	elif game and coop_mode:
		game.set_caption("[ONLINE RELAY LOST — the van can't reconnect. %s]" % msg, 10.0)
	elif link:
		_main_menu(msg)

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
## `ready_peer`: an ENet server already opened (the lobby's role swap).
func host_game(port := Net.PORT, ready_peer: MultiplayerPeer = null) -> bool:
	coop_mode = true
	_new_link()
	if link.host(port, ready_peer) != OK:
		_banner("Could not open port %d — is another game already hosting?" % port)
		return false
	if link.online:
		link.relay_failed.connect(_on_relay_failed, CONNECT_DEFERRED)
		_banner("ONLINE — room %s\n\nWaiting for the van to join…" % link.room_code())
	else:
		_banner("HOSTING — tell the van operator your IP:  %s   (port %d)\nSame PC: 127.0.0.1\n\nWaiting for the van to join…" % [Net.lan_ip(), port])
	link.peer_joined.connect(_on_van_joined)
	link.peer_left.connect(_on_van_lost)
	return true

func _on_van_lost() -> void:
	if game:
		game.set_caption("[VAN LINK LOST — waiting for them to rejoin]", 6.0)

func _on_van_joined() -> void:
	print("HOST: van joined")
	swap_gen += 1
	_close_menu()
	if wait_layer:
		wait_layer.queue_free()
		wait_layer = null
	if game == null:
		_spawn()
	else:
		link.send_view()     # van rejoined mid-run

## VAN = CLIENT. Everything it shows comes from the host.
## `on_fail`: what to do when nobody answers (the lobby's role swap goes back to the lobby).
## `code`: ONLINE, join this relay room instead of ip:port.
func join_game(ip: String, port := Net.PORT, on_fail := Callable(), code := "") -> void:
	_new_link()
	_banner(("Joining room %s…" % code) if code != "" else ("Joining %s:%d…" % [ip, port]))
	var err: int = link.join_online(relay_url(), code) if code != "" else link.join(ip, port)
	if err != OK:
		if on_fail.is_valid():
			on_fail.call()
		else:
			_banner("Could not start the connection to %s." % ip)
		return
	if on_fail.is_valid():
		link.join_failed.connect(on_fail, CONNECT_DEFERRED)
	else:
		link.join_failed.connect(func(): _banner("No agent found at %s:%d. Is the agent hosting?" % [ip, port]))
	link.peer_left.connect(_on_agent_lost)
	link.view_received.connect(_on_view)
	link.cam_frame.connect(_on_cam_frame)

func _on_agent_lost() -> void:
	# back to a usable menu; the agent keeps the run, rejoining through the lobby gets the live view again
	if van_layer:
		van_layer.queue_free()
		van_layer = null
	if van_room:
		van_room.queue_free()
		van_room = null
	van_ui = null
	van = null
	room_t = -1.0
	# deferred: never drop the link inside its own poll
	_main_menu.call_deferred("Link to the agent lost. Rejoin from PLAY TOGETHER if their game is still running.")

func _on_view(view: Dictionary, snap: Dictionary) -> void:
	print("VAN: got the run's partner_view (state %s, %.0f s left)" % [snap.get("state", "?"), snap.get("t", 0.0)])
	swap_gen += 1
	_drop_lobby()             # came from the lobby: the game has begun
	_close_menu()
	if not link.peer_left.is_connected(_on_agent_lost):
		link.peer_left.connect(_on_agent_lost)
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

## Dev tool: `-- --lobbyshots` (xvfb) — main menu, the lobby from both sides (a second embedded Boot is the
## guest, over ENet on localhost), the swap screen.
func _lobbyshots() -> void:
	_main_menu()
	await _snap("lobby_1_main")
	lobby_port = 24760
	cfg_path = "user://lobbyshots_host.cfg"
	lobby_host()
	var branch := Node.new()
	branch.name = "ShotGuest"
	add_child(branch)
	get_tree().set_multiplayer(SceneMultiplayer.new(), branch.get_path())
	var g: Node = get_script().new()
	g.name = name             # same relative path as this Boot, so the RPCs line up
	g.embedded = true
	g.lobby_port = lobby_port
	g.cfg_path = "user://lobbyshots_guest.cfg"
	branch.add_child(g)
	g.lobby_join("127.0.0.1")
	g.menu_layer.visible = false
	for i in 120:
		await get_tree().process_frame
	lobby.act("name", "Alpha")
	g.lobby.act("name", "Bravo")
	lobby.act("claim", "agent")
	lobby.act("ready", true)
	g.lobby.act("claim", "van")
	for i in 30:
		await get_tree().process_frame
	await _snap("lobby_2_host")
	menu_layer.visible = false
	g.menu_layer.visible = true
	g.lobby.act("claim", "agent")       # refused: shows the note
	await _snap("lobby_3_guest")
	g.menu_layer.visible = false
	menu_layer.visible = true
	menu.show_wait("Swapping roles…\nThe game runs on the agent's PC — moving the link there.")
	await _snap("lobby_4_swap")
	g.shutdown()
	shutdown()
	get_tree().quit()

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
func _add_cctv(g: Node, out: Callable, online := false) -> void:
	var c := Cctv.new()
	c.name = "Cctv"
	g.add_child(c)
	c.setup(g, out, online)

func _on_cam_frame(i: int, jpg: PackedByteArray) -> void:
	if van_ui and is_instance_valid(van_ui):
		van_ui.show_frame(i, jpg)
