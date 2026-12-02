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

func plate_of(id: String) -> int:
	return g.door.agent_view["plates"].find(id)

func run(boot: Node) -> void:
	g = boot.game
	print("--- 1. skeleton")
	ok(g.state == S.INTRO and g.time_text() == "5:00", "starts in cold open, timer 5:00")
	ok(g.world.vents.size() == 9 and g.world.pipe != null and g.world.elev_doors.size() == 2
		and g.world.side_door != null and g.world.living_door != null and g.world.plates.size() == 20,
		"world has pipe, 9 vents, elevator, side door, living door with 20 plates")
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
	adv(0.6)
	g.in_e = false
	ok(g.pipe_lifted and g.state == S.VENTS, "hold E 3 s lifts the pipe")
	adv(2.0)
	ok(g.cam.position.y > 1.5, "camera rises to eye height")
	g.in_move = Vector2(0, 1)   # walk backwards into the wall at x=0
	adv(3.0)
	g.in_move = Vector2.ZERO
	ok(g.player.position.x < p0.x and g.player.position.x >= 0.3, "WASD moves and the wall stops the agent")
	# nine vents: unique number + colour + shape, burst vent random, water pours from it
	var ids := {}
	for vi in g.world.vent_info:
		ids[str(vi["colour"]) + "/" + str(vi["shape"])] = true
	ok(g.world.vent_info.size() == 9 and ids.size() == 9, "9 vents, each a unique colour + shape pair (and number 1-9)")
	# V6 water split: agent sees serials (physical), van sees telemetry by serial only (data)
	var bp: Vector3 = g.world.vent_info[g.vent_correct - 1]["pos"]
	ok(g.vent_correct >= 1 and g.vent_correct <= 9 and g.world.steam.size() == 18
		and Vector2(g.world.pours[0].position.x - bp.x, g.world.pours[0].position.z - bp.z).length() > 0.3,
		"V6: burst vent hidden — steam on all 9 vents, water falls from the main, not from the burst vent")
	var serials: Array = g.door.agent_view["vents"]["serials"]
	var su0 := {}
	for sr in serials:
		su0[sr] = true
	ok(serials.size() == 9 and su0.size() == 9, "V6: 9 different serials stencilled on the vents")
	var rows: Array = g.door.partner_view["vents"]["rows"]
	var by_serial_only := true
	for r in rows:
		if r.has("n") or r.has("num") or r.has("vent"):
			by_serial_only = false
	var cands: Array = DoorData.burst_serials(g.door.partner_view)
	ok(rows.size() == 12 and by_serial_only and cands.size() == 2, "V6: van telemetry = 12 lines by serial only; 2 burst signatures (one is another room)")
	ok(g.door.serial_of(g.vent_correct) in cands and cands.filter(func(c): return c in serials).size() == 1,
		"V6: exactly one burst serial is on a vent in this room = the burst vent")
	var twin: String = cands[0] if cands[1] == g.door.serial_of(g.vent_correct) else cands[1]
	var diff := 0
	for ci in twin.length():
		if twin[ci] != g.door.serial_of(g.vent_correct)[ci]:
			diff += 1
	ok(diff == 1, "V6: the other-room burst serial is one lookalike character away (%s vs %s)" % [twin, g.door.serial_of(g.vent_correct)])
	adv(4.5)
	ok(g.hud.dialog_lbl.text == g.bot.vent_call() and cands[0] in g.hud.dialog_lbl.text and cands[1] in g.hud.dialog_lbl.text,
		"V6 solo bot calls both burst serials (it can't see the room)")
	var w1: int = 1 if g.vent_correct != 1 else 2
	var w2: int = 9 if g.vent_correct != 9 else 8
	var t: float = g.time_left
	key(KEY_0 + w1)
	ok(near(g.time_left, t - 5.0) and g.state == S.VENTS and g.puff > 0.0, "wrong vent (key): -5 s, smoke puff")
	ok(g.hud.dialog_lbl.text.ends_with(Bot.VENT_WRONG), "wrong vent partner line")
	var lvl: float = g.water_level
	g.press_vent(w2)
	ok(near(g.time_left, t - 10.0) and g.state == S.VENTS and not g.vent_shut, "second wrong vent: -5 s")
	ok(g.water_level > lvl + Game.WATER_SURGE * 0.9, "wrong vent: water surges higher")
	g.press_vent(g.vent_correct)
	ok(near(g.time_left, t - 10.0 + 30.0) and g.vent_shut and g.state == S.ELEVATOR, "burst vent shut: +30 s, on to elevator")
	ok(g.hud.dialog_lbl.text == Bot.VENT_RIGHT, "right vent partner line")
	adv(6.0)
	ok(g.world.water.position.y < 0.2 and not g.world.sprinklers[0].visible and not g.world.pours[0].visible, "sprinklers + pouring stop, water drops")

	print("--- 3. elevator + crowbar")
	ok(g.bot.lift_call() in g.lines_log and DoorData.note_text(g.door.partner_view) in g.bot.lift_call(), "elevator partner line said (with the van's sticky note)")
	g.press_interact()
	ok(not g.side_open, "E far from the side door does nothing")
	adv(10.0)
	ok(g.groans >= 1 and g.hack_progress == 0.0, "dawdling: hack stalls, elevator groans lower")
	g.player.position = World.POS_SIDE_DOOR + Vector3(0, 0, 1)
	adv(0.1)
	key(KEY_E)
	ok(g.hud.prompt_lbl.text.begins_with("Side door locked") and not g.side_open, "V6: side door locked until the van cracks the lift code")
	# a wrong code from the van side: host rejects, resets, -5 s on the shared clock
	var right_code: Array = g.door.code()
	t = g.time_left
	ok(g.van_request("digit", (right_code[0] % 9) + 1) and g.van_request("digit", right_code[1]), "van keys digits (accepted as input)")
	ok(not g.van_request("digit", right_code[2]) and g.code_in.is_empty() and not g.code_ok and near(g.time_left, t - 5.0),
		"V6: wrong 3-digit code: host rejects it, keypad resets, -5 s")
	ok(not g.van_request("bogus", 1) and not g.van_request("digit", 42), "host ignores invalid requests")
	# the code needs BOTH sides: floor sign + breakers (agent, inside) + sticky note (van)
	ok(g.door.agent_view["lift"].has("floor") and not g.door.partner_view["lift"].has("floor")
		and g.door.partner_view["lift"].has("note") and not g.door.agent_view["lift"].has("note"), "V6: 2 code digits inside, 1 only on the van")
	g.player.position = World.POS_FLOOR_SIGN
	adv(0.1)
	ok(g.hud.prompt_lbl.text == "E — Read the floor sign", "floor sign prompt")
	g.press_interact()
	ok(str(g.door.agent_view["lift"]["floor"]) in g.caption, "agent reads the floor sign")
	g.player.position = World.POS_BREAKERS
	adv(0.1)
	ok(g.hud.prompt_lbl.text == "E — Read the breaker panel", "breaker panel prompt")
	g.press_interact()
	ok(g.caption.begins_with("[BREAKERS]") and g.caption.count("ON") + g.caption.count("off") == 12, "agent reads all 12 breakers")
	adv(2.5)
	ok(g.code_ok and g.wrong_codes == 1 and g.hud.dialog_lbl.text == Bot.CODE_IN, "solo bot keys the right code through van requests -> accepted")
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
	var seq: Array = g.door.partner_view["sequence"]
	var uniq := {}
	var bad := false
	for id in plates:
		uniq[id] = true
		if "sun" in id or "cog" in id or not DoorData.SYMBOLS.has(id):
			bad = true
	ok(plates.size() == 20 and uniq.size() == 20 and not bad, "20 of the 40 symbols on the door (5 x 4), no sun, no cogs")
	var su := {}
	for id in seq:
		su[id] = true
	ok(seq.size() == 6 and su.size() == 6, "6-step sequence of distinct symbols")
	var seqs := {}
	for k in 20:
		var dd = DoorData.new()
		var r := RandomNumberGenerator.new()
		r.seed = k
		dd.deal(r)
		seqs[str(dd.partner_view["sequence"])] = true
	ok(seqs.size() >= 15, "sequence is randomised per run (%d different in 20 deals)" % seqs.size())
	var call_ok := true
	for id: String in seq:
		var decoy: String = DoorData.SYMBOLS[id]["decoy"]
		if decoy == id or not plates.has(decoy) or DoorData.call_text(id) != "%s — not %s" % [DoorData.SYMBOLS[id]["name"], DoorData.SYMBOLS[decoy]["name"]]:
			call_ok = false
	ok(call_ok, "every called symbol warns about its lookalike, and the lookalike is on the wall")
	var mix_ok := true
	var uneven := false
	for k in 200:
		var dd = DoorData.new()
		var r := RandomNumberGenerator.new()
		r.seed = k
		dd.deal(r)
		var pl: Array = dd.agent_view["plates"]
		var fam := {}
		for f: String in DoorData.FAMILIES:
			fam[f] = 0
		var u := {}
		for id: String in pl:
			u[id] = true
			fam[id.get_slice("_", 0)] += 1
		for f: String in DoorData.FAMILIES:
			uneven = uneven or fam[f] != 4
			if fam[f] < 2 or fam[f] > 6:
				mix_ok = false
		if u.size() != 20 or fam["grey"] < 4 or fam["alien"] < 4:
			mix_ok = false
	ok(mix_ok and uneven, "200 deals: 20 distinct plates, each animal 2-6, grey + alien always >= 4, not always 4 each")
	var rots: Array = g.door.agent_view["rot"]
	var rot_ok: bool = rots.size() == 20 and g.hud.door_panel.plate_btns[3].get_child(0).rot == rots[3]
	var rot_spread := 0
	for rv in rots:
		if rv > 0.3 and rv < TAU - 0.3:
			rot_spread += 1
	ok(rot_ok and rot_spread >= 8, "V6: each plate sits at a random angle on the agent's door")
	ok(not g.door.agent_view.has("sequence") and not g.door.partner_view.has("plates")
		and not g.door.agent_view.has("piece_key") and not g.door.partner_view.has("tray")
		and not g.door.partner_view["vents"].has("serials") and not g.door.agent_view["vents"].has("rows")
		and not g.door.partner_view["lift"].has("breakers") and not g.door.agent_view["lift"].has("order")
		and not g.door.partner_view.has("holes") and not g.door.partner_view.has("rot"), "agent/partner data kept split (all beats)")
	adv(0.1)
	var first: String = g.hud.dialog_lbl.text
	ok(first == g.bot.door_call(0) and DoorData.call_text(seq[0]) in first and DoorData.call_text(seq[3]) in first
		and first.ends_with("Go, go, before it loops!"), "partner calls the first four symbols")
	var wrong_id: String = DoorData.SYMBOLS[seq[0]]["decoy"]
	if wrong_id == "" or wrong_id == seq[0]:
		wrong_id = plates[0] if plates[0] != seq[0] else plates[1]
	t = g.time_left
	g.press_plate(plate_of(wrong_id))
	ok(near(g.time_left, t - 10.0) and g.door_step == 0, "wrong symbol on step 1: -10 s, still step 1")
	ok(g.hud.dialog_lbl.text == Bot.DOOR_WRONG, "wrong-symbol partner line")
	g.press_plate(plate_of(seq[0]))
	g.hud.door_panel.plate_btns[plate_of(seq[1])].pressed.emit()   # through the real button
	ok(g.door_step == 2, "two right symbols -> step 3")
	adv(0.1)
	ok(DoorData.call_text(seq[2]) in g.hud.dialog_lbl.text and not (DoorData.call_text(seq[0]) in g.hud.dialog_lbl.text),
		"call-out advances: on step 3 partner names symbol 3, not symbol 1")
	t = g.time_left
	var not_seq: String = ""
	for id in plates:
		if not (id in seq):
			not_seq = id
	g.press_plate(plate_of(not_seq))
	ok(g.door_step == 0 and near(g.time_left, t - 10.0), "V6: wrong symbol on step 3 restarts the sequence from symbol 1, -10 s")
	g.press_plate(plate_of(seq[0]))
	g.press_plate(plate_of(seq[1]))
	var loops: int = g.door_loops
	adv(Game.LOOP_PERIOD + 0.5)
	ok(g.door_loops == loops + 1 and g.door_step == 2, "call-out loops; progress kept")
	ok(DoorData.call_text(seq[2]) in g.hud.dialog_lbl.text and not (DoorData.call_text(seq[0]) in g.hud.dialog_lbl.text),
		"after a loop the partner still calls the step you are on (playtest bug 1)")
	t = g.time_left
	for i in range(2, 6):
		ok(not g.door_open, "door still shut before step %d" % (i + 1))
		if i == 5:
			adv(3.5)
			ok(g.hud.dialog_lbl.text.begins_with("LAST ONE") and DoorData.call_text(seq[5]) in g.hud.dialog_lbl.text
				and not (DoorData.call_text(seq[0]) in g.hud.dialog_lbl.text), "step 6: partner calls the 6th symbol, not the 1st")
			t = g.time_left
		g.press_plate(plate_of(seq[i]))
	ok(g.door_open and near(g.time_left, t + 30.0), "6 symbols in order: door opens, +30 s")
	adv(2.0)
	ok(g.state == S.MOSAIC and g.hud.door_panel.mosaic_root.visible, "white light, mosaic shown")

	print("--- 5. mosaic (co-op: agent has the frame, partner has the key) + white out")
	var tray: Array = g.door.agent_view["tray"]
	var key: Dictionary = g.door.partner_view["piece_key"]
	var glyph_only := true
	for gl in tray:
		if not DoorData.GLYPHS.has(gl):
			glyph_only = false
	ok(tray.size() == 6 and glyph_only and key.size() == 6, "agent sees 6 face-down pieces (glyphs only); partner holds the glyph key")
	var holes: Array = g.door.agent_view["holes"]
	var hk := true
	for gl in key:
		if not (key[gl] in holes):
			hk = false
	ok(holes.size() == 6 and hk and g.hud.door_panel.slot_btns.size() == 12 and g.door.agent_view["picture"] == g.door.partner_view["picture"],
		"V6: 4 x 3 frame, 6 random holes = exactly the key's slots")
	var empty_ok := true
	for sl in 12:
		if g.hud.door_panel.slot_btns[sl].get_child(0).hole != (sl in holes):
			empty_ok = false
	ok(empty_ok, "V6: agent's frame shows the picture around 6 EMPTY sockets (no outline of the missing parts)")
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
	ok(DoorData.slot_text(key[tray[0]]) in said and DoorData.GLYPHS[tray[0]] in g.caption,
		"agent describes the glyph; the operator names the hole from his key")
	var wrong_slot: int = holes.filter(func(h): return h != key[tray[0]])[0]
	t = g.time_left
	ok(not g.place_mosaic(0, wrong_slot) and g.mosaic_placed == 0 and near(g.time_left, t - 5.0), "wrong slot: refused, -5 s")
	ok(g.hud.dialog_lbl.text.begins_with("NO"), "partner 'NO' line")
	g.hud.door_panel.piece_btns[0].pressed.emit()                 # through the real buttons
	g.hud.door_panel.slot_btns[key[tray[0]]].pressed.emit()
	ok(g.mosaic_placed == 1 and g.hud.dialog_lbl.text.begins_with("Yes"), "right slot: partner confirms, piece locks")
	for pc in range(1, 6):
		ok(g.state == S.MOSAIC, "mosaic not complete with %d pieces" % pc)
		g.ask_piece(pc)
		g.place_mosaic(pc, key[tray[pc]])
	ok(g.mosaic_placed == 6 and g.state == S.WHITEOUT, "6 pieces placed -> white out")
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
