extends Node
## ONLINE test in ONE process:  godot --headless --path . -- --online-test   -> "ONLINE TEST: ALL PASS"
## Starts the real relay (../../relay/of_relay.py, python3) on 127.0.0.1 as a subprocess, unless --relay=URL
## names one that is already running. Then: RelayPeer basics (room code, bad code, packets, congestion drop),
## and two real Boots (boot.gd, embedded) in their own SceneMultiplayers going through the relay: online lobby
## with a room code, START normal + swapped roles (the guest opens a new room), leave / rejoin, host leaves,
## bad code, unreachable relay.

const RelayPeer := preload("res://scripts/relay_peer.gd")
const PORT := 28765

var fails := 0
var passes := 0
var url := "ws://127.0.0.1:%d" % PORT
var pid := -1
var boot_script: Script
var pair_n := 0
var hb: Node
var gb: Node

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

func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

## Poll bare RelayPeers (not attached to a SceneMultiplayer) until `cond` holds.
func pump(peers: Array, cond: Callable, max_s := 5.0) -> bool:
	return await until(func():
		for p in peers:
			p.poll()
		return cond.call(), max_s)

func _boot(branch: String) -> Node:
	var root := Node.new()
	root.name = branch
	add_child(root)
	get_tree().set_multiplayer(SceneMultiplayer.new(), root.get_path())
	var b: Node = boot_script.new()
	b.name = "B"
	b.embedded = true
	b.testing = true
	b.relay_override = url
	b.cfg_path = "user://online_test_%s.cfg" % branch.to_lower()
	root.add_child(b)
	return b

## A fresh host + guest pair in an ONLINE lobby (same relay room), connected.
func pair() -> bool:
	pair_n += 1
	hb = _boot("Host%d" % pair_n)
	gb = _boot("Guest%d" % pair_n)
	hb.lobby_host("", true)
	if not await until(func(): return hb.lobby and hb.lobby.st["code"] != ""):
		return false
	gb.lobby_join_online(hb.lobby.st["code"])
	return await until(func(): return gb.lobby and hb.lobby.st["guest_in"] and gb.lobby.st["guest_in"])

func unpair() -> void:
	for b in [hb, gb]:
		if b and is_instance_valid(b):
			b.shutdown()
			if b.game:
				b.game.queue_free()
			b.get_parent().queue_free()
	await frames(5)

func claim_ready(host_role: String, guest_role: String) -> bool:
	hb.lobby.act("claim", host_role)
	gb.lobby.act("claim", guest_role)
	if not await until(func(): return hb.lobby.st["roles"] == [host_role, guest_role] and gb.lobby.st["roles"] == [host_role, guest_role]):
		return false
	hb.lobby.act("ready", true)
	gb.lobby.act("ready", true)
	return await until(func(): return hb.lobby.can_start() and gb.lobby.can_start())

func check_started(agent: Node, van_b: Node, label: String) -> void:
	ok(await until(func(): return agent.game != null and van_b.van != null and van_b.van_ui != null, 8.0),
		"%s: the agent's side runs the game, the van side built the van UI" % label)
	if agent.game == null or van_b.van == null:
		return
	ok(agent.link.is_host and agent.link.online and not van_b.link.is_host and van_b.link.online, "%s: both sides on the relay, the game is on the AGENT's side" % label)
	ok(van_b.van.view == agent.game.door.partner_view, "%s: van received the run's partner_view intact" % label)
	ok(not van_b.van.view.has("plates") and not van_b.van.view.has("tray"), "%s: no agent_view data crossed the wire" % label)
	var cctv: Node = agent.game.get_node_or_null("Cctv")
	ok(cctv != null and cctv.fps == cctv.ONLINE_FPS and cctv.quality == cctv.ONLINE_QUALITY, "%s: CCTV in low-bandwidth mode (%s fps, quality %s)" % [label, cctv.fps if cctv else "-", cctv.quality if cctv else "-"])
	ok(await until(func(): return van_b.link.cam_rx >= 4 and van_b.van_ui.cam_frames >= 4, 8.0),
		"%s: live CCTV frames reach the van screen through the relay (%d received)" % [label, van_b.link.cam_rx])
	ok(agent.menu == null and van_b.menu == null and agent.lobby == null and van_b.lobby == null, "%s: lobby screens closed on both sides" % label)
	van_b.van.ping()
	ok(await until(func(): return agent.link.requests >= 1), "%s: van requests reach the agent's game" % label)
	var t0: float = van_b.van.time_left()
	await until(func(): return absf(van_b.van.time_left() - t0) > 0.05, 3.0)
	ok(absf(van_b.van.time_left() - agent.game.time_left) < 1.0, "%s: van clock follows the agent's game (snapshots flow)" % label)

func _start_relay() -> bool:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--relay="):
			url = a.substr(8)
			print("using the running relay at ", url)
			return true
	var script := ProjectSettings.globalize_path("res://").path_join("../../relay/of_relay.py").simplify_path()
	if not FileAccess.file_exists(script):
		print("relay script not found: ", script)
		return false
	pid = OS.create_process("python3", [script, "--host", "127.0.0.1", "--port", str(PORT)])
	if pid <= 0:
		return false
	var probe := RelayPeer.new()     # retry until the subprocess listens
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 8000:
		probe = RelayPeer.new()
		probe.host(url)
		if await pump([probe], func(): return probe.room_code != "" or probe.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED, 2.0) and probe.room_code != "":
			probe.close()
			return true
		probe.close()
		await get_tree().create_timer(0.25).timeout
	return false

func run(boot: Node) -> void:
	boot_script = boot.get_script()
	print("--- 0. relay")
	var up := await _start_relay()
	ok(up, "relay running at %s" % url)
	if not up:
		_finish()
		return

	print("--- 1. RelayPeer basics")
	var a := RelayPeer.new()
	ok(a.host(url) == OK, "host connects")
	ok(await pump([a], func(): return a.room_code != ""), "relay gives a room code (%s)" % a.room_code)
	ok(a.room_code.length() == 6 and a.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED and a.get_unique_id() == 1, "6-char code; host is CONNECTED as peer 1")
	var bad := RelayPeer.new()
	bad.join(url, "ZZZZZZ")
	ok(await pump([bad], func(): return bad.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED) and bad.error_msg.begins_with("No room"),
		"a wrong code is refused with a clear message (\"%s\")" % bad.error_msg)
	var c := RelayPeer.new()
	var seen := {"a_join": 0, "a_left": 0}
	a.peer_connected.connect(func(id): seen["a_join"] = id)
	a.peer_disconnected.connect(func(id): seen["a_left"] = id)
	ok(c.join(url, " " + a.room_code.to_lower()) == OK, "guest joins with the code (lower case, stray space)")
	ok(await pump([a, c], func(): return c.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED and seen["a_join"] == 2), "paired: guest is peer 2, host sees peer 2 join")
	a.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE
	a.transfer_channel = 2
	a.put_packet(PackedByteArray([7, 8, 9]))
	ok(await pump([a, c], func(): return c.get_available_packet_count() > 0), "a packet crosses the relay")
	if c.get_available_packet_count() > 0:
		ok(c.get_packet_peer() == 1 and c.get_packet_channel() == 2 and c.get_packet_mode() == MultiplayerPeer.TRANSFER_MODE_RELIABLE,
			"sender, channel and mode arrive with it")
		ok(c.get_packet() == PackedByteArray([7, 8, 9]), "payload intact")
	a.congest_bytes = -1             # (test) pretend the outbound buffer is always full
	a.transfer_mode = MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED
	a.put_packet(PackedByteArray([1]))
	a.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE
	a.put_packet(PackedByteArray([2]))
	ok(a.dropped == 1, "congested: the unreliable packet (CCTV / snapshot) is dropped")
	ok(await pump([a, c], func(): return c.get_available_packet_count() > 0) and c.get_packet() == PackedByteArray([2]), "congested: the reliable packet still goes")
	c.close()
	ok(await pump([a], func(): return seen["a_left"] == 2), "guest closes: host sees peer 2 leave, room stays open")
	ok(a.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED, "host still CONNECTED (the guest may rejoin)")
	a.close()

	print("--- 2. online lobby with a room code")
	var mb := _boot("Menu")
	mb._main_menu()
	await frames(2)
	ok(mb.menu.code_edit != null and mb.menu.ip_edit != null, "main menu has JOIN ONLINE (code) and JOIN BY IP (LAN)")
	mb.shutdown()
	mb.get_parent().queue_free()
	ok(await pair(), "host opens an online room, guest joins it by code")
	await frames(1)
	var code: String = hb.lobby.st["code"]
	ok(hb.menu.addr_lbl.text == code and gb.menu.addr_lbl.text == code, "both lobby screens show the room code big (%s)" % code)
	ok(gb.cfg_get("last_code", "") == code, "the joined code is remembered")
	gb.lobby.act("name", "Bravo")
	ok(await until(func(): return hb.lobby.st["names"][1] == "Bravo"), "names sync through the relay")
	ok(await claim_ready("agent", "van"), "cards + READY sync through the relay")

	print("--- 3. START, normal roles (host = AGENT)")
	hb.lobby_start()
	await check_started(hb, gb, "online normal")
	await unpair()

	print("--- 4. START, swapped roles (host = VAN): the guest opens a new room")
	ok(await pair(), "new online lobby")
	var old: String = hb.lobby.st["code"]
	ok(await claim_ready("van", "agent"), "host claims VAN, guest claims AGENT, both ready")
	hb.lobby_start()
	await frames(1)
	ok(hb.menu and hb.menu.pages["wait"].visible and hb.menu.wait_lbl.text.begins_with("Swapping roles"), "host shows \"Swapping roles…\"")
	await check_started(gb, hb, "online swapped")
	ok(gb.link and gb.link.room_code() != "" and gb.link.room_code() != old, "the guest hosts the game in its own new room (%s)" % (gb.link.room_code() if gb.link else "-"))
	await unpair()

	print("--- 5. leave / rejoin / host leaves")
	ok(await pair(), "new online lobby")
	code = hb.lobby.st["code"]
	gb.lobby_leave()
	ok(await until(func(): return not hb.lobby.st["guest_in"]), "guest leaves: host's lobby notices")
	gb.lobby_join_online(code)
	ok(await until(func(): return hb.lobby.st["guest_in"] and gb.lobby and gb.lobby.st["guest_in"]), "guest rejoins the same code")
	hb.lobby_leave()
	ok(await until(func(): return gb.lobby == null and gb.menu and gb.menu.pages["main"].visible), "host leaves: guest goes back to the main menu")
	ok(gb.menu and gb.menu.main_msg.text.contains("closed the room"), "…with a clear message (\"%s\")" % (gb.menu.main_msg.text if gb.menu else ""))
	gb.lobby_join_online(code)
	ok(await until(func(): return gb.lobby == null and gb.menu and gb.menu.main_msg.text.begins_with("No room")), "joining a closed room: \"%s\"" % (gb.menu.main_msg.text if gb.menu else ""))
	await unpair()

	print("--- 6. relay unreachable")
	var ub := _boot("Unreach")
	ub.relay_override = "ws://127.0.0.1:1"
	ub.lobby_host("", true)
	ok(await until(func(): return ub.lobby == null and ub.menu and ub.menu.pages["main"].visible and ub.menu.main_msg.text.begins_with("Can't reach"), 15.0),
		"host with no relay: back at the main menu (\"%s\")" % (ub.menu.main_msg.text if ub.menu else ""))
	ub.shutdown()
	ub.get_parent().queue_free()
	_finish()

func _finish() -> void:
	if pid > 0:
		OS.kill(pid)
	print("ONLINE TEST: %d PASS / %d FAIL" % [passes, fails])
	print("ONLINE TEST: ALL PASS" if fails == 0 else "ONLINE TEST: FAILURES")
	get_tree().quit(0 if fails == 0 else 1)
