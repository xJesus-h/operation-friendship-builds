# Free, already-built Blender assets for Operation Friendship Mission 1
## Shortlist for Opus / Fable — to save Claude usage, 2 Dec 2026

Checked live on 2 Dec 2026. All FREE, $0. No packs were downloaded here — report first, as asked.

## How Opus should use any of these (standard pipeline)
1. Download from the exact URL below, unzip.
2. Import into Blender 4.x: `.blend` opens directly; `.glb` / `.gltf` via File > Import > glTF 2.0; `.fbx` via File > Import > FBX.
3. Clean up for this game: scale to metres, origin at base centre, **decimate if over ~1,500 tris**, replace PBR image textures with flat-colour materials named as in the V5 brief (`rust_dark` / `rust_light`, `wood`, `concrete`, `sheet_metal`, `glow` for lights) so Godot's cel-shading + black outline works.
4. Export: File > Export > glTF 2.0, format `.glb`, **+Y Up ticked, Apply Modifiers ticked**. Save the `.blend` too, same name as the `.glb`.
5. Keep a licence note in the repo (source URL + licence) next to any reused asset.

## Best fit first — low-poly, flat-colour friendly

### 1. Kenney — Factory Kit
- **What:** 140 assets, v3.0 (updated 1 May 2026): conveyor belts, machines, warehouse props, interior dressing. Direct Mission 1 fit: factory / basement clutter.
- **Licence:** CC0 — no attribution required (crediting Kenney appreciated).
- **Format / poly:** FBX, GLB/glTF, OBJ + PNG textures. Low-poly Kenney style, game-ready.
- **URL:** https://kenney.nl/assets/factory-kit
- **Use:** Import the `.glb` files straight into Blender, recolour flat, export `.glb` for Godot. No account, no sign-up.
- **Flag:** None. Best all-rounder for Mission 1 dressing.

### 2. Kenney — Space Station Kit
- **What:** 90 assets (released 10 Apr 2024): sci-fi interior — wall/floor sections, doors, station equipment and furniture.
- **Licence:** CC0.
- **Format / poly:** FBX, GLB/glTF, OBJ, PNG. Low-poly.
- **URL:** https://kenney.nl/assets/space-station-kit
- **Use:** Doors, panels, consoles and interior shells for the basement / Mayan-door room dressing and for Mission 2's convention centre. Same import/export pipeline as above.
- **Flag:** None. Style is clean sci-fi, so recolour rusty orange / teal to match the cutscene.

### 3. Kenney — Modular Space Kit
- **What:** 40 modular sci-fi station tiles (v1.0, 2026), animated + variations: assemble rooms/corridors from matching tiles.
- **Licence:** CC0.
- **Format / poly:** FBX, GLB/glTF, OBJ, PNG.
- **URL:** https://kenney.nl/assets/modular-space-kit
- **Use:** Corridor / room shells if Opus needs extra rooms beyond the pipe room.
- **Flag:** None.

### 4. Kenney — City Kit (Industrial)
- **What:** 25 modular factories / warehouses (v1.0, 2025): industrial buildings.
- **Licence:** CC0.
- **Format / poly:** FBX, GLB/glTF, OBJ, PNG. Low-poly.
- **URL:** https://kenney.nl/assets/city-kit-industrial
- **Use:** Exterior / warehouse shells, mainly Mission 2, or basement exterior glimpses. Less direct for Mission 1 interior.
- **Flag:** None.

### 5. Quaternius — Modular Sci-Fi MegaKit
- **What:** 270+ modular environment pieces on a grid: walls, floors, columns, doors, props, aliens. Corridors, large rooms, platforming areas.
- **Licence:** CC0 — confirmed on the pack page and at https://opengameart.org/content/modular-sci-fi-megakit
- **Format / poly:** FBX, OBJ, glTF in the free Standard download. Low-poly.
- **URL:** https://quaternius.com/packs/modularscifimegakit.html
- **Mirror (no JS, name-your-price, $0 ok):** https://quaternius.itch.io/modular-sci-fi-megakit
- **Use:** The modular interior backbone — doors, wall/floor/ceiling tiles, columns. Import glTF into Blender, recolour, export .glb.
- **Flag:** ⚠️ Only 60–70% of the pack is the free tier (~150–190 pieces); the rest + the Godot/Unity/Unreal Source version with .blend files and custom shaders is paid (Patreon). The free tier is still plenty for Mission 1. No login for the free download.

### 6. Quaternius — Sci-Fi Essentials Kit
- **What:** 37+ models (Standard): animated robot enemies, textured guns, animated screens, crates and sci-fi props — companion to the MegaKit.
- **Licence:** CC0.
- **Format / poly:** FBX, OBJ, glTF, Blend. Low-poly.
- **URL:** https://quaternius.com/packs/scifiessentialskit.html
- **Mirror:** https://quaternius.itch.io/sci-fi-essentials-kit
- **Use:** Crates, screens, guns/props for the basement and van-operator room.
- **Flag:** Same 60–70% free-tier caveat as #5. No login for the free download.

### 7. KayKit — Space Base Bits
- **What:** 48+ low-poly models for modular space bases: base modules, cargo/containers, terminals, base equipment. Single gradient atlas texture (1024×1024, downsampleable to 128×128).
- **Licence:** CC0 — no attribution required. Do not resell unmodified copies or claim as your own.
- **Format / poly:** OBJ, FBX, glTF. Low-poly, mobile-friendly.
- **URL:** https://kaylousberg.itch.io/space-base-bits
- **GitHub mirror (free 1.0):** https://github.com/gilhzn/kaykit-space-base-bits-1.0
- **Use:** Cargo, containers, terminals — good supplement to Quaternius. glTF imports directly into Blender/Godot.
- **Flag:** ⚠️ Extra version ($3.95, +12 assets + alternate texture) and Source version ($5.95, .blend files) are paid — the free 48+ models are enough; do NOT buy. itch.io may ask for an account to download; the GitHub mirror avoids that.

### 8. SKC Shop — Free PSX Industrial Props Sampler (10 retro low-poly basement props)
- **What:** 10 props, exactly Mission 1: straight pipe, 90° pipe elbow, handwheel valve, pressure gauge, junction box, bench grinder, parts bin, workshop stool, compact condenser, upblast roof vent.
- **Licence:** Fab Standard License (NOT CC0). LICENCE.txt covers downloads outside Fab. Use in a game is allowed; check the LICENCE.txt before shipping.
- **Format / poly:** GLB + FBX per piece, plus one Blender file with all 10, textures packed. **72–426 tris per prop, 1,754 total.** One shared 256×256 atlas, 64 colours, nearest/point filtering.
- **URL:** https://forums.unrealengine.com/t/skc-shop-free-psx-industrial-props-sampler-10-retro-low-poly-basement-props/2853907
- **Use:** The closest ready-made match for the pipe room — pipe + elbow + valve wheel are literally the burst-pipe / wall-pipes family. Import the Blender file, recolour if needed, export .glb. In Godot set Texture Filter to Nearest.
- **Flag:** ⚠️ PSX retro style (chunky pixels), not the cel-shaded cutscene look — usable as-is for background props, or as a shape reference to remodel clean. Tested in Blender 5.2.2 only, not in Godot. Full packs (SERVICE GRID / BENCHWORK / ROOFLINE) are paid — do not buy.

## Photoreal, high-poly — useful as reference / hero props only, needs cleanup

### 9. Poly Haven — individual CC0 models (no account, no sign-up)
- **What:** Photoreal scanned models, CC0, real-world scale, glTF + PBR textures. The ones that match Mission 1:
  - Modular Airduct Rectangular 01 — rectangular metal vents, elbows, joints, grilles. **45,090 tris** — high-poly, needs decimation.
  - Korean Fire Extinguisher 01 — red extinguisher, gauge, hose. PBR, 8K textures.
  - Modular Industrial Pipes 01 — modular industrial pipes, **12,340 tris**.
  - Modular Pipes — rusted water/drainage pipes, **~94,856 tris** — very high-poly, reference only.
  - Barrel 01 / 02 / 03 — **1,473–2,688 tris** each, usable after a 1K-texture pass.
  - Crowbar 01 — **2,300 tris**, the actual crowbar prop.
  - Exterior Aircon Unit, Utility Box 01/02, Modular Electric Cables — van / basement dressing.
- **Licence:** CC0 1.0, no attribution.
- **Format / poly:** glTF / FBX, with 1K–8K PBR textures. See tri counts above.
- **URLs (verified live 2 Dec 2026):**
  - https://polyhaven.com/models
  - https://polyhaven.com/a/modular_airduct_rectangular_01
  - https://polyhaven.com/a/korean_fire_extinguisher_01
  - https://polyhaven.com/a/exterior_aircon_unit
- **Use:** Download the **1K glTF** variant only, import into Blender, decimate to <1,500 tris, strip the PBR textures to flat colours, export .glb. Best for 1–2 hero props (extinguisher, crowbar), not for bulk dressing.
- **Flag:** ⚠️ Photoreal + high-poly + heavy textures — the opposite of the cel-shaded flat-colour look. Every Poly Haven model needs cleanup before it matches the game. Do not use 2K/4K/8K textures in Godot.

### 10. Poly Haven via HydeCo — Shed and Home Props (79 models, one download)
- **What:** 79 Poly Haven CC0 models in one sorted download: The Shed collection (65: tools, containers, furniture, plants, lighting) + 14 more (TV, sofa, power box, industrial pipes, air ducts, etc.). Includes a Blender file with every model in the Asset Browser, with previews, plus a contents sheet and credits file.
- **Licence:** Models themselves CC0. ⚠️ The *pack* (sorting, Blender asset file, previews) is under the HydeCo Pack Licence v1.0 in the download — permits personal/commercial use, **prohibits redistribution/resale/sharing of the files** in original or modified form. Safer to download the same models individually from Poly Haven (#9) if redistribution matters.
- **Format / poly:** glTF with 1K textures, real-world scale, + Blender asset file. Photoreal, so same cleanup as #9.
- **URL:** https://hydethebooty98.itch.io/shed-and-home-props
- **Use:** One-download way to grab the workshop/shed props; then clean up per #9. Pay-what-you-want, $0 is fine.
- **Flag:** ⚠️ itch.io pay-what-you-want page (set $0); pack licence restricts redistribution — prefer individual Poly Haven downloads for anything shipped in the game.

## Textures only (not models)

### 11. Poly Haven textures / ambientCG (CC0, no sign-up on Poly Haven)
- Poly Haven textures are CC0, 1K–8K PBR. Useful for rust / concrete / metal reference, but Mission 1 is cel-shaded flat colour, so textures are mostly **not** needed — flat materials are the look. If a rust/concrete surface is wanted, use Poly Haven's 1K textures, not ambientCG via third-party mirrors (some mirrors now require an account / daily cap).
- **URL:** https://polyhaven.com/models (models index; textures are on the same site, CC0, no account)
- **Flag:** Texture-heavy = wrong direction for this game's look. Only use if Opus specifically wants a PBR surface.

## Lower priority / use with care

### 12. Sketchfab — individual CC0 / CC-BY models (e.g. Industrial Street Air Duct, 582 tris)
- **What:** Single models, e.g. Industrial Street Air Duct Concrete, Game Ready — 582 tris, 4096×4096 PNG texture, PBR.
- **Licence:** CC-BY 4.0 for that model — **attribution required**. Other Sketchfab models vary per model; check each page.
- **Format:** glTF download.
- **URL:** https://sketchfab.com/3d-models/industrial-street-air-duct-concrete-game-ready-8b46829a22d84e2bb7757a09ed261635
- **Flag:** ⚠️ Needs a Sketchfab account to download; licence varies per model; texture-heavy. Only if a specific model is needed and nothing CC0 matches.

### 13. BlenderKit / Blendkit (in-Blender library)
- **What:** 74,000+ free assets in Blender (models, materials, HDRIs), e.g. Rusty Metal 01 material, free industrial props. Search inside Blender with the Blendkit add-on, filter **Free only**.
- **Licence:** Per-asset — check each asset page; not all are CC0.
- **Format:** .blend, native to Blender.
- **URL:** https://www.blenderkit.com/asset-gallery-detail/d4f4e614-a455-4f92-b124-f1a9a3340f89/ (example: Rusty Metal 01 material, free)
- **Flag:** ⚠️ Mixed free/paid (paid assets marked $ / Full Plan), licence varies, some assets saved in Blender 5.x will not open in Blender 4.2 ("not a blend file"). Useful for materials, not as a primary model source. Needs a BlenderKit account for some downloads.

## Bonus — audio (Mission 1 needs sounds only, no voice)
- **Kenney — Sci-Fi Sounds:** 70 CC0 sci-fi sound effects (OGG). https://kenney.nl/assets/sci-fi-sounds
- **Kenney — Interface Sounds / Impact Sounds:** CC0 UI and impact sounds — useful for door/mosaic clicks, timer, crowbar clunk. Search kenney.nl/assets for those packs; all CC0, no account.

## Recommended download order for Opus (cheapest Claude usage)
1. Kenney Factory Kit + Space Station Kit (#1, #2) — bulk low-poly dressing, zero cleanup beyond recolour.
2. SKC PSX sampler (#8) — pipe / elbow / valve / gauge, the exact pipe-room shapes.
3. Quaternius Modular Sci-Fi MegaKit free tier (#5) — doors / walls / modular interior.
4. KayKit Space Base Bits (#7) — cargo / terminals.
5. Poly Haven crowbar + extinguisher + barrel, 1K only (#9) — hero props, decimate first.
6. Skip BlenderKit / Sketchfab unless a specific gap remains.
