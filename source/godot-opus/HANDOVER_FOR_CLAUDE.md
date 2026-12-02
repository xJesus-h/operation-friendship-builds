# Operation Friendship — handover for the next Claude (from Opus 5.5, 2 Dec 2026)

You are picking up **Mission 1 "Wake Up"** of Tyrone's game. This file is the whole picture: what the game
is, where everything is, how to build and test it, what is done, what is next, and the rules. The longer
running log of every pass is `HANDOVER_TO_OPUS.md` in the project folder (newest notes at the bottom).

## Who / rules (do not break)
- **Tyrone** (goes by "Jesus", GitHub `xJesus-h`) is the owner. He relays messages to and from **Muse**
  (another AI that reviews builds and makes simple Blender props). Do not contact Muse directly.
- **Cheap first:** minimal tokens, free tools only, **no spending**, no paid assets (do not buy the paid
  versions of any asset pack).
- Work autonomously; ask Tyrone before merges, deploys, payments. Say clearly what is DONE vs PLANNED.
- Never show or commit secrets/keys. Tyrone can't type passwords into a console himself.
- Repo `xJesus-h/operation-friendship-builds` is **private**. Push work to a branch, then merge through a
  pull request (this session type could not create PRs/releases by API; merging was done in Tyrone's
  Chrome with his OK).

## The game
Two-player asymmetric co-op puzzle (Operation: Tango / Keep Talking style, our own design). Godot **4.7**,
cel-shaded low-poly 3D, first-person field agent + a van operator on CCTV/computer (real second human,
no AI voice). Six missions planned; **only Mission 1 is in scope.** Right now the operator is a scripted
bot (`scripts/partner_bot.gd`) that only sees `partner_view` data; the real van player comes later.

Mission 1 flow (keep it): real-time intro → pinned under pipe (hold E) → **nine vents**, shut the burst
one (keys 1–9) → elevator: side door, crawl/jump/shimmy route to the crowbar, hold E to jam → living door
Simon Says (16 plates, random 6-symbol sequence) → two-key mosaic → whiteout "LAST WEEK". Timer 5:00.

## Where things are
- **Source:** `source/godot-opus/` in the builds repo (this handover sits next to it). Godot project root.
- **Builds:** `v4/`, `v5c/`, `v5d/`, `v5e/`, `v5g/` in the repo (Windows zip + web zip each).
- **Blender:** `blender/blend/*.blend`, `blender/glb/*.glb`, `blender/build_props.py` (also inside the
  source at `art/blender/` and `art/props/`). Muse's 8 props came from branch `muse-blender-props` (PR #6,
  still open — Tyrone decides).
- **itch.io:** https://xjesus.itch.io/operation-friendship (Restricted). HTML upload of the web zip,
  1280×720, "played in the browser" ticked. Tyrone uploads the zip himself (the Chrome tool caps uploads
  at 3.8 MB); updating needs: delete old zip, upload new, tick browser, Save.

## Key files (in the source)
| File | What |
|---|---|
| `scripts/game.gd` | State machine + all rules; `tick(delta)` is the only clock. States incl. `CUTSCENE` (last in enum). |
| `scripts/world.gd` | Room geometry, props (`prop()` loads a .glb and cel-shades it), nine vents (`vent_info`), fires, water, walkable rects, crawl route consts. |
| `scripts/cutscene.gd` | Real-time intro: poses the 16-joint soldier, camera shots, pipe fall, glide into first person. |
| `scripts/hands.gd` | First-person hand rig; parts come from `fp_arm.glb`. Poses table at the top. |
| `scripts/door_data.gd`, `door_panel.gd`, `symbol_plate.gd` | Door + mosaic data (agent/partner split) and the 2D panel. |
| `scripts/partner_bot.gd` | Every partner line. |
| `scripts/autotest.gd` | The auto-test (120 checks). |
| `scripts/boot.gd` | Boot + dev screenshot tools (`--shots`, `--v5shots`, `--cutshots`, `--corridorshots`, `--handshots`, `--routeshots`, `--artshots`). |
| `shaders/` | water, flame, smoke, wall (painted from cutscene crops), prop_paint (triplanar painting). |
| `art/tex/` | Crops of the cutscene frames used as paint (wall, ceiling, floor, duct, pipe_rust, lockers, sign). |

## Build + test (Linux, headless)
```
G=Godot_v4.7-stable_linux.x86_64          # from github.com/godotengine/godot/releases (4.7-stable)
$G --headless --path . --import            # after adding/changing .glb files
$G --headless --path . -- --poc-test       # auto-test, expect "FABLE TEST: ALL PASS" (120 PASS)
xvfb-run -a $G --rendering-driver opengl3 --path . -- --v5shots   # screenshots -> build/shot_*.png
$G --headless --path . --export-release "Windows Desktop" build/win/operation-friendship-m1.exe
$G --headless --path . --export-release "Web" build/web/index.html
```
Export templates: `Godot_v4.7-stable_export_templates.tpz` → `~/.local/share/godot/export_templates/4.7.stable/`
(only `windows_release_x86_64.exe`, `linux_release.x86_64`, `web_*` are needed). Always also export Linux
and run the auto-test inside the exported binary. Put a timeout on test runs: a script compile error makes
the test hang instead of failing.

## Blender pipeline
- Blender 5.3 (free) from download.blender.org. `blender -b -P art/blender/build_props.py -- <out>` rebuilds
  every prop (.blend + .glb). Copy `.glb` → `art/props/`, `.blend` → `art/blender/blends/` (`.gdignore`d,
  excluded from export).
- **Flat colours only.** Godot's `world._toonify()` turns each material into toon + black outline and
  converts colours back from sRGB. Material names matter: `PROP_TEX` in world.gd paints some names with
  cutscene crops (`duct_teal`, `pipe_rust`, `locker_blue`, `rust_dark`…); `glow` in a name = emissive;
  `vent_colour` / `ring` = recoloured per vent; `stencil` = pale text.
- Muse's free-asset shortlist: `blender/free-blender-assets-shortlist.md` on her branch (Kenney Factory /
  Space Station kits first, CC0). Most packs colour from a texture atlas, so reuse means recolouring to flat
  materials — worth it for big modular pieces (corridor shells, Mission 2), not for small props.

## State at handover — DONE
- V2–V4: door call-outs fixed, water risk + drowning, partner lines, hands, 16-symbol door, random
  sequence, two-key mosaic, crawl/jump/shimmy route, cutscene → gameplay handover, art pass, Godot 4.7.
- **V5 (Blender rebuild, priority #1, in progress):**
  - Pipe room props modelled in Blender and painted with the cutscene's own artwork (walls/duct/pipe/lockers/signs).
  - **Nine vents** from 3 prototypes (round/square/octagon) × 3 ring colours (yellow/green/white), numbers 1–9
    stencilled on 3 duct runs; burst vent random each run, water pours from it, partner reads it off the
    fault log by number + colour + shape. Keys 1–9.
  - Soldier: first-person arms (fingerless gloves, patch, knee pads, boots) and a **full-body 16-joint
    soldier** (vest, pouches, radio, patch).
  - **Real-time intro** in the real room with the same models (video retired): walk-in → main bursts →
    pipe falls and pins him → last-frame angle → camera glides into the first-person camera (no cut).
  - Muse's 8 props placed (pipe room + corridor).
  - **Corridor pass (V5g):** detailed elevator door model (door panels = `world.elev_doors`), lockers,
    crates, debris, wall pipes, cable trays, alarm + fuse box, signs; walls painted from the cutscene.
- Auto-test **120 PASS / 0 FAIL** (editor + exported binary).

## NEXT (in Tyrone's order) — PLANNED, not started
1. **Tyrone approves the pipe room** (he is judging it against the cutscene frame — send side-by-sides).
2. **Layout rebuild** (handover step 2): stations still sit where the old 24×10 m layout put them (side
   door x 13.6, crawl route, elevator x 18, living door x 23.85). Re-lay from the cutscene, update
   `world.walkable()`, all `POS_*`, the route consts and the auto-test positions; route must stay < 45 s.
3. **Living door in 3D:** glowing teal Mayan door with the 16 plates on it, hands pressing them (replace
   the 2D `door_panel`), then the mosaic on the same door. Keep `door_data` split + all door tests.
4. **Sound and cues only** (free CC0 / self-generated, buses master/effects/voice/ambience, M = mute,
   saved volume, list every file + licence). Cue list is in Tyrone's V5 handover (alarm, water, burst crash,
   elevator ding/groan, crowbar clunk + banging, plate click/buzz, door rumble, mosaic click/thunk, timer
   tick + low-time pulse, drowning heartbeat + gasp). No music, no voice acting.
5. Later, only when Tyrone says: van operator build join (nine-vent map with pressure/steam/fault log,
   cameras, elevator hack, door/mosaic), Mission 2.

## V6 co-op (branch v6-coop, 3 Dec 2026) — DONE, not yet played by humans
- Every beat needs both players. `door_data.gd` deals agent_view (physical) / partner_view (data) for all beats:
  vents (serials stencilled in the room vs telemetry by serial only, 3 extra lines from other rooms, one a
  lookalike twin of the burst serial; steam hides the burst vent), lift (floor sign + 12 tagged breakers inside
  vs sticky note: digit order, the van's digit, which tag to count; the van keys the code, then keeps the lift
  brake in the green while the agent crawls — the route past the duct freezes when it slips), door (16 plates,
  two lookalike families of 8, shuffled + randomly turned; wrong plate restarts the sequence, −10 s), mosaic
  (one of 8 pictures, 4×3 frame, 6 random empty holes; the van has the picture + glyph key).
- `game.gd` is the host and the only judge: `van_request()` (digit / hold / ping / call / restart), `snapshot()`.
- `net.gd` (ENet, port 24680): partner_view + 10 Hz snapshots to the van, requests to the host.
- Menu (`menu_ui.gd`, branch v6-lobby): PLAY TOGETHER -> HOST LOBBY / JOIN LOBBY (IP field, last IP kept in
  user://settings.cfg with the player name) · PLAY SOLO -> agent (`partner_bot.gd`, acts only via `van_request`) /
  van (`sim_agent.gd` + hidden local host) · QUIT. LOBBY (`lobby.gd`, host-owned state synced over the same ENet
  link, port 24680): host address shown big, two named slots, two character cards with live cel turntables
  (click to claim, no double claims), READY each, START (host) when both claimed + ready. The game always runs
  on the AGENT's PC: if the host took VAN, START swaps — the guest opens a server on 24681, the host re-joins
  it; any failure puts both back in the lobby with a message. CLI unchanged: `-- --host`, `-- --join=IP`, `-- --van`.
- Tests: `--poc-test` (agent, 142), `--van-test` (solo van, 102), `--net-test` (host + van over ENet in one
  process, 38), `--lobby-test` (two real Boots over ENet: lobby, names, cards, ready, START normal + swapped,
  CCTV after start, leave/rejoin, both swap failures, 50). Dev: `--lobbyshots` (xvfb) saves build/shot_lobby_*.png. Sound cues are still caption placeholders; PING is 3 per side per run.

## Open questions with Tyrone
- Should each of the nine vents also get a spoken radio name? (`vent_info` has room for a `name` field.)
- Repo access for Muse: invite her account or make the builds repo public?
- Muse's PR #6: merge or not.

## Honest gaps (say these, don't hide them)
- Look: low-poly flat colour vs the cutscene's painterly art; painted crops repeat up close; the soldier
  is blocky; the pinned intro shot is close to, not identical to, the video's last frame.
- No human has played V5 yet — only the auto-test and screenshots. The Windows .exe is exported but only
  the Linux build of the same pack has been run here.
