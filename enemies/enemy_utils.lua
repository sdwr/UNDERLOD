enemy_size_to_xy = {
  critter = {x = 7, y = 4},
  small = {x = 8, y = 6},
  regular = {x = 10, y = 10},
  swarmer = {x = 14, y = 7},
  regular_big = {x = 16, y = 12},
  block = {x = 24, y = 24},
  special = {x = 18, y = 18},
  -- Pulsar: miniboss-style special, deliberately bigger than a tank (block).
  pulsar = {x = 30, y = 30},
  large = {x = 24, y = 24},
  huge = {x = 36, y = 24},
  -- the minibosses made from a regular enemy (enemies/miniboss/variant.lua)
  miniboss = {x = 34, y = 34},

  -- Sprite scale derives from shape.w (see calculate_enemy_scale), so growing
  -- this grows the visual too. Attack radii are fixed constants and unaffected.
  stompy = {x = 56, y = 56},
  heigan = {x = 40, y = 60},
  boss = {x = 60, y = 60},
}

-- ===================================================================
-- Helper function to get default size for enemy type
-- ===================================================================
function Get_Enemy_Default_Size(enemy_type)
  if enemy_type_to_size and enemy_type_to_size[enemy_type] then
    return enemy_type_to_size[enemy_type]
  end
  return 'regular' -- Default fallback
end

Set_Enemy_Shape = function(enemy, size, shape)
  local xy = enemy_size_to_xy[size]
  if not xy then
    print('could not find enemy size: ' .. size)
    xy = enemy_size_to_xy['regular']
  end

  if shape == 'circle' then
    -- Largest half-axis as the radius so the circle covers the existing footprint.
    local rs = math.max(xy.x, xy.y) / 2
    enemy:set_as_circle(rs, 'dynamic', 'enemy')
  else
    enemy:set_as_rectangle(xy.x, xy.y, 'dynamic', 'enemy')
  end
end
