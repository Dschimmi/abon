-- Laufzeit-Logik für ABON (nur auf "nauvis"):
-- 1) Verhindert biomübergreifende Beißer-/Pentapod-Expansionen
-- 2) Bindet planetenspezifische Spezialgebäude an ihren ursprünglichen Heimat-Untergrund
-- 3) Verbindet verwaiste Vulcanus-Chunks per 4-Kanten-Brücke mit Demolisher-Territorien
-- 4) Tech-gesteuerte Ressourcen-Garantie (Fallback-Override in unaufgedeckten Chunks)

---@type AbonConfig
local cfg = require("config")

local BIOME_TILES = {
  vulcanus = {
    "volcanic-",
    "lava",
  },
  gleba = {
    "wetland-",
    "lowland-",
    "midland-",
    "highland-",
    "natural-yumako-",
    "natural-jellynut-",
    "artificial-yumako-",
    "artificial-jellynut-",
    "overgrowth-yumako-",
    "overgrowth-jellynut-",
    "gleba-",
    "pit-rock",
  },
  fulgora = {
    "fulgoran-",
    "oil-ocean",
  },
  aquilo = {
    "ammoniacal-",
    "snow-",
    "ice-",
    "brash-ice",
  },
}

local FOREIGN_TILE_PREFIXES = {}
for _, list in pairs(BIOME_TILES) do
  for _, prefix in ipairs(list) do
    table.insert(FOREIGN_TILE_PREFIXES, prefix)
  end
end

local GLEBA_WETLAND_PREFIXES = {
  "wetland-",
  "gleba-",
}

local BUILDING_RULES = {
  ["foundry"] = {
    prefixes = BIOME_TILES.vulcanus,
    label = "Nur auf Vulcanus-Boden oder Lava-Fundament baubar!",
  },
  ["agricultural-tower"] = {
    prefixes = BIOME_TILES.gleba,
    label = "Nur auf Gleba-Boden baubar!",
  },
  ["biochamber"] = {
    prefixes = BIOME_TILES.gleba,
    label = "Nur auf Gleba-Boden oder Sumpf-Fundament baubar!",
  },
  ["biolab"] = {
    prefixes = BIOME_TILES.gleba,
    label = "Nur auf Gleba-Boden oder Sumpf-Fundament baubar!",
  },
  ["electromagnetic-plant"] = {
    prefixes = BIOME_TILES.fulgora,
    label = "Nur auf Fulgora-Boden oder Ölmeer-Fundament baubar!",
  },
  ["cryogenic-plant"] = {
    prefixes = BIOME_TILES.aquilo,
    label = "Nur auf Aquilo-Boden oder Eisplattform baubar!",
  },
}

local function starts_with_any(str, prefixes)
  for _, prefix in ipairs(prefixes) do
    if str:sub(1, #prefix) == prefix then
      return true
    end
  end
  return false
end

local function is_footprint_allowed(surface, entity, prefixes)
  local tiles = surface.find_tiles_filtered({ area = entity.bounding_box })
  if #tiles == 0 then
    local t = surface.get_tile(entity.position)
    if t and t.valid then
      tiles = { t }
    else
      return false
    end
  end

  for _, tile in ipairs(tiles) do
    local original_tile = tile.double_hidden_tile or tile.hidden_tile or tile.name
    if not starts_with_any(original_tile, prefixes) then
      return false
    end
  end
  return true
end

local function refund_entity(entity, player, robot)
  if entity.type == "entity-ghost" then return end
  if player and player.valid and player.controller_type == defines.controllers.editor then
    return
  end

  local items = entity.prototype.items_to_place_this
  if not items or not items[1] then return end

  local stack = {
    name = items[1].name,
    count = items[1].count or 1,
    quality = entity.quality and entity.quality.name or "normal",
  }

  local inserted = 0
  if player and player.valid then
    inserted = player.insert(stack)
  elseif robot and robot.valid then
    local inv = robot.get_inventory(defines.inventory.robot_cargo)
    inserted = inv and inv.insert(stack) or 0
  end

  local remaining = stack.count - inserted
  if remaining > 0 then
    entity.surface.spill_item_stack({
      position = entity.position,
      stack = { name = stack.name, count = remaining, quality = stack.quality },
      enable_looted = true,
      force = entity.force,
      allow_belts = false,
    })
  end
end

local function enforce_building_biome(event)
  local entity = event.entity
  if not entity or not entity.valid then return end

  local surface = entity.surface
  if surface.name ~= "nauvis" then return end

  local check_name = (entity.type == "entity-ghost") and entity.ghost_name or entity.name
  local rule = BUILDING_RULES[check_name]
  if not rule then return end

  if is_footprint_allowed(surface, entity, rule.prefixes) then return end

  local player = event.player_index and game.get_player(event.player_index) or nil
  if player and player.valid then
    player.play_sound({ path = "utility/cannot_build" })
    player.create_local_flying_text({
      text = rule.label,
      position = entity.position,
      color = { r = 1, g = 0.35, b = 0.35 },
    })
  end

  refund_entity(entity, player, event.robot)
  entity.destroy()
end

script.on_event(defines.events.on_built_entity, enforce_building_biome)
script.on_event(defines.events.on_robot_built_entity, enforce_building_biome)

script.on_event(defines.events.on_biter_base_built, function(event)
  local entity = event.entity
  if not entity or not entity.valid then return end

  local surface = entity.surface
  if surface.name ~= "nauvis" then return end

  local pos = entity.position
  local x, y = pos.x or pos[1], pos.y or pos[2]
  if not x or not y then return end
  local tile = surface.get_tile(math.floor(x), math.floor(y))
  if not tile or not tile.valid then return end

  local name = entity.name
  local tile_name = tile.name

  -- Gleba-Ei-Floße: nur in Gleba-Sümpfen erlaubt (nicht in flachen Nauvis-Seen)
  if name:find("gleba%-spawner") then
    if not starts_with_any(tile_name, GLEBA_WETLAND_PREFIXES) then
      entity.destroy()
    end
    return
  end

  -- Nauvis-Spawner & -Würmer: nicht auf fremden Biom-Tiles erlaubt
  if name == "biter-spawner" or name == "spitter-spawner" or name:find("%-worm%-turret$") then
    if starts_with_any(tile_name, FOREIGN_TILE_PREFIXES) then
      entity.destroy()
    end
  end
end)

---@type string[]?
local vulcanus_tile_cache = nil

---@return string[]
local function get_vulcanus_tile_names()
  if vulcanus_tile_cache then return vulcanus_tile_cache end
  local list = {}
  for name, _ in pairs(prototypes.tile) do
    if name:find("^volcanic%-") or name:find("^lava") then
      table.insert(list, name)
    end
  end
  vulcanus_tile_cache = list
  return list
end

---@alias NrChunkCoord { x: integer, y: integer }

---@return table<string, NrChunkCoord>
local function ensure_orphan_table()
  if not storage.nr_orphan_vulcanus_chunks then
    storage.nr_orphan_vulcanus_chunks = {}
  end
  return storage.nr_orphan_vulcanus_chunks
end

local function chunk_key(cx, cy)
  return tostring(cx) .. "," .. tostring(cy)
end

-- ============================================================================
-- TECH-GESTEUERTE RESSOURCEN-GARANTIE (FALLBACK-OVERRIDE, NUR AUF "nauvis")
-- ============================================================================
---@alias NrFallbackBiome "vulcanus"|"fulgora"|"aquilo"

---@class NrFallbackResourceDef
---@field name string
---@field biome NrFallbackBiome
---@field control string
---@field unlock_tech string
---@field is_vent boolean

---@class NrResourceState
---@field tech_ready boolean
---@field active boolean
---@field chunks_without integer
---@field next_vent_check_tick integer

---@type NrFallbackResourceDef[]
local FALLBACK_RESOURCES = {
  { name = "tungsten-ore",         biome = "vulcanus", control = "tungsten_ore",         unlock_tech = "tungsten-carbide",   is_vent = false },
  { name = "calcite",              biome = "vulcanus", control = "calcite",              unlock_tech = "calcite-processing", is_vent = false },
  { name = "sulfuric-acid-geyser", biome = "vulcanus", control = "sulfuric_acid_geyser", unlock_tech = "calcite-processing", is_vent = true  },
  { name = "scrap",                biome = "fulgora",  control = "scrap",                unlock_tech = "recycling",          is_vent = false },
  { name = "lithium-brine",        biome = "aquilo",   control = "lithium_brine",        unlock_tech = "lithium-processing", is_vent = true  },
  { name = "fluorine-vent",        biome = "aquilo",   control = "fluorine_vent",        unlock_tech = "cryogenic-plant",    is_vent = true  },
}

---@type table<string, NrFallbackResourceDef>
local FALLBACK_BY_NAME = {}
for _, def in ipairs(FALLBACK_RESOURCES) do
  FALLBACK_BY_NAME[def.name] = def
end

-- Nur festes Heimat-Land (kein Meer, keine Lava, kein brüchiges Meereis)
---@type table<NrFallbackBiome, string[]>
local SOLID_BIOME_PREFIXES = {
  vulcanus = { "volcanic-" },
  fulgora = { "fulgoran-" },
  aquilo = { "snow-", "ice-" },
}

local FALLBACK_VENT_OFFSETS = {
  { x = 0,  y = 0  },
  { x = 6,  y = 0  },
  { x = -6, y = 0  },
  { x = 0,  y = 6  },
  { x = 0,  y = -6 },
  { x = 6,  y = 6  },
  { x = -6, y = -6 },
  { x = 6,  y = -6 },
  { x = -6, y = 6  },
}

---@return table<string, NrResourceState>
local function ensure_res_state_table()
  if not storage.nr_res_state then
    storage.nr_res_state = {}
  end
  return storage.nr_res_state
end

---@param res_name string
---@return NrResourceState
local function get_res_state(res_name)
  local tbl = ensure_res_state_table()
  local st = tbl[res_name]
  if not st then
    st = {
      tech_ready = false,
      active = false,
      chunks_without = 0,
      next_vent_check_tick = 0,
    }
    tbl[res_name] = st
  end
  return st
end

---@param surface LuaSurface
---@param def NrFallbackResourceDef
---@return boolean
local function is_resource_enabled_on_map(surface, def)
  if not prototypes.entity[def.name] then return false end
  local controls = surface.map_gen_settings.autoplace_controls
  local ctrl = controls and controls[def.control]
  if ctrl and ctrl.size ~= nil and ctrl.size <= 0 then
    return false
  end
  return true
end

---@param surface LuaSurface
---@param def NrFallbackResourceDef
---@return number
local function get_resource_richness(surface, def)
  local controls = surface.map_gen_settings.autoplace_controls
  local ctrl = controls and controls[def.control]
  local r = ctrl and ctrl.richness
  if type(r) == "number" and r > 0 then
    return r
  end
  return 1
end

---@param force LuaForce
---@param tech_name string
---@return boolean
local function are_tech_prereqs_met(force, tech_name)
  local tech = force.technologies[tech_name]
  if not tech then return false end
  if tech.researched then return true end
  for _, pre in pairs(tech.prerequisites) do
    if not pre.researched then
      return false
    end
  end
  return true
end

---@param tech_name string
---@return boolean
local function is_any_player_force_ready_for(tech_name)
  for fname, force in pairs(game.forces) do
    if fname ~= "enemy" and fname ~= "neutral" then
      if are_tech_prereqs_met(force, tech_name) then
        return true
      end
    end
  end
  return false
end

---@param surface LuaSurface
---@param def NrFallbackResourceDef
---@return boolean
local function has_usable_resource_on_surface(surface, def)
  if not def.is_vent then
    return surface.count_entities_filtered({ name = def.name, limit = 1 }) > 0
  end
  local proto = prototypes.entity[def.name]
  local min_amt = (proto and proto.minimum_resource_amount) or 0
  local vents = surface.find_entities_filtered({ name = def.name })
  for _, v in ipairs(vents) do
    if v.valid and v.amount and v.amount > min_amt then
      return true
    end
  end
  return false
end

local function refresh_resource_fallback_states()
  ensure_res_state_table()
  if not cfg.enable_resource_fallback then return end
  local surface = game.surfaces["nauvis"]
  if not surface or not surface.valid then return end

  for _, def in ipairs(FALLBACK_RESOURCES) do
    local st = get_res_state(def.name)
    if not st.tech_ready and is_any_player_force_ready_for(def.unlock_tech) then
      st.tech_ready = true
      if is_resource_enabled_on_map(surface, def) and not has_usable_resource_on_surface(surface, def) then
        st.active = true
        st.chunks_without = 0
      else
        st.active = false
        st.chunks_without = 0
      end
    end
  end
end

---@param surface LuaSurface
---@param ax number
---@param ay number
---@return NrFallbackBiome?
local function detect_solid_chunk_biome(surface, ax, ay)
  local sample_offsets = {
    { x = 16, y = 16 },
    { x = 4,  y = 4  },
    { x = 28, y = 4  },
    { x = 4,  y = 28 },
    { x = 28, y = 28 },
  }
  local center_tile = surface.get_tile(math.floor(ax + 16), math.floor(ay + 16))
  if not center_tile or not center_tile.valid then return nil end

  ---@type NrFallbackBiome?
  local matched_biome = nil
  for biome, prefixes in pairs(SOLID_BIOME_PREFIXES) do
    if starts_with_any(center_tile.name, prefixes) then
      matched_biome = biome
      break
    end
  end
  if not matched_biome then return nil end

  local prefixes = SOLID_BIOME_PREFIXES[matched_biome]
  for i = 2, #sample_offsets do
    local off = sample_offsets[i]
    local tile = surface.get_tile(math.floor(ax + off.x), math.floor(ay + off.y))
    if not tile or not tile.valid or not starts_with_any(tile.name, prefixes) then
      return nil
    end
  end
  return matched_biome
end

---@param surface LuaSurface
---@param ax number
---@param ay number
---@param def NrFallbackResourceDef
---@return integer
local function spawn_fallback_resource(surface, ax, ay, def)
  local prefixes = SOLID_BIOME_PREFIXES[def.biome]
  local richness = get_resource_richness(surface, def)
  local cx = math.floor(ax + 16)
  local cy = math.floor(ay + 16)
  local placed = 0

  if not def.is_vent then
    local radius = math.max(2, math.min(10, cfg.resource_fallback_ore_radius))
    local base_amt = math.max(100, math.floor(cfg.resource_fallback_ore_amount * richness))
    for dx = -radius, radius do
      for dy = -radius, radius do
        local dist = (dx ^ 2 + dy ^ 2) ^ 0.5
        if dist <= radius + 0.35 then
          local tx = cx + dx
          local ty = cy + dy
          local tile = surface.get_tile(tx, ty)
          if tile and tile.valid and starts_with_any(tile.name, prefixes) then
            local pos = { x = tx + 0.5, y = ty + 0.5 }
            if surface.count_entities_filtered({ position = pos, radius = 0.4, type = "resource", limit = 1 }) == 0
              and surface.can_place_entity({ name = def.name, position = pos })
            then
              local amt = math.max(100, math.floor(base_amt * (1.2 - 0.7 * (dist / (radius + 1)))))
              local created = surface.create_entity({ name = def.name, position = pos, amount = amt })
              if created then
                placed = placed + 1
              end
            end
          end
        end
      end
    end
    return placed
  end

  local target_count = math.max(1, math.min(6, cfg.resource_fallback_vent_count))
  local proto = prototypes.entity[def.name]
  local min_amt = (proto and proto.minimum_resource_amount) or 0
  local vent_amt = math.max(
    math.floor(cfg.resource_fallback_vent_amount * richness),
    min_amt * 2,
    10000
  )

  for _, off in ipairs(FALLBACK_VENT_OFFSETS) do
    if placed >= target_count then break end
    local tx = cx + off.x
    local ty = cy + off.y
    local tile = surface.get_tile(tx, ty)
    if tile and tile.valid and starts_with_any(tile.name, prefixes) then
      local pos = { x = tx + 0.5, y = ty + 0.5 }
      if surface.count_entities_filtered({ position = pos, radius = 3.5, type = "resource", limit = 1 }) == 0
        and surface.can_place_entity({ name = def.name, position = pos })
      then
        local created = surface.create_entity({ name = def.name, position = pos, amount = vent_amt })
        if created then
          placed = placed + 1
        end
      end
    end
  end
  return placed
end

---@param surface LuaSurface
---@param area BoundingBox
local function check_resource_fallback_on_chunk(surface, area)
  if not cfg.enable_resource_fallback then return end

  local lt = area.left_top or area[1]
  if not lt then return end
  local ax, ay = lt.x or lt[1], lt.y or lt[2]
  if not ax or not ay then return end

  local biome = detect_solid_chunk_biome(surface, ax, ay)
  if not biome then return end

  local threshold = math.max(1, cfg.resource_fallback_chunk_threshold)
  for _, def in ipairs(FALLBACK_RESOURCES) do
    if def.biome == biome and is_resource_enabled_on_map(surface, def) then
      local st = get_res_state(def.name)
      -- Natürliches Vorkommen in diesem neuen Chunk setzt das Override sofort wieder auf inaktiv
      if surface.count_entities_filtered({ area = area, name = def.name, limit = 1 }) > 0 then
        st.active = false
        st.chunks_without = 0
      elseif st.tech_ready then
        -- Bei Schloten gedrosselt (max. 1x alle 10s) prüfen, ob alle Quellen auf dem Minimum liegen
        if def.is_vent and not st.active and game.tick >= st.next_vent_check_tick then
          st.next_vent_check_tick = game.tick + 600
          if not has_usable_resource_on_surface(surface, def) then
            st.active = true
            st.chunks_without = 0
          end
        end

        if st.active then
          st.chunks_without = st.chunks_without + 1
          if st.chunks_without >= threshold then
            local placed = spawn_fallback_resource(surface, ax, ay, def)
            if placed > 0 then
              st.active = false
              st.chunks_without = 0
              st.next_vent_check_tick = game.tick + 600
              -- Höchstens ein Fallback-Vorkommen pro Chunk, damit sich zwei Typen nicht überlagern
              return
            end
          end
        end
      end
    end
  end
end

script.on_event(defines.events.on_research_finished, function()
  refresh_resource_fallback_states()
end)

script.on_event(defines.events.on_resource_depleted, function(event)
  if not cfg.enable_resource_fallback then return end
  local entity = event.entity
  if not entity or not entity.valid then return end

  local surface = entity.surface
  if surface.name ~= "nauvis" then return end

  local def = FALLBACK_BY_NAME[entity.name]
  if not def or def.is_vent then return end

  local st = get_res_state(def.name)
  if not st.tech_ready or st.active then return end
  if not is_resource_enabled_on_map(surface, def) then return end

  -- Prüfen, ob neben dem gerade geleerten Tile noch irgendein weiteres Tile auf Nauvis existiert
  local remaining = surface.find_entities_filtered({ name = def.name, limit = 2 })
  for _, e in ipairs(remaining) do
    if e ~= entity then
      return
    end
  end

  st.active = true
  st.chunks_without = 0
end)

script.on_init(function()
  ensure_orphan_table()
  refresh_resource_fallback_states()
end)

script.on_configuration_changed(function()
  ensure_orphan_table()
  refresh_resource_fallback_states()
end)

local EDGE_DIRS = {
  { x = 0, y = -1 },
  { x = 1, y = 0 },
  { x = 0, y = 1 },
  { x = -1, y = 0 },
}

-- Sucht per 4-Kanten-Breitensuche den kürzesten Pfad (max. `max_steps` Kanten-Schritte)
-- zu einem bestehenden Territorium. Bevorzugt Territorien mit lebenden Würmern.
-- Gibt (territory, bridge_chunks) zurück; bei direktem Kanten-Nachbarn ist bridge_chunks leer.
---@param surface LuaSurface
---@param seed_pos NrChunkCoord
---@param max_steps integer
---@return LuaTerritory?, NrChunkCoord[]
local function find_shortest_bridge_to_territory(surface, seed_pos, max_steps)
  local seed_key = chunk_key(seed_pos.x, seed_pos.y)
  ---@type table<string, { prev: string?, pos: NrChunkCoord, dist: integer }>
  local meta = { [seed_key] = { prev = nil, pos = seed_pos, dist = 0 } }
  ---@type NrChunkCoord[]
  local queue = { seed_pos }
  local head = 1

  ---@type LuaTerritory?
  local fallback_terr = nil
  ---@type string?
  local fallback_from_key = nil

  local function reconstruct_bridge(last_bridge_key)
    ---@type NrChunkCoord[]
    local bridge = {}
    local k = last_bridge_key
    while k and k ~= seed_key do
      local node = meta[k]
      if not node then break end
      table.insert(bridge, node.pos)
      k = node.prev
    end
    return bridge
  end

  while head <= #queue do
    local cur = queue[head]
    head = head + 1
    if cur then
      local cur_key = chunk_key(cur.x, cur.y)
      local cur_node = meta[cur_key]
      local cur_dist = cur_node and cur_node.dist or 0
      if cur_dist < max_steps then
        for _, dir in ipairs(EDGE_DIRS) do
          ---@type NrChunkCoord
          local npos = { x = cur.x + dir.x, y = cur.y + dir.y }
          local nkey = chunk_key(npos.x, npos.y)
          if not meta[nkey] and surface.is_chunk_generated(npos) then
            local terr = surface.get_territory_for_chunk(npos)
            if terr and terr.valid then
              if #terr.get_segmented_units() > 0 then
                return terr, reconstruct_bridge(cur_key)
              elseif not fallback_terr then
                fallback_terr = terr
                fallback_from_key = cur_key
              end
            else
              meta[nkey] = { prev = cur_key, pos = npos, dist = cur_dist + 1 }
              table.insert(queue, npos)
            end
          end
        end
      end
    end
  end

  if fallback_terr then
    return fallback_terr, reconstruct_bridge(fallback_from_key)
  end
  return nil, {}
end

-- Schließt einen Start-Chunk und/oder Brücken-Chunks sowie alle per 4-Kanten
-- angrenzenden wartenden Vulcanus-Chunks zusammenhängend an `territory` an.
---@param surface LuaSurface
---@param initial_chunks NrChunkCoord[]
---@param territory LuaTerritory
local function attach_edge_connected_orphans(surface, initial_chunks, territory)
  local orphans = ensure_orphan_table()
  ---@type NrChunkCoord[]
  local to_attach = {}
  ---@type NrChunkCoord[]
  local queue = {}
  local head = 1

  for _, pos in ipairs(initial_chunks) do
    orphans[chunk_key(pos.x, pos.y)] = nil
    table.insert(to_attach, pos)
    table.insert(queue, pos)
  end

  while head <= #queue do
    local cur = queue[head]
    head = head + 1
    if cur then
      for _, dir in ipairs(EDGE_DIRS) do
        local key = chunk_key(cur.x + dir.x, cur.y + dir.y)
        local orphan = orphans[key]
        if orphan then
          orphans[key] = nil
          table.insert(to_attach, orphan)
          table.insert(queue, orphan)
        end
      end
    end
  end

  if #to_attach > 0 then
    surface.set_territory_for_chunks(to_attach, territory)
  end
end

-- Löst wartende verwaiste Chunks im näheren Umkreis um einen neu gewonnenen Territorium-Chunk
-- iterativ auf (falls z. B. eine 1-Chunk-Lücke oder Kette erst beim Nachbar-Chunk geschlossen wird).
---@param surface LuaSurface
---@param center_pos NrChunkCoord
local function resolve_nearby_orphans(surface, center_pos)
  local orphans = ensure_orphan_table()
  if next(orphans) == nil then return end

  ---@type string[]
  local candidate_keys = {}
  for key, pos in pairs(orphans) do
    if math.abs(pos.x - center_pos.x) <= 6 and math.abs(pos.y - center_pos.y) <= 6 then
      table.insert(candidate_keys, key)
    end
  end
  if #candidate_keys == 0 then return end

  local progress = true
  while progress do
    progress = false
    for _, key in ipairs(candidate_keys) do
      local o = orphans[key]
      if o then
        local terr, bridge = find_shortest_bridge_to_territory(surface, o, 3)
        if terr then
          ---@type NrChunkCoord[]
          local batch = { o }
          for _, bpos in ipairs(bridge) do
            table.insert(batch, bpos)
          end
          attach_edge_connected_orphans(surface, batch, terr)
          progress = true
        end
      end
    end
  end
end

script.on_event(defines.events.on_chunk_generated, function(event)
  local surface = event.surface
  if not surface or not surface.valid or surface.name ~= "nauvis" then return end

  check_resource_fallback_on_chunk(surface, event.area)

  local ev_pos = event.position
  local px, py = ev_pos.x or ev_pos[1], ev_pos.y or ev_pos[2]
  if not px or not py then return end
  ---@type NrChunkCoord
  local cpos = { x = px, y = py }
  local existing = surface.get_territory_for_chunk(cpos)

  if existing and existing.valid then
    resolve_nearby_orphans(surface, cpos)
    return
  end

  local v_tiles = get_vulcanus_tile_names()
  if #v_tiles == 0 then return end

  -- Schnellprüfung: nur aktiv werden, wenn dieser Chunk mindestens 1 Vulcanus-Tile enthält
  if surface.count_tiles_filtered({ area = event.area, name = v_tiles, limit = 1 }) == 0 then
    return
  end

  local neighbor, bridge = find_shortest_bridge_to_territory(surface, cpos, 3)
  if neighbor then
    ---@type NrChunkCoord[]
    local batch = { cpos }
    for _, bpos in ipairs(bridge) do
      table.insert(batch, bpos)
    end
    attach_edge_connected_orphans(surface, batch, neighbor)
    resolve_nearby_orphans(surface, cpos)
  else
    local orphans = ensure_orphan_table()
    orphans[chunk_key(cpos.x, cpos.y)] = cpos
  end
end)