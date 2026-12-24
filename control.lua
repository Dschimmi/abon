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