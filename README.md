# Universal Shader for Godot 4.7 — v1.7.0

**English** · [Русский](README.ru.md)

Ready-to-use addon: `addons/udim_texture` — copy it into your project and enable it in
`Project Settings → Plugins`. Details: `addons/udim_texture/README.md`.
Prebuilt archive: `finals/universal_shader-v1.7.0.zip` — unpack it into the project root
(it already contains `addons/udim_texture/…` and the README with instructions). Archives
are not stored in git — they are published in **Releases**; the step-by-step guide is in
`PUBLISH.md`.

One universal material: the same `UDIMMaterial` works with **plain textures**
(`Wood_BaseColor.png`), **UDIM tiles** (`Wood_BaseColor.1001.png`) and **packed ORM
maps** from Substance Painter (R:AO, G:Roughness, B:Metallic). The UV mode is detected
from file names automatically — both when dropping PNGs and when importing a folder.


## Features

| Feature | Details |
|---|---|
| PBR | metal/rough: albedo, metallic, roughness, normal, emission, AO, **opacity**, **Height (parallax)** |
| Tiles | any UDIM numbers 1001..1999, the grid does not have to be dense |
| Plain textures | no numbers in the name: `Wood_BaseColor.png` → UV repeat 0..1 |
| Packed maps | **ORM** from Substance Painter: R:AO, G:Roughness, B:Metallic in one texture (channels can be reassigned) |
| Auto mode | UDIM or plain texture is detected from file names on import |
| Import | drop PNGs into the inspector (fastest) or folder + prefix, names `name.1001.png` / `Wood_BaseColor.png` |
| Transparency | **Auto** (from map contents, default) / Opaque / Scissor / Blend; in Blend opaque parts of the material write depth (`depth_prepass_alpha`) |
| UV mode | UDIM (tiles by UV) or regular model (UV 0..1, texture repeat) |
| Geometry | face culling: back / front / two-sided (**default** — meshes without thickness, like the Painter viewport) |
| Saving | the material is saved to `.tres` and loads without rebuilding |

## Hook up your textures (short version)

1. Lay out the files as `Name_BaseColor.1001.png`, `Name_Roughness.1001.png`, … (UDIM)
   **or** simply `Wood_BaseColor.png`, `Wood_Roughness.png` (plain textures) and put them
   into the project, e.g. `res://textures/MyChar/`.
2. For Normal maps enable `Compress → Normal Map` in the **Import** dock.
3. Create a **separate** `UDIMMaterial` (`Create New → Resource…`), select the PNGs in
   FileSystem and drop them onto the **PNG Textures** field — maps and tiles are sorted
   automatically. (Alternative: **Import Folder** = folder path, **Import Prefix** =
   `MyChar_`, button **"Build material from folder"**.) Then `Ctrl+S`.
4. Assign the material to **Material Override** of the needed `MeshInstance3D`
   (a material inside an FBX instance cannot be edited without **Editable Children**).

The full guide with the keyword table, Height parameters and troubleshooting —
`addons/udim_texture/README.md` (it is also inside the archive).


## What was wrong with the old plugin

| Problem in 0.2 (Godot 4.2) | How it is done now |
|---|---|
| Hardcoded 30 slots `tile_1001..tile_1030` | tiles come from the set/folder, any UDIM numbers |
| The `@export` setter generated the shader and called `set_shader_parameter` before the shader was assigned | generation and parameters are separated, the shader is created in `_init` and when the set changes |
| 30 samplers in the shader at all times | only the tiles that are actually assigned |
| Tile selection by 4 thresholds from a constant (breaks on non-standard grids) | `cell = floor(UV)`, tile by UDIM number |
| Import via `EditorFileDialog` + `push_error` with no feedback | folder + prefix in the inspector, a button, console report |
| Wrong `set_shader` calls (an empty call in the old version), garbage parameters | — |

## Limitations

- Height is parallax (UV offset), not real geometry: the silhouette does not change.
- Transparent layers inside one surface are sorted per object, not per pixel: for two
  overlapping glasses/hair prefer `Scissor` or separate surfaces.
- One sampler per tile: with dozens of tiles the shader gets heavy (warning after 32).

## Credits and license

- License — **MIT**, file `LICENSE` (and `addons/udim_texture/LICENSE.txt` inside the
  archive). MIT allows use, modification, redistribution and sale as long as the
  copyright notice is kept; it does not require opening the code, but this project is
  open.
- **Original addon:** [pkmollman/godot-udim-material-addon](https://github.com/pkmollman/godot-udim-material-addon)
  (Godot 4.2, MIT). Thanks to the author for the idea and the base — a tile set and a
  material that assembles it into a shader.
- **Rework:** Universal Shader contributors — Godot 4.7, UDIM by `floor(UV)`, plain and
  UDIM textures in one material, automatic UV mode detection, packed ORM maps, Height
  parallax, PNG drag&drop, auto transparency.
- Both authors are listed in the copyright notice — that fulfills MIT's requirement to
  keep the copyright notice.
