-- Core particles and the end-of-wave blast.
-- A killed enemy drops core particles; a troop that walks near pulls them in
-- and collects them, and the wave ends once its quota is collected
-- (SpawnManager:quota_met). Each core collected also pays XP to the save
-- (Prestige.core_collected: in memory; it is written at the wave's end). The rules (how many, which troop, when collected, the
-- pitch) are plain functions in prestige.lua; these are the arena objects.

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

local function play_pickup_sound(pitch, volume, bright)
  local now = love and love.timer and love.timer.getTime() or 0
  if now - last_core_sound < CORE_SOUND_COOLDOWN then return end
  last_core_sound = now
  if gold2 then
    pitch = (pitch or 1.25) * random:float(0.98, 1.02)
    gold2:play{pitch = pitch, volume = volume or 0.18}
    -- the bright copy: the same sound higher up, coming in near the quota
    if bright and bright > 0.01 then
      gold2:play{pitch = pitch * PRESTIGE_PICKUP_BRIGHT.pitch, volume = bright}
    end
  end
end

-- the living troops, gathered once a frame for every particle
local troops_cache, troops_frame
local function living_troops()
  if troops_frame ~= frame or not troops_cache then
    troops_frame = frame
    troops_cache = Prestige.living_troops(Helper and Helper.Unit and Helper.Unit.teams)
  end
  return troops_cache
end

-- whether cores can be collected in an arena right now: a wave is being
-- fought and its quota is not met yet
local function collecting(arena)
  local sm = arena and arena.spawn_manager
  return sm ~= nil and sm.core_quota ~= nil and sm.state == 'spawning' and not arena.died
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

  if not collecting(arena) then
    self.target = nil
    self.mode = 'rest'
    return
  end

  if self.mode == 'rest' then
    local target = Prestige.pickup_target(self.x, self.y, living_troops(), PRESTIGE_PICKUP_RADIUS)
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
      self.vfx_troop = target
      self:collect()
      return
    end
    self.x = self.x + dx/d*step
    self.y = self.y + dy/d*step
    if VFX and VFX.core_trail_push then VFX.core_trail_push(self) end
  end
end

-- A short '+1 point' over the party when a core fills an XP bar.
local function point_notice(arena, x, y, points)
  if not (Text2 and arena and arena.effects and arena.t) then return end
  local text = Text2{group = arena.effects, x = x, y = y - 12, lines = {
    {text = '[yellow]+' .. points .. (points == 1 and ' point' or ' points'), font = pixul_font, alignment = 'center'},
  }}
  arena.t:after(1.2, function() text.dead = true end)
end

-- counts towards the wave's quota, and pays its XP
function CoreParticle:collect()
  if self.dead then return end
  self.dead = true
  self.target = nil
  local arena = self.arena
  self.arena = nil
  if not collecting(arena) then return end
  arena.wave_cores = (arena.wave_cores or 0) + self.value
  local points = Prestige.core_collected(self.value)
  if points > 0 then point_notice(arena, self.x, self.y, points) end
  local quota = arena.spawn_manager.core_quota
  local volume, bright = Prestige.pickup_volumes(arena.wave_cores, quota)
  play_pickup_sound(Prestige.pickup_pitch(arena.wave_cores, quota), volume, bright)
  if VFX and VFX.core_pop then VFX.core_pop(arena, self.x, self.y, self.vfx_troop, quota and quota > 0 and arena.wave_cores / quota or 0) end
  if arena.effects then
    local fill = core_colors()
    for i = 1, 2 do
      HitParticle{group = arena.effects, x = self.x, y = self.y, color = fill, v = random:float(30, 60), duration = random:float(0.15, 0.25)}
    end
  end
end

function CoreParticle:draw()
  if self.vtn and VFX and VFX.draw_core_trail then VFX.draw_core_trail(self) end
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

-- An enemy killed while a wave is being fought drops its cores. Enemies
-- killed by the blast (flagged no_core_drop), escapes (they never reach
-- Enemy:die), anything on a boss level or in the debug arena (no quota), and
-- anything that dies once the wave's quota is met drop nothing.
function Spawn_Core_Drops(enemy)
  if not enemy or enemy.no_core_drop or enemy.core_dropped then return end
  local run = main and main.current
  local arena = run and run.current_arena
  if not arena or arena.dead or arena.level_cleared or arena.transitioning or not arena.effects then return end
  if not collecting(arena) then return end
  if not (enemy.x and enemy.y) then return end
  enemy.core_dropped = true
  if Hitch then Hitch.mark('core drop from ' .. tostring(enemy.type)) end
  -- a swarmer's hp on this level, to measure a big enemy against
  local swarmer_hp
  if SCALED_ENEMY_HP and REGULAR_ENEMY_HP and enemy_type_to_stats and enemy_type_to_stats['swarmer'] then
    swarmer_hp = SCALED_ENEMY_HP(arena.level, REGULAR_ENEMY_HP) * (enemy_type_to_stats['swarmer'].hp or 1)
  end
  local count = Prestige.drop_count(enemy.class, enemy.max_hp, swarmer_hp)
  for _, value in ipairs(Prestige.drop_values(count)) do
    CoreParticle{group = arena.effects, x = enemy.x, y = enemy.y, value = value, arena = arena}
  end
end

-- Takes every particle still on an arena's floor away.
function Clear_Core_Particles(arena)
  if not arena or not arena.effects then return end
  for _, particle in ipairs(arena.effects:get_objects_by_class(CoreParticle)) do
    if particle and not particle.dead then particle:die() end
  end
end

-- The end-of-wave blast: a ring that grows from (x, y) until it has crossed
-- the whole screen. Every enemy it passes dies, dropping nothing, and every
-- core particle it passes is taken away. on_done is called once it is out.
WaveBlast = Object:extend()
WaveBlast.__class_name = 'WaveBlast'
WaveBlast:implement(GameObject)
function WaveBlast:init(args)
  self:init_game_object(args)
  self.arena = args.arena
  self.on_done = args.on_done
  self.duration = args.duration or PRESTIGE_BLAST_SECONDS or 0.6
  self.age = 0
  self.r = 0
  local ox = (self.arena and self.arena.offset_x) or 0
  local oy = (self.arena and self.arena.offset_y) or 0
  self.reach = 0
  for _, c in ipairs({{ox, oy}, {ox + gw, oy}, {ox, oy + gh}, {ox + gw, oy + gh}}) do
    self.reach = math.max(self.reach, math.sqrt((c[1] - self.x)^2 + (c[2] - self.y)^2))
  end
  self.reach = self.reach + 24
  self.ring_color = Color(1, 0.93, 0.75, 1)
  self.fill_color = Color(0.66, 0.42, 1, 0.2)
  self.flash_color = Color(1, 1, 1, 0.3)
  self.screen_x, self.screen_y = ox + gw/2, oy + gh/2
  if VFX and VFX.blast_started then VFX.blast_started(self) end
end

function WaveBlast:sweep(r)
  local arena = self.arena
  if not arena or arena.dead or not arena.main then return end
  for _, e in ipairs(arena.main:get_objects_by_classes(main.current.enemies) or {}) do
    if e and not e.dead and e.x and e.y and (not r or (e.x - self.x)^2 + (e.y - self.y)^2 <= r*r) then
      e.no_core_drop = true
      -- where the blast came from, for the dissolve (vfx/vfx.lua)
      e.vfx_blast_x, e.vfx_blast_y = self.x, self.y
      if e.die then e:die() end
    end
  end
  if arena.effects then
    for _, particle in ipairs(arena.effects:get_objects_by_class(CoreParticle)) do
      if particle and not particle.dead and (not r or (particle.x - self.x)^2 + (particle.y - self.y)^2 <= r*r) then particle:die() end
    end
  end
end

function WaveBlast:update(dt)
  self:update_game_object(dt)
  if self.done then return end
  self.age = self.age + dt
  local p = math.min(1, self.age / self.duration)
  self.r = self.reach * (1 - (1 - p)*(1 - p))
  self:sweep(self.r)
  if p >= 1 then
    self.done = true
    -- anything the ring missed (off the screen, or just spawned)
    self:sweep(nil)
    self.dead = true
    if self.on_done then self.on_done() end
  end
end

function WaveBlast:draw()
  local p = math.min(1, self.age / self.duration)
  if p < 0.35 then
    self.flash_color.a = 0.3 * (1 - p/0.35)
    graphics.rectangle(self.screen_x, self.screen_y, gw*2, gh*2, nil, nil, self.flash_color)
  end
  self.fill_color.a = 0.2 * (1 - p)
  graphics.circle(self.x, self.y, self.r, self.fill_color)
  self.ring_color.a = 1 - 0.6*p
  graphics.circle(self.x, self.y, self.r, self.ring_color, 1 + 3*(1 - p))
  if VFX and VFX.draw_blast_extra then VFX.draw_blast_extra(self, p) end
end
