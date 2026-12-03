extends Node
## Headless VAN auto-test (V6): godot --headless --path . -- --van-test   -> "VAN TEST: ALL PASS"
## Solo VAN mode: a hidden local host game + the scripted agent (sim_agent.gd); the test plays the van
## through the van UI / van model, using ONLY what the van can see (partner_view, snapshot, radio text).
const Game := preload("res://scripts/game.gd")
const DoorData := preload("res://scripts/door_data.gd")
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
	ok(ui.vent_rows.size() == 12 and ui.vent_calls.size() == 12, "VENTS: 12 telemetry lines, listed by serial")
	var serials: Array = h.door.agent_view["vents"]["serials"]
	var all_read := true
	for sr in serials:
		if not (sr in radio()):
			all_read = false
	ok(all_read, "agent reads his 9 serials out on the radio")
	t0_check_digit_ignored()
	var cands: Array = DoorData.burst_serials(v.view)
	var mine: Array = cands.filter(func(c): return c in radio())
	ok(cands.size() == 2 and mine.size() == 1, "van: 2 burst signatures, only one matches a serial the agent read")
	var twin: String = cands[0] if cands[1] == mine[0] else cands[1]
	var t0: float = v.time_left()
	ui.vent_calls[twin].pressed.emit()
	adv(1.5)
	ok(h.state == S.VENTS and near(v.time_left(), t0 - 1.5) and ("no %s" % twin) in radio(), "calling the other room's line: agent finds no such vent, no penalty")
	var healthy: String = serials[0] if serials[0] != mine[0] else serials[1]
	t0 = v.time_left()
	ui.vent_calls[healthy].pressed.emit()
	adv(1.5)
	ok(h.wrong_vents == 1 and near(v.time_left(), t0 - 1.5 - 5.0) and v.snap["wrong_vents"] == 1, "calling a healthy line: agent shuts it, -0:05 on the shared clock")
	t0 = v.time_left()
	ui.vent_calls[mine[0]].pressed.emit()
	adv(1.5)
	ok(h.vent_shut and v.st() == "ELEVATOR" and near(v.time_left(), t0 - 1.5 + 30.0), "right line: agent shuts his vent, +0:30, lift beat")

	# ---- HACK: the code needs the agent's floor sign + breakers and the van's sticky note
	var rt := radio()
	var floor_n := int(rt.get_slice("SUBLEVEL ", 1).get_slice(".", 0))
	var re := RegEx.new()
	re.compile("(\\d+)([LPF]) (ON|off)")
	var brk: Array = []
	for m in re.search_all(rt.get_slice("Breaker panel:", 1)):
		brk.append({"num": int(m.get_string(1)), "tag": m.get_string(2), "on": m.get_string(3) == "ON"})
	ok(floor_n == h.door.agent_view["lift"]["floor"] and brk.size() == 12, "agent reads the floor sign + 12 breakers on the radio")
	ok(ui.note_lbl.text.begins_with(DoorData.note_text(v.view)), "HACK: the sticky note (digit order, the van's digit, which breakers count)")
	var code: Array = DoorData.code_from(v.view, floor_n, brk)
	ok(code == h.door.code(), "van works out the code from both halves")
	t0 = v.time_left()
	v.digit(code[0])
	v.digit(code[1])
	v.digit((code[2] % 9) + 1)
	adv(0.05)
	ok(not h.code_ok and v.snap["code_in"].is_empty() and near(v.time_left(), t0 - 5.05), "wrong code: host rejects, keypad resets, -0:05")
	for dg in code:
		var ev := InputEventKey.new()
		ev.keycode = KEY_0 + dg
		ev.pressed = true
		ui.show_screen("HACK")
		ui._unhandled_input(ev)
	adv(0.05)
	ok(h.code_ok and v.snap["code_ok"] and ui.code_lbl.text == "ACCEPTED", "right code (keypad keys) -> accepted")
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

## A van request the host must refuse: keypad digits while the agent is still at the vents.
func t0_check_digit_ignored() -> void:
	v.digit(1)
	v.hold(true)
	adv(0.1)
	ok(h.code_in.is_empty() and h.lift_p == 0.0, "host ignores keypad / brake requests outside the lift beat")
	v.hold(false)
