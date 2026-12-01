-- Troops of one team bumping into each other (TROOP_COLLISION): the real
-- movement code (Troop:update_movement, Troop:apply_idle_brake,
-- Troop:rally_point_reached, Troop:follow_mouse in
-- units/player/player_troop.lua, Team's move and rally commands in
-- units/units.lua, the engine's steering) on a stand-in for box2d: force
-- over mass, linear damping, the move, the arena's walls as hard stops for
-- the troop's box, and a simple contact between troops' round bodies
-- (pushed apart to touching, the closing part of their relative velocity
-- removed: no bounce, no friction). It is not box2d's solver, which
-- corrects overlap more softly over a few steps.
--   lua tests/troop_separation.lua     (run from the repo root)
unpack = unpack or table.unpack
loadstring = loadstring or load
math.atan2 = math.atan2 or math.atan
love = {timer = {getTime = function() return 0 end}}
state = {}
dofile('engine/game/object.lua')
dofile('engine/math/math.lua')
dofile('engine/datastructures/table.lua')
dofile('engine/math/vector.lua')
local seed = 7
random = {float = function(_, lo, hi)
  seed = (seed*1103515245 + 12345) % 2147483648
  return (lo or 0) + ((hi or 1) - (lo or 0))*seed/2147483648
end}
local rally_jitter = 0
math.random = function(lo, hi) return lo + rally_jitter*(hi - lo) end
dofile('engine/game/physics.lua')
dofile('engine/game/steering.lua')

local passed = 0
local function check(cond, msg)
  if not cond then error('FAILED: ' .. msg, 2) end
  passed = passed + 1
end
local function read(path)
  local f = assert(io.open(path, 'rb')); local text = f:read('*a'):gsub('\r\n', '\n'); f:close()
  return text
end
local function between(path, first, last)
  local text = read(path)
  return text:sub(assert(text:find(first, 1, true), first), assert(text:find(last, 1, true), last) - 1)
end

-- the game's own constants and states
assert(loadstring(between('game_constants.lua', '-- Steering and Movement constants', 'MAX_BOSS_FORCE')))()
assert(loadstring(between('game_constants.lua', 'RALLY_DURATION', 'BOSS_MASS')))()
assert(loadstring(between('game_constants.lua', 'TROOP_MASS = ', 'LAUNCH_DAMPING')))()
-- the checks below are of the settle-at-the-cursor rule; the game ships
-- with it off (troops keep milling round a held cursor, without overlapping)
local SETTLE_SHIPPED = TROOP_SETTLE_AT_CURSOR
assert(SETTLE_SHIPPED == false, 'TROOP_SETTLE_AT_CURSOR ships off')
TROOP_SETTLE_AT_CURSOR = true
assert(loadstring(between('game_constants.lua', '\nMAX_TROOP_FORCE = ', 'LAUNCH_MAX_V')))()
assert(loadstring(between('main.lua', '  unit_states = {', '  unit_states_enemy_can_move')))()

Unit = Object:extend()
GameObject = {}
dofile('units/player/player_troop.lua')
troop_classes = {Troop}
Team = Object:extend()
assert(loadstring(between('units/units.lua', 'function Team:set_troop_state_to_following()', 'function Team:set_troop_state(state)')))()
assert(loadstring(between('units/units.lua', '--rally functions', 'function Team:create_spawn_marker()')))()
assert(loadstring(between('units/units.lua', 'function Team:get_center()', 'function Team:get_enemies_in_range(range)')))()

-- the arena's walls are 0.8 of the 480 x 270 screen
local X1, Y1, X2, Y2 = 48, 27, 432, 243
local HALF = 2.5 -- half the troop's box
local R = TROOP_BODY_RADIUS
local mouse = {x = 0, y = 0}
local group = {camera = {get_mouse_position = function() return mouse.x, mouse.y end},
  get_objects_by_class = function() return {} end}
main = {current = {current_arena = {x1 = X1, y1 = Y1, x2 = X2, y2 = Y2}, floor = {}}}
input = {m1 = {released = false}}
RallyCircle = function(args) return {x = args.x, y = args.y, die = function() end} end
Helper = {Unit = {}}
assert(loadstring(between('helper/helper_unit.lua', 'function Helper.Unit:in_range_of_rally_point(unit)', 'function Helper.Unit:cast_off_cooldown(unit)')))()
Helper.Unit.set_state = function(_, unit, s) unit.state = s end

local function new_body(x, y)
  local b = {x = x, y = y, vx = 0, vy = 0, fx = 0, fy = 0, angle = 0}
  function b:getPosition() return self.x, self.y end
  function b:setPosition(x, y) self.x, self.y = x, y end
  function b:getLinearVelocity() return self.vx, self.vy end
  function b:setLinearVelocity(vx, vy) self.vx, self.vy = vx, vy end
  function b:applyForce(fx, fy) self.fx, self.fy = self.fx + fx, self.fy + fy end
  function b:getLinearDamping() return get_damping_by_unit_class('troop') end
  function b:getAngle() return self.angle end
  function b:setAngle(a) self.angle = a end
  return b
end

local team, troops
local function new_troop(id, x, y)
  local t = setmetatable({}, Troop)
  t.id, t.x, t.y, t.team, t.state = id, x, y, 1, 'idle'
  t.group = group
  t.body = new_body(x, y)
  t:set_as_steerable(100, MAX_TROOP_FORCE, 4*math.pi, 4)
  t.in_range = function() return function() return false end end
  t.cancel_cast = function() end
  return t
end
local function setup(points)
  seed = 7
  troops = {}
  team = Team()
  team.troops = troops
  Helper.Unit.teams = {team}
  for i, p in ipairs(points) do troops[i] = new_troop(i, p[1], p[2]) end
end

local DT = 1/60
local contacts_on = true
-- whether two troops' bodies collide now (as Troop:update_body_contact sets
-- the fixture's mask)
local function in_contact(a, b)
  return contacts_on and TROOP_COLLISION and not (a.dead or b.dead or a.being_knocked_back or b.being_knocked_back or a.is_launching or b.is_launching)
end
local walls
local function resolve_contacts()
  for _ = 1, 8 do
    for i = 1, #troops do for j = i + 1, #troops do
      local a, b = troops[i], troops[j]
      if in_contact(a, b) then
        local A, B = a.body, b.body
        local dx, dy = B.x - A.x, B.y - A.y
        local d = math.length(dx, dy)
        if d < 2*R then
          local nx, ny
          if d < 1e-9 then nx, ny, d = 1, 0, 0 else nx, ny = dx/d, dy/d end
          local push = (2*R - d)/2
          A.x, A.y, B.x, B.y = A.x - nx*push, A.y - ny*push, B.x + nx*push, B.y + ny*push
          local closing = (A.vx - B.vx)*nx + (A.vy - B.vy)*ny
          if closing > 0 then
            A.vx, A.vy = A.vx - nx*closing/2, A.vy - ny*closing/2
            B.vx, B.vy = B.vx + nx*closing/2, B.vy + ny*closing/2
          end
        end
      end
    end end
    for _, t in ipairs(troops) do walls(t.body) end
  end
end
function walls(b)
  if b.x < X1 + HALF then b.x, b.vx = X1 + HALF, math.max(b.vx, 0) end
  if b.x > X2 - HALF then b.x, b.vx = X2 - HALF, math.min(b.vx, 0) end
  if b.y < Y1 + HALF then b.y, b.vy = Y1 + HALF, math.max(b.vy, 0) end
  if b.y > Y2 - HALF then b.y, b.vy = Y2 - HALF, math.min(b.vy, 0) end
end
-- one frame as the game runs it: each troop's update (Unit:update's physics
-- step reads the body and applies last frame's steering; then Troop:update's
-- movement), then the world step
local function frame(command)
  if command then command() end
  for _, t in ipairs(troops) do
    t:update_physics(DT)
    if not t.dead then
      t:update_movement(DT)
      t:apply_idle_brake()
    end
  end
  for _, t in ipairs(troops) do
    local b = t.body
    b.vx, b.vy = b.vx + DT*b.fx/TROOP_MASS, b.vy + DT*b.fy/TROOP_MASS
    local damp = 1/(1 + DT*get_damping_by_unit_class('troop'))
    b.vx, b.vy = b.vx*damp, b.vy*damp
    b.x, b.y = b.x + DT*b.vx, b.y + DT*b.vy
    b.fx, b.fy = 0, 0
  end
  resolve_contacts()
  for _, t in ipairs(troops) do walls(t.body) end
end
-- M1 held with the cursor at x, y (Helper.Unit:select calls the team's
-- following every frame while M1 is down)
local function hold(x, y)
  return function()
    mouse.x, mouse.y = x, y
    Helper.mousex, Helper.mousey = x, y
    input.m1.released = false
    team:set_troop_state_to_following()
  end
end
local function release() input.m1.released = true end
local function run(seconds, command, each)
  for _ = 1, math.floor(seconds/DT + 0.5) do
    frame(command)
    if each then each() end
  end
  input.m1.released = false
end
local function pairs_of(f)
  for i = 1, #troops do for j = i + 1, #troops do
    if not troops[i].dead and not troops[j].dead then f(troops[i], troops[j]) end
  end end
end
local function min_gap()
  local m = math.huge
  pairs_of(function(a, b) m = math.min(m, math.distance(a.body.x, a.body.y, b.body.x, b.body.y)) end)
  return m
end
local function max_gap()
  local m = 0
  pairs_of(function(a, b) m = math.max(m, math.distance(a.body.x, a.body.y, b.body.x, b.body.y)) end)
  return m
end
local function max_speed()
  local m = 0
  for _, t in ipairs(troops) do if not t.dead then m = math.max(m, math.length(t.body.vx, t.body.vy)) end end
  return m
end
local function farthest_from(x, y)
  local m = 0
  for _, t in ipairs(troops) do if not t.dead then m = math.max(m, math.distance(t.body.x, t.body.y, x, y)) end end
  return m
end
-- time from which every speed stays under 1 px/s
local function rest_time(seconds, command)
  local last_fast = 0
  local frames = 0
  run(seconds, command, function()
    frames = frames + 1
    if max_speed() >= 1 then last_fast = frames*DT end
  end)
  return last_fast
end
local report = {}
local function note(s) report[#report + 1] = s end
local TOL = 0.05

check(TROOP_COLLISION == true, 'collision is on')
-- (the stand-in has a 'troop_body' contact only while both troops are
-- standing: Troop:update_body_contact turns it off while launched or
-- knocked back)
local function nearest_neighbour_max()
  local m = 0
  for _, a in ipairs(troops) do
    if not a.dead then
      local n = math.huge
      for _, b in ipairs(troops) do if b ~= a and not b.dead then n = math.min(n, math.distance(a.body.x, a.body.y, b.body.x, b.body.y)) end end
      m = math.max(m, n)
    end
  end
  return m
end
local overlap_seen = math.huge
local function watch() overlap_seen = math.min(overlap_seen, min_gap()) end

-- 1. three troops on one spot, sent to one point with M1 held
setup({{200, 150}, {200, 150}, {200, 150}})
resolve_contacts() -- the bodies start apart, as box2d would push them
overlap_seen = math.huge
local t1 = 0
do
  local frames, last_fast = 0, 0
  run(5, hold(300, 150), function() frames = frames + 1; watch(); if max_speed() >= 1 then last_fast = frames*DT end end)
  t1 = last_fast
end
check(overlap_seen >= 2*R - TOL, 'bodies never overlap: closest ' .. overlap_seen)
check(nearest_neighbour_max() <= 2*R + 3, 'they end packed, each touching another: ' .. nearest_neighbour_max())
check(farthest_from(300, 150) <= TROOP_CURSOR_REACHED + 2*R, 'round the cursor: ' .. farthest_from(300, 150))
check(max_speed() < 0.1 and t1 < 2.5, 'and at rest, from 100 px away, after ' .. t1 .. ' s')
note(string.format('one spot -> cursor 100 px away (M1 held): closest pair %.2f px (bodies %.1f), farthest from the cursor %.2f px, every speed under 1 px/s from %.2f s', min_gap(), 2*R, farthest_from(300, 150), t1))

-- 2. letting go of M1: they stay put
release(); frame(); input.m1.released = false
local before = {}
for i, t in ipairs(troops) do before[i] = {t.body.x, t.body.y} end
run(3)
local moved = 0
for i, t in ipairs(troops) do moved = math.max(moved, math.distance(t.body.x, t.body.y, before[i][1], before[i][2])) end
check(troops[1].state == 'idle' and moved < 0.5 and max_speed() < 0.1, 'after M1 is let go they stand still: moved ' .. moved)

-- 3. a troop behind two others, and one sent from far behind through them
setup({{150, 150}, {150, 143}, {130, 146}})
local t3 = rest_time(5, hold(260, 146))
check(nearest_neighbour_max() <= 2*R + 3 and min_gap() >= 2*R - TOL and max_speed() < 0.1 and t3 < 2.5, 'the troop behind joins the pack: ' .. nearest_neighbour_max())
note(string.format('one troop behind two: packed and still after %.2f s', t3))

-- 4. kiting: walking right at full speed, then the cursor jumps left
local function reversal()
  setup({{100, 150}, {100, 157}, {107, 153}})
  run(1.5, hold(420, 150))
  local r = {before = max_gap(), widest = 0, peak = 0, closest = math.huge}
  local frames = 0
  run(1.0, hold(60, 150), function()
    frames = frames + 1
    local back = 0
    for _, t in ipairs(troops) do if t.body.vx < 0 then back = back + 1 end end
    if back >= 1 and not r.first then r.first = frames*DT end
    if back == 3 and not r.all then r.all = frames*DT end
    r.widest = math.max(r.widest, max_gap())
    r.peak = math.max(r.peak, max_speed())
    r.closest = math.min(r.closest, min_gap())
  end)
  return r
end
TROOP_COLLISION = false
local old = reversal()
TROOP_COLLISION = true
local new = reversal()
check(new.first <= old.first + 1e-9 and new.all <= old.all + 2*DT, string.format('the turn is as prompt as before: first %.3f / all %.3f s (before: %.3f / %.3f)', new.first, new.all, old.first, old.all))
check(new.peak <= old.peak + 0.5, string.format('no troop goes faster than before: %.1f (before %.1f) px/s', new.peak, old.peak))
check(new.widest <= new.before + 2*R, string.format('they do not fling apart: widest pair %.1f px (%.1f before the turn)', new.widest, new.before))
check(new.closest >= 2*R - TOL, 'and do not overlap: ' .. new.closest)
note(string.format('reversal at full speed: first troop back after %.3f s, all after %.3f s (switch off: %.3f / %.3f); widest pair %.1f px (%.1f before the turn); top speed %.1f px/s (switch off %.1f)',
  new.first, new.all, old.first, old.all, new.widest, new.before, new.peak, old.peak))

-- 5. the cursor past a wall and past a corner
setup({{100, 150}, {110, 150}, {120, 150}})
overlap_seen = math.huge
local t5 = rest_time(5, function() hold(5, 150)(); watch() end)
for _, t in ipairs(troops) do
  check(t.body.x >= X1 + HALF and t.body.x <= X2 - HALF and t.body.y >= Y1 + HALF and t.body.y <= Y2 - HALF, 'nobody outside the walls')
end
check(overlap_seen >= 2*R - TOL and max_speed() < 0.1 and nearest_neighbour_max() <= 2*R + 3, 'against a wall they settle packed: ' .. nearest_neighbour_max())
note(string.format('cursor past the left wall: packed (nearest neighbour at most %.2f px), still after %.2f s', nearest_neighbour_max(), t5))
overlap_seen = math.huge
local t6 = rest_time(5, function() hold(-50, -50)(); watch() end)
for _, t in ipairs(troops) do
  check(t.body.x >= X1 + HALF and t.body.y >= Y1 + HALF, 'nobody outside the corner')
end
check(overlap_seen >= 2*R - TOL and max_speed() < 0.1, 'in a corner they settle without overlapping: ' .. overlap_seen)
note(string.format('cursor past the top-left corner: closest pair %.2f px, still after %.2f s', overlap_seen, t6))

-- 6. a rally point (M2), the circle lasting RALLY_DURATION
setup({{100, 100}, {108, 100}, {100, 108}})
rally_jitter = 0.5
team:set_rally_point(250, 180)
overlap_seen = math.huge
run(RALLY_DURATION, watch)
team:clear_rally_point()
local t7 = rest_time(2, watch)
rally_jitter = 0
check(overlap_seen >= 2*R - TOL and max_speed() < 0.1 and farthest_from(250, 180) <= RALLY_CIRCLE_STOP_DISTANCE + 2*R + 20, 'a rally point: they arrive packed and stop: ' .. farthest_from(250, 180))
note(string.format('rally point (M2): within %.1f px of the point, closest pair %.2f px', farthest_from(250, 180), min_gap()))

-- 7. a new troop (spawn, revive) is placed clear of its teammates
setup({{200, 150}, {201, 150}})
resolve_contacts()
local x, y = Troop_Free_Spot(troops, 200, 150)
check(math.distance(x, y, troops[1].body.x, troops[1].body.y) >= 2*R and math.distance(x, y, troops[2].body.x, troops[2].body.y) >= 2*R and math.distance(x, y, 200, 150) <= 3*(2*R + TROOP_BODY_TOUCH), 'a new troop is placed clear and close')
check(select(1, Troop_Free_Spot(troops, 300, 100)) == 300, 'and where asked if that is clear')
local nx, ny = Troop_Free_Spot(troops, X1 + 1, 150)
check(nx >= X1 + R, 'and not inside a wall')

-- 8. launched or knocked back: the body stops colliding with teammates;
-- a troop-troop contact does nothing in on_collision_enter
do
  local masks
  local t = new_troop(1, 100, 100)
  t.group = {collision_tags = {troop = {category = 1}, troop_body = {category = 9, masks = {1, 2, 3}}, solid = {category = 10}}}
  t.body_fixture = {setMask = function(_, ...) masks = {...} end}
  t.body_contact = true
  t:update_body_contact()
  check(masks == nil, 'nothing changes while standing')
  t.is_launching = true
  t:update_body_contact()
  check(table.contains(masks, 9), 'a launched troop passes through teammates')
  t.is_launching = false
  t:update_body_contact()
  check(not table.contains(masks, 9) and #masks == 3, 'and collides again when it lands')
  t.being_knocked_back = true
  t:update_body_contact()
  check(table.contains(masks, 9), 'a knocked-back one too')
  local poisoned = setmetatable({}, {__index = function(_, k) error('touched ' .. tostring(k)) end})
  local a, b = new_troop(1, 0, 0), new_troop(2, 7, 0)
  a.is_troop, b.is_troop = true, true
  b.push = function() error('pushed a teammate') end
  b.class = nil
  local ok, err = pcall(function() a:on_collision_enter(b, poisoned) end)
  check(ok, 'a teammate contact touches nothing: ' .. tostring(err))
end

-- 9. with the switch off, the old way: troops pass through each other
TROOP_COLLISION = false
setup({{200, 150}, {200, 150}, {200, 150}})
run(5, hold(300, 150))
note(string.format('switch off, one spot -> cursor: closest pair %.2f px (they overlap, as before)', min_gap()))
check(min_gap() < 2*R, 'with the switch off they overlap as before')
TROOP_COLLISION = true

for _, line in ipairs(report) do print(line) end
print('troop_separation: ' .. passed .. ' checks passed')
