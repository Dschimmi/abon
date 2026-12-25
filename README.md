# ABON – All Biomes on Nauvis

> **Status:** Pre-release (`v0.9.8`) – feature-complete prior to the `0.9.9` closed beta and `1.0.0` Mod Portal release.

**ABON** integrates all four *Space Age* planet biomes (**Vulcanus, Gleba, Fulgora, and Aquilo**) as distant, organically scattered **biome islands** on **Nauvis** — designed for train and megabase players who want full *Space Age* progression without forced multi-planet juggling. Space platforms and **Promethium** remain fully playable.

- **Factorio version:** `2.1`
- **Dependencies:** `base >= 2.1.0`, `space-age >= 2.1.0`
- **Author:** Dschimmi
- **Languages:** English (`en`), German (`de`), Polish (`pl`)
- **Repository:** <https://github.com/Dschimmi/abon>

---

## Features

### World Generation & Biome Islands
- **Nauvis stays Nauvis (scales with Starting Area):** All biome island geometry scales linearly with Factorio's vanilla **Starting area** slider (`starting_area_radius / 150`). At `100%`, a pure Nauvis buffer of **`2,500` tiles beyond the vanilla starting area** (`2,650` tiles from spawn) stays free of foreign biome islands.
- **Four cardinal directions:**
  - **North:** Aquilo
  - **South:** Vulcanus
  - **West:** Fulgora
  - **East:** Gleba
- **No sliced islands or tiny slivers:** All boundary checks (starting zone, mega transition ring, and organically warped 45° quadrant borders) are evaluated strictly at each island's center `(cx, cy)`. Every biome island spawns whole or not at all.
- **No cityblock lanes:** Uses a rotated, staggered hex-like cell layout with randomized center offsets and organic edge warping (configurable in `config.lua`).
- **Two scale tiers + distance growth:**
  - With **mega biome islands enabled** (`nr-outer-mega-distance > 0`): compact inner biome islands inside the inner zone, transitioning to a `2×` mega grid where same-biome mega islands merge seamlessly into huge **super-cells** (7-hex-cell field, configurable cap `supercell_max_radius_ratio = 0.70` in `config.lua`).
  - With **mega biome islands disabled** (`nr-outer-mega-distance = 0`): radial `log2`-based distance scaling grows both inner island **size and center-to-center spacing** proportionally (`+10%` per `1,000` tiles by default), making distant islands larger and rarer with zero overlaps.
- **Ore safety margin:** Prevents cut-off patches at biome borders (for foreign resources and, by default, also for Nauvis resources outside the starting zone).
- **Configurable land/ocean balance & vanilla cliffs:** Adjustable land share for **Aquilo** and **Fulgora** biome islands without modifying the standalone planets. Interior Aquilo cliffs are disabled (`cliffiness = 0`) to match vanilla *Space Age*.

### Strict Biome Separation & Resource Guarantee
- **Terrain, ores, plants, trees, and decoratives** are gated strictly to their native biome — including prototypes placed implicitly via `autoplace.control` or `autoplace.tile_restriction` (e.g. Gleba plants).
- **Enemies stay in their biomes:**
  - **Demolishers** spawn exclusively on Vulcanus biome islands (`+23` real-tile coastal territory margin so every Vulcanus chunk is covered, `1` cohesive territory per inner island, vanilla `~768`-tile sub-grid on mega islands, configurable `vulcanus_lava_border_margin = 24` keeping lava inside Vulcanus rock, and a strict 4-edge bridge handler in `control.lua` preventing isolated territory boxes). Demolisher strength scales beyond the starting zone.
  - **Biter and pentapod expansion nests** placed across biome borders on `nauvis` are removed via `control.lua`.
- **Tech-gated resource fallback guarantee:** Optional runtime safeguard in `control.lua` for `tungsten-ore`, `calcite`, `sulfuric-acid-geyser`, `scrap`, `lithium-brine`, and `fluorine-vent` that operates exclusively in newly generated, unexplored solid biome chunks on `nauvis`. Activates per resource only after its entry technology prerequisites are met and no usable deposits exist (all vents at `minimum_resource_amount` or solid ores depleted), places one small deposit after `40` solid biome chunks (configurable), and immediately deactivates again. Respects `size = 0`.
- **No Nauvis freezing or lightning:** Aquilo freezing and Fulgora lightning remain disabled on Nauvis.
- **Impassable oil & ammoniacal oceans:** Adds `collision_mask.layers.player = true` to the oil ocean and ammoniacal ocean tiles so players on foot, biters, cars, and tanks cannot cross them — while **Mech Armor** still flies over them and foundations, ice platforms, offshore pumps, and elevated rails keep working normally. Gleba swamps remain passable.

### Native-Biome Building Rules
Standard buildings (belts, inserters, assemblers, furnaces, trains, etc.) work everywhere. On `nauvis`, the six planet-specific buildings are restricted strictly to their native biome tiles — inspecting up to **two tile layers deep** (`double_hidden_tile → hidden_tile → name`), so concrete, foundation, and ice platforms work accurately:

| Building | Allowed Native Ground (incl. concrete / proper platform) |
|---|---|
| **Foundry** | Vulcanus tiles or foundation on lava |
| **Agricultural Tower** | Gleba tiles (incl. artificial/overgrown soils) |
| **Biochamber** | Gleba tiles or foundation on Gleba wetlands |
| **Biolab** | Gleba tiles or foundation on Gleba wetlands |
| **Electromagnetic Plant** | Fulgora tiles or foundation on oil ocean |
| **Cryogenic Plant** | Aquilo tiles or ice platform (+ concrete) |

Misplaced buildings are removed immediately, show a warning with the invalid-build sound, and refund the exact item **including quality** (blueprints/ghosts are simply cancelled).

### Space Platforms, Tech Tree & Optional Tweaks
- **Optional vanilla planets:** By default, Vulcanus, Gleba, Fulgora, and Aquilo are hidden (**modded planets and their space connections remain untouched**).
- **Direct Promethium route:** Adds a direct `Nauvis → Solar System Edge` connection while keeping `Solar System Edge → Shattered Planet` intact.
- **Clean tech tree when planets are hidden:** Moves `unlock-travel-to-space-platforms` (once) directly to `space-platform` (fallback: `space-platform-thruster`), decouples planet-science entry techs behind `space-science-pack` (stationary platform sufficient), moves Aquilo recipes to `lithium-processing`, hides empty `planet-discovery-*` techs, and rewires prerequisites cleanly without dropping unknown mod effects.
- **Conditional vanilla lightning attractors:** Both `lightning-rod` and `lightning-collector` (items, recipes, recycling recipes, and the `lightning-collector` tech) are automatically hidden when no active planet has `lightning_properties` and no visible mod recipe requires them. Modded lightning attractors and `fulgoran-ruin-attractor` remain untouched.
- **Strict space-only protection:** Space platform buildings (`thruster`, `asteroid-collector`, `space-platform-hub`) and space-only recipes remain locked to space platforms (`pressure == 0` / `gravity == 0`).
- **Optional crusher tweaks:** Allow crushers (and `crushing` recipes) on Nauvis, and optionally revert the Factorio 2.1 quality module nerf on asteroid reprocessing recipes (both in orbit and on planets).

---

## Startup Settings

All tile/distance settings below are calibrated for **100% vanilla Starting area** (`starting_area_radius = 150` tiles) and scale linearly with Factorio's **Starting area** slider.

| Setting ID | Description | Default | Range |
|---|---|---:|---|
| `nr-biome-scale` | Average grid spacing between inner biome island centers (tiles at `100%` starting area) | `1000` | `400–4000` |
| `nr-foreign-biome-density` | Share of inner cells outside the Nauvis buffer that receive a foreign biome island (%) | `55` | `10–90` |
| `nr-ore-border-margin` | Safety margin keeping ore patches away from biome borders (tiles at `100%`, `0` = off) | `80` | `0–250` |
| `nr-island-radius-percent` | Inner biome island base radius (% of grid spacing) | `22` | `10–40` |
| `nr-island-growth-percent` | Radius growth per `1,000` tiles beyond the Nauvis buffer (at `100%`, `0` = off) | `10` | `0–50` |
| `nr-island-max-growth-percent` | Cap for distance-based island growth (%) | `220` | `100–400` |
| `nr-outer-mega-distance` | Width of the inner biome island zone after the pure Nauvis buffer before mega biome islands begin (tiles at `100%`, `0` = mega off) | `5000` | `0–50000` |
| `nr-aquilo-land-percent` | Approximate target land share in Aquilo biome islands (%) | `60` | `20–85` |
| `nr-fulgora-land-percent` | Approximate target land share in Fulgora biome islands (%) | `60` | `20–85` |
| `nr-hide-vanilla-planets` | Hide Vulcanus, Gleba, Fulgora, and Aquilo and add direct route to solar system edge | `true` | `bool` |
| `nr-allow-crusher-on-planets` | Allow building and running crushers & `crushing` recipes on Nauvis | `true` | `bool` |
| `nr-allow-reprocessing-quality` | Allow quality modules in asteroid reprocessing recipes (2.1 de-nerf) | `true` | `bool` |

### Advanced Tuning (`config.lua`)
For advanced fine-tuning (Aquilo/Fulgora elevation calibration, grid rotation, jitter, edge warps, mega super-cell radius cap `supercell_max_radius_ratio`, Demolisher territory sizing/margins, lava border margin, Nauvis ore protection, ocean collision blocking, and the tech-gated resource fallback override), see **`config.lua`**. All defaults were determined through extensive playtesting and are documented in German in-file; only change values if you understand their impact.

---

## Compatibility
- **Modded planets:** Untouched (only the four vanilla planets `vulcanus`, `gleba`, `fulgora`, `aquilo` are affected when `nr-hide-vanilla-planets` is enabled; connections involving modded planets are preserved).
- **Redrawn Space Connections:** Supported via `redrawn_connections_exclude` / `redrawn_connections_keep`.
- **QoL mods** (e.g. Squeak Through, Rate Calculator, FNEI): Compatible.
- **Declared incompatible mods (`!` conflicts in `info.json`):** `quirkycat_everything_on_nauvis`, `EverythingOnNauvis`, `EverythingOnNauvis-morganc`, `EON-FulgoraDiscovered`, `SpaceAgeWithoutSpace`, `NauvisWithEverything`, `onlyNauvis`, `SpaceAgeLite`, `gz-terra`.

---

## Installation (Manual / Pre-release)
1. Download or clone this repository into your Factorio `mods` folder as `abon`.
2. Ensure **Base** and **Space Age** (`2.1+`) are enabled.
3. Enable **ABON – All Biomes on Nauvis** in the in-game Mods menu.
4. *(Recommended)* Start a new map — world-generation changes only affect newly generated chunks.

---

## Known Notes
- Resource generation respects your map's normal resource frequency sliders. On very low frequency presets (e.g. `25%` and below), rare resources like tungsten ore, sulfuric acid geysers, and fluorine vents will naturally be very sparse — leaving the default frequency setting untouched on these resources is recommended.