extends Node3D
## Operation Friendship — Mission 1 "Wake Up": state machine + rules.
## INTRO -> PIPE -> VENTS -> ELEVATOR -> DOOR_WALK -> DOOR (ring lock) -> MOSAIC
##       -> WHITEOUT ("LAST WEEK") -> COMPLETE.   Timer 0:00 anywhere in play -> FAILED.
## All game time goes through tick(delta) so the headless auto-test can drive it.
## Controls: WASD, mouse look, E / hold E, C or Ctrl (hold) crouch, Space jump
## (Space skips the cold open in INTRO only), P ping the van, R restart.
## Vents: the agent says which numbered vent pours; the van follows that vent's pipe on its map to one of 6 wall
## handles; the agent holds E on it. That cuts the flow but spikes the line: the van drags 3 pump sliders while the
## agent calls the 3 gauge needles (host-side) until all sit in the green for SEAL_T. Lift panel: the agent flips
## breakers 1-8, the van has the wiring (buses + jumpers) and only sees meters. Both beats show a live step card (steps()).
## V6 co-op: this node is the HOST and the only judge. The van (network client, the solo bot, or a test)
## only sends requests through van_request(); the van only ever receives door.partner_view + snapshot().
## One shared clock (time_left): penalties from either side hit it.

const World := preload("res://scripts/world.gd")
const Hud := preload("res://scripts/hud.gd")
const Hands := preload("res://scripts/hands.gd")
const DoorData := preload("res://scripts/door_data.gd")
const Bot := preload("res://scripts/partner_bot.gd")

enum S { INTRO, PIPE, VENTS, ELEVATOR, DOOR_WALK, DOOR, MOSAIC, WHITEOUT, COMPLETE, FAILED, CUTSCENE }

const TIME_START := 300.0
const Cutscene := preload("res://scripts/cutscene.gd")
const CUT_LEN := 10.0       # real-time intro length (cutscene.gd); handover at the end or on skip
const CUT_PITCH := -0.32    # camera looks down at the pipe and hands, like the video's last frame
const STAGE_BONUS := 30.0
const VENT_PENALTY := 5.0
const DOOR_PENALTY := 10.0
const MOSAIC_PENALTY := 5.0
const CODE_PENALTY := 5.0
# V6 lift brake (van side): holding raises the pressure, letting go lowers it; the lift is HELD only while
# the pressure is inside the green band; over the top the brake burns out and drops to zero.
const LIFT_UP := 0.25
const LIFT_DOWN := 0.12
const LIFT_LO := 0.4
const LIFT_HI := 0.85
const PING_MAX := 3
const HANDLE_HOLD := 1.5      # hold E this long to turn a wall handle
const SEAL_T := 2.0           # all live needles in the green this long = sealed
const PIPE_HOLD := 3.0
const JAM_HOLD := 2.0
const INTRO_T := 5.0
const SPEED := 3.5
const EYE := 1.6
const EYE_PINNED := 0.8
# V3 crowbar route
const EYE_CROUCH := 0.85
const CROUCH_SPEED := 1.6
const SHIMMY_SPEED := 0.9
const JUMP_V := 4.2
const GRAVITY := 12.0
const JUMP_CLEAR := 0.35     # feet must be this high over the fallen pipe
const STUMBLE_PENALTY := 3.0
const STALL_T := 8.0        # dawdling this long in the elevator beat = one groan lower
# Beat 1 water: rises from the burst main until the right vent is shut.
const WATER_START := 0.3
const WATER_RISE := 0.015      # m/s while the main is open
const WATER_SURGE := 0.12      # a wrong handle bursts another vent: this much more water
const WATER_SPIKED := 0.4      # flow cut, line not sealed yet: the water still creeps up at this fraction
const WATER_SAFE := 0.08       # level once the vent is shut
const MOUTH_PINNED := 0.62     # water at this level while pinned = under water
const MOUTH_STANDING := 1.4    # ...and standing
const BREATH_T := 6.0          # seconds of breath once under

var test_mode := false
var coop := false            # a real van player (network / test): the solo bot stays silent and idle
var seed_value := -1         # >= 0: deterministic deal (tests)
var sim: RefCounted = null   # solo VAN mode: the scripted agent (sim_agent.gd)
var code_ok := false         # lift panel solved: LIFT bus all on, PUMP bus all off (side door unlocks)
var flips := 0               # breakers flipped by the agent
var trips := 0               # master trips (panel reset)
var lamps0: Array = []       # the dealt lamp states (a trip resets to these)
# vents (host state; needles never leave the host)
var handle_ok := false       # the right handle is turned: flow cut, line spiked, pumps live
var pump := [0.5, 0.5, 0.5]  # the van's slider values (requests)
var needle := [0.0, 0.0, 0.0]   # gauge needles 0..1 (agent screen only)
var needle_off := [0.0, 0.0, 0.0]
var seal_t := 0.0
var drill := ""              # "vents" / "breaker" while a first-run practice holds the clock
static var practiced := {}   # first trip per app run is free; drills done (tutorial)
var lift_p := 0.0            # lift brake pressure 0..1
var lift_hold := false       # the van is pressing HOLD
var lift_held := false
var route_block_t := 0.0
var van_pings := PING_MAX
var agent_pings := PING_MAX
var agent_ping_n := 0
var van_ping_n := 0
var van_log: Array = []      # what the van's systems report (sent in the snapshot)
var radio: Array = []        # placeholder agent radio text (solo VAN mode only)
var mosaic_slots: Array = []
var state: int = S.INTRO
var state_t := 0.0
var time_left := TIME_START

var world: Node3D
var hud: CanvasLayer
var hands: Node3D
var player: Node3D
var cam: Camera3D
var legs: Node3D     # first-person legs (knee pads, boots) — seen while pinned under the pipe
var door: RefCounted
var bot: RefCounted

var in_e := false
var in_move := Vector2.ZERO
var in_crouch := false
var hold_t := 0.0
var vis_t := 0.0
var objective := ""
var caption := ""
var caption_t := 0.0
var dialog_hold := 0.0
var lines_log: Array = []
var cut: RefCounted          # real-time intro director (same room, same models)

var pipe_lifted := false
var vent_shut := false
var wrong_handles := 0         # wrong handles turned
var vent_correct := 1          # the burst vent (1-9), new every run; water pours from it
var vent_called := false
var puff := 0.0
var side_open := false
var has_crowbar := false
var jammed := false
var hack_progress := 0.0
var stall_t := 0.0
var groans := 0
var bang_t := -1.0
var bang_done := false
var door_line_said := false
var door_step := 0          # syncs done on the ring lock (0..4)
var dial_pos: Array = []    # wedge under each dial's pointer (agent side, host state)
var wrong_plates := 0
var door_open := false
var door_open_t := 0.0
var mosaic_placed := 0
var mosaic_rejects := 0
var crouching := false
var shimmy := false
var vy := 0.0
var stumbles := 0
var route_crawled := false
var route_jumped := false
var route_shimmied := false
var route_said := {}
var water_level := WATER_START
var breath := 1.0
var e_spent := false           # E is still held from the last hold action (pipe / handle): let go first
var water_warned := false

func _ready() -> void:
	world = World.new()
	add_child(world)
	world.build()
	player = Node3D.new()
	player.position = World.POS_START
	player.rotation.y = -PI / 2
	add_child(player)
	cam = Camera3D.new()
	cam.position.y = 0.22
	cam.near = 0.05
	cam.fov = 75
	player.add_child(cam)
	cam.make_current()
	legs = world.prop("legs_kit", Vector3(0.0, 0.2, -0.05), PI / 2, player)
	hands = Hands.new()
	cut = Cutscene.new(self)
	cam.add_child(hands)
	hands.build(world)
	var rng := RandomNumberGenerator.new()
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	door = DoorData.new()
	door.deal(rng)
	bot = Bot.new(door.partner_view)
	vent_correct = door.burst_vent()                       # host-side only (rules, tests)
	var av: Dictionary = door.agent_view                   # the agent's physical clues go into the room
	world.valve_bank(DoorData.HANDLES)
	dial_pos = av["rounds"][0]["start"].duplicate()
	world.dial_glyphs(av["rounds"][0]["dials"])
	world.vent_steam(av["vents"]["leak"])
	world.floor_sign(av["lift"]["floor"])
	world.breaker_panel(av["lift"]["lamps"])
	lamps0 = av["lift"]["lamps"].duplicate()
	hud = Hud.new()
	add_child(hud)
	hud.build()
	hud.door_panel.setup(door.agent_view)   # agent side only ever gets agent_view
	hud.door_panel.dial_turned.connect(turn_dial)
	hud.door_panel.sync_pulled.connect(pull_sync)
	hud.door_panel.mosaic_place.connect(place_mosaic)
	hud.door_panel.mosaic_ask.connect(ask_piece)
	if coop:
		hud.tag_lbl.text = "VAN — use your voice chat   (P = ping)"
	say(Bot.WAKE)
	set_caption("[ALARM]  (Space — skip)", INTRO_T)
	_mouse(true)
	_update_hud()

# ---------------------------------------------------------------- input
func _mouse(capture: bool) -> void:
	if DisplayServer.get_name() == "headless" or test_mode:
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if capture else Input.MOUSE_MODE_VISIBLE

func _overlay() -> bool:
	return state == S.DOOR or state == S.MOSAIC

func _unhandled_input(ev: InputEvent) -> void:
	if state == S.CUTSCENE:
		if (ev is InputEventKey or ev is InputEventMouseButton or ev is InputEventJoypadButton) and ev.pressed:
			end_cutscene()      # any key skips
			get_viewport().set_input_as_handled()
		return
	if ev is InputEventKey and ev.pressed and not ev.echo:
		match ev.keycode:
			KEY_R:
				if state == S.FAILED or state == S.COMPLETE:
					get_parent().call_deferred("restart")
			KEY_E:
				press_interact()
			KEY_SPACE:
				if state == S.INTRO:
					skip_intro()
				else:
					jump()
			KEY_ENTER:
				skip_intro()
			KEY_P:
				agent_ping()
			KEY_0:
				flip_breaker(0)
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9:
				if state == S.ELEVATOR:
					flip_breaker(int(ev.keycode) - KEY_1 + 1)
				else:
					read_vent(int(ev.keycode) - KEY_1 + 1)
			KEY_TAB:
				if state == S.DOOR:
					hud.door_panel.visible = not hud.door_panel.visible   # close-up off = work the 3D lock by hand
			KEY_ESCAPE:
				_mouse(false)
	elif ev is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		player.rotation.y -= ev.relative.x * 0.0025
		cam.rotation.x = clamp(cam.rotation.x - ev.relative.y * 0.0025, -1.3, 1.3)
	elif ev is InputEventMouseButton and ev.pressed and state == S.DOOR:
		click_lock(ev.button_index, ev.position)
	elif ev is InputEventMouseButton and ev.pressed and not _overlay():
		_mouse(true)

func _process(delta: float) -> void:
	if test_mode:
		return
	in_e = Input.is_physical_key_pressed(KEY_E)
	in_crouch = Input.is_physical_key_pressed(KEY_C) or Input.is_physical_key_pressed(KEY_CTRL)
	in_move = Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	tick(delta)
	_sound(delta)

# ---------------------------------------------------------------- helpers
func say(text: String, hold := 0.0) -> void:
	if coop:
		return            # two-player: the van is a human on voice chat, no scripted lines
	if lines_log.is_empty() or lines_log[-1] != text:
		lines_log.append(text)
	hud.dialog_lbl.text = text
	dialog_hold = hold

func set_caption(text: String, t := 3.0) -> void:
	caption = text
	caption_t = t
	if not test_mode:
		Audio.cue(text)      # bracketed captions are sound cues: play the matching sound

func near(p: Vector3, dist: float) -> bool:
	return Vector2(player.position.x - p.x, player.position.z - p.z).length() <= dist

func time_text() -> String:
	var s := int(ceil(max(0.0, time_left)))
	@warning_ignore("integer_division")
	return "%d:%02d" % [s / 60, s % 60]

func _set_state(s: int) -> void:
	state = s
	state_t = 0.0
	hold_t = 0.0

## What the agent can do right now. hold > 0 = hold E that many seconds.
func prompt() -> Dictionary:
	match state:
		S.PIPE:
			return {"id": "pipe", "text": "Hold E — Lift the pipe", "hold": PIPE_HOLD}
		S.VENTS:
			var h := handle_under()
			if h >= 0 and not handle_ok:
				return {"id": "handle", "text": "Hold E — turn the %s handle" % DoorData.handle_name(h), "hold": HANDLE_HOLD}
			if handle_ok:
				return {"id": "", "text": "Call each needle to the van: high / low / green" if coop else "Watch the needles — the van is dragging the pumps", "hold": 0.0}
			if drill != "":
				return {"id": "", "text": "Practice: turn the handle the van names (right-hand wall)", "hold": 0.0}
			return {"id": "", "text": "Tell the van which vent pours, turn the handle it names" if coop else "Press the pouring vent's number (1–9) to call it to the van", "hold": 0.0}
		S.ELEVATOR:
			if not side_open and near(World.POS_SIDE_DOOR, 2.2):
				if not code_ok:
					return {"id": "", "text": "Side door locked — get LIFT power on at the breaker panel", "hold": 0.0}
				return {"id": "side", "text": "E — Open side door", "hold": 0.0}
			if not code_ok and near(World.POS_BREAKERS, 1.6):
				if drill == "breaker":
					return {"id": "", "text": "0 — flip the TEST breaker (practice, clock stopped)", "hold": 0.0}
				return {"id": "", "text": "1–8 — flip a breaker  ·  call the lamps to the van", "hold": 0.0}
			if side_open and not has_crowbar and route_shimmied and near(World.POS_CROWBAR, 2.0):
				return {"id": "crowbar", "text": "E — Take crowbar", "hold": 0.0}
			if side_open and ((in_duct() and not in_crouch) or (not crouching and near(World.POS_DUCT_IN, 1.3))):
				return {"id": "", "text": "Crouch — hold C", "hold": 0.0}
			if side_open and not shimmy and in_rect(World.JUMP_ROOM) and player.position.x < World.PIPE_BAND[0] and player.position.x > 18.4:
				return {"id": "", "text": "Space — jump the pipe", "hold": 0.0}
			if side_open and not shimmy and player.position.x > World.PIPE_BAND[1] and near(World.POS_GAP_IN, 0.8):
				return {"id": "shimmy", "text": "E — Back to the wall, shimmy through (A / D)", "hold": 0.0}
			if shimmy:
				return {"id": "", "text": "A / D — shimmy", "hold": 0.0}
			if has_crowbar and near(World.POS_PANEL, 2.2):
				if not lift_held:
					return {"id": "", "text": "The lift is slipping — the van has to hold it before you can jam it", "hold": 0.0}
				return {"id": "jam", "text": "Hold E — Jam the elevator machinery", "hold": JAM_HOLD}
		S.DOOR_WALK:
			if near(World.POS_DOOR, 2.6):
				return {"id": "touch", "text": "E — Touch the door", "hold": 0.0}
	return {}

# ---------------------------------------------------------------- actions
## Mission 1 real-time intro (V5): played in the actual room with the actual models. The timer is
## frozen until it ends or is skipped; then control goes straight into PIPE from the same camera spot.
func start_cutscene(_unused := true) -> void:
	_set_state(S.CUTSCENE)
	hud.fade.color.a = 0.0
	cam.position.y = EYE_PINNED
	cam.rotation.x = CUT_PITCH
	objective = ""
	set_caption("", 0)
	say("")
	lines_log.clear()
	hands.visible = false
	cut.start()

func end_cutscene() -> void:
	if state != S.CUTSCENE:
		return
	cut.finish()
	hands.visible = true
	_enter_pipe()                 # timer starts now, not during the intro
	cam.rotation.x = CUT_PITCH
	say(Bot.WAKE, 4.0)
	_mouse(true)

func skip_intro() -> void:
	if state == S.INTRO:
		_enter_pipe()

func _enter_pipe() -> void:
	_set_state(S.PIPE)
	hud.fade.color.a = 0.0
	cam.position.y = EYE_PINNED
	objective = "GET OUT FROM UNDER THE PIPE"
	set_caption("", 0)

func press_interact() -> void:
	if state == S.INTRO:
		skip_intro()
		return
	var pr := prompt()
	if not pr.is_empty() and pr["hold"] == 0.0 and pr["id"] != "":
		_do(pr["id"])

func _do(id: String) -> void:
	hands.pulse()
	stall_t = 0.0
	match id:
		"pipe":
			pipe_lifted = true
			e_spent = true
			_set_state(S.VENTS)
			objective = "FIND THE POURING VENT — THE VAN TRACES IT TO A HANDLE"
			_start_drill("vents")
			say(Bot.PIPE, 4.0)
			water_warned = false
		"handle":
			turn_handle(handle_under())
		"side":
			side_open = true
			set_caption("[SIDE DOOR OPENS]")
			log_van("SIDE DOOR OPEN — agent heading into the machinery room. Hold the lift.")
		"shimmy":
			shimmy = true
			player.position = Vector3(World.POS_GAP_IN.x, 0, World.POS_GAP_IN.z)
			player.rotation.y = 0.0     # face the back wall: D = right = deeper in
			cam.rotation.x = 0.0
		"crowbar":
			has_crowbar = true
			say(Bot.CROWBAR, 3.0)
			world.crowbar.visible = false
			hands.crowbar.visible = true
			objective = "JAM THE ELEVATOR MACHINERY PANEL"
		"jam":
			jammed = true
			lift_hold = false
			lift_held = false
			hack_progress = 3.0
			log_van("LIFT JAMMED — brake released. Agent heading for the door.")
			hands.crowbar.visible = false
			world.jammed_bar.visible = true
			time_left += STAGE_BONUS
			set_caption("[CLUNK]")
			bang_t = 1.5
			_set_state(S.DOOR_WALK)
			objective = "GET TO THE DOOR"
		"touch":
			_set_state(S.DOOR)
			objective = "SET THE 4 DIALS TO THE VAN'S SYMBOLS, PULL THE LEVER (4 SYNCS)"
			hud.door_panel.show_dials(door_step, dial_pos)
			_mouse(false)

func jump() -> void:
	if not pipe_lifted or _overlay() or state >= S.WHITEOUT or state == S.FAILED:
		return
	if player.position.y > 0.0 or crouching or shimmy or in_duct():
		return
	vy = JUMP_V

func in_rect(r: Array) -> bool:
	var p := player.position
	return p.x >= r[0] and p.x <= r[1] and p.z >= r[2] and p.z <= r[3]

func in_duct() -> bool:
	return side_open and in_rect(World.DUCT) and player.position.x > 15.7

## Can the agent step to np? Rooms come from world.walkable; the fallen pipe is a ledge:
## grounded = blocked, airborne but too low = stumble (−3 s, back to the run-up).
func _can_step(np: Vector3) -> bool:
	if not world.walkable(np, side_open, crouching, shimmy, has_crowbar):
		return false
	# V6: past the duct mouth the route only moves while the van holds the lift (mid-jump excepted)
	if state == S.ELEVATOR and not lift_held and np.x >= World.POS_DUCT_IN.x and np.z < -2.3 and player.position.y <= 0.0:
		if route_block_t <= 0.0:
			route_block_t = 3.0
			set_caption("[THE LIFT GROANS — THE MACHINERY LURCHES, YOU FREEZE]  (the van must hold it)", 3.0)
		return false
	var jr: Array = World.JUMP_ROOM
	if side_open and np.x >= World.PIPE_BAND[0] and np.x <= World.PIPE_BAND[1] and np.z >= jr[2] and np.z <= jr[3]:
		if player.position.y <= 0.0:
			return false
		if player.position.y < JUMP_CLEAR:
			_stumble()
			return false
	return true

## Route progress, shimmy exit, partner talk-through, hatch.
func _tick_route() -> void:
	if not side_open or state != S.ELEVATOR:
		return
	var x := player.position.x
	if not route_crawled and in_duct() and x > World.JUMP_ROOM[0]:
		route_crawled = true
		stall_t = 0.0
	if route_crawled and not route_jumped and in_rect(World.JUMP_ROOM) and x > World.PIPE_BAND[1]:
		route_jumped = true
		stall_t = 0.0
	if shimmy:
		if x >= World.GAP[1] - 0.05:
			shimmy = false
			route_shimmied = true
			stall_t = 0.0
			player.position.x = World.ALCOVE[0] + 0.15
		elif x <= World.GAP[0] + 0.05:
			shimmy = false
	if player.position.z < -2.3 and x > 12.3 and not has_crowbar:
		_route_line("crawl", not route_crawled, Bot.CRAWL)
		_route_line("jump", route_crawled and not route_jumped and x > 18.45, Bot.JUMP)
		if route_said.has("jump") and not route_said.has("jump_cap"):
			route_said["jump_cap"] = true
			set_caption("[A FALLEN PIPE BLOCKS THE WAY — LOOK DOWN]", 3.0)
		_route_line("shimmy", route_jumped and not route_shimmied, Bot.SHIMMY)

func _route_line(id: String, cond: bool, line: String) -> void:
	if cond and not route_said.has(id):
		route_said[id] = true
		say(line, 3.0)

func _stumble() -> void:
	stumbles += 1
	time_left -= STUMBLE_PENALTY
	player.position = Vector3(18.9, 0, -3.5)
	vy = 0.0
	hands.pulse()
	set_caption("[YOU CLIP THE PIPE AND STUMBLE]  −0:03", 3.0)
	say(Bot.JUMP_FAIL, 3.0)

## Solo agent only: the key stands in for the agent's voice calling out the pouring vent's number.
func read_vent(n: int) -> void:
	if state != S.VENTS or coop or sim or handle_ok:
		return
	bot.hear("vent", n)
	set_caption("[YOU CALL OUT: VENT %d IS POURING]" % n)

## Up close to the valve bank during the vents (hands lowered, step card hidden so nothing covers it).
func _at_bank() -> bool:
	return state == S.VENTS and player.position.z > World.BANK_Z - 2.2

## The wall handle (0-5) the agent stands at, -1 = none.
func handle_under() -> int:
	if state != S.VENTS or player.position.z < World.BANK_Z - 1.6:
		return -1
	for i in World.HANDLE_XS.size():
		if absf(player.position.x - World.HANDLE_XS[i]) < 0.25:
			return i
	return -1

func _practice(key: String) -> bool:
	if practiced.has(key):
		return false
	practiced[key] = true
	set_caption("[PRACTICE — no penalty this time]", 3.0)
	return true

## First run only: a practice line (van traces it, agent turns it, one pump) / TEST breaker (agent) before the clock starts. Only where a human
## plays that part: the van is human in co-op and solo VAN; the agent is human unless the sim plays him.
func _start_drill(k: String) -> void:
	if (coop if k == "vents" else sim == null) and not practiced.has("drill_" + k):
		drill = k
		set_caption("[PRACTICE — CLOCK STOPPED: %s]" % ("van traces the TEST line, agent turns its handle" if k == "vents" else "agent flips the TEST breaker (0)"), 5.0)

func _end_drill() -> void:
	practiced["drill_" + drill] = true
	drill = ""
	set_caption("[PRACTICE DONE — CLOCK RUNNING]", 3.0)
	if not test_mode:
		Audio.play("clunk", -3.0)

## Agent turned handle h (hold E). Host rule: the pouring vent's pipe runs to it (practice: the TEST pipe's).
func turn_handle(h: int) -> void:
	if state != S.VENTS or handle_ok or h < 0 or h >= DoorData.HANDLES.size():
		return
	e_spent = true                 # let go of E before the next handle
	hands.pulse()
	if not test_mode:
		Audio.play("clunk", -3.0)
	var nm := DoorData.handle_name(h).to_upper()
	if h == door.right_handle(drill != ""):
		handle_ok = true
		_spike()
		if drill == "":
			objective = "BALANCE THE LINE — CALL EACH NEEDLE HIGH, LOW OR GREEN"
		set_caption("[CLUNK — THE FLOW CUTS. THE LINE SPIKES]", 3.0)
		log_van("PRACTICE: TEST line cut. Drag pump 1 until he calls its needle green." if drill != "" else "FLOW CUT at the %s handle. Drag the pumps; he calls each needle high / low / green." % nm)
		say(Bot.PUMPS, 5.0)
		return
	if drill != "":
		set_caption("[WRONG HANDLE — practice, no penalty]", 2.5)
		return
	wrong_handles += 1
	time_left -= VENT_PENALTY
	puff = 1.0
	water_level += WATER_SURGE
	var burst: int = door.partner_view["vents"]["to"].find(h)      # a vent on that line bursts too
	world.burst_extra(burst)
	set_caption("[WRONG HANDLE — VENT %d BURSTS]  −0:05" % (burst + 1))
	log_van("WRONG HANDLE (%s): another line burst. (−0:05)" % nm)
	say(Bot.VENT_WRONG)

## Practice drives gauge 1 only.
func _gauge_live(i: int) -> bool:
	return drill == "" or i == 0

## The line spikes: each live needle jumps out of the green to its dealt side. The pump setting that brings it
## back is the van's slider now plus a dealt step: never already balanced, always inside the slider's travel.
func _spike() -> void:
	seal_t = 0.0
	for i in DoorData.GAUGES:
		needle[i] = 0.0
		if not _gauge_live(i):
			continue
		var k: float = door.rig["k"][i]
		var st: float = door.rig["start"][i]
		var aim: float = pump[i] + (0.5 - st) / k
		if aim < 0.06 or aim > 0.94:
			st = 1.0 - st
		needle_off[i] = st - k * pump[i]
		needle[i] = st

## Host/test helper: the slider value that centres needle i.
func pump_target(i: int) -> float:
	return (0.5 - needle_off[i]) / door.rig["k"][i]

func in_green(i: int) -> bool:
	return needle[i] >= World.GREEN_LO and needle[i] <= World.GREEN_HI

## What the agent would call for gauge i (the sim agent's radio / the solo bot's ears).
func gauge_word(i: int) -> String:
	return "low" if needle[i] < World.GREEN_LO else ("high" if needle[i] > World.GREEN_HI else "green")

## Needles follow the van's pumps with a little lag; every live one in the green for SEAL_T seals the line.
func _tick_pressure(d: float) -> void:
	var all := true
	for i in DoorData.GAUGES:
		var want: float = clampf(needle_off[i] + door.rig["k"][i] * pump[i], 0.0, 1.0) if _gauge_live(i) else 0.0
		needle[i] = lerpf(needle[i], want, minf(1.0, d * 5.0))
		all = all and (in_green(i) or not _gauge_live(i))
	seal_t = seal_t + d if all else 0.0
	if seal_t >= SEAL_T:
		_sealed()

func _sealed() -> void:
	seal_t = 0.0
	if not test_mode:
		Audio.play("clunk", -3.0)
	if drill != "":
		handle_ok = false
		needle = [0.0, 0.0, 0.0]
		_end_drill()
		return
	vent_shut = true
	time_left += STAGE_BONUS
	set_caption("[THE ROAR STOPS — WATER DRAINING]")
	log_van("LINE SEALED. (+0:30)")
	say(Bot.VENT_RIGHT, 4.0)
	_enter_elevator()

## Tests / shot tools: turn the right handle and balance the pumps at once (the practice first, if it's on).
func seal_vents() -> void:
	for _k in 2:
		if state != S.VENTS:
			return
		turn_handle(door.right_handle(drill != ""))
		for i in DoorData.GAUGES:
			pump[i] = pump_target(i)
			needle[i] = 0.5
		_sealed()

## Agent at the panel: flip breaker n (1-8). Host rules: door.flip / tripped / solved.
func flip_breaker(n: int) -> bool:
	if state != S.ELEVATOR or code_ok or n < 0 or n > DoorData.BREAKERS or not near(World.POS_BREAKERS, 1.6):
		return false
	if drill == "breaker" or n == 0:     # breaker 0 = the TEST breaker: practice only, wired to nothing
		if drill == "breaker" and n == 0:
			hands.pulse()
			world.test_lamp(true)
			_end_drill()
		else:
			set_caption("[PRACTICE FIRST — flip the TEST breaker (0)]" if drill != "" else "[TEST BREAKER — wired to nothing]", 2.0)
		return drill == "" and n == 0
	hands.pulse()
	if not test_mode:
		Audio.play("click", -2.0)
	door.flip(n - 1)
	flips += 1
	if door.tripped():
		door.agent_view["lift"]["lamps"] = lamps0.duplicate()
		if not _practice("trip"):
			trips += 1
			time_left -= CODE_PENALTY
			set_caption("[MASTER TRIPS — PANEL RESETS]  −0:05", 3.0)
			log_van("MASTER TRIPPED — panel reset. (-0:05)")
			say(Bot.CODE_BAD, 2.0)
	elif door.solved():
		code_ok = true
		set_caption("[RELAYS CLUNK — LIFT POWER ON, SIDE DOOR UNLOCKS]", 4.0)
		log_van("LIFT BUS LIVE, PUMP DEAD. Side door unlocked. HOLD the lift while the agent crawls.")
		say(Bot.CODE_IN, 4.0)
	world.set_lamps(door.agent_view["lift"]["lamps"])
	if not coop:
		bot.hear("lamps", door.agent_view["lift"]["lamps"].duplicate())
	return true

## Tutorial card: the current beat's steps, ticked live (both screens).
func steps() -> Array:
	if drill == "vents":
		return [["Practice (clock paused) — Van: trace the TEST pipe, name its handle", handle_ok],
			["Agent: hold E on that handle", handle_ok],
			["Van: drag pump 1 until he calls its needle green", false]]
	if drill == "breaker":
		return [["Practice (clock paused) — Agent: walk to the breaker panel", near(World.POS_BREAKERS, 1.6)],
			["Agent: press 0 to flip the TEST breaker", false], ["Van: listen for the click — then the clock starts", false]]
	match state:
		S.VENTS:
			return [["Agent: say which vent pours · Van: trace its pipe, name the handle", handle_ok],
				["Agent: hold E on that handle", handle_ok],
				["Van: drag the pumps · Agent: call each needle high / low / green", vent_shut]]
		S.ELEVATOR:
			if code_ok:
				return []
			return [["Agent: read out which lights are on (1–8)", flips > 0],
				["Van: work out the flips — watch the linked ones", flips > 0],
				["Agent: flip breakers with keys 1–8", flips > 0],
				["Van: get Lift full and Pump empty", code_ok]]
	return []

func _enter_elevator() -> void:
	_set_state(S.ELEVATOR)
	stall_t = 0.0
	objective = "BREAKER PANEL: GET LIFT POWER ON (VAN HAS THE WIRING), THEN SIDE DOOR, CROWBAR, JAM THE ELEVATOR"
	log_van("LIFT DESCENDING. Agent's at the breaker panel: LIFT bus all ON, PUMP bus all OFF. Mind the jumpers.")
	if not coop:
		bot.hear("lamps", door.agent_view["lift"]["lamps"].duplicate())
	_start_drill("breaker")

## Agent turns dial i one wedge (dir +1 / -1). Nothing is judged until the lever.
func turn_dial(i: int, dir: int) -> void:
	if state != S.DOOR or door_open or i < 0 or i >= DoorData.DIALS:
		return
	dial_pos[i] = posmod(dial_pos[i] + dir, DoorData.WEDGES)
	if not test_mode:
		Audio.play("plate_press", -6.0)
	hud.door_panel.set_dials(dial_pos)

## Test/shot helper: turn every dial onto this round's targets.
func solve_dials() -> void:
	var want: Array = door.solution(door_step)
	for i in want.size():
		while dial_pos[i] != want[i]:
			turn_dial(i, 1)

## Agent clicks the 3D ring lock (cursor, or crosshair when captured): left = dial one wedge on,
## right = one back, the lever = pull. Same host rules as the close-up's buttons.
func click_lock(button: int, at: Vector2) -> void:
	if button != MOUSE_BUTTON_LEFT and button != MOUSE_BUTTON_RIGHT:
		return
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		at = get_viewport().get_visible_rect().size / 2.0
	var hit: int = world.ring_lock_pick(cam.project_ray_origin(at), cam.project_ray_normal(at))
	if hit == DoorData.DIALS:
		pull_sync()
	elif hit >= 0:
		turn_dial(hit, 1 if button == MOUSE_BUTTON_LEFT else -1)

## Agent pulls the lever: the host checks all 4 dials against this round's targets.
func pull_sync() -> void:
	if state != S.DOOR or door_open:
		return
	hands.pulse()
	world.lever_kick = 1.0
	if door.check_sync(door_step, dial_pos):
		door_step += 1
		if not test_mode:
			Audio.play("clunk")
		if door_step >= DoorData.SYNCS:
			door_open = true
			door_open_t = 0.0
			time_left += STAGE_BONUS
			hud.door_panel.glow_all()
			set_caption("[ALL FOUR RINGS LOCK — THE DOOR GRINDS OPEN]", 4.0)
			say(Bot.DOOR_OPEN, 2.0)
			return
		# next round: the symbols reshuffle across the dials and the dials spin
		var rd: Dictionary = door.agent_view["rounds"][door_step]
		dial_pos = rd["start"].duplicate()
		world.dial_glyphs(rd["dials"])
		world.spin_dials()
		hud.door_panel.new_round(rd, door_step, dial_pos)
		set_caption("[SYNC %d/%d — THE RINGS SPIN AND RESHUFFLE]" % [door_step, DoorData.SYNCS], 3.0)
		log_van("DOOR: sync %d/%d. New symbols." % [door_step, DoorData.SYNCS])
		say(bot.door_call(door_step))
	else:
		wrong_plates += 1
		time_left -= DOOR_PENALTY
		if not test_mode:
			Audio.play("buzz_wrong", -4.0)
		hud.door_panel.flash_wrong()
		set_caption("[THE RINGS GRIND AND STICK — %d DIAL(S) OFF]  −0:10" % door.wrong_dials(door_step, dial_pos), 3.0)
		log_van("DOOR: lever pulled with a dial off. (-0:10)")
		say(Bot.DOOR_WRONG, 3.0)

## Agent picks up a piece and reads its glyph out; the partner names the picture part
## from HIS key. (Single player: the click stands in for the agent's voice.)
func ask_piece(piece: int) -> void:
	if state != S.MOSAIC:
		return
	var glyph: String = door.agent_view["tray"][piece]
	set_caption("YOU: \"I've got a %s.\"" % DoorData.SYMBOLS[glyph]["name"], 4.0)
	say(bot.describe_glyph(glyph), 6.0)

## Agent puts the piece in a slot. The host rule decides; the partner reacts.
## Wrong slot: -5 s, piece comes back. Only the agent sees the frame outlines.
func place_mosaic(piece: int, slot: int) -> bool:
	if state != S.MOSAIC:
		return false
	hands.pulse()
	var ok: bool = door.check_mosaic(piece, slot)
	if not test_mode:
		Audio.play("clunk" if ok else "buzz_wrong", -4.0)
	say(bot.confirm_mosaic(door.agent_view["tray"][piece], ok), 3.0)
	if not ok:
		mosaic_rejects += 1
		time_left -= MOSAIC_PENALTY
		set_caption("[THE PIECE SPITS BACK OUT]  −0:05", 3.0)
		hud.door_panel.reject_piece(piece)
		return false
	hud.door_panel.lock_piece(piece, slot)
	mosaic_placed += 1
	mosaic_slots.append(slot)
	if mosaic_placed >= DoorData.HOLES:
		_set_state(S.WHITEOUT)
		hud.door_panel.visible = false
		objective = ""
		set_caption("", 0)
		say("")
	return true

func _fail(title := "MISSION FAILED") -> void:
	_set_state(S.FAILED)
	hud.door_panel.visible = false
	hud.set_breath(1.0, 0.0)
	hud.big(title, "TRY AGAIN (R)", Color(1, 0.3, 0.25))
	_mouse(true)

# ---------------------------------------------------------------- tick
func tick(d: float) -> void:
	state_t += d
	vis_t += d
	dialog_hold = max(0.0, dialog_hold - d)
	caption_t = max(0.0, caption_t - d)
	if sim:
		sim.tick(d)
	elif not coop:
		bot.tick(self, d)
	match state:
		S.CUTSCENE:
			cut.update(state_t)
			if state_t >= CUT_LEN:
				end_cutscene()
		S.INTRO:
			hud.fade.color.a = clamp(1.0 - state_t / 3.0, 0.0, 1.0)
			cam.position.y = lerp(0.22, EYE_PINNED, clamp(state_t / INTRO_T, 0.0, 1.0))
			if state_t >= INTRO_T:
				_enter_pipe()
		S.WHITEOUT:
			hud.white.color.a = clamp(state_t / 1.5, 0.0, 1.0)
			if state_t >= 2.5:      # 1.5 s to white, one silent beat, then the card
				hud.big("LAST WEEK", "", Color.BLACK)
			if state_t >= 5.5:
				_set_state(S.COMPLETE)
				hud.big("LAST WEEK", "MISSION 1 COMPLETE — time remaining: %s\nPress R to play again" % time_text(), Color.BLACK)
				_mouse(true)
		S.COMPLETE, S.FAILED:
			pass
		_:
			if drill == "":
				time_left -= d
			if time_left <= 0.0:
				time_left = 0.0
				_fail()
			else:
				_tick_play(d)
	_tick_visuals(d)
	_update_hud()

func _tick_play(d: float) -> void:
	# crouch: hold C. In the duct you can't stand up (ceiling), so you stay low.
	crouching = pipe_lifted and not shimmy and player.position.y <= 0.0 and (in_crouch or in_duct())
	# jump arc
	if player.position.y > 0.0 or vy > 0.0:
		vy -= GRAVITY * d
		player.position.y = max(0.0, player.position.y + vy * d)
		if player.position.y <= 0.0:
			vy = 0.0
	# movement (pinned under the pipe / hands on the door = no walking)
	if pipe_lifted and not _overlay() and in_move != Vector2.ZERO:
		var p := player.position
		var dir: Vector3
		if shimmy:
			dir = Vector3(sign(in_move.x), 0, 0) * SHIMMY_SPEED * d     # A/D only, along the wall
		else:
			var spd := CROUCH_SPEED if crouching else SPEED
			dir = Vector3(in_move.x, 0, in_move.y).normalized().rotated(Vector3.UP, player.rotation.y) * spd * d
		# while crouched in the duct, standing (letting go of C) means no forward progress
		if in_duct() and not in_crouch:
			dir = Vector3.ZERO
		var st := stumbles
		var nx := p.x
		var nz := p.z
		if dir.x != 0.0 and _can_step(Vector3(p.x + dir.x, 0, p.z)):
			nx = p.x + dir.x
		if st == stumbles and dir.z != 0.0 and _can_step(Vector3(nx, 0, p.z + dir.z)):
			nz = p.z + dir.z
		if st == stumbles:      # a stumble already moved the agent back to the run-up
			player.position = Vector3(nx, player.position.y, nz)
	_tick_route()
	# hold-E interactions
	e_spent = e_spent and in_e
	var pr := prompt()
	var need: float = pr.get("hold", 0.0)
	if need > 0.0 and in_e and not e_spent:
		hold_t += d
		if hold_t >= need:
			hold_t = 0.0
			_do(pr["id"])
	else:
		hold_t = 0.0

	if bang_t > 0.0:
		bang_t -= d
		if bang_t <= 0.0:
			bang_done = true
			set_caption("[BANGING FROM ABOVE — fists on the elevator doors, then muffled gunshots]", 4.0)
			say(Bot.BANGING, 4.0)

	_tick_water(d)
	if state == S.FAILED:
		return

	match state:
		S.VENTS:
			if handle_ok:
				_tick_pressure(d)
			if not vent_called and dialog_hold <= 0.0:
				vent_called = true
				say(bot.vent_call(), 6.0)
		S.ELEVATOR:
			if state_t - d < 0.01:
				set_caption("[ELEVATOR DING]")
			if dialog_hold <= 0.0 and state_t < 8.0:
				say(bot.lift_call())
			_tick_lift(d)
		S.DOOR_WALK:
			if bang_done and dialog_hold <= 0.0 and not door_line_said and near(World.POS_DOOR, 9.0):
				door_line_said = true
				say(Bot.DOOR)
		S.DOOR:
			if door_open:
				door_open_t += d
				if door_open_t >= 1.5:
					_set_state(S.MOSAIC)
					objective = "REBUILD THE MOSAIC — DESCRIBE EACH PIECE, PUT IT IN THE HOLE THE VAN NAMES"
					hud.door_panel.show_mosaic()
					say(Bot.MOSAIC)
			elif dialog_hold <= 0.0:
				say(bot.door_call(door_step))

## Beat 1 risk: the burst main keeps filling the room until the right vent is shut.
## Water over your mouth drains your breath; out of breath = drowned.
func _tick_water(d: float) -> void:
	if vent_shut:
		water_level = lerp(water_level, WATER_SAFE, min(1.0, d * 0.9))
		breath = min(1.0, breath + d)
		return
	if (state != S.PIPE and state != S.VENTS) or drill != "":
		return
	water_level += WATER_RISE * d * (WATER_SPIKED if handle_ok else 1.0)
	var mouth := MOUTH_STANDING if pipe_lifted else MOUTH_PINNED
	if not water_warned and water_level >= mouth - 0.15:
		water_warned = true
		say(Bot.WATER_STANDING if pipe_lifted else Bot.WATER_PINNED, 3.0)
		set_caption("[WATER RISING]", 3.0)
	if water_level >= mouth:
		breath -= d / BREATH_T
		if breath <= 0.0:
			breath = 0.0
			_fail("YOU DROWNED")
	else:
		breath = min(1.0, breath + d * 0.5)

func _tick_visuals(d: float) -> void:
	var k: float = min(1.0, d * 3.0)
	if state != S.INTRO and state != S.CUTSCENE:
		cam.position.y = lerp(cam.position.y, (EYE_CROUCH if crouching else EYE) if pipe_lifted else EYE_PINNED, k)
	puff = max(0.0, puff - d * 0.5)
	var smoke: float = (0.35 if vent_shut else 1.0) + puff
	world.env.fog_density = 0.05 * smoke
	for i in world.smoke.size():
		var q: MeshInstance3D = world.smoke[i]
		q.position.x += sin(vis_t * 0.3 + i) * d * 0.3
		q.material_override.albedo_color.a = 0.3 * min(smoke, 1.5)
	world.water.position.y = water_level
	var pouring := not vent_shut and not (handle_ok and drill == "") and not (state == S.CUTSCENE and state_t < Cutscene.BURST_T)
	world.animate_pour(vis_t, pouring, water_level)
	legs.visible = not pipe_lifted and state != S.CUTSCENE
	for s in world.sprinklers:
		s.visible = false          # V6: no sprinklers
	world.animate_steam(vis_t, vent_shut)
	var mouth := MOUTH_STANDING if pipe_lifted else MOUTH_PINNED
	var wet: float = clamp(1.0 - (mouth - water_level) / 0.3, 0.0, 1.0) if not vent_shut else 0.0
	hud.set_breath(breath, wet)
	world.alarm_light.light_energy = 2.2 + sin(vis_t * 6.0) * 1.2
	world.alarm_light2.light_energy = 2.2 + sin(vis_t * 6.0 + 1.5) * 1.2
	world.animate_fire(vis_t)
	world.fire_light.light_energy = 2.2 + sin(vis_t * 13.0) * 0.4 + sin(vis_t * 7.3) * 0.3
	if pipe_lifted:
		world.pipe.position = world.pipe.position.lerp(Vector3(4.6, 0.3, 0.4), k)
		world.pipe.rotation.y = lerp(world.pipe.rotation.y, 0.4, k)
	var elev_on := state == S.ELEVATOR
	world.elev_light.light_energy = (1.5 + sin(vis_t * 4.0) * 0.5) if elev_on else 0.0
	world.elev_indicator.position.y = lerp(world.elev_indicator.position.y, 2.85 - min(groans, 6) * 0.1, k)
	world.hatch.position.y = lerp(world.hatch.position.y, 3.4 if has_crowbar else 1.1, k)
	world.side_door.position.x = lerp(world.side_door.position.x, 12.45 if side_open else 13.6, k)
	world.living_door.position.y = lerp(world.living_door.position.y, 4.3 if door_open else 1.4, k * 0.4)
	world.white_light.light_energy = lerp(world.white_light.light_energy, 8.0 if door_open else 0.0, k)
	world.door_light.light_energy = 2.0 + sin(vis_t * 2.0) * 0.5   # it hums
	world.animate_dials(dial_pos, door_step, door_open, k)
	# valve bank: the handle under the agent turns with the hold; the right one stays turned once it's shut
	var hu := handle_under() if hold_t > 0.0 else -1
	var rh: int = door.right_handle(drill != "")
	for i in world.handles.size():
		var want: float = -PI / 2 if handle_ok and i == rh else (-PI / 2 * hold_t / HANDLE_HOLD if i == hu else 0.0)
		world.handles[i].rotation.z = lerpf(world.handles[i].rotation.z, want, minf(1.0, d * 10.0))
	var shake: Array = []
	for i in needle.size():
		shake.append(needle[i] + (sin(vis_t * 23.0 + i * 2.0) * 0.006 if handle_ok and not vent_shut else 0.0))
	world.set_needles(shake)
	# hands
	hands.moving = pipe_lifted and not _overlay() and in_move != Vector2.ZERO and state < S.WHITEOUT
	hands.effort = 0.0
	if state == S.INTRO or state == S.CUTSCENE or (state == S.PIPE and hold_t <= 0.0):
		hands.set_pose("push", 0.003)          # palms flat on the pipe, trembling
	elif state == S.PIPE:
		hands.effort = hold_t / PIPE_HOLD
		hands.set_pose("lift", 0.004 + 0.02 * hands.effort)
	elif _at_bank():
		hands.set_pose("lowered")              # at the valve bank: keep the handles, tags and gauges clear
	elif hold_t > 0.0:
		hands.effort = hold_t / maxf(float(prompt().get("hold", JAM_HOLD)), 0.1)
		hands.set_pose("heave", 0.006 + 0.015 * hands.effort)
	elif shimmy:
		hands.set_pose("shimmy")
	elif player.position.y > 0.0:
		hands.set_pose("jump")
	elif crouching:
		hands.set_pose("crouch")
	elif state == S.DOOR:
		hands.set_pose("point")
	elif state == S.MOSAIC:
		hands.set_pose("pinch")
	elif has_crowbar and not jammed:
		hands.set_pose("crowbar")
	elif state == S.VENTS:
		hands.set_pose("ready")
	else:
		hands.set_pose("idle")

func _update_hud() -> void:
	hud.timer_lbl.text = time_text()
	hud.timer_lbl.add_theme_color_override("font_color", Color(1, 0.3, 0.25) if time_left < 30.0 else Color.WHITE)
	hud.obj_lbl.text = objective
	hud.set_steps([] if _at_bank() else steps())   # the bank needs the whole screen; the prompt line says what to do
	hud.caption_lbl.text = caption if caption_t > 0.0 else ""
	var pr := prompt()
	hud.prompt_lbl.text = pr.get("text", "")
	var need: float = pr.get("hold", 0.0)
	hud.ring.value = hold_t / need if need > 0.0 else 0.0
	hud.ring.visible = not _overlay() and state < S.WHITEOUT
	hud.ring.queue_redraw()
	var txt: String
	if jammed:
		txt = "LIFT: JAMMED"
	elif not code_ok:
		txt = "LIFT POWER: OFF — breaker panel (%d flips)" % flips
	else:
		txt = "LIFT: HELD BY THE VAN — MOVE" if lift_held else "LIFT: SLIPPING — the van must hold it"
	hack_progress = (lift_p * 3.0) if code_ok and not jammed else (3.0 if jammed else 0.0)
	hud.set_hack(txt, hack_progress, state == S.ELEVATOR or (state == S.DOOR_WALK and state_t < 4.0))

# ---------------------------------------------------------------- V6 co-op: lift brake, van requests, snapshot
func _tick_lift(d: float) -> void:
	route_block_t = max(0.0, route_block_t - d)
	var was := lift_held
	if code_ok and not jammed:
		lift_p += (LIFT_UP if lift_hold else -LIFT_DOWN) * d
		if lift_p > 1.0:
			lift_p = 0.0
			groans += 1
			set_caption("[THE BRAKE SHRIEKS AND BURNS OUT — THE LIFT DROPS]", 3.0)
			log_van("BRAKE OVERLOAD — pressure lost, the lift dropped. Ease off next time.")
		lift_p = max(0.0, lift_p)
	lift_held = code_ok and not jammed and lift_p >= LIFT_LO and lift_p <= LIFT_HI
	if was and not lift_held and not jammed:
		groans += 1
		set_caption("[THE LIFT GROANS — IT'S SLIPPING]", 2.5)
		log_van("LIFT SLIPPING — brake out of the green.")
	if lift_held or jammed:
		stall_t = 0.0
	else:
		stall_t += d
		if stall_t >= STALL_T:
			stall_t = 0.0
			groans += 1
			set_caption("[THE ELEVATOR GROANS LOWER]")

## Every request from the van side comes through here (ENet RPC, the solo bot, tests). Host validates.
func van_request(kind: String, arg = null) -> bool:
	match kind:
		"pump":
			# the van moved pump slider [i, 0..1]; the needles it drives stay on the host
			if state != S.VENTS or not (arg is Array) or arg.size() != 2 or not (arg[0] is int) \
					or not (arg[1] is float or arg[1] is int) or arg[0] < 0 or arg[0] >= DoorData.GAUGES:
				return false
			pump[arg[0]] = clampf(float(arg[1]), 0.0, 1.0)
			return true
		"hold":
			lift_hold = bool(arg)
			return state == S.ELEVATOR and code_ok and not jammed
		"ping":
			if van_pings <= 0 or state >= S.WHITEOUT:
				return false
			van_pings -= 1
			van_ping_n += 1
			set_caption("[PING — the van wants your attention]  (%d left)" % van_pings, 3.0)
			return true
		"call":
			# solo VAN mode only: the van's click stands in for the van's voice to the scripted agent
			if sim and arg is Dictionary:
				sim.hear(arg)
				return true
			return false
		"restart":
			if state == S.COMPLETE or state == S.FAILED:
				get_parent().call_deferred("restart")
				return true
			return false
	return false

func agent_ping() -> bool:
	if agent_pings <= 0 or state >= S.WHITEOUT:
		return false
	agent_pings -= 1
	agent_ping_n += 1
	set_caption("[YOU PING THE VAN]  (%d left)" % agent_pings, 2.0)
	return true

func log_van(t: String) -> void:
	van_log.append("%s  %s" % [time_text(), t])
	if van_log.size() > 30:
		van_log.pop_front()

## What the van is sent ~10x a second: state + telemetry. Never agent_view.
func snapshot() -> Dictionary:
	return {"state": S.keys()[state], "t": time_left, "vent_shut": vent_shut, "wrong_handles": wrong_handles,
		"handle_ok": handle_ok, "drill": drill,
		"steps": steps(), "meters": door.meters(), "trips": trips, "flips": flips,
		"code_ok": code_ok, "side_open": side_open,
		"lift_p": lift_p, "lift_hold": lift_hold, "lift_held": lift_held, "groans": groans,
		"route": [route_crawled, route_jumped, route_shimmied, has_crowbar], "jammed": jammed,
		"door_step": door_step, "door_open": door_open, "wrong_plates": wrong_plates,
		"mosaic": mosaic_slots.duplicate(), "rejects": mosaic_rejects, "water": water_level, "breath": breath,
		"agent_ping": agent_ping_n, "van_pings": van_pings, "log": van_log.slice(-8), "radio": radio.slice(-14)}


# ---------------------------------------------------------------- sound (ambience, footsteps, breathing, clock)
var _step_d := 0.0
var _step_i := 0
var _last_pos := Vector3.ZERO
var _last_sec := -1
var _sound_state := -1

func _sound(delta: float) -> void:
	var live := state > S.INTRO and state < S.WHITEOUT and state != S.CUTSCENE
	var drained := state > S.VENTS
	Audio.loop("alarm_loop", live, -14.0)
	Audio.loop("water_loop", live, -16.0 if drained else -3.0)
	Audio.loop("steam_loop", live and not drained, -10.0)
	Audio.loop("breath_loop", live and breath < 0.6, lerpf(-4.0, -18.0, clampf(breath / 0.6, 0.0, 1.0)), "SFX")
	if state != _sound_state:
		if state == S.PIPE:
			Audio.play("pipe_burst", -2.0)
		elif state == S.WHITEOUT:
			Audio.stop_all_loops()
			Audio.play("whiteout")
		elif state == S.FAILED or state == S.COMPLETE:
			Audio.stop_all_loops()
		_sound_state = state
	# footsteps every ~0.6 m walked (wet while there's water on the floor)
	var p := player.position
	var d := Vector2(p.x - _last_pos.x, p.z - _last_pos.z).length()
	_last_pos = p
	if live and d < 0.5:
		_step_d += d
		if _step_d > (0.45 if crouching else 0.6):
			_step_d = 0.0
			_step_i = (_step_i + 1) % 3
			Audio.play(("step_wet_%d" if water_level > 0.04 and not drained else "step_%d") % _step_i, -8.0 if crouching else -3.0)
	# the clock: a tick every second in the last 30 s
	var sec := int(ceil(time_left))
	if live and sec != _last_sec and sec <= 30:
		Audio.play("tick", -6.0 if sec > 10 else 0.0, "UI", 0.0)
	_last_sec = sec
