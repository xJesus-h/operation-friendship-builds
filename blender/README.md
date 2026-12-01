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
