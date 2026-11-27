-- Core particles: dropped where the party kills an enemy, pulled in by a
-- troop that walks near, and credited to the save and the run on arrival.
-- The rules (how many, what value, which troop, when collected, what is
-- credited) are plain functions in prestige.lua; this is the arena object.

local core_fill, core_edge
local function core_colors()
  if not core_fill then
    core_fill = Color(168/255, 107/255, 255/255, 1)
    core_edge = Color(0.86, 0.78, 1, 1)
  end
  return core_fill, core_edge
end

-- pickup sound, throttled so a burst of pickups is not a wall of noise
local CORE_SOUND_COOLDOWN = 0.07
local last_core_sound = -1

-- pitch rises as the level's quota fills (Prestige.pickup_pitch)
local function play_pickup_sound(pitch)
  local now = love and love.timer and love.timer.getTime() or 0
  if now - last_core_sound < CORE_SOUND_COOLDOWN then return end
  last_core_sound = now
  if gold2 then
    gold2:play{pitch = (pitch or 1.25) * random:float(0.98, 1.02), volume = 0.18}
  end
end

CoreParticle = Object:extend()
CoreParticle.__class_name = 'CoreParticle'
CoreParticle:implement(GameObject)
function CoreParticle:init(args)
  self:init_game_object(args)
  self.value = args.value or 1
  self.from_x, self.from_y = self.x, self.y
  local angle = random:float(0, 2*math.pi)
  local dist = random:float(3, 12)
  self.to_x, self.to_y = self.x + math.cos(angle)*dist, self.y + math.sin(angle)*dist
  self.pop_duration = random:float(0.22, 0.32)
  self.hop = random:float(5, 9)
  self.age = 0
  self.z = 0
  self.size = 2.6
  self.mode = 'pop'
  self.speed = 0
  self.target = nil
end

function CoreParticle:update(dt)
  self:update_game_object(dt)
  local arena = self.arena
  if not arena or arena.dead or not arena.main then
    self.dead = true
    return
  end
  self.age = self.age + dt

  if self.mode == 'pop' then
    local t = math.min(1, self.age / self.pop_duration)
    local e = 1 - (1 - t)*(1 - t)
    self.x = self.from_x + (self.to_x - self.from_x)*e
    self.y = self.from_y + (self.to_y - self.from_y)*e
    self.z = math.sin(t*math.pi)*self.hop
    if t >= 1 then
      self.z = 0
      self.mode = 'rest'
      self.spring:pull(0.35, 200, 10)
    end
    return
  end

  if arena.died then return end

  if self.mode == 'rest' then
    local troops = Prestige.living_troops(Helper and Helper.Unit and Helper.Unit.teams)
    local target = Prestige.pickup_target(self.x, self.y, troops, PRESTIGE_PICKUP_RADIUS)
    if target then
      self.target = target
      self.mode = 'fly'
      self.speed = 40
    end
    return
  end

  if self.mode == 'fly' then
    local target = self.target
    if not target or target.dead then
      self.target = nil
      self.mode = 'rest'
      return
    end
    self.speed = math.min(self.speed + 700*dt, 320)
    local dx, dy = target.x - self.x, target.y - self.y
    local d = math.sqrt(dx*dx + dy*dy)
    local step = self.speed*dt
    if d <= step or Prestige.pickup_reached(self.x, self.y, target) then
      self.x, self.y = target.x, target.y
      self:collect()
      return
    end
    self.x = self.x + dx/d*step
    self.y = self.y + dy/d*step
  end
end

function CoreParticle:collect()
  if self.dead then return end
  self.dead = true
  self.target = nil
  local run = main and main.current
  Prestige.collect(run, self.value)
  local arena = self.arena
  -- what the level has collected so far, against its quota
  if arena then arena.level_cores = (arena.level_cores or 0) + self.value end
  local quota = arena and arena.spawn_manager and arena.spawn_manager.core_quota
  play_pickup_sound(Prestige.pickup_pitch(arena and arena.level_cores, quota))
  if arena and arena.effects and not arena.dead then
    local fill = core_colors()
    for i = 1, 2 do
      HitParticle{group = arena.effects, x = self.x, y = self.y, color = fill, v = random:float(30, 60), duration = random:float(0.15, 0.25)}
    end
  end
  self.arena = nil
end

function CoreParticle:draw()
  local fill, edge = core_colors()
  local x, y, r = self.x, self.y - self.z, self.size
  graphics.push(x, y, 0, self.spring.x, self.spring.x)
    graphics.polygon({x, y - r*1.3, x + r, y, x, y + r*1.3, x - r, y}, fill)
    graphics.polygon({x, y - r*1.3, x + r, y, x, y + r*1.3, x - r, y}, edge, 1)
  graphics.pop()
end

function CoreParticle:die()
  self.dead = true
  self.target = nil
  self.arena = nil
end

-- An enemy killed by the party drops its cores. Enemies killed by the
-- end-of-level cascade (flagged no_core_drop), escapes (they never reach
-- Enemy:die) and anything that dies once the level is over or lost drop
-- nothing. The debug arena drops nothing.
function Spawn_Core_Drops(enemy)
  if not enemy or enemy.no_core_drop or enemy.core_dropped then return end
  local run = main and main.current
  local arena = run and run.current_arena
  if not arena or arena.dead or arena.died or arena.level_cleared or arena.transitioning or not arena.effects then return end
  if Prestige.debug or Prestige.is_debug(run.level) then return end
  if not (enemy.x and enemy.y) then return end
  enemy.core_dropped = true
  -- a swarmer's hp on this level, to measure a big enemy against
  local swarmer_hp
  if SCALED_ENEMY_HP and REGULAR_ENEMY_HP and enemy_type_to_stats and enemy_type_to_stats['swarmer'] then
    swarmer_hp = SCALED_ENEMY_HP(arena.level, REGULAR_ENEMY_HP) * (enemy_type_to_stats['swarmer'].hp or 1)
  end
  local count = Prestige.drop_count(enemy.class, enemy.max_hp, swarmer_hp)
  for _, value in ipairs(Prestige.drop_values(enemy.class, run.zone or 1, count)) do
    CoreParticle{group = arena.effects, x = enemy.x, y = enemy.y, value = value, arena = arena}
  end
end

-- Takes every particle still on an arena's floor away: uncollected cores
-- are lost.
function Clear_Core_Particles(arena)
  if not arena or not arena.effects then return end
  for _, particle in ipairs(arena.effects:get_objects_by_class(CoreParticle)) do
    if particle and not particle.dead then particle:die() end
  end
end
