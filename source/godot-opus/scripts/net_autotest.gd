extends Node
## Two-player test in ONE process:  godot --headless --path . -- --net-test   -> "NET TEST: ALL PASS"
## HOST (the agent's game + Link) and VAN (van model + van UI + Link) live in two subtrees, each with its
## own SceneMultiplayer, talking ENet over 127.0.0.1 — the same code path as two PCs / two instances.
## Scripted players: the agent acts on the host game using agent_view only; the van acts ONLY through
## network requests using what it received (partner_view + snapshots). Their "voice chat" = the variables
## passed between them below.

const Game := preload("res://scripts/game.gd")
const World := preload("res://scripts/world.gd")
const DoorData := preload("res://scripts/door_data.gd")
const Bot := preload("res://scripts/partner_bot.gd")
const Net := preload("res://scripts/net.gd")
const VanGame := preload("res://scripts/van_game.gd")
const VanUI := preload("res://scripts/van_ui.gd")
const S := Game.S
const PORT := 24690

var fails := 0
var passes := 0
var hl: Node
var cl: Node
var g: Node3D
var v: RefCounted
var ui: Control

func ok(c: bool, what: String) -> void:
	if c:
		passes += 1
		print("PASS  ", what)
	else:
		fails += 1
		print("FAIL  ", what)

func until(cond: Callable, max_s := 5.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while not cond.call():
		if Time.get_ticks_msec() - t0 > max_s * 1000.0:
			return false
		await get_tree().process_frame
	return true

## One host tick of 0.05 s, a snapshot to the van, one network frame, and the van's brake hand.
func step() -> void:
	g.tick(0.05)
	hl.push_snap()
	await get_tree().process_frame
	_van_brake()

func adv(sec: float) -> void:
	var t := 0.0
	while t < sec - 0.001:
		await step()
		t += 0.05

## Scripted van player on the lift brake: decides from the SNAPSHOT it received, acts by REQUEST.
var brake_on := false
func _van_brake() -> void:
	if not brake_on:
		return
	var lp: float = v.snap.get("lift_p", 0.0)
	var want: bool = v.snap.get("code_ok", false) and not v.snap.get("jammed", false) and (lp < 0.55 or (v.holding and lp < 0.72))
	v.hold(want)

## The agent walks to wall handle hh and holds E until it turns.
func turn(hh: int) -> void:
	g.player.position = Vector3(World.HANDLE_XS[hh], 0, 4.3)
	g.in_e = true
	await adv(1.6)
	g.in_e = false
	await adv(0.1)

func synced() -> bool:
	return absf(v.time_left() - g.time_left) < 0.01 and v.st() == S.keys()[g.state]

func run(_boot: Node) -> void:
	var hroot := Node.new()
	hroot.name = "Host"
	add_child(hroot)
	var croot := Node.new()
	croot.name = "Van"
	add_child(croot)
	get_tree().set_multiplayer(SceneMultiplayer.new(), hroot.get_path())
	get_tree().set_multiplayer(SceneMultiplayer.new(), croot.get_path())
	hl = Net.new()
	hl.name = "Link"
	hroot.add_child(hl)
	cl = Net.new()
	cl.name = "Link"
	croot.add_child(cl)

	print("--- 1. connect over ENet (127.0.0.1:%d)" % PORT)
	ok(hl.host(PORT) == OK, "agent hosts (ENet server)")
	var got := {}
	cl.view_received.connect(func(view, snap): got["view"] = view; got["snap"] = snap)
	ok(cl.join("127.0.0.1", PORT) == OK, "van joins 127.0.0.1")
	ok(await until(func(): return hl.peer_id != 0 and cl.connected()), "connected both ways")
	# the host spawns the mission when the van joins (as boot.host_game does)
	g = Game.new()
	g.test_mode = true
	g.coop = true
	g.seed_value = 77
	hroot.add_child(g)
	hl.game = g
	hl.send_view()
	ok(await until(func(): return got.has("view")), "van received the run's data")
	v = VanGame.new()
	v.setup(got["view"], got["snap"], cl.request)
	cl.van = v
	var layer := CanvasLayer.new()
	croot.add_child(layer)
	ui = VanUI.new()
	layer.add_child(ui)
	ui.setup(v, null, false)
	ok(v.view == g.door.partner_view, "partner_view reached the client intact")
	ok(not v.view.has("plates") and not v.view.has("tray") and not v.view.has("holes") and not v.view["vents"].has("leak")
		and not v.view["lift"].has("floor") and not v.view["lift"].has("breakers") and not got["snap"].has("plates"),
		"no agent_view data crossed the wire")
	ok(ui.pipe_map.route["to"].size() == 9 and ui.door_syms.size() == 4 and ui.cells.size() == 12, "van UI built from the received data")
	# live CCTV: real cameras in the host's world -> JPEG frames over ENet channel 2 -> van screen
	var cc := preload("res://scripts/cctv.gd").new()
	g.add_child(cc)
	cc.setup(g, hl.send_cam)
	var seen := {}
	cl.cam_frame.connect(func(i, jpg): seen[i] = true; ui.show_frame(i, jpg))
	ok(await until(func(): return seen.size() == 4, 6.0), "LIVE CCTV: frames from all 4 host cameras reach the van (%d sent, %d received)" % [cc.frames, cl.cam_rx])
	ok(ui.cam_frames >= 4 and ui.cam_tex[0].get_width() > 0, "LIVE CCTV: van decodes the frames onto its CAMERAS screen")
	ok(cc.avatar != null and (g.cam.cull_mask & cc.AVATAR_LAYER) == 0, "the agent's body is on camera but hidden from his own first-person view")

	print("--- 2. one shared clock")
	g.skip_intro()
	await adv(10.0)
	ok(await until(synced), "van clock = host clock after 10 s (%.2f / %.2f)" % [v.time_left(), g.time_left])
	ok(absf(g.time_left - 290.0) < 0.06, "host clock ran 10 s")

	print("--- 3. requests: the host validates")
	var n0: int = hl.requests
	v.pump(0, 1.0)
	v.hold(true)
	ok(await until(func(): return hl.requests == n0 + 2), "van requests reach the host")
	ok(g.pump[0] == 0.5 and g.lift_p == 0.0, "pump/brake requests outside their beats change nothing")
	v.hold(false)
	v.ping()
	ok(await until(func(): return v.snap.get("van_pings", 0) == Game.PING_MAX - 1), "van PING: host accepts it, van sees pings left = %d" % (Game.PING_MAX - 1))
	ok("PING" in g.caption, "agent gets the ping cue")
	g.agent_ping()
	hl.push_snap()
	ok(await until(func(): return ui.ping_lbl.text.contains("AGENT PING")), "agent PING flashes on the van screen")

	print("--- 4. full co-op run, scripted players")
	# PIPE
	g.in_e = true
	await adv(3.1)
	g.in_e = false
	ok(g.state == S.VENTS and await until(func(): return v.st() == "VENTS"), "agent lifts the pipe; van sees VENTS")
	# VENTS over ENet: the agent sees the pouring vent + the gauges, the van has the map + the pumps
	var rh: int = g.door.right_handle()
	var tp: float = g.time_left
	await adv(0.5)
	ok(g.drill == "vents" and absf(g.time_left - tp) < 0.01 and await until(func(): return v.snap.get("drill", "") == "vents" and ui.pipe_map.practice),
		"first run: practice line on both screens (TEST map), clock stopped")
	var pr: Dictionary = v.view["vents"]["practice"]
	await turn(pr["handles"][0] if pr["handles"][0] != pr["to"] else pr["handles"][1])
	ok(not g.handle_ok and g.wrong_handles == 0 and absf(g.time_left - tp) < 0.01, "practice: wrong handle is free")
	await turn(pr["to"])
	ok(g.handle_ok and await until(func(): return v.snap.get("handle_ok", false) and ui.pumps.live and ui.pumps.only_first), "practice: TEST handle cuts the line, van's pump 1 goes live")
	ui.pumps.set_value(0, g.pump_target(0))      # he calls needle 1; the van slides it in
	await until(func(): return absf(g.pump[0] - g.pump_target(0)) < 0.01)
	await adv(2.5)
	ok(g.drill == "" and not g.handle_ok and g.time_left < tp, "pump 1 request over ENet, needle 1 in the green 2 s: practice done, clock runs")
	var t0: float = g.time_left
	await turn((rh + 1) % 6)
	ok(g.wrong_handles == 1 and absf(g.time_left - (t0 - 1.7 - 5.0)) < 0.1 and await until(func(): return v.snap.get("wrong_handles", 0) == 1),
		"wrong handle: -5 s, a vent bursts, van sees it")
	await turn(rh)
	ok(g.handle_ok and await until(func(): return v.snap.get("handle_ok", false) and ui.pumps.live and not ui.pumps.only_first), "right handle: flow cut, all 3 van pumps live")
	var off: float = g.pump_target(2) + (0.3 if g.pump_target(2) < 0.5 else -0.3)
	ui.pumps.set_value(0, g.pump_target(0))
	ui.pumps.set_value(1, g.pump_target(1))
	ui.pumps.set_value(2, off)
	ok(await until(func(): return absf(g.pump[0] - g.pump_target(0)) < 0.01 and absf(g.pump[2] - off) < 0.01), "the van's slider requests reach the host over ENet")
	await adv(3.0)
	ok(g.in_green(0) and g.in_green(1) and not g.in_green(2) and not g.vent_shut, "two needles green, one out: not sealed")
	ok(not v.snap.has("needle") and not v.snap.has("pump") and not v.snap.has("leak") and not v.view["vents"].has("leak"),
		"no needles, pump settings or pouring vent ever reach the van")
	ui.pumps.set_value(2, g.pump_target(2))
	await until(func(): return absf(g.pump[2] - g.pump_target(2)) < 0.01)
	await adv(2.5)
	ok(g.vent_shut and await until(func(): return v.st() == "ELEVATOR" and v.snap.get("vent_shut", false)), "all three green for 2 s: sealed -> lift beat on both screens")
	# ELEVATOR: agent flips breakers (sees lamps), van has the wiring and sees only meters
	g.player.position = World.POS_BREAKERS
	await adv(0.1)
	ok(await until(func(): return v.snap.get("meters", {}).has("L")) and not v.snap.has("lamps"), "van sees bus meters, never the lamps")
	Game.practiced["trip"] = true
	ok(g.drill == "breaker" and g.flip_breaker(0) and g.drill == "", "agent flips the TEST breaker: practice done")
	var free: int = v.view["lift"]["jumpers"][0][1]
	var all_on: Array = []
	for i in 8:
		all_on.append(i != free)
	g.door.agent_view["lift"]["lamps"] = all_on
	t0 = g.time_left
	g.flip_breaker(free + 1)
	await adv(0.05)
	ok(g.trips == 1 and await until(func(): return v.snap.get("trips", 0) == 1) and absf(g.time_left - (t0 - 5.05)) < 0.06 and await until(synced),
		"master trip: -5 s on both clocks, panel reset")
	for i in Bot.plan(v.view, g.door.agent_view["lift"]["lamps"]):   # what the van tells him after hearing the lamps
		g.flip_breaker(i + 1)
	ok(await until(func(): return g.code_ok), "agent flips the van's plan -> LIFT power on")
	await adv(0.1)
	ok(v.snap.get("code_ok", false), "van sees LIFT POWER ON")
	g.player.position = World.POS_SIDE_DOOR + Vector3(0, 0, 1)
	await adv(0.05)
	g.press_interact()
	ok(g.side_open, "agent opens the side door")
	# route blocked while nobody holds the lift
	await walk_to(13.6, -2.5)
	await walk_to(15.3, -3.5)
	g.in_crouch = true
	await walk_to(16.6, -3.5, 1.5)
	ok(g.player.position.x < World.POS_DUCT_IN.x and not g.lift_held, "no hold from the van: the agent's route is blocked")
	brake_on = true
	await adv(2.5)
	ok(g.lift_held and v.snap.get("lift_held", false), "van holds the brake over the network: lift HELD")
	await walk_to(18.75, -3.5)
	g.in_crouch = false
	await adv(0.2)
	await walk_to(18.9, -3.5)
	g.player.rotation.y = -PI / 2
	g.jump()
	await walk_to(20.6, -3.5, 3.0)
	await walk_to(20.6, -4.45)
	g.press_interact()
	await adv(0.3)
	g.in_move = Vector2(1, 0)
	var ts := 0.0
	while g.shimmy and ts < 15.0:
		await step()
		ts += 0.05
	g.in_move = Vector2.ZERO
	await walk_to(23.3, -3.2)
	await adv(0.1)
	g.press_interact()
	ok(g.route_crawled and g.route_jumped and g.route_shimmied and g.has_crowbar, "agent crawls, jumps, shimmies and takes the crowbar while the van holds")
	await walk_to(23.07, -2.3)
	await walk_to(23.07, -1.2)
	g.player.position = World.POS_PANEL + Vector3(0, 0, -1)
	g.in_e = true
	var tj := 0.0
	while not g.jammed and tj < 15.0:
		await step()
		tj += 0.05
	g.in_e = false
	brake_on = false
	ok(g.jammed and await until(func(): return v.st() == "DOOR_WALK"), "lift jammed (needs the van's hold) -> door")
	# DOOR: van sees the order, agent sees the twisted plates
	await adv(3.0)
	g.player.position = World.POS_DOOR + Vector3(-1.5, 0, 0)
	await adv(0.05)
	g.press_interact()
	ok(g.state == S.DOOR, "agent at the door")
	ok(v.view["targets"].size() == 4 and not v.view.has("rounds"), "van gets only the 4 rounds of targets")
	t0 = g.time_left
	g.pull_sync()   # the agent pulls before the van has called: every dial is off
	await adv(0.05)
	ok(g.door_step == 0 and await until(func(): return v.snap.get("wrong_plates", 0) == 1), "early lever pull: buzz shows on both screens")
	for r in 4:
		g.solve_dials()   # stands in for the van reading v.view.targets[r] out
		g.pull_sync()
		await adv(0.1)
	ok(g.door_open and await until(func(): return v.snap.get("door_open", false)), "4 syncs: door opens on both screens")
	await adv(2.0)
	# MOSAIC: agent describes the glyph, van names the hole from its key
	ok(g.state == S.MOSAIC and await until(func(): return v.st() == "MOSAIC"), "mosaic on both screens")
	var tray: Array = g.door.agent_view["tray"]
	for p in tray.size():
		var agent_describes: String = tray[p]
		var van_answers: int = v.view["piece_key"][agent_describes]
		g.place_mosaic(p, van_answers)
		await adv(0.1)
	ok(g.state == S.WHITEOUT and await until(func(): return v.snap.get("mosaic", []).size() == 10), "all 10 pieces in: white out, van sees 10/10")
	await adv(6.0)
	ok(g.state == S.COMPLETE and await until(func(): return v.st() == "COMPLETE"), "MISSION 1 COMPLETE on both screens")
	ui.refresh()
	ok(ui.end_lbl.visible and ui.end_lbl.text == "LAST WEEK", "van screen: LAST WEEK")
	ok(await until(synced), "clocks still identical at the end (%s left)" % g.time_text())

	print("--- 5. disconnect")
	cl.close()
	ok(await until(func(): return hl.peer_id == 0), "host notices the van left")

	print("NET TEST: %d PASS / %d FAIL" % [passes, fails])
	print("NET TEST: ALL PASS" if fails == 0 else "NET TEST: FAILURES")
	get_tree().quit(0 if fails == 0 else 1)

## Face the target and hold W (the agent's real movement code), one networked step at a time.
func walk_to(x: float, z: float, max_t := 20.0) -> void:
	var t := 0.0
	while t < max_t:
		var dx: float = x - g.player.position.x
		var dz: float = z - g.player.position.z
		if Vector2(dx, dz).length() < 0.08:
			break
		g.player.rotation.y = atan2(-dx, -dz)
		g.in_move = Vector2(0, -1)
		await step()
		t += 0.05
	g.in_move = Vector2.ZERO
