local cfg = require("config")

local nauvis = data.raw.planet and data.raw.planet.nauvis
if not nauvis or not nauvis.map_gen_settings then return end

-- Basiswerte bei Vanilla-Startgebiet = 100 % (live gemessener starting_area_radius = 150 Tiles):
-- 0..150 = Vanilla-Startgebiet, 150..2650 = 2.500 Tiles reines Nauvis (skaliert linear via nr_start_scale)
local BASE_START_AREA_RADIUS = 150
local BASE_DISTANCE_TILES = 2500
local base_dist = BASE_START_AREA_RADIUS + BASE_DISTANCE_TILES
local biome_scale = settings.startup["nr-biome-scale"].value
local foreign_density = settings.startup["nr-foreign-biome-density"].value / 100
local nauvis_share = 1 - foreign_density
local ore_margin = settings.startup["nr-ore-border-margin"].value
local island_radius_ratio = settings.startup["nr-island-radius-percent"].value / 100
local island_growth_per_1000 = settings.startup["nr-island-growth-percent"].value / 100
local island_max_growth = math.max(1.0, settings.startup["nr-island-max-growth-percent"].value / 100)
local hide_vanilla = settings.startup["nr-hide-vanilla-planets"].value
local outer_mega_dist = settings.startup["nr-outer-mega-distance"].value
local aquilo_land_pct = settings.startup["nr-aquilo-land-percent"].value
local fulgora_land_pct = settings.startup["nr-fulgora-land-percent"].value
local allow_crusher_on_planets = settings.startup["nr-allow-crusher-on-planets"].value
local allow_reprocessing_quality = settings.startup["nr-allow-reprocessing-quality"].value

-- Festland-Offsets aus config.lua berechnen (Werte unverändert zum Playtest-Stand)
local aquilo_elev_offset = cfg.aquilo_elev_base + (aquilo_land_pct - cfg.aquilo_elev_ref_pct) * cfg.aquilo_elev_per_pct
local fulgora_elev_offset = cfg.fulgora_elev_base + (fulgora_land_pct - cfg.fulgora_elev_ref_pct) * cfg.fulgora_elev_per_pct

-- Biom-IDs:
-- 0 = Nauvis, 1 = Vulcanus, 2 = Gleba, 3 = Fulgora, 4 = Aquilo
local BIOMES = {
  { id = 0, name = "nauvis" },
  { id = 1, name = "vulcanus" },
  { id = 2, name = "gleba" },
  { id = 3, name = "fulgora" },
  { id = 4, name = "aquilo" },
}

local FOREIGN_PLANETS = {
  vulcanus = true,
  gleba = true,
  fulgora = true,
  aquilo = true,
}

local created_expressions = {}
local function sanitize(s)
  return (s:gsub("[^a-zA-Z0-9_]", "_"))
end

local function unique_expr_name(base)
  local final_name = base
  local suffix = 1
  while created_expressions[final_name] do
    suffix = suffix + 1
    final_name = base .. "_" .. tostring(suffix)
  end
  created_expressions[final_name] = true
  return final_name
end

local function pick_expr(...)
  for i = 1, select("#", ...) do
    local name = select(i, ...)
    if name and data.raw["noise-expression"][name] then
      return name
    end
  end
  return nil
end

local function normalize_expr(expr)
  if expr == nil then return nil end
  if type(expr) == "number" then return tostring(expr) end
  if type(expr) ~= "string" then return nil end
  if expr:match("^[a-zA-Z0-9_%-]+$") and expr:find("%-") and data.raw["noise-expression"][expr] then
    return "var('" .. expr .. "')"
  end
  return expr
end

-- ============================================================================
-- 1. ZENTRALES BIOM-FELD (Gedrehtes Hex-Zellmitten-Modell aus config.lua)
-- ============================================================================
-- Alle Grenzen (Startzone, Mega-Ring, verzahnte 45°-Quadranten) werden ausschließlich
-- am Mittelpunkt (cx, cy) jeder Biom-Insel geprüft -> null abgeschnittene Biom-Inseln!
-- Durch Rotation + Hex-Zeilenversatz verschwinden Cityblock-/Perlenketten-Gassen.
-- Norden = -Y (Aquilo), Süden = +Y (Vulcanus), Westen = -X (Fulgora), Osten = +X (Gleba).

local mega_enabled = (outer_mega_dist > 0)
local rot_rad = math.rad(cfg.raster_rotation_deg)
local cos_r_str = string.format("%.8f", math.cos(rot_rad))
local sin_r_str = string.format("%.8f", math.sin(rot_rad))

local inner_scale = biome_scale
local inner_jitter = cfg.inner_jitter
local inner_max_radius = math.floor(inner_scale * 0.29)
local inner_base_radius = math.floor(inner_scale * island_radius_ratio)
local inner_warp_scale = math.max(140, math.floor(inner_scale * cfg.inner_warp_scale_ratio))
local inner_warp_amp = math.floor(inner_scale * cfg.inner_warp_amp_ratio)

local mega_scale = biome_scale * cfg.mega_scale_factor
local mega_jitter = cfg.mega_jitter
local mega_max_radius = math.floor(mega_scale * cfg.mega_max_radius_ratio)
local mega_base_radius = math.floor(mega_scale * cfg.mega_base_radius_ratio)
local mega_warp_scale = math.max(260, math.floor(mega_scale * cfg.mega_warp_scale_ratio))
local mega_warp_amp = math.floor(mega_scale * cfg.mega_warp_amp_ratio)
local mega_nauvis_share = nauvis_share * cfg.mega_nauvis_share_factor
local outer_ring_dist = base_dist + outer_mega_dist

local quad_warp_scale = math.max(300, math.floor(mega_scale * cfg.quadrant_warp_scale_ratio))
local quad_warp_amp = math.floor(mega_scale * cfg.quadrant_warp_amp_ratio)

-- Hilfsfunktion: gleichmäßig verteilter Hash [0,1) pro ganzzahliger Zelle (gx, gy)
local function cell_hash_expr(gx_name, gy_name, scale_val, seed_val)
  return "voronoi_cell_id{x = (" .. gx_name .. " + 100.5) * " .. tostring(scale_val) ..
    ", y = (" .. gy_name .. " + 200.5) * " .. tostring(scale_val) ..
    ", seed0 = map_seed, seed1 = " .. tostring(seed_val) ..
    ", grid_size = " .. tostring(scale_val) ..
    ", distance_type = 'euclidean', jitter = 0}"
end

local in_outer_limit_expr = mega_enabled
  and (" * (nr_in_cdist < (" .. tostring(outer_ring_dist) .. " - nr_in_r * 0.5))")
  or ""

local mg_valid_expr = mega_enabled
  and ("(nr_mg_cdist >= (" .. tostring(outer_ring_dist) .. " + nr_mg_r * 0.5)) * (nr_mg_h_spawn >= " .. tostring(mega_nauvis_share) .. ")")
  or "0"

local function biome_from_center_expr(cx_name, cy_name)
  local qcx = cx_name .. " + basis_noise{x = " .. cx_name .. ", y = " .. cy_name ..
    ", seed0 = map_seed, seed1 = 5101, input_scale = 1/" .. tostring(quad_warp_scale) ..
    ", output_scale = " .. tostring(quad_warp_amp) .. "}"
  local qcy = cy_name .. " + basis_noise{x = " .. cx_name .. ", y = " .. cy_name ..
    ", seed0 = map_seed, seed1 = 5102, input_scale = 1/" .. tostring(quad_warp_scale) ..
    ", output_scale = " .. tostring(quad_warp_amp) .. "}"
  return {
    expression = "if(abs(nr_qcy) >= abs(nr_qcx), if(nr_qcy < 0, 4, 1), if(nr_qcx < 0, 3, 2))",
    local_expressions = {
      nr_qcx = qcx,
      nr_qcy = qcy,
    }
  }
end

local in_biome_def = biome_from_center_expr("nr_in_cx", "nr_in_cy")
local mg_biome_def = biome_from_center_expr("nr_mg_cx", "nr_mg_cy")

data:extend({
  -- Linearer Skalierungsfaktor aus Vanillas Startgebiet-Slider (100 % = 150 Tiles)
  -- Schutz max(0.05, ...) verhindert Division durch 0 bei extremen Mod-Werten
  {
    type = "noise-expression",
    name = "nr_start_scale",
    expression = "max(0.05, starting_area_radius / " .. tostring(BASE_START_AREA_RADIUS) .. ")"
  },
  -- Skalierte Koordinaten für die gesamte Biom-Geometrie (Ressourcen/Terrain bleiben unskaliert!)
  {
    type = "noise-expression",
    name = "nr_sx",
    expression = "x / nr_start_scale"
  },
  {
    type = "noise-expression",
    name = "nr_sy",
    expression = "y / nr_start_scale"
  },

  -- Referenz-Distanz ab Startgrenze im skalierten Raum (u. a. für Demolisher-Größen-Skalierung)
  {
    type = "noise-expression",
    name = "nr_d_start",
    expression = "((nr_sx^2 + nr_sy^2)^0.5) - " .. tostring(base_dist)
  },

  -- Gedrehte Koordinaten (bricht waagerechte/senkrechte Cityblock-Gassen)
  {
    type = "noise-expression",
    name = "nr_rx",
    expression = "nr_sx * " .. cos_r_str .. " - nr_sy * " .. sin_r_str
  },
  {
    type = "noise-expression",
    name = "nr_ry",
    expression = "nr_sx * " .. sin_r_str .. " + nr_sy * " .. cos_r_str
  },

  -- Organisch verzerrte Koordinaten im gedrehten Rasterraum
  {
    type = "noise-expression",
    name = "nr_wx",
    expression = "nr_rx + basis_noise{x = nr_sx, y = nr_sy, seed0 = map_seed, seed1 = 1101, input_scale = 1/" .. tostring(inner_warp_scale) .. ", output_scale = " .. tostring(inner_warp_amp) .. "}"
  },
  {
    type = "noise-expression",
    name = "nr_wy",
    expression = "nr_ry + basis_noise{x = nr_sx, y = nr_sy, seed0 = map_seed, seed1 = 2202, input_scale = 1/" .. tostring(inner_warp_scale) .. ", output_scale = " .. tostring(inner_warp_amp) .. "}"
  },
  {
    type = "noise-expression",
    name = "nr_mega_wx",
    expression = "nr_rx + basis_noise{x = nr_sx, y = nr_sy, seed0 = map_seed, seed1 = 1201, input_scale = 1/" .. tostring(mega_warp_scale) .. ", output_scale = " .. tostring(mega_warp_amp) .. "}"
  },
  {
    type = "noise-expression",
    name = "nr_mega_wy",
    expression = "nr_ry + basis_noise{x = nr_sx, y = nr_sy, seed0 = map_seed, seed1 = 2302, input_scale = 1/" .. tostring(mega_warp_scale) .. ", output_scale = " .. tostring(mega_warp_amp) .. "}"
  },

  -- ----------------------- INNERE BIOM-INSELN (Hex-Versatz) -----------------
  {
    type = "noise-expression",
    name = "nr_in_gy",
    expression = "floor(nr_wy / " .. tostring(inner_scale) .. ")"
  },
  {
    type = "noise-expression",
    name = "nr_in_row_shift",
    expression = "(nr_in_gy - 2 * floor(nr_in_gy / 2)) * " .. tostring(inner_scale * 0.5)
  },
  {
    type = "noise-expression",
    name = "nr_in_gx",
    expression = "floor((nr_wx - nr_in_row_shift) / " .. tostring(inner_scale) .. ")"
  },
  {
    type = "noise-expression",
    name = "nr_in_rcx",
    expression = "(nr_in_gx + 0.5 + (nr_h_jx - 0.5) * " .. tostring(2 * inner_jitter) .. ") * " .. tostring(inner_scale) .. " + nr_in_row_shift",
    local_expressions = {
      nr_h_jx = cell_hash_expr("nr_in_gx", "nr_in_gy", inner_scale, 3101),
    }
  },
  {
    type = "noise-expression",
    name = "nr_in_rcy",
    expression = "(nr_in_gy + 0.5 + (nr_h_jy - 0.5) * " .. tostring(2 * inner_jitter) .. ") * " .. tostring(inner_scale),
    local_expressions = {
      nr_h_jy = cell_hash_expr("nr_in_gx", "nr_in_gy", inner_scale, 3102),
    }
  },
  -- Zurück in echte Weltkoordinaten drehen (damit N/S/W/O exakt stimmen!)
  {
    type = "noise-expression",
    name = "nr_in_cx",
    expression = "nr_in_rcx * " .. cos_r_str .. " + nr_in_rcy * " .. sin_r_str
  },
  {
    type = "noise-expression",
    name = "nr_in_cy",
    expression = "-nr_in_rcx * " .. sin_r_str .. " + nr_in_rcy * " .. cos_r_str
  },
  {
    type = "noise-expression",
    name = "nr_in_r",
    expression = "min(" .. tostring(inner_max_radius) .. ", " .. tostring(inner_base_radius) .. " * nr_growth * (0.78 + 0.44 * nr_h_r))",
    local_expressions = {
      nr_h_r = cell_hash_expr("nr_in_gx", "nr_in_gy", inner_scale, 3103),
      nr_cdist = "(nr_in_cx^2 + nr_in_cy^2)^0.5",
      nr_growth = "min(" .. tostring(island_max_growth) .. ", 1 + " .. tostring(island_growth_per_1000) .. " * max(0, nr_cdist - " .. tostring(base_dist) .. ") / 1000)",
    }
  },
  {
    type = "noise-expression",
    name = "nr_in_d",
    expression = "((nr_wx - nr_in_rcx)^2 + (nr_wy - nr_in_rcy)^2)^0.5"
  },
  {
    type = "noise-expression",
    name = "nr_in_valid",
    expression = "(nr_in_cdist >= (" .. tostring(base_dist) .. " + nr_in_r))" .. in_outer_limit_expr .. " * (nr_in_h_spawn >= " .. tostring(nauvis_share) .. ")",
    local_expressions = {
      nr_in_cdist = "(nr_in_cx^2 + nr_in_cy^2)^0.5",
      nr_in_h_spawn = cell_hash_expr("nr_in_gx", "nr_in_gy", inner_scale, 3104),
    }
  },
  {
    type = "noise-expression",
    name = "nr_in_biome",
    expression = in_biome_def.expression,
    local_expressions = in_biome_def.local_expressions,
  },
  {
    type = "noise-expression",
    name = "nr_in_hit",
    expression = "nr_in_valid * (nr_in_d <= nr_in_r)"
  },

  -- ----------------------- ÄUSSERE MEGA-BIOM-INSELN (Hex-Versatz) -----------
  {
    type = "noise-expression",
    name = "nr_mg_gy",
    expression = "floor(nr_mega_wy / " .. tostring(mega_scale) .. ")"
  },
  {
    type = "noise-expression",
    name = "nr_mg_row_shift",
    expression = "(nr_mg_gy - 2 * floor(nr_mg_gy / 2)) * " .. tostring(mega_scale * 0.5)
  },
  {
    type = "noise-expression",
    name = "nr_mg_gx",
    expression = "floor((nr_mega_wx - nr_mg_row_shift) / " .. tostring(mega_scale) .. ")"
  },
  {
    type = "noise-expression",
    name = "nr_mg_rcx",
    expression = "(nr_mg_gx + 0.5 + (nr_h_mjx - 0.5) * " .. tostring(2 * mega_jitter) .. ") * " .. tostring(mega_scale) .. " + nr_mg_row_shift",
    local_expressions = {
      nr_h_mjx = cell_hash_expr("nr_mg_gx", "nr_mg_gy", mega_scale, 4101),
    }
  },
  {
    type = "noise-expression",
    name = "nr_mg_rcy",
    expression = "(nr_mg_gy + 0.5 + (nr_h_mjy - 0.5) * " .. tostring(2 * mega_jitter) .. ") * " .. tostring(mega_scale),
    local_expressions = {
      nr_h_mjy = cell_hash_expr("nr_mg_gx", "nr_mg_gy", mega_scale, 4102),
    }
  },
  {
    type = "noise-expression",
    name = "nr_mg_cx",
    expression = "nr_mg_rcx * " .. cos_r_str .. " + nr_mg_rcy * " .. sin_r_str
  },
  {
    type = "noise-expression",
    name = "nr_mg_cy",
    expression = "-nr_mg_rcx * " .. sin_r_str .. " + nr_mg_rcy * " .. cos_r_str
  },
  {
    -- Wachstumskonstante (+10 % / 1.000 Tiles) gilt jetzt auch für Mega-Biom-Inseln!
    type = "noise-expression",
    name = "nr_mg_r",
    expression = "min(" .. tostring(mega_max_radius) .. ", " .. tostring(mega_base_radius) .. " * nr_mg_growth * (0.78 + 0.44 * nr_h_mr))",
    local_expressions = {
      nr_h_mr = cell_hash_expr("nr_mg_gx", "nr_mg_gy", mega_scale, 4103),
      nr_mg_cdist = "(nr_mg_cx^2 + nr_mg_cy^2)^0.5",
      nr_mg_growth = "min(" .. tostring(island_max_growth) .. ", 1 + " .. tostring(island_growth_per_1000) .. " * max(0, nr_mg_cdist - " .. tostring(base_dist) .. ") / 1000)",
    }
  },
  {
    type = "noise-expression",
    name = "nr_mg_d",
    expression = "((nr_mega_wx - nr_mg_rcx)^2 + (nr_mega_wy - nr_mg_rcy)^2)^0.5"
  },
  {
    type = "noise-expression",
    name = "nr_mg_valid",
    expression = mg_valid_expr,
    local_expressions = {
      nr_mg_cdist = "(nr_mg_cx^2 + nr_mg_cy^2)^0.5",
      nr_mg_h_spawn = cell_hash_expr("nr_mg_gx", "nr_mg_gy", mega_scale, 4104),
    }
  },
  {
    type = "noise-expression",
    name = "nr_mg_biome",
    expression = mg_biome_def.expression,
    local_expressions = mg_biome_def.local_expressions,
  },
  {
    type = "noise-expression",
    name = "nr_mg_hit",
    expression = "nr_mg_valid * (nr_mg_d <= nr_mg_r)"
  },

  -- ----------------------- ERGEBNIS & ERZ-SICHERHEITSSAUM -------------------
  {
    -- 0 = Nauvis, 1 = Vulcanus (S), 2 = Gleba (O), 3 = Fulgora (W), 4 = Aquilo (N)
    type = "noise-expression",
    name = "nr_biome_id",
    expression = "if(nr_mg_hit, nr_mg_biome, if(nr_in_hit, nr_in_biome, 0))"
  },
  {
    -- 1, wenn das Tile mind. `ore_margin` Tiles tief innerhalb seiner Biom-Insel liegt
    type = "noise-expression",
    name = "nr_ore_safe",
    expression = "if(nr_mg_hit, (nr_mg_r - nr_mg_d) >= nr_m, if(nr_in_hit, (nr_in_r - nr_in_d) >= nr_m, 0))",
    local_expressions = {
      nr_m = tostring(ore_margin),
    }
  },
  {
    -- 1, wenn ein Nauvis-Tile mind. `ore_margin` Tiles außerhalb aktiver Biom-Inseln liegt
    type = "noise-expression",
    name = "nr_nauvis_ore_safe",
    expression = "if(nr_in_valid, (nr_in_d - nr_in_r) >= nr_m, 1) * if(nr_mg_valid, (nr_mg_d - nr_mg_r) >= nr_m, 1)",
    local_expressions = {
      nr_m = tostring(ore_margin),
    }
  }
})

for _, n in ipairs({
  "nr_d_start", "nr_rx", "nr_ry", "nr_wx", "nr_wy", "nr_mega_wx", "nr_mega_wy",
  "nr_in_gy", "nr_in_row_shift", "nr_in_gx", "nr_in_rcx", "nr_in_rcy", "nr_in_cx", "nr_in_cy",
  "nr_in_r", "nr_in_d", "nr_in_valid", "nr_in_biome", "nr_in_hit",
  "nr_mg_gy", "nr_mg_row_shift", "nr_mg_gx", "nr_mg_rcx", "nr_mg_rcy", "nr_mg_cx", "nr_mg_cy",
  "nr_mg_r", "nr_mg_d", "nr_mg_valid", "nr_mg_biome", "nr_mg_hit",
  "nr_biome_id", "nr_ore_safe", "nr_nauvis_ore_safe"
}) do
  created_expressions[n] = true
end

-- Kapselt autoplace.probability_expression / richness_expression inklusive
-- lokaler Variablen (z. B. region_box, multiplier) und local_functions!
local wrapped_cache = {}
local function wrap_proto_autoplace_expr(proto, kind, entry_name, field_name, tag)
  local raw = proto.autoplace and proto.autoplace[field_name]
  if raw == nil then return nil end

  local locals = proto.autoplace.local_expressions
  local local_funcs = proto.autoplace.local_functions
  if not locals and not local_funcs then
    return raw
  end

  local cache_key = kind .. "|" .. entry_name .. "|" .. field_name
  if wrapped_cache[cache_key] then
    return wrapped_cache[cache_key]
  end

  local expr_str = normalize_expr(raw)
  if not expr_str then return nil end

  local wrapper_name = unique_expr_name("nr_src_" .. tag .. "_" .. sanitize(kind .. "_" .. entry_name))
  local def = {
    type = "noise-expression",
    name = wrapper_name,
    expression = expr_str,
  }
  if locals then
    def.local_expressions = table.deepcopy(locals)
  end
  if local_funcs then
    def.local_functions = table.deepcopy(local_funcs)
  end
  data:extend({ def })

  wrapped_cache[cache_key] = wrapper_name
  return wrapper_name
end

-- Baut eine zusammengesetzte Noise-Expression aus { [biome_id] = expr_string }
local function make_biome_switch_expression(name, branches, fallback_str, gate_foreign_ores)
  local local_exprs = {}
  local ids = {}
  local has_foreign = false
  for id, raw_expr in pairs(branches) do
    local norm = normalize_expr(raw_expr)
    if norm then
      table.insert(ids, id)
      local_exprs["nr_e" .. tostring(id)] = norm
      if id ~= 0 then has_foreign = true end
    end
  end
  table.sort(ids)

  if #ids == 0 then return nil end

  local all_same = true
  local first_expr = local_exprs["nr_e" .. tostring(ids[1])]
  for i = 2, #ids do
    if local_exprs["nr_e" .. tostring(ids[i])] ~= first_expr then
      all_same = false
      break
    end
  end

  local use_foreign_ore_gate = gate_foreign_ores and has_foreign and (ore_margin > 0)
  local use_nauvis_ore_gate = gate_foreign_ores and cfg.protect_nauvis_ores and (ore_margin > 0)
  local use_ore_gate = use_foreign_ore_gate or use_nauvis_ore_gate

  local expr_body
  if #ids == 5 and all_same and not use_ore_gate then
    return first_expr
  elseif all_same and not use_ore_gate then
    local mask_parts = {}
    for _, id in ipairs(ids) do
      table.insert(mask_parts, "(nr_biome_id == " .. tostring(id) .. ")")
    end
    local_exprs = { nr_val = first_expr }
    expr_body = "if(" .. table.concat(mask_parts, " + ") .. ", nr_val, " .. fallback_str .. ")"
  else
    expr_body = fallback_str
    for i = #ids, 1, -1 do
      local id = ids[i]
      local cond = "(nr_biome_id == " .. tostring(id) .. ")"
      if id ~= 0 and use_foreign_ore_gate then
        cond = cond .. " * nr_ore_safe"
      elseif id == 0 and use_nauvis_ore_gate then
        cond = cond .. " * nr_nauvis_ore_safe"
      end
      expr_body = "if(" .. cond .. ", nr_e" .. tostring(id) .. ", " .. expr_body .. ")"
    end
  end

  local final_name = unique_expr_name(name)
  data:extend({
    {
      type = "noise-expression",
      name = final_name,
      expression = expr_body,
      local_expressions = local_exprs,
    }
  })

  return final_name
end

-- ============================================================================
-- 2. TERRAIN-EIGENSCHAFTEN & AUTOPLACE-SETTINGS ZUSAMMENFÜHREN
-- ============================================================================
local nauvis_mgs = nauvis.map_gen_settings
nauvis_mgs.property_expression_names = nauvis_mgs.property_expression_names or {}
nauvis_mgs.autoplace_controls = nauvis_mgs.autoplace_controls or {}
nauvis_mgs.autoplace_settings = nauvis_mgs.autoplace_settings or {}

local original_nauvis_props = table.deepcopy(nauvis_mgs.property_expression_names)

local NAUVIS_PROP_FALLBACKS = {
  elevation = { "elevation_nauvis" },
  temperature = { "temperature_basic", "temperature_nauvis" },
  moisture = { "moisture_basic", "moisture_nauvis" },
  aux = { "aux_nauvis", "aux_basic" },
  cliffiness = { "cliffiness_nauvis", "cliffiness_basic" },
  cliff_elevation = { "cliff_elevation_nauvis", "cliff_elevation_from_elevation" },
  enemy_base_frequency = { "enemy_base_frequency" },
  enemy_base_radius = { "enemy_base_radius" },
}

local TRACKED_PROPS = {
  { key = "elevation", fallback = "0" },
  { key = "temperature", fallback = "15" },
  { key = "moisture", fallback = "0.5" },
  { key = "aux", fallback = "0.5" },
  { key = "cliffiness", fallback = "0" },
  { key = "cliff_elevation", fallback = "10" },
  { key = "enemy_base_frequency", fallback = "1" },
  { key = "enemy_base_radius", fallback = "1" },
}

for _, prop in ipairs(TRACKED_PROPS) do
  local key = prop.key
  local branches = {}
  local has_nauvis = false

  for _, b in ipairs(BIOMES) do
    local planet = data.raw.planet[b.name]
    if planet and planet.map_gen_settings then
      local p_props = (b.id == 0) and original_nauvis_props or (planet.map_gen_settings.property_expression_names or {})
      local expr = p_props[key]

      if not expr or expr == key then
        if b.id == 0 and NAUVIS_PROP_FALLBACKS[key] then
          local fb_name = pick_expr(table.unpack(NAUVIS_PROP_FALLBACKS[key]))
          if fb_name == key then
            local raw = data.raw["noise-expression"][fb_name]
            expr = raw and raw.expression or nil
          else
            expr = fb_name
          end
        end
      end

      -- Fremde Biome ohne eigene cliff_settings (z. B. Aquilo) erhalten cliffiness = 0,
      -- damit Nauvis' cliff_settings dort keine Klippen erzeugen
      if key == "cliffiness" and b.id ~= 0 and not planet.map_gen_settings.cliff_settings then
        expr = "0"
      end

      if expr and expr ~= key then
        -- Gemessene Festland-Offsets nur für Nauvis' Aquilo-/Fulgora-Biom-Inseln anwenden
        -- (die Planeten Aquilo und Fulgora selbst bleiben unverändert!)
        if key == "elevation" then
          if b.id == 4 and aquilo_elev_offset ~= 0 then
            expr = "(" .. normalize_expr(expr) .. ") + (" .. tostring(aquilo_elev_offset) .. ")"
          elseif b.id == 3 and fulgora_elev_offset ~= 0 then
            expr = "(" .. normalize_expr(expr) .. ") + (" .. tostring(fulgora_elev_offset) .. ")"
          end
        end
        branches[b.id] = expr
        if b.id == 0 then has_nauvis = true end
      end
    end
  end

  if has_nauvis then
    local switched = make_biome_switch_expression("nr_prop_" .. sanitize(key), branches, prop.fallback, false)
    if switched then
      nauvis_mgs.property_expression_names[key] = switched
    end
  end
end

-- Originale Autoplace-Controls je Planet sichern, BEVOR wir Nauvis erweitern
local original_planet_controls = {}
for _, b in ipairs(BIOMES) do
  local planet = data.raw.planet[b.name]
  local controls = planet and planet.map_gen_settings and planet.map_gen_settings.autoplace_controls
  if controls then
    original_planet_controls[b.id] = table.deepcopy(controls)
  else
    original_planet_controls[b.id] = {}
  end
end

-- Autoplace-Controls aller anderen Planeten auf Nauvis verfügbar machen
for _, b in ipairs(BIOMES) do
  if b.id ~= 0 then
    for ctrl_name, ctrl_val in pairs(original_planet_controls[b.id]) do
      if nauvis_mgs.autoplace_controls[ctrl_name] == nil then
        nauvis_mgs.autoplace_controls[ctrl_name] = table.deepcopy(ctrl_val)
      end
    end
  end
end

-- Einmaliger Entity-Prototyp-Index (fängt auch Mod-Entity-Typen ab)
local entity_lookup = {}
local NON_ENTITY_TYPES = {
  ["tile"] = true,
  ["optimized-decorative"] = true,
  ["recipe"] = true,
  ["item"] = true,
  ["fluid"] = true,
  ["technology"] = true,
  ["noise-expression"] = true,
  ["noise-function"] = true,
  ["autoplace-control"] = true,
  ["planet"] = true,
  ["space-location"] = true,
  ["space-connection"] = true,
  ["ambient-sound"] = true,
  ["virtual-signal"] = true,
  ["shortcut"] = true,
}

for proto_type, bucket in pairs(data.raw) do
  if not NON_ENTITY_TYPES[proto_type] and type(bucket) == "table" then
    for proto_name, proto in pairs(bucket) do
      if type(proto) == "table" and proto.autoplace then
        entity_lookup[proto_name] = proto
      end
    end
  end
end

local function get_proto(kind, name)
  if kind == "tile" then
    return data.raw.tile and data.raw.tile[name]
  elseif kind == "decorative" then
    return data.raw["optimized-decorative"] and data.raw["optimized-decorative"][name]
  else
    return entity_lookup[name]
  end
end

local function get_proto_bucket(kind)
  if kind == "tile" then
    return data.raw.tile or {}
  elseif kind == "decorative" then
    return data.raw["optimized-decorative"] or {}
  else
    return entity_lookup
  end
end

-- Ermittelt passende Biome über autoplace.tile_restriction (unterstützt Strings & Übergangspaare)
local function collect_tile_restriction_biomes(restriction, tile_biomes)
  if not restriction then return nil end
  local matched = {}
  local found = false

  local function add_tile(tname)
    local bs = type(tname) == "string" and tile_biomes[tname]
    if bs then
      for bid, _ in pairs(bs) do
        matched[bid] = true
        found = true
      end
    end
  end

  if type(restriction) == "string" then
    add_tile(restriction)
  elseif type(restriction) == "table" then
    for _, item in ipairs(restriction) do
      if type(item) == "string" then
        add_tile(item)
      elseif type(item) == "table" then
        if item.first then add_tile(item.first) end
        if item.second then add_tile(item.second) end
        if item[1] then add_tile(item[1]) end
        if item[2] then add_tile(item[2]) end
      end
    end
  end

  return found and matched or nil
end

-- Registry: alle Tiles, Decoratives & Entities je nach Planet erfassen
-- Hinweis: "tile" läuft bewusst zuerst, damit tile_biomes für Decoratives/Entities bereitsteht
local tile_biomes = {}
local KINDS = { "tile", "decorative", "entity" }
for _, kind in ipairs(KINDS) do
  nauvis_mgs.autoplace_settings[kind] = nauvis_mgs.autoplace_settings[kind] or { settings = {} }
  nauvis_mgs.autoplace_settings[kind].settings = nauvis_mgs.autoplace_settings[kind].settings or {}

  local registry = {}
  local planet_props_by_id = {}

  -- A) Explizit in planet.map_gen_settings.autoplace_settings gelistete Einträge
  for _, b in ipairs(BIOMES) do
    local planet = data.raw.planet[b.name]
    local mgs = planet and planet.map_gen_settings
    if mgs then
      planet_props_by_id[b.id] = (b.id == 0) and original_nauvis_props or (mgs.property_expression_names or {})
      local section = mgs.autoplace_settings and mgs.autoplace_settings[kind]
      local settings_tbl = section and section.settings
      if settings_tbl then
        for entry_name, _ in pairs(settings_tbl) do
          if entry_name ~= "out-of-map" then
            registry[entry_name] = registry[entry_name] or {}
            registry[entry_name][b.id] = true
          end
        end
      end
    end
  end

  -- B) Implizit über autoplace.control oder tile_restriction platzierte Pflanzen/Deko/Entities
  --    (z. B. boompuff, stingfrond, lickmaw via "gleba_plants" – verhindert Lecks nach Nauvis!)
  for entry_name, proto in pairs(get_proto_bucket(kind)) do
    if entry_name ~= "out-of-map" and not registry[entry_name] and type(proto) == "table" and proto.autoplace then
      local matched = nil
      local ctrl = proto.autoplace.control
      if ctrl then
        local by_ctrl = {}
        local found = false
        for _, b in ipairs(BIOMES) do
          if original_planet_controls[b.id][ctrl] ~= nil then
            by_ctrl[b.id] = true
            found = true
          end
        end
        if found then
          matched = by_ctrl
        end
      end

      if not matched and kind ~= "tile" and proto.autoplace.tile_restriction then
        matched = collect_tile_restriction_biomes(proto.autoplace.tile_restriction, tile_biomes)
      end

      if matched then
        registry[entry_name] = matched
      end
    end
  end

  if kind == "tile" then
    tile_biomes = registry
  end

  for entry_name, biome_set in pairs(registry) do
    local proto = get_proto(kind, entry_name)
    if proto and proto.autoplace then
      if nauvis_mgs.autoplace_settings[kind].settings[entry_name] == nil then
        nauvis_mgs.autoplace_settings[kind].settings[entry_name] = {}
      end

      local prob_key = kind .. ":" .. entry_name .. ":probability"
      local prob_branches = {}
      for biome_id, _ in pairs(biome_set) do
        local p_props = planet_props_by_id[biome_id] or {}
        local expr
        if p_props[prob_key] ~= nil and p_props[prob_key] ~= prob_key then
          expr = p_props[prob_key]
        else
          expr = wrap_proto_autoplace_expr(proto, kind, entry_name, "probability_expression", "p")
        end
        if expr ~= nil then
          prob_branches[biome_id] = expr
        end
      end

      local is_resource = (kind == "entity" and proto.type == "resource")
      local prob_name = make_biome_switch_expression(
        "nr_p_" .. sanitize(kind .. "_" .. entry_name),
        prob_branches,
        "-1000000",
        is_resource
      )
      if prob_name then
        nauvis_mgs.property_expression_names[prob_key] = prob_name
      end

      -- Richness für Entities (z. B. Stein auf Nauvis vs. Gleba, Kohle auf Nauvis vs. Vulcanus)
      if kind == "entity" then
        local rich_key = kind .. ":" .. entry_name .. ":richness"
        local rich_branches = {}
        local has_override = false
        for biome_id, _ in pairs(biome_set) do
          local p_props = planet_props_by_id[biome_id] or {}
          local expr
          if p_props[rich_key] ~= nil and p_props[rich_key] ~= rich_key then
            expr = p_props[rich_key]
            has_override = true
          else
            expr = wrap_proto_autoplace_expr(proto, kind, entry_name, "richness_expression", "r")
          end
          if expr ~= nil then
            rich_branches[biome_id] = expr
          end
        end
        local count = 0
        for _ in pairs(biome_set) do count = count + 1 end
        if count > 1 or has_override then
          local rich_name = make_biome_switch_expression(
            "nr_r_" .. sanitize(kind .. "_" .. entry_name),
            rich_branches,
            "0",
            false
          )
          if rich_name then
            nauvis_mgs.property_expression_names[rich_key] = rich_name
          end
        end
      end
    end
  end
end

-- ============================================================================
-- 2b. DEMOLISHER-TERRITORIEN (strikt auf Vulcanus-Inseln begrenzt)
-- ============================================================================
local vulcanus_planet = data.raw.planet and data.raw.planet.vulcanus
local vulcanus_ts = vulcanus_planet
  and vulcanus_planet.map_gen_settings
  and vulcanus_planet.map_gen_settings.territory_settings

if vulcanus_ts and vulcanus_ts.units and #vulcanus_ts.units > 0 and not nauvis_mgs.territory_settings then
  local units_copy = table.deepcopy(vulcanus_ts.units)
  local unit_count = #units_copy

  -- Exakt synchron zum gedrehten Hex-Zellmitten-Modell aus Abschnitt 1 (Chunk-Mitte +16, +16)
  local demolisher_grid = math.max(256, math.floor(biome_scale * cfg.demolisher_grid_factor))

  local t_in_outer_limit = mega_enabled
    and (" * (nr_t_in_cdist < (" .. tostring(outer_ring_dist) .. " - nr_t_in_r * 0.5))")
    or ""
  local t_mg_valid_expr = mega_enabled
    and ("(nr_t_mg_cdist >= (" .. tostring(outer_ring_dist) .. " + nr_t_mg_r * 0.5)) * (" .. cell_hash_expr("nr_mgx", "nr_mgy", mega_scale, 4104) .. " >= " .. tostring(mega_nauvis_share) .. ")")
    or "0"

  local idx_expr_name = unique_expr_name("nr_demolisher_territory_index")
  local var_expr_name = unique_expr_name("nr_demolisher_variation")

  data:extend({
    {
      -- < 0 = kein Territorium; sonst eindeutige positive Integer-ID (Insel + Sub-Territorium)
      type = "noise-expression",
      name = idx_expr_name,
      expression = "if(nr_t_mg_is_v + nr_t_in_is_v, 1 + floor(nr_t_cell * 10000) * 10000 + floor(nr_t_sub_cell * 10000), -1)",
      local_expressions = {
        nr_tx = "x + 16",
        nr_ty = "y + 16",
        nr_t_sx = "nr_tx / nr_start_scale",
        nr_t_sy = "nr_ty / nr_start_scale",
        nr_t_rx = "nr_t_sx * " .. cos_r_str .. " - nr_t_sy * " .. sin_r_str,
        nr_t_ry = "nr_t_sx * " .. sin_r_str .. " + nr_t_sy * " .. cos_r_str,
        nr_t_wx = "nr_t_rx + basis_noise{x = nr_t_sx, y = nr_t_sy, seed0 = map_seed, seed1 = 1101, input_scale = 1/" .. tostring(inner_warp_scale) .. ", output_scale = " .. tostring(inner_warp_amp) .. "}",
        nr_t_wy = "nr_t_ry + basis_noise{x = nr_t_sx, y = nr_t_sy, seed0 = map_seed, seed1 = 2202, input_scale = 1/" .. tostring(inner_warp_scale) .. ", output_scale = " .. tostring(inner_warp_amp) .. "}",
        nr_t_mwx = "nr_t_rx + basis_noise{x = nr_t_sx, y = nr_t_sy, seed0 = map_seed, seed1 = 1201, input_scale = 1/" .. tostring(mega_warp_scale) .. ", output_scale = " .. tostring(mega_warp_amp) .. "}",
        nr_t_mwy = "nr_t_ry + basis_noise{x = nr_t_sx, y = nr_t_sy, seed0 = map_seed, seed1 = 2302, input_scale = 1/" .. tostring(mega_warp_scale) .. ", output_scale = " .. tostring(mega_warp_amp) .. "}",

        -- Innere Vulcanus-Biom-Inseln (Hex-Versatz, 16 Tiles Sicherheitsabstand zum Rand)
        nr_gy = "floor(nr_t_wy / " .. tostring(inner_scale) .. ")",
        nr_t_row_shift = "(nr_gy - 2 * floor(nr_gy / 2)) * " .. tostring(inner_scale * 0.5),
        nr_gx = "floor((nr_t_wx - nr_t_row_shift) / " .. tostring(inner_scale) .. ")",
        nr_t_in_rcx = "(nr_gx + 0.5 + (" .. cell_hash_expr("nr_gx", "nr_gy", inner_scale, 3101) .. " - 0.5) * " .. tostring(2 * inner_jitter) .. ") * " .. tostring(inner_scale) .. " + nr_t_row_shift",
        nr_t_in_rcy = "(nr_gy + 0.5 + (" .. cell_hash_expr("nr_gx", "nr_gy", inner_scale, 3102) .. " - 0.5) * " .. tostring(2 * inner_jitter) .. ") * " .. tostring(inner_scale),
        nr_t_in_cx = "nr_t_in_rcx * " .. cos_r_str .. " + nr_t_in_rcy * " .. sin_r_str,
        nr_t_in_cy = "-nr_t_in_rcx * " .. sin_r_str .. " + nr_t_in_rcy * " .. cos_r_str,
        nr_t_in_cdist = "(nr_t_in_cx^2 + nr_t_in_cy^2)^0.5",
        nr_t_in_growth = "min(" .. tostring(island_max_growth) .. ", 1 + " .. tostring(island_growth_per_1000) .. " * max(0, nr_t_in_cdist - " .. tostring(base_dist) .. ") / 1000)",
        nr_t_in_r = "min(" .. tostring(inner_max_radius) .. ", " .. tostring(inner_base_radius) .. " * nr_t_in_growth * (0.78 + 0.44 * " .. cell_hash_expr("nr_gx", "nr_gy", inner_scale, 3103) .. "))",
        nr_t_in_d = "((nr_t_wx - nr_t_in_rcx)^2 + (nr_t_wy - nr_t_in_rcy)^2)^0.5",
        nr_t_in_qcx = "nr_t_in_cx + basis_noise{x = nr_t_in_cx, y = nr_t_in_cy, seed0 = map_seed, seed1 = 5101, input_scale = 1/" .. tostring(quad_warp_scale) .. ", output_scale = " .. tostring(quad_warp_amp) .. "}",
        nr_t_in_qcy = "nr_t_in_cy + basis_noise{x = nr_t_in_cx, y = nr_t_in_cy, seed0 = map_seed, seed1 = 5102, input_scale = 1/" .. tostring(quad_warp_scale) .. ", output_scale = " .. tostring(quad_warp_amp) .. "}",
        nr_t_in_valid = "(nr_t_in_cdist >= (" .. tostring(base_dist) .. " + nr_t_in_r))" .. t_in_outer_limit .. " * (" .. cell_hash_expr("nr_gx", "nr_gy", inner_scale, 3104) .. " >= " .. tostring(nauvis_share) .. ")",
        nr_t_in_is_v = "nr_t_in_valid * (nr_t_in_d <= (nr_t_in_r - 16)) * (abs(nr_t_in_qcy) >= abs(nr_t_in_qcx)) * (nr_t_in_qcy >= 0)",

        -- Äußere Mega-Vulcanus-Biom-Inseln (Hex-Versatz, 16 Tiles Sicherheitsabstand zum Rand)
        nr_mgy = "floor(nr_t_mwy / " .. tostring(mega_scale) .. ")",
        nr_t_mg_row_shift = "(nr_mgy - 2 * floor(nr_mgy / 2)) * " .. tostring(mega_scale * 0.5),
        nr_mgx = "floor((nr_t_mwx - nr_t_mg_row_shift) / " .. tostring(mega_scale) .. ")",
        nr_t_mg_rcx = "(nr_mgx + 0.5 + (" .. cell_hash_expr("nr_mgx", "nr_mgy", mega_scale, 4101) .. " - 0.5) * " .. tostring(2 * mega_jitter) .. ") * " .. tostring(mega_scale) .. " + nr_t_mg_row_shift",
        nr_t_mg_rcy = "(nr_mgy + 0.5 + (" .. cell_hash_expr("nr_mgx", "nr_mgy", mega_scale, 4102) .. " - 0.5) * " .. tostring(2 * mega_jitter) .. ") * " .. tostring(mega_scale),
        nr_t_mg_cx = "nr_t_mg_rcx * " .. cos_r_str .. " + nr_t_mg_rcy * " .. sin_r_str,
        nr_t_mg_cy = "-nr_t_mg_rcx * " .. sin_r_str .. " + nr_t_mg_rcy * " .. cos_r_str,
        nr_t_mg_cdist = "(nr_t_mg_cx^2 + nr_t_mg_cy^2)^0.5",
        nr_t_mg_growth = "min(" .. tostring(island_max_growth) .. ", 1 + " .. tostring(island_growth_per_1000) .. " * max(0, nr_t_mg_cdist - " .. tostring(base_dist) .. ") / 1000)",
        nr_t_mg_r = "min(" .. tostring(mega_max_radius) .. ", " .. tostring(mega_base_radius) .. " * nr_t_mg_growth * (0.78 + 0.44 * " .. cell_hash_expr("nr_mgx", "nr_mgy", mega_scale, 4103) .. "))",
        nr_t_mg_d = "((nr_t_mwx - nr_t_mg_rcx)^2 + (nr_t_mwy - nr_t_mg_rcy)^2)^0.5",
        nr_t_mg_qcx = "nr_t_mg_cx + basis_noise{x = nr_t_mg_cx, y = nr_t_mg_cy, seed0 = map_seed, seed1 = 5101, input_scale = 1/" .. tostring(quad_warp_scale) .. ", output_scale = " .. tostring(quad_warp_amp) .. "}",
        nr_t_mg_qcy = "nr_t_mg_cy + basis_noise{x = nr_t_mg_cx, y = nr_t_mg_cy, seed0 = map_seed, seed1 = 5102, input_scale = 1/" .. tostring(quad_warp_scale) .. ", output_scale = " .. tostring(quad_warp_amp) .. "}",
        nr_t_mg_valid = t_mg_valid_expr,
        nr_t_mg_is_v = "nr_t_mg_valid * (nr_t_mg_d <= (nr_t_mg_r - 16)) * (abs(nr_t_mg_qcy) >= abs(nr_t_mg_qcx)) * (nr_t_mg_qcy >= 0)",

        -- Eindeutige ID pro Insel + Sub-Territorium
        nr_t_cell = "if(nr_t_mg_is_v, " .. cell_hash_expr("nr_mgx", "nr_mgy", mega_scale, 4105) .. ", " .. cell_hash_expr("nr_gx", "nr_gy", inner_scale, 3105) .. ")",
        nr_t_sub_cell = "voronoi_cell_id{x = nr_t_wx + 12345, y = nr_t_wy + 54321, seed0 = map_seed, seed1 = 8808, grid_size = " .. tostring(demolisher_grid) .. ", distance_type = 'euclidean', jitter = 0.7}",
      }
    },
    {
      -- 1-basierter Index in territory_settings.units, gerechnet AB Startgrenze
      -- 0–3000 = small (1), 3000–8000 = medium (2), 8000–14000 = big (3), >14000 = 4+ (Mod-Tiers)
      type = "noise-expression",
      name = var_expr_name,
      expression = "min(" .. tostring(unit_count) .. ", 1 + (nr_dist_out >= 3000) + (nr_dist_out >= 8000) + (nr_dist_out >= 14000))",
      local_expressions = {
        nr_dist_out = "max(0, nr_d_start)",
      }
    }
  })

  nauvis_mgs.territory_settings = {
    units = units_copy,
    territory_index_expression = idx_expr_name,
    territory_variation_expression = var_expr_name,
    minimum_territory_size = 4,
  }
end

-- ============================================================================
-- 3. SURFACE CONDITIONS FÜR NAUVIS FREIGEBEN + ZERKLEINERER-DE-NERF
-- ============================================================================
local nauvis_surface_props = nauvis.surface_properties or {}
local surface_prop_protos = data.raw["surface-property"] or {}

local function get_nauvis_surface_prop(prop_name)
  if nauvis_surface_props[prop_name] ~= nil then
    return nauvis_surface_props[prop_name]
  end
  local sp = surface_prop_protos[prop_name]
  if sp and sp.default_value ~= nil then
    return sp.default_value
  end
  return nil
end

local function recipe_has_category(recipe, target_cat)
  if not recipe or not recipe.categories then return false end
  for _, cat in ipairs(recipe.categories) do
    if cat == target_cat then return true end
  end
  return false
end

local function is_crusher_or_crushing_proto(proto)
  if not proto then return false end
  if proto.name == "crusher" then return true end
  if proto.type == "assembling-machine" and proto.crafting_categories then
    for _, cat in ipairs(proto.crafting_categories) do
      if cat == "crushing" then return true end
    end
  end
  if proto.type == "recipe" and recipe_has_category(proto, "crushing") then
    return true
  end
  return false
end

local function relax_surface_conditions(proto)
  if not proto or not proto.surface_conditions then return end
  local allow_crushing_on_planets = allow_crusher_on_planets and is_crusher_or_crushing_proto(proto)
  local kept = {}
  for _, cond in ipairs(proto.surface_conditions) do
    -- Strikt geschützt: reine Raumplattform-Bedingungen (außer Zerkleinerer & crushing-Rezepte)
    -- Space Age nutzt dafür je nach Prototyp gravity == 0 ODER pressure == 0
    local is_space_only = (
      (cond.property == "gravity" or cond.property == "pressure")
      and cond.min == 0
      and cond.max == 0
    )
    if is_space_only and allow_crushing_on_planets then
      -- Zerkleinerer & crushing-Rezepte dürfen auf Nauvis UND im Orbit laufen
    elseif is_space_only then
      table.insert(kept, cond)
    else
      local nval = get_nauvis_surface_prop(cond.property)
      local new_cond = table.deepcopy(cond)
      if nval ~= nil then
        if new_cond.min ~= nil and nval < new_cond.min then
          new_cond.min = nil
        end
        if new_cond.max ~= nil and nval > new_cond.max then
          new_cond.max = nil
        end
        if new_cond.min ~= nil or new_cond.max ~= nil then
          table.insert(kept, new_cond)
        end
      else
        table.insert(kept, new_cond)
      end
    end
  end
  proto.surface_conditions = (#kept > 0) and kept or nil
end

for _, category in pairs(data.raw) do
  if type(category) == "table" then
    for _, proto in pairs(category) do
      if type(proto) == "table" and proto.surface_conditions then
        relax_surface_conditions(proto)
      end
    end
  end
end

-- Factorio-2.1-Nerf aufheben: Qualitätsmodule wieder für Asteroiden-Aufbereitung
-- (und alle Mod-Rezepte mit "reprocessing") auf Planeten & Raumplattformen erlauben
if allow_reprocessing_quality then
  for recipe_name, recipe in pairs(data.raw.recipe or {}) do
    if recipe.allow_quality == false and (recipe_has_category(recipe, "crushing") or recipe_name:find("reprocessing")) then
      recipe.allow_quality = true
    end
  end
end

-- ============================================================================
-- 4. OPTIONALE VANILLA-PLANETEN & PROMETHIUM-ROUTE (Mod-Planeten geschützt!)
-- ============================================================================
if hide_vanilla then
  ---@class RedrawnPlanetPrototype : data.PlanetPrototype
  ---@field redrawn_connections_exclude? boolean

  ---@class RedrawnSpaceConnectionPrototype : data.SpaceConnectionPrototype
  ---@field redrawn_connections_keep? boolean

  for pname, _ in pairs(FOREIGN_PLANETS) do
    ---@type RedrawnPlanetPrototype?
    local p = data.raw.planet[pname]
    if p then
      p.hidden = true
      p.redrawn_connections_exclude = true
    end
  end

  local edge_template = data.raw["space-connection"]["aquilo-solar-system-edge"]
  if edge_template and not data.raw["space-connection"]["nr-nauvis-solar-system-edge"] then
    ---@type RedrawnSpaceConnectionPrototype
    local conn = table.deepcopy(edge_template)
    conn.name = "nr-nauvis-solar-system-edge"
    conn.from = "nauvis"
    conn.to = "solar-system-edge"
    conn.redrawn_connections_keep = true
    conn.hidden = false
    data:extend({ conn })
  end

  local VANILLA_CORE_LOCATIONS = {
    nauvis = true,
    vulcanus = true,
    gleba = true,
    fulgora = true,
    aquilo = true,
    ["solar-system-edge"] = true,
    ["shattered-planet"] = true,
  }
  for _, conn in pairs(data.raw["space-connection"] or {}) do
    if conn.name ~= "nr-nauvis-solar-system-edge" then
      local from_foreign = FOREIGN_PLANETS[conn.from]
      local to_foreign = FOREIGN_PLANETS[conn.to]
      local both_vanilla = VANILLA_CORE_LOCATIONS[conn.from] and VANILLA_CORE_LOCATIONS[conn.to]
      if both_vanilla and (from_foreign or to_foreign) then
        conn.hidden = true
      end
    end
  end

  local DISCOVERY_RECIPE_TARGET = {
    ["planet-discovery-aquilo"] = "lithium-processing",
  }

  -- Prüfen, ob mindestens ein aktiver (nicht versteckter) Planet Blitze besitzt
  local has_active_lightning_planet = false
  for _, planet in pairs(data.raw.planet or {}) do
    if not planet.hidden and planet.lightning_properties ~= nil then
      has_active_lightning_planet = true
      break
    end
  end

  local VANILLA_LIGHTNING_NAMES = {
    ["lightning-rod"] = true,
    ["lightning-collector"] = true,
  }
  local VANILLA_LIGHTNING_RECIPES = {
    ["lightning-rod"] = true,
    ["lightning-collector"] = true,
    ["lightning-rod-recycling"] = true,
    ["lightning-collector-recycling"] = true,
  }

  local hide_vanilla_lightning = not has_active_lightning_planet
  if hide_vanilla_lightning then
    -- Sicherheitsprüfung: Vanilla-Blitzableiter nicht verstecken, falls ein sichtbares Mod-Rezept sie als Zutat braucht
    for rname, recipe in pairs(data.raw.recipe or {}) do
      if not recipe.hidden and not VANILLA_LIGHTNING_RECIPES[rname] and recipe.ingredients then
        for _, ing in ipairs(recipe.ingredients) do
          if VANILLA_LIGHTNING_NAMES[ing.name] then
            hide_vanilla_lightning = false
            break
          end
        end
      end
      if not hide_vanilla_lightning then break end
    end
  end

  local SPECIFIC_RECIPE_TARGET = {}
  if not hide_vanilla_lightning then
    SPECIFIC_RECIPE_TARGET["lightning-rod"] = "recycling"
  end

  local function add_effect_unique(target_tech, eff)
    if not target_tech then return false end
    target_tech.effects = target_tech.effects or {}
    for _, existing in ipairs(target_tech.effects) do
      if existing.type == eff.type
        and existing.recipe == eff.recipe
        and existing.space_location == eff.space_location
      then
        return true
      end
    end
    table.insert(target_tech.effects, table.deepcopy(eff))
    return true
  end

  local hidden_discovery_techs = {}
  for pname, _ in pairs(FOREIGN_PLANETS) do
    local tech_name = "planet-discovery-" .. pname
    local tech = data.raw.technology[tech_name]
    if tech then
      local kept_effects = {}
      local default_target_name = DISCOVERY_RECIPE_TARGET[tech_name]
      local default_target = default_target_name and data.raw.technology[default_target_name] or nil

      for _, eff in ipairs(tech.effects or {}) do
        if eff.type == "unlock-space-location" and FOREIGN_PLANETS[eff.space_location] then
          -- Reiseziel-Freischaltung entfernen, da Planet versteckt ist
        elseif hide_vanilla_lightning and eff.type == "unlock-recipe" and VANILLA_LIGHTNING_NAMES[eff.recipe] then
          -- Vanilla-Blitzableiter entfernen, da keine aktive Oberfläche Blitze besitzt
        elseif eff.type == "unlock-travel-to-space-platforms" then
          if not add_effect_unique(data.raw.technology["space-platform-thruster"], eff) then
            table.insert(kept_effects, eff)
          end
        elseif eff.type == "unlock-recipe" and SPECIFIC_RECIPE_TARGET[eff.recipe] then
          if not add_effect_unique(data.raw.technology[SPECIFIC_RECIPE_TARGET[eff.recipe]], eff) then
            table.insert(kept_effects, eff)
          end
        elseif default_target then
          add_effect_unique(default_target, eff)
        else
          -- Unbekannte Mod-Effekte niemals still verlieren
          table.insert(kept_effects, eff)
        end
      end

      tech.effects = kept_effects
      if #kept_effects == 0 then
        tech.hidden = true
        hidden_discovery_techs[tech_name] = tech.prerequisites or {}
      end
    end
  end

  -- Beide Vanilla-Blitzableiter sauber ausblenden, falls keine aktive Blitz-Oberfläche existiert
  if hide_vanilla_lightning then
    for lname, _ in pairs(VANILLA_LIGHTNING_NAMES) do
      local attractor = data.raw["lightning-attractor"] and data.raw["lightning-attractor"][lname]
      if attractor then attractor.hidden = true end
      local item = data.raw.item and data.raw.item[lname]
      if item then item.hidden = true end
    end
    for rname, _ in pairs(VANILLA_LIGHTNING_RECIPES) do
      local recipe = data.raw.recipe and data.raw.recipe[rname]
      if recipe then recipe.hidden = true end
    end
    local recycling_tech = data.raw.technology and data.raw.technology["recycling"]
    if recycling_tech and recycling_tech.effects then
      local kept_rec_effects = {}
      for _, eff in ipairs(recycling_tech.effects) do
        if not (eff.type == "unlock-recipe" and VANILLA_LIGHTNING_RECIPES[eff.recipe]) then
          table.insert(kept_rec_effects, eff)
        end
      end
      recycling_tech.effects = kept_rec_effects
    end
    local lc_tech = data.raw.technology and data.raw.technology["lightning-collector"]
    if lc_tech then
      lc_tech.hidden = true
      hidden_discovery_techs["lightning-collector"] = lc_tech.prerequisites or {}
    end
  end

  for _, tech in pairs(data.raw.technology or {}) do
    if tech.prerequisites and #tech.prerequisites > 0 then
      local new_prereqs = {}
      local seen = {}
      local changed = false
      for _, pre in ipairs(tech.prerequisites) do
        if hidden_discovery_techs[pre] then
          changed = true
          for _, parent_pre in ipairs(hidden_discovery_techs[pre]) do
            if parent_pre ~= tech.name and not seen[parent_pre] then
              seen[parent_pre] = true
              table.insert(new_prereqs, parent_pre)
            end
          end
        else
          if not seen[pre] then
            seen[pre] = true
            table.insert(new_prereqs, pre)
          end
        end
      end
      if changed then
        tech.prerequisites = new_prereqs
      end
    end
  end

  -- Planeten-Science-Einstiege von space-platform-thruster auf space-science-pack umhängen
  -- (stationäre Raumplattform ohne Triebwerke reicht aus)
  local PLANET_ENTRY_TECHS = {
    "agriculture",
    "calcite-processing",
    "heating-tower",
    "recycling",
    "tungsten-carbide",
  }
  if data.raw.technology["space-science-pack"] then
    for _, tname in ipairs(PLANET_ENTRY_TECHS) do
      local tech = data.raw.technology[tname]
      if tech and tech.prerequisites then
        local new_prereqs = {}
        local seen = {}
        local changed = false
        for _, pre in ipairs(tech.prerequisites) do
          local mapped = (pre == "space-platform-thruster") and "space-science-pack" or pre
          if mapped ~= pre then changed = true end
          if mapped ~= tname and not seen[mapped] then
            seen[mapped] = true
            table.insert(new_prereqs, mapped)
          end
        end
        if changed then
          tech.prerequisites = new_prereqs
        end
      end
    end
  end
end

-- ============================================================================
-- 5. ÖLMEER & AMMONIAKMEER FÜR BODENVERKEHR SPERREN (config.lua)
-- ============================================================================
-- Setzt gezielt nur layers.player = true (NICHT water_tile ändern!).
-- Dadurch sind Spieler zu Fuß, Beißer, Autos und Panzer blockiert, während:
--   - die Mech-Rüstung (flying_collision_mask) weiterhin frei darüber fliegt,
--   - Hochbahnen (rail-support), Fundamente, Eisplattformen & Offshore-Pumpen
--     wie in Vanilla weiter funktionieren,
--   - Gleba-Sümpfe unverändert begeh-/befahrbar bleiben.
if cfg.block_oil_and_ammoniacal_oceans then
  local BLOCKED_OCEAN_TILES = {
    "oil-ocean-shallow",
    "oil-ocean-shallow-2",
    "oil-ocean-deep",
    "oil-ocean-deep-2",
    "ammoniacal-ocean",
    "ammoniacal-ocean-2",
  }
  for _, tile_name in ipairs(BLOCKED_OCEAN_TILES) do
    local tile = data.raw.tile and data.raw.tile[tile_name]
    if tile then
      tile.collision_mask = tile.collision_mask or { layers = {} }
      tile.collision_mask.layers = tile.collision_mask.layers or {}
      tile.collision_mask.layers.player = true
    end
  end
end