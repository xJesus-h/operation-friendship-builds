extends Node
## Sound for Operation Friendship (autoload "Audio"). Locked rule: SOUNDS AND CUES ONLY — no AI voice, no dialogue.
## Buses: Master > SFX, Ambience, UI (each can be muted; M mutes everything).
## Placeholder sounds are generated from code (tools/make_sfx.py -> art/sfx/*.wav); swap any file for a real
## CC0 recording with the same name and nothing else changes.
## Hooks: every bracketed caption the game shows ("[ELEVATOR DING]") plays its sound via cue();
## loops (alarm, water, steam, breathing) are driven by the game state from game.gd.

const DIR := "res://art/sfx/"
const BUSES := ["SFX", "Ambience", "UI"]
## caption keyword -> sound (first match wins; order matters)
const CUES := [
	["BRAKE SHRIEKS", "shriek"], ["GROAN", "groan"], ["ELEVATOR DING", "ding"], ["CLUNK", "clunk"],
	["KEYPAD CHIRPS", "key_ok"], ["KEYPAD BUZZ", "buzz_wrong"], ["PING", "ping"], ["SLAMS SHUT", "surge"],
	["WATER RISING", "splash"], ["ROAR STOPS", "chime_ok"], ["PLATES BUZZ", "buzz_wrong"], ["SEQUENCE LOOPS", "click"],
	["SPITS BACK", "buzz_wrong"], ["DOOR GRINDS", "door_grind"], ["SIDE DOOR OPENS", "clunk"], ["BANGING", "banging"],
	["CLIP THE PIPE", "clunk"], ["ALARM", "click"], ["LINK LOST", "radio_crackle"],
]
const POOL := 10
const POOL_3D := 3
const ELEV_POS := Vector3(18.0, 1.6, 2.9)   # in the shaft, behind the wall behind the elevator doors
const ELEV_SOUNDS := ["shriek", "groan", "ding", "banging"]

var streams := {}
var players: Array[AudioStreamPlayer] = []
var players_3d: Array[AudioStreamPlayer3D] = []
var loops := {}            # name -> AudioStreamPlayer
var muted := false
var last := ""             # last one-shot played (tests)
var played := 0

func _ready() -> void:
	for b in BUSES:
		if AudioServer.get_bus_index(b) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, b)
			AudioServer.set_bus_send(i, "Master")
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Ambience"), -6.0)
	for i in POOL:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		players.append(p)
	for i in POOL_3D:
		var p3 := AudioStreamPlayer3D.new()
		p3.bus = "SFX"
		p3.unit_size = 6.0
		p3.max_db = 3.0
		# muffled: reads as coming through a wall
		p3.attenuation_filter_cutoff_hz = 2500.0
		p3.attenuation_filter_db = -18.0
		p3.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		add_child(p3)
		p3.position = ELEV_POS
		players_3d.append(p3)

func _stream(n: String) -> AudioStream:
	if not streams.has(n):
		var path := DIR + n + ".wav"
		streams[n] = load(path) if ResourceLoader.exists(path) else null
		if streams[n] is AudioStreamWAV and n.ends_with("_loop"):
			var w: AudioStreamWAV = streams[n]
			w.loop_mode = AudioStreamWAV.LOOP_FORWARD
			w.loop_begin = 0
			w.loop_end = int(w.get_length() * w.mix_rate)
	return streams[n]

## One-shot. pitch_var adds a little variation so repeats don't sound copy-pasted.
func play(n: String, db := 0.0, bus := "SFX", pitch_var := 0.05) -> void:
	var s := _stream(n)
	if s == null:
		return
	last = n
	played += 1
	var p: AudioStreamPlayer = null
	for q in players:
		if not q.playing:
			p = q
			break
	if p == null:
		p = players[played % POOL]
	p.stream = s
	p.bus = bus
	p.volume_db = db
	p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	p.play()

## Positional one-shot (3D pool).
func play_at(n: String, pos: Vector3, db := 0.0, pitch_var := 0.05) -> void:
	var s := _stream(n)
	if s == null:
		return
	last = n
	played += 1
	var p: AudioStreamPlayer3D = null
	for q in players_3d:
		if not q.playing:
			p = q
			break
	if p == null:
		p = players_3d[played % POOL_3D]
	p.position = pos   # parent is a plain Node, so local == global
	p.stream = s
	p.volume_db = db
	p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	p.play()

## Start/stop/fade a loop. db = target volume.
func loop(n: String, on: bool, db := 0.0, bus := "Ambience") -> void:
	var p: AudioStreamPlayer = loops.get(n)
	if p == null:
		if not on:
			return
		p = AudioStreamPlayer.new()
		p.bus = bus
		p.stream = _stream(n)
		add_child(p)
		loops[n] = p
	if on:
		p.volume_db = lerpf(p.volume_db, db, 0.08) if p.playing else db
		if not p.playing and p.stream:
			p.play()
	elif p.playing:
		p.stop()

func stop_all_loops() -> void:
	for n in loops:
		loops[n].stop()

## Bracketed caption -> sound.
func cue(text: String) -> void:
	if not text.begins_with("["):
		return
	var up := text.to_upper()
	for c in CUES:
		if up.contains(c[0]):
			if c[1] in ELEV_SOUNDS:
				play_at(c[1], ELEV_POS)
			else:
				play(c[1])
			return

func set_muted(m: bool) -> void:
	muted = m
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Master"), m)

func _unhandled_key_input(ev: InputEvent) -> void:
	if ev.pressed and not ev.echo and (ev as InputEventKey).keycode == KEY_M:
		set_muted(not muted)
