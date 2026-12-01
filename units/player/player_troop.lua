Troop = Unit:extend()
Troop:implement(GameObject)
Troop:implement(Physics)
function Troop:init(args)
  self.class = 'troop'
  self.faction = 'friendly'
  self.size = unit_size['medium']
  -- display_size drives the drawn body; collider_size drives the physics
  -- hitbox. The hitbox is kept smaller than the visual so troops don't snag
  -- on enemies (config_physics_object uses collider_size for the body).
  -- (10 draws the body about 6.6 px wide, the size troops were at 88092b6c.)
  self.display_size = 10
  self.collider_size = 5
  self.is_troop = true
  self.target_rally = nil
  self.backswing = 0.2
  -- Cast/cooldown values are set in calculate_stats() first run
  --buff examples...
  --self.buffs[1] = {name = buff_types['dmg'], amount = 0.2, color = red_transparent_weak}
  --self.buffs[2] = {name = buff_types['aspd'], amount = 0.2, color = green_transparent_weak}
  self.beingHealed = false
  self:init_game_object(args)
  Helper.Unit:add_custom_variables_to_unit(self)
  self:init_unit()
  local level = self.level or 1
  -- Point blank (a prestige node): this troop attacks faster the closer the
  -- party is to an enemy.
  self.close_range_haste = (Prestige ~= nil and Prestige.unit_has_perk(self.character, 'haste')) or false
  -- Focus, Giant slayer and Curse (prestige nodes): what this troop's hits
  -- do to enemies (Prestige.party_hit)
  if Prestige ~= nil then Prestige.troop_rules(self) end

  self.hfx:add('move_scale_x', 1, 80, 20)
  self.hfx:add('move_scale_y', 1, 80, 20)

  self.hfx:add('attack_scale_x', 1, 50, 8) 
  self.hfx:add('attack_scale_y', 1, 50, 8)

  self.hfx:add('survivor_scale', 1, 100, 20)

  -- This new variable will store the speed from the previous frame
  self.last_speed = 0

  self:calculate_stats(true)

  self.color = character_colors[self.character]
  self.type = character_types[self.character]
  self.attack_sensor = self.attack_sensor or Circle(self.x, self.y, 40)
  
  self:set_character()

  Helper.Unit:set_state(self, unit_states['idle'])

  self.offscreen = false
  -- Several enemy spells (SnakeArrow, bomb area, plasma barrage, etc.) look
  -- up friendlies via get_objects_in_shape / get_closest_object_by_class,
  -- both of which filter on .fully_onscreen. Only Enemy sets that in its
  -- update, so without this troops would never register as targets. Troops
  -- live in the visible play area, so static true is safe.
  self.fully_onscreen = true
end


-- Default multishot for target-based troops (laser, swordsman, sword_weapon).
-- Projectile troops (archer, shotgun) override this to fan extras at offset angles.
function Troop:multishot(angle, target)
  if not target or target.dead then return end

  local proc = Get_Static_Proc(self, 'multishot')
  local damage_multi = proc and proc:get_damage_multi() or 1

  self:instant_attack(target, damage_multi)
  self:instant_attack(target, damage_multi)

  if Get_Static_Proc(self, 'extraMultishot') then
    self:instant_attack(target, damage_multi)
    self:instant_attack(target, damage_multi)
  end
end

--called in oncastfinish for all troops
function Troop:stretch_on_attack()
  local stretch_factor = 0.4
  self.hfx:pull('attack_scale_y', stretch_factor)
  self.hfx:pull('attack_scale_x', - stretch_factor)
end

function Troop:follow_mouse()
  -- If not, continue moving towards the mouse.
  if self.being_knocked_back then return end
  if TROOP_COLLISION and TROOP_SETTLE_AT_CURSOR and self:cursor_reached() then
    -- At the cursor, or packed against a teammate that is: brake to a stop
    -- instead of coasting on and pushing into the others.
    local vx, vy = self:get_velocity()
    if math.length(vx, vy) > 1 then
      self:add_deceleration(TROOP_SETTLE_BRAKE_WEIGHT)
    else
      self:set_velocity(0, 0)
    end
    return
  end
  -- With troop collision on, they ease in: the seek starts slowing from
  -- about 30 px out (TROOP_FOLLOW_ARRIVE) and carries on to a small dead
  -- zone, so they glide up to the cursor instead of sailing past it. Off,
  -- the old seek and its 10 px dead zone.
  local dead_zone = TROOP_COLLISION and TROOP_FOLLOW_DEAD_ZONE or 10
  local arrive = TROOP_COLLISION and TROOP_FOLLOW_ARRIVE or SEEK_DECELERATION
  if self:distance_to_mouse() > dead_zone then
    self:seek_mouse(arrive, SEEK_WEIGHT * 3)
    self:wander(TROOP_WANDER_RADIUS, TROOP_WANDER_DISTANCE, TROOP_WANDER_JITTER)
    self:rotate_towards_velocity(1)
  else
      --self:set_velocity(0, 0) -- Stop when we reach the cursor
  end
end

function Troop:rally_to_point()
  -- If not, continue moving towards the rally point.
  if self.being_knocked_back then return end
  if not self.target_pos then return end
  
  local success, time_to_target, target_pos = self:predict_arrival(
    self.target_pos.x, self.target_pos.y, 
    RALLY_CIRCLE_STOP_DISTANCE, 
    RALLY_CIRCLE_OVERSHOOT_DISTANCE
  )
  
  if success then
    return
  end

  self:seek_point(self.target_pos.x, self.target_pos.y, SEEK_DECELERATION, SEEK_WEIGHT)
  self:wander(TROOP_WANDER_RADIUS, TROOP_WANDER_DISTANCE, TROOP_WANDER_JITTER)
  self:rotate_towards_velocity(1)
end

function Troop:update_movement_effect(dt)
  local vx, vy = self:get_velocity()
  local speed = math.length(vx, vy)
  
  -- Calculate acceleration by comparing the current speed to the last frame's
  -- A large negative value means we are braking hard.
  local acceleration = (speed - self.last_speed) / dt
  
  -- ### TUNING PARAMETERS ###
  local move_stretch_factor = 1.4  -- How TALL it gets when moving (130%)
  local brake_stretch_factor = 1.5 -- How WIDE it gets when braking (140%)
  local brake_sensitivity = -65   -- How hard the unit must decelerate to trigger the brake effect
  
  local target_scale_x = 1
  local target_scale_y = 1
  
  -- Check if the unit is braking hard
  if acceleration < brake_sensitivity then
      -- BRAKING EFFECT: Stretch horizontally
      local brake_ratio = math.clamp(acceleration / (brake_sensitivity * 2), 0, 1)
      target_scale_x = 1 + (brake_stretch_factor - 1) * brake_ratio
      target_scale_y = 1 / target_scale_x -- Squish vertically to conserve volume
  
  -- Otherwise, if the unit is moving normally, apply the vertical stretch
  elseif speed > 5 then
      -- MOVEMENT EFFECT: Stretch vertically
      local speed_ratio = math.min(speed / 150, 1.0) -- 150 is the speed for max deformation
      target_scale_y = 1 + (move_stretch_factor - 1) * speed_ratio
      target_scale_x = 1 / target_scale_y -- Squish horizontally to conserve volume
  end
  
  -- Animate the springs toward their new targets
  self.hfx:animate('move_scale_x', target_scale_x)
  self.hfx:animate('move_scale_y', target_scale_y)
  
  -- Finally, update last_speed for the next frame's calculation
  self.last_speed = speed
end

function Troop:update_survivor_effect(dt)
  local survivor_boost = Helper.Unit:get_survivor_size_boost(self)
  self.hfx:animate('survivor_scale', survivor_boost)
end

function Troop:update(dt)
  -- ===================================================================
  -- 1. ESSENTIAL HOUSEKEEPING (These should always run)
  -- ===================================================================
  Troop.super.update(self, dt)
  self:update_cast_cooldown(dt)
  self:onTickCallbacks(dt)
  self:update_buffs(dt)
  self:calculate_stats()
  self:update_targets() -- Updates who the unit is targeting

  self:update_movement_effect(dt)
  self:update_survivor_effect(dt)

  -- ===================================================================
  -- 2. THE STATE MACHINE (Hierarchical and Predictable)
  -- ===================================================================
  -- This is one big if/elseif block. Only ONE of these can run per frame,
  -- which prevents state flickering. The order is based on priority.

  -- Don't run AI logic while following (kiting): the player commanded movement,
  -- so units should not auto-acquire targets or start new casts until they stop.
  if self.state == unit_states['normal'] or self.state == unit_states['idle'] then
    self:update_ai_logic()
  end

  -- Movement: the rally point, spacing, and following the cursor (a frozen
  -- unit is not in a state that moves).
  self:update_movement(dt)

  -- If the unit is in the middle of casting an ability.
  if self.state == unit_states['casting'] then
    if self.castObject then
      if Helper.Unit:target_out_of_range(self, self.castObject.target) then
        self:cancel_cast()
      end
    end
  end

  self:apply_idle_brake()

  -- ===================================================================
  -- 3. FINAL PHYSICS AND POSITIONING (These also always run)
  -- ===================================================================

  self.r = self:get_angle()
  self.attack_sensor:move_to(self.x, self.y)
end

-- A troop's steering for the frame: towards the rally point, spacing from
-- the other troops, and following the cursor while M1 is held.
function Troop:update_movement(dt)
  self:update_body_contact()

  --dont need to check if following, because m1 cancels the rally point
  if table.contains(unit_states_can_rally, self.state) then
    if self.rallying and self.target_pos then
      if not self:rally_point_reached() then
        self:rally_to_point()
      end
    end
  end

  if table.contains(unit_states_can_move, self.state) then
    self:do_automatic_movement()
  end

  -- If the unit is actively following the mouse.
  if self.state == unit_states['following'] then
    -- Check if we should STOP following.
    if input['m1'].released then
      Helper.Unit:set_state(self, unit_states['idle'])
    else
      self:follow_mouse()
    end
  end
end

-- Light idle brake: troops at rest (no active movement driver) get a small
-- deceleration so they don't coast far past the cursor after M1 release,
-- but still glide visibly. Only zeroes the velocity below a 1-unit/sec
-- floor to prevent perpetual physics jitter.
function Troop:apply_idle_brake()
  local can_brake =
    self.state ~= unit_states['following']
    and not self.rallying
    and not self.being_knocked_back
    and not self.is_launching
  if can_brake then
    local vx, vy = self:get_velocity()
    local speed = math.length(vx, vy)
    if speed > 1 then
      self:add_deceleration(TROOP_IDLE_BRAKE_WEIGHT)
    else
      self:set_velocity(0, 0)
    end
  end
end

-- ===================================================================
-- Collision between troops (TROOP_COLLISION). Each troop gets a second,
-- round fixture (tag 'troop_body', made in Arena:init_physics) that
-- collides with other troops' only; the troop's own box keeps every other
-- contact (walls, enemies, projectiles) as it was.
-- ===================================================================

-- Adds the round body. Called while the troop's physics are set up, before
-- its mass is set (a new fixture resets the body's mass). Only in a world
-- that has the 'troop_body' tag (the arena's).
function Troop:add_body_fixture()
  if not TROOP_COLLISION or self.ghost then return end
  local tags = self.group and self.group.collision_tags
  if not (tags and tags['troop_body'] and self.body) then return end
  local shape = love.physics.newCircleShape(TROOP_BODY_RADIUS)
  self.body_fixture = love.physics.newFixture(self.body, shape)
  self.body_fixture:setUserData(self.id)
  self.body_fixture:setCategory(tags['troop_body'].category)
  self.body_fixture:setMask(unpack(tags['troop_body'].masks))
  self.body_fixture:setFriction(TROOP_BODY_FRICTION)
  self.body_fixture:setRestitution(TROOP_BODY_RESTITUTION)
  self.body_contact = true
end

-- A troop being launched or knocked back (also the walk-in at a level's
-- start) passes through its teammates, so it neither shoves them nor is
-- stopped by them.
function Troop:update_body_contact()
  if not self.body_fixture or not self.body then return end
  if self.body_fixture.isDestroyed and self.body_fixture:isDestroyed() then return end
  local on = not (self.being_knocked_back or self.is_launching or self.dead)
  if on == self.body_contact then return end
  self.body_contact = on
  local tags = self.group.collision_tags
  if on then
    self.body_fixture:setMask(unpack(tags['troop_body'].masks))
  else
    local all = {}
    for _, t in pairs(tags) do table.insert(all, t.category) end
    self.body_fixture:setMask(unpack(all))
  end
end

-- Whether this troop, or a teammate it touches (directly or through other
-- touching teammates) that also passes `moving`, passes `arrived`. A packed
-- group round a point counts as there when one of it is.
function Troop:touching_teammate_that(moving, arrived)
  if arrived(self) then return true end
  local team = Helper.Unit.teams and Helper.Unit.teams[self.team]
  if not team then return false end
  local reach = 2*TROOP_BODY_RADIUS + TROOP_BODY_TOUCH
  local seen, queue = {[self] = true}, {self}
  while #queue > 0 do
    local troop = table.remove(queue, 1)
    for _, other in ipairs(team.troops) do
      if not seen[other] and not other.dead and not other.being_knocked_back and not other.is_launching
        and moving(other) and math.distance(troop.x, troop.y, other.x, other.y) < reach then
        if arrived(other) then return true end
        seen[other] = true
        table.insert(queue, other)
      end
    end
  end
  return false
end

-- Whether this troop has reached its rally point: in range of it, or, with
-- TROOP_COLLISION, touching a teammate that has. A packed group round the
-- point stops pushing for it.
function Troop:rally_point_reached()
  if not TROOP_COLLISION then return Helper.Unit:in_range_of_rally_point(self) end
  return self:touching_teammate_that(
    function(t) return t.rallying and t.target_pos end,
    function(t) return t.rallying and t.target_pos and Helper.Unit:in_range_of_rally_point(t) end)
end

-- Whether this following troop is at the cursor (within
-- TROOP_CURSOR_REACHED px of it, or of the nearest point inside the arena
-- when the cursor is past a wall) or touching a following teammate that is.
function Troop:cursor_reached()
  local mx, my = self.group.camera:get_mouse_position()
  local arena = main.current and main.current.current_arena
  if arena and arena.x1 and arena.x2 and arena.y1 and arena.y2 then
    mx = math.clamp(mx, arena.x1 + TROOP_BODY_RADIUS, arena.x2 - TROOP_BODY_RADIUS)
    my = math.clamp(my, arena.y1 + TROOP_BODY_RADIUS, arena.y2 - TROOP_BODY_RADIUS)
  end
  return self:touching_teammate_that(
    function(t) return t.state == unit_states['following'] end,
    function(t) return t.state == unit_states['following'] and math.distance(t.x, t.y, mx, my) <= TROOP_CURSOR_REACHED end)
end

-- A spot for a new troop at or near x, y that no living teammate's body
-- covers: the first free one on rings round x, y. Inside the arena if x, y
-- is.
function Troop_Free_Spot(troops, x, y)
  local gap = 2*TROOP_BODY_RADIUS + TROOP_BODY_TOUCH
  local arena = main and main.current and main.current.current_arena
  local inside = arena and arena.x1 and x > arena.x1 and x < arena.x2 and y > arena.y1 and y < arena.y2
  local function free(px, py)
    if inside then
      local m = TROOP_BODY_RADIUS
      if px < arena.x1 + m or px > arena.x2 - m or py < arena.y1 + m or py > arena.y2 - m then return false end
    end
    for _, troop in ipairs(troops) do
      if not troop.dead and math.distance(px, py, troop.x, troop.y) < gap then return false end
    end
    return true
  end
  if free(x, y) then return x, y end
  for ring = 1, 6 do
    for i = 0, 11 do
      local a = ring + i*math.pi/6
      local px, py = x + ring*gap*math.cos(a), y + ring*gap*math.sin(a)
      if free(px, py) then return px, py end
    end
  end
  return x, y
end

--unused right now
function Troop:move_towards_target()
  local movement_target = Helper.Target:get_close_enemy(self)
  if movement_target then
    self:seek_point(movement_target.x, movement_target.y, SEEK_DECELERATION, SEEK_WEIGHT)
    self:wander(TROOP_WANDER_RADIUS, TROOP_WANDER_DISTANCE, TROOP_WANDER_JITTER)
  end
end

function Troop:do_automatic_movement()

  --separate from other troops
  local sameTeam = function(object) return object.team == self.team end
  local notSameTeam = function(object) return object.team ~= self.team end
  self:steering_separate(TROOP_SEPARATION_RADIUS, troop_classes, TROOP_SEPARATION_WEIGHT, notSameTeam)
  self:steering_separate(TROOP_SEPARATION_RADIUS_SAME_TEAM, troop_classes, TROOP_SEPARATION_WEIGHT_SAME_TEAM, sameTeam)

  --cohesion with other troops
  if self.team then
    local team = Helper.Unit.teams[self.team]
    self:add_cohesion(team:get_center(), TROOP_COHESION_MIN_DISTANCE, TROOP_COHESION_WEIGHT)
  end

  --rotate towards target or velocity
  if self:in_range('assigned')() then
    self:rotate_towards_object(self.assigned_target, 1)
  elseif self:in_range('regular')() then
    self:rotate_towards_object(self.target, 1)
  else
    self:rotate_towards_velocity(1)
  end
end

function Troop:update_ai_logic()
  -- This function is only called when the unit is in the 'normal' state.
  -- It represents the unit's autonomous decision-making process.

  -- 1. VALIDATE CURRENT TARGET
  -- First, check if our current target is dead or invalid. If so, clear it.
  local assigned_target = self.assigned_target
  local regular_target = self.target

  if assigned_target and assigned_target.dead then
    self:clear_assigned_target()
  end
  if regular_target and regular_target.dead then
    self:clear_my_target()
  end

  -- For units with a hard max range (no infinite_range), drop the auto-acquired
  -- target if it has drifted outside attack range so the unit stops chasing /
  -- aiming at unreachable enemies. Assigned (player-commanded) targets are kept.
  if regular_target and not self.infinite_range then
    if self:distance_to_object(regular_target) > (self.attack_range or 0) then
      self:clear_my_target()
      regular_target = nil
    end
  end

  local cast_target = nil
  if self.assigned_target then
    cast_target = self.assigned_target
  elseif regular_target then
    --should also check if the target is too far away compared to other enemies
    cast_target = regular_target
  end


  -- 2. ACQUIRE NEW TARGET
  -- If we don't have a target, try to find the closest one within our aggro range.
  if not cast_target then
      --find target if not already found
      -- pick random in attack range
      -- or closest in aggro range
      local candidate = Helper.Target:get_close_enemy(self)
      if candidate and not self.infinite_range then
        if self:distance_to_object(candidate) > (self.attack_range or 0) then
          candidate = nil
        end
      end
      self:set_target(candidate)
      cast_target = self.target
  end

  -- 3. ACT BASED ON TARGET STATUS
  -- If we have a valid target (either pre-existing or newly acquired)...
  if cast_target then
      -- 3a. CHECK IF WE CAN ATTACK.
      -- We must be in range AND our cast must be off cooldown.
      if Helper.Unit:can_cast(self, cast_target) then
          -- If yes, commit to casting.
          -- NOTE: Your can_cast helper might do both checks, which is fine!
          self:setup_cast(cast_target)
      end
  end
end


function Troop:set_rally_position(i)
  local team = Helper.Unit.teams[self.team]
  self.target_pos = {x = team.rallyCircle.x + math.random(-i, i), y = team.rallyCircle.y + math.random(-i, i)}

end

-- ===================================================================
-- REFACTORED Troop:push
-- Now calls the standardized helper function.
-- ===================================================================
function Troop:push(f, r, push_invulnerable, duration)
  -- Set a default duration if one isn't provided
  duration = duration or KNOCKBACK_DURATION_ENEMY
  
  -- Call the universal knockback function
  Helper.Unit:apply_knockback(self, f, r, duration, push_invulnerable)
end


function Troop:draw()
  --graphics.circle(self.x, self.y, self.attack_sensor.rs, orange[0], 1)

  local final_scale_x = self.hfx.attack_scale_x.x 
    * self.hfx.move_scale_x.x 
    * self.hfx.survivor_scale.x
    * self.hfx.hit.x 
  local final_scale_y = self.hfx.attack_scale_y.x 
    * self.hfx.move_scale_y.x
    * self.hfx.survivor_scale.x
    * self.hfx.hit.x 

  graphics.push(self.x, self.y, self.r, final_scale_x, final_scale_y)
  self:draw_buffs()

  -- Distance multiplier glow effect
  self:draw_distance_glow()

  -- -- darken the non-selected units
  -- local color = self.color:clone()
  -- color = color:lighten(SELECTED_PLAYER_LIGHTEN)

  --draw unit model (rectangle not circle??)
  graphics.rectangle(self.x, self.y, self.display_size*.66, self.display_size*.66, 3, 3, self.hfx.hit.f and fg[0] or self.color)

  -- if not self.selected then
  --   graphics.rectangle(self.x, self.y, 3, 3, 1, 1, self.color)
  -- end

  if self.state == unit_states['casting'] then
    self:draw_cast_timer()
  end
  if self.state == unit_states['channeling'] then
    self:draw_channeling()
  end

  -- the attack pulse: a circle that swells through the cast and closes in
  -- through the cooldown
  self:draw_cooldown_timer()
  if self.bubbled then 
    graphics.circle(self.x, self.y, self.display_size, yellow_transparent_weak)
  end
  --not going very transparent
  if self:isShielded() then
    local color = yellow[5]:clone()
    color.a = 0.3
    graphics.circle(self.x, self.y, self.display_size*0.6, color)
  end

  --draw aggro sensor
  -- graphics.circle(self.x, self.y, self.aggro_sensor.rs, yellow[5], 2)

  graphics.pop()
end

-- (Not drawn any more: the attack pulse in draw_cooldown_timer shows the
-- cooldown, as it did at 88092b6c. Kept for the laser troop's override.)

function Troop:draw_attack_timer_bar()
  -- Cooldown-only bar (the cast-phase "firing bar" was removed). Progress
  -- matches the engine's actual readiness check, which scales attack_cooldown
  -- by closest_enemy_distance_multiplier; using the raw timer would end the
  -- bar early or hide it before the unit is truly ready.
  if self.state == unit_states['casting'] then return end

  local base_cd = self.attack_cooldown or 1
  local cd_timer = self.attack_cooldown_timer or 0
  local distance_multiplier = Helper.Unit:distance_multiplier_for(self)
  local adjusted_cd = base_cd * distance_multiplier
  -- elapsed since cooldown started; valid for both positive and negative timer values.
  local elapsed = base_cd - cd_timer
  if adjusted_cd <= 0 or elapsed >= adjusted_cd then
    return -- unit is actually ready, hide the bar
  end
  local progress = math.clamp(elapsed / adjusted_cd, 0, 1)

  local body_size = self.display_size or (self.shape and (self.shape.w or self.shape.rs)) or 8
  local bar_w = math.max(10, body_size)
  local bar_h = 2
  local bar_x = self.x - bar_w / 2
  local bar_y = self.y + (body_size / 2) + 3

  graphics.rectangle(self.x, bar_y + bar_h / 2, bar_w, bar_h, 1, 1, bg[5])
  if progress > 0 then
    local fill_w = bar_w * progress
    graphics.rectangle(bar_x + fill_w / 2, bar_y + bar_h / 2, fill_w, bar_h, 1, 1, white_transparent)
  end
end

function Troop:draw_distance_glow()
  local tier = Helper.Unit.closest_enemy_distance_tier

  if tier and self.close_range_haste then
    local glow_multipliers = {
      [1] = 0.1,
      [2] = 0.07,
      [3] = 0.04,
    }

    local glow_intensity = glow_multipliers[tier]
    
    local glow_color = green[0]:clone()
    glow_color.a = glow_intensity

    local glow_color_2 = green[0]:clone()
    glow_color_2.a = glow_intensity * 0.5
    
    -- Draw glow rings
    local body_size = (self.display_size or self.shape.w) / 2
    graphics.circle(self.x, self.y, body_size, glow_color, 2)
    graphics.circle(self.x, self.y, body_size + 2, glow_color_2, 2)
  end
end

function Troop:create_distance_tier_effect(tier)
--pass
end

function Troop:get_attack_pitch_multiplier()
  if self:my_target() then
    local distance_multiplier = Helper.Unit:distance_multiplier_for(self)
    -- Lower distance multiplier (closer) = higher pitch
    -- Higher distance multiplier (farther) = lower pitch
    local pitch_multiplier = 1 - distance_multiplier
    return pitch_multiplier + 1
  end
  return 1.0
end

function Troop:get_attack_volume_multiplier()
  if self:my_target() then
    local distance_multiplier = Helper.Unit:distance_multiplier_for(self)
    local volume_multiplier = 1 - distance_multiplier
    return 1 + (volume_multiplier * 2)
  end
  return 1.0
end

function Troop:draw_cooldown_timer()
  -- The attack pulse, as at 88092b6c: the circle swells through the cast and
  -- closes in through the cooldown. Nothing is drawn once the unit is ready,
  -- or while it is channeling (the laser's windup draws itself).
  if self.state == unit_states['channeling'] then return end
  local is_casting = (self.state == unit_states['casting'])

  local bodySize = (self.display_size and self.display_size / 2) or self.shape.rs or self.shape.w / 2 or 5
  local min_radius_mod = 0.3
  local max_radius_mod = 1.2
  local min_radius, max_radius = min_radius_mod * bodySize, max_radius_mod * bodySize
  local current_radius

  if is_casting then
    local cast_progress = 1 - ((self.castObject and self.castObject.elapsedTime) or 0) / (self.cast_time or 0.1)
    cast_progress = math.clamp(cast_progress, 0, 1)
    current_radius = min_radius + (max_radius - min_radius) * cast_progress
  else
    -- Measured against the cooldown the unit actually waits (shorter up
    -- close with Point blank), so the circle closes as the unit is ready.
    local base_cd = self.attack_cooldown or 1
    local adjusted_cd = base_cd * Helper.Unit:distance_multiplier_for(self)
    local elapsed = base_cd - (self.attack_cooldown_timer or 0)
    if adjusted_cd <= 0 or elapsed >= adjusted_cd then return end
    local remaining = 1 - math.clamp(elapsed / adjusted_cd, 0, 1)
    current_radius = min_radius + (max_radius - min_radius) * remaining
  end

  current_radius = math.max(0, current_radius)
  graphics.circle(self.x, self.y, current_radius, white_transparent_weak)
end

function Troop:attack(area, mods)

  --on attack callbacks
  if self.onAttackCallbacks then
    self:onAttackCallbacks(self.target)
  end
  mods = mods or {}
  local t = {group = main.current.effects, x = mods.x or self.x, y = mods.y or self.y, r = self.r, w = (area or 64), color = self.color, damage = function() return self.dmg end,
    character = self.character, level = self.level, parent = self, is_troop = true, unit = self}
  Area(table.merge(t, mods))

end

function Troop:bubble(duration)
  self.bubbled = true
  self.t:after(duration, function() self.bubbled = false end)
end


function Troop:onDeath()
  self.state_change_functions['death'](self)
  self.death_function()
end



function Troop:set_character()
  --override in subclasses
end

function Troop:hit(damage, from, damageType, playHitEffects, cannotProcOnHit)
  -- Mark this unit as a troop for the damage helper
  self.is_troop = true
  -- Consistent hit feedback on every damage source (projectiles, spells, AoEs,
  -- collisions). helper_damage shakes too but only when playHitEffects is set,
  -- which leaves collision damage silent.
  table.random({player_hit1, player_hit2}):play{pitch = random:float(0.95, 1.05), volume = 1.275}
  camera:shake(2, 0.15)
  Helper.Damage:indirect_hit(self, damage, from, damageType, playHitEffects)
end

function Troop:die()
  Troop.super.die(self)
  if self.dead then return end
  self.dead = true
  Stats_Current_Run_Troop_Deaths()

  if self.parent and self.parent.summons then
    self.parent.summons = self.parent.summons - 1
  end

  self.state_change_functions['death'](self)
  self.death_function()
end

function Troop:on_collision_enter(other, contact)
  -- Teammates bump bodies (TROOP_COLLISION) and nothing more: no damage,
  -- launch or sound.
  if other and other.is_troop then return end
  local x, y = contact:getPositions()

  if other:is(Wall) then
      self:bounce(contact:getNormal())
      local r = random:float(0.9, 1.1)
      player_hit_wall1:play{pitch = r, volume = 0.1}
      pop1:play{pitch = r, volume = 0.2}
  elseif table.any(main.current.enemies, function(v) return other:is(v) end) then
    -- A pinball-charging boss applies its own shove and damage.
    if other.pinball_charging then return end
    -- A contact attacker (the swarmer) hits on its own cooldown instead.
    if other.contact_attack then return end

    local duration = KNOCKBACK_DURATION_ENEMY
    local push_force = LAUNCH_PUSH_FORCE_ENEMY
    local dmg = REGULAR_PUSH_DAMAGE

    if other.class == 'boss' then
      duration = KNOCKBACK_DURATION_BOSS
      push_force = LAUNCH_PUSH_FORCE_BOSS
      dmg = BOSS_PUSH_DAMAGE
    elseif other.class == 'special_enemy' or other.class == 'miniboss' then
      duration = KNOCKBACK_DURATION_SPECIAL_ENEMY
      push_force = LAUNCH_PUSH_FORCE_SPECIAL_ENEMY
      dmg = SPECIAL_PUSH_DAMAGE
    end
    
    self:push(push_force, self:angle_to_object(other) + math.pi, nil, duration)
    --delay the damage to avoid box2d lock
    self.t:after(0, function()
      if self and not self.dead then
        self:hit(dmg, other, nil, false, true)
      end
    end)
  elseif table.any(main.current.friendlies, function(v) return other:is(v) end) then
      -- Handle damage impulse propagation
      local vx, vy = self:get_velocity()
      local speed = math.sqrt(vx * vx + vy * vy)
      if speed > 50 then -- Only propagate if moving fast enough
          local angle = math.atan2(vy, vx)
          other:push(LAUNCH_PUSH_FORCE_ENEMY, angle, nil)
      end
  end
end

function Troop:setup_cast()
  --overridden in subclasses
end

function Troop:removeHealFlag(duration)
  self.t:after(duration, function() self.beingHealed = false end, 'cancelHealFlag')
end


function Troop:heal(amount)
  local hp = self.hp
  self.hfx:use('hit', 0.25, 200, 10)
  self.hp = self.hp + amount
  if self.hp > self.max_hp then self.hp = self.max_hp end
end

function Troop:get_hurt_ally(sensor)
  local allies = self:get_objects_in_shape(sensor, troop_classes)
  if not allies or #allies == 0 then return false end
  for _, ally in ipairs(allies) do
    if ally.hp < ally.max_hp and self.id ~= ally.id and ally.beingHealed == false then
      return ally
    end
  end
  return false
end

function Troop:get_most_hurt_ally(sensor)
  local allies = self:get_objects_in_shape(sensor, {Troop})
  if not allies or #allies == 0 then return false end
  local pct = 1
  local target = nil
  for _, ally in ipairs(allies) do
    if ally.hp < ally.max_hp and self.id ~= ally.id then
      if ( ally.hp / ally.max_hp ) < pct and not ally.bubbled and ally.beingHealed == false then
        target = ally
        pct = ally.hp / ally.max_hp
      end
    end
  end
  if target then return target end
  return false
end

function Troop:get_hurt_ally_without_shield(sensor)
  local allies = self:get_objects_in_shape(sensor, {Troop})
  if not allies or #allies == 0 then return false end
  for _, ally in ipairs(allies) do
    if ally.hp < ally.max_hp and self.id ~= ally.id and not ally.shielded and not ally.bubbled and ally.beingHealed == false then
      return ally
    end
  end
  return false
end

function Troop:get_team()
  if not self.team then return end
  return Helper.Unit.teams[self.team]
end
