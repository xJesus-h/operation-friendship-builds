extends Node
## Headless VAN auto-test: godot --headless --path . -- --van-test   -> "VAN TEST: ALL PASS"
const VanGame := preload("res://scripts/van_game.gd")
const DoorData := preload("res://scripts/door_data.gd")

var fails := 0
var passes := 0
var g: VanGame

func ok(c: bool, what: String) -> void:
	if c:
		passes += 1
		print("PASS  ", what)
	else:
		fails += 1
		print("FAIL  ", what)

func adv(sec: float) -> void:
	var t := 0.0
	while t < sec:
		g.tick(0.02)
		t += 0.02

func run(boot: Node) -> void:
	for seed_value in [11, 222, 3333]:
		await _one_run(boot, seed_value)
	print("VAN TEST: %d PASS / %d FAIL" % [passes, fails])
	print("VAN TEST: ALL PASS" if fails == 0 else "VAN TEST: FAILURES")
	get_tree().quit(0 if fails == 0 else 1)

func _one_run(boot: Node, seed_value: int) -> void:
	print("--- seed %d" % seed_value)
	# shared data: the van reads the SAME door deal + burst vent as the inside game
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var door := DoorData.new()
	door.deal(rng)
	var burst := 1 + seed_value % 9
	boot.restart_van(door, burst, seed_value)
	await get_tree().process_frame
	g = boot.van
	var ui = boot.van_ui
	ok(g.seq == door.partner_view["sequence"] and g.vent_correct == burst, "van uses the inside game's door sequence + burst vent")
	ok(ui.menu.size() == 6 and ui.cam_views.size() == 4, "UI: 6 menu screens, 4 CCTV feeds")
	ui.show_screen("POWER")
	ok(ui.pages["POWER"].visible and not ui.pages["VENTS"].visible, "menu switches screens")

	# VENTS
	var sig := g.vents.filter(func(v): return v["pressure"] == -1 and v["steam"] == 1)
	ok(sig.size() == 1 and sig[0]["n"] == burst, "exactly one vent shows falling pressure + rising steam = the burst vent")
	var same_fault := g.vents.filter(func(v): return v["fault"] == g.fault_code)
	ok(same_fault.size() == 2, "fault code alone narrows to two vents (needs the telemetry too)")
	ok(g.radio_lines[0].contains(g.fault_code), "fault code is on the RADIO")
	var t0 := g.time_left
	var wrong := (burst % 9) + 1
	ok(not g.shut_vent(wrong) and near(g.time_left, t0 - 5.0) and g.state == VanGame.S.VENTS, "wrong vent: -0:05, still on vents")
	t0 = g.time_left
	ok(g.shut_vent(burst) and near(g.time_left, t0 + 30.0) and g.state == VanGame.S.HACK_CODE, "right vent: +0:30, on to the lift hack")

	# HACK code: each digit from a different screen
	ok(ui.pages["CAMERAS"].get_child(1).get_child(2).get_child(2).text.contains(str(g.code[0])), "digit 1 on CAMERAS (lift lobby floor sign)")
	ok("\n".join(g.radio_lines).contains("FLOOR %d" % g.code[1]), "digit 2 on RADIO (sticky note)")
	ok(g.breakers.count(true) == g.code[2], "digit 3 = live breakers on POWER")
	g.press_digit(g.code[0])
	t0 = g.time_left
	g.press_digit((g.code[1] % 9) + 1)
	ok(g.entered.is_empty() and near(g.time_left, t0 - 5.0), "wrong digit resets the code, -0:05")
	for d in g.code:
		g.press_digit(d)
	ok(g.state == VanGame.S.HACK_HOLD, "right code -> HOLD the lift")

	# HOLD: idle stall, slip, 3 clean holds
	adv(8.1)
	ok(g.groans == 1, "8 s without holding: the lift groans")
	await _clean_hold()
	ok(g.holds_done == 1, "clean hold 1/3")
	_wait_out_of_green()
	g.hold_down()
	adv(0.1)
	g.hold_up()
	ok(g.holds_done == 1, "too-short hold does not count")
	await _clean_hold()
	await _clean_hold()
	ok(g.state == VanGame.S.DOOR_ORDER, "3 clean holds -> door")

	# DOOR order: deducible, 5th by elimination
	var clues := "\n".join(g.radio_lines + g.stills)
	var told := 0
	for i in [0, 1, 2, 3, 5]:
		if clues.contains(g.sym_name(g.seq[i])):
			told += 1
	ok(told == 5 and g.candidates.size() == 6, "positions 1-4 + 6 told by RADIO + stills; the 5th is the one left over")
	var bad: String = g.candidates.filter(func(c): return c != g.seq[0])[0]
	t0 = g.time_left
	ok(not g.place_symbol(bad) and g.placed[0] == "" and near(g.time_left, t0 - 10.0), "wrong symbol: -0:10, slot stays empty")
	for id in g.seq:
		g.place_symbol(id)
	ok(g.state == VanGame.S.DOOR_MOSAIC and g.placed == g.seq, "order rebuilt -> mosaic")

	# MOSAIC: confirm the good ones, refuse the misread
	var wrong_calls := 0
	while g.state == VanGame.S.DOOR_MOSAIC:
		var r: Dictionary = g.readbacks[g.rb]
		if g.rb == g.misread and r["slot"] != r["true_slot"]:
			t0 = g.time_left
			g.answer(true)
			wrong_calls += 1
			ok(near(g.time_left, t0 - 5.0) and g.rb == g.misread, "confirming the misread piece: -0:05")
			g.answer(false)
			ok(g.readbacks[g.misread]["slot"] == r["true_slot"], "refusing it: the agent moves it to the right slot")
		g.answer(true)
	ok(wrong_calls == 1 and g.state == VanGame.S.COMPLETE and g.confirmed == 6, "6 confirmed -> COMPLETE (LAST WEEK)")
	ui.refresh()
	ok(ui.end_lbl.visible and ui.end_lbl.text == "LAST WEEK", "white-out LAST WEEK on the van screen")

	# timeout
	boot.restart_van(null, 0, seed_value + 1)
	await get_tree().process_frame
	g = boot.van
	adv(301.0)
	ok(g.state == VanGame.S.FAILED and g.time_left == 0.0, "clock runs out -> signal lost")

func near(a: float, b: float) -> bool:
	return absf(a - b) < 0.05

func _wait_out_of_green() -> void:
	var n := 0
	while g.in_green() and n < 2000:
		g.tick(0.01)
		n += 1

## Wait for the marker to just enter the green, hold 0.55 s, release.
func _clean_hold() -> void:
	_wait_out_of_green()
	var n := 0
	while not g.in_green() and n < 5000:
		g.tick(0.005)
		n += 1
	g.hold_down()
	var t := 0.0
	while t < 0.55:
		g.tick(0.01)
		t += 0.01
	g.hold_up()
	await get_tree().process_frame
