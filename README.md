# ABON – All Biomes on Nauvis

> **Status:** Pre-release (`v0.9.0`) – currently in playtesting prior to the `1.0.0` Mod Portal release.

**ABON** integrates all four *Space Age* planet biomes (**Vulcanus, Gleba, Fulgora, and Aquilo**) as distant, organically scattered **biome islands** on **Nauvis** — designed for train and megabase players who want full *Space Age* progression without forced multi-planet juggling. Space platforms and **Promethium** remain fully playable.

- **Factorio version:** `2.1`
- **Dependencies:** `base >= 2.1.0`, `space-age >= 2.1.0`
- **Author:** Dschimmi
- **Languages:** English (`en`), German (`de`), Polish (`pl`)
- **Repository:** <https://github.com/Dschimmi/abon>

---

## Features

### World Generation & Biome Islands
- **Nauvis stays Nauvis:** A large, untouched starting area (`2,500` tiles radius at `100%`, configurable `25%–600%`).
- **Four cardinal directions:**
  - **North:** Aquilo
  - **South:** Vulcanus
  - **West:** Fulgora
  - **East:** Gleba
- **No sliced islands or tiny slivers:** All boundary checks (starting zone, mega transition ring, and organically warped 45° quadrant borders) are evaluated strictly at each island's center `(cx, cy)`. Every biome island spawns whole or not at all.
- **No cityblock lanes:** Uses a rotated, staggered hex-like cell layout with randomized center offsets and organic edge warping (configurable in `config.lua`).
- **Two scale tiers + distance growth:**
  - Compact **inner biome islands** near the starting zone (default ~`440` tiles wide at `1000` spacing).
  - Large outer **mega biome islands** beyond `nr-outer-mega-distance` (default `2×` grid spacing, up to ~`1,440` tiles wide).
  - Distance-based radius growth (default **`+10%` per `1,000` tiles** beyond the starting zone, capped safely against cell clipping).
- **Ore safety margin:** Prevents cut-off patches at biome borders (for foreign resources and, by default, also for Nauvis resources outside the starting zone).
- **Configurable land/ocean balance:** Adjustable land share for **Aquilo** and **Fulgora** biome islands without modifying the actual Aquilo/Fulgora planets.

### Strict Biome Separation
- **Terrain, ores, plants, trees, and decoratives** are gated strictly to their native biome — including prototypes placed implicitly via `autoplace.control` or `autoplace.tile_restriction` (e.g. Gleba plants).
- **Enemies stay in their biomes:**
  - **Demolishers** spawn exclusively inside Vulcanus biome islands (chunk-center sampled, multiple sub-territories on larger islands, size scaling starting from the start boundary instead of `(0,0)`).
  - **Biter and pentapod expansion nests** placed across biome borders on `nauvis` are removed via `control.lua`.
- **No Nauvis freezing or lightning:** Aquilo freezing and Fulgora lightning remain disabled on Nauvis.
- **Impassable oil & ammoniacal oceans:** Adds `collision_mask.layers.player = true` to the oil ocean and ammoniacal ocean tiles so players on foot, biters, cars, and tanks cannot cross them — while **Mech Armor** still flies over them and foundations, ice platforms, offshore pumps, and elevated rails keep working normally. Gleba swamps remain passable.

### Native-Biome Building Rules
Standard buildings (belts, inserters, assemblers, furnaces, trains, etc.) work everywhere. On `nauvis`, the five planet-specific buildings are restricted strictly to their native biome tiles — inspecting up to **two tile layers deep** (`double_hidden_tile → hidden_tile → name`), so concrete, foundation, and ice platforms work accurately:

| Building | Allowed Native Ground (incl. concrete / proper platform) |
|---|---|
| **Foundry** | Vulcanus tiles or foundation on lava |
| **Agricultural Tower** | Gleba tiles (incl. artificial/overgrown soils) |
| **Biochamber** | Gleba tiles or foundation on Gleba wetlands |
| **Electromagnetic Plant** | Fulgora tiles or foundation on oil ocean |
| **Cryogenic Plant** | Aquilo tiles or ice platform (+ concrete) |

Misplaced buildings are removed immediately, show a warning with the invalid-build sound, and refund the exact item **including quality** (blueprints/ghosts are simply cancelled).

### Space Platforms, Tech Tree & Optional Tweaks
- **Optional vanilla planets:** By default, Vulcanus, Gleba, Fulgora, and Aquilo are hidden (**modded planets and their space connections remain untouched**).
- **Direct Promethium route:** Adds a direct `Nauvis → Solar System Edge` connection while keeping `Solar System Edge → Shattered Planet` intact.
- **Clean tech tree when planets are hidden:** Moves `unlock-travel-to-space-platforms` (once) to `space-platform-thruster`, `lightning-rod` to `recycling`, and Aquilo recipes to `lithium-processing`, then hides the empty `planet-discovery-*` techs and rewires prerequisites cleanly. Unknown mod effects are never dropped.
- **Strict space-only protection:** Space platform buildings (`thruster`, `asteroid-collector`, `space-platform-hub`) and space-only recipes remain locked to space platforms (`pressure == 0` / `gravity == 0`).
- **Optional crusher tweaks:** Allow crushers (and `crushing` recipes) on Nauvis, and optionally revert the Factorio 2.1 quality module nerf on asteroid reprocessing recipes (both in orbit and on planets).

---

## Startup Settings

| Setting ID | Description | Default | Range |
|---|---|---:|---|
| `nr-biome-distance-percent` | Minimum distance of foreign biome islands (`100%` = `2,500` tiles) | `100` | `25–600` |
| `nr-biome-scale` | Average grid spacing between inner biome island centers (tiles) | `1000` | `400–4000` |
| `nr-foreign-biome-density` | Share of inner cells that receive a foreign biome island (%) | `55` | `10–90` |
| `nr-ore-border-margin` | Safety margin keeping ore patches away from biome borders (tiles, `0` = off) | `80` | `0–250` |
| `nr-island-radius-percent` | Inner biome island base radius (% of grid spacing) | `22` | `10–40` |
| `nr-island-growth-percent` | Radius growth per `1,000` tiles beyond the starting zone (%) | `10` | `0–50` |
| `nr-island-max-growth-percent` | Cap for distance-based island growth (%) | `220` | `100–400` |
| `nr-outer-mega-distance` | Distance from the starting area border to where mega biome islands begin (tiles, `0` = off) | `5000` | `0–50000` |
| `nr-aquilo-land-percent` | Approximate target land share in Aquilo biome islands (%) | `60` | `20–85` |
| `nr-fulgora-land-percent` | Approximate target land share in Fulgora biome islands (%) | `60` | `20–85` |
| `nr-hide-vanilla-planets` | Hide Vulcanus, Gleba, Fulgora, and Aquilo and add direct route to solar system edge | `true` | `bool` |
| `nr-allow-crusher-on-planets` | Allow building and running crushers & `crushing` recipes on Nauvis | `true` | `bool` |
| `nr-allow-reprocessing-quality` | Allow quality modules in asteroid reprocessing recipes (2.1 de-nerf) | `true` | `bool` |

### Advanced Tuning (`config.lua`)
For finer control over biome shape, grid rotation, jitter, mega-island scale/density, Aquilo/Fulgora elevation calibration, Demolisher sub-territory size, Nauvis ore protection, and ocean collision blocking, edit **`config.lua`** directly (every value is thoroughly documented in-file).

---

## Compatibility
- **Modded planets:** Untouched (only the four vanilla planets `vulcanus`, `gleba`, `fulgora`, `aquilo` are affected when `nr-hide-vanilla-planets` is enabled; connections involving modded planets are preserved).
- **Redrawn Space Connections:** Supported via `redrawn_connections_exclude` / `redrawn_connections_keep`.
- **QoL mods** (e.g. Squeak Through, Rate Calculator, FNEI): Compatible.
- **Not compatible** with other *"Everything on Nauvis"* mods that overwrite `nauvis.map_gen_settings`.

---

## Installation (Manual / Pre-release)
1. Download or clone this repository into your Factorio `mods` folder as `abon_0.9.0`.
2. Ensure **Base** and **Space Age** (`2.1+`) are enabled.
3. Enable **ABON – All Biomes on Nauvis** in the in-game Mods menu.
4. *(Recommended)* Start a new map — world-generation changes only affect newly generated chunks.

---

## Known Notes
- Resource generation respects your map's normal resource frequency sliders. On very low frequency presets (e.g. `25%` and below), rare resources like tungsten ore, sulfuric acid geysers, and fluorine vents will naturally be very sparse — leaving the default frequency setting untouched on these resources is recommended.