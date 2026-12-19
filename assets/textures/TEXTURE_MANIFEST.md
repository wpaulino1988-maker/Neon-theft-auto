# World PBR Texture Manifest (`res://assets/textures/`)

All runtime loaders check `ResourceLoader.exists()` via `Build._load_tex()` (cached in `Build._tex_cache`, including `null` misses) and fall back cleanly when textures are not yet downloaded.

## Windows Forward+ (`d3d12`) Import Settings
- **Compress / Mode:** `VRAM Compressed` (BPTC / BC7)
- **Mipmaps / Generate:** `On` (required with FXAA + anisotropic filtering to prevent road/facade shimmer)
- **Normal Maps (`*_normal.png` / `*NormalGL.jpg`):** `Compress -> Normal Map = Enabled`, `High Quality = On` (OpenGL `+Y` green channel)
- **Roughness / AO Maps:** `sRGB = Disabled` (Linear), `Roughness Channel = Red`

## 1. Roads (`res://assets/textures/roads/`)
| Folder | Resolution | Expected Filenames | Status |
| :--- | :--- | :--- | :--- |
| `roads/asphalt_worn/` | 2K (`2048x2048`) | `albedo.png`, `normal.png`, `roughness.png` | **Installed** |
| `roads/concrete_sidewalk/` | 1K (`1024x1024`) | `albedo.png`, `normal.png`, `roughness.png` | **Installed** |

## 2. Terrain (`res://assets/textures/terrain/`)
| Folder | Resolution | Expected Filenames | Status |
| :--- | :--- | :--- | :--- |
| `terrain/grass_lush/` | 1K | `albedo.png`, `normal.png`, `roughness.png` | **Installed** |
| `terrain/sand_coastal/` | 1K | `albedo.png`, `normal.png`, `roughness.png` | **Installed** |
| `terrain/gravel_dirt/` | 1K | `albedo.png`, `normal.png`, `roughness.png` | **Installed** |
| `terrain/sand_black/` | 1K | `albedo.png`, `normal.png`, `roughness.png` | **Installed** |
| `terrain/cliff_rock/` | 1K | `albedo.png`, `normal.png`, `roughness.png` | **Installed** |

## 3. Architecture / Buildings (`res://assets/textures/architecture/`)
Aligned with existing ambientCG 1K PBR sets already in `assets/textures/architecture/`:
| Asset / Folder | Resolution | Expected Filenames | Status |
| :--- | :--- | :--- | :--- |
| `Concrete034` (`concrete`) | 1K | `Concrete034_1K-JPG_{Color,NormalGL,Roughness}.jpg` | **Installed** |
| `Bricks051` (`brick`) | 1K | `Bricks051_1K-JPG_{Color,NormalGL,Roughness}.jpg` | **Installed** |
| `RoofingTiles010` (`roof`) | 1K | `RoofingTiles010_1K-JPG_{Color,NormalGL,Roughness}.jpg` | **Installed** |
| `stucco_plaster/` (`stucco`) | 1K | `albedo.png`, `normal.png`, `roughness.png` | **Installed** |
| `metal_corrugated/` (`industrial`) | 1K | `albedo.png`, `normal.png`, `roughness.png` | **Installed** |

## 4. Landmarks & Sky
| Folder | Resolution | Expected Filenames | Status |
| :--- | :--- | :--- | :--- |
| `landmarks/` | 1K | `wood_weathered_{albedo,normal,roughness}.png`, `rust_hull_{albedo,normal,roughness}.png`, `cliff_rock_{albedo,normal,roughness}.png`, `basalt_rock_{albedo,normal,roughness}.png`, `moss_rock_{albedo,normal,roughness}.png` | **Installed** |
| `sky/` | 4K (`4096x2048`) | `coastal_day_4k.exr`, `coastal_night_4k.exr` *(Step 4 `sky_nfs.gdshader`)* | **Installed** |
