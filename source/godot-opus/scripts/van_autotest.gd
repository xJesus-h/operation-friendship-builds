extends Node
## Headless VAN auto-test (V6): godot --headless --path . -- --van-test   -> "VAN TEST: ALL PASS"
## Solo VAN mode: a hidden local host game + the scripted agent (sim_agent.gd); the test plays the van
## through the van UI / van model, using ONLY what the van can see (partner_view, snapshot, radio text).
const Game := preload("res://scripts/game.gd")
const DoorData := preload("res://scripts/door_data.gd")
const Bot := preload("res://scripts/partner_bot.gd")
const S := Game.S

var fails := 0
var passes := 0
var h: Node3D          # hidden host game
var v: RefCounted      # van model (thin client)
var ui: Control

func ok(c: bool, what: String) -> void:
	if c:
		passes += 1
		print("PASS  ", what)
	else:
		fails += 1
		print("FAIL  ", what)

func adv(sec: float) -> void:
	var t := 0.0
	while t < sec - 0.001:
		h.tick(0.05)
		t += 0.05
	v.poll()
	ui.refresh()

func near(a: float, b: float) -> bool:
	return absf(a - b) < 0.06

func radio() -> String:
	return "\n".join(h.radio)

func run(boot: Node) -> void:
	for seed_value in [11, 222, 3333]:
		await _one_run(boot, seed_value)
	print("VAN TEST: %d PASS / %d FAIL" % [passes, fails])
	print("VAN TEST: ALL PASS" if fails == 0 else "VAN TEST: FAILURES")
	get_tree().quit(0 if fails == 0 else 1)

func _one_run(boot: Node, seed_value: int) -> void:
	print("--- seed %d" % seed_value)
	Game.practiced = {"burst": true, "trip": true}     # full penalties: practice is tested in autotest
	boot.restart_van(seed_value, false)
	await get_tree().process_frame
	h = boot.solo_game
	v = boot.van
	ui = boot.van_ui
	ok(v.solo and v.view == h.door.partner_view and v.host == h, "solo VAN: the van model holds the host's partner_view")
	ok(not v.view.has("plates") and not v.view.has("tray") and not v.view.has("holes") and not v.view["vents"].has("serials")
		and not v.view["lift"].has("floor") and not v.view["lift"].has("breakers"), "the van never gets agent_view data")
	ok(ui.menu.size() == 6 and ui.cam_views.size() == 4, "UI: 6 menu screens, 4 CCTV feeds")
	var cam_wait := Time.get_ticks_msec()
	while ui.cam_frames < 4 and Time.get_ticks_msec() - cam_wait < 4000:
		await get_tree().process_frame
	ok(ui.cam_frames >= 4, "solo van: LIVE CCTV frames arrive from the local agent's world (%d)" % ui.cam_frames)
	ui.show_screen("HACK")
	ok(ui.pages["HACK"].visible and not ui.pages["VENTS"].visible, "menu switches screens")
	ui.show_screen("VENTS")

	# ---- PIPE -> VENTS
	adv(3.5)
	ok(h.state == S.VENTS and v.st() == "VENTS" and h.pipe_lifted, "scripted agent lifts the pipe; van sees VENTS")
	ok(ui.valve_btns.size() == 9 and ui.main_btns.size() == 3 and ui.vent_steps.text != "",
		"VENTS: manifold with 9 valves, 3 mains, tutorial step card")
	t0_check_digit_ignored()
	# first run: practice valve before the clock (the van is human; the scripted agent needs no practice)
	ok(v.snap["drill"] == "valve" and ui.test_btn.visible and ui.vent_steps.text.begins_with("○ Practice"), "practice valve card + TEST valve before the clock")
	var tp: float = v.time_left()
	ui.test_btn.pressed.emit()
	adv(0.1)
	drag(Game.CRANK_RAD + 0.3)
	adv(0.1)
	ok(h.sel == Game.TEST_VALVE and h.crank == 0.0 and h.patched == "" and ui.tracer.visible and not ui.crank_wheel.visible,
		"TEST selected: the wheel is refused until the van patches into the motor (trace board shown)")
	trace([Vector2(50, 129), Vector2(101, 129)])     # straight into a firewall block
	adv(0.1)
	ok(ui.tracer.pts.is_empty() and h.patched == "" and near(v.time_left(), tp), "trace hits a firewall: line cut, back to the van, free in practice")
	trace(ui.tracer.SAFE.slice(1))
	adv(0.1)
	ok(h.patched == Game.TEST_VALVE and v.snap["patched"] == Game.TEST_VALVE and ui.crank_wheel.visible and not ui.tracer.visible,
		"line traced from the van to the motor: TEST valve patched in, the wheel unlocks")
	drag(-PI)     # anticlockwise does nothing
	adv(2.0)
	ok(h.sel == Game.TEST_VALVE and h.crank == 0.0 and near(v.time_left(), tp), "TEST selected, wrong-way drag ignored, clock stopped")
	drag(Game.CRANK_RAD + 0.3)
	adv(0.1)
	ok(h.drill == "" and not ui.test_btn.visible and h.sel == "" and near(v.time_left(), tp - 0.1), "4 turns of the wheel: practice done, clock runs")
	var leak_s: String = h.door.leak_serial()
	ok(("Serial on it: %s" % leak_s) in radio(), "agent radios the pouring pipe's serial")
	var m: int = DoorData.main_of(h.vent_correct - 1)
	var o: int = Game.overflow_of(m)
	v.request("call", {"kind": "bleed", "value": v.view["vents"]["bleed"][o]})     # van: "bleed tap on main o"
	adv(1.5)
	ui.valve_btns[leak_s].pressed.emit()
	ui.main_btns[m].pressed.emit()
	adv(0.1)
	ok(h.sel == leak_s and not h.main_open[m] and h.bleeding == o, "van selects the valve + shuts its main; agent bleeds the overflow main")
	var tc: float = v.time_left()
	trace([Vector2(50, 129), Vector2(101, 129)])
	adv(0.1)
	ok(near(v.time_left(), tc - 0.1 - Game.PATCH_PENALTY) and h.patched == "", "live clock: a cut trace line costs 0:03")
	trace(ui.tracer.SAFE.slice(1))
	adv(0.1)
	ok(h.patched == leak_s, "van patches into the pouring pipe's valve motor")
	var t0: float = v.time_left()
	drag(Game.CRANK_RAD * 0.5)
	adv(0.1)
	ok(near(h.crank, 0.5) and absf(ui.crank_wheel.angle - Game.CRANK_RAD * 0.5) < 0.4, "half the turns: valve half shut, the wheel turns with it")
	drag(Game.CRANK_RAD * 0.5 + 0.3)
	adv(0.1)
	ok(h.vent_shut and v.st() == "ELEVATOR" and near(v.time_left(), t0 - 0.2 + 30.0) and h.vent_bursts == 0,
		"van drags the CRANK wheel round: seized valve turns, +0:30, no burst, lift beat")

	# ---- HACK: agent reads the lamps, van has the wiring, agent flips what the van says
	adv(0.2)
	var rt := radio().get_slice("Breaker lamps:", radio().count("Breaker lamps:"))
	var lamps: Array = []
	for i in 8:
		lamps.append(rt.contains("%d ON" % (i + 1)))
	ok(lamps == h.door.agent_view["lift"]["lamps"], "agent reads the 8 lamps on the radio")
	ok(ui.meter_lbl.text.begins_with("Lift ") and ui.hack_steps.text != "", "HACK: bus meters + tutorial steps")
	for i in Bot.plan(v.view, lamps):
		v.request("call", {"kind": "flip", "value": i + 1})
		adv(1.3)
	adv(0.1)
	ok(h.code_ok and v.snap["code_ok"] and ui.meter_lbl.text.begins_with("LIFT POWER ON"), "van calls the flips around the jumpers -> LIFT power on")
	adv(2.0)
	ok(h.side_open and h.sim.route_t == 0.0 and not h.lift_held, "agent opens the side door but can't crawl until the van holds the lift")
	# overshoot: hold the brake too long -> burns out, lift drops
	ui.hold_btn.button_down.emit()
	adv(4.5)
	ok(h.lift_p < 0.2 and h.groans >= 1 and "BRAKE OVERLOAD" in "\n".join(v.snap["log"]), "holding too long: brake burns out, lift drops")
	ui.hold_btn.button_up.emit()
	ok(not h.lift_hold, "HOLD button released")
	# Space = hold (keyboard)
	var sp := InputEventKey.new()
	sp.keycode = KEY_SPACE
	sp.pressed = true
	ui._unhandled_input(sp)
	ok(h.lift_hold, "Space holds the brake")
	sp = sp.duplicate()
	sp.pressed = false
	ui._unhandled_input(sp)
	# pulse it in the green until the agent has jammed the lift
	var t := 0.0
	var held_t := 0.0
	while not h.jammed and t < 90.0:
		var want: bool = h.lift_p < 0.55 or (v.holding and h.lift_p < 0.72)
		if want != v.holding:
			if want:
				ui.hold_btn.button_down.emit()
			else:
				ui.hold_btn.button_up.emit()
		h.tick(0.05)
		v.poll()
		t += 0.05
		if h.lift_held:
			held_t += 0.05
	ui.hold_btn.button_up.emit()
	adv(0.1)
	ok(h.jammed and v.st() == "DOOR_WALK" and held_t >= 15.0, "van keeps the lift held; the agent crawls, gets the crowbar and jams it (%.0f s held)" % held_t)

	# ---- DOOR: the van calls each dial's target; the scripted agent pulls the lever after 4 calls
	adv(4.0)
	ok(h.state == S.DOOR and v.st() == "DOOR" and ui.door_syms.size() == 4 and ui.plate_calls.size() == 40, "agent at the door; van sees 4 dial targets + 40 call buttons (whole pool)")
	var tg: Array = v.view["targets"][0]
	ui._door_zoom(1)
	ok(ui.door_pop.visible and ui.door_pop_plate.sym_id == tg[1], "van: clicking a target pops it up big")
	ui.door_pop.visible = false
	var d0: Array = h.door.agent_view["rounds"][0]["dials"][0]
	var miss: String = d0.filter(func(id): return id != tg[0])[0]   # a lookalike-style misread on dial 1
	t0 = v.time_left()
	for id in [miss, tg[1], tg[2], tg[3]]:
		ui.plate_calls[id].pressed.emit()
		adv(1.5)
	ok(v.snap["door_step"] == 0 and near(v.time_left(), t0 - 6.0 - 10.0), "one dial on the wrong symbol: lever buzzes, same round, -0:10")
	for r in 4:
		tg = v.view["targets"][r]
		ok(ui.door_syms[0].sym_id == tg[0], "van door cam shows round %d's targets" % (r + 1))
		for id in tg:
			ui.plate_calls[id].pressed.emit()
			adv(1.5)
	ok(v.snap["door_open"], "4 syncs called right: door opens")

	# ---- MOSAIC: agent describes a glyph, van names the hole
	adv(2.0)
	ok(v.st() == "MOSAIC" and ui.cell_btns.size() == 10 and ui.cells.size() == 12, "mosaic: van sees the finished picture + 10 keyed holes")
	var key: Dictionary = v.view["piece_key"]
	var by_name := {}
	for id in key:
		by_name[DoorData.SYMBOLS[id]["name"]] = id
	var first := true
	var n := 0
	while v.st() == "MOSAIC" and n < 20:
		n += 1
		var last := ""
		for line in h.radio:
			if "Piece " in line:
				last = line
		var gname := last.get_slice("Piece ", 1).get_slice(": ", 1).get_slice(".", 0)
		var slot: int = key[by_name[gname]]
		if first:
			first = false
			t0 = v.time_left()
			var other: int = key.values().filter(func(x): return x != slot)[0]
			ui.cell_btns[other].pressed.emit()
			adv(1.5)
			ok(near(v.time_left(), t0 - 1.5 - 5.0) and v.snap["rejects"] == 1, "wrong hole: piece spat out, -0:05")
		ui.cell_btns[slot].pressed.emit()
		adv(1.5)
	ok(v.snap["mosaic"].size() == 10 and v.st() in ["WHITEOUT", "COMPLETE"], "10 pieces placed by the van's calls -> white out")
	adv(6.0)
	ok(v.st() == "COMPLETE" and ui.end_lbl.visible and ui.end_lbl.text == "LAST WEEK", "COMPLETE: LAST WEEK on the van screen")

	# ---- ping + timeout
	boot.restart_van(seed_value + 1, false)
	await get_tree().process_frame
	h = boot.solo_game
	v = boot.van
	ui = boot.van_ui
	ui.ping_btn.pressed.emit()
	adv(0.1)
	ok(h.van_pings == Game.PING_MAX - 1 and "PING" in h.caption and ui.ping_btn.text.contains("(2 left)"), "van PING reaches the agent (limited)")
	h.agent_ping()
	adv(0.1)
	ok(ui.ping_lbl.text.contains("AGENT PING"), "agent PING flashes on the van screen")
	adv(301.0)
	ok(v.st() == "FAILED" and ui.end_lbl.text.begins_with("SIGNAL LOST"), "nobody shuts the vent: agent drowns / time runs out -> SIGNAL LOST")

## Draw the patch-in line from the VAN point through pts with real mouse events (sweeps off: deterministic path).
func trace(pts: Array) -> void:
	var tr: Control = ui.tracer
	tr.hazards_on = false
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = tr.A
	tr._gui_input(e)
	for p in pts:
		var mm := InputEventMouseMotion.new()
		mm.position = p
		tr._gui_input(mm)
	e = e.duplicate()
	e.pressed = false
	tr._gui_input(e)
	tr.hazards_on = true

## A van request the host must refuse: the brake while the agent is still at the vents.
## Drag round the crank wheel by rad (clockwise if > 0) with real mouse events.
func drag(rad: float) -> void:
	var w: Control = ui.crank_wheel
	var c: Vector2 = w.size / 2
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = c + Vector2(50, 0)
	w._gui_input(e)
	var a := 0.0
	while absf(a) < absf(rad):
		a += 0.3 * signf(rad)
		var mm := InputEventMouseMotion.new()
		mm.position = c + Vector2.from_angle(a) * 50
		w._gui_input(mm)
	e = e.duplicate()
	e.pressed = false
	w._gui_input(e)

func t0_check_digit_ignored() -> void:
	v.hold(true)
	adv(0.1)
	ok(h.lift_p == 0.0 and not h.lift_hold or h.lift_p == 0.0, "host ignores brake requests outside the lift beat")
	v.hold(false)
