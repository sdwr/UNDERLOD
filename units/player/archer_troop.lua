Archer_Troop = Troop:extend()
function Archer_Troop:init(data)
  self.base_attack_range = TROOP_ARCHER_RANGE
  Archer_Troop.super.init(self, data)

  self.backswing = data.backswing or 0.1
  -- Cast/cooldown values are now set in calculate_stats() first run
end

-- The Marine's rifle is hitscan: the shot lands as the cast ends
-- (HitscanShot), no projectile.
function Archer_Troop:create_spelldata()
  return {
    on_attack_callbacks = true,
    color = blue[0],
    damage = function() return self.dmg end,
    -- Quieter and higher-pitched than the default arrow release (2 / 1.0):
    -- the archer fires often enough that the default was fatiguing.
    volume = 0.6,
    pitch = 1.4,
  }
end

function Archer_Troop:setup_cast(cast_target)
  local data = {
    name = 'shot',
    oncast = function() end,
    oncastfinish = function() 
      self:stretch_on_attack()
    end,
    -- the target must still be alive and in range when the shot lands
    valid_on_cast = function(cast) return Hitscan_Target_Valid(self, cast.target) end,
    unit = self,
    target = cast_target,
    backswing = self.backswing,
    instantspell = true,
    spellclass = HitscanShot,
    spelldata = self:create_spelldata()
  }
  self.castObject = Cast(data)
end

--instant attack skips the unit cooldown, is a double attack or retaliate
function Archer_Troop:instant_attack(cast_target, damage_multi)
  local spelldata = self:create_spelldata()
  spelldata.on_attack_callbacks = false
  spelldata.unit = self
  spelldata.target = cast_target
  if damage_multi then
    spelldata.damage = function() return self.dmg * damage_multi end
  end
  HitscanShot(spelldata)
end

-- Multi-shot: the extra shots (two, four with extraMultishot) each hit a
-- different other enemy in range at the multi-shot damage, the ones nearest
-- the line of the main shot first. With fewer enemies in range, fewer
-- extra shots.
function Archer_Troop:multishot(angle, target)
  local proc = Get_Static_Proc(self, 'multishot')
  local damage_multi = proc and proc:get_damage_multi() or 1
  local shots = Get_Static_Proc(self, 'extraMultishot') and 4 or 2

  local candidates = {}
  local sensor = Circle(self.x, self.y, self.attack_sensor.rs)
  for _, enemy in ipairs(self:get_objects_in_shape(sensor, main.current.enemies)) do
    if enemy ~= target and Hitscan_Target_Valid(self, enemy) then
      local d = math.atan2(enemy.y - self.y, enemy.x - self.x) - angle
      local off = math.abs(math.atan2(math.sin(d), math.cos(d)))
      table.insert(candidates, {enemy = enemy, off = off})
    end
  end
  table.sort(candidates, function(a, b) return a.off < b.off end)

  for i = 1, math.min(shots, #candidates) do
    self:instant_attack(candidates[i].enemy, damage_multi)
  end
end

--need to implement generic cooldown time and cast time, so that we can use the same logic for all units
--it should go on UNIT, not on TROOP or CHARACTER
--and have decision-making separate from the actual attack
--so that enemies can be controlled by their own logic
--but the attack itself (plus interaction with stun, slow, etc) is the same for all units

--we can even use the helper state machine to manage the state changes
--states are:
--1. normal - can move (chasing enemy), can attack if cooldown is ready
--2. following - is following mouse 
--3. rallying - is moving to rally point
--4. casting - is casting an attack + standing still
--5. stopped - after casting, is standing still, can move but won't by default (backswing)
--6. frozen - is stunned

--do we need modifiable state change functions? or can they be hard-coded in unit base class?
--even if every unit has the same attack process - 1 attack w 1 cast time, 1 cooldown time, 1 attack range
--targeting and movement will be different
-- so the state from 'casting' to 'normal' will be different for each unit
--as it picks up a new target, or moves to a new position
-- that could be handled in the character :update() function, after the state change

--should maybe add previous state to the state change functions, so we know what the unit was doing before

function Archer_Troop:update(dt)
  --movement state changes happen here
  Archer_Troop.super.update(self, dt)
  self.attack_sensor.rs = self.attack_range
end

function Archer_Troop:set_state_functions()
  --if ready to cast and has target in range, start cast
  self.state_always_run_functions['always_run'] = function()    
  end

  self.state_always_run_functions['casting'] = function(self)
  end

  self.state_always_run_functions['normal_or_stopped'] = function(self)
  end

  --cancel on death
  self.state_change_functions['death'] = function(self)
    self:cancel_cast()
    Helper.Unit:unclaim_target(self)
  end
end

function Archer_Troop:set_character()
  self.attack_sensor = Circle(self.x, self.y, self.base_attack_range)

  -- Archer has a finite max range; only target enemies within attack_range.
  self.infinite_range = false

  self:set_state_functions()
  -- Cast/cooldown values are set in calculate_stats() first run
end


function Archer_Troop:draw()
  Archer_Troop.super.draw(self)
end

function Archer_Troop:draw_cast_timer()
  Archer_Troop.super.draw_cast_timer(self)
end
