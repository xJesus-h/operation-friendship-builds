# Handover to Opus 5.5 — Mission 1 foundation
**Opus account: Pro (tyrone.rose97@gmail.com), NOT Team — switched 2 Dec 2026 at Tyrone's instruction.** Tyrone passes this handover to Opus himself; Muse does not contact Claude directly for Operation Friendship.

State at handover: all four steps of `../fable-foundation-prompt.md` are built and the
auto-test passes (67 checks) headless and in the exported Linux binary. Nothing is
half-done. Nothing has been played by a human. Built on Godot 4.3, not 4.7.

## Files
| File | What it is |
|---|---|
| `project.godot`, `scenes/main.tscn` | Project; the scene is one `Boot` node. Everything else is built in code. |
| `scripts/boot.gd` | Owns the `Game` node. `restart()` frees it and makes a new one. Handles `--poc-test` and `--shots`. |
| `scripts/game.gd` | State machine and all rules. `tick(delta)` is the only time source. |
| `scripts/world.gd` | Geometry, lights, materials (`mat`, `box`, `cyl`), `walkable()` rectangles, station positions `POS_*`. |
| `scripts/hud.gd` | HUD labels, hold ring, hack bar, fade/white rects, big centre text. |
| `scripts/hands.gd` | Two box hands on the camera, pose table `POSES`. |
| `scripts/door_data.gd` | Symbol set, the deal, `agent_view` / `partner_view`, `check_plate`, `check_mosaic`. |
| `scripts/partner_bot.gd` | Every partner line (exact brief text) and the door call-outs. Only reader of `partner_view`. |
| `scripts/door_panel.gd` | 2D close-up: 15 plate buttons, then mosaic slots and pieces. Emits signals only. |
| `scripts/symbol_plate.gd` | Procedural drawing of all symbols and the mosaic picture. |
| `scripts/autotest.gd` | The headless test. |
| `export_presets.cfg` | Linux (exported, tested) and Windows Desktop (not run). Output in `build/`. |

## States
`INTRO → PIPE → VENTS → ELEVATOR → DOOR_WALK → DOOR → MOSAIC → WHITEOUT → COMPLETE`,
and `FAILED` from any playing state when `time_left` hits 0. Tuning constants are at the
top of `game.gd`. Time bonuses: +30 at vent 2, at the jam, and at door open.

## Door logic (Simon Says)
- `DoorData.deal(rng)` builds two dictionaries:
  - `agent_view = {plates: [15 symbol ids, shuffled], tray: [6 picture cells, shuffled]}`
  - `partner_view = {sequence: [6 ids], mosaic_solution: {piece: slot}}`
- `door_panel` is given `agent_view` only. `partner_bot` is given `partner_view` only.
  `game.press_plate(idx)` asks `door.check_plate(door_step, idx)`. For two players, send
  `partner_view` to the van client and keep the checks on the host.
- Sequence is the constant `SEQUENCE`: Squinty Moustache, Tentacles Down, Striped Planet,
  Three Eyes, Spiral Eye two dots, UFO Disc. Call-out text is each symbol's string in
  `SYMBOLS`; the first four join into the brief's exact line.
- Right plate: `door_step += 1`. Wrong plate: −10 s, flicker, `DOOR_WRONG` line,
  `door_step` unchanged. Pressing an earlier, already-used plate counts as wrong.
- The call-out alternates two lines over `LOOP_PERIOD` (16 s). `door_loops` counts loops;
  a missed loop has no consequence.
- Step 6: `door_open`, +30 s, plates glow, 1.5 s later state `MOSAIC`.
- 16 symbols are defined, 15 dealt; one random non-sequence, non-lookalike symbol is
  benched per run (`NEVER_BENCH` protects Wide Eyes, Tentacles Up, plain Spiral).

## Mosaic logic
- The picture (`symbol_plate.draw_mosaic`, 330x220) is cut 3x2. Piece A–F = tray index;
  `tray[i]` is the cell it shows; the correct slot is that cell.
- Click piece, click slot → `game.place_mosaic(piece, slot)`. Caption shows the agent's
  read-back, bot answers from `partner_view.mosaic_solution`. Right: piece locks.
  Wrong: refused, no penalty. Six locked → `WHITEOUT`.
- Weak spot: the agent can see the picture fragments, so he can solve it alone. The
  partner only confirms. It is not yet a real split-information puzzle.
- Whiteout: 1.5 s fade to white, text at 2.5 s, complete line at 5.5 s. Timer is frozen.

## Playtest — Tyrone, 2 Dec 2026 (Windows build, first human playthrough)
Verdict: "amazing first draft… very, very, very good solid start."
Fixes, in priority order:
1. **Door call-outs loop wrong:** when the player needs the 6th button, the partner keeps repeating the 1st button. Call-outs must advance with `door_step` — say the *next* symbol, not restart the sequence.
2. **Water has no risk:** nothing pours out, no rising-water threat. Add visible pouring water + a real risk (rising water / drowning pressure) in Beat 1.
3. **CCTV partner lines need punch:** the cutscene / partner speech was good but flat ("eh"). Rewrite for tension and urgency, especially the wake-up and door beats.
4. **Hands:** present but unremarkable — improve hand poses / feel when lifting, gripping, pressing.
- Windows export now RUN: `build/operation-friendship-m1-fable.exe` (81 MB) + `.pck`, zipped 29 MB, played by Tyrone 2 Dec 2026. Update "Untested" above: human playthrough DONE, Windows export DONE.

## Untested
- Godot 4.7. Mouse capture/release around the door panel (headless skips mouse mode).
- Mouse capture/release around the door panel (headless skips mouse mode).
- Walking through the side doorway by keys (test teleports; `walkable()` is checked).
- Window sizes other than 1280x720 (HUD uses fixed positions, stretch = canvas_items).

## Next 3 things
1. **Play it once with a display** from wake to LAST WEEK. Fix what the test cannot see:
   doorway width, hand poses, prompt distances, door timing. Then open it in 4.7 and
   run the Windows export.
2. **Settle the door with the designer, then make it real**: 15 vs 16 symbols; randomise
   `SEQUENCE` (call-outs already come from data, the lookalike "not X" text needs a
   per-symbol decoy field); decide what a missed loop does; make the mosaic need the
   partner (e.g. only he sees the finished picture, pieces are face-down glyphs).
3. **Put the symbols in the world and add the van side**: draw plates on the 3D door
   (SubViewport texture or mesh decals) with the hands pressing them, then a second
   viewport/screen that shows `partner_view` — the first step toward two players.

## Opus 5.5 session — 2 Dec 2026 (Pro account)
DONE (auto-test 77 PASS / 0 FAIL: Godot 4.3 headless, Godot 4.7 headless, and the exported 4.7 Linux binary):
1. **Door call-outs fixed.** `partner_bot.door_call(step)` always names the symbol for the step you are ON
   (+ the one after). Step 1 keeps the brief's exact line; then "YES — N down! Next: X. Then Y.";
   step 6 is "LAST ONE — X! Hit it!". A right press says the next call at once; a loop or a wrong
   press never goes back to symbol 1. Old two-halves `door_calls()` removed.
2. **Water risk.** Three columns of water pour from a split main in the ceiling (`world.pours/drops/splashes`,
   `animate_pour`). Level rises 0.015 m/s in PIPE + VENTS; each wrong vent surges +0.12 m. Water over your
   mouth (0.62 m pinned, 1.4 m standing) drains a 6 s BREATH bar (top right) with a blue screen tint;
   breath 0 = "YOU DROWNED". Pinned and doing nothing drowns at ~27 s. Partner warns before it gets you.
   Right vent: pouring stops, water drains. Tuning: `WATER_*`, `MOUTH_*`, `BREATH_T` in game.gd.
3. **Partner lines rewritten** for urgency (all constants in partner_bot.gd), plus new
   WATER_PINNED, WATER_STANDING, DOOR_OPEN.
4. **Hands rebuilt.** Sleeve + cuff, palm, knuckles, 4 two-joint fingers, two-joint thumb, separate index.
   Poses: idle, ready, push (palms flat on the pipe, trembling), lift (rises + shakes with effort while
   holding E), heave (crowbar jam, pulls down), crowbar (left hand on the bar), point (door — index
   out, presses with a jab), pinch (mosaic). Breathing sway, walk bob. Dev tool: `-- --handshots`.
- Project now 4.7 (`config/features` 4.7). Windows export done with 4.7 templates.
- New auto-test checks: pouring + rising, wrong-vent surge, pouring stops, call-out on step 3, after a
  loop, on step 6; section 7 = drown if never lifting, standing buys time.

NOT DONE / still open: nobody has played this build with a display yet (only screenshots under xvfb);
the door decisions (15 vs 16 symbols, random sequence, mosaic needing the partner) wait for Tyrone.

## Opus 5.5 — door + mosaic decisions (Tyrone: "go with those 3, make mosaic more co-op intensive")
DONE (auto-test 82 PASS / 0 FAIL, 11 runs with random deals, Godot 4.7 + exported binary):
1. **16 symbols, 4 x 4.** All 16 are on the door every run; nothing is benched. 3D door has 16 plates.
2. **Random sequence per run** (6 distinct of 16). `SYMBOLS[id] = {name, decoy}`; `DoorData.call_text(id)`
   gives "Name — not Decoy" (e.g. "Squinty Moustache — not Wide Eyes"). The brief's fixed line is gone.
3. **Mosaic is now a two-key puzzle** — neither player can finish it alone:
   - Agent: 6 face-down pieces showing only a coloured glyph (10-glyph pool in same-colour lookalike
     pairs: red triangle/diamond, blue circle/ring, green square/cross, yellow star/arrow,
     purple wave/zigzag), and the frame, whose slots show faint outlines of the picture.
   - Partner: `piece_key` glyph -> picture part ("the UFO", "the alien's head"…). He never knows the
     frame layout, so he can only name WHAT it is; the agent finds WHERE.
   - Loop: agent picks up a piece (= reads the glyph out) -> partner names the part -> agent places it.
     Wrong slot: -5 s, piece spits back. Right: the slot shows that part in full colour.
   - Multiplayer note: piece_key's value is the picture-cell index; the van UI must show the part's
     picture/name only, never its position.

## V3 — crowbar route: crouch / jump / shimmy (Opus 5.5, 2 Dec 2026)
DONE — auto-test 103 PASS / 0 FAIL (82 V2 checks kept + 21 new), Godot 4.7 headless x5 + exported binary.
- Route (all in `world.gd` consts): machinery room -> **crawl duct** `DUCT` (low ceiling under fallen
  pipes; walkable only crouched) -> **jump room** `JUMP_ROOM` with a hazard-striped fallen pipe
  `PIPE_BAND` wall to wall -> **shimmy gap** `GAP` between the machinery block and the back wall
  (walkable only while shimmying) -> **alcove** with the crowbar on a crate -> crowbar pries the
  **hatch** `HATCH` back into the corridor, next to the panel.
- Crouch: hold C or Ctrl. Eye 0.85, speed 1.6, hands "crouch". In the duct you can't stand: letting go
  of C = no progress + "Crouch — hold C".
- Jump: Space (INTRO: Space still skips; Enter skips too). v 4.2, g 12. Walking into the pipe = blocked.
  Airborne but feet < 0.35 m over it = stumble: −3 s, back to the run-up at x 18.9, partner line, no
  death. Hands "jump". Run-up window ~1 m.
- Shimmy: E at the gap mouth -> back to the wall (faces it), A/D only, 0.9 m/s, hands "shimmy" flat on
  the wall. W does nothing; you can't walk straight in.
- Crowbar prompt only after the shimmy (`route_crawled -> route_jumped -> route_shimmied`, each needs
  the one before). Partner lines CRAWL / JUMP / JUMP_FAIL / SHIMMY / CROWBAR in partner_bot.gd.
- Timing: the test drives the route with real inputs (incl. one deliberate stumble) in ~15.5 s.
- Elevator jam, hack bar, groans, +30 s unchanged. Door, mosaic, vents, water untouched.
- Dev tool: `-- --routeshots` (xvfb) saves build/shot_route_*.png.

## V4 — intro cutscene + cutscene art style (Opus 5.5, 2 Dec 2026)
DONE — auto-test 116 PASS / 0 FAIL (103 V3 + 13 new), Godot 4.7 headless x2 + exported Linux binary.
Checked with a display (xvfb) in the exported build: video plays at boot; after it, PIPE state, 5:00
clock starts, WAKE line.
- **Cutscene:** `res://cutscenes/mission1-intro.ogv` (Theora, 1280x720, 24 fps, 10 s, ships in the .pck).
  New state `S.CUTSCENE` (last in the enum). `game.start_cutscene()` is called by boot on every spawn
  (not in tests / dev shot tools). Any key, mouse button or pad button skips. `end_cutscene()` on skip,
  on the video's `finished` signal, or after CUT_LEN + 0.3 s as a safety net -> `_enter_pipe()`
  (timer starts here), WAKE line, camera pitched down at the pipe (CUT_PITCH), hands "push".
  The video's last frame is third-person, the game is first-person, so the last frame is held and
  cross-faded out over 0.6 s instead of a hard cut. Only the .ogv was in the package (no mp4 to compare);
  the .ogv looks clean at 720p.
- **Art pass (world.gd `_dress()`, `animate_fire()`, hands.gd):** teal walls / ceiling / floor, murky
  green water, ambient 0.7, fog 0.05, alarm 2.2 + second red light mid-corridor + red wash left /
  teal fill right, door light 2.0. Hero outlines 0.035 (`hero()`): burst pipe, living door, hands,
  crowbar. Burst pipe now thick and rusty with flanges, bolts and rust patches at (3.25, 0.4, 0) r 0.30
  (was 3.1 / 0.55 / r 0.18). Ceiling main has flanges + valve wheel. Blue VENT 1/2/3 duct with round fans.
  West wall doorway (blue frame, blocked entry with rubble, fuse box, red lamp), PIPELINE stencils,
  3 DANGER signs, lockers, crates, ceiling cables, grime band, rust drips. Fire: triangle flame
  billboards flickering + rising embers (corridor fire and a new fire in the main room, left side,
  as in the video). Water: pour emission 0.9, splash pulse 0.6, expanding ripple rings.
  Hands: olive sleeves with a patch, cuff strap + buckle, fingerless gloves (glove palm/finger bases,
  bare fingertips).
- Dev tool: `-- --artshots` saves build/shot_art_*.png from the h_01 / h_03 / h_04 spots.
- Still differs from the frames: no textures/painterly grime (flat colour only), no visible soldier
  body in first person (vest, ammo, radio, knee pads aren't in view), the pinned view is dominated
  by the top of the pipe, flames are flat triangles not painted fire, smoke is still flat quads.
- Not done: the brief's "open a PR against the deploy branch" — there is no repo for this project
  and Tyrone's standing rule is no GitHub push without asking.

## V5 pass 1 — pipe room matched to the cutscene's last frame (Opus 5.5, 2 Dec 2026)
DONE — auto-test 116 PASS / 0 FAIL (Godot 4.7 headless + exported binary). Pipe room only; corridor and
door are the next passes (Muse's order of work). Gameplay rules, timer, route, door, mosaic unchanged.
- **Blender 5.3** (free) builds the props from `art/blender/build_props.py`
  (`blender -b -P art/blender/build_props.py -- <out>`). Editable `.blend` per prop in `art/blender/blends/`
  (folder has `.gdignore`, excluded from export). `.glb` in `art/props/`: duct_run, burst_pipe, lockers,
  debris_crate, fuse_alarm, danger_sign, legs_kit. Godot's `world.prop()` loads a .glb and converts its
  flat colours to toon + black outline (`_toonify`, colours converted back from sRGB).
- Re-laid from the frame: VENT 1/2/3 duct across the room overhead at x 4.3 (left->right, stencils on the
  metal, grilles with status lamps = `world.vents`); burst pipe angled across the legs (`PIPE_POS`
  3.15, 0.4, -0.5, yaw 0.45, flange right); lockers back-left with one door ajar; fire + smoke by the
  lockers, small flames right; broken crates/debris; fuse box + red alarm lamp + DANGER/PIPELINE signs on
  the left wall, DANGER sign right; first-person legs with knee pads + boots while pinned;
  OPERATION FRIENDSHIP sleeve patch.
- Shaders (`shaders/`): water (two-tone cel, moving ripples, glints, fresnel), flame (y-billboard,
  noise, hard red/orange/yellow bands), smoke (rising cel puffs), wall (grime patches, waterline,
  rust streaks, scuffs on every teal wall/floor/ceiling). Shadowed red alarm lamp left + teal right,
  fire lights that move and flicker.
- Dev tool: `-- --v5shots` (xvfb) -> build/shot_v5_*.png.
- NOT done: full mission layout rebuild (stations still where V4 had them), corridor pass, 3D living door,
  hand models from Blender (hands are still the jointed box rig, now with gloves + patch).
- **V5b — painted with the cutscene's own artwork:** crops of the video frames in `art/tex/` (wall plaster
  + teal waterline, ceiling, wet floor, duct metal, pipe rust, lockers, the DANGER/PIPELINE sign).
  Walls/floor/ceiling: `shaders/wall.gdshader` maps the crop by world position (whole wall height = whole
  crop, mirrored tiling). Props: `shaders/prop_paint.gdshader` (world triplanar, keeps the black outline
  pass) chosen by Blender material name in `world.PROP_TEX`. Signs are quads with the real sign art.
  Painted surfaces carry the video's baked light (albedo 0.75 + emission 0.3).
- **V5c — nine vents (Tyrone's decision 1):** three Blender prototypes `vent_round`, `vent_square`,
  `vent_octagon` (+ plain `duct_run`). Three duct runs overhead at x 3.4 / 5.4 / 7.4, vents at z -1.6 / 0 / 1.6,
  numbered 1-9 nearest row first, left->right. ID = number (stencilled big on both duct sides) + shape +
  ring colour (yellow / green / white); a Latin square makes every shape+colour pair unique
  (`world.VENT_SHAPES`, `VENT_COLOURS`, `vent_info`). Easy to extend with a spoken radio name later
  (add a field to `vent_info`). Burst vent = `game.vent_correct`, random 1-9 each run; water pours out of
  it (`world.set_burst_vent`); the partner reads it off the fault log by number + colour + shape
  (`Bot.vent_call`). Keys 1-9. Auto-test 119 PASS (116 + 3 vent checks).
- **V5d — soldier kit, first person:** Blender `fp_arm` (olive sleeve with folds + rolled cuff + patch
  plate, glove wrist wrap with strap + buckle, bevelled glove palm with hard knuckle pad, fingerless
  glove finger bases, bare skin tips with glove rims, thumb). `hands.gd` takes each named part out of the
  model and hangs it on the existing joint rig, so every pose still works. Sleeve patch text reads
  OPERATION FRIENDSHIP. `legs_kit` rebuilt: olive cargo trousers with folds, hard knee pads with straps
  (right knee raised over the pipe, as in the video), khaki laced boots with soles, thigh pouch with rounds.
  Still to model: torso/vest, head, full body for the real-time cutscene (step 3).
- **V5e — full-body soldier + real-time intro (decisions 2 + 3):** Blender `soldier_body` with 16 joint
  empties (hips, spine, neck, head, shoulder/elbow/wrist L+R, hip/knee/ankle L+R): plate-carrier vest,
  mag pouches, rounds, radio + antenna on the left shoulder strap, OPERATION FRIENDSHIP arm patch,
  gloves, cargo trousers, knee pads, khaki boots, head with hair/stubble. `scripts/cutscene.gd` plays the
  intro in the real room with the real models (walk in -> main bursts -> pipe falls and pins him ->
  last-frame angle -> camera glides into the first-person camera, no cut). Video intro retired
  (`cutscenes/` removed). HUD hidden during the intro. Auto-test 120 PASS (video checks replaced by
  real-time intro checks). Dev tool: `-- --cutshots`.
- **V5f — Muse's 8 props in the room** (her branch `muse-blender-props`, PR #6 not merged by Opus):
  crate_ammo, crate_ammo_open, debris_pack, cable_tray x2 (origin = ceiling mount), wall_pipes,
  fire_extinguisher, floor_drain, bucket_mop — placed in `world._dress()`. Extinguisher, drain and
  bucket/mop are not in the cutscene frame, so they sit outside the intro camera's view. 120 PASS.
- **V5g — corridor pass:** Blender `elevator_door` (frame, scuffed ribbed steel door panels = `elev_doors`,
  floor indicator housing, lit call buttons, hazard threshold, rust); corridor dressed with lockers,
  ammo crates, debris, wall pipes x2, cable trays x2, fuse box + alarm, painted signs. 120 PASS.
  `HANDOVER_FOR_CLAUDE.md` written for the next Claude.
