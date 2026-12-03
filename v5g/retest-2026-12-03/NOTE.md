# Operation Friendship — V5g re-verify (3 Dec 2026)

DONE
- Muse's 8 props (crate_ammo, crate_ammo_open, debris_pack, cable_tray, wall_pipes, fire_extinguisher, floor_drain, bucket_mop) were already placed in the V5g room + corridor (world.gd lines ~476-494, cable_tray at ceiling 2.78 m). No code changes needed.
- Godot 4.7 headless auto-test: 120 PASS / 0 FAIL in the editor AND in the exported Linux binary ("FABLE TEST: ALL PASS").
- Windows build (.exe + .pck) and web build exported from V5g source, unchanged.

NOT DONE / BLOCKED
- V5h: not available to me (the chipanik link needs sign-in, not on GitHub). Not pushed.
- Builds: identical to v5g/ zips already on main, so only logs + this note are pushed.
- Steps 2-4 (free asset kits, 1-for-1 cutscene rebuild, new van operator model): not started this round.

NEEDS A HUMAN PLAYTEST
- Nobody has played V5 yet. Check on Windows: intro to first-person handover, crawl route feel, door Simon Says + mosaic difficulty (>30 s), drowning/breath bar, web build in a browser.
- One harmless log line: "Parameter material is null" (does not fail any test).
