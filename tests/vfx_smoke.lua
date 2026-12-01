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

print('vfx_smoke: ' .. passed .. ' checks passed, ' .. draws .. ' draw calls checked')
