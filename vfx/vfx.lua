-- Visual effects. Every effect is behind one switch in the VFX table below:
-- set a switch to false (VFX.deaths = false) to turn that effect off, or
-- VFX.on = false for all of them. The looks and timings are ported from
-- Sprite Fusion's open pixel-art VFX recipes (pickup, impact, ice,
-- lightning, heal), scaled down to the 480x270 canvas and drawn with the
-- engine's primitives.
--
-- Every hook is safe with its switch off, outside an arena and with nil
-- arguments. A hook that errors turns its own switch off and prints once.
-- Effects use their own random numbers, never the game's (random /
-- math.random), so they cannot change what the game rolls.

VFX = {
  on = true,
  cores = true,            -- core trail, core bar pulse
  core_flash = true,       -- the white flash and glow where a core is picked up
  core_sparks = false,     -- the ring and sparks there
  deaths = true,           -- an enemy's death burst
  splats = true,           -- a dark splat on the floor where it died
  dissolve = true,         -- enemies killed by the wave-end blast
  arrivals = false,        -- emerge cracks, grit ring, risen silhouette
  miniboss_arrival = true, -- bigger cracks, darkening, camera shake
  blast = true,            -- the wave-end blast's flash and floor ripple
  sprayer_shots = false,   -- outline and trail on the sprayer's shots
  arc_edges = true,        -- bright leading edge on arcspread bands
  focus_ring = false,      -- Focus marks as a ring round the enemy
  frost_nova = false,
  storm = false,           -- Storm's chain lightning as a jagged bolt
  mend = false,            -- rising crosses on a healed troop
  floor = true,            -- the arena floor pattern
  floor_motes = true,      -- slow motes over the floor
  menus = true,            -- level screen point notice, tree glows
  shake = true,            -- camera shake on a miniboss arrival
  full_res_lasers = true,      -- laser aim lines and beams at window resolution
  full_res_projectiles = false,-- shots, arrows, mortar shells in flight, arcspread bands
  full_res_specials = false,    -- special enemies' and minibosses' bodies, with their overlays
  full_res_smooth_lines = true, -- smooth (anti-aliased) line edges in that pass

  -- caps: front particles per arena, and per kind
  max_particles = 300,
  caps = {spark = 120, star = 60, ring = 24, disc = 12, glow = 6, bolt = 10, cross = 30, shard = 40,
    mote = 50, dust = 40, bit = 160, screen = 2, vignette = 1, ghost = 30},
  -- caps: floor decals per arena, and per kind
  max_ground = 60,
  ground_caps = {splat = 40, scar = 10, ripple = 3, frost = 3},

  splat_seconds = 4,
  scar_seconds = 1.8,
  spray_trail = 9,         -- px of trail behind a sprayer shot
  miniboss_shake = 3,
  floor_contrast = 1,      -- scales every floor alpha
  floor_motes_count = 12,
}

-- ---------------------------------------------------------------- helpers
local sin, cos, sqrt, floor, min, max, abs, pi = math.sin, math.cos, math.sqrt, math.floor, math.min, math.max, math.abs, math.pi
local TAU = 2*pi

-- own random numbers (Park-Miller): the game's are left alone
local seed = 20261201
local function rnd() seed = (seed*16807) % 2147483647; return seed/2147483647 end
local function rr(a, b) return a + (b - a)*rnd() end

local function num(v) return type(v) == 'number' and v == v and v > -1e7 and v < 1e7 end
local function clamp(v, a, b) if v < a then return a elseif v > b then return b end return v end
local function out_cubic(t) t = 1 - clamp(t, 0, 1); return 1 - t*t*t end

-- r, g, b of a colour, or a light grey
local function rgb(c)
  if type(c) == 'table' and num(c.r) and num(c.g) and num(c.b) then
    return clamp(c.r, 0, 1), clamp(c.g, 0, 1), clamp(c.b, 0, 1)
  end
  return 0.85, 0.85, 0.85
end

local warned, broken = {}, {}
local function fail(name, err)
  name = name or 'on'
  broken[name] = true
  if type(VFX[name]) == 'boolean' and name ~= 'on' then VFX[name] = false end
  if not warned[name or '?'] then
    warned[name or '?'] = true
    local what = (type(VFX[name]) == 'boolean' and name ~= 'on') and ' turned off: ' or ' error, its particles cleared: '
    print('[vfx] ' .. name .. what .. tostring(err))
  end
end
VFX.fail = fail
VFX.broken = broken

-- fn behind switch (nil: only VFX.on), errors caught; returns fn's result
-- or false
local function guard(switch, fn, fail_name)
  local key = fail_name or switch or 'hook'
  return function(...)
    if not VFX.on or (switch and not VFX[switch]) or broken[key] then return false end
    local ok, res = pcall(fn, ...)
    if not ok then fail(key, res); return false end
    return res
  end
end

-- scratch colours: set before each draw call, never kept by graphics
local scratch = {}
local function col(i, r, g, b, a)
  local c = scratch[i]
  if not c then c = Color(1, 1, 1, 1); scratch[i] = c end
  c.r, c.g, c.b, c.a = clamp(r, 0, 1), clamp(g, 0, 1), clamp(b, 0, 1), clamp(a, 0, 1)
  return c
end
local quad = {0, 0, 0, 0, 0, 0, 0, 0}
local tri = {0, 0, 0, 0, 0, 0}

-- a rectangle hw x hh (half sizes) turned by ang, as a polygon
local function rot_rect(x, y, hw, hh, ang, c)
  local ca, sa = cos(ang), sin(ang)
  quad[1], quad[2] = x + ca*hw - sa*hh, y + sa*hw + ca*hh
  quad[3], quad[4] = x - ca*hw - sa*hh, y - sa*hw + ca*hh
  quad[5], quad[6] = x - ca*hw + sa*hh, y - sa*hw - ca*hh
  quad[7], quad[8] = x + ca*hw + sa*hh, y + sa*hw - ca*hh
  graphics.polygon(quad, c)
end

-- the arena effects go to: the one given, else the one being played; nil
-- if it is gone
local function live_arena(a)
  if not a then
    local run = main and main.current
    a = run and run.current_arena
  end
  if type(a) ~= 'table' or a.dead or not a.effects or not a.main then return nil end
  return a
end
VFX.live_arena = live_arena

-- palettes (light to dark)
local CORE = {{1, 1, 1}, {0.94, 0.9, 1}, {0.82, 0.71, 1}, {0.66, 0.42, 1}, {0.42, 0.25, 0.75}}
local ICE = {{1, 1, 1}, {0.86, 0.98, 1}, {0.65, 0.93, 1}, {0.38, 0.78, 0.96}, {0.23, 0.55, 0.85}}
local HEAL = {{1, 1, 1}, {0.9, 1, 0.86}, {0.67, 1, 0.57}, {0.38, 0.89, 0.42}, {0.19, 0.71, 0.36}}
local OUTLINE = {0.1, 0.08, 0.13}
local DUST = {0.48, 0.43, 0.39}

-- ---------------------------------------------------------------- particle kinds
local SPARK, STAR, RING, DISC, GLOW, BOLT, CROSS, SHARD, MOTE, DUSTK, BIT, SCREEN, VIGNETTE, GHOST = 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14
local KIND_NAME = {'spark', 'star', 'ring', 'disc', 'glow', 'bolt', 'cross', 'shard', 'mote', 'dust', 'bit', 'screen', 'vignette', 'ghost'}
local NKINDS = #KIND_NAME
VFX.KIND = {SPARK = SPARK, STAR = STAR, RING = RING, DISC = DISC, GLOW = GLOW, BOLT = BOLT, CROSS = CROSS, SHARD = SHARD,
  MOTE = MOTE, DUST = DUSTK, BIT = BIT, SCREEN = SCREEN, VIGNETTE = VIGNETTE, GHOST = GHOST}

local pool = {}
local POOL_MAX = 512
local BOLT_POINTS = 9

-- ---------------------------------------------------------------- the front layer
-- One per arena, in its effects group (drawn over the units): every short
-- particle of every effect, in one list with hard caps.
VFXLayer = Object:extend()
VFXLayer.__class_name = 'VFXLayer'
VFXLayer:implement(GameObject)
function VFXLayer:init(args)
  self:init_game_object(args)
  self.parts = {}
  self.n = 0
  self.count = {}
  for k = 1, NKINDS do self.count[k] = 0 end
end

function VFXLayer:spawn(k, x, y, life)
  if self.dead or not num(x) or not num(y) or not num(life) or life <= 0 then return nil end
  if self.n >= (VFX.max_particles or 300) then return nil end
  local cap = VFX.caps and VFX.caps[KIND_NAME[k]]
  if cap and self.count[k] >= cap then return nil end
  local p = pool[#pool]
  if p then pool[#pool] = nil else p = {} end
  p.k, p.x, p.y, p.vx, p.vy, p.age, p.life = k, x, y, 0, 0, 0, life
  p.size, p.size2, p.w, p.h = 1, 0, 0, 0
  p.r, p.g, p.b, p.a = 1, 1, 1, 1
  p.r2, p.g2, p.b2 = 1, 1, 1
  p.drag, p.grav, p.t = 0, 0, 0
  p.x2, p.y2 = x, y
  p.home = nil
  p.seed = rnd()*100
  self.n = self.n + 1
  self.parts[self.n] = p
  self.count[k] = self.count[k] + 1
  return p
end

function VFXLayer:remove(i)
  local p = self.parts[i]
  if not p then return end
  self.count[p.k] = self.count[p.k] - 1
  p.home = nil
  self.parts[i] = self.parts[self.n]
  self.parts[self.n] = nil
  self.n = self.n - 1
  if #pool < POOL_MAX then pool[#pool + 1] = p end
end

function VFXLayer:clear()
  for i = self.n, 1, -1 do self:remove(i) end
end

function VFXLayer:destroy()
  self:clear()
  self.arena = nil
end

-- a bolt's points: from (x, y) to (x2, y2), midpoint displaced
local function jag(p)
  local pts = p.pts
  if not pts then pts = {}; p.pts = pts end
  local x1, y1, x2, y2 = p.x, p.y, p.x2, p.y2
  local dx, dy = x2 - x1, y2 - y1
  local len = sqrt(dx*dx + dy*dy)
  local nx, ny = 0, 0
  if len > 0 then nx, ny = -dy/len, dx/len end
  local n = BOLT_POINTS - 1
  for i = 0, n do
    local f = i/n
    local off = 0
    if i > 0 and i < n then off = rr(-1, 1)*len*0.22*sin(f*pi) end
    pts[2*i + 1] = x1 + dx*f + nx*off
    pts[2*i + 2] = y1 + dy*f + ny*off
  end
end

function VFXLayer:step(dt)
  for i = self.n, 1, -1 do
    local p = self.parts[i]
    p.age = p.age + dt
    if p.age >= p.life then
      self:remove(i)
    else
      local k = p.k
      if p.drag ~= 0 then
        local d = 1 - min(1, p.drag*dt)
        p.vx, p.vy = p.vx*d, p.vy*d
      end
      p.vy = p.vy + p.grav*dt
      if k == STAR and p.home and p.age > 0.12 then
        local h = p.home
        if h.dead or not num(h.x) or not num(h.y) then
          p.home = nil
        else
          local dx, dy = h.x - p.x, h.y - p.y
          local d = sqrt(dx*dx + dy*dy)
          if d < 3 then
            local m = self:spawn(MOTE, h.x + rr(-4, 4), h.y + rr(-5, 3), rr(0.3, 0.55))
            if m then
              m.vx, m.vy, m.drag = rr(-6, 6), -rr(15, 35), 1.5
              local c = CORE[rnd() < 0.5 and 2 or 3]
              m.r, m.g, m.b = c[1], c[2], c[3]
            end
            p.age = p.life
          else
            local want = 120 + 300*p.age
            local kk = min(1, dt*(3 + 22*p.age))
            p.vx = p.vx + (dx/d*want - p.vx)*kk
            p.vy = p.vy + (dy/d*want - p.vy)*kk
          end
        end
      elseif k == BOLT then
        p.t = p.t - dt
        if p.t <= 0 then p.t = 1/30; jag(p) end
      elseif k == CROSS then
        p.x = p.x + sin(p.age*4.5 + p.seed)*8*dt
      end
      p.x = p.x + p.vx*dt
      p.y = p.y + p.vy*dt
      if p.age >= p.life then self:remove(i) end
    end
  end
end

function VFXLayer:update(dt)
  self:update_game_object(dt)
  local a = self.arena
  if not a or a.dead or not a.effects then
    self:clear()
    self.dead = true
    return
  end
  if not VFX.on then self:clear(); return end
  if not num(dt) or dt < 0 then return end
  local ok, err = pcall(self.step, self, dt)
  if not ok then self:clear(); fail('layer', err) end
end

local function draw_part(self, p)
  local k = p.k
  local t = p.age/p.life
  if k == SPARK then
    local hot = min(1, t*2.2)
    local c = col(1, 1 + (p.r - 1)*hot, 1 + (p.g - 1)*hot, 1 + (p.b - 1)*hot, p.a*(1 - t*t))
    local len = 0.03
    local tx, ty = p.x - p.vx*len, p.y - p.vy*len
    if (tx - p.x)^2 + (ty - p.y)^2 > 1 then
      graphics.line(tx, ty, p.x, p.y, c, p.size)
    else
      graphics.rectangle(p.x, p.y, p.size, p.size, nil, nil, c)
    end
  elseif k == STAR then
    local arm = floor(p.size*min(1, (1 - t)*3) + 0.5)
    local c = col(1, p.r, p.g, p.b, p.a)
    if arm <= 0 then
      graphics.rectangle(p.x, p.y, 1, 1, nil, nil, c)
    else
      graphics.rectangle(p.x, p.y, 2*arm + 1, 1, nil, nil, c)
      graphics.rectangle(p.x, p.y, 1, 2*arm + 1, nil, nil, c)
      graphics.rectangle(p.x, p.y, 1, 1, nil, nil, col(2, 1, 1, 1, p.a))
    end
  elseif k == RING then
    local rad = p.size + (p.size2 - p.size)*out_cubic(t)
    if rad > 0.2 then
      local c
      if t < 0.3 then c = col(1, p.r2, p.g2, p.b2, p.a*min(1, 1.2 - t))
      else c = col(1, p.r, p.g, p.b, p.a*min(1, 1.2 - t)) end
      graphics.circle(p.x, p.y, rad, c, max(1, p.w*(1 - t)))
    end
  elseif k == DISC then
    local rad = p.size*(1 - t)
    if rad > 0.2 then graphics.circle(p.x, p.y, rad, col(1, p.r, p.g, p.b, p.a)) end
  elseif k == GLOW then
    if p.size > 0 then
      graphics.gradient_circle(p.x, p.y, p.size, col(1, p.r, p.g, p.b, p.a*(1 - t)*(1 - t)), col(2, p.r, p.g, p.b, 0))
    end
  elseif k == BOLT then
    local pts = p.pts
    if not pts or #pts < 4 then return end
    local b
    if p.age < 0.12 then b = (floor(p.age*60) % 3 == 0) and 0.6 or 1
    else b = 0.8 + 0.2*sin(61*p.age)*sin(23*p.age) end
    if p.life - p.age < 0.08 then b = b*(p.life - p.age)/0.08 end
    graphics.polyline(col(1, p.r*0.3, p.g*0.25, p.b*0.4 + 0.15, 0.85*b), 3, pts)
    graphics.polyline(col(2, 0.5 + p.r*0.5, 0.5 + p.g*0.5, 0.5 + p.b*0.5, b), 1.6, pts)
    if b > 0.7 then graphics.polyline(col(3, 1, 1, 1, b), 1, pts) end
  elseif k == CROSS then
    local big = p.size >= 2
    local L = big and 3 or 2
    if p.age < 0.05 then L = L - 1 elseif p.age < 0.1 then L = L + 1 end
    local w = big and 3 or 1
    local a = t > 0.6 and (1 - t)/0.4 or 1
    local o = col(1, OUTLINE[1], OUTLINE[2], OUTLINE[3], 0.85*a)
    local x, y = floor(p.x) + 0.5, floor(p.y) + 0.5
    graphics.rectangle(x, y, 2*L + 3, w + 2, nil, nil, o)
    graphics.rectangle(x, y, w + 2, 2*L + 3, nil, nil, o)
    local c = col(2, p.r, p.g, p.b, a)
    graphics.rectangle(x, y, 2*L + 1, w, nil, nil, c)
    graphics.rectangle(x, y, w, 2*L + 1, nil, nil, c)
    if sin(p.age*14 + p.seed) > 0.75 then graphics.rectangle(x, y, 1, 1, nil, nil, col(3, 1, 1, 1, a)) end
  elseif k == SHARD then
    local ang = p.w
    local L = p.size
    local ca, sa = cos(ang), sin(ang)
    local hw = 0.9
    tri[1], tri[2] = p.x + ca*L, p.y + sa*L
    tri[3], tri[4] = p.x - ca*L*0.35 - sa*hw, p.y - sa*L*0.35 + ca*hw
    tri[5], tri[6] = p.x - ca*L*0.35 + sa*hw, p.y - sa*L*0.35 - ca*hw
    local c = t < 0.4 and ICE[1] or (t < 0.7 and ICE[3] or ICE[4])
    graphics.polygon(tri, col(1, c[1], c[2], c[3], p.a*(t > 0.6 and (1 - t)/0.4 or 1)))
  elseif k == MOTE then
    local fl = (1 - t)*(0.6 + 0.4*sin(p.age*30 + p.seed))
    if fl > 0.2 then graphics.rectangle(floor(p.x) + 0.5, floor(p.y) + 0.5, p.size, p.size, nil, nil, col(1, p.r, p.g, p.b, p.a*min(1, fl*1.6))) end
  elseif k == DUSTK then
    local rad = p.size*(0.6 + 0.9*t)
    if rad > 0.2 then graphics.circle(p.x, p.y, rad, col(1, p.r, p.g, p.b, p.a*(1 - t)^1.3)) end
  elseif k == BIT then
    local hot = min(1, t/0.3)
    local fl = 0.65 + 0.35*sin(p.age*40 + p.seed)
    local c = col(1, p.r2 + (p.r - p.r2)*hot, p.g2 + (p.g - p.g2)*hot, p.b2 + (p.b - p.b2)*hot, p.a*(1 - t)*fl)
    local s = max(1, p.size*(1 - 0.5*t))
    graphics.rectangle(p.x, p.y, s, s, nil, nil, c)
  elseif k == SCREEN then
    local a = self.arena
    local ox, oy = (a and a.offset_x) or 0, (a and a.offset_y) or 0
    graphics.rectangle(ox + gw/2, oy + gh/2, gw + 16, gh + 16, nil, nil, col(1, p.r, p.g, p.b, p.a*(1 - t)*(1 - t)))
  elseif k == VIGNETTE then
    local env = 1
    if t < 0.25 then env = t/0.25 elseif t > 0.7 then env = (1 - t)/0.3 end
    local a = self.arena
    local cx, cy = ((a and a.offset_x) or 0) + gw/2, ((a and a.offset_y) or 0) + gh/2
    graphics.rectangle(cx, cy, gw + 16, gh + 16, nil, nil, col(1, p.r, p.g, p.b, 0.12*env*p.a))
    graphics.gradient_circle(cx, cy, sqrt(gw*gw + gh*gh)/2 + 12, col(2, p.r, p.g, p.b, 0), col(3, p.r, p.g, p.b, 0.5*env*p.a))
  elseif k == GHOST then
    local s = 1 - 0.5*t
    if p.w > 0 and p.h > 0 then graphics.rectangle(p.x, p.y, p.w*s, p.h*s, 2, 2, col(1, p.r, p.g, p.b, p.a*(1 - t))) end
  end
end

function VFXLayer:draw_all()
  for i = 1, self.n do draw_part(self, self.parts[i]) end
end

function VFXLayer:draw()
  if not VFX.on or self.n == 0 then return end
  local ok, err = pcall(self.draw_all, self)
  if not ok then self:clear(); fail('layer', err) end
end

-- the arena's front layer, made the first time it is asked for
function VFX.front(arena)
  arena = live_arena(arena)
  if not arena then return nil end
  local l = arena.vfx_front
  if l and not l.dead then return l end
  l = VFXLayer{group = arena.effects, arena = arena}
  arena.vfx_front = l
  return l
end

-- ---------------------------------------------------------------- the floor layer
-- One per arena, in its main group: decals drawn in the ground pass, under
-- the units (splats, emerge scars, the blast's ripple, frost).
local SPLAT, SCAR, RIPPLE, FROST = 1, 2, 3, 4
local RIPPLE_LAG = {6, 16, 30}
local GROUND_NAME = {'splat', 'scar', 'ripple', 'frost'}

VFXGround = Object:extend()
VFXGround.__class_name = 'VFXGround'
VFXGround:implement(GameObject)
function VFXGround:init(args)
  self:init_game_object(args)
  self.x, self.y = 0, 0
  self.items = {}
  self.n = 0
  self.count = {0, 0, 0, 0}
end

function VFXGround:add(k, x, y, life)
  if self.dead or not num(x) or not num(y) or not num(life) or life <= 0 then return nil end
  local cap = VFX.ground_caps and VFX.ground_caps[GROUND_NAME[k]]
  local d
  if (cap and self.count[k] >= cap) or self.n >= (VFX.max_ground or 60) then
    -- full: the oldest of its kind makes way (none of its kind: nothing)
    local best, best_age
    for i = 1, self.n do
      local it = self.items[i]
      if it.k == k and (not best_age or it.age > best_age) then best, best_age = i, it.age end
    end
    if not best then return nil end
    d = self.items[best]
  else
    d = {}
    self.n = self.n + 1
    self.items[self.n] = d
    self.count[k] = self.count[k] + 1
  end
  d.k, d.x, d.y, d.age, d.life = k, x - self.x, y - self.y, 0, life
  d.r, d.g, d.b, d.size, d.size2, d.big = 1, 1, 1, 1, 0, false
  d.cracks = nil
  d.seed = rnd()*TAU
  return d
end

function VFXGround:remove(i)
  local d = self.items[i]
  if not d then return end
  self.count[d.k] = self.count[d.k] - 1
  d.cracks = nil
  self.items[i] = self.items[self.n]
  self.items[self.n] = nil
  self.n = self.n - 1
end

function VFXGround:clear()
  for i = self.n, 1, -1 do self:remove(i) end
end

function VFXGround:destroy()
  self:clear()
  self.arena = nil
end

function VFXGround:update(dt)
  self:update_game_object(dt)
  local a = self.arena
  if not a or a.dead or not a.main then
    self:clear()
    self.dead = true
    return
  end
  if not VFX.on then self:clear(); return end
  if not num(dt) or dt < 0 then return end
  for i = self.n, 1, -1 do
    local d = self.items[i]
    d.age = d.age + dt
    if d.age >= d.life then self:remove(i) end
  end
end

function VFXGround:draw() end

-- emerge cracks: branches of 4 points from near the middle outward
local function draw_cracks(cx, cy, cracks, progress, alpha, r, g, b, big)
  if not cracks or alpha <= 0.01 then return end
  local reveal = clamp(progress, 0, 1)*3
  local dark = col(1, 0.06, 0.05, 0.06, 0.55*alpha)
  local lr, lg, lb = 0.55 + r*0.45, 0.55 + g*0.45, 0.55 + b*0.45
  local dw = big and 2 or 1.5
  for i = 1, cracks.n or 0 do
    local br = cracks[i]
    for s = 1, 3 do
      if reveal <= s - 1 then break end
      local f = min(1, reveal - (s - 1))
      local x1, y1 = cx + br[2*s - 1], cy + br[2*s]
      local x2, y2 = cx + br[2*s + 1], cy + br[2*s + 2]
      x2, y2 = x1 + (x2 - x1)*f, y1 + (y2 - y1)*f
      graphics.line(x1, y1, x2, y2, dark, dw)
      graphics.line(x1, y1, x2, y2, col(2, lr, lg, lb, (0.3 + 0.5*progress)*alpha*(1 - 0.25*(s - 1))), 1)
    end
  end
end

function VFXGround:draw_all()
  local ox, oy = self.x, self.y
  for i = 1, self.n do
    local d = self.items[i]
    local t = d.age/d.life
    local x, y = d.x + ox, d.y + oy
    if d.k == SPLAT then
      local grow = min(1, d.age/0.08)
      local a = t > 0.65 and (1 - t)/0.35 or 1
      local c = col(1, d.r*0.28, d.g*0.24, d.b*0.26, 0.5*a)
      for j = 1, d.nb or 0 do
        local rad = d.br[j]*grow
        if rad > 0.2 then graphics.circle(x + d.bx[j]*grow, y + d.by[j]*grow, rad, c) end
      end
    elseif d.k == SCAR then
      draw_cracks(x, y, d.cracks, 1, 1 - t, d.r, d.g, d.b, d.big)
    elseif d.k == RIPPLE then
      local p = min(1, d.age/max(0.05, d.size2))
      local rad = d.size*(1 - (1 - p)*(1 - p))
      local fade = 1 - t
      if rad + 3 > 0 then graphics.circle(x, y, rad + 3, col(1, 0, 0, 0, 0.12*fade), 2) end
      for j = 1, 3 do
        local rj = rad - RIPPLE_LAG[j]
        if rj > 1 then graphics.circle(x, y, rj, col(2, 0.78, 0.65, 1, (0.24 - 0.07*j)*fade), j == 1 and 2 or 1) end
      end
    elseif d.k == FROST then
      local u = min(1, d.age/0.5)
      local rad = d.size*out_cubic(u)
      local fade = d.age > 1.2 and max(0, 1 - (d.age - 1.2)/max(0.1, d.life - 1.2)) or 1
      if rad > 1 then
        graphics.circle(x, y, rad, col(1, ICE[3][1], ICE[3][2], ICE[3][3], 0.13*fade))
        graphics.circle(x, y, rad, col(2, ICE[2][1], ICE[2][2], ICE[2][3], 0.4*fade), 1)
        local tuft = col(3, 1, 1, 1, 0.45*fade)
        for j = 0, 11 do
          local ang = d.seed + j/12*TAU
          local ca, sa = cos(ang), sin(ang)
          local l = 1 + (j % 3)
          graphics.line(x + ca*(rad - l), y + sa*(rad - l), x + ca*(rad + 1), y + sa*(rad + 1), tuft, 1)
        end
      end
    end
  end
end

function VFXGround:draw_ground()
  if not VFX.on or self.n == 0 then return end
  local ok, err = pcall(self.draw_all, self)
  if not ok then self:clear(); fail('ground', err) end
end

function VFX.ground(arena)
  arena = live_arena(arena)
  if not arena then return nil end
  local l = arena.vfx_ground
  if l and not l.dead then return l end
  l = VFXGround{group = arena.main, arena = arena}
  arena.vfx_ground = l
  return l
end

-- ---------------------------------------------------------------- 1. cores
-- the 'pickup' recipe: a trail while flying, then a pop where it lands
-- (white disc, ring, sparks that burst out and curve back into the troop)
local TRAIL = 5
VFX.core_trail_push = guard('cores', function(core)
  if not core or not num(core.x) or not num(core.y) then return end
  local tx, ty = core.vtx, core.vty
  if not tx then
    tx, ty = {}, {}
    core.vtx, core.vty, core.vti, core.vtn = tx, ty, 0, 0
  end
  local i = core.vti % TRAIL + 1
  tx[i], ty[i] = core.x, core.y
  core.vti = i
  core.vtn = min(TRAIL, (core.vtn or 0) + 1)
  return true
end)

VFX.draw_core_trail = guard('cores', function(core)
  local n = core and core.vtn
  if not n or n < 2 or core.mode ~= 'fly' then return end
  local tx, ty, head = core.vtx, core.vty, core.vti
  local px, py = core.x, core.y - (core.z or 0)
  for j = 0, n - 1 do
    local i = (head - 1 - j) % TRAIL + 1
    local x, y = tx[i], ty[i]
    if num(x) and num(y) then
      local c = j < 2 and CORE[3] or CORE[4]
      graphics.line(px, py, x, y, col(1, c[1], c[2], c[3], 0.75*(1 - j/n)), j < 2 and 2 or 1)
      px, py = x, y
    end
  end
  return true
end)

-- share: the wave's cores against its quota, after this one
VFX.core_pop = guard('cores', function(arena, x, y, troop, share)
  if not num(x) or not num(y) then return nil end
  local l = VFX.front(arena)
  if not l then return end
  share = num(share) and clamp(share, 0, 1) or 0
  local big = share >= 0.8
  if not VFX.core_flash and not VFX.core_sparks then return end
  if VFX.core_flash then
    local d = l:spawn(DISC, x, y, 0.08)
    if d then d.size = 4 end
    local g = l:spawn(GLOW, x, y, 0.3)
    if g then g.size = big and 16 or 11; g.r, g.g, g.b, g.a = CORE[3][1], CORE[3][2], CORE[3][3], 0.55 end
  end
  if not VFX.core_sparks then return true end
  local ring = l:spawn(RING, x, y, 0.35)
  if ring then
    ring.size, ring.size2, ring.w = 1, big and 11 or 7, 2
    ring.r, ring.g, ring.b = CORE[3][1], CORE[3][2], CORE[3][3]
    ring.r2, ring.g2, ring.b2 = 1, 1, 1
  end
  local n = big and 8 or 6
  for i = 1, n do
    local s = l:spawn(STAR, x, y, rr(0.5, 0.7))
    if not s then break end
    local ang = i/n*TAU + rr(-0.2, 0.2)
    local sp = rr(50, 100)
    s.vx, s.vy = cos(ang)*sp, sin(ang)*sp - 20
    s.drag, s.grav = 3, 30
    s.size = rnd() < 0.4 and 2 or 1
    local c = CORE[floor(rr(1, 3.999))]
    s.r, s.g, s.b = c[1], c[2], c[3]
    if troop and not troop.dead then s.home = troop end
  end
  return true
end)

-- the core bar: a pulse when a core lands, stronger near the quota
VFX.bar_update = guard('cores', function(bar, dt)
  if not bar then return end
  local c = bar.collected or 0
  local last = bar.vfx_last or c
  if c > last then
    local share = (bar.hud and num(bar.hud.share) and bar.hud.share) or 0
    bar.vfx_pulse = 1
    bar.vfx_strength = 0.45 + 0.55*share + (share >= 0.8 and 0.35 or 0)
    local seg = bar.segments and bar.segments[1]
    if seg and seg.spring and seg.spring.pull then seg.spring:pull(0.015 + 0.02*share, 200, 10) end
  end
  bar.vfx_last = c
  bar.vfx_pulse = max(0, (bar.vfx_pulse or 0) - (num(dt) and dt or 0)*3.5)
  return true
end)

-- drawn by the bar's segment, inside its push: pct filled, the fill's width
-- and middle
VFX.draw_bar_pulse = guard('cores', function(seg, pct, width, cx)
  local bar = seg and seg.parent
  local p = bar and bar.vfx_pulse
  if not p or p <= 0 or not num(width) or not num(cx) then return end
  local s = min(1.4, bar.vfx_strength or 0.5)
  local h = (seg.shape and seg.shape.h) or seg.h or 4
  local w = (seg.shape and seg.shape.w) or seg.w or 0
  local a = (seg.segment_color and seg.segment_color.a) or 1
  if width > 0 then
    graphics.rectangle(cx, seg.y, width, h, 4, 4, col(1, 1, 1, 1, 0.35*p*s*a))
    graphics.rectangle(cx + width/2 - 1, seg.y, 2, h, nil, nil, col(2, 1, 1, 1, min(1, 0.9*p*s)*a))
  end
  graphics.rectangle(seg.x, seg.y, w + 4, h + 4, 5, 5, col(3, CORE[2][1], CORE[2][2], CORE[2][3], min(1, 0.55*p*s)*a), 1)
  return true
end)

-- ---------------------------------------------------------------- 2. deaths
-- the 'impact' recipe in the enemy's colour: a white-hot flash, a ring and
-- hot sparks cooling to its colour; a splat left on the floor
local function body_size(e)
  local sh = e.shape
  local w, h
  if sh then
    if num(sh.w) and num(sh.h) then w, h = sh.w, sh.h
    elseif num(sh.rs) then w, h = sh.rs*2, sh.rs*2 end
  end
  return w or 10, h or 10
end

local function burst(l, x, y, S, r, g, b)
  local d = l:spawn(DISC, x, y, 0.06)
  if d then d.size = 2.4*S end
  local ring = l:spawn(RING, x, y, 0.2)
  if ring then
    ring.size, ring.size2, ring.w = 3*S, 8*S, 2*S
    ring.r, ring.g, ring.b = r, g, b
    ring.r2, ring.g2, ring.b2 = 1, 0.95, 0.75
  end
  local n = floor(3 + 3*S + 0.5)
  for _ = 1, n do
    local s = l:spawn(SPARK, x, y, rr(0.12, 0.3))
    if not s then break end
    local ang = rr(0, TAU)
    local sp = rr(60, 160)*(0.6 + 0.4*min(S, 2))
    s.vx, s.vy = cos(ang)*sp, sin(ang)*sp
    s.drag = 4
    s.r, s.g, s.b = r, g, b
  end
end

local function dissolve(l, e, x, y, bx, by, r, g, b)
  local w, h = body_size(e)
  local ux, uy = x - bx, y - by
  local d = sqrt(ux*ux + uy*uy)
  if d > 0.01 then ux, uy = ux/d, uy/d else local a = rr(0, TAU); ux, uy = cos(a), sin(a) end
  local gh_ = l:spawn(GHOST, x, y, 0.16)
  if gh_ then
    gh_.w, gh_.h = w, h
    gh_.r, gh_.g, gh_.b, gh_.a = 0.6 + r*0.4, 0.6 + g*0.4, 0.6 + b*0.4, 0.6
    gh_.vx, gh_.vy = ux*20, uy*20
  end
  local n = clamp(floor(w*h/10), 4, 14)
  for _ = 1, n do
    local s = l:spawn(BIT, x + rr(-w/2, w/2), y + rr(-h/2, h/2), rr(0.3, 0.6))
    if not s then break end
    local sp = rr(35, 85)
    local side = rr(-20, 20)
    s.vx, s.vy = ux*sp - uy*side, uy*sp + ux*side
    s.drag = 1.8
    s.size = rnd() < 0.35 and 2 or 1
    s.r, s.g, s.b = r, g, b
    s.r2, s.g2, s.b2 = 1, 0.96, 0.88
  end
end

local function splat(e, x, y, S, r, g, b)
  local gl = VFX.ground()
  if not gl then return end
  local d = gl:add(SPLAT, x, y, VFX.splat_seconds or 4)
  if not d then return end
  d.r, d.g, d.b = r, g, b
  d.bx, d.by, d.br = d.bx or {}, d.by or {}, d.br or {}
  local nb = floor(rr(3, 5.99))
  d.nb = nb
  for j = 1, nb do
    local a, dist = rr(0, TAU), (j == 1) and 0 or rr(1, 3.5)*S
    d.bx[j], d.by[j] = cos(a)*dist, sin(a)*dist
    d.br[j] = (j == 1) and rr(2, 3)*S or rr(0.8, 1.8)*S
  end
end

-- Enemy:die: a burst and a splat; one killed by the wave-end blast
-- (vfx_blast_x/y set by WaveBlast:sweep) dissolves away from the blast
VFX.enemy_died = guard(nil, function(e)
  if type(e) ~= 'table' or not num(e.x) or not num(e.y) then return end
  local l = VFX.front()
  if not l then return end
  local r, g, b = rgb(e.color)
  local x, y = e.x, e.y
  if e.vfx_blast_x then
    if VFX.dissolve then dissolve(l, e, x, y, e.vfx_blast_x, e.vfx_blast_y or y, r, g, b) end
    -- one the blast killed leaves its splat too
    if VFX.splats then splat(e, x, y, clamp(body_size(e)/10, 0.8, 3), r, g, b) end
    return true
  end
  local w = body_size(e)
  local S = clamp(w/10, 0.8, 3)
  if VFX.deaths then burst(l, x, y, S, r, g, b) end
  if VFX.splats then splat(e, x, y, S, r, g, b) end
  return true
end, 'deaths')

-- ---------------------------------------------------------------- 3. arrivals
local function make_cracks(rs, big)
  rs = num(rs) and max(4, rs) or 14
  local n = big and 9 or 6
  local len = rs*(big and 1.9 or 1.25)
  local cr = {n = n}
  for i = 1, n do
    local ang = i/n*TAU + rr(-0.3, 0.3)
    local b = {}
    local d = rs*0.12
    b[1], b[2] = cos(ang)*d, sin(ang)*d
    local fr = {0.4, 0.7, 1}
    for s = 1, 3 do
      ang = ang + rr(-0.35, 0.35)
      d = len*(fr[s] + rr(-0.08, 0.08))*(big and 1 or rr(0.75, 1))
      b[2*s + 1], b[2*s + 2] = cos(ang)*d, sin(ang)*d
    end
    cr[i] = b
  end
  return cr
end
VFX.make_cracks = make_cracks

VFX.emerge_init = guard('arrivals', function(m)
  if not m then return end
  local big = m.no_body and VFX.miniboss_arrival
  m.vfx_cracks = make_cracks(m.rs, big)
  if big then
    local l = VFX.front(m.arena)
    local v = l and l:spawn(VIGNETTE, m.x or 0, m.y or 0, (EMERGE_TELEGRAPH or 1) + (EMERGE_RISE or 0.35) + 0.5)
    if v then v.r, v.g, v.b = 0.03, 0.01, 0.02 end
  end
  return true
end)

VFX.draw_emerge_cracks = guard('arrivals', function(m, progress)
  if not m or m.vfx_broken or not m.vfx_cracks then return end
  local r, g, b = rgb(m.color)
  draw_cracks(m.x, m.y, m.vfx_cracks, (progress or 0)^0.8, 1, r, g, b, m.no_body)
  return true
end)

-- the ground breaks: the cracks stay as a fading scar, grit and dust burst
-- out round the spot, sized by the telegraph's radius
VFX.emerge_break = guard('arrivals', function(m)
  if not m then return end
  m.vfx_broken = true
  local arena = m.arena
  local x, y, rs = m.x, m.y, num(m.rs) and m.rs or 14
  local big = m.no_body and VFX.miniboss_arrival
  local r, g, b = rgb(m.color)
  local gl = VFX.ground(arena)
  if gl and m.vfx_cracks then
    local d = gl:add(SCAR, x, y, (VFX.scar_seconds or 1.8)*(big and 1.6 or 1))
    if d then d.cracks, d.r, d.g, d.b, d.big = m.vfx_cracks, r, g, b, big end
  end
  local l = VFX.front(arena)
  if not l then return end
  local ring = l:spawn(RING, x, y, big and 0.5 or 0.35)
  if ring then
    ring.size, ring.size2, ring.w = rs*0.5, rs*(big and 2 or 1.4), big and 3 or 2
    ring.r, ring.g, ring.b = DUST[1], DUST[2], DUST[3]
    ring.r2, ring.g2, ring.b2 = 0.5 + r*0.5, 0.5 + g*0.5, 0.5 + b*0.5
  end
  local puffs = clamp(floor(rs/2), 5, big and 14 or 10)
  for i = 1, puffs do
    local ang = i/puffs*TAU + rr(-0.3, 0.3)
    local p = l:spawn(DUSTK, x + cos(ang)*rs*0.6, y + sin(ang)*rs*0.6, rr(0.4, 0.75))
    if not p then break end
    local sp = rr(18, 40)*(big and 1.6 or 1)
    p.vx, p.vy, p.drag = cos(ang)*sp, sin(ang)*sp, 4
    p.size = rr(1.5, 3)*(big and 1.5 or 1)
    p.r, p.g, p.b, p.a = DUST[1], DUST[2], DUST[3], 0.5
  end
  for _ = 1, big and 10 or 6 do
    local p = l:spawn(BIT, x + rr(-3, 3), y + rr(-3, 3), rr(0.3, 0.5))
    if not p then break end
    local ang, sp = rr(0, TAU), rr(40, 90)*(big and 1.4 or 1)
    p.vx, p.vy, p.drag = cos(ang)*sp, sin(ang)*sp, 2.5
    p.size = rnd() < 0.3 and 2 or 1
    p.r, p.g, p.b = DUST[1]*0.8, DUST[2]*0.8, DUST[3]*0.8
    p.r2, p.g2, p.b2 = 0.5 + r*0.5, 0.5 + g*0.5, 0.5 + b*0.5
  end
  if big then
    local f = l:spawn(SCREEN, x, y, 0.18)
    if f then f.r, f.g, f.b, f.a = 1, 0.35, 0.3, 0.18 end
    if VFX.shake and camera and camera.shake then pcall(camera.shake, camera, VFX.miniboss_shake or 3, 0.35) end
  end
  return true
end)

-- the rise for a type with no draw_body of its own: a dark silhouette in its
-- colour coming up out of the crack, lit along its edge. Drawn inside the
-- marker's push (rotated and scaled); color carries the rise as its alpha.
VFX.emerge_body = guard('arrivals', function(m, color)
  if not m then return end
  local rise = (m.rise and m:rise()) or 1
  local w, h = m.body_w or 14, m.body_h or 14
  local r, g, b = rgb(color)
  local a = (color and num(color.a) and color.a) or 1
  local hh = max(1, h*(0.25 + 0.75*rise))
  local cy = m.y + (h - hh)/2
  local k = 0.25 + 0.75*rise
  graphics.rectangle(m.x, cy, w, hh, 3, 3, col(1, r*k, g*k, b*k, a))
  graphics.rectangle(m.x, cy, w, hh, 3, 3, col(2, 0.6 + r*0.4, 0.6 + g*0.4, 0.6 + b*0.4, 0.8*(1 - rise*0.7)*a), 1)
  return true
end)

-- ---------------------------------------------------------------- 4. the wave-end blast
VFX.blast_started = guard('blast', function(blast)
  if not blast or not num(blast.x) or not num(blast.y) then return end
  local gl = VFX.ground(blast.arena)
  if gl then
    local d = gl:add(RIPPLE, blast.x, blast.y, (blast.duration or 0.6) + 0.4)
    if d then d.size, d.size2 = blast.reach or 300, blast.duration or 0.6 end
  end
  local l = VFX.front(blast.arena)
  local f = l and l:spawn(SCREEN, blast.x, blast.y, 0.12)
  if f then f.r, f.g, f.b, f.a = 1, 1, 1, 0.3 end
  return true
end)

-- an inner ring trailing the blast's own
VFX.draw_blast_extra = guard('blast', function(blast, p)
  if not blast or not num(blast.r) or blast.r < 4 then return end
  p = num(p) and p or 0
  graphics.circle(blast.x, blast.y, blast.r*0.9, col(1, 0.86, 0.75, 1, 0.35*(1 - p)), 2)
  return true
end)

-- ---------------------------------------------------------------- 5. readability
-- a sprayer shot: dark outline and a short trail; returns true when drawn
VFX.draw_spray_shot = guard('sprayer_shots', function(p)
  local sh = p and p.shape
  if not sh or not num(p.x) or not num(p.y) then return false end
  local w = num(sh.w) and sh.w or (p.width or 6)
  local h = num(sh.h) and sh.h or (p.height or 3)
  local ang = num(p.r) and p.r or 0
  local ca, sa = cos(ang), sin(ang)
  local r, g, b = rgb(p.color)
  local sx, sy = num(p.start_x) and p.start_x or p.x, num(p.start_y) and p.start_y or p.y
  local L = min(sqrt((p.x - sx)^2 + (p.y - sy)^2), VFX.spray_trail or 9)
  if L > 1 then
    local bx, by = p.x - ca*w/2, p.y - sa*w/2
    graphics.line(bx - ca*L, by - sa*L, bx, by, col(1, r, g, b, 0.3), max(1, h*0.7))
  end
  rot_rect(p.x, p.y, w/2 + 1, h/2 + 1, ang, col(2, OUTLINE[1], OUTLINE[2], OUTLINE[3], 0.9))
  rot_rect(p.x, p.y, w/2, h/2, ang, col(3, r, g, b, 1))
  return true
end)

-- an arcspread band's leading arc: a soft band and a bright line just
-- outside it (drawn inside the arc's push)
VFX.draw_arc_edge = guard('arc_edges', function(arc)
  if not arc or not num(arc.radius) or arc.radius <= 1 or not num(arc.x) or not num(arc.angle) or not num(arc.width) then return end
  local r, g, b = rgb(arc.color)
  local a1, a2 = arc.angle, arc.angle + arc.width
  graphics.arc('open', arc.x, arc.y, arc.radius + 0.5, a1, a2, col(1, r, g, b, 0.3), 4)
  graphics.arc('open', arc.x, arc.y, arc.radius + 1, a1, a2, col(2, 0.55 + r*0.45, 0.55 + g*0.45, 0.55 + b*0.45, 0.95), 1)
  return true
end)

-- Focus's marks: a thin ring round the enemy, its arc the marks against the
-- most a troop can lay, blinking as they run out; returns true when drawn
VFX.draw_focus_ring = guard('focus_ring', function(e, stacks, size)
  if not e or not num(e.x) or not num(e.y) or not num(stacks) or stacks <= 0 then return false end
  local F = PRESTIGE_FOCUS or {}
  local base = F.stacks or 4
  local cap = stacks > base and (base + (F.deep_stacks or 4)) or base
  local share = clamp(stacks/max(1, cap), 0, 1)
  local rad = max(5, (num(size) and size or 8)*0.5 + 3)
  local alpha = 0.55 + 0.45*share
  local now = Helper and Helper.Time and Helper.Time.time
  if num(now) and num(e.focus_until) then
    local left = e.focus_until - now
    if left < 0.6 then alpha = alpha*(0.55 + 0.45*sin(left*40)) end
  end
  graphics.circle(e.x, e.y, rad, col(1, 0.94, 0.44, 0.13, 0.22), 1)
  local a1 = -pi/2
  local width = share >= 1 and 1.5 or 1
  graphics.arc('open', e.x, e.y, rad, a1, a1 + TAU*share, col(2, 1, 0.62, 0.25, alpha), width)
  return true
end)

-- ---------------------------------------------------------------- 6. tree effects
-- Frost Nova (the 'ice' recipe's nova): a white flash, an air ring and a
-- ring racing along the floor, shards and flakes, frost left behind
VFX.frost_nova_cast = guard('frost_nova', function(x, y, radius)
  if not num(x) or not num(y) then return end
  radius = num(radius) and clamp(radius, 8, 200) or 48
  local gl = VFX.ground()
  if gl then
    local d = gl:add(FROST, x, y, 2)
    if d then d.size = radius end
  end
  local l = VFX.front()
  if not l then return end
  local d = l:spawn(DISC, x, y, 0.1)
  if d then d.size = 6 end
  local air = l:spawn(RING, x, y, 0.4)
  if air then
    air.size, air.size2, air.w = 4, radius*0.75, 3
    air.r, air.g, air.b = ICE[3][1], ICE[3][2], ICE[3][3]
  end
  local race = l:spawn(RING, x, y, 0.55)
  if race then
    race.size, race.size2, race.w = 6, radius, 2
    race.r, race.g, race.b = ICE[2][1], ICE[2][2], ICE[2][3]
    race.r2, race.g2, race.b2 = 1, 1, 1
  end
  for i = 1, 14 do
    local s = l:spawn(SHARD, x, y, rr(0.35, 0.55))
    if not s then break end
    local ang = i/14*TAU + rr(-0.15, 0.15)
    local sp = radius*rr(1.6, 2.6)
    s.vx, s.vy, s.drag = cos(ang)*sp, sin(ang)*sp, 3
    s.w = ang
    s.size = rr(3, 5)
  end
  for _ = 1, 8 do
    local ang, dist = rr(0, TAU), rr(0, radius*0.8)
    local m = l:spawn(MOTE, x + cos(ang)*dist, y + sin(ang)*dist, rr(0.8, 1.2))
    if not m then break end
    m.vx, m.vy = rr(-4, 4), rr(4, 10)
    m.r, m.g, m.b = 1, 1, 1
  end
  return true
end)

-- Storm's chain (the 'lightning' recipe's arc): a jagged bolt struck anew
-- 30 times a second, outlined, white core while bright, a splash where it
-- lands. Returns true when drawn (the old straight line is then skipped).
VFX.chain_bolt = guard('storm', function(from, to, color)
  if not from or not to or not num(from.x) or not num(from.y) or not num(to.x) or not num(to.y) then return false end
  local l = VFX.front()
  if not l then return false end
  local p = l:spawn(BOLT, from.x, from.y, 0.24)
  if not p then return false end
  p.x2, p.y2 = to.x, to.y
  p.r, p.g, p.b = rgb(color)
  jag(p)
  p.t = 1/30
  for _ = 1, 3 do
    local s = l:spawn(SPARK, to.x, to.y, rr(0.1, 0.22))
    if not s then break end
    local ang, sp = rr(0, TAU), rr(50, 120)
    s.vx, s.vy, s.drag = cos(ang)*sp, sin(ang)*sp, 4
    s.r, s.g, s.b = p.r, p.g, p.b
  end
  local ring = l:spawn(RING, to.x, to.y, 0.18)
  if ring then
    ring.size, ring.size2, ring.w = 2, 7, 1.5
    ring.r, ring.g, ring.b = p.r, p.g, p.b
  end
  return true
end)

-- Mend (the 'heal' recipe): outlined crosses pop in and rise round the
-- healed troop, sparkles, a soft ring at its feet
VFX.heal_burst = guard('mend', function(target)
  if not target or target.dead or not num(target.x) or not num(target.y) then return end
  local l = VFX.front()
  if not l then return end
  local x, y = target.x, target.y
  for i = 1, 5 do
    local c = l:spawn(CROSS, x + rr(-9, 9), y + rr(-8, 2), rr(0.8, 1.1) + i*0.04)
    if not c then break end
    c.vy = -rr(22, 40)
    c.size = rnd() < 0.4 and 2 or 1
    c.r, c.g, c.b = HEAL[4][1], HEAL[4][2], HEAL[4][3]
  end
  for _ = 1, 4 do
    local m = l:spawn(MOTE, x + rr(-10, 10), y + rr(-12, 2), rr(0.5, 0.9))
    if not m then break end
    m.vx, m.vy, m.drag = rr(-6, 6), -rr(15, 35), 1.6
    local c = HEAL[rnd() < 0.5 and 2 or 3]
    m.r, m.g, m.b = c[1], c[2], c[3]
  end
  local ring = l:spawn(RING, x, y + 3, 0.45)
  if ring then
    ring.size, ring.size2, ring.w = 2, 11, 1.5
    ring.r, ring.g, ring.b = HEAL[3][1], HEAL[3][2], HEAL[3][3]
  end
  return true
end)

-- ---------------------------------------------------------------- 7. the arena floor
-- Flagstones over the level background, a different pattern for each band
-- of five levels, seeded by the level so it is stable; a darker strip at
-- the screen's edges; a few slow motes. Low contrast. Drawn once to a
-- canvas per level when it can be, else as primitives each frame.
local BANDS = {
  {tw = 40, th = 30, bond = false, wash = {0.55, 0.5, 0.42, 0.05}, seam = 0.13, cracks = 4, mote = {0.85, 0.8, 0.7}},
  {tw = 48, th = 24, bond = true, wash = {0.35, 0.5, 0.35, 0.06}, seam = 0.13, cracks = 3, mote = {0.7, 0.85, 0.65}},
  {tw = 32, th = 32, bond = false, checker = true, wash = {0.35, 0.42, 0.6, 0.06}, seam = 0.12, cracks = 4, mote = {0.7, 0.8, 1}},
  {tw = 56, th = 36, bond = true, wash = {0.55, 0.28, 0.2, 0.07}, seam = 0.15, cracks = 7, glow = true, mote = {1, 0.55, 0.2}, rise = true},
}
VFX.FLOOR_BANDS = BANDS

local function band_of(level)
  level = num(level) and level or 1
  return BANDS[clamp(floor((level - 1)/5) + 1, 1, #BANDS)]
end

local function boss_level(level)
  if Is_Boss_Level then
    local ok, res = pcall(Is_Boss_Level, level)
    return ok and res and true or false
  end
  return false
end

-- the floor of a level at (ox, oy): about 200-350 primitives
function VFX.render_floor(level, ox, oy)
  ox, oy = ox or 0, oy or 0
  local B = band_of(level)
  local boss = boss_level(level)
  local k = VFX.floor_contrast or 1
  local s0 = seed
  seed = (floor(num(level) and level or 1)*7919 + 104729) % 2147483647
  if seed == 0 then seed = 1 end
  local wr, wg, wb, wa = B.wash[1], B.wash[2], B.wash[3], B.wash[4]
  if boss then wr, wg, wb, wa = wr*0.6 + 0.4*0.6, wg*0.6, wb*0.6, wa + 0.03 end
  graphics.rectangle(ox + gw/2, oy + gh/2, gw, gh, nil, nil, col(1, wr, wg, wb, wa*k))
  local seam = col(2, 0, 0, 0, B.seam*k*(boss and 1.2 or 1))
  local lit = col(3, 1, 1, 1, 0.035*k)
  local row = 0
  local y = 0
  while y < gh do
    local th = B.th
    local shift = B.bond and (row % 2)*B.tw/2 or 0
    local x = -shift
    local col_i = 0
    while x < gw do
      local x1, x2 = max(0, x), min(gw, x + B.tw)
      if x2 - x1 > 1 then
        local shade = rnd()
        if B.checker and (row + col_i) % 2 == 0 then shade = shade*0.5 end
        local c
        if shade < 0.45 then c = col(4, 0, 0, 0, (0.03 + 0.05*rnd())*k)
        elseif shade > 0.8 then c = col(4, 1, 1, 1, (0.015 + 0.025*rnd())*k) end
        if c then graphics.rectangle(ox + (x1 + x2)/2, oy + y + th/2, x2 - x1 - 2, th - 2, nil, nil, c) end
        if x > 0 then graphics.line(ox + x, oy + y, ox + x, oy + y + th, seam, 1) end
      end
      x = x + B.tw
      col_i = col_i + 1
    end
    if y > 0 then
      graphics.line(ox, oy + y, ox + gw, oy + y, seam, 1)
      graphics.line(ox, oy + y + 1, ox + gw, oy + y + 1, lit, 1)
    end
    y = y + th
    row = row + 1
  end
  -- a few cracked stones
  local crack = col(5, 0, 0, 0, 0.2*k)
  local glow = col(6, 1, 0.45, 0.15, 0.08*k)
  for _ = 1, B.cracks + (boss and 3 or 0) do
    local x, y2 = rr(20, gw - 20), rr(20, gh - 20)
    local ang = rr(0, TAU)
    for _ = 1, 4 do
      local l = rr(4, 9)
      ang = ang + rr(-0.7, 0.7)
      local nx, ny = x + cos(ang)*l, y2 + sin(ang)*l
      if B.glow then graphics.line(ox + x, oy + y2 + 1, ox + nx, oy + ny + 1, glow, 1) end
      graphics.line(ox + x, oy + y2, ox + nx, oy + ny, crack, 1)
      x, y2 = nx, ny
    end
  end
  -- the darker strip at the edges the swarmers come in from
  local e1 = col(7, 0, 0, 0, 0.16*k)
  local e2 = col(8, 0, 0, 0, 0.14*k)
  graphics.rectangle(ox + gw/2, oy + 5, gw, 10, nil, nil, e1)
  graphics.rectangle(ox + gw/2, oy + gh - 5, gw, 10, nil, nil, e1)
  graphics.rectangle(ox + 5, oy + gh/2, 10, gh - 20, nil, nil, e1)
  graphics.rectangle(ox + gw - 5, oy + gh/2, 10, gh - 20, nil, nil, e1)
  graphics.rectangle(ox + gw/2, oy + 2, gw, 4, nil, nil, e2)
  graphics.rectangle(ox + gw/2, oy + gh - 2, gw, 4, nil, nil, e2)
  graphics.rectangle(ox + 2, oy + gh/2, 4, gh - 8, nil, nil, e2)
  graphics.rectangle(ox + gw - 2, oy + gh/2, 4, gh - 8, nil, nil, e2)
  local edge = col(9, 1, 1, 1, 0.05*k)
  graphics.rectangle(ox + gw/2, oy + gh/2, gw - 21, gh - 21, nil, nil, edge, 1)
  seed = s0
end

-- slow motes, drawn each frame: positions come from the clock, nothing kept
function VFX.render_motes(level, ox, oy, now)
  local B = band_of(level)
  local n = VFX.floor_motes_count or 12
  now = num(now) and now or 0
  for i = 1, n do
    local h1 = ((i*7919) % 997)/997
    local h2 = ((i*104729) % 991)/991
    local h3 = ((i*1299709) % 983)/983
    local vx = (h3 - 0.5)*8
    local vy = B.rise and -(3 + 5*h1) or (h2 - 0.5)*5
    local x = (h1*gw + now*vx) % gw
    local y = (h2*gh + now*vy) % gh
    local a = (0.1 + 0.08*sin(now*0.7 + i))*(VFX.floor_contrast or 1)
    graphics.rectangle(ox + floor(x) + 0.5, oy + floor(y) + 0.5, 1, 1, nil, nil, col(10, B.mote[1], B.mote[2], B.mote[3], a))
  end
end

local floor_slots = {{}, {}}
VFX.floor_slots = floor_slots

local function floor_arenas()
  local run = main and main.current
  if not run or not (WorldManager and run.is and run:is(WorldManager)) then return nil end
  return run.current_arena, run.next_arena
end

local function slot_for(level, other)
  for _, s in ipairs(floor_slots) do if s.canvas and s.level == level then return s, false end end
  for _, s in ipairs(floor_slots) do if s.level ~= other then return s, true end end
  return nil
end

-- before the background canvas is drawn (shared_draw): renders a floor to a
-- canvas for each arena on screen whose level has none yet
local prepare = guard('floor', function()
  if VFX.floor_canvas_failed or not (Canvas and love and love.graphics and love.graphics.newCanvas) then return end
  local a1, a2 = floor_arenas()
  for i = 1, 2 do
    local a = (i == 1) and a1 or a2
    if a and not a.dead then
      local other = (a == a1) and (a2 and a2.level) or (a1 and a1.level)
      local s, fresh = slot_for(a.level, other)
      if s and fresh then
        if not s.canvas then
          local ok, c = pcall(Canvas, gw, gh)
          if not ok or not c then VFX.floor_canvas_failed = true; return end
          s.canvas = c
        end
        s.level = a.level
        local ok, err = pcall(s.canvas.draw_to, s.canvas, function() VFX.render_floor(a.level, 0, 0) end)
        if not ok then
          VFX.floor_canvas_failed = true
          s.level = nil
          print('[vfx] floor canvas failed, drawing it directly: ' .. tostring(err))
          if love.graphics.setCanvas then pcall(love.graphics.setCanvas) end
          return
        end
      end
    end
  end
  return true
end)
VFX.prepare_floor = prepare

-- inside the background canvas (camera attached): each arena's floor at
-- its offset, then the motes
VFX.draw_floor = guard('floor', function()
  local a1, a2 = floor_arenas()
  for i = 1, 2 do
    local a = (i == 1) and a1 or a2
    if a and not a.dead then
      local ox, oy = a.offset_x or 0, a.offset_y or 0
      local drawn = false
      if not VFX.floor_canvas_failed then
        for _, s in ipairs(floor_slots) do
          if s.canvas and s.level == a.level then
            s.canvas:draw(ox, oy, 0, 1, 1)
            drawn = true
            break
          end
        end
      end
      if not drawn then VFX.render_floor(a.level, ox, oy) end
      if VFX.floor_motes then VFX.render_motes(a.level, ox, oy, time) end
    end
  end
  return true
end)

-- ---------------------------------------------------------------- full-resolution drawing
-- Full_Res(obj, method, switch), called at the top of a draw method: with
-- the switch on, it queues obj[method] for the window-resolution world
-- layer (shared.lua full_res_character_canvas, composited over the game
-- canvas and under the low-res effects, the HUD and the menus) and returns
-- true; the caller returns at once. The transform in force now (the
-- camera's, with its shake and the arena scroll, or none) is captured as
-- three points and replayed there scaled by sx, sy, so the method draws
-- with the same world coordinates, graphics calls and world-unit line
-- widths. Returns false (draw now, the old path) with the switch off,
-- while the queued draw itself runs, during a transition wipe, without a
-- full-res pass (tests), or past the cap. A dead object is not queued and
-- not drawn (true). An entry is a pooled table with its closure made once:
-- nothing is allocated per object per frame once the pool has grown.
local fr_pool, fr_used, fr_mode = {}, 0, nil
local FR_MAX = 2048
VFX.full_res_stats = {queued = 0, max_used = 0}

-- runs an entry's draw with its captured transform times (ksx, ksy); mode
-- is 'full' (the window-resolution pass) or 'shadow' (the low-res shadow
-- source, shared_draw). Every graphics state it touches is put back.
local function fr_replay(e, ksx, ksy, mode)
  local obj, method = e.obj, e.method
  if not obj or obj.dead then return end
  local fn = obj[method]
  if type(fn) ~= 'function' then return end
  local lg = love.graphics
  local depth = lg.getStackDepth()
  local r, g, b, a = lg.getColor()
  local style = lg.getLineStyle and lg.getLineStyle()
  lg.push()
  if ksx ~= 1 or ksy ~= 1 then lg.scale(ksx, ksy) end
  lg.translate(e.tx, e.ty)
  local k = sqrt(e.a*e.a + e.b*e.b)
  if k > 0 and (e.b ~= 0 or e.c ~= 0 or e.a ~= 1 or e.d ~= 1) then
    lg.rotate(math.atan2(e.b, e.a))
    lg.scale(k, (e.a*e.d - e.b*e.c)/k)
  end
  if style and mode == 'full' and VFX.full_res_smooth_lines then lg.setLineStyle('smooth') end
  fr_mode = mode
  local ok, err = pcall(fn, obj)
  fr_mode = nil
  while lg.getStackDepth() > depth do lg.pop() end
  if style then lg.setLineStyle(style) end
  lg.setColor(r, g, b, a)
  lg.setLineWidth(1)
  if not ok then fail(e.switch, err) end
end

local function fr_run(e)
  fr_replay(e, sx, sy, 'full')
  e.obj = nil
end

-- 'full' while a queued draw runs at window resolution, 'shadow' while one
-- is drawn as the low-res shadow source, else nil: a sprite drawn then is
-- drawn at once with the transform in force (util/draw_animations.lua)
function VFX.full_res_mode() return fr_mode end

function Full_Res(obj, method, switch, shadow)
  if fr_mode or not VFX.on or not switch or not VFX[switch] then return false end
  if type(obj) ~= 'table' then return false end
  if obj.dead then return true end
  local q = full_res_character_draws
  local lg = love and love.graphics
  if type(q) ~= 'table' or IN_TRANSITION or not num(sx) or not num(sy) or sx <= 0 or sy <= 0 then return false end
  -- the character cards ('c') are drawn on the game canvas: keep under them
  local run = main and main.current
  if run and run.character_cards_open then return false end
  if not lg or not lg.transformPoint or not lg.getStackDepth then return false end
  if fr_used >= FR_MAX or type(obj[method]) ~= 'function' then return false end
  local x0, y0 = lg.transformPoint(0, 0)
  local x1, y1 = lg.transformPoint(1, 0)
  local x2, y2 = lg.transformPoint(0, 1)
  if not (num(x0) and num(y0) and num(x1) and num(y1) and num(x2) and num(y2)) then return false end
  fr_used = fr_used + 1
  local e = fr_pool[fr_used]
  if not e then
    e = {}
    e.fn = function() fr_run(e) end
    fr_pool[fr_used] = e
  end
  e.obj, e.method, e.switch, e.shadow = obj, method, switch, shadow and true or false
  e.tx, e.ty = x0, y0
  e.a, e.b, e.c, e.d = x1 - x0, y1 - y0, x2 - x0, y2 - y0
  q[#q + 1] = e.fn
  local st = VFX.full_res_stats
  st.queued = st.queued + 1
  if fr_used > st.max_used then st.max_used = fr_used end
  return true
end

-- Enemy:draw: a special enemy's or a miniboss's whole draw (body, hit
-- flash, outline, status overlays, cast ring, marks) at window resolution;
-- swarmers (regular_enemy), bosses and the rest are left alone
function VFX.full_res_body(e)
  local c = e and e.class
  if c ~= 'special_enemy' and c ~= 'miniboss' then return false end
  return Full_Res(e, 'draw', 'full_res_specials', true)
end

-- The drop shadow: shared_draw's shadow pass reads the game canvas. When
-- bodies were queued this frame, this returns a low-res canvas holding the
-- game canvas plus those bodies (drawn again there, low-res, never shown),
-- so the shadow is made exactly as before; else the game canvas itself.
-- Sprites are left out of it, as they were (they never cast one).
local shadow_src
function VFX.full_res_shadow_source(main_c)
  if not main_c or VFX.full_res_shadow_failed then return main_c end
  local any = false
  for i = 1, fr_used do
    local e = fr_pool[i]
    if e.shadow and e.obj and not e.obj.dead then any = true; break end
  end
  if not any then return main_c end
  if not shadow_src then
    local ok, c = pcall(Canvas, gw, gh)
    if not ok or not c then VFX.full_res_shadow_failed = true; return main_c end
    shadow_src = c
  end
  local ok, err = pcall(shadow_src.draw_to, shadow_src, function()
    main_c:draw2(0, 0, 0, 1, 1)
    for i = 1, fr_used do
      local e = fr_pool[i]
      if e.shadow then fr_replay(e, 1, 1, 'shadow') end
    end
  end)
  if not ok then
    VFX.full_res_shadow_failed = true
    if love.graphics.setCanvas then pcall(love.graphics.setCanvas) end
    print('[vfx] full-res shadow source failed, bodies drawn without a shadow: ' .. tostring(err))
    return main_c
  end
  return shadow_src
end

-- shared_draw calls this once the full-res world layer is drawn: the pool
-- is free again (an entry not run by then lets go of its object)
function VFX.full_res_flushed()
  for i = 1, fr_used do fr_pool[i].obj = nil end
  fr_used = 0
end

-- ---------------------------------------------------------------- 8. menus
-- menu effects are drawn by tree_view.lua and level_list_screen.lua; they
-- are on unless VFX.menus (or VFX.on) is false
function VFX.menus_on()
  return VFX.on and VFX.menus and true or false
end
