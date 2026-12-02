extends Node
## Lobby test in ONE process:  godot --headless --path . -- --lobby-test   -> "LOBBY TEST: ALL PASS"
## Two real Boots (boot.gd, embedded) live in two branches, each with its own SceneMultiplayer, talking ENet
## over 127.0.0.1 — the same code path as two PCs: main menu, lobby, names, cards, ready, START (normal and
## swapped roles), the van side getting partner_view + live CCTV, leave / rejoin, and failed swaps.

const Net := preload("res://scripts/net.gd")

var fails := 0
var passes := 0
var boot_script: Script
var pair_n := 0
var hb: Node            # host boot (opened the lobby)
var gb: Node            # guest boot (joined)
var notes := {"h": "", "g": ""}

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

func _boot(branch: String, port: int, cfg: String) -> Node:
	var root := Node.new()
	root.name = branch
	add_child(root)
	get_tree().set_multiplayer(SceneMultiplayer.new(), root.get_path())
	var b: Node = boot_script.new()
	b.name = "B"
	b.embedded = true
	b.testing = true
	b.lobby_port = port
	b.cfg_path = cfg
	root.add_child(b)
	return b

## A fresh host + guest pair on its own port; both in the lobby, connected.
func pair(port: int) -> bool:
	pair_n += 1
	hb = _boot("Host%d" % pair_n, port, "user://lobby_test_host.cfg")
	gb = _boot("Guest%d" % pair_n, port, "user://lobby_test_guest.cfg")
	hb.lobby_host()
	gb.lobby_join("127.0.0.1")
	var r: bool = await until(func(): return hb.lobby and gb.lobby and hb.lobby.st["guest_in"] and gb.lobby.st["guest_in"])
	if r:
		hb.lobby.note.connect(func(t): notes["h"] = t)
		gb.lobby.note.connect(func(t): notes["g"] = t)
	return r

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

## After START: the agent side runs the game, the van side got partner_view and live CCTV frames.
func check_started(agent: Node, van_b: Node, label: String) -> void:
	ok(await until(func(): return agent.game != null and van_b.van != null and van_b.van_ui != null, 8.0),
		"%s: the agent's side runs the game, the van side built the van UI" % label)
	if agent.game == null or van_b.van == null:
		return
	ok(agent.link.is_host and not van_b.link.is_host, "%s: the authoritative game (ENet server) is on the AGENT's side" % label)
	ok(van_b.van.view == agent.game.door.partner_view, "%s: van received the run's partner_view intact" % label)
	ok(not van_b.van.view.has("plates") and not van_b.van.view.has("tray"), "%s: no agent_view data crossed the wire" % label)
	ok(await until(func(): return van_b.link.cam_rx >= 4 and van_b.van_ui.cam_frames >= 4, 8.0),
		"%s: live CCTV frames reach the van screen (%d received)" % [label, van_b.link.cam_rx])
	ok(agent.menu == null and van_b.menu == null and agent.lobby == null and van_b.lobby == null, "%s: lobby screens closed on both sides" % label)
	van_b.van.ping()
	ok(await until(func(): return agent.link.requests >= 1), "%s: van requests reach the agent's game" % label)

func run(boot: Node) -> void:
	boot_script = boot.get_script()
	for f in ["host", "guest", "menu"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://lobby_test_%s.cfg" % f))

	print("--- 1. main menu")
	var mb := _boot("Menu", 24699, "user://lobby_test_menu.cfg")
	mb._main_menu()
	await frames(2)
	ok(mb.menu != null and mb.menu.pages["main"].visible, "main menu shows")
	ok(mb.menu.ip_edit != null and mb.menu.ip_edit.text != "", "JOIN LOBBY has an IP field (default %s)" % mb.menu.ip_edit.text)
	mb.shutdown()
	mb.get_parent().queue_free()

	print("--- 2. host a lobby, guest joins (127.0.0.1)")
	ok(await pair(24700), "guest joined the host's lobby; both see the guest slot filled")
	ok(gb.cfg_get("last_ip", "") == "127.0.0.1", "the joined IP is remembered (user:// config)")
	ok(hb.menu.addr_lbl.text.ends_with(": 24700") and hb.menu.addr_lbl.text != "", "host shows its address + port big (%s)" % hb.menu.addr_lbl.text)
	ok(hb.lobby.st["names"] == ["Player 1", "Player 2"], "default names Player 1 / Player 2")

	print("--- 3. names sync")
	gb.lobby.act("name", "Bravo")
	hb.lobby.act("name", "Alpha ")
	ok(await until(func(): return hb.lobby.st["names"] == ["Alpha", "Bravo"] and gb.lobby.st["names"] == ["Alpha", "Bravo"]), "names sync both ways (Alpha / Bravo)")
	await frames(2)
	ok(gb.menu.slot_name[0].text == "Alpha" and hb.menu.slot_name[1].text == "Bravo", "each screen shows the other player's name")

	print("--- 4. character cards")
	hb.lobby.act("claim", "agent")
	ok(await until(func(): return gb.lobby.st["roles"][0] == "agent"), "host claims AGENT; the guest sees it")
	gb.lobby.act("claim", "agent")
	ok(await until(func(): return notes["g"] != "") and gb.lobby.st["roles"] == ["agent", ""], "guest's claim of the same card is rejected (\"%s\")" % notes["g"])
	gb.lobby.act("ready", true)
	ok(await until(func(): return notes["g"].begins_with("Pick")) and not hb.lobby.st["ready"][1], "READY without a card is refused")
	gb.lobby.act("claim", "van")
	ok(await until(func(): return hb.lobby.st["roles"] == ["agent", "van"]), "guest claims VAN")
	ok(not hb.lobby.can_start() and hb.menu.start_btn.disabled, "START disabled until both are ready")
	hb.lobby.act("ready", true)
	gb.lobby.act("ready", true)
	ok(await until(func(): return hb.lobby.can_start() and gb.lobby.can_start()), "both ready: both screens agree START is allowed")
	await frames(1)
	ok(not hb.menu.start_btn.disabled and not gb.menu.start_btn.visible, "START enabled on the host only")
	gb.lobby.act("claim", "van")       # let go of the card -> not ready any more
	ok(await until(func(): return hb.lobby.st["roles"][1] == "" and not hb.lobby.st["ready"][1] and not hb.lobby.can_start()), "letting go of a card clears READY, START off again")
	gb.lobby.act("claim", "van")
	gb.lobby.act("ready", true)
	ok(await until(func(): return hb.lobby.can_start()), "re-claimed + ready")

	print("--- 5. START, normal roles (host = AGENT)")
	hb.lobby_start()
	await check_started(hb, gb, "normal")
	await unpair()

	print("--- 6. leave / rejoin")
	ok(await pair(24710), "new lobby")
	gb.lobby_leave()
	ok(await until(func(): return not hb.lobby.st["guest_in"]), "guest leaves: host's lobby notices")
	await frames(1)
	ok(hb.menu.slot_state[1].text == "waiting…" and gb.menu.pages["main"].visible, "host's guest slot shows \"waiting…\"; guest is back at the main menu")
	gb.lobby_join("127.0.0.1")
	ok(await until(func(): return hb.lobby.st["guest_in"] and gb.lobby and gb.lobby.st["guest_in"]), "guest rejoins")

	print("--- 7. START, swapped roles (host = VAN, guest = AGENT)")
	ok(await claim_ready("van", "agent"), "host claims VAN, guest claims AGENT, both ready")
	hb.lobby_start()
	await frames(1)
	ok(hb.menu and hb.menu.pages["wait"].visible and hb.menu.wait_lbl.text.begins_with("Swapping roles"), "host shows \"Swapping roles…\"")
	await check_started(gb, hb, "swapped")
	ok(gb.link and gb.link.multiplayer.multiplayer_peer is ENetMultiplayerPeer, "guest now hosts the game on port %d" % (24710 + 1))
	await unpair()

	print("--- 8. swap fails: the guest can't open the swap port")
	ok(await pair(24720), "new lobby")
	var blocker := ENetMultiplayerPeer.new()
	ok(blocker.create_server(24721, 1) == OK, "(test) something else holds port 24721")
	ok(await claim_ready("van", "agent"), "VAN / AGENT, both ready")
	hb.lobby_start()
	ok(await until(func(): return hb.lobby and hb.lobby.phase == "lobby" and hb.menu.pages["lobby"].visible and hb.menu.note_lbl.text.begins_with("Role swap failed")),
		"host back in the lobby with a clear message (\"%s\")" % (hb.menu.note_lbl.text if hb.menu else ""))
	ok(await until(func(): return gb.lobby and gb.lobby.phase == "lobby" and gb.menu.pages["lobby"].visible and gb.menu.note_lbl.text.begins_with("Role swap failed")), "guest back in the lobby with a clear message")
	ok(hb.lobby.st["guest_in"] and not hb.lobby.st["ready"][0] and not hb.lobby.st["ready"][1], "still connected, READY cleared")
	blocker.close()
	await unpair()

	print("--- 9. swap fails: the van can't reach the agent's PC")
	ok(await pair(24730), "new lobby")
	hb.swap_wait = 1.5
	gb.swap_wait = 1.5
	hb.swap_join_port = 24739          # (test) nobody listens there = firewall
	ok(await claim_ready("van", "agent"), "VAN / AGENT, both ready")
	hb.lobby_start()
	ok(await until(func(): return gb.link and gb.link.is_host and gb.menu.wait_lbl.text.begins_with("Swapping roles")), "guest opened its server and waits for the van")
	ok(await until(func(): return hb.lobby and hb.menu and hb.menu.note_lbl.text.begins_with("Role swap failed"), 6.0), "host times out -> back in its lobby with a message")
	ok(await until(func(): return gb.lobby and hb.lobby.st["guest_in"] and gb.lobby.st["guest_in"] and gb.menu.note_lbl.text.begins_with("Role swap failed"), 10.0),
		"guest times out -> rejoins the host's lobby with a message")
	ok(gb.game == null and hb.van == null, "no half-started game left behind")
	await unpair()

	print("LOBBY TEST: %d PASS / %d FAIL" % [passes, fails])
	print("LOBBY TEST: ALL PASS" if fails == 0 else "LOBBY TEST: FAILURES")
	get_tree().quit(0 if fails == 0 else 1)
