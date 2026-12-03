extends Node
## Headless auto-test: godot --headless --path . -- --poc-test
## Drives game.tick() and the same action functions the keys/buttons call.
## Walking between stations is done by teleporting (except one short WASD check).

const Game := preload("res://scripts/game.gd")
const World := preload("res://scripts/world.gd")
const DoorData := preload("res://scripts/door_data.gd")
const Bot := preload("res://scripts/partner_bot.gd")
const S := Game.S

var fails := 0
var g: Node3D

func ok(cond: bool, what: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + what)
	if not cond:
		fails += 1

func adv(sec: float) -> void:
	var n := int(round(sec / 0.05))
	for i in n:
		g.tick(0.05)

## Mouse click on whatever is drawn at world point p (as the player would aim the cursor at it).
func click(button: int, p: Vector3) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = true
	ev.position = g.cam.unproject_position(p)
	g._unhandled_input(ev)

func near(a: float, b: float) -> bool:
	return abs(a - b) < 0.01

func key(code: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	g._unhandled_input(ev)

## Face the target and hold W until close (real movement code, no teleport). Returns seconds.
func walk_to(x: float, z: float, max_t := 15.0) -> float:
	var t := 0.0
	while t < max_t:
		var dx: float = x - g.player.position.x
		var dz: float = z - g.player.position.z
		if Vector2(dx, dz).length() < 0.08:
			break
		g.player.rotation.y = atan2(-dx, -dz)
		g.in_move = Vector2(0, -1)
		g.tick(0.05)
		t += 0.05
	g.in_move = Vector2.ZERO
	return t

func hold_move(mv: Vector2, sec: float) -> void:
	g.in_move = mv
	adv(sec)
	g.in_move = Vector2.ZERO

func run(boot: Node) -> void:
	g = boot.game
	print("--- 1. skeleton")
	ok(g.state == S.INTRO and g.time_text() == "5:00", "starts in cold open, timer 5:00")
	ok(g.world.vent_info.size() == 9 and g.world.pipe != null and g.world.elev_doors.size() == 2
		and g.world.side_door != null and g.world.living_door != null and g.world.dials.size() == 4,
		"world has pipe, 9 vents, elevator, side door, living door with 4 dials")
	ok(g.hud.tag_lbl.text == "CCTV — VAN" and g.hud.dialog_lbl.text == Bot.WAKE, "HUD partner tag + wake line")
	ok(g.hands.hands.size() == 2, "two hands on the camera")
	adv(1.0)
	ok(near(g.time_left, 300.0), "timer does not run during cold open")
	key(KEY_SPACE)
	ok(g.state == S.PIPE and g.objective == "GET OUT FROM UNDER THE PIPE", "cold open skippable -> pipe objective")

	print("--- 2. pipe + vents")
	var p0: Vector3 = g.player.position
	g.in_move = Vector2(0, -1)
	adv(1.0)
	ok(g.player.position == p0, "pinned under pipe: cannot walk")
	ok(g.world.pours[0].visible and g.water_level > Game.WATER_START, "water pours from the burst main and the level rises")
	g.in_move = Vector2.ZERO
	g.in_e = true
	adv(1.5)
	ok(g.state == S.PIPE and g.hud.ring.value > 0.3, "holding E 1.5 s: ring fills, pipe not lifted yet")
	g.in_e = false
	adv(0.1)
	g.in_e = true
	adv(2.5)
	ok(g.state == S.PIPE, "releasing E resets the hold")
	adv(0.6)   # E still held a moment past the lift
	g.in_e = false
	ok(g.pipe_lifted and g.state == S.VENTS, "hold E 3 s lifts the pipe")
	adv(2.0)
	ok(g.cam.position.y > 1.5, "camera rises to eye height")
	g.in_move = Vector2(0, 1)   # walk backwards into the wall at x=0
	adv(3.0)
	g.in_move = Vector2.ZERO
	ok(g.player.position.x < p0.x and g.player.position.x >= 0.3, "WASD moves and the wall stops the agent")
	# nine numbered vents, one pours (random); the van gets the pipe map, never which vent pours
	var ids := {}
	for vi in g.world.vent_info:
		ids[str(vi["colour"]) + "/" + str(vi["shape"])] = true
	ok(g.world.vent_info.size() == 9 and ids.size() == 9, "9 vents, each a unique colour + shape pair (and number 1-9)")
	var bp: Vector3 = g.world.vent_info[g.vent_correct - 1]["pos"]
	ok(g.vent_correct >= 1 and g.vent_correct <= 9
		and Vector2(g.world.pours[0].position.x - bp.x, g.world.pours[0].position.z - bp.z).length() < 0.3,
		"water pours from the leaking vent")
	var vv: Dictionary = g.door.partner_view["vents"]
	var per := {}
	for h in vv["to"]:
		per[h] = per.get(h, 0) + 1
	ok(not vv.has("leak") and vv["to"].size() == 9 and per.size() == 6 and per.values().max() <= 2
		and g.door.agent_view["vents"].has("leak") and not g.door.agent_view["vents"].has("to"),
		"van has the pipe map (9 vents -> 6 handles, 1-2 each), only the agent knows which vent pours")
	ok(g.world.handles.size() == 6 and g.world.needles.size() == 3, "valve bank: 6 handles, 3 gauges")
	adv(4.5)
	ok(g.hud.dialog_lbl.text == Bot.VENT_CALL, "solo bot asks which vent is pouring")
	ok(g.hud.steps_lbl.text.begins_with("○ Agent: say which vent pours"), "tutorial step card on the agent HUD")
	ok(g.steps().size() == 3, "vents: 3 steps")
	var leak: int = g.vent_correct
	var rh: int = g.door.right_handle()
	var wh: int = (rh + 1) % 6
	ok(g.handle_under() == -1 and g.prompt()["id"] == "", "away from the valve bank: no handle prompt")
	# wrong handle: a vent on that line bursts, -5 s, water surges
	g.player.position = Vector3(World.HANDLE_XS[wh], 0, 4.3)
	adv(0.1)
	ok(g.handle_under() == wh and g.prompt()["id"] == "handle" and DoorData.handle_name(wh) in g.prompt()["text"],
		"at the bank: hold-E prompt names the handle in front of him")
	var t: float = g.time_left
	var lvl: float = g.water_level
	g.in_e = true
	adv(1.6)
	var op: Vector3 = g.world.vent_info[vv["to"].find(wh)]["pos"]
	ok(g.wrong_handles == 1 and not g.handle_ok and absf(g.time_left - (t - 1.6 - 5.0)) < 0.06 and g.water_level > lvl + Game.WATER_SURGE * 0.9
		and Vector2(g.world.pours[1].position.x - op.x, g.world.pours[1].position.z - op.z).length() < 0.3,
		"wrong handle: -5 s, water surges, a vent on that line bursts")
	ok(g.hud.dialog_lbl.text.ends_with(Bot.VENT_WRONG), "wrong handle partner line")
	adv(2.0)
	ok(g.wrong_handles == 1, "E still held: no second turn until he lets go")
	g.in_e = false
	# solo: the number key is his voice calling the vent; the bot traces it on ITS map and names the handle
	key(KEY_0 + leak)
	ok(("VENT %d" % leak) in g.caption, "solo: number key calls the pouring vent out")
	adv(2.0)
	ok(g.hud.dialog_lbl.text == Bot.HANDLE % [leak, DoorData.handle_name(rh).to_upper()], "bot traces that vent's pipe and names its handle")
	ok(not g.van_request("pump", [5, 0.5]) and not g.van_request("pump", "x") and not g.van_request("pump", [0, "a"]) and not g.van_request("pump", [0.5, 0.5]),
		"host rejects malformed pump requests")
	g.coop = true            # the test plays the van for the pump rules (bot silent)
	g.player.position = Vector3(World.HANDLE_XS[rh], 0, 4.3)
	g.in_e = true
	adv(1.6)
	g.in_e = false
	adv(0.2)
	ok(g.handle_ok and not g.vent_shut and g.state == S.VENTS and not g.world.pours[0].visible, "right handle: flow cut, the line spikes")
	ok(not g.in_green(0) and not g.in_green(1) and not g.in_green(2), "spike: all 3 needles out of the green")
	var sn: Dictionary = g.snapshot()
	ok(sn["handle_ok"] and not sn.has("needle") and not sn.has("pump") and not sn.has("leak") and not sn.has("seal_t") and not sn.has("vent_correct"),
		"snapshot: flow cut, but no needles, pump settings or pouring vent for the van")
	g.van_request("pump", [0, g.pump_target(0)])
	g.van_request("pump", [1, g.pump_target(1)])
	adv(3.0)
	ok(g.in_green(0) and g.in_green(1) and not g.in_green(2) and not g.vent_shut, "two needles in the green, one out: not sealed")
	lvl = g.water_level
	adv(2.0)
	ok(g.water_level > lvl and g.water_level - lvl < Game.WATER_RISE * 2.0 * 0.6, "flow cut but not sealed: water still creeps up, slower")
	var tg2: float = g.pump_target(2)
	g.van_request("pump", [2, tg2])
	adv(1.0)
	ok(g.in_green(2) and not g.vent_shut and g.seal_t > 0.5, "all three in the green: the seal is holding")
	g.van_request("pump", [2, tg2 + (0.3 if tg2 < 0.5 else -0.3)])
	adv(0.6)
	ok(not g.in_green(2) and g.seal_t == 0.0 and not g.vent_shut, "one needle leaves the green: the seal timer starts over")
	g.coop = false           # solo: the bot eases the pumps by what the gauges read
	var wait := 0.0
	while not g.vent_shut and wait < 40.0:
		adv(0.5)
		wait += 0.5
	ok(g.vent_shut and g.state == S.ELEVATOR and g.wrong_handles == 1, "solo: the bot eases the pumps until all three hold green: sealed, on to the lift (%.1f s)" % wait)
	ok(g.hud.dialog_lbl.text == Bot.VENT_RIGHT, "sealed partner line")
	adv(6.0)
	ok(g.world.water.position.y < 0.2 and not g.world.sprinklers[0].visible and not g.world.pours[0].visible, "sprinklers + pouring stop, water drops")

	print("--- 3. elevator + crowbar")
	ok(g.bot.lift_call() in g.lines_log, "elevator partner line said")
	g.press_interact()
	ok(not g.side_open, "E far from the side door does nothing")
	adv(10.0)
	ok(g.groans >= 1 and g.hack_progress == 0.0, "dawdling: hack stalls, elevator groans lower")
	g.player.position = World.POS_SIDE_DOOR + Vector3(0, 0, 1)
	adv(0.1)
	key(KEY_E)
	ok(g.hud.prompt_lbl.text.begins_with("Side door locked") and not g.side_open, "side door locked until LIFT power is on")
	var lv: Dictionary = g.door.partner_view["lift"]
	ok(lv["bus"].size() == 8 and lv["jumpers"].size() == 2 and not lv.has("lamps")
		and g.door.agent_view["lift"]["lamps"].size() == 8 and not g.door.agent_view["lift"].has("bus"),
		"lamps only inside; bus wiring + jumpers only on the van")
	ok(not g.flip_breaker(1), "can't flip breakers away from the panel")
	ok(not g.van_request("bogus", 1) and not g.van_request("digit", 4), "host ignores invalid requests")
	g.player.position = World.POS_BREAKERS
	t = g.time_left
	adv(1.0)
	ok(g.drill == "breaker" and near(g.time_left, t) and g.hud.prompt_lbl.text.begins_with("0 — flip the TEST breaker")
		and g.hud.steps_lbl.text.begins_with("○ Agent: press 0 to flip the TEST breaker"), "first run: TEST breaker practice, clock stopped")
	ok(not g.flip_breaker(1) and g.flips == 0, "real breakers wait for the practice")
	key(KEY_0)
	ok(g.drill == "" and Game.practiced.has("drill_breaker") and "CLOCK RUNNING" in g.caption, "agent flips TEST (0): practice done, clock runs")
	adv(0.1)
	ok(g.hud.prompt_lbl.text.begins_with("1–8 — flip a breaker"), "breaker panel prompt")
	ok(g.hud.dialog_lbl.text.begins_with("Got your lamps"), "solo bot plans the flips from the lamps + its wiring")
	# trips: LIFT and PUMP both over half ON. First trip is a free practice, then -5 s; both reset the panel
	var dealt: Array = g.door.agent_view["lift"]["lamps"].duplicate()
	var free: int = lv["jumpers"][0][1]     # a jumper target: flipping it moves only itself
	for rep in 2:
		var all_on: Array = []
		for i in 8:
			all_on.append(i != free)
		g.door.agent_view["lift"]["lamps"] = all_on
		t = g.time_left
		g.flip_breaker(free + 1)
	ok(g.trips == 1 and near(g.time_left, t - 5.0) and g.door.agent_view["lift"]["lamps"] == dealt and "MASTER TRIPS" in g.caption,
		"master trip: panel resets to the dealt lamps, -5 s (first one was practice)")
	ok(g.snapshot()["meters"]["L"][1] == lv["bus"].count("L") and not g.snapshot().has("lamps"), "van gets bus meters, never the lamps")
	for i in Bot.plan(g.door.partner_view, g.door.agent_view["lift"]["lamps"]):
		key(KEY_1 + i)
	ok(g.code_ok and g.hud.dialog_lbl.text == Bot.CODE_IN and g.trips == 1, "agent flips the bot's plan: LIFT on, PUMP off, no trip -> unlocked")
	adv(2.5)     # walking over to the side door while the bot brings the brake up
	g.player.position = World.POS_SIDE_DOOR + Vector3(0, 0, 1)
	adv(0.1)
	ok(g.hud.prompt_lbl.text == "E — Open side door", "side door prompt")
	key(KEY_E)
	ok(g.side_open, "side door opens")
	g.player.position = World.POS_CROWBAR + Vector3(0, 0, 0.5)
	ok(g.world.walkable(g.player.position, true) and not g.world.walkable(g.player.position, false), "machinery room only reachable through the open side door")
	adv(0.1)
	g.press_interact()
	ok(g.hud.prompt_lbl.text != "E — Take crowbar" and not g.has_crowbar, "V3: crowbar cannot be taken without doing the route")

	print("--- 3b. V3 crowbar route: crouch, jump, shimmy")
	g.player.position = World.POS_SIDE_DOOR + Vector3(0, 0, 1)
	var route_t := 0.0
	route_t += walk_to(13.6, -2.5)
	route_t += walk_to(15.3, -3.5)
	ok(Bot.CRAWL in g.lines_log, "partner: crawl line")
	adv(0.1)
	ok(g.hud.prompt_lbl.text == "Crouch — hold C", "prompt: Crouch — hold C")
	ok(g.lift_held and g.lift_p >= Game.LIFT_LO and g.lift_p <= Game.LIFT_HI, "solo bot holds the lift brake in the green")
	# the van lets go: the lift slips and the route blocks until it is held again
	g.coop = true
	g.bot.holding = false
	g.van_request("hold", false)
	adv(3.0)
	g.in_crouch = true
	walk_to(16.6, -3.5, 1.5)
	ok(not g.lift_held and g.player.position.x < World.POS_DUCT_IN.x and "YOU FREEZE" in g.caption and g.groans >= 2,
		"V6: van lets go -> lift slips, groans, the agent's route blocks")
	g.coop = false
	adv(2.5)
	g.in_crouch = false
	adv(0.3)
	ok(g.lift_held, "held again (bot back on the brake)")
	var x0: float = g.player.position.x
	route_t += walk_to(17.0, -3.5, 2.0)
	ok(g.player.position.x < 15.75, "standing: blocked at the crawlspace")
	g.in_crouch = true
	adv(0.5)
	route_t += 0.5
	ok(g.crouching and g.cam.position.y < 1.2 and g.hands.pose == "crouch", "hold C: crouched, camera + hands low")
	var tc := walk_to(17.0, -3.5)
	route_t += tc
	ok(g.player.position.x > 16.9 and tc > 1.6 / Game.SPEED * 1.5, "crouched: through the duct, and slower")
	g.in_crouch = false
	adv(0.3)
	route_t += 0.3
	var px: float = g.player.position.x
	hold_move(Vector2(0, -1), 0.5)
	route_t += 0.5
	ok(g.crouching and absf(g.player.position.x - px) < 0.01 and g.hud.prompt_lbl.text == "Crouch — hold C",
		"letting go of C in the duct: can't stand, can't move, prompt shows")
	g.in_crouch = true
	route_t += walk_to(18.75, -3.5)
	g.in_crouch = false
	adv(0.2)
	route_t += 0.2
	ok(not g.crouching and Bot.JUMP in g.lines_log and g.hud.prompt_lbl.text == "Space — jump the pipe", "out of the duct: stand, partner says jump")
	route_t += walk_to(19.85, -3.5, 2.0)
	ok(g.player.position.x < World.PIPE_BAND[0] and g.state == S.ELEVATOR and g.stumbles == 0, "walking into the pipe: blocked (no jump, no damage)")
	# failed jump: jump right at the pipe -> too low -> stumble, retry
	t = g.time_left
	key(KEY_SPACE)
	route_t += walk_to(20.6, -3.5, 1.0)
	ok(g.stumbles == 1 and g.player.position.x < World.PIPE_BAND[0] and g.state == S.ELEVATOR
		and g.time_left > t - Game.STUMBLE_PENALTY - 1.1 and Bot.JUMP_FAIL in g.lines_log, "late jump: stumble, −3 s, back to run-up, no death")
	adv(0.5)
	route_t += 0.5
	# good jump from the run-up
	route_t += walk_to(18.9, -3.5)
	g.player.rotation.y = -PI / 2
	key(KEY_SPACE)
	ok(g.vy > 0.0 or g.player.position.y > 0.0, "Space in gameplay = jump (not skip)")
	adv(0.05)
	ok(g.hands.pose == "jump", "hands out mid-jump")
	route_t += walk_to(20.6, -3.5, 2.0)
	ok(g.route_jumped and g.player.position.x > World.PIPE_BAND[1], "jump clears the pipe")
	route_t += walk_to(20.6, -4.45)
	g.player.rotation.y = -PI / 2
	hold_move(Vector2(0, -1), 1.0)
	route_t += 1.0
	ok(g.player.position.x <= 20.91 and not g.shimmy, "can't walk straight through the gap")
	adv(0.1)
	ok(Bot.SHIMMY in g.lines_log and g.hud.prompt_lbl.text.begins_with("E — Back to the wall"), "partner: shimmy line + prompt")
	g.press_interact()
	adv(0.3)
	route_t += 0.4
	ok(g.shimmy and g.hands.pose == "shimmy", "shimmy: back to the wall, hands on the wall")
	var sx: float = g.player.position.x
	hold_move(Vector2(0, -1), 0.5)
	ok(absf(g.player.position.x - sx) < 0.01, "shimmy: W does nothing, only A / D")
	var ts := 0.0
	g.in_move = Vector2(1, 0)
	while g.shimmy and ts < 10.0:
		g.tick(0.05)
		ts += 0.05
	g.in_move = Vector2.ZERO
	route_t += ts + 0.5
	ok(g.route_shimmied and not g.shimmy and g.player.position.x > World.ALCOVE[0] and ts > 2.0, "D: shimmy all the way to the alcove (slow)")
	route_t += walk_to(23.3, -3.2)
	ok(route_t < 45.0, "route doable in under 45 s (took %.1f s)" % route_t)
	adv(0.1)
	ok(g.hud.prompt_lbl.text == "E — Take crowbar", "crowbar prompt")
	g.press_interact()
	ok(g.has_crowbar and g.hands.crowbar.visible, "crowbar taken, in hand")
	ok(Bot.CROWBAR in g.lines_log, "partner: jam it in line")
	adv(1.0)
	walk_to(23.07, -2.3)
	walk_to(23.07, -1.2)
	ok(g.player.position.z > -1.6, "crowbar pries the hatch: back into the corridor")
	g.player.position = World.POS_PANEL + Vector3(0, 0, -1)
	g.in_e = true
	adv(1.0)
	ok(not g.jammed and g.hud.ring.value > 0.4 and g.lift_held, "holding E 1 s: ring half full, not jammed yet (lift held)")
	t = g.time_left
	adv(1.1)
	g.in_e = false
	ok(g.jammed and g.state == S.DOOR_WALK and g.objective == "GET TO THE DOOR", "hold E 2 s jams the elevator -> GET TO THE DOOR")
	ok(g.time_left > t + 28.0, "elevator stage: +30 s")
	adv(2.0)
	ok(g.hud.dialog_lbl.text == Bot.BANGING, "banging partner line")

	print("--- 4. living door")
	adv(4.0)
	g.player.position = World.POS_DOOR + Vector3(-1.5, 0, 0)
	adv(0.2)
	ok(g.hud.dialog_lbl.text == Bot.DOOR, "door partner line on approach")
	g.press_interact()
	ok(g.state == S.DOOR and g.hud.door_panel.visible, "E touches the door: plate close-up opens")
	var plates: Array = g.door.agent_view["plates"]
	var uniq := {}
	var bad := false
	for id in plates:
		uniq[id] = true
		if not DoorData.SYMBOLS.has(id):
			bad = true
	ok(plates.size() == 20 and uniq.size() == 20 and not bad, "20 of the 40 symbols dealt to the door")
	var rounds: Array = g.door.agent_view["rounds"]
	var targets: Array = g.door.partner_view["targets"]
	var deal_ok: bool = rounds.size() == 4 and targets.size() == 4
	for r in rounds.size():
		var seen := {}
		for i in 4:
			var d: Array = rounds[r]["dials"][i]
			deal_ok = deal_ok and d.size() == 5 and d.has(targets[r][i]) and rounds[r]["start"][i] != d.find(targets[r][i])
			for id in d:
				seen[id] = true
		deal_ok = deal_ok and seen.size() == 20
	ok(deal_ok, "4 rounds: the 20 symbols split 4 dials x 5, one target per dial, no dial starts on target")
	var mix_ok := true
	var uneven := false
	for k in 200:
		var dd = DoorData.new()
		var r := RandomNumberGenerator.new()
		r.seed = k
		dd.deal(r)
		var fam := {}
		for f: String in DoorData.FAMILIES:
			fam[f] = 0
		for id: String in dd.agent_view["plates"]:
			fam[id.get_slice("_", 0)] += 1
		for f: String in DoorData.FAMILIES:
			uneven = uneven or fam[f] != 4
			if fam[f] < 2 or fam[f] > 6:
				mix_ok = false
		if fam["grey"] < 4 or fam["alien"] < 4:
			mix_ok = false
	ok(mix_ok and uneven, "200 deals: each animal 2-6, grey + alien always >= 4, not always 4 each")
	ok(not g.door.agent_view.has("targets") and not g.door.partner_view.has("rounds")
		and not g.door.agent_view.has("piece_key") and not g.door.partner_view.has("tray")
		and not g.door.partner_view["vents"].has("leak")
		and not g.door.partner_view["lift"].has("breakers") and not g.door.agent_view["lift"].has("bus") and not g.door.partner_view["lift"].has("lamps")
		and not g.door.partner_view.has("holes") and not g.door.partner_view.has("rot"), "agent/partner data kept split (all beats)")
	ok(g.world.dials.size() == 4 and g.world.sync_lights.size() == 4 and g.world.lever != null, "3D gate: 4 dials, 4 sync lights, a lever")
	adv(0.1)
	var first: String = g.hud.dialog_lbl.text
	ok(first == g.bot.door_call(0) and String(DoorData.SYMBOLS[targets[0][0]]["name"]) in first and String(DoorData.SYMBOLS[targets[0][3]]["name"]) in first
		and first.ends_with("Lever!"), "partner calls all 4 dial targets, then the lever")
	# hands on the 3D lock: Tab hides the close-up, clicks go through the camera onto the dials / lever
	key(KEY_TAB)
	ok(not g.hud.door_panel.visible, "Tab hides the close-up: hands on the 3D lock")
	g.player.rotation.y = -PI / 2
	g.cam.rotation.x = 0.0
	var d0: int = g.dial_pos[0]
	var d2: int = g.dial_pos[2]
	click(MOUSE_BUTTON_LEFT, g.world.dials[2].global_position)
	click(MOUSE_BUTTON_LEFT, g.world.dials[0].global_position)
	ok(g.dial_pos[0] == posmod(d0 + 1, 5) and g.dial_pos[2] == posmod(d2 + 1, 5) and g.door_step == 0,
		"clicking a 3D dial turns that dial one wedge; nothing judged yet")
	click(MOUSE_BUTTON_RIGHT, g.world.dials[0].global_position)
	click(MOUSE_BUTTON_RIGHT, g.world.dials[2].global_position)
	ok(g.dial_pos[0] == d0 and g.dial_pos[2] == d2, "right-click turns it back")
	t = g.time_left
	click(MOUSE_BUTTON_LEFT, g.world.lever.to_global(Vector3(-0.2, 0.12, 0)))   # every dial starts off target
	ok(near(g.time_left, t - 10.0) and g.door_step == 0, "lever with dials off: -10 s, same round")
	ok(g.hud.dialog_lbl.text == Bot.DOOR_WRONG, "wrong-pull partner line")
	g.solve_dials()
	key(KEY_TAB)
	ok(g.hud.door_panel.visible, "Tab brings the close-up back")
	var dp = g.hud.door_panel
	dp.open_zoom(2)
	var dz2: int = g.dial_pos[2]
	dp.zoom_btns[1].pressed.emit()
	ok(dp.zoom.visible and g.dial_pos[2] == posmod(dz2 + 1, 5) and dp.zoom_pick.sym_id == g.door.agent_view["rounds"][g.door_step]["dials"][2][g.dial_pos[2]], "dial pop-up: turns that dial and shows its pick big")
	dp.zoom_btns[0].pressed.emit()
	dp.close_zoom()
	ok(not dp.zoom.visible and g.dial_pos[2] == dz2, "pop-up turns back and closes")
	g.hud.door_panel.lever.pressed.emit()   # through the real lever button
	ok(g.door_step == 1 and not g.door_open, "all 4 dials on target + lever = sync 1")
	ok(g.dial_pos == rounds[1]["start"], "after a sync the dials reshuffle to round 2")
	adv(0.1)
	ok(String(DoorData.SYMBOLS[targets[1][0]]["name"]) in g.hud.dialog_lbl.text, "partner calls round 2's targets")
	t = g.time_left
	for r in range(1, 4):
		ok(not g.door_open, "door still shut before sync %d" % (r + 1))
		g.solve_dials()
		g.pull_sync()
	ok(g.door_open and near(g.time_left, t + 30.0), "4 syncs: door opens, +30 s")
	adv(2.0)
	ok(g.state == S.MOSAIC and g.hud.door_panel.mosaic_root.visible, "white light, mosaic shown")

	print("--- 5. mosaic (co-op: agent has the frame, partner has the key) + white out")
	var tray: Array = g.door.agent_view["tray"]
	var key: Dictionary = g.door.partner_view["piece_key"]
	var sym_only := true
	for gl in tray:
		if not (gl in plates):
			sym_only = false
	ok(tray.size() == 10 and sym_only and key.size() == 10, "agent sees 10 pieces, each a door symbol; partner holds the key")
	var holes: Array = g.door.agent_view["holes"]
	var hk := true
	for gl in key:
		if not (key[gl] in holes):
			hk = false
	ok(holes.size() == 10 and hk and g.hud.door_panel.slot_btns.size() == 12 and g.door.agent_view["picture"] == g.door.partner_view["picture"],
		"4 x 3 frame, 10 random holes = exactly the key's slots")
	var empty_ok := true
	for sl in 12:
		if g.hud.door_panel.slot_btns[sl].get_child(0).hole != (sl in holes):
			empty_ok = false
	ok(empty_ok, "V6: agent's frame shows the picture around 10 EMPTY sockets (no outline of the missing parts)")
	var pics := {}
	var hole_sets := {}
	for k in 40:
		var dd = DoorData.new()
		var r := RandomNumberGenerator.new()
		r.seed = 1000 + k
		dd.deal(r)
		pics[dd.agent_view["picture"]] = true
		hole_sets[str(dd.agent_view["holes"])] = true
	ok(pics.size() == 8 and hole_sets.size() >= 30, "V6: 8 different mosaic pictures, holes random (%d hole layouts in 40 deals)" % hole_sets.size())
	g.hud.door_panel.piece_btns[0].pressed.emit()                 # pick up A = read its glyph out
	var said: String = g.hud.dialog_lbl.text
	ok(DoorData.slot_text(key[tray[0]]) in said and String(DoorData.SYMBOLS[tray[0]]["name"]) in g.caption,
		"agent describes the glyph; the operator names the hole from his key")
	var wrong_slot: int = holes.filter(func(h): return h != key[tray[0]])[0]
	t = g.time_left
	ok(not g.place_mosaic(0, wrong_slot) and g.mosaic_placed == 0 and near(g.time_left, t - 5.0), "wrong slot: refused, -5 s")
	ok(g.hud.dialog_lbl.text.begins_with("NO"), "partner 'NO' line")
	g.hud.door_panel.piece_btns[0].pressed.emit()                 # through the real buttons
	g.hud.door_panel.slot_btns[key[tray[0]]].pressed.emit()
	ok(g.mosaic_placed == 1 and g.hud.dialog_lbl.text.begins_with("Yes"), "right slot: partner confirms, piece locks")
	for pc in range(1, 10):
		ok(g.state == S.MOSAIC, "mosaic not complete with %d pieces" % pc)
		g.ask_piece(pc)
		g.place_mosaic(pc, key[tray[pc]])
	ok(g.mosaic_placed == 10 and g.state == S.WHITEOUT, "10 pieces placed -> white out")
	t = g.time_left
	adv(2.0)
	ok(g.hud.white.color.a >= 1.0 and g.hud.center_lbl.text == "", "screen fully white, silent beat (no text yet)")
	adv(1.0)
	ok(g.hud.center_lbl.text == "LAST WEEK", "text: LAST WEEK")
	adv(3.0)
	ok(g.state == S.COMPLETE and g.hud.sub_lbl.text == "MISSION 1 COMPLETE — time remaining: %s\nPress R to play again" % g.time_text(),
		"MISSION 1 COMPLETE — time remaining + Press R to play again")
	ok(near(g.time_left, t), "timer frozen after the mosaic")
	print("    (finished with %s on the clock)" % g.time_text())

	print("--- 6. restart, timer 0:00 = fail, R restarts")
	var old := g
	key(KEY_R)
	await get_tree().process_frame
	await get_tree().process_frame
	g = boot.game
	ok(g != old and g.state == S.INTRO and near(g.time_left, 300.0) and not g.pipe_lifted, "R after complete: fresh mission")
	key(KEY_R)
	await get_tree().process_frame
	ok(boot.game == g, "R mid-mission does nothing")
	g.skip_intro()
	g.time_left = 1.0
	adv(0.5)
	ok(g.state == S.PIPE, "0.5 s left: still playing")
	adv(1.0)
	ok(g.state == S.FAILED and g.time_text() == "0:00" and g.hud.timer_lbl.text == "0:00", "timer 0:00 = mission failed")
	ok(g.hud.center_lbl.text == "MISSION FAILED" and g.hud.sub_lbl.text == "TRY AGAIN (R)", "fail screen: TRY AGAIN (R)")
	g.in_e = true
	adv(4.0)
	g.in_e = false
	ok(not g.pipe_lifted, "no actions after failing")
	old = g
	key(KEY_R)
	await get_tree().process_frame
	await get_tree().process_frame
	g = boot.game
	ok(g != old and g.state == S.INTRO and g.time_text() == "5:00", "R after fail: restarts at 5:00")

	print("--- 7. water risk: stay pinned and you drown")
	g.skip_intro()
	adv(15.0)
	ok(g.state == S.PIPE and g.hud.water_tint.color.a > 0.0, "15 s pinned: water near your face, screen tints")
	adv(4.0)
	ok(Bot.WATER_PINNED in g.lines_log, "partner warns: lift the pipe")
	ok(g.breath < 1.0 or g.water_level >= Game.MOUTH_PINNED - 0.05, "breath starts to go")
	adv(12.0)
	ok(g.state == S.FAILED and g.hud.center_lbl.text == "YOU DROWNED", "never lifting the pipe = drowned")
	old = g
	key(KEY_R)
	await get_tree().process_frame
	await get_tree().process_frame
	g = boot.game
	g.skip_intro()
	g.in_e = true
	adv(3.1)
	g.in_e = false
	adv(30.0)
	ok(g.state == S.VENTS and g.breath == 1.0, "standing up buys time: 30 s on your feet, still breathing")
	for i in 4:
		key(KEY_P)
		g.van_request("ping")
	ok(g.agent_pings == 0 and g.agent_ping_n == 3 and g.van_pings == 0 and g.van_ping_n == 3, "V6: PING is limited (3 each way per run)")

	print("--- 8. V5 real-time intro (same room, same models) -> gameplay handover")
	old = g
	boot.restart()
	await get_tree().process_frame
	await get_tree().process_frame
	g = boot.game
	g.start_cutscene(false)
	ok(g.state == S.CUTSCENE and near(g.cam.position.y, Game.EYE_PINNED) and g.hud.dialog_lbl.text == "", "boot: cutscene state, camera pinned, partner silent")
	ok(g.cut.body.visible and g.cut.cam.current and g.cut.skel.get_bone_count() == 66 and g.cut.bones.size() == 9 and not g.hands.visible,
		"real-time intro: Meshy soldier (66-bone rig, 9 posed bones) in the room, cutscene camera on, first-person hands hidden")
	adv(2.0)
	ok(g.world.pipe.position.y > World.PIPE_POS.y + 1.5 and not g.world.pours[0].visible, "before the burst: pipe still up in the ceiling, no water pouring")
	adv(5.0)
	ok(g.state == S.CUTSCENE and near(g.time_left, 300.0) and g.water_level == Game.WATER_START, "timer and water frozen during the cutscene")
	g.in_e = true
	g.in_move = Vector2(0, -1)
	adv(1.0)
	g.in_e = false
	g.in_move = Vector2.ZERO
	ok(not g.pipe_lifted and g.hold_t == 0.0, "no gameplay input during the cutscene")
	key(KEY_W)
	ok(g.state == S.PIPE and g.hud.dialog_lbl.text == Bot.WAKE and g.objective == "GET OUT FROM UNDER THE PIPE", "any key skips: straight to PIPE, partner's first line")
	ok(g.hands.pose == "push" and near(g.cam.position.y, Game.EYE_PINNED) and near(g.world.pipe.position.x, World.PIPE_POS.x) and not g.pipe_lifted,
		"handover frame: pinned at the pipe, hands on it")
	adv(1.0)
	ok(near(g.time_left, 299.0), "timer starts at the handover")
	ok(near(g.player.position.x, World.POS_START.x) and near(g.player.position.z, World.POS_START.z), "agent at POS_START")
	boot.restart()
	await get_tree().process_frame
	g = boot.game
	g.start_cutscene(false)
	adv(Game.CUT_LEN - 0.5)
	ok(g.state == S.CUTSCENE and near(g.world.pipe.position.y, World.PIPE_POS.y) and g.world.pours[0].visible,
		"intro still playing at %.1f s: pipe has come down on him, water pouring" % (Game.CUT_LEN - 0.5))
	var gap: float = g.cut.cam.global_position.distance_to(g.cam.global_position)
	ok(gap < 0.2, "intro camera has glided into the first-person spot (%.2f m away)" % gap)
	adv(0.6)
	ok(g.state == S.PIPE and g.time_left > 299.0 and g.hud.dialog_lbl.text == Bot.WAKE, "intro end hands over to PIPE, timer starts at 5:00")
	ok(g.cam.current and not g.cut.body.visible and g.hands.visible, "handover: first-person camera, body model hidden, hands back")
	adv(2.0)
	ok(g.time_left < 299.0 and g.water_level > Game.WATER_START, "after the intro: clock running, water rising")

	# ---- SOUND (V6): sounds + cues only, no voices; buses + mute
	var sfx := ["alarm_loop", "water_loop", "steam_loop", "breath_loop", "pipe_burst", "splash", "surge", "ding", "groan",
		"shriek", "clunk", "click", "plate_press", "buzz_wrong", "chime_ok", "key_beep", "key_ok", "ping", "radio_crackle",
		"step_0", "step_wet_0", "tick", "door_grind", "whiteout", "banging", "ui_click"]
	var loaded := sfx.filter(func(n): return Audio._stream(n) != null)
	ok(loaded.size() == sfx.size(), "sound: all %d sounds load (%d)" % [sfx.size(), loaded.size()])
	ok((Audio._stream("water_loop") as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_FORWARD, "sound: ambience loops are seamless loops")
	Audio.cue("[ELEVATOR DING]")
	var c1: String = Audio.last
	Audio.cue("[THE LIFT GROANS — IT'S SLIPPING]")
	var c2: String = Audio.last
	Audio.cue("[KEYPAD BUZZ — the van's code was wrong]")
	ok(c1 == "ding" and c2 == "groan" and Audio.last == "buzz_wrong", "sound: caption cues play their sounds (ding / groan / buzz)")
	ok(AudioServer.get_bus_index("SFX") > 0 and AudioServer.get_bus_index("Ambience") > 0 and AudioServer.get_bus_index("UI") > 0, "sound: separate SFX / Ambience / UI buses")
	Audio.set_muted(true)
	var m := AudioServer.is_bus_mute(0)
	Audio.set_muted(false)
	ok(m and not AudioServer.is_bus_mute(0), "sound: M mutes everything")
	print("FABLE TEST: ALL PASS" if fails == 0 else "FABLE TEST: %d FAILED" % fails)
	get_tree().quit(1 if fails > 0 else 0)

