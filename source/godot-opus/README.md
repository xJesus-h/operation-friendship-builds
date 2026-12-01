# Operation Friendship — Mission 1 "Wake Up" foundation (godot-fable)

First-person, flat-colour low-poly, hands visible, scripted text partner. Single player
stand-in for the two-player game. Built from `../fable-foundation-prompt.md`.

**Engine note:** the brief says Godot 4.7. This was built and tested on **Godot 4.3**
(`../tools/Godot_v4.3-stable_linux.x86_64`, gl_compatibility) because that is what is
installed. Nothing 4.3-only is used, but it has NOT been opened in 4.7.

## How to run
```
G=../tools/Godot_v4.3-stable_linux.x86_64
$G --path .                                   # play (needs a display; xvfb-run -a on a headless VM)
$G --headless --path . -- --poc-test          # auto-test, prints FABLE TEST: ALL PASS, exit 0
xvfb-run -a $G --path . -- --shots            # dev: saves build/shot_*.png of 4 moments
$G --headless --path . --export-release "Linux"   # -> build/operation-friendship-m1-fable.x86_64 (+ .pck)
```
Controls: WASD move, mouse look (click to capture, Esc to release), E / hold E,
1/2/3 vents, Space skips the cold open, mouse clicks on the door plates and mosaic,
R restarts (on the fail and complete screens only).

## What works (all four steps of the brief)
1. **Skeleton** — 24 m x 10 m room + corridor, flooded floor, fire glow, fog + drifting smoke
   planes, burst pipe, 3 ceiling vents, elevator, side door to machinery room, living door.
   HUD: timer, objective, partner line with "CCTV — VAN" tag, crosshair, prompt.
2. **Pipe + vents** — skippable cold open, hold E 3 s with progress ring, vent 1/3 wrong
   (−5 s, smoke puff), vent 2 right (+30 s, sprinklers stop, smoke thins, water drops).
3. **Elevator + crowbar** — side door, crowbar, hold E 2 s at the machinery panel. Partner's
   3-step hack bar only advances with the agent's work; dawdling 8 s = "groans lower".
   Clunk, banging line, +30 s, "GET TO THE DOOR".
4. **Living door** — E to touch: close-up of 15 plates. Simon Says, 6 steps, partner calls
   the order on a 16 s loop. Wrong plate = −10 s and only that step repeats. 6 right =
   +30 s, door opens, white light. Then the 6-piece mosaic: pick a piece, pick a slot,
   read-back shown, partner confirms or refuses. Then white out, a silent beat,
   **LAST WEEK**, "MISSION 1 COMPLETE — time remaining: X:XX", "Press R to play again".
- Timer 5:00; 0:00 = "MISSION FAILED / TRY AGAIN (R)".

## Test checklist (run 1 Dec 2026, Godot 4.3)
Auto-test, 67 checks, ALL PASS, exit 0 — both `--headless` in the editor binary and the
**exported Linux binary** under Xvfb:
- [x] pipe lift (hold 3 s; releasing early resets; pinned until lifted)
- [x] vent 1 wrong −5 s, vent 3 wrong −5 s, vent 2 right +30 s
- [x] elevator: side door, crowbar, 2 s jam, +30 s; hack stalls when dawdling
- [x] door: wrong symbol −10 s and resets only that step; 6 in order opens the door
- [x] mosaic: wrong placement refused, 6 right completes
- [x] white out, LAST WEEK, complete text
- [x] timer 0:00 = fail, R restarts (also R after complete)

The test calls the same functions the keys and buttons call and steps game time itself.
It teleports the agent between stations — only one short WASD/wall check is walked.

Not run: **Windows export** (preset is in `export_presets.cfg`, templates are installed,
but no export or .exe run was attempted on this VM). **No human has played it** — only
the auto-test and four screenshots in `build/`.

## Stubs and known gaps
- No audio at all. Alarm, ding, clunk, banging are on-screen captions in [brackets].
- Partner is a scripted bot. No multiplayer, no van screen.
- **Symbol count:** the brief says 15 symbols but names 16 (5 spiral + 9 alien + planet +
  UFO). All 16 are defined; each run puts 15 on the door and leaves one out at random
  (never one from the sequence or a lookalike the partner names). Needs a decision.
- The Simon Says order is fixed (so the brief's exact partner line is true); only the
  plate positions are shuffled. Missing the loop costs nothing — "press before it loops"
  is not enforced.
- Door plates and mosaic are a 2D close-up panel; the 3D door only has blank plates.
- A wrong mosaic placement has no time penalty (brief gives none).
- No collision physics: walking is clamped to rectangles. The elevator never arrives.
- Outlines are an inverted-hull trick on props and hands only; walls have none.
- Hands have five simple poses, no real reach/grab animation.
- Headless runs print `Parameter "m" is null` errors after a restart. They come from the
  headless dummy renderer and do not appear with a real renderer (Xvfb run is clean).
