-- The visual effects (vfx/vfx.lua) and the game code that calls them, with
-- the engine stubbed out:   lua tests/vfx_smoke.lua
-- Every draw call is checked for its arguments; nothing is rendered. Each
-- effect is made, run for a few seconds and drawn (floor pass and normal
-- pass), with its switch on and off, past its caps, with nil and zero
-- arguments, with no arena, and after its arena and wave are gone.
unpack = unpack or table.unpack
math.atan2 = math.atan2 or math.atan
loadstring = loadstring or load
gw, gh = 480, 270
sx, sy = 4, 4
state = {}
time = 0
frame = 0
love = {timer = {getTime = function() return frame/60 end}}
system = setmetatable({}, {__index = function() return function() return {} end end})
dofile('engine/game/object.lua')
dofile('engine/math/math.lua')
dofile('engine/graphics/color.lua')
local seed = 11
local function rnd() seed = (seed*1103515245 + 12345) % 2147483648; return seed/2147483648 end
random = {
  uid = function() seed = seed + 1; return seed end,
  float = function(_, lo, hi) lo, hi = lo or 0, hi or 1; return lo + (hi - lo)*rnd() end,
  int = function(_, lo, hi) return math.min(hi, lo + math.floor((hi - lo + 1)*rnd())) end,
  bool = function(_, p) return rnd()*100 < (p or 50) end,
  table = function(_, t) return t[math.min(#t, 1 + math.floor(#t*rnd()))] end,
}
dofile('engine/game/trigger.lua')
dofile('game_constants.lua')

local passed = 0
local function check(cond, msg) if not cond then error('FAILED: ' .. msg, 2) end; passed = passed + 1 end

-- ---------------------------------------------------------------- checked graphics
local draws, depth = 0, 0
local function num(v, what) assert(type(v) == 'number' and v == v and math.abs(v) < 1e6, 'bad number for ' .. what .. ': ' .. tostring(v)) end
local function col(c, what)
  assert(type(c) == 'table', 'bad colour for ' .. what)
  for _, k in ipairs({'r', 'g', 'b', 'a'}) do
    num(c[k], what .. ' colour ' .. k)
    assert(c[k] >= 0 and c[k] <= 1, what .. ' colour ' .. k .. ' out of 0..1: ' .. c[k])
  end
end
local function width(w, what) if w ~= nil then num(w, what .. ' width'); assert(w > 0, what .. ' width ' .. w) end end
graphics = {
  push = function(x, y, r, a, b) num(x, 'push x'); num(y, 'push y'); depth = depth + 1 end,
  pop = function() depth = depth - 1; assert(depth >= 0, 'pop without push') end,
  rectangle = function(x, y, w, h, rx, ry, c, lw) num(x, 'rect x'); num(y, 'rect y'); num(w, 'rect w'); num(h, 'rect h'); assert(w >= 0 and h >= 0, 'rect size'); if c then col(c, 'rect') end; width(lw, 'rect'); draws = draws + 1 end,
  circle = function(x, y, r, c, lw) num(x, 'circle x'); num(y, 'circle y'); num(r, 'circle r'); assert(r >= 0, 'circle r ' .. r); col(c, 'circle'); width(lw, 'circle'); draws = draws + 1 end,
  line = function(x1, y1, x2, y2, c, lw) num(x1, 'line'); num(y1, 'line'); num(x2, 'line'); num(y2, 'line'); col(c, 'line'); width(lw, 'line'); draws = draws + 1 end,
  polygon = function(v, c, lw) assert(type(v) == 'table' and #v >= 6 and #v % 2 == 0, 'polygon vertices'); for _, n in ipairs(v) do num(n, 'polygon') end; col(c, 'polygon'); width(lw, 'polygon'); draws = draws + 1 end,
  polyline = function(c, lw, pts) col(c, 'polyline'); width(lw, 'polyline'); assert(type(pts) == 'table' and #pts >= 4 and #pts % 2 == 0, 'polyline points'); for _, n in ipairs(pts) do num(n, 'polyline') end; draws = draws + 1 end,
  arc = function(kind, x, y, r, a1, a2, c, lw) assert(kind == 'open' or kind == 'pie' or kind == 'closed', 'arc type'); num(x, 'arc'); num(y, 'arc'); num(r, 'arc r'); assert(r >= 0); num(a1, 'arc a1'); num(a2, 'arc a2'); col(c, 'arc'); width(lw, 'arc'); draws = draws + 1 end,
  gradient_circle = function(x, y, r, a, b) num(x, 'glow'); num(y, 'glow'); num(r, 'glow r'); assert(r >= 0); col(a, 'glow inner'); col(b, 'glow outer'); draws = draws + 1 end,
  print = function(t, f, x, y, r, a, b, c, d, color) assert(type(t) == 'string'); num(x, 'print'); num(y, 'print'); if color then col(color, 'print') end; draws = draws + 1 end,
  translate = function(x, y) num(x, 'translate'); num(y, 'translate') end,
}
graphics.print_centered = graphics.print
local shakes = 0
camera = {shake = function(self, i, d) num(i, 'shake'); num(d, 'shake'); shakes = shakes + 1 end}

-- ---------------------------------------------------------------- groups, objects
local function make_group()
  local g = {objects = {}}
  function g:get_objects_by_classes()
    local out = {}
    for _, o in ipairs(self.objects) do if o.is_enemy and not o.dead then out[#out + 1] = o end end
    return out
  end
  function g:get_objects_by_class(class)
    local out = {}
    for _, o in ipairs(self.objects) do if getmetatable(o) == class and not o.dead then out[#out + 1] = o end end
    return out
  end
  function g:update(dt)
    for _, o in ipairs(self.objects) do if not o.dead and o.update then o:update(dt) end end
    local keep = {}
    for _, o in ipairs(self.objects) do
      if not o.dead then keep[#keep + 1] = o elseif o.destroy then o:destroy() end
    end
    self.objects = keep
  end
  -- both passes, as the arena draws them
  function g:draw_ground_effects()
    for _, o in ipairs(self.objects) do if o.draw_ground and not o.dead then o:draw_ground() end end
  end
  function g:draw()
    for _, o in ipairs(self.objects) do if o.draw and not o.dead then o:draw() end end
  end
  function g:destroy()
    for _, o in ipairs(self.objects) do if o.destroy then o:destroy() end end
    self.objects = {}
  end
  return g
end
GameObject = {
  init_game_object = function(self, args)
    for k, v in pairs(args or {}) do self[k] = v end
    self.x, self.y = self.x or 0, self.y or 0
    self.t = Trigger()
    self.spring = {x = 1, pull = function(_, f) num(f, 'spring pull') end}
    if self.group then table.insert(self.group.objects, self) end
  end,
  update_game_object = function(self, dt) num(dt, 'dt'); self.t:update(dt) end,
}
Physics = {}
HitParticle = function() end
HitCircle = function() return {scale_down = function(s) return s end} end
local sound = {play = function() end}
gold2, earth2, spawn1, spawn_mark1, spawn_mark2 = sound, sound, sound, sound, sound
Helper = {Time = {time = 0}, Unit = {teams = {}}}
enemy_to_class = {}
LEVEL_SPAWN_POOLS = nil
dofile('spawns/levelmanager.lua')
SCALED_ENEMY_HP = function(level, base) return base end
REGULAR_ENEMY_HP, SPECIAL_ENEMY_HP = 45, 280
enemy_type_to_stats = {swarmer = {hp = 35/45}, tank = {hp = 0.4}, laser = {hp = 1.4}, great_mortar = {hp = 2.94}}
enemy_to_round_power = {}
local function ramp(r, g, b) return setmetatable({}, {__index = function() return Color(r, g, b, 1) end}) end
fg, bg, yellow, red, green, blue, orange, purple, grey, black, white =
  ramp(.85, .85, .85), ramp(.19, .19, .19), ramp(.98, .81, 0), ramp(.91, .11, .22), ramp(.55, .75, .25), ramp(0, .6, .84), ramp(.94, .44, .13), ramp(.56, .33, .62), ramp(.5, .5, .5), ramp(0, 0, 0), ramp(1, 1, 1)
dofile('prestige/prestige.lua')
dofile('spawns/spawnmanager.lua')
dofile('prestige/core_particle.lua')
dofile('enemies/regular/shooter.lua')
dofile('helper/spells/v2/instants.lua')

-- with the effects not loaded, the game's hooks do nothing
check(VFX == nil, 'VFX is not loaded yet')
do
  local fake = {x = 10, y = 10, r = 0, shape = {w = 8, h = 4}, color = yellow[0], source = 'sprayer', start_x = 0, start_y = 10}
  local before = draws
  EnemyProjectile.draw(fake)
  check(draws == before + 1 and depth == 0, 'a sprayer shot without VFX draws as it did')
end

dofile('vfx/vfx.lua')
-- what the game ships with switched off, noted, then every switch on so
-- each effect is exercised here
local SHIPPED = {}
for k, v in pairs(VFX) do if type(v) == 'boolean' then SHIPPED[k] = v; VFX[k] = true end end
check(type(VFX) == 'table' and VFX.on, 'VFX loaded')

-- ---------------------------------------------------------------- an arena
local function new_arena(level)
  local a = {level = level or 1, offset_x = 0, offset_y = 0, t = Trigger(), main = make_group(), effects = make_group(),
    spawn_epoch = 0, wave_cores = 0, level_list = {}}
  a.spawn_manager = {pending_spawns = 0, core_quota = 10, state = 'spawning'}
  return a
end
local arena = new_arena(3)
main = {current = {enemies = {'enemy'}, current_arena = arena}}

local function draw_all(a)
  a = a or arena
  a.main:draw_ground_effects()
  a.main:draw()
  a.effects:draw()
  check(depth == 0, 'push and pop balance')
end
local function run(seconds, a, dt)
  a = a or arena
  dt = dt or 1/60
  for _ = 1, math.floor(seconds/dt + 0.5) do
    frame = frame + 1
    time = time + dt
    Helper.Time.time = time
    a.t:update(dt)
    a.main:update(dt)
    a.effects:update(dt)
    draw_all(a)
  end
end
local function front() return arena.vfx_front end
local function ground() return arena.vfx_ground end
local function caps_hold(l)
  if not l then return end
  check(l.n <= VFX.max_particles or l.n <= VFX.max_ground, 'a layer stays under its cap')
  local names = l.parts and VFX.caps or VFX.ground_caps
  local list = l.parts or l.items
  local by = {}
  for i = 1, l.n do local k = list[i].k; by[k] = (by[k] or 0) + 1 end
  for k, c in pairs(l.count) do check(c == (by[k] or 0), 'kind counts match the list') end
end

-- an enemy as Enemy:die sees it
local function enemy(x, y, w, h, color)
  local e = {is_enemy = true, x = x, y = y, shape = {w = w or 10, h = h or 10}, color = color, class = 'regular_enemy', type = 'swarmer'}
  function e:die()
    if self.dead then return end
    self.dead = true
    if VFX and VFX.enemy_died then VFX.enemy_died(self) end
  end
  table.insert(arena.main.objects, e)
  return e
end

-- ---------------------------------------------------------------- 2. deaths
enemy(100, 100, 10, 10, red[0]):die()
check(front() and front().n > 0, 'a death makes a burst')
check(ground() and ground().n == 1, 'and a splat on the floor')
enemy(120, 100, 30, 30, nil):die()                          -- a big one, no colour
enemy(130, 100, nil, nil, {r = 5, g = 0, b = 0}):die()      -- an odd colour table
local odd = enemy(0/0, 100); odd:die()                       -- NaN position: nothing, no error
local circ = enemy(140, 100); circ.shape = {rs = 6}; circ:die()
local noshape = enemy(150, 100); noshape.shape = nil; noshape:die()
run(0.5)
caps_hold(front()); caps_hold(ground())
for i = 1, 200 do enemy(10 + i, 50 + (i % 30), 8, 8, blue[0]):die() end
check(ground().count[1] <= VFX.ground_caps.splat, 'splats are capped: ' .. ground().count[1])
check(front().n <= VFX.max_particles, 'particles are capped: ' .. front().n)
for k = 1, #front().count do
  local name = ({'spark', 'star', 'ring', 'disc', 'glow', 'bolt', 'cross', 'shard', 'mote', 'dust', 'bit', 'screen', 'vignette', 'ghost'})[k]
  check(front().count[k] <= (VFX.caps[name] or math.huge), 'cap for ' .. name)
end
run(1)
caps_hold(front()); caps_hold(ground())
run(VFX.splat_seconds + 0.5)
check(ground().n == 0 and front().n == 0, 'deaths and splats fade away')

-- switches off: nothing made
VFX.deaths, VFX.splats = false, false
enemy(100, 100):die()
check(front().n == 0 and ground().n == 0, 'deaths and splats off: nothing')
VFX.deaths, VFX.splats = true, true
VFX.on = false
enemy(100, 100):die()
run(0.1)
check(front().n == 0 and ground().n == 0, 'VFX.on false: nothing')
VFX.on = true

-- ---------------------------------------------------------------- 4. the blast, and the dissolve
for i = 1, 30 do enemy(20 + i*14, 40 + (i*37) % 200, 10, 10, green[0]) end
local done = false
WaveBlast{group = arena.effects, x = 240, y = 135, arena = arena, on_done = function() done = true end}
check(ground().count[3] == 1, 'the blast lays a ripple on the floor')
run(1)
check(done, 'the blast finishes')
check(#arena.main:get_objects_by_classes() == 0, 'the blast kills every enemy')
run(1.5)
check(front().n == 0 and ground().count[3] == 0 and ground().count[1] > 0, 'the dissolve and the ripple are gone; the blasted enemies left their splats: ' .. ground().count[1])
run(VFX.splat_seconds + 0.5)
check(front().n == 0 and ground().n == 0, 'which fade away too')
VFX.dissolve = false
VFX.splats = false
local e = enemy(50, 50); e.vfx_blast_x, e.vfx_blast_y = 240, 135; e:die()
check(front().n == 0 and ground().n == 0, 'dissolve and splats off: a blasted enemy leaves nothing')
VFX.dissolve, VFX.splats = true, true
e = enemy(240, 135); e.vfx_blast_x, e.vfx_blast_y = 240, 135; e:die()   -- at the blast's middle: a random direction
run(1)
VFX.blast = false
done = false
WaveBlast{group = arena.effects, x = 240, y = 135, arena = arena, on_done = function() done = true end}
run(1)
check(done and ground().count[3] == 0, 'blast effects off: the blast still runs, no ripple')
run(VFX.splat_seconds + 0.5)
VFX.blast = true

-- ---------------------------------------------------------------- 1. cores
local troop = {x = 240, y = 135}
Helper.Unit.teams = {{troops = {troop}}}
for i = 1, 40 do CoreParticle{group = arena.effects, x = 200 + (i % 8)*3, y = 120 + (i % 5)*4, value = 1, arena = arena} end
local trails = 0
for _ = 1, 240 do
  run(1/60)
  for _, o in ipairs(arena.effects.objects) do if getmetatable(o) == CoreParticle and o.vtn and o.vtn > 1 then trails = trails + 1 end end
end
check(trails > 0, 'flying cores leave a trail')
check(arena.wave_cores > 0, 'cores were collected (rules untouched)')
run(1.5)
caps_hold(front())
-- the pop, straight: nil troop, a dead troop, quota shares out of range
check(VFX.core_pop(arena, 10, 10, nil, 0.5), 'a pop with no troop')
check(VFX.core_pop(arena, 10, 10, {x = 0, y = 0, dead = true}, 2), 'a pop for a dead troop')
local mover = {x = 30, y = 30}
VFX.core_pop(arena, 10, 10, mover, -1)
run(0.1); mover.dead = true; run(0.1); mover.dead = false; mover.x = nil; run(0.5)
check(VFX.core_pop(arena, 0/0, 10, troop, 0.5) == nil, 'a pop at NaN makes nothing')
for _ = 1, 100 do VFX.core_pop(arena, 50, 50, troop, 1) end
check(front().count[2] <= VFX.caps.star, 'core sparks are capped')
run(1.5)
-- the trail, straight: a core with no trail, a trail with odd points
check(not VFX.draw_core_trail({mode = 'fly'}), 'no trail: nothing drawn')
local core = {x = 5, y = 5, mode = 'fly'}
for i = 1, 12 do core.x = core.x + 3; VFX.core_trail_push(core) end
check(VFX.draw_core_trail(core) and core.vtn == 5, 'a trail keeps its last five points')
check(not VFX.core_trail_push({x = 0/0, y = 1}), 'a NaN core is not followed')
-- the bar
local seg = {x = 240, y = 10, shape = {w = 200, h = 6}, segment_color = Color(0.66, 0.42, 1, 1), spring = {pull = function(_, f) num(f, 'bar pull') end}}
local bar = {collected = 0, hud = {mode = 'cores', share = 0}, segments = {seg}}
seg.parent = bar
VFX.bar_update(bar, 1/60)
bar.collected, bar.hud.share = 9, 0.9
VFX.bar_update(bar, 1/60)
check(bar.vfx_pulse and bar.vfx_pulse > 0.9 and bar.vfx_strength > 1, 'a core near the quota pulses the bar hard')
check(VFX.draw_bar_pulse(seg, 0.9, 180, 230), 'the pulse draws')
check(not VFX.draw_bar_pulse(seg, 0, 0/0, 230), 'a NaN width draws nothing')
check(not VFX.draw_bar_pulse({}, 0, 0, 0), 'a segment with no bar draws nothing')
for _ = 1, 60 do VFX.bar_update(bar, 1/60) end
check(bar.vfx_pulse == 0, 'the pulse fades')
bar.hud = nil; bar.collected = 10; VFX.bar_update(bar, nil)
VFX.cores = false
check(not VFX.core_pop(arena, 10, 10, troop, 0.5) and not VFX.draw_core_trail(core), 'cores off: nothing')
VFX.cores = true
run(2)
do
  VFX.core_sparks = false
  local before = front().n
  check(VFX.core_pop(arena, 10, 10, troop, 0.5) and front().n == before + 2, 'sparks off, flash on: the flash and its glow alone')
  VFX.core_flash = false
  before = front().n
  check(not VFX.core_pop(arena, 10, 10, troop, 0.5) and front().n == before, 'both off: nothing')
  VFX.core_flash, VFX.core_sparks = true, true
  run(2)
end
check(SHIPPED.core_flash == true and SHIPPED.core_sparks == false and SHIPPED.arrivals == false and SHIPPED.sprayer_shots == false and SHIPPED.focus_ring == false and SHIPPED.frost_nova == false and SHIPPED.storm == false and SHIPPED.mend == false, 'the game ships with the effects Rory turned down switched off')
check(SHIPPED.cores and SHIPPED.deaths and SHIPPED.splats and SHIPPED.dissolve and SHIPPED.blast and SHIPPED.floor, 'and the ones he liked on')

-- ---------------------------------------------------------------- 3. arrivals
enemy_to_class.laser = {draw_body = function(self, c) graphics.circle(self.x, self.y, 5, c) end}
local made = {}
Spawn_Enemy = function(a, type, location) local x = {type = type, x = location.x, y = location.y}; made[#made + 1] = x; return x end
Spawn_Emerging(arena, 'laser', 2)
Spawn_Emerging(arena, 'tank', 2)          -- no draw_body: the silhouette
Spawn_Emerging(arena, 'mystery', 1)       -- unknown type: no size, no colour
Spawn_Emerging_Miniboss(arena, 'great_mortar', {}, function() end)
local markers = arena.main:get_objects_by_class(EmergeMarker)
check(#markers == 6, 'six markers')
for _, m in ipairs(markers) do check(m.vfx_cracks and m.vfx_cracks.n > 0, 'each marker has cracks') end
check(front().count[13] == 1, 'the miniboss darkens the screen')
local s0 = shakes
run(0.5)
run(1.0)
check(#made == 6, 'every marker made its enemy')
check(shakes == s0 + 1, 'the miniboss shakes the camera once')
check(ground().count[2] >= 5, 'the cracks stay as scars')
run(3)
check(ground().n == 0, 'the scars fade')
-- an epoch moved on: markers cancelled mid-telegraph, nothing left behind
Spawn_Emerging(arena, 'tank', 2)
run(0.5)
arena.spawn_epoch = arena.spawn_epoch + 1
run(0.2)
check(#arena.main:get_objects_by_class(EmergeMarker) == 0, 'a blast cancels the markers')
-- straight: odd markers
check(not VFX.emerge_init(nil), 'no marker: nothing')
local m = {x = 50, y = 50, rs = 0, arena = arena}
VFX.emerge_init(m)
check(VFX.draw_emerge_cracks(m, 0.5), 'cracks for a zero radius')
check(VFX.emerge_break(m) and m.vfx_broken, 'a zero-radius break')
check(not VFX.draw_emerge_cracks(m, 1), 'no cracks once broken')
local m2 = {x = 60, y = 60, rs = nil, arena = nil, no_body = true}
VFX.emerge_init(m2); VFX.draw_emerge_cracks(m2, 2); VFX.emerge_break(m2)
check(VFX.emerge_body({x = 1, y = 1}, nil), 'a silhouette with no colour and no rise')
check(VFX.emerge_body({x = 1, y = 1, body_w = 0, body_h = 0, rise = function() return 0 end}, Color(1, 0, 0, 0)), 'a zero-size silhouette')
VFX.arrivals = false
Spawn_Emerging(arena, 'tank', 1)
check(arena.main:get_objects_by_class(EmergeMarker)[1].vfx_cracks == nil, 'arrivals off: no cracks')
run(2)
check(#arena.main:get_objects_by_class(EmergeMarker) == 0, 'arrivals off: the marker still makes its enemy')
VFX.arrivals = true
VFX.miniboss_arrival, VFX.shake = false, false
s0 = shakes
Spawn_Emerging_Miniboss(arena, 'great_mortar', {}, function() end)
run(2)
check(shakes == s0, 'no shake with the miniboss arrival off')
VFX.miniboss_arrival, VFX.shake = true, true
run(2)

-- ---------------------------------------------------------------- 5. readability
local shot = {x = 100, y = 100, r = 0.7, shape = {w = 8, h = 4}, color = yellow[0], source = 'sprayer', start_x = 90, start_y = 95}
local before = draws
EnemyProjectile.draw(shot)
check(draws == before + 3 and depth == 0, 'a sprayer shot: trail, outline, fill')
shot.start_x, shot.start_y = shot.x, shot.y
before = draws; EnemyProjectile.draw(shot); check(draws == before + 2, 'a fresh shot has no trail yet')
shot.color = nil; EnemyProjectile.draw(shot)
local other = {x = 100, y = 100, r = 0, shape = {w = 10, h = 4}, color = blue[0], source = 'shooter'}
before = draws; EnemyProjectile.draw(other)
check(draws == before + 1 and depth == 0, 'another shooter\'s shot draws as it did')
check(not VFX.draw_spray_shot({x = 1, y = 1}), 'a shot with no shape is left to the old draw')
VFX.sprayer_shots = false
before = draws; EnemyProjectile.draw(shot); check(draws == before + 1, 'sprayer shots off: the old draw')
VFX.sprayer_shots = true

local arc = setmetatable({x = 100, y = 100, radius = 30, angle = 0.3, width = math.pi/4, color = red[0], lead = true, spring = {x = 1}}, {__index = DamageArc})
before = draws; arc:draw()
check(draws == before + 3 and depth == 0, 'a leading band: the arc, its glow and its edge')
arc.lead = false; before = draws; arc:draw(); check(draws == before + 1, 'other bands as they were')
arc.lead = true; arc.radius = 0; arc:draw(); arc.radius = 0/0; check(not VFX.draw_arc_edge(arc), 'a NaN radius draws no edge')

-- Focus
PRESTIGE_FOCUS = PRESTIGE_FOCUS or {stacks = 4, deep_stacks = 4, seconds = 3}
local foe = {x = 100, y = 100, shape = {w = 10, h = 10}, focus_stacks = 3, focus_until = time + 2}
before = draws; Prestige.draw_focus(foe)
check(draws == before + 2, 'focus: a ring and its arc, no pips')
foe.focus_stacks = 8; foe.focus_until = time + 0.3; Prestige.draw_focus(foe)
foe.shape = {rs = 4}; Prestige.draw_focus(foe)
foe.shape = nil; Prestige.draw_focus(foe)
foe.focus_until = time - 1; before = draws; Prestige.draw_focus(foe)
check(draws == before and foe.focus_stacks == 0, 'marks run out: nothing drawn')
VFX.focus_ring = false
foe.focus_stacks, foe.focus_until = 3, time + 2; before = draws; Prestige.draw_focus(foe)
check(draws == before + 3, 'focus ring off: the pips')
VFX.focus_ring = true

-- ---------------------------------------------------------------- 6. tree effects
check(VFX.frost_nova_cast(200, 150, 48), 'a frost nova')
check(VFX.frost_nova_cast(200, 150, 0), 'a zero-radius nova')
check(VFX.frost_nova_cast(200, 150, nil), 'a nova with no radius')
check(not VFX.frost_nova_cast(nil, 150, 48), 'a nova with no place: nothing')
check(VFX.chain_bolt({x = 10, y = 10}, {x = 60, y = 40}, yellow[0]), 'a chain bolt')
check(VFX.chain_bolt({x = 10, y = 10}, {x = 10, y = 10}, {1, 1, 1, 1}), 'a zero-length bolt with a plain-table colour')
check(not VFX.chain_bolt(nil, {x = 1, y = 1}), 'a bolt from nothing')
check(VFX.heal_burst({x = 100, y = 100}), 'a heal')
check(not VFX.heal_burst({x = 100, y = 100, dead = true}), 'no heal on the dead')
check(not VFX.heal_burst(nil), 'no heal on nothing')
run(0.3)
for _ = 1, 30 do VFX.chain_bolt({x = 10, y = 10}, {x = 60, y = 40}, yellow[0]); VFX.heal_burst({x = 100, y = 100}); VFX.frost_nova_cast(100, 100, 48) end
check(front().count[6] <= VFX.caps.bolt and front().count[7] <= VFX.caps.cross and ground().count[4] <= VFX.ground_caps.frost, 'bolts, crosses and frost capped')
run(3)
check(front().n == 0 and ground().n == 0, 'the tree effects fade')
VFX.storm = false
check(not VFX.chain_bolt({x = 1, y = 1}, {x = 2, y = 2}), 'storm off: the old line is drawn')
VFX.storm = true

-- ---------------------------------------------------------------- no arena, a dead arena
main.current.current_arena = nil
check(not VFX.heal_burst({x = 1, y = 1}) and not VFX.frost_nova_cast(1, 1, 10), 'no arena: nothing')
enemy(10, 10):die()
main.current.current_arena = arena
VFX.heal_burst({x = 1, y = 1}); VFX.frost_nova_cast(1, 1, 10)
local old_front, old_ground = front(), ground()
arena.dead = true
run(0.1)
check(old_front.dead and old_front.n == 0 and old_ground.dead and old_ground.n == 0, 'a dead arena takes its effects with it')
check(not VFX.heal_burst({x = 1, y = 1}), 'a dead arena makes nothing')
arena = new_arena(7)
main.current.current_arena = arena
VFX.heal_burst({x = 1, y = 1})
check(front() and front() ~= old_front, 'a new arena gets new layers')
arena.effects:destroy(); arena.main:destroy()
check(front().n == 0, 'destroying the groups clears the layers')
arena = new_arena(8)
main.current.current_arena = arena

-- ---------------------------------------------------------------- errors are caught, and turn their switch off
local real_circle = graphics.circle
graphics.circle = function() error('boom') end
VFX.heal_burst({x = 1, y = 1})
draw_all()
check(front().n == 0, 'a draw error clears the layer and does not escape')
graphics.circle = real_circle
local real_front = VFX.front
VFX.front = function() error('boom') end
check(not VFX.frost_nova_cast(1, 1, 10) and VFX.frost_nova == false, 'a hook error turns its switch off')
VFX.front = real_front
VFX.frost_nova = true
VFX.broken.frost_nova = nil
check(VFX.frost_nova_cast(1, 1, 10), 'and back on')
run(2.5)

-- ---------------------------------------------------------------- 7. the floor
WorldManager = Object:extend()
local wm = setmetatable({current_arena = arena}, WorldManager)
main.current = wm
for level = 1, 21 do
  before = draws
  VFX.render_floor(level, 0, 0)
  check(draws - before > 50 and draws - before < 450, 'level ' .. level .. ' floor: ' .. (draws - before) .. ' primitives')
end
VFX.render_floor(nil, 0, 0); VFX.render_floor(0/0, 5, 5); VFX.render_floor(-3)
VFX.render_motes(4, 0, 0, 12.5); VFX.render_motes(18, gw, 0, nil)
-- the same level, the same floor
local function trace(level)
  local out = {}
  local real = graphics.line
  graphics.line = function(x1, y1, x2, y2, c, lw) out[#out + 1] = x1 .. ',' .. y1 .. ',' .. x2 .. ',' .. y2; real(x1, y1, x2, y2, c, lw) end
  VFX.render_floor(level, 0, 0)
  graphics.line = real
  return table.concat(out, ';')
end
check(trace(4) == trace(4) and trace(4) ~= trace(5), 'a level\'s floor is stable, and each level\'s its own')
-- with canvases
local made_canvases, drawn_canvas = 0, 0
local set_canvas = 0
love.graphics = {newCanvas = function() return {} end, setCanvas = function() set_canvas = set_canvas + 1 end}
Canvas = function(w, h)
  made_canvases = made_canvases + 1
  return {draw_to = function(self, action) action() end, draw = function(self, x, y) num(x, 'canvas x'); num(y, 'canvas y'); drawn_canvas = drawn_canvas + 1 end}
end
VFX.prepare_floor(); VFX.draw_floor()
check(made_canvases == 1 and drawn_canvas == 1, 'the floor is drawn once to a canvas')
for _ = 1, 10 do VFX.prepare_floor(); VFX.draw_floor() end
check(made_canvases == 1 and drawn_canvas == 11, 'and reused while the level lasts')
wm.next_arena = new_arena(9); wm.next_arena.offset_x = gw
VFX.prepare_floor(); VFX.draw_floor()
check(made_canvases == 2 and drawn_canvas == 13, 'the next arena gets its own floor at its offset')
wm.current_arena, wm.next_arena = wm.next_arena, nil
wm.current_arena.offset_x = 0
VFX.prepare_floor(); VFX.draw_floor()
check(made_canvases == 2 and drawn_canvas == 14, 'after the move no canvas is made again')
wm.current_arena = new_arena(12)
VFX.prepare_floor(); VFX.draw_floor()
check(made_canvases == 2 and drawn_canvas == 15, 'a new level re-renders into a canvas already made')
-- a canvas that fails: drawn directly from then on
Canvas = function() error('no canvases here') end
for _, s in ipairs(VFX.floor_slots) do s.canvas, s.level = nil, nil end
VFX.prepare_floor()
check(VFX.floor_canvas_failed, 'a failed canvas is noted')
before = draws; VFX.draw_floor()
check(draws - before > 50, 'and the floor is drawn directly')
VFX.floor_canvas_failed = false
Canvas = function() return {draw_to = function(self, action) error('draw failed') end, draw = function() end} end
VFX.prepare_floor()
check(VFX.floor_canvas_failed and set_canvas > 0, 'a failed render resets the canvas and falls back')
VFX.floor = false
before = draws; VFX.prepare_floor(); VFX.draw_floor(); check(draws == before, 'floor off: nothing')
VFX.floor = true
main.current = {is = function() return false end}
before = draws; VFX.draw_floor(); check(draws == before, 'no floor outside a run')
main.current = {current_arena = arena, enemies = {'enemy'}}

-- ---------------------------------------------------------------- caps, once more, everything at once
for i = 1, 400 do
  enemy(i % gw, (i*7) % gh, 8 + i % 20, 8, red[0]):die()
  VFX.core_pop(arena, i % gw, 40, troop, i/400)
  VFX.chain_bolt({x = i % gw, y = 10}, {x = (i*3) % gw, y = 60}, yellow[0])
  VFX.heal_burst({x = i % gw, y = 100})
  if i % 20 == 0 then VFX.frost_nova_cast(i % gw, 100, 48) end
  if i % 50 == 0 then run(1/60) end
end
caps_hold(front()); caps_hold(ground())
check(front().n <= VFX.max_particles and ground().n <= VFX.max_ground, 'every cap holds with everything at once')
run(5)
check(front().n == 0 and ground().n == 0, 'and it all fades')

-- ---------------------------------------------------------------- full-resolution drawing
-- love.graphics with a real 2D transform stack, so a queued draw can be
-- checked to land where the low-res canvas would put it (times sx, sy)
check(SHIPPED.full_res_projectiles == false and SHIPPED.full_res_lasers == true and SHIPPED.full_res_specials == false,
  'by default: lasers at full res; special bodies and projectiles not')
do
  local M, stack = {1, 0, 0, 1, 0, 0}, {}
  local recorded = {}
  local line_style = 'rough'
  local color = {1, 1, 1, 1}
  local function mul(a, b, c, d, e, f)
    local m = M
    M = {m[1]*a + m[3]*b, m[2]*a + m[4]*b, m[1]*c + m[3]*d, m[2]*c + m[4]*d, m[1]*e + m[3]*f + m[5], m[2]*e + m[4]*f + m[6]}
  end
  love.graphics = {
    push = function() stack[#stack + 1] = M; recorded[#recorded + 1] = 'push' end,
    pop = function() assert(#stack > 0, 'love pop without push'); M = stack[#stack]; stack[#stack] = nil; recorded[#recorded + 1] = 'pop' end,
    getStackDepth = function() return #stack end,
    translate = function(x, y) num(x, 'lg translate'); num(y, 'lg translate'); mul(1, 0, 0, 1, x, y); recorded[#recorded + 1] = 'translate' end,
    scale = function(a, b) num(a, 'lg scale'); b = b or a; num(b, 'lg scale y'); mul(a, 0, 0, b, 0, 0); recorded[#recorded + 1] = 'scale' end,
    rotate = function(r) num(r, 'lg rotate'); local c, s = math.cos(r), math.sin(r); mul(c, s, -s, c, 0, 0); recorded[#recorded + 1] = 'rotate' end,
    transformPoint = function(x, y) return M[1]*x + M[3]*y + M[5], M[2]*x + M[4]*y + M[6] end,
    getColor = function() return color[1], color[2], color[3], color[4] end,
    setColor = function(r, g, b, a) num(r, 'setColor'); color = {r, g, b, a or 1} end,
    getLineStyle = function() return line_style end,
    setLineStyle = function(s) assert(s == 'rough' or s == 'smooth', 'line style'); line_style = s end,
    setLineWidth = function(w) num(w, 'line width') end,
  }
  local lg = love.graphics
  sx, sy = 4, 4
  IN_TRANSITION = false
  main.current = {current_arena = arena, enemies = {'enemy'}}

  -- what a draw does, as a list of primitive kinds and where its first point
  -- lands on the screen
  local kinds, first
  local real = {}
  for _, name in ipairs({'line', 'rectangle', 'circle', 'polygon', 'arc', 'polyline'}) do
    real[name] = graphics[name]
    graphics[name] = function(...)
      local args = {...}
      kinds[#kinds + 1] = name
      if not first then
        local x, y
        if name == 'polygon' then x, y = args[1][1], args[1][2]
        elseif name == 'arc' then x, y = args[2], args[3]
        elseif name == 'polyline' then x, y = args[3][1], args[3][2]
        else x, y = args[1], args[2] end
        first = {lg.transformPoint(x, y)}
      end
      return real[name](...)
    end
  end
  local loose = false
  local real_line = graphics.line
  graphics.line = function(x1, y1, x2, y2, c, lw)
    -- the laser's beam colours are given in 0-255 (love clamps them)
    if loose and c and (c.r or 0) > 1 then c = {r = 1, g = 1, b = math.min(1, c.b/255), a = math.min(1, c.a/255)} end
    return real_line(x1, y1, x2, y2, c, lw)
  end

  local function flush()
    local q = full_res_character_draws
    full_res_character_draws = {}
    for _, fn in ipairs(q) do fn() end
    VFX.full_res_flushed()
    return #q
  end

  dofile('helper/spells/v2/spell.lua')
  dofile('helper/spells/v2/laser_spell.lua')
  local f = assert(io.open('miscellaneous_objects.lua'))
  local source = f:read('*a'); f:close()
  assert(loadstring(source:sub(assert(source:find('Stomp = Object:extend()', 1, true)),
    assert(source:find('GroundFlash = Object:extend()', 1, true)) - 1)))()

  local function laser(firing)
    return setmetatable({x = 100, y = 80, spring = {x = 1, y = 1}, lineCoords = {100, 80, 300, 120},
      is_charging = not firing, is_firing = firing, current_laser_aim_width = 0.5, charge_time = 0.5, charge_duration = 1,
      aim_color_transparent = Color(1, 0, 0, 0.4), color_transparent = Color(0, 0.6, 0.84, 0.6),
      laser_width = 4, fire_time = 0.1, fire_duration = 0.5, draw_spawn_circle = true}, {__index = Laser_Spell})
  end
  local function shell(style)
    local s = setmetatable({x = 200, y = 120, source_x = 100, source_y = 120, arc_height = 30, currentTime = 0.6, chargeTime = 2.4,
      visual_phase = 'charging', shell_style = style, shell_color = Color(0.94, 0.44, 0.13, 1)}, {__index = MortarShell})
    if style == 'rock' then
      s.rock_size, s.rock_rotation, s.rock_spin = 6, 0.3, 2
      s.rock_highlight, s.rock_shade = Color(1, 0.6, 0.3, 1), Color(0.8, 0.3, 0.1, 1)
    else
      s.style = MORTAR_SHELL_STYLES.round
      s.round_dark, s.round_core, s.round_trail = Color(0.4, 0.2, 0.06, 1), Color(1, 0.8, 0.5, 1), Color(0.94, 0.44, 0.13, 0.6)
    end
    return s
  end
  local cases = {
    {'aiming laser', 'full_res_lasers', function() return laser(false) end},
    {'firing laser', 'full_res_lasers', function() return laser(true) end},
    {'enemy shot', 'full_res_projectiles', function() return setmetatable({x = 50, y = 60, r = 0.4, shape = {w = 8, h = 4}, color = yellow[0]}, {__index = EnemyProjectile}) end},
    {'sprayer shot', 'full_res_projectiles', function() return setmetatable({x = 50, y = 60, r = 0.4, shape = {w = 8, h = 4}, color = yellow[0], source = 'sprayer', start_x = 40, start_y = 60}, {__index = EnemyProjectile}) end},
    {'arrow', 'full_res_projectiles', function() return setmetatable({x = 70, y = 90, r = 1.1, width = 10, height = 3, color = blue[0]}, {__index = ArrowProjectile}) end},
    {'arcspread band', 'full_res_projectiles', function() return setmetatable({x = 100, y = 100, radius = 30, angle = 0.3, width = math.pi/4, color = red[0], lead = true, spring = {x = 1}}, {__index = DamageArc}) end},
    {'mortar round', 'full_res_projectiles', function() return shell('round') end},
    {'boulder', 'full_res_projectiles', function() return shell('rock') end},
  }
  loose = true
  for _, case in ipairs(cases) do
    local name, switch, make = case[1], case[2], case[3]
    for _, cam in ipairs({{0, 0}, {-7.5, 3.25}}) do
      -- the camera: shaken or scrolled by (cam)
      lg.push(); lg.translate(cam[1], cam[2])
      -- off: drawn at once
      VFX[switch] = false
      full_res_character_draws = {}
      kinds, first = {}, nil
      make():draw()
      local off_kinds, off_first = kinds, first
      check(#off_kinds > 0 and #full_res_character_draws == 0, name .. ' off: drawn at once')
      -- on: queued, nothing drawn now
      VFX[switch] = true
      kinds, first = {}, nil
      local before_d = draws
      make():draw()
      check(#kinds == 0 and draws == before_d and #full_res_character_draws == 1, name .. ' on: queued, not drawn')
      lg.pop()
      -- the full-res pass, with no camera: the same primitives, scaled
      kinds, first = {}, nil
      check(flush() == 1, name .. ': one entry')
      check(table.concat(kinds, ',') == table.concat(off_kinds, ','), name .. ': the same primitives either way (' .. table.concat(kinds, ',') .. ')')
      check(math.abs(first[1] - off_first[1]*sx) < 1e-6 and math.abs(first[2] - off_first[2]*sy) < 1e-6,
        name .. ': lands where the low-res canvas puts it, times the window scale')
      check(lg.getStackDepth() == 0 and lg.getLineStyle() == 'rough', name .. ': the transform and line style restored')
      check(#full_res_character_draws == 0, name .. ': the queue is empty after the flush')
    end
    -- dead: nothing queued, nothing drawn
    local o = make(); o.dead = true
    kinds = {}
    full_res_character_draws = {}
    check(Full_Res(o, 'draw', switch) == true and #full_res_character_draws == 0, name .. ' dead: nothing queued')
    if switch == 'full_res_projectiles' then o:draw(); check(#kinds == 0, name .. ' dead: nothing drawn') end
  end
  loose = false

  -- a rotated, scaled camera
  lg.push(); lg.translate(20, 10); lg.rotate(0.3); lg.scale(1.5, 1.5)
  full_res_character_draws = {}
  local arrow = setmetatable({x = 70, y = 90, r = 1.1, width = 10, height = 3, color = blue[0]}, {__index = ArrowProjectile})
  VFX.full_res_projectiles = false
  kinds, first = {}, nil; arrow:draw(); local want = first
  VFX.full_res_projectiles = true
  arrow:draw()
  lg.pop()
  kinds, first = {}, nil; flush()
  check(math.abs(first[1] - want[1]*sx) < 1e-6 and math.abs(first[2] - want[2]*sy) < 1e-6, 'a rotated, scaled camera is replayed')

  -- when it must draw at once: in a transition wipe, with the cards open, with
  -- no full-res pass, with VFX off
  local function at_once(why)
    kinds = {}
    full_res_character_draws = full_res_character_draws or {}
    local n = #full_res_character_draws
    arrow:draw()
    check(#kinds == 1 and #full_res_character_draws == n, why .. ': drawn at once')
  end
  IN_TRANSITION = true; at_once('a transition wipe'); IN_TRANSITION = false
  main.current.character_cards_open = true; at_once('character cards open'); main.current.character_cards_open = nil
  VFX.on = false; at_once('VFX off'); VFX.on = true
  local q = full_res_character_draws; full_res_character_draws = nil
  kinds = {}; arrow:draw(); check(#kinds == 1, 'no full-res pass: drawn at once')
  full_res_character_draws = q
  local real_sx = sx; sx = nil
  at_once('no window scale'); sx = real_sx
  local tp = lg.transformPoint; lg.transformPoint = nil
  at_once('an old love'); lg.transformPoint = tp
  flush()

  -- the cap: past it, drawn at once; the pool is free again after a flush
  full_res_character_draws = {}
  local queued_n, now = 0, 0
  for _ = 1, 2100 do
    kinds = {}
    arrow:draw()
    if #kinds == 0 then queued_n = queued_n + 1 else now = now + 1 end
  end
  check(queued_n == 2048 and now == 52, 'the pool is capped at 2048: ' .. queued_n .. ' queued')
  kinds = {}
  check(flush() == 2048 and #kinds == 2048, 'every entry drawn once')
  kinds = {}; arrow:draw(); check(#kinds == 0 and #full_res_character_draws == 1, 'the pool is free after the flush')
  flush()
  check(VFX.full_res_stats.max_used >= 2048, 'stats kept')
  -- a queue thrown away unflushed lets go of its objects
  arrow:draw(); full_res_character_draws = {}; VFX.full_res_flushed()

  -- an object that dies between the queue and the flush draws nothing
  arrow:draw(); arrow.dead = true; kinds = {}; flush(); check(#kinds == 0, 'dead by the flush: nothing'); arrow.dead = nil

  -- a draw that errors with a push open: the stack is put back, its switch
  -- turned off, and the next draws go the old way
  local bad = {draw = function(self) love.graphics.push(); love.graphics.translate(5, 5); error('boom') end}
  full_res_character_draws = {}
  check(Full_Res(bad, 'draw', 'full_res_projectiles'), 'a bad draw is queued')
  flush()
  check(lg.getStackDepth() == 0 and lg.getLineStyle() == 'rough', 'its push is undone')
  check(VFX.full_res_projectiles == false, 'and its switch turned off')
  kinds = {}; arrow:draw(); check(#kinds == 1, 'then the old path')
  VFX.full_res_projectiles = true
  -- a method that is not there: the old path
  check(Full_Res({}, 'draw', 'full_res_projectiles') == false, 'no method: not queued')
  check(Full_Res(arrow, 'draw', nil) == false and Full_Res(arrow, 'draw', 'no_such_switch') == false, 'no switch: not queued')

  -- ---------------------------------------------------------------- full-res bodies: special enemies and minibosses
  -- the real Enemy:draw, its fallback body and Unit's overlays, read from the
  -- game's files
  local function source_between(path, first, last)
    local file = assert(io.open(path)); local text = file:read('*a'); file:close()
    text = text:gsub('\r\n', '\n')
    return text:sub(assert(text:find(first, 1, true)), assert(text:find(last, 1, true)) - 1)
  end
  Enemy, Unit = Enemy or {}, Unit or {}
  assert(loadstring(source_between('enemies/enemy.lua', 'function Enemy:draw_animation()', 'function Enemy:update_status_particles')))()
  assert(loadstring(source_between('enemies/enemy.lua', 'function Enemy:draw()', 'function Enemy:on_collision_enter')))()
  assert(loadstring(source_between('objects.lua', 'function Unit:draw_buffs()', 'function Unit:draw_debug_info()')))()
  unit_states = unit_states or {}
  unit_states.casting, unit_states.stunned = unit_states.casting or 'casting', unit_states.stunned or 'stunned'
  white_transparent = white_transparent or Color(1, 1, 1, 0.5)
  CURSE_OUTLINE_COLOR = CURSE_OUTLINE_COLOR or Color(0.5, 0, 0.5, 1)
  get_status_tint_color = get_status_tint_color or function(e) return e.tint end
  get_enemy_corner_radius = get_enemy_corner_radius or function() return 3 end

  local enemy_mt = {__index = function(_, k) return Enemy[k] or Unit[k] end}
  local function body(class, extra)
    local e = {x = 120, y = 90, r = 0.2, class = class, type = class == 'regular_enemy' and 'swarmer' or 'tank',
      shape = {w = 14, h = 12}, color = Color(0.6, 0.6, 0.6, 1), hfx = {hit = {x = 1, f = false}}, buffs = {},
      state = 'casting', last_attack_started = 0, castObject = {get_cast_percentage = function() return 0.4 end},
      focus_stacks = 2, focus_until = time + 5, tint = Color(0.2, 0.4, 1, 0.4)}
    e.buffs.chill = {name = 'chill', color = Color(0.4, 0.7, 1, 1), stacks = 1}
    e.buffs.player_target = {name = 'player_target'}
    e.buffs.curse = {name = 'curse'}
    function e:has_buff(n) return self.buffs[n] ~= nil end
    function e:get_buff(n) return self.buffs[n] end
    function e:draw_enemy() self:draw_fallback_animation() end
    for k, v in pairs(extra or {}) do e[k] = v end
    return setmetatable(e, enemy_mt)
  end
  local miniboss_extra = {outline_color = Color(1, 0.3, 0.2, 1), draw_enemy = function(self)
    self:draw_fallback_animation()
    graphics.rectangle(self.x, self.y, self.shape.w + 8, self.shape.h + 8, 5, 5, self.outline_color, 2)
  end}
  local laser_extra = {draw_body = function(self, color, grow, lw)
    local x, y = self.x, self.y
    graphics.polygon({x-12,y-7, x-8,y-11, x,y-11, x,y+11, x-8,y+11, x-12,y+7}, color, lw)
    graphics.rectangle(x-5, y, 4, 8, 0, 0, bg[0])
  end}

  check(VFX.full_res_specials == true and VFX.full_res_lasers == true, 'specials and lasers on by default')
  local enemy_cases = {
    {'special enemy', function() return body('special_enemy') end},
    {'special with a draw_body', function() return body('special_enemy', laser_extra) end},
    {'miniboss', function() return body('miniboss', miniboss_extra) end},
  }
  for _, case in ipairs(enemy_cases) do
    local name, make = case[1], case[2]
    for _, cam in ipairs({{0, 0}, {6.5, -4}}) do
      lg.push(); lg.translate(cam[1], cam[2])
      VFX.full_res_specials = false
      full_res_character_draws = {}
      kinds, first = {}, nil
      make():draw()
      local off_kinds, off_first = kinds, first
      check(#off_kinds >= 8 and #full_res_character_draws == 0, name .. ' off: drawn at once, overlays and all (' .. #off_kinds .. ')')
      VFX.full_res_specials = true
      kinds, first = {}, nil
      local o = make()
      o:draw()
      check(#kinds == 0 and #full_res_character_draws == 1, name .. ' on: queued, nothing drawn now')
      lg.pop()
      -- the shadow source: the game canvas and the body again, low-res,
      -- under the captured transform without the window scale
      local blits = 0
      local shadow_canvas_made = 0
      Canvas = function() shadow_canvas_made = shadow_canvas_made + 1; return {draw_to = function(self, action) action() end, draw2 = function() blits = blits + 1 end} end
      local game_canvas = {draw2 = function() blits = blits + 1 end}
      kinds, first = {}, nil
      local src = VFX.full_res_shadow_source(game_canvas)
      check(src ~= game_canvas and blits == 1, name .. ': the shadow is made from the game canvas plus the body')
      check(table.concat(kinds, ',') == table.concat(off_kinds, ','), name .. ': the shadow source draws the same primitives')
      check(math.abs(first[1] - off_first[1]) < 1e-6 and math.abs(first[2] - off_first[2]) < 1e-6, name .. ': at the low-res position')
      -- the full-res pass
      kinds, first = {}, nil
      check(flush() == 1, name .. ': one entry')
      check(table.concat(kinds, ',') == table.concat(off_kinds, ','), name .. ': the same primitives at full res')
      check(math.abs(first[1] - off_first[1]*sx) < 1e-6 and math.abs(first[2] - off_first[2]*sy) < 1e-6, name .. ': at the low-res position times the window scale')
      check(lg.getStackDepth() == 0 and lg.getLineStyle() == 'rough' and depth == 0, name .. ': transforms restored')
      check(VFX.full_res_shadow_source(game_canvas) == game_canvas, name .. ': with nothing queued the game canvas is the shadow source')
    end
    local o = make(); o.dead = true
    full_res_character_draws = {}
    kinds = {}
    o:draw()
    check(#kinds == 0 and #full_res_character_draws == 0, name .. ' dead: nothing queued, nothing drawn')
  end
  -- not moved: swarmers, bosses, anything else
  for _, class in ipairs({'regular_enemy', 'boss', 'enemy_critter'}) do
    full_res_character_draws = {}
    kinds = {}
    body(class):draw()
    check(#kinds > 0 and #full_res_character_draws == 0, class .. ': drawn at once, not queued')
  end
  -- a failing shadow canvas: bodies still draw, without the shadow source
  full_res_character_draws = {}
  body('special_enemy'):draw()
  local game_canvas = {draw2 = function() error('blit failed') end}
  VFX.full_res_shadow_failed = nil
  check(VFX.full_res_shadow_source(game_canvas) == game_canvas and VFX.full_res_shadow_failed, 'a failed shadow source falls back to the game canvas')
  check(lg.getStackDepth() == 0, 'and leaves the transform as it was')
  flush()

  -- sprites: a moved body's sprite is drawn in its full-res pass, in world
  -- units under the camera; anything else's is queued as before
  dofile('util/draw_animations.lua')
  world_to_screen = world_to_screen or function(x, y) return x*sx, y*sx end
  enemy_sprite_sizes, enemy_sprite_scales = {slime = {16, 16}}, {slime = 1}
  hit_effect_shader = {set = function() end, unset = function() end, send = function() end}
  local sprite_at
  local animation = {getDimensions = function() return 16, 16 end, draw = function(_, img, x, y, r, a, b)
    num(x, 'sprite x'); num(y, 'sprite y'); num(a, 'sprite scale')
    sprite_at = {lg.transformPoint(x, y)}; sprite_at[3] = a
  end}
  local sheet = {normal = {animation, {image = {getDimensions = function() return 64, 64 end}}}}
  local function sprite_enemy(class)
    return body(class, {icon = 'slime', spritesheet = sheet, is_facing_left = function() return false end,
      draw_enemy = function(self) if not self:draw_animation() then self:draw_fallback_animation() end end})
  end
  lg.push(); lg.translate(6.5, -4)
  full_res_character_draws = {}
  sprite_at = nil
  local s = sprite_enemy('special_enemy')
  s:draw()
  lg.pop()
  check(#full_res_character_draws == 1 and sprite_at == nil, 'a special with a sprite: one entry, nothing drawn yet')
  Canvas = function() return {draw_to = function(self, action) action() end, draw2 = function() end} end
  VFX.full_res_shadow_failed = nil
  sprite_at = nil
  VFX.full_res_shadow_source({draw2 = function() end})
  check(sprite_at == nil, 'sprites are left out of the shadow source (they never cast one)')
  flush()
  check(sprite_at and math.abs(sprite_at[1] - (120 + 6.5)*sx) < 1e-6 and math.abs(sprite_at[2] - (90 - 4)*sy) < 1e-6,
    'its sprite is drawn in the pass, following the camera')
  check(#full_res_character_draws == 0, 'and nothing left queued')
  -- a swarmer's sprite: queued as before, at world_to_screen, the camera ignored
  lg.push(); lg.translate(6.5, -4)
  full_res_character_draws = {}
  sprite_at = nil
  sprite_enemy('regular_enemy'):draw()
  lg.pop()
  check(#full_res_character_draws >= 1 and sprite_at == nil, 'a swarmer\'s sprite is queued the old way')
  local q2 = full_res_character_draws; full_res_character_draws = {}
  for _, fn in ipairs(q2) do fn() end
  check(sprite_at and sprite_at[1] == 120*sx and sprite_at[2] == 90*sy and math.abs(sprite_at[3] - (14/16)*sx) < 1e-9, 'at world_to_screen, unchanged')
  -- at rest, the two paths put a special's sprite on the same pixel at the same size
  full_res_character_draws = {}
  VFX.full_res_specials = false
  sprite_enemy('special_enemy'):draw()
  q2 = full_res_character_draws; full_res_character_draws = {}
  for _, fn in ipairs(q2) do fn() end
  local old_at = sprite_at
  VFX.full_res_specials = true
  sprite_enemy('special_enemy'):draw()
  flush()
  check(math.abs(sprite_at[1] - old_at[1]) < 1e-6 and math.abs(sprite_at[2] - old_at[2]) < 1e-6 and math.abs(sprite_at[3]*sx - old_at[3]) < 1e-6,
    'with the camera at rest the sprite lands where it did, the same size')
  VFX.full_res_projectiles = false

  for name, fn in pairs(real) do graphics[name] = fn end
  graphics.line = real[ 'line' ]
  full_res_character_draws = nil
  love.graphics = nil
end

print('vfx_smoke: ' .. passed .. ' checks passed, ' .. draws .. ' draw calls checked')
