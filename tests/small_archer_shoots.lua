-- A small archer that comes up on the stage shoots: the real Enemy, Unit
-- and Cast code (objects.lua, enemies/enemy.lua, small_archer.lua,
-- spell.lua, SingleProjectile, EnemyProjectile), with the engine's physics,
-- drawing and sound stubbed. It once never shot: Unit:calculate_stats (run
-- at the end of Enemy:init and every frame) set attack_range from
-- base_attack_range, which enemies did not have, so the range its shot
-- checked was 0. The pulsar (level 2) too: an emerged one parks, volleys
-- along the compass once settled, and its shots go with the wave.
--   lua tests/small_archer_shoots.lua
unpack = unpack or table.unpack
math.atan2 = math.atan2 or math.atan
loadstring = loadstring or load
gw, gh = 480, 270
state = {}
love = {timer = {getTime = function() return 0 end}}
system = setmetatable({}, {__index = function() return function() return {} end end})
local function read(p) local f = assert(io.open(p, 'rb')); local s = f:read('*a'); f:close(); return (s:gsub('\r\n', '\n')) end
dofile('engine/game/object.lua')
dofile('engine/math/math.lua')
dofile('engine/graphics/color.lua')
dofile('engine/game/trigger.lua')
dofile('engine/datastructures/table.lua')
dofile('engine/math/circle.lua')
local noop = function() end
random = {float = function(_, lo, hi) return (lo or 0) + ((hi or 1) - (lo or 0)) * 0.5 end, int = function(_, lo) return lo end,
  bool = function() return false end, table = function(_, t) return t[1] end, uid = function() return 1 end}
dofile('game_constants.lua')
dofile('combat_stats/combat_stats.lua')
GameObject = {init_game_object = function(self, args)
  for k, v in pairs(args or {}) do self[k] = v end
  self.t = Trigger(); self.spring = {x = 1, pull = noop}
  if self.group then table.insert(self.group.objects, self) end
end, update_game_object = function(self, dt) self.t:update(dt) end}
Physics, Parent = {}, {}
dofile('objects.lua')
dofile('enemies/enemy.lua')
Helper = Helper or {}
Helper.Time = {time = 0}
Helper.Unit = Helper.Unit or {}
dofile('helper/helper_target.lua')
do
  local src = read('main.lua')
  local a = src:find('  unit_states = {', 1, true)
  local b = src:find('\n\n', src:find('unit_states_can_cast = {', a, true), true)
  assert(loadstring(src:sub(a, b)))()
end
dofile('helper/helper_unit.lua')
enemy_type_to_size = assert(loadstring('return ' .. read('animations/animations.lua'):match('enemy_type_to_size = (%b{})')))()
dofile('enemies/enemy_utils.lua')
do
  local src = read('spawns/spawnmanager.lua')
  SpawnGlobals = {CAMERA_BOUNDS_OFFSET = tonumber(src:match('SpawnGlobals.CAMERA_BOUNDS_OFFSET = (%d+)')),
    ENEMY_MOVE_BOUNDS_OFFSET = tonumber(src:match('SpawnGlobals.ENEMY_MOVE_BOUNDS_OFFSET = (%d+)'))}
  EMERGE_SETTLE = tonumber(src:match('EMERGE_SETTLE = ([%d%.]+)'))
end
-- the engine's physics body, steering and hit effects: stubs
local body = {
  set_as_rectangle = function(self, w, h) self.shape = {w = w, h = h, rs = math.max(w, h) / 2}; self.vx, self.vy = 0, 0 end,
  set_as_circle = function(self, rs) self.shape = {w = 2 * rs, h = 2 * rs, rs = rs}; self.vx, self.vy = 0, 0 end,
  get_velocity = function(self) return self.vx or 0, self.vy or 0 end,
  set_velocity = function(self, vx, vy) self.vx, self.vy = vx, vy end,
  get_angle = function(self) return self.r or 0 end,
  set_angle = function(self, r) self.r = r end,
  move_along_angle = function(self, v, r) self.x = self.x + math.cos(r) * v / 60; self.y = self.y + math.sin(r) * v / 60 end,
  distance_to_object = function(self, o) return math.distance(self.x, self.y, o.x, o.y) end,
  distance_to_point = function(self, x, y) return math.distance(self.x, self.y, x, y) end,
  get_objects_in_shape = function() return {} end,
  get_closest_object_in_shape = function() return nil end,
  rotate_towards_object = noop, rotate_towards_velocity = noop, set_friction = noop, set_as_steerable = noop,
  add_deceleration = noop, steering_separate = noop, wander = noop, seek_point = noop,
  set_damping = noop, set_restitution = noop, set_fixed_rotation = noop, set_mass = noop, apply_impulse = noop, apply_force = noop,
}
for _, class in ipairs({Unit, Enemy}) do for k, v in pairs(body) do class[k] = class[k] or v end end
Unit.hfx = {add = noop, use = noop, pull = noop}
Has_Static_Proc = function() return false end
get_dmg_value = function(v) if type(v) == 'function' then return v() end return v end
find_enemy_spritesheet = function() return nil end
local sound = {play = noop}
scout1 = sound
local function ramp() return setmetatable({}, {__index = function() return Color(0.5, 0.5, 0.5, 1) end}) end
green, red, blue, orange, grey, fg, bg, yellow, white = ramp(), ramp(), ramp(), ramp(), ramp(), ramp(), ramp(), ramp(), ramp()
HitParticle, HitCircle = noop, function() return {scale_down = noop} end
current_new_game_plus = 0
local function make_group()
  local g = {objects = {}}
  function g:update(dt)
    for _, o in ipairs(self.objects) do if not o.dead and o.update then o:update(dt) end end
    local keep = {}
    for _, o in ipairs(self.objects) do if not o.dead then keep[#keep + 1] = o end end
    self.objects = keep
  end
  function g:get_objects_by_classes() return {} end
  return g
end
local arena = {spawn_epoch = 0, main = make_group(), effects = make_group()}
main = {current = {is = function() return false end, main = arena.main, effects = arena.effects, current_arena = arena, friendlies = {}, enemies = {}}}
dofile('helper/spells/v2/spell.lua')
dofile('enemies/regular/turret.lua')
dofile('enemies/regular/shooter.lua')
for k, v in pairs(body) do EnemyProjectile[k] = EnemyProjectile[k] or v end
dofile('enemies/regular/small_archer.lua')
dofile('enemies/regular/archer.lua')
dofile('enemies/regular/big_goblin_archer.lua')

local passed = 0
local function check(cond, msg) if not cond then error('FAILED: ' .. msg, 2) end passed = passed + 1 end

-- one troop in the middle, the archer up on the stage 150 px away
local troop = {x = 240, y = 135, is_troop = true, hit = noop}
Helper.Unit.teams = {{troops = {troop}}}
Helper.Unit.player_location = {x = troop.x, y = troop.y}
local e = Enemy{type = 'small_archer', group = arena.main, x = 100, y = 80, level = 3, data = {}, emerged = true}
check(e.attack_range == attack_ranges['big-archer'] and e.attack_range > 0, 'its range survives Enemy:init (calculate_stats): ' .. tostring(e.attack_range))
check(e.moves_left == 0 and e.park_point.x == 100 and e.park_point.y == 80, 'it came up on the stage: no walk, its post where it rose')
check(e.attack_options[1].viable() == troop, 'the troop is a target')
-- EmergeMarker:finish holds its first shot EMERGE_SETTLE
e:set_attack_cooldown_timer(EMERGE_SETTLE)
local function projectiles()
  local out = {}
  for _, o in ipairs(arena.main.objects) do if getmetatable(o) == EnemyProjectile and not o.dead then out[#out + 1] = o end end
  return out
end
local function tick(n)
  for _ = 1, n do
    Helper.Time.time = Helper.Time.time + 1/60
    arena.main:update(1/60)
  end
end
tick(math.floor(EMERGE_SETTLE * 60) - 2)
check(#projectiles() == 0 and e.castObject == nil, 'nothing before it has settled')
local waited = 0
while #projectiles() == 0 and waited < 120 do tick(1); waited = waited + 1 end
local p = projectiles()[1]
check(p, 'then it shoots (' .. waited / 60 .. ' s after settling, its cast ' .. tostring(e.cast_time) .. ' s)')
check(p and math.abs(p.r - math.atan2(troop.y - e.y, troop.x - e.x)) < 1e-6 and p.arena == arena, 'at the troop, in the wave it was fired in')
tick(10)
check(not p.dead and p.x > 100, 'and the shot flies (not taken away by Enemy_Projectile_Wave_Over in a wave)')
check(e.state ~= 'casting' and e.attack_cooldown_timer > 0, 'the cast is over and the shot cools down')
-- the next shot comes after its cooldown
local first = Helper.Time.time
local count = #arena.main.objects
local shots = 1
local real_init = EnemyProjectile.init
EnemyProjectile.init = function(self, args) shots = shots + 1; return real_init(self, args) end
tick(60 * 4)
check(shots == 2, 'one more shot in the next 4 s (cooldown ' .. tostring(e.attack_cooldown) .. ' s): ' .. shots)
EnemyProjectile.init = real_init
-- a blast takes the shots in the air away
arena.spawn_epoch = arena.spawn_epoch + 1
tick(1)
check(#projectiles() == 0, 'a blast takes its shots away')

-- the other archers that aim at the closest troop in range keep their range too
for _, t in ipairs({'archer', 'big_goblin_archer'}) do
  local a = Enemy{type = t, group = arena.main, x = troop.x - 100, y = troop.y, level = 3, data = {}}
  check(a.attack_range and a.attack_range >= 100 and a.attack_options[1].viable() == troop, t .. ': its range survives Enemy:init and a troop 100 px away is a target')
end

-- the pulsar (level 2): one that came up on the stage parks where it rose
-- (no move), fires its four-way volley once it has settled, along the
-- compass (cardinals, then diagonals), and its shots go with the wave
dofile('enemies/regular/orb.lua')
dofile('enemies/regular/pulsar.lua')
Helper.Target.get_random_enemy = function() return troop end
arena.main.objects = {}
arena.spawn_epoch = 0
local pu = Enemy{type = 'pulsar', group = arena.main, x = 100, y = 80, level = 2, data = {}, emerged = true}
check(pu.moves_left == 0 and pu.park_point.x == 100 and pu.park_point.y == 80, 'an emerged pulsar parks where it rose, with no move to make')
pu:set_attack_cooldown_timer(EMERGE_SETTLE)
tick(math.floor(EMERGE_SETTLE * 60) - 2)
check(#projectiles() == 0, 'no volley before it has settled')
waited = 0
while #projectiles() == 0 and waited < 120 do tick(1); waited = waited + 1 end
local volley = projectiles()
check(#volley == 4, 'then a volley of four (' .. #volley .. ', ' .. waited / 60 .. ' s after settling)')
local angles = {}
for _, q in ipairs(volley) do angles[#angles + 1] = math.floor(math.deg(q.r) + 0.5) % 360 end
table.sort(angles)
check(table.concat(angles, ',') == '0,90,180,270', 'along the cardinals: ' .. table.concat(angles, ','))
check(pu.x == 100 and pu.y == 80, 'it has not moved')
tick(60 * 4)
local second = {}
for _, q in ipairs(projectiles()) do
  local d = math.floor(math.deg(q.r) + 0.5) % 360
  if d % 90 ~= 0 then second[#second + 1] = d end
end
check(#second == 4, 'the next volley on the diagonals (' .. #second .. ')')
arena.spawn_epoch = arena.spawn_epoch + 1
tick(1)
check(#projectiles() == 0, 'a blast takes every pulsar shot in the air away')

print('small_archer_shoots: ' .. passed .. ' checks passed')
