# Mission 1 — Blender files

Every prop and the soldier, as editable `.blend` files plus the `.glb` the game loads.
Open the `.blend` in Blender 4.x or 5.x (free). After changing one, export it as glTF 2.0 `.glb`
(+Y Up, Apply Modifiers) with the same name and send it back through Tyrone.

- `build_props.py` rebuilds all of them from code: `blender -b -P build_props.py -- <output folder>`
- Flat colours only: Godot turns each material into cel shading + black outline. Material names matter
  (e.g. `vent_colour` is the vent's ID ring, anything with `glow` lights up).

| File | What |
|---|---|
| soldier_body | full-body soldier, 16 joints (used in the real-time intro) |
| fp_arm | first-person arm + fingerless glove parts (hung on the hand rig) |
| legs_kit | first-person legs: trousers, knee pads, boots |
| vent_round / vent_square / vent_octagon | the three vent prototypes (nine vents are copies of these) |
| duct_run | plain overhead duct run |
| burst_pipe | the pipe that pins the agent |
| lockers, debris_crate, fuse_alarm, danger_sign | room props |

## Muse's props (added by Muse, Blender 4.2.3)

Same rules: low poly, flat colours only, metres, origin at base centre.
`.blend` in `blend/`, `.glb` in `glb/`, same names as Opus's files.

| File | What | Triangles | Size |
|---|---|---|---|
| crate_ammo | closed olive-green ammo crate, stencil band, latches, handle | 184 | 0.9 x 0.5 x 0.5 m |
| crate_ammo_open | same crate, lid knocked half off, 3 shells inside | 244 | 1.19 x 0.91 x 0.82 m (footprint wider by design) |
| debris_pack | 10 loose pieces: 3 planks, bent metal sheet, 3 concrete chunks, snapped pipe end | 208 | spread ~1.76 x 1.70 m |
| cable_tray | 3 m ceiling cable tray, 4 sagging cables, 2 hanger brackets | 1236 | 3.0 m long |
| wall_pipes | 2 pipes (r 0.06 m) along a wall, 6 clamps, valve wheel | 1192 | 3.0 m long |
| fire_extinguisher | red extinguisher on a wall bracket, hose + nozzle | 716 | 0.23 x 0.20 x 0.58 m |
| floor_drain | square floor grate, dark hole, 5 bars | 128 | 0.52 x 0.52 m |
| bucket_mop | dented metal bucket tipped over, leaning mop | 384 | 0.87 x 0.62 x 1.09 m |

Notes for Opus:
- `cable_tray` hangs BELOW its origin by design — the origin is the ceiling mount point, so mount it at ceiling height (it hangs 0.21 m below the origin).
- `debris_pack`: one concrete-chunk corner sits ~4 mm below floor level — reads as half-buried rubble, leave it.
- All 8 verified: every `.glb` re-imported into Blender and imported cleanly into Godot 4.7 headless.
