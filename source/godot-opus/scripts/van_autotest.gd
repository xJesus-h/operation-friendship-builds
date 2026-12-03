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
	Game.practiced = {"trip": true}     # full penalties: practice is tested in autotest
	boot.restart_van(seed_value, false)
	await get_tree().process_frame
	h = boot.solo_game
	v = boot.van
	ui = boot.van_ui
	ok(v.solo and v.view == h.door.partner_view and v.host == h, "solo VAN: the van model holds the host's partner_view")
	ok(not v.view.has("plates") and not v.view.has("tray") and not v.view.has("holes") and not v.view["vents"].has("leak")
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
	t0_check_digit_ignored()
	# first run: practice line before the clock (the van is human; the scripted agent needs no practice)
	ok(v.snap["drill"] == "vents" and ui.pipe_map.practice and ui.pipe_map.paths.size() == 1 and ui.handle_btns.size() == 6
		and ui.vent_steps.text.begins_with("○ Practice") and "Practice line" in radio(), "practice map (TEST pipe, 2 handles) + step card before the clock")
	var mm := InputEventMouseMotion.new()
	mm.position = ui.pipe_map.paths[0][2][2]
	ui.pipe_map._gui_input(mm)
	ok(ui.pipe_map.hover == 0, "hovering a pipe lights it up")
	var tp: float = v.time_left()
	var pr: Dictionary = v.view["vents"]["practice"]
	ui.handle_btns[pr["handles"][0] if pr["handles"][0] != pr["to"] else pr["handles"][1]].pressed.emit()
	adv(2.5)
	ok(not h.handle_ok and h.wrong_handles == 0 and near(v.time_left(), tp) and h.drill == "vents", "practice: wrong handle is free, clock still stopped")
	ui.handle_btns[pr["to"]].pressed.emit()
	adv(2.5)
	ok(h.handle_ok and v.snap["handle_ok"] and ui.pumps.live and ui.pumps.only_first and near(v.time_left(), tp), "practice: TEST handle turned, only pump 1 live")
	slide(1, 0.0)
	ok(ui.pumps.val[1] == 0.5, "practice: pumps 2 and 3 don't move")
	var took_p := balance()
	ok(h.drill == "" and Game.practiced.has("drill_vents") and not h.handle_ok and v.time_left() < tp and v.time_left() > tp - 1.6,
		"pump 1 balanced by his calls: practice done, clock runs (%.0f s)" % took_p)
	var leak: int = h.vent_correct
	adv(1.5)
	ok(("Vent %d is pouring" % leak) in radio() and not ui.pipe_map.practice and ui.pipe_map.paths.size() == 9, "agent radios the pouring vent; the real map (9 pipes)")
	ok(ui.vent_steps.text.ends_with("(step 1 of 3)"), "van step card: 3 steps")
	# the van follows that vent's pipe: where its drawn line ends is the handle (map only)
	var end: Vector2 = ui.pipe_map.paths[leak - 1][2][-1]
	var traced := -1
	for hh in 6:
		if absf(end.x - ui.pipe_map.hx(hh)) <= 12.5:
			traced = hh
	ok(traced == v.view["vents"]["to"][leak - 1], "vent %d's drawn pipe ends at its handle (%s)" % [leak, DoorData.handle_name(traced)])
	var tw: float = v.time_left()
	ui.handle_btns[(traced + 1) % 6].pressed.emit()
	adv(2.5)
	ok(h.wrong_handles == 1 and near(v.time_left(), tw - 2.5 - 5.0) and v.snap["wrong_handles"] == 1 and "WRONG HANDLE" in "\n".join(v.snap["log"]),
		"wrong handle: another vent bursts, -0:05, van sees it")
	adv(1.0)
	ui.handle_btns[traced].pressed.emit()
	adv(2.5)
	ok(h.handle_ok and v.snap["handle_ok"] and ui.pumps.live and not ui.pumps.only_first and "Needles: 1" in radio(), "right handle: flow cut, 3 pumps live, agent radios his gauges")
	ok(not v.snap.has("needle") and not v.snap.has("pump") and not v.snap.has("leak"), "the van's snapshot never carries needles or the pouring vent")
	var t0: float = v.time_left()
	var took := balance()
	ok(h.vent_shut and v.st() == "ELEVATOR" and v.time_left() > t0 - took + 29.0 and h.wrong_handles == 1,
		"van slides the pumps by his high / low calls: sealed, +0:30, lift beat (%.0f s)" % took)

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

## Set pump slider i with a real mouse click on its track.
func slide(i: int, val: float) -> void:
	var p: Control = ui.pumps
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = Vector2(p.px(i), lerpf(p.BOT, p.TOP, val))
	p._gui_input(e)
	e = e.duplicate()
	e.pressed = false
	p._gui_input(e)

## His latest needle call on the radio ("Needles: 1 HIGH, 2 low, 3 green") -> ["high", "low", "green"].
func gauge_call() -> Array:
	var line := ""
	for l in h.radio:
		if "Needles: " in l:
			line = l
	var out: Array = []
	for part in line.get_slice("Needles: ", 1).trim_suffix("\"").split(", ", false):
		out.append(part.get_slice(" ", 1).to_lower())
	return out

## Play the pumps by ear, like a van player: nudge each needle he calls high / low, wait for his next call,
## halve the nudge when a needle flips past the green, and turn round at the end stops (pumps can run backwards).
func balance(max_t := 150.0) -> float:
	var step := [0.1, 0.1, 0.1]
	var dir := [1.0, 1.0, 1.0]
	var last := ["", "", ""]
	var t := 0.0
	var practice: bool = h.drill != ""
	while h.state == S.VENTS and h.handle_ok and (h.drill != "") == practice and t < max_t:
		var words := gauge_call()
		for i in words.size():
			var w: String = words[i]
			if w == "green":
				continue
			if last[i] in ["low", "high"] and last[i] != w:
				step[i] = maxf(0.02, step[i] * 0.5)
			last[i] = w
			var nv: float = ui.pumps.val[i] + dir[i] * (1.0 if w == "low" else -1.0) * step[i]
			if nv < 0.0 or nv > 1.0:
				dir[i] = -dir[i]
			slide(i, clampf(nv, 0.0, 1.0))
		adv(1.5)
		t += 1.5
	return t

func t0_check_digit_ignored() -> void:
	v.hold(true)
	adv(0.1)
	ok(h.lift_p == 0.0 and not h.lift_hold or h.lift_p == 0.0, "host ignores brake requests outside the lift beat")
	v.hold(false)
