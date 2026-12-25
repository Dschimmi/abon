-- Verhindert auf "nauvis":
-- 1) dass Beißer-/Pentapod-Expansionen Nester in fremden Biomen gründen
-- 2) dass planetenspezifische Gebäude außerhalb ihres Heimat-Bioms gebaut werden
--    (prüft bis zu 2 Schichten tief: double_hidden_tile -> hidden_tile -> name,
--     damit Beton, Fundament & Eisplattform auf dem richtigen Untergrund funktionieren!)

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

script.on_init(function()
  ensure_orphan_table()
end)

script.on_configuration_changed(function()
  ensure_orphan_table()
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