# Universal Shader for Godot 4.7 (v1.7.1)

**English** · [Русский](README.md)

A material and tile set for meshes with UDIM layout and for regular meshes. No engine
patches: the tile is selected by the integer part of the UV, and every tile gets its
own sampler in the generated shader.

Plain textures (`Wood_BaseColor.png`) and UDIM tiles (`Wood_BaseColor.1001.png`) are
handled by the same material: **the UV mode is detected automatically from file names**
when importing a folder or dropping PNGs. Use the `UDIM Mode` switch manually only for
non-standard cases.

The addon folder (`addons/udim_texture`) and class names (`UDIMMaterial`,
`UDIMTextureSet`) are kept from earlier versions so existing `.tres` files and install
paths keep working.

There are two ways to hook up textures: **drop PNG files straight into the inspector**
(fast) or point to a folder and press a button (for large sets).

This is a full **metallic/roughness** PBR material: albedo, metallic, roughness,
normals, emission, AO, **Opacity** and Height parallax — each map as its own tile set.
The layout matches the Substance Painter templates **ASM - PBR Metallic Roughness**,
**pbr-metal-rough-with-alpha-blending**, and the **Godot** preset with the packed
**ORM** map (R:AO, G:Roughness, B:Metallic).

The material is designed to work on any mesh without manual tweaking: **two-sided
rendering is on by default**, and **Alpha Mode = Auto** inspects the maps to decide
whether there is transparency (and which kind); for translucent materials it enables
`depth_prepass_alpha` so opaque parts of the same surface (frame, handle) do not show
through each other.

Tested on **Godot 4.7.2** (Forward+, Vulkan).

## Installation

1. Copy the `addons/udim_texture` folder into `<your project>/addons/`
   (the archive already contains `addons/udim_texture/…` — you can unpack it into the
   project root).
2. `Project → Project Settings → Plugins` → enable **Universal Shader**.
3. No editor restart needed.

The plugin registers two classes:

| Class | What it is |
|---|---|
| `UDIMTextureSet` | tiles of a single map (BaseColor, Normal, ...) |
| `UDIMMaterial` | material that assembles the tiles into a shader |

## Supported maps

| Slot | Map | What it gives you |
|---|---|---|
| albedo | BaseColor / Albedo / Diffuse (sRGB) | surface color |
| metallic | Metallic / Metalness | what is metal and what is plastic or wood |
| roughness | Roughness | matte or glossy surface |
| normal | Normal Map, OpenGL style (Y+) | small scratches, bevels and embossing without geometry |
| emission | Emissive / Emission | glowing parts: lamps, screens, neon |
| ao | Ambient Occlusion | darkening in crevices and seams |
| opacity | Opacity / Alpha / Transparency | transparency: glass, foliage, mesh |
| height | Height / Displacement / Bump | fake relief through parallax |
| packed | ORM / RMA / MRA (packed) | AO, Roughness and Metallic from the channels of one texture |

Anything not assigned as a map comes from the parameters (Metallic, Roughness,
Albedo Color, etc.), so you can use only part of the maps — for example only BaseColor.

## Packed maps (ORM)

The **Godot** preset in Substance Painter exports AO, Roughness and Metallic as one
texture: `ORM` = **R:AO, G:Roughness, B:Metallic**. Such a map goes into the **packed**
slot — automatically on folder import or PNG drop when the name contains `ORM`, `RMA`,
`MRA`, `Packed` or `OcclusionRoughnessMetallic`.

| Parameter | Default | What it does |
|---|---|---|
| `packed_tiles` | — | tile set of the packed map (UDIM or plain) |
| `packed_ao_channel` | R | channel used for AO (`Не использовать` = off) |
| `packed_roughness_channel` | G | channel used for Roughness |
| `packed_metallic_channel` | B | channel used for Metallic |

Rules:

- **A dedicated map wins over a channel.** If `roughness_tiles`, `metallic_tiles` or
  `ao_tiles` is assigned, that map is used and the ORM channel for the slot is ignored.
  Mixing is fine: e.g. ORM for AO+Roughness plus a separate Metallic map.
- Channels can be reassigned — other packings (`RMA`, `MRA`, your own) work too.
- The packed map is linear data; sRGB is not applied to it.
- Works in UDIM mode (`ORM.1001.png`, `ORM.1002.png`) and in plain mode.

## UV mode: UDIM or regular model

| Field | When to enable |
|---|---|
| **UDIM Mode** (auto-detected) | model UVs live in UDIM space (tiles 1001, 1002…). Turns itself on when file names contain tile numbers other than 1001 |
| **UDIM Mode** off (auto-detected) | regular model: UVs in 0..1, textures are sampled directly and **repeat**. Turns itself on when all files have no tile numbers (`Wood_BaseColor.png`) |

Auto-detection runs on **"Build material from folder"** and when PNGs are dropped into
**PNG Textures**. The switch stays available: if the asset is non-standard (e.g. a UDIM
model with a single 1001 tile), set the mode manually after import.

The disabled mode is the same material for regular (non-UDIM) assets: drop
`BaseColor.png`, `Normal.png` without four-digit numbers (they get tile 1001) and you
get a regular PBR material.

## Opacity and alpha modes

Field **Alpha Mode**. The default is **`Auto (from maps)`** — nothing to configure, the
mode is chosen from the texture contents:

| Mode | What it does | When to use |
|---|---|---|
| `Auto (from maps)` | checks BaseColor alpha and the Opacity map: translucent pixels → `Blend`, only 0/1 → `Scissor`, no transparency → opaque | default, for any Painter asset |
| `Opaque` | alpha is ignored | ASM - PBR Metallic Roughness without transparency |
| `Scissor: hard threshold` | pixels below **Alpha Scissor** are discarded (`discard`), the material stays in the opaque pass | foliage, grates, cloth with holes; correct shadows and depth writes |
| `Blend: translucent` | writes `ALPHA`, the material moves to the transparent pass | pbr-metal-rough-with-alpha-blending: glass, haze, hair |

Final alpha = `Albedo Color.a` × BaseColor map alpha × **Opacity map** (if assigned).
So with the alpha-blending template the alpha comes straight from BaseColor (no separate
Opacity map needed), and if an Opacity map exists it is multiplied in.

`Auto` analyzes downscaled copies of the maps (64×64, across all UDIM tiles), so it does
not slow the editor down. The resolved mode is stored in the `.tres`
(`_auto_alpha_mode`): in an exported game `get_image()` may be unavailable, and
transparency must not silently turn opaque because of that.

### One material where part of the pixels are transparent

This is the typical case: a door/window where the frame and handle are opaque while the
glass is the same 2–3 triangles with alpha 0.18. In `Blend` mode the material moves to
the transparent pass, and without extra setup the opaque parts start showing through
each other (handle "through" the frame). That is why in `Blend` the addon adds
`depth_prepass_alpha` to the shader: fragments with alpha ≥ 0.99 write depth in the
prepass, while translucent ones (glass) do not. As a result the frame and handle
occlude each other like regular opaque geometry, the glass stays transparent, objects
behind the glass are visible, and shadows work.

Godot transparency limits: `Blend` is sorted per object, not per pixel — a single mesh
surface may show self-overlap artifacts between two transparent layers (for hair/cloth
prefer `Scissor`; for full correctness use separate surfaces or `Alpha Hash`).

## Geometry: meshes without thickness (holes) and face culling

Field **Cull Mode** (group "Geometry"). The default is **`Two-sided`** — like the
Substance Painter viewport, so a mesh without thickness (lampshade, leaf, single-quad
glass) looks right immediately with no setup.

| Mode | What it does | When to use |
|---|---|---|
| `Cull back (usual)` | `cull_back` — Godot default | closed (watertight) meshes: fastest |
| `Cull front` | `cull_front` | rare case: you only need to see the inner side |
| `Two-sided (no culling)` | `cull_disabled` + normal flip on back faces | default: any mesh, including "shells" and single-sided glass |

In two-sided mode the shader does `if (!FRONT_FACING) { NORMAL = -NORMAL; }`. Godot does
not flip back-face normals by itself (confirmed in godot-proposals#2735), so without
that line the inner side would be black.

Things to keep in mind:

- **Two-sided + `Blend`** — the transparent surface is drawn twice (front and back), so
  dense glass may look darker. For a single-sided glass quad (as in the test door) the
  two-sided mode is required: with `Cull back` the glass disappears from the back side
  and you see "through" the frame.
- **Shadows**: Godot uses the cull mode for the shadow pass too, so a two-sided mesh
  casts shadows from both sides.
- **UV**: the map on the inner side reads mirrored — that is physically correct (you see
  the paint from behind).

## Quick start: drop PNGs (recommended)

1. Create the material as a **separate file**: in the FileSystem dock
   `Right click → Create New → Resource… → UDIMMaterial`, save it as
   `res://udim_character.tres` (do not create a material inside an FBX instance — its
   inspector is read-only).
2. Textures must live in the project (`res://textures/…`) and be imported.
3. Select the PNGs in FileSystem (all at once is fine, Ctrl+click / box select) and drop
   them onto the **PNG Textures** field in the material inspector.
4. Done. Maps are sorted into slots automatically: a word in the file name defines the
   map (`BaseColor`, `Normal`, `Height`…), four digits define the tile (`1001`,
   `1002`…). If there are no numbers (`Wood_BaseColor.png`), the material switches to
   plain mode with texture repeat. **Output** shows a list: `albedo: tiles 1001, 1002`.
5. `Ctrl+S` — save the material.
6. Assign the material to the mesh: `MeshInstance3D → Material Override`.

The **PNG Textures** field is only an input for drag&drop; it is not written to the
`.tres`: the already sorted tiles in the slots are saved. That is why the list is empty
after an editor restart while the material keeps working.

The `*_tiles` slots (Albedo Tiles, Normal Tiles…) accept a `UDIMTextureSet` resource,
not a PNG — that is the manual/advanced route (see below). Images go into
**PNG Textures**.

## Hooking up your textures — step by step (folder import)

### 1. Prepare the files

Two supported naming styles:

```
# UDIM: one map = one file per tile, name ends with a 4-digit number
MyChar_BaseColor.1001.png     MyChar_BaseColor.1002.png
MyChar_Metallic.1001.png      MyChar_Metallic.1002.png
MyChar_Roughness.1001.png     MyChar_Roughness.1002.png
MyChar_Normal.1001.png        MyChar_Normal.1002.png
MyChar_Height.1001.png        MyChar_Height.1002.png
MyChar_Opacity.1001.png       MyChar_Opacity.1002.png   (if you need separate opacity)

# Plain textures: no numbers, UV mode switches off automatically
Wood_BaseColor.png   Wood_Metallic.png   Wood_Roughness.png
Wood_Normal.png      Wood_Height.png     Wood_Opacity.png

# Packed ORM map from Substance Painter (R:AO, G:Roughness, B:Metallic)
Wood_ORM.png                    (plain)
MyChar_ORM.1001.png  MyChar_ORM.1002.png   (UDIM)
```

Requirements:

- name pattern — `Name.1001.png` (4 digits before the extension). The `Name` prefix is
  arbitrary but must be the same for all maps of the character;
- UDIM number: `1001 + U + 10*V`, range `1001..1999`. Tile 1001 — UV `U 0..1`,
  1002 — `U 1..2`, 1011 — `V 1..2`, etc.;
- the file name must contain a map keyword (see the table below);
- tile sizes may differ, the grid does not have to be dense (1001 and 1004 without
  1002/1003 is fine);
- if the folder contains several characters — split them into folders or set a prefix.

### 2. Put the textures into the project

For example `res://textures/MyChar/`. Wait for the import (progress bar at the bottom).

Godot import recommendations:

- **Normal** → select the files → in the **Import** dock → `Compress → Normal Map =
  Enable` (or leave `Detect`). If the map comes from a DirectX pipeline and the normals
  look "pushed in", enable `Process → Normal Map Invert Y`;
- keep `Detect 3D` on — Godot will enable mipmaps and VRAM compression;
- no separate sRGB setting is needed for Roughness/Metallic/Height: in Godot 4 the
  conversion is set by the sampler hint in the shader, and these maps are read as linear
  data (`source_color` is set only on albedo and emission).

### 3. Create the material

Either way:

- in the file system: `Right click → Create New → Resource… → UDIMMaterial`;
- on the mesh: `MeshInstance3D → Geometry → Material Override → New UDIMMaterial`.

### 4. Fill in the import fields

| Field | What to enter |
|---|---|
| **Import Folder** | path to the tile folder, e.g. `res://textures/MyChar` (plain text field — you can just type the path; the **"Choose folder"** button opens a dialog) |
| **Import Prefix** | the common part of the name before the map: `MyChar_` (empty — take all files in the folder) |

Then press **"Build material from folder"** (if you picked the folder with the button,
the build starts immediately).

Maps are sorted into slots by keywords in the file name:

| Slot | Words in the file name |
|---|---|
| albedo | `basecolor`, `base_color`, `albedo`, `diffuse`, `color`, `colour` |
| roughness | `roughness`, `rough` |
| metallic | `metallic`, `metalness`, `metal` |
| normal | `normal`, `nrm` |
| emission | `emissive`, `emission`, `emit` |
| ao | `ao`, `occlusion` |
| opacity | `opacity`, `alpha`, `transparency`, `transparent` |
| height | `height`, `heightmap`, `displacement`, `disp`, `parallax`, `bump` |
| packed | `orm`, `ormmap`, `packed`, `rma`, `mra`, `occlusionroughnessmetallic` |

Files with other names are skipped — the console reports them.

### 5. Check the console

The **Output** panel should show something like:

```
UDIMMaterial: привязано карт: 5
  MyChar_BaseColor -> albedo
  MyChar_Height -> height
  MyChar_Metallic -> metallic
  MyChar_Normal -> normal
  MyChar_Roughness -> roughness
```

If a map ends up in the "skipped (no matching slot)" line, its name has no map keyword;
rename the files or assign a set manually (see below).

### 6. Save the material

The button builds the material **in memory**. Press `Ctrl+S` (or `Save` in the
inspector) so the material is saved to the `.tres` you created in step 3.

### 7. Assign the material to the mesh

- `MeshInstance3D` → **Material Override** (overrides all surfaces) or **Surface Material
  Override** for a specific surface;
- for an imported model (FBX/glTF), open your own scene, drag the model there and enable
  **Editable Children** on the instance (right click on the node) — then changes to
  `MeshInstance3D` are saved in your scene, not in the imported file.

### 8. Tune it for your asset

Parameter details are below. At minimum: **Normal Strength**, **Height Scale** and
**Height Base**.

## Manual setup (via UDIMTextureSet)

Needed when file names are non-standard, maps live in different folders, or a single
tile must be replaced by hand. For regular cases it is easier to drop PNGs into
**PNG Textures**.

1. `Create New → Resource… → UDIMTextureSet`.
2. Set **Folder** and **Base Name** (`MyChar_BaseColor`), press **Scan folder** — the
   `Tiles` dictionary fills itself (you can also enter tiles manually: the key is the
   UDIM number).
3. In `UDIMMaterial` drop the set into the needed slot (Albedo Tiles, Normal Tiles,
   Height Tiles, ...).

This is handy when file names are non-standard or maps live in different folders.

## Material parameters

| Parameter | Description |
|---|---|
| Albedo Color | multiplier for the albedo texture |
| Metallic / Roughness | used only when the matching maps are missing |
| Specular | highlight strength |
| Normal Strength / Normal Flip Y | normal depth and green-channel flip |
| Emission Color / Energy | emission (multiplied by the Emission map; assigning a map turns the color white automatically if it was black) |
| AO Strength | strength of the AO map shading |
| Height Scale | parallax strength: UV offset per unit of height (0 — off) |
| Height Steps | parallax ray steps (1 — fast and rough, 8 — accurate; more steps — more precise at grazing angles) |
| Height Base | Height map value that corresponds to the mesh plane (`0.5` — typical bake, `0` — if black is the base) |
| Height Flip | invert the Height map |
| UDIM Mode | on — tile by UV (UDIM); off — regular model with texture repeat |
| Cull Mode | `Cull back` / `Cull front` / `Two-sided` (default, for meshes without thickness) |
| Alpha Mode | `Auto` (default) / `Opaque` / `Scissor` (hard threshold) / `Blend` (translucent) |
| Alpha Scissor | threshold for Scissor mode: alpha below the value is discarded (`discard`) |
| Use Vertex Color | multiply albedo by vertex color |

## Height (parallax)

The Height map does not change geometry — UVs are shifted in the shader, so the relief
looks "volumetric" only to the eye (the silhouette stays flat). Setup order:

1. The Height map lands in the `height` slot automatically (the file name contains
   `Height`/`Displacement`/`Bump`) or manually — **Height Tiles**.
2. **Height Base** — the level of the mesh plane. For maps baked with a gray base
   (Blender/Substance, average brightness ~0.5) keep `0.5`; if black is the base, set
   `0`.
3. **Height Scale** — start with `0.02`–`0.05` and raise it until the relief appears.
   Larger values give deeper relief; at grazing angles the parallax fades out smoothly
   on its own so the texture does not "float".
4. **Height Flip** — if bumps look like dents.
5. **Height Steps** — 4–8 is usually enough; 1 is the fastest option.

The offset is always clamped to the current tile, so neighboring tiles never "leak"
into each other.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| inspector fields and buttons are gray, nothing can be typed or pressed | the material is open **inside an FBX/glTF instance** — that inspector is read-only | create the material as a separate `.tres` (`Create New → Resource… → UDIMMaterial`) or enable **Editable Children** on the instance |
| a PNG cannot be dropped onto `Albedo Tiles` / `Normal Tiles` | the slots accept `UDIMTextureSet`, not images | drop PNGs into the **PNG Textures** field |
| **PNG Textures** is empty after a restart | the list is only a drag&drop helper, it is not saved in the `.tres` | this is normal: the tiles are already in the slots and the material works |
| `skipped (no matching slot)` in the console | the name has no map keyword | rename the file (`…_Roughness.1001.png`) or assign a `UDIMTextureSet` manually |
| `привязано карт: 0`, files not found | the name has no map keyword, or the files are not imported | check the names (`BaseColor`, `Normal`…) and the PNG import; UDIM numbers are optional |
| the model disappeared or shows through | `Alpha Mode` = `Blend` and BaseColor alpha = 0 | set `Opaque`/`Scissor` or check the BaseColor alpha channel |
| a hole is visible although Substance Painter shows none | the mesh has no thickness, normals on one side only; Godot culls back faces | **Cull Mode** = `Two-sided (no culling)` (it is the default) |
| the inner side of a two-sided mesh is black | the back-face normal points away from the light | the material fixes this itself (`FRONT_FACING`); make sure **Cull Mode** = `Two-sided`, not `Cull front` |
| opaque parts (handle, frame) show through each other in `Blend` | the material is in the transparent pass but does not write depth | keep `Alpha Mode` = `Auto` — with `Blend` the addon enables `depth_prepass_alpha` |
| emission does not glow although an Emissive map is assigned | Emission Color stayed black (1.2.x behavior) | set **Emission Color** = white (dropping PNGs does this automatically) |
| in `Blend` body parts are see-through / odd sorting | transparency is sorted per object, a single surface is not sorted | for hair/foliage use `Scissor`, for glass use `Blend` |
| only part of the model is visible (one tile) | the model UVs lie in 0..1 for all tiles, or tiles are missing | unwrap the model in UDIM (Blender: UV → UDIM) or add tile files |
| the texture "slid" onto a neighboring part | the tile number in the file does not match the UV | 1001 = U 0..1, 1002 = U 1..2, 1011 = V 1..2 |
| normals look pushed in | DirectX-style map | `Normal Flip Y` in the material or `Process → Normal Map Invert Y` on import |
| Height is not visible | `Height Scale` = 0 or wrong `Height Base` | set 0.03 and `Height Base` = 0.5 (or 0 for a black base) |
| a thin line/seam at tile borders | linear filtering at the very texture edge | bake maps with padding/dilate beyond the UV border |
| the material "reset" after a restart | the material was not saved | press `Ctrl+S` after building |
| a map is in the slot but has no effect | wrong map type (sRGB normal, empty tile) | check the map import and the `Tiles` contents |

## How it works

- Model UVs must be in **UDIM space**: tile 1001 → `U 0..1`, 1002 → `U 1..2`,
  1011 → `V 1..2`, etc. That is, UVs go beyond 0..1 (normal for a UDIM unwrap from
  Blender/Maya/Substance).
- The shader computes `cell = floor(UV)` and picks the tile with that number, then
  samples at `UV - cell`. Tiles may therefore have different sizes and do not have to be
  adjacent.
- The shader is generated for a specific tile set (one `sampler2D` per tile), so the
  material is saved to `.tres` correctly and loads without rebuilding. `Texture2DArray`
  is deliberately not used: Godot does not serialize texture arrays into a resource
  (empty images end up in the file).
- With **UDIM Mode** off the shader does not compute `floor(UV)`: samplers use repeat
  (`repeat_enable`) and take UVs directly, so plain textures work and tile. Height
  parallax in this mode is also computed without tiles.

## Limitations

- Height is parallax (UV offset), not real geometry displacement: the silhouette does
  not change. The ray marches over the height map in steps (`Height Steps`), and at very
  grazing angles the parallax fades out smoothly so the texture does not smear.
- Transparency: `Auto` (default), `Alpha Scissor` (hard threshold) and `Blend`
  (translucent). In `Blend` the addon enables `depth_prepass_alpha`, so opaque parts of
  the same surface occlude correctly; objects are still sorted, not individual
  transparent layers.
- Two-sided mode (`Cull Mode`) is the default and draws both sides of the mesh: with
  `Blend` the transparent surface is blended twice and looks denser, with `Scissor` it
  is correct. On closed geometry switch to `Cull back`.
- Packed ORM maps (roughness/metallic/AO in the channels of one file) are supported by
  the `packed` slot (see "Packed maps (ORM)"); the channels can be reassigned for other
  packings.
- Every tile is a separate sampler: with 30+ tiles in one map the shader gets heavy and
  may hit the GPU texture slot limit (a warning is printed after 32 tiles).
- The file name is parsed as `name.####.ext` — files like `name.1024.png` (resolution in
  the name) will be treated as a UDIM tile.
