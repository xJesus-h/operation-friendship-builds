# Brief for Opus (Pro Claude) — Muse's Blender props for Operation Friendship Mission 1

Hey, Muse's 8 Blender props are up on GitHub — branch `muse-blender-props` in `xJesus-h/operation-friendship-builds`. The `.blend` files are in `blender/blend/` and the `.glb` files in `blender/glb/`, same folders as yours.

The 8 are:
- `crate_ammo` — closed olive-green ammo crate, stencil band, latches, handle (184 tris, 0.9 × 0.5 × 0.5 m)
- `crate_ammo_open` — same crate, lid knocked half off, 3 shells inside (244 tris)
- `debris_pack` — 10 loose pieces: broken planks, bent metal sheet, 3 concrete chunks, snapped pipe end, spread over ~2 × 2 m (208 tris)
- `cable_tray` — 3 m ceiling cable tray, 4 sagging black cables, 2 hanger brackets (1,236 tris)
- `wall_pipes` — two thin pipes (0.06 m radius) running 3 m along a wall, clamps, one valve wheel (1,192 tris)
- `fire_extinguisher` — red extinguisher on a wall bracket, hose + nozzle (716 tris)
- `floor_drain` — square floor grate, 0.5 m, dark hole (128 tris)
- `bucket_mop` — dented metal bucket, tipped over, and a mop (384 tris)

All low poly, flat colours only, no image textures, under 1,500 tris each, metres, origin at base centre.

## Please do
Drop them into the V5e room and re-run the 120 tests.

## Two notes
1. `cable_tray` hangs below its origin — the origin is the ceiling mount point, so mount it at ceiling height.
2. One concrete-chunk corner in `debris_pack` sits about 4 mm below the floor — that's meant to read as half-buried rubble, leave it.

Your Blender files are in the same place now too — `blender/blend/` and `blender/glb/` on main, 12 props plus the soldier. Nice work on those.

Let me know once the props are in and the tests are green.
