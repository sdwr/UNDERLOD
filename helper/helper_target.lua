Helper.Target = {}

-- Enemy attacks choose live troops without the enemy-only onscreen filter.
-- Recompute on each cast so repositioning can redirect the next shot.
function Helper.Target:get_closest_troop(object, range)
  local closest, closest_distance
  local range_squared = (range or math.huge)^2
  for _, team in ipairs(Helper.Unit.teams) do
    for _, troop in ipairs(team.troops) do
      if not troop.dead and not troop.untargetable then
        local dx, dy = troop.x - object.x, troop.y - object.y
        local distance = dx*dx + dy*dy
        if distance <= range_squared and (not closest_distance or distance < closest_distance) then
          closest, closest_distance = troop, distance
        end
      end
    end
  end
  return closest
end


-- WARNING: routes through Group:get_closest_object_by_class, which filters on
-- target.fully_onscreen. Only Enemy sets fully_onscreen (enemies/enemy.lua:164);
-- Troops never set it, so this returns nil when called from an enemy looking
-- for a friendly target. Use get_random_enemy (no onscreen filter) when an
-- enemy needs to acquire a troop. See roach.lua / snakearrow.lua for examples.
function Helper.Target:get_closest_enemy(object, exclude_list)
  local class_list
  if object.faction == 'friendly' then
    class_list = main.current.enemies
  else
    class_list = main.current.friendlies
  end

  return main.current.main:get_closest_object_by_class(object, class_list, exclude_list)
end

function Helper.Target:get_closest_friendly(object, exclude_list)
  local class_list
  if object.faction == 'friendly' then
    class_list = main.current.friendlies
  else
    class_list = main.current.enemies
  end

  return main.current.main:get_closest_object_by_class(object, class_list, exclude_list)
end

-----------------------------------------
function Helper.Target:get_close_enemy(object, exclude_list)
  local class_list
  if object.faction == 'friendly' then
    class_list = main.current.enemies
  else
    class_list = main.current.friendlies
  end

  return main.current.main:get_random_close_object(object, class_list, exclude_list)
end

function Helper.Target:get_random_enemy(object)
  local class_list
  if object.faction == 'friendly' then
    class_list = main.current.enemies
  else
    class_list = main.current.friendlies
  end

  return main.current.main:get_random_object_by_class(class_list)
end

function Helper.Target:get_random_friendly(object)
  local class_list
  if object.faction == 'friendly' then
    class_list = main.current.friendlies
  else
    class_list = main.current.enemies
  end

  return main.current.main:get_random_object_by_class(class_list)
end

function Helper.Target:get_distance_multiplier(unit, target)
  if not target or not target.x or not target.y then
    return 1
  end
  local distance = math.distance(unit.x, unit.y, target.x, target.y)
  local distance_multiplier = get_distance_effect_multiplier(distance)
  return distance_multiplier
end

function Helper.Target:is_in_camera_bounds(x, y)
  return x > 0 and x < gw and y > 0 and y < gh
end

function Helper.Target:is_fully_in_camera_bounds(x, y)
  return x > SpawnGlobals.CAMERA_BOUNDS_OFFSET 
  and x < gw - SpawnGlobals.CAMERA_BOUNDS_OFFSET 
  and y > SpawnGlobals.CAMERA_BOUNDS_OFFSET 
  and y < gh - SpawnGlobals.CAMERA_BOUNDS_OFFSET
end

function Helper.Target:way_inside_camera_bounds(x, y)
  return x > SpawnGlobals.ENEMY_MOVE_BOUNDS_OFFSET 
  and x < gw - SpawnGlobals.ENEMY_MOVE_BOUNDS_OFFSET 
  and y > SpawnGlobals.ENEMY_MOVE_BOUNDS_OFFSET 
  and y < gh - SpawnGlobals.ENEMY_MOVE_BOUNDS_OFFSET
end