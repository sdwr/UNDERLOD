-- The waves of a level, played in one arena, with the engine stubbed out:
-- the core quota, drops and pickups (XP), the caps each wave sets, the
-- one-shot specials, who comes from where, the HUD, miniboss waves, and the
-- end-of-wave blast.   lua tests/wave_flow.lua
unpack = unpack or table.unpack
math.atan2 = math.atan2 or math.atan
loadstring = loadstring or load
gw, gh = 480, 270
state = {}
love = {timer = {getTime = function() return (frame or 0) / 60 end}}
system = setmetatable({}, {__index = function() return function() return {} end end})
dofile('engine/game/object.lua')
dofile('engine/math/math.lua')
dofile('engine/graphics/color.lua')
local seed = 7
local function rnd() seed = (seed * 1103515245 + 12345) % 2147483648; return seed / 2147483648 end
random = {
  uid = function() seed = seed + 1; return seed end,
  float = function(_, lo, hi) lo, hi = lo or 0, hi or 1; return lo + (hi - lo) * rnd() end,
  int = function(_, lo, hi) return math.min(hi, lo + math.floor((hi - lo + 1) * rnd())) end,
  bool = function(_, p) return rnd() * 100 < (p or 50) end,
  table = function(_, t) return t[math.min(#t, 1 + math.floor(#t * rnd()))] end,
}
dofile('engine/game/trigger.lua')
dofile('game_constants.lua')

-- groups and game objects
local function make_group()
  local g = {objects = {}}
  function g:get_objects_by_classes(classes)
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
    for _, o in ipairs(self.objects) do if not o.dead then keep[#keep + 1] = o end end
    self.objects = keep
  end
  return g
end
GameObject = {
  init_game_object = function(self, args)
    for k, v in pairs(args or {}) do self[k] = v end
    self.x, self.y = self.x or 0, self.y or 0
    self.t = Trigger()
    self.spring = {x = 1, pull = function() end}
    if self.group then table.insert(self.group.objects, self) end
  end,
  update_game_object = function(self, dt) self.t:update(dt) end,
}
HitParticle = function() end
local sound = {play = function() end}
gold2, spawn1, spawn_mark1, spawn_mark2 = sound, sound, sound, sound
local pitches = {}
gold2 = {play = function(_, o) pitches[#pitches + 1] = o.pitch end}
Helper = {Time = {time = 0}, Unit = {teams = {}}}
LEVEL_SPAWN_POOLS = nil
dofile('spawns/levelmanager.lua')
SCALED_ENEMY_HP = function(level, base) return base end
REGULAR_ENEMY_HP, SPECIAL_ENEMY_HP = 45, 280
-- the swarmer's multiplier gives the Zergling's 35 hp (combat_stats.lua)
enemy_type_to_stats = {swarmer = {hp = 35 / 45}, tank = {hp = 0.4}, small_archer = {hp = 0.4}, pulsar = {hp = 1.92},
  mortar = {hp = 1.4}, sniper = {hp = 1}, arcspread = {hp = 1}, laser = {hp = 1.4}, roach = {hp = 1}, pulse_walker = {hp = 1}, sprayer = {hp = 1},
  dart = {hp = 0.24}, splitter = {hp = 1}, slime = {hp = 1.4}, spawner = {hp = 1},
  great_mortar = {hp = 2.94}, great_pulse_walker = {hp = 7}, great_sprayer = {hp = 4.2}}
enemy_to_round_power = {swarmer = 10, tank = 100, small_archer = 100, pulsar = 300, mortar = 200, sniper = 200}
dofile('prestige/prestige.lua')
dofile('spawns/spawnmanager.lua')
dofile('prestige/core_particle.lua')

-- enemies: plain tables that appear where they are sent and die when told
local arena
local sent = {}
Spawn_Enemy = function(a, type, location, offset, heading, extra)
  local swarmer = type == 'swarmer'
  local e = {is_enemy = true, type = type, class = swarmer and 'regular_enemy' or (type:find('^great_') and 'miniboss') or 'special_enemy', x = location.x, y = location.y,
    -- hp as the game scales it (SCALED_ENEMY_HP is wrapped by prestige.lua)
    max_hp = swarmer and SCALED_ENEMY_HP(a.level, REGULAR_ENEMY_HP) * enemy_type_to_stats.swarmer.hp or SCALED_ENEMY_HP(a.level, SPECIAL_ENEMY_HP) * enemy_type_to_stats[type].hp * PRESTIGE_SPECIAL_HP}
  function e:die()
    if self.dead then return end
    self.dead = true
    a.spawn_manager:on_enemy_removed(self)
    Spawn_Core_Drops(self)
  end
  for k, v in pairs(extra or {}) do e[k] = v end
  e.path_heading, e.sent_at = heading, frame / 60
  e.hp = e.max_hp
  e.spawn_x, e.spawn_y = e.x, e.y
  -- one that starts off screen walks straight on to it (and stops there)
  function e:update(dt)
    if self.x < 0 then self.x = math.min(self.x + 50 * dt, 1) elseif self.x > gw then self.x = math.max(self.x - 50 * dt, gw - 1) end
    if self.y < 0 then self.y = math.min(self.y + 50 * dt, 1) elseif self.y > gh then self.y = math.max(self.y - 50 * dt, gh - 1) end
  end
  table.insert(a.main.objects, e)
  sent[#sent + 1] = e
  return e
end
Get_Offscreen_Spawn_Point = function() return {x = -20, y = 135} end
Get_Random_Offscreen_Point = function() return {x = 500, y = 135} end
Compute_Shared_Path_Heading = function() return nil end

local function check(cond, msg) if not cond then error('FAILED: ' .. msg, 3) end end
local passed = 0
local real_check = check
check = function(c, m) real_check(c, m); passed = passed + 1 end

-- the party: one troop standing still in the middle
local troop = {x = 240, y = 135}
Helper.Unit.teams = {{troops = {troop}}}

local completed = 0
local function new_arena(level)
  local a = {level = level, offset_x = 0, offset_y = 0, t = Trigger(), main = make_group(), effects = make_group(),
    spawn_epoch = 0, wave_cores = 0,
    level_list = {[level] = {spawn_config = LEVEL_SPAWN_POOLS[level]}}}
  function a:wave_complete() completed = completed + 1 end
  function a:init_spawn_manager() self.spawn_manager = SpawnManager(self) end
  return a
end
main = {current = {enemies = {'enemy'}}}
frame = 0
local function tick(dt)
  frame = frame + 1
  arena.t:update(dt)
  arena.spawn_manager:update(dt)
  arena.main:update(dt)
  arena.effects:update(dt)
end
local function alive(type)
  local n = 0
  for _, e in ipairs(arena.main.objects) do if not e.dead and (not type or e.type == type) then n = n + 1 end end
  return n
end
local function particles() return #arena.effects:get_objects_by_class(CoreParticle) end
local function read_file(path)
  local f = assert(io.open(path, 'rb'))
  local t = f:read('*a')
  f:close()
  return t
end
-- kill one enemy where the troop stands, so its cores are picked up
local function kill_one(type)
  for _, e in ipairs(arena.main.objects) do
    if not e.dead and (not type or e.type == type) then
      e.x, e.y = troop.x + 6, troop.y
      e:die()
      return e
    end
  end
end

-- wave 1 of authored level 2 (place 2: swarmers, the pulsar and a tank)
Prestige.set_position(2, 1)
arena = new_arena(2)
main.current.current_arena = arena
arena:init_spawn_manager()
local sm = arena.spawn_manager
check(sm.core_quota == 20 and arena.wave_cores == 0 and sm:level_progress() == 0, 'wave 1 asks for 20 cores')
sm.timer = 0.5
sm:change_state('entry_delay')
for _ = 1, 20 do tick(1/60) end
check(sm.state == 'entry_delay' and sm.wave_scale == 1, 'wave 1 waits, at scale 1')
for _ = 1, 20 do tick(1/60) end
check(sm.state == 'spawning', 'then the wave is fought')

-- ten seconds unopposed: the swarm fills to its cap and no further
for _ = 1, 600 do tick(1/60) end
check(sm:swarm_setpoint() == 5 and sm:slot_cap('pulsar') == 1, 'level 2 wave 1: 5 swarmers, one pulsar')
check(alive('swarmer') == 5, '5 swarmers are alive (' .. alive('swarmer') .. ')')
check(alive('pulsar') == 1 and alive('tank') == 1 and alive('small_archer') == 0, 'one pulsar, one tank, and no small archers on level 2')
-- the number alive does not climb while the wave is fought
for _ = 1, 60 * 120 do tick(1/60) end
check(alive('swarmer') == 5 and alive('pulsar') == 1 and sm:swarm_setpoint() == 5, 'two minutes later: still 5 and one (' .. alive('swarmer') .. ')')
check(particles() == 0, 'nothing has dropped')

-- killing: each swarmer drops a core, the troop picks it up, the pitch climbs
local e = kill_one('swarmer')
check(particles() == 1 and e.core_dropped, 'a swarmer drops a core')
for _ = 1, 30 do tick(1/60) end
check(arena.wave_cores == 1 and particles() == 0 and #pitches == 1 and math.abs(pitches[1] - Prestige.pickup_pitch(1, 20)) < 0.05, 'the troop picks it up, with its sound')
local far = {is_enemy = true, type = 'swarmer', class = 'regular_enemy', x = 30, y = 30, max_hp = 35, die = sent[1].die}
table.insert(arena.main.objects, far)
far:die()
for _ = 1, 30 do tick(1/60) end
check(particles() == 1 and arena.wave_cores == 1, 'a core out of reach stays on the floor')
kill_one('pulsar')
for _ = 1, 40 do tick(1/60) end
check(arena.wave_cores == 11, 'a pulsar drops ten: ' .. arena.wave_cores)
while arena.wave_cores < 19 do kill_one('swarmer'); tick(1/60) end
for _ = 1, 30 do tick(1/60) end
check(arena.wave_cores >= 19 and completed == 0 or completed == 1, 'the wave goes on until its quota')
while completed == 0 do kill_one('swarmer'); tick(1/60) end
check(completed == 1 and sm.state == 'finished' and sm:quota_met(), 'the quota met ends the wave')
check(arena.wave_cores >= 20 and pitches[#pitches] >= 1.7, 'the last pickups ring high')
for _ = 1, 60 do tick(1/60) end
local n = alive()
check(n > 0 and particles() >= 1, 'enemies and a stray core are left for the blast')

-- the blast: every enemy dies and drops nothing, every core goes
local done = 0
arena.spawn_epoch = arena.spawn_epoch + 1
WaveBlast{group = arena.effects, x = troop.x, y = troop.y, arena = arena, duration = 0.6, on_done = function() done = done + 1 end}
local reach_dead = false
for _ = 1, 50 do
  tick(1/60)
end
check(done == 1 and alive() == 0 and particles() == 0, 'the blast kills everything and takes every core')
for _, x in ipairs(sent) do if x.dead and x.no_core_drop then reach_dead = true end end
check(reach_dead and arena.wave_cores >= 20, 'the enemies it killed are flagged to drop nothing')

-- the next wave in the same arena: a new quota, a few more enemies
do
  local d = sm.spawn_director
  -- an enemy sent just before the blast is not let in afterwards
  local count = #sent
  local epoch = arena.spawn_epoch
  arena.spawn_epoch = epoch - 1
  sm:director_spawn('swarmer', 3, false)
  arena.spawn_epoch = epoch
  for _ = 1, 120 do tick(1/60) end
  check(#sent == count and alive() == 0, 'enemies on their way when the blast goes off never arrive')
end
Prestige.wave_cleared({level = 2})
Prestige.set_position(2, Prestige.run.wave)
arena.wave_cores = 0
arena:init_spawn_manager()
sm = arena.spawn_manager
check(sm.core_quota == 28 and sm:quota_met() == false, 'wave 2 asks for 28')
sm.timer = PRESTIGE_WAVE_START_DELAY
sm:change_state('entry_delay')
for _ = 1, math.floor(PRESTIGE_WAVE_START_DELAY * 60) - 2 do tick(1/60) end
check(sm.state == 'entry_delay' and math.abs(sm.wave_scale - 1.15) < 1e-9 and PRESTIGE_WAVE_START_DELAY == 0.4, 'wave 2 waits through the short beat, at scale 1.15')
for _ = 1, 600 do tick(1/60) end
check(sm.state == 'spawning' and alive('swarmer') == 6 and alive('pulsar') == 1, 'the next wave comes: 6 swarmers and one pulsar (' .. alive('swarmer') .. ')')
check(Prestige.hp_mult(2, 2) == Prestige.hp_mult(2, 1) and Prestige.wave == 2, 'its enemies as tough as before')
for _ = 1, 60 * 120 do tick(1/60) end
check(alive('swarmer') == 6 and alive('pulsar') == 1, 'and as many two minutes later')

-- the last wave: one more again
Prestige.wave_cleared({level = 2})
Prestige.set_position(2, Prestige.run.wave)
sm:change_state('finished')
arena.spawn_epoch = arena.spawn_epoch + 1
WaveBlast{group = arena.effects, x = troop.x, y = troop.y, arena = arena, duration = 0.6}
for _ = 1, 60 do tick(1/60) end
check(alive() == 0, 'the blast clears wave 2')
arena.wave_cores = 0
arena:init_spawn_manager()
sm = arena.spawn_manager
sm.timer = 0
sm:change_state('entry_delay')
for _ = 1, 600 do tick(1/60) end
check(sm.core_quota == 36 and alive('swarmer') == 7 and alive('pulsar') == 2 and alive('tank') == 2 and sm:slot_cap('pulsar') == 2, 'wave 3 (the last): 36 cores, 7 swarmers, two pulsars and two tanks (' .. alive('swarmer') .. ')')

-- never past the overall cap, however big the wave
sm.wave_scale = 1000
for _ = 1, 1200 do tick(1/60) end
check(alive() <= PRESTIGE_MAX_ALIVE and alive() >= PRESTIGE_MAX_ALIVE - 10, 'never more than ' .. PRESTIGE_MAX_ALIVE .. ' alive: ' .. alive())

-- place 1: the first level, a thin swarm, a small archer and a tank
do
  Prestige.new_run(1)
  Prestige.set_position(1, 1)
  arena = new_arena(1)
  main.current.current_arena = arena
  arena:init_spawn_manager()
  sm = arena.spawn_manager
  sm.timer = 0
  sm:change_state('entry_delay')
  for _ = 1, 600 do tick(1/60) end
  check(alive('small_archer') == 1 and alive('swarmer') == 4 and alive('tank') == 1, 'place 1 wave 1: one small archer, 4 swarmers and a tank (' .. alive('small_archer') .. ', ' .. alive('swarmer') .. ')')
  local done = completed
  local kills = 0
  while completed == done and kills < 60 do
    if not kill_one('small_archer') then kill_one('swarmer') end
    kills = kills + 1
    for _ = 1, 60 do tick(1/60) end
  end
  check(completed == done + 1, 'and fills its quota in ' .. kills .. ' kills')
end

-- place 4: lasers come up out of the ground. A floor marker
-- first, nothing to hit; the laser once it has risen; a blast before then
-- cancels it
do
  Prestige.new_run(4)
  Prestige.set_position(4, 1)
  arena = new_arena(4)
  main.current.current_arena = arena
  arena:init_spawn_manager()
  sm = arena.spawn_manager
  sm.timer = 0
  sm:change_state('entry_delay')
  -- (the tank comes up on the stage too: the laser's marker is the one here)
  local function markers()
    local out = {}
    for _, mk in ipairs(arena.main:get_objects_by_class(EmergeMarker)) do if mk.enemy_type == 'laser' then out[#out + 1] = mk end end
    return out
  end
  local waited = 0
  while #markers() == 0 and waited < 600 do tick(1/60); waited = waited + 1 end
  local m = markers()[1]
  check(m and alive('laser') == 0 and sm.spawn_director.pending.laser == 1, 'a laser is coming up: pending, nothing to hit yet')
  check(math.distance(m.x, m.y, troop.x, troop.y) >= EMERGE_PLACEMENT.min_troop and m.x >= 40 and m.x <= gw - 40 and m.y >= 40 and m.y <= gh - 40,
    'away from the party, inside the arena: ' .. m.x .. ', ' .. m.y)
  for _ = 1, math.floor((EMERGE_TELEGRAPH + EMERGE_RISE) * 60) - 6 do tick(1/60) end
  check(alive('laser') == 0 and not m.dead and m:rise() > 0.5, 'still rising, still not there')
  for _ = 1, 12 do tick(1/60) end
  check(alive('laser') == 1 and m.dead and #markers() == 0, 'then the laser is up')
  local laser = nil
  for _, e in ipairs(arena.main.objects) do if e.type == 'laser' and not e.dead then laser = e end end
  check(laser.x == m.x and laser.y == m.y, 'where it rose')
  for _ = 1, 30 do tick(1/60) end
  check(sm.spawn_director.pending.laser == 0, 'no longer pending')
  local cores = arena.wave_cores
  kill_one('laser')
  for _ = 1, 40 do tick(1/60) end
  check(arena.wave_cores - cores == 7, 'a laser drops seven cores: ' .. arena.wave_cores - cores)
  -- the slot refills: another comes up; a blast cancels it before it is up
  waited = 0
  while #markers() == 0 and waited < 600 do tick(1/60); waited = waited + 1 end
  check(#markers() == 1, 'the slot refills through the ground')
  arena.spawn_epoch = arena.spawn_epoch + 1
  local pending_before = sm.pending_spawns
  tick(1/60)
  check(#markers() == 0 and sm.pending_spawns == pending_before - 1, 'a blast cancels a laser still coming up')
  for _ = 1, 30 do tick(1/60) end
  check(alive('laser') == 0, 'and it never arrives')
end

-- a one-shot special comes once a wave at its share of the quota (the
-- benched hive, put on a level number of its own here: its spawner at 25%)
do
  LEVEL_SPAWN_POOLS[99] = BENCHED_LEVEL_POOLS.hive
  Prestige.new_run(99)
  Prestige.set_position(99, 1)
  arena = new_arena(99)
  main.current.current_arena = arena
  arena:init_spawn_manager()
  sm = arena.spawn_manager
  sm.timer = 0
  sm:change_state('entry_delay')
  for _ = 1, 300 do tick(1/60) end
  check(alive('spawner') == 0 and arena.wave_cores < 5, 'no spawner before its share of the quota')
  while arena.wave_cores < 5 do kill_one('swarmer'); tick(1/60) end
  for _ = 1, 120 do tick(1/60) end
  check(alive('spawner') == 1, 'the spawner comes at 25% of the quota')
  for _ = 1, 600 do tick(1/60) end
  check(alive('spawner') == 1, 'once')
  LEVEL_SPAWN_POOLS[99] = nil
end

-- place 6's crossing packs (place 4's, with mortars): whole packs on their cadence,
-- landing together at half a swarmer's pace, under their cap, and no
-- chasing swarmers
local function crossing_alive()
  local n = 0
  for _, e in ipairs(arena.main.objects) do if not e.dead and e.director_slot == 'crossing' then n = n + 1 end end
  return n
end
do
  local packs = {}
  local real_send = Spawn_Crossing_Pack
  Spawn_Crossing_Pack = function(a, plan, pack)
    packs[#packs + 1] = {at = frame / 60, n = #plan.members, heading = plan.heading, reenter = pack.reenter, speed = pack.speed}
    return real_send(a, plan, pack)
  end
  Prestige.new_run(6)
  Prestige.set_position(6, 1)
  arena = new_arena(6)
  main.current.current_arena = arena
  arena:init_spawn_manager()
  sm = arena.spawn_manager
  sm.timer = 0
  sm:change_state('entry_delay')
  local start = frame / 60
  local most = 0
  for _ = 1, 60 * 60 do
    tick(1/60)
    most = math.max(most, crossing_alive())
  end
  check(#packs >= 2 and packs[1].at - start < 3, 'the first pack comes soon: ' .. (packs[1] and packs[1].at - start or -1))
  for i, p in ipairs(packs) do
    check(p.n >= 8 and p.n <= 12 and not p.reenter and p.speed == 0.5, 'a pack of 8 to 11 (x1.05 on level 6: 8 to 12) that leaves, at half pace: ' .. p.n)
    if i > 1 then check(p.at - packs[i - 1].at >= 6 * (1 - SPAWN_DIRECTOR_JITTER) - 1e-6, 'packs keep their cadence') end
  end
  check(most <= 34 and crossing_alive() >= 22, 'at most 34 crossing alive (33 x1.05), and the lane fills: ' .. most)
  local chasers, members, landed = 0, 0, {}
  for _, e in ipairs(sent) do
    if e.type == 'swarmer' and not e.crossing and e.sent_at and e.sent_at >= start then chasers = chasers + 1 end
    if e.crossing then
      members = members + 1
      check(e.director_slot == 'crossing' and e.path_heading and e.crossing_pack and e.speed_share == 0.5, 'a member walks its pack\'s heading at half pace')
      local t = landed[e.crossing_pack]
      check(t == nil or t == e.sent_at, 'a pack lands in one frame')
      landed[e.crossing_pack] = e.sent_at
    end
  end
  check(chasers == 0 and members == most, 'no chasing swarmers on place 6')
  check(alive('mortar') == 1 and alive('small_archer') == 1, 'and a mortar and a small archer')
  -- the lane is full: killing members makes room for the next pack
  local n = #packs
  for _ = 1, 12 do kill_one('swarmer') end
  for _ = 1, 60 * 12 do tick(1/60) end
  check(#packs > n, 'room brings the next pack')
  Spawn_Crossing_Pack = real_send
end

-- place 3: chasing packs, small archers and a tank. A pack comes only when it
-- fits whole under the packs' cap, and chasing packs never leave, so the cap
-- bounds them; they drop their cores like any swarmer
do
  Prestige.new_run(3)
  Prestige.set_position(3, 1)
  arena = new_arena(3)
  main.current.current_arena = arena
  arena:init_spawn_manager()
  sm = arena.spawn_manager
  sm.timer = 0
  sm:change_state('entry_delay')
  local start = #sent
  local done = completed
  local most = 0
  for _ = 1, 60 * 120 do tick(1/60); most = math.max(most, crossing_alive()) end
  check(alive('small_archer') == 1 and alive('tank') == 1 and crossing_alive() >= 8, 'a small archer, a tank and a pack: ' .. crossing_alive())
  check(most <= 18, 'two minutes unopposed: never more than 18 pack members (' .. most .. ')')
  for i = start + 1, #sent do
    local e = sent[i]
    if e.type == 'swarmer' then
      check(not e.crossing and e.crossing_pack and e.crossing_pack.chase and e.director_slot == 'crossing' and e.speed_share == 0.5,
        'every swarmer is a chasing pack member at half pace')
    end
  end
  local kills = 0
  while completed == done and kills < 200 do
    if not kill_one('swarmer') then if not kill_one('small_archer') then kill_one('tank') end end
    kills = kills + 1
    for _ = 1, 30 do tick(1/60) end
  end
  check(completed == done + 1 and kills <= 20, 'the packs, the archer and the tank fill wave 1 in ' .. kills .. ' kills')
end

-- place 13: tanks and arcspreads, with a thin swarm (3 alive, the least
-- PRESTIGE_SWARM_MIN gives) as its third type; place 14 the same with the
-- roach; place 17 has no swarmers (roaches, sprayers and a tank) and fills
-- its quota from its slots
do
  Prestige.new_run(13)
  Prestige.set_position(13, 1)
  arena = new_arena(13)
  main.current.current_arena = arena
  arena:init_spawn_manager()
  sm = arena.spawn_manager
  sm.timer = 0
  sm:change_state('entry_delay')
  local done = completed
  for _ = 1, 600 do tick(1/60) end
  check(alive('tank') == 3 and alive('arcspread') == 2 and alive('swarmer') == 3, 'three tanks, two arcspreads and three swarmers (x1.4 on level 13): ' .. alive('tank') .. ', ' .. alive('arcspread') .. ', ' .. alive('swarmer'))
  local kills = 0
  while completed == done and kills < 50 do
    kill_one(kills % 3 == 2 and 'arcspread' or 'tank')
    kills = kills + 1
    for _ = 1, 240 do tick(1/60) end
  end
  check(completed == done + 1 and kills <= 5, 'its refilling tanks and arcspreads fill wave 1 in ' .. kills .. ' kills')
end
for _, case in ipairs({{level = 14, swarm = 3}, {level = 17, swarm = 0}}) do
  local level = case.level
  Prestige.new_run(level)
  Prestige.set_position(level, 1)
  arena = new_arena(level)
  main.current.current_arena = arena
  arena:init_spawn_manager()
  sm = arena.spawn_manager
  sm.timer = 0
  sm:change_state('entry_delay')
  local start = #sent
  local done = completed
  for _ = 1, 600 do tick(1/60) end
  check(alive('roach') >= 2 and alive('roach') <= 3 and alive('swarmer') == case.swarm, 'place ' .. level .. ': roaches (3 alive at most, x1.45 and x1.6), ' .. case.swarm .. ' swarmers: ' .. alive('roach') .. ', ' .. alive('swarmer'))
  local kills = 0
  while completed == done and kills < 50 do
    if not kill_one('roach') then kill_one() end
    kills = kills + 1
    for _ = 1, 240 do tick(1/60) end
  end
  check(completed == done + 1 and kills <= 6, 'place ' .. level .. ': its refilling slots fill wave 1 in ' .. kills .. ' kills')
  if case.swarm == 0 then for i = start + 1, #sent do check(sent[i].type ~= 'swarmer', 'never a swarmer') end end
end

-- no quota on a boss level, and no drops
Prestige.set_position(10, 1)
arena = new_arena(10)
arena.level_list = {[10] = {}}
main.current.current_arena = arena
arena:init_spawn_manager()
check(arena.spawn_manager.core_quota == nil and arena.spawn_manager.wave_scale == nil, 'a boss level has no quota and no wave scale')
local boss = {is_enemy = true, type = 'tank', class = 'boss', x = troop.x, y = troop.y, max_hp = 1e5, die = sent[1].die}
table.insert(arena.main.objects, boss)
boss:die()
check(particles() == 0, 'and drops nothing')

-- the HUD: the core bar and its count, and nothing else beside it
do
  local circles, prints = 0, {}
  graphics = {
    push = function() end, pop = function() end,
    rectangle = function() end,
    circle = function() circles = circles + 1 end,
    print_centered = function(t) prints[#prints + 1] = t end,
  }
  Rectangle = function(x, y, w, h) return {x = x, y = y, w = w, h = h} end
  local function ramp() return setmetatable({}, {__index = function() return Color(0.5, 0.5, 0.5, 1) end}) end
  bg, fg, yellow = ramp(), ramp(), ramp()
  pixul_font = {get_text_width = function(_, t) return #t * 4 end, h = 8}
  dofile('ui/progress_bar.lua')
  Prestige.set_position(1, 1)
  arena = new_arena(1)
  arena.ui = make_group()
  main.current.current_arena = arena
  arena:init_spawn_manager()
  arena.wave_cores = 7
  local bar = ProgressBar{group = arena.ui, parent = arena, w = 240, h = 5, x = 240, y = 13, progress = 0, waves_power = {1}, cores = true}
  bar:update(1/60)
  bar:draw()
  check(circles == 0 and #prints == 0, 'the core bar shows no count beside it, and no circle')
  local hud = Wave_Hud(arena.spawn_manager, arena)
  check(hud.mode == 'cores' and hud.text == '7/20' and math.abs(hud.share - 0.35) < 1e-9, 'its pure part: the count and the share')
  check(Miniboss_Hp_Share(50, 200, false) == 0.25 and Miniboss_Hp_Share(nil, nil, false) == 1 and Miniboss_Hp_Share(200, 200, true) == 0 and Miniboss_Hp_Share(-5, 200, false) == 0, 'a miniboss\'s bar: its hp left, full before it comes, empty once killed')
end

-- a miniboss wave: level 5's last wave is won by killing the Great Mortar.
-- No quota and no cores; in place of the level's spawning, its escort: three
-- loose swarmers, refilled as they die; neither cores nor ordinary kills end
-- it; the miniboss's death does, and clears the level.
do
  local prints = {}
  graphics.print_centered = function(t) prints[#prints + 1] = t end
  state.prestige = nil
  Prestige.new_run(5)
  Prestige.wave_cleared({level = 5})
  Prestige.wave_cleared({level = 5})
  check(Prestige.run.wave == 3 and not Prestige.cleared(5), 'waves 1 and 2 of level 5 are core waves, as ever')
  Prestige.set_position(5, 3)
  arena = new_arena(5)
  arena.ui = make_group()
  local announced
  function arena:announce_miniboss(name) announced = name end
  main.current.current_arena = arena
  arena:init_spawn_manager()
  sm = arena.spawn_manager
  check(sm.wave_mode and sm.core_quota == nil and sm.miniboss and sm.miniboss.type == 'great_mortar' and not sm:quota_met(), 'wave 3: no quota, a miniboss')
  check(sm.escort and sm.escort.swarmer == 3 and sm:swarm_setpoint() == 3 and sm.spawn_director.setpoints.mortar == nil and not sm.spawn_director.crossing, 'its escort in place of the level: 3 swarmers, no mortars')
  local bar = ProgressBar{group = arena.ui, parent = arena, w = 240, h = 5, x = 240, y = 13, progress = 0, waves_power = {1}, cores = true}
  sm.timer = PRESTIGE_WAVE_START_DELAY
  sm:change_state('entry_delay')
  local done = completed
  for _ = 1, 60 do tick(1/60) end
  check(announced == 'Great Mortar' and sm.miniboss_sent and alive('great_mortar') == 0, 'the miniboss is announced as the wave starts, and on its way')
  bar:update(1/60)
  check(bar.hud.mode == 'miniboss' and bar.hud.share == 1, 'the bar is full before it comes')
  for _ = 1, 60 * 6 do tick(1/60) end
  local boss = sm.miniboss_unit
  check(alive('great_mortar') == 1 and boss and boss.wave_miniboss and boss.class == 'miniboss', 'the Great Mortar has come')
  check(boss.x >= 60 and boss.x <= gw - 60 and boss.y >= 60 and boss.y <= gh - 60, 'up on the stage, not in from off screen: ' .. boss.x .. ', ' .. boss.y)
  check(alive('swarmer') == 3 and alive('mortar') == 0, 'with its escort alone: ' .. alive('swarmer') .. ' swarmers, ' .. alive('mortar') .. ' mortars')
  for _ = 1, 60 * 30 do tick(1/60) end
  check(alive('swarmer') == 3 and alive() == 4, 'and never more, half a minute on')
  -- the HUD: its name where the count was, its hp draining
  boss.hp = boss.max_hp * 0.4
  for _ = 1, 30 do bar:update(1/60) end
  prints = {}
  bar:draw()
  check(bar.hud.text == 'Great Mortar' and math.abs(bar.hud.share - 0.4) < 1e-9 and math.abs(bar.segments[1].progress - 0.4) < 0.02 and prints[1] == 'Great Mortar', 'the bar is its hp, with its name')
  check(math.abs(sm:level_progress() - 0.6) < 1e-9, 'and the wave\'s progress is the hp it has lost')
  -- killing ordinary enemies: no cores, the wave goes on, they come back
  for _ = 1, 20 do
    kill_one('swarmer')
    for _ = 1, 20 do tick(1/60) end
  end
  check(completed == done and particles() == 0 and arena.wave_cores == 0, 'ordinary kills drop no cores and do not end it')
  for _ = 1, 60 * 6 do tick(1/60) end
  check(alive('swarmer') == 3 and alive('mortar') == 0, 'and the escort refills, to three')
  arena.wave_cores = 999
  for _ = 1, 10 do tick(1/60) end
  check(completed == done and sm.state == 'spawning', 'cores (if any) do not end it either')
  -- the kill ends it, with the blast, and clears the level
  for _, e in ipairs(arena.main.objects) do if e == boss then e.x, e.y = troop.x, troop.y end end
  boss:die()
  check(particles() == 0, 'the miniboss drops no cores')
  tick(1/60)
  check(completed == done + 1 and sm.state == 'finished' and sm:quota_met(), 'its death ends the wave (the arena\'s blast)')
  local award = Prestige.wave_cleared({level = 5})
  check(award.level_done and Prestige.cleared(5) and Prestige.level_state(6) == 'open', 'and clears the level')
  for _ = 1, 120 do tick(1/60) end
  check(sm.state == 'finished', 'nothing more after it')
end

-- level 15's miniboss wave: no loose swarmers in the level, but the escort
-- brings three; no packs, no sprayers beside the Great Sprayer
do
  local function crossing_alive()
    local n = 0
    for _, e in ipairs(arena.main.objects) do if not e.dead and e.director_slot == 'crossing' then n = n + 1 end end
    return n
  end
  Prestige.new_run(15)
  Prestige.set_position(15, 3)
  arena = new_arena(15)
  main.current.current_arena = arena
  arena:init_spawn_manager()
  sm = arena.spawn_manager
  check(sm.miniboss and sm.miniboss.type == 'great_sprayer' and sm:swarm_setpoint() == 3 and not sm.spawn_director.crossing, 'level 15 wave 3: the escort, no packs')
  sm.timer = 0
  sm:change_state('entry_delay')
  for _ = 1, 60 * 40 do tick(1/60) end
  check(alive('great_sprayer') == 1 and alive('sprayer') == 0 and crossing_alive() == 0 and alive('swarmer') == 3 and alive() == 4,
    'the Great Sprayer, three loose swarmers, nothing else: ' .. alive() .. ' alive, ' .. crossing_alive() .. ' in packs')
  for _, e in ipairs(arena.main.objects) do
    if not e.dead and e.type == 'swarmer' then check(not e.crossing_pack and not e.crossing, 'the escort are loose swarmers') end
  end
end

-- waves 1 and 2 of the miniboss levels are as they were
do
  for _, level in ipairs({5, 15}) do
    for wave = 1, 2 do
      Prestige.new_run(level)
      Prestige.set_position(level, wave)
      arena = new_arena(level)
      main.current.current_arena = arena
      arena:init_spawn_manager()
      sm = arena.spawn_manager
      local d = sm.spawn_director
      check(sm.miniboss == nil and sm.escort == nil and sm.core_quota == 20 + 8 * (wave - 1), 'level ' .. level .. ' wave ' .. wave .. ': its quota, no miniboss')
      if level == 5 then
        check(d.setpoints.mortar and sm:slot_cap('mortar') == 1 and sm:swarm_setpoint() == (wave == 1 and 4 or 5) and not d.crossing, 'level 5 wave ' .. wave .. ': swarmers and a mortar, as ever')
      else
        check(d.setpoints.sprayer and sm:slot_cap('sprayer') == 2 and d.crossing and d.crossing.mode == 'chase' and not d.setpoints.swarmer, 'level 15 wave ' .. wave .. ': chasing packs and two sprayers (x1.5), as ever')
      end
    end
  end
end

-- a miniboss alone: escort = {}
do
  local m = PRESTIGE_MINIBOSS_WAVES[5]
  m.escort = {}
  Prestige.new_run(5)
  Prestige.set_position(5, 3)
  arena = new_arena(5)
  main.current.current_arena = arena
  arena:init_spawn_manager()
  sm = arena.spawn_manager
  sm.timer = 0
  sm:change_state('entry_delay')
  for _ = 1, 60 * 20 do tick(1/60) end
  check(alive() == 1 and alive('great_mortar') == 1, 'escort = {}: the miniboss alone (' .. alive() .. ')')
  m.escort = nil
  check(Prestige.miniboss_escort(m) == PRESTIGE_MINIBOSS_ESCORT and PRESTIGE_MINIBOSS_ESCORT.swarmer == 3, 'with none, the default: three swarmers')
end

-- who comes from where: swarmers (loose and in packs) walk in from off
-- screen; every other type the levels send (the tank too) comes up on the
-- stage
do
  local sent_types = {}
  for _, cfg in pairs(LEVEL_SPAWN_POOLS) do for t in pairs(Level_Uses(cfg)) do sent_types[t] = true end end
  for _, cfg in pairs(BENCHED_LEVEL_POOLS) do for t in pairs(Level_Uses(cfg)) do sent_types[t] = true end end
  for t in pairs(sent_types) do
    local walks = t == 'swarmer' or t == 'swarmer_pack' or t == 'crossing_pack'
    local style = Enemy_Spawn_Style((t == 'swarmer_pack' or t == 'crossing_pack') and 'swarmer' or t)
    check((style == nil) == walks, t .. (walks and ' walks in' or ' comes up on the stage'))
  end
  check(Enemy_Spawn_Style('hunter_swarmer') == nil and Enemy_Spawn_Style('stompy') == nil and Enemy_Spawn_Style('dragon') == nil and Enemy_Spawn_Style('critter') == nil, 'summoned swarmers and bosses keep their own arrival')
  check(Enemy_Spawn_Delay('mortar') == EMERGE_TELEGRAPH + EMERGE_RISE and Enemy_Spawn_Delay('tank') == EMERGE_TELEGRAPH + EMERGE_RISE and Enemy_Spawn_Delay('swarmer') == WAVE_SPAWN_WARNING_TIME, 'the pending count waits for each')
end

-- the caps per wave are as they were, with the specials coming up on the
-- stage: inside the margins, clear of the troop, settled before they act
for _, level in ipairs({1, 2, 3, 4, 5, 9, 11, 12, 13, 14, 15, 17, 19}) do
  for wave = 1, 3 do
    Prestige.new_run(level)
    Prestige.set_position(level, wave)
    arena = new_arena(level)
    main.current.current_arena = arena
    arena:init_spawn_manager()
    sm = arena.spawn_manager
    sm.timer = 0
    sm:change_state('entry_delay')
    local first = #sent + 1
    for _ = 1, 60 * 30 do tick(1/60) end
    local d = sm.spawn_director
    local s = Prestige.wave_scale(level, wave)
    for slot, sp in pairs(d.setpoints) do
      local want = slot == 'swarmer' and Prestige.swarm_cap(sp, s) or Prestige.wave_slot_cap(level, wave, sp)
      check(alive(slot) == want, 'level ' .. level .. ' wave ' .. wave .. ': ' .. want .. ' ' .. slot .. ' alive, got ' .. alive(slot))
    end
    for i = first, #sent do
      local e = sent[i]
      if Enemy_Spawn_Style(e.type) == 'emerge' then
        local R = EMERGE_PLACEMENT
        check(e.emerged and e.x >= R.margin and e.x <= gw - R.margin and e.y >= R.margin and e.y <= gh - R.margin, e.type .. ' came up inside the arena')
        check(math.distance(e.x, e.y, troop.x, troop.y) >= R.min_troop, e.type .. ' came up clear of the troop')
      else
        check(not e.emerged and (e.spawn_x < 0 or e.spawn_x > gw or e.spawn_y < 0 or e.spawn_y > gh), e.type .. ' walked in from off screen')
      end
    end
  end
end

-- a blast cancels every telegraph still showing: nothing comes of them
do
  Prestige.new_run(13)
  Prestige.set_position(13, 1)
  arena = new_arena(13)
  main.current.current_arena = arena
  arena:init_spawn_manager()
  sm = arena.spawn_manager
  sm.timer = 0
  sm:change_state('entry_delay')
  local function markers() return arena.main:get_objects_by_class(EmergeMarker) end
  local function arc_marker()
    for _, mk in ipairs(markers()) do if mk.enemy_type == 'arcspread' then return mk end end
  end
  local waited = 0
  while not arc_marker() and waited < 600 do tick(1/60); waited = waited + 1 end
  local m = arc_marker()
  check(m and m.enemy_type == 'arcspread' and alive('arcspread') == 0, 'an arcspread is coming up')
  check(m.rs == Emerge_Radius('arcspread') and m.color, 'under a telegraph of its size and colour')
  local pending, n_markers = sm.pending_spawns, #markers()
  arena.spawn_epoch = arena.spawn_epoch + 1
  tick(1/60)
  check(#markers() == 0 and sm.pending_spawns == pending - n_markers, 'the blast cancels it (and every other telegraph)')
  local count = #sent
  for _ = 1, 120 do tick(1/60) end
  local came = false
  for i = count + 1, #sent do if sent[i].x == m.x and sent[i].y == m.y then came = true end end
  check(not came, 'and it never comes (the slot may refill elsewhere)')
end

-- the same wave on a level with no miniboss uses its quota
do
  Prestige.new_run(4)
  Prestige.set_position(4, 3)
  arena = new_arena(4)
  main.current.current_arena = arena
  arena:init_spawn_manager()
  sm = arena.spawn_manager
  check(sm.core_quota == 36 and sm.miniboss == nil and sm.wave_mode, 'level 4 wave 3: a quota of 36, no miniboss')
  sm.timer = 0
  sm:change_state('entry_delay')
  for _ = 1, 600 do tick(1/60) end
  check(not sm.miniboss_sent and alive('great_mortar') == 0, 'and nothing of the kind comes')
end

-- a pulsar (level 2) and a tank (level 4) come up on the stage: killed, the
-- slot refills through a telegraph (pending while it shows), and never two
-- at once
for _, case in ipairs({{level = 2, type = 'pulsar'}, {level = 4, type = 'tank'}}) do
  local t = case.type
  Prestige.new_run(case.level)
  Prestige.set_position(case.level, 1)
  arena = new_arena(case.level)
  main.current.current_arena = arena
  arena:init_spawn_manager()
  sm = arena.spawn_manager
  sm.timer = 0
  sm:change_state('entry_delay')
  local function type_markers()
    local n = 0
    for _, mk in ipairs(arena.main:get_objects_by_class(EmergeMarker)) do if mk.enemy_type == t then n = n + 1 end end
    return n
  end
  local most = 0
  for _ = 1, 600 do tick(1/60); most = math.max(most, alive(t) + type_markers()) end
  check(alive(t) == 1 and most == 1, 'level ' .. case.level .. ': one ' .. t .. ', up on the stage')
  local first = #sent + 1
  kill_one(t)
  local seen_marker, pending_ok = false, true
  for _ = 1, 60 * 20 do
    tick(1/60)
    local m = type_markers()
    if m > 0 then
      seen_marker = true
      if (sm.spawn_director.pending[t] or 0) < 1 then pending_ok = false end
    end
    most = math.max(most, alive(t) + m)
  end
  check(seen_marker and pending_ok and alive(t) == 1 and most == 1, 'the ' .. t .. ' slot refills through a telegraph, counted as pending, one at a time')
  for i = first, #sent do
    if sent[i].type == t then check(sent[i].emerged and sent[i].spawn_x >= 0 and sent[i].spawn_x <= gw, 'the new ' .. t .. ' rose on the stage') end
  end
end

-- cores are XP: each one picked up pays its value times the level's
-- multiplier at once, and nothing is saved per core; the wave's end saves
-- once, and restores the party (combat_level.lua)
do
  local saves = 0
  local real_system = system
  system = {save_state = function() saves = saves + 1 end, save_run = function() saves = saves + 1 end}
  state.prestige = nil
  Prestige.new_run(2)
  Prestige.set_position(2, 1)
  Prestige.start_level()
  arena = new_arena(2)
  main.current.current_arena = arena
  arena:init_spawn_manager()
  sm = arena.spawn_manager
  sm.timer = 0
  sm:change_state('entry_delay')
  for _ = 1, 600 do tick(1/60) end
  check(alive('pulsar') == 1 and alive('swarmer') >= 1, 'level 2: a pulsar and swarmers')
  local xp_before = Prestige.xp()
  kill_one('swarmer')
  kill_one('pulsar')
  for _ = 1, 40 do tick(1/60) end
  check(arena.wave_cores == 11 and math.abs(Prestige.xp() - xp_before - 11 * Prestige.xp_mult(2)) < 1e-6 and saves == 0,
    'a swarmer\'s core and a pulsar\'s ten paid XP at once, and nothing was saved')
  while completed == 0 or sm.state ~= 'finished' do kill_one('swarmer'); tick(1/60) end
  Prestige.wave_cleared({level = 2})
  check(saves == 1, 'the wave\'s end saves the XP, once')
  check(read_file('level_classes/combat_level.lua'):find('main.current:restore_party()', 1, true), 'and the wave\'s end restores the party')
  system = real_system
end

-- the stagger: a wave with more specials than its opening (3 on levels
-- 1-10, 4 from 11) sends that many at its start, then two at a time every
-- PRESTIGE_SPECIAL_STAGGER s, spread over the types; a death during the
-- stagger is refilled without releasing the rest early; a wave with no more
-- than its opening sends them all at once
check(PRESTIGE_SPECIAL_OPENING.early == 3 and PRESTIGE_SPECIAL_OPENING.late == 4 and PRESTIGE_SPECIAL_OPENING.from == 11
  and PRESTIGE_SPECIAL_STAGGER == 3 and PRESTIGE_SPECIAL_BATCH == 2, 'three at the start (four from level 11), then two every 3 s')
check(Prestige.special_opening(9) == 3 and Prestige.special_opening(11) == 4 and Prestige.special_released(9, 7, 0) == 3
  and Prestige.special_released(9, 7, 3) == 5 and Prestige.special_released(9, 7, 6) == 7 and Prestige.special_released(19, 10, 9) == 10
  and Prestige.special_full_time(19, 10) == 9 and Prestige.special_full_time(2, 2) == 0, 'the release arithmetic')
for _, case in ipairs({{level = 9, wave = 3, total = 7, opening = 3}, {level = 19, wave = 3, total = 10, opening = 4}, {level = 2, wave = 1, total = 2, opening = 2}}) do
  Prestige.new_run(case.level)
  Prestige.set_position(case.level, case.wave)
  arena = new_arena(case.level)
  main.current.current_arena = arena
  arena:init_spawn_manager()
  sm = arena.spawn_manager
  sm.timer = 0
  sm:change_state('entry_delay')
  local where = 'level ' .. case.level .. ' wave ' .. case.wave
  -- the specials alive or coming up, by type
  local function specials()
    local n, by = 0, {}
    for _, e in ipairs(arena.main.objects) do
      if not e.dead and e.is_enemy and e.type ~= 'swarmer' then n = n + 1; by[e.type] = (by[e.type] or 0) + 1 end
    end
    for _, mk in ipairs(arena.main:get_objects_by_class(EmergeMarker)) do
      if not mk.dead then n = n + 1; by[mk.enemy_type] = (by[mk.enemy_type] or 0) + 1 end
    end
    return n, by
  end
  local function types(by) local k = 0; for _ in pairs(by) do k = k + 1 end; return k end
  -- (alive and telegraphing; the pending count outlives a telegraph by
  -- 0.15 s, so it is not used here)
  local function caps_ok()
    local _, by = specials()
    for slot, n in pairs(by) do
      if n > sm:slot_cap(slot) then return false end
    end
    return true
  end
  local grace = SPAWN_DIRECTOR_OPENING_GRACE
  local function run_to(t)
    local ok = true
    while (sm.spawning_elapsed or 0) < t do tick(1/60); ok = ok and caps_ok() end
    return ok
  end
  local all_types = 0
  for slot in pairs(sm.spawn_director.setpoints) do if slot ~= 'swarmer' then all_types = all_types + 1 end end
  local ok = run_to(grace + 2.7)
  local n, by = specials()
  check(n == case.opening and ok, where .. ': ' .. case.opening .. ' specials at the start (' .. n .. ')')
  check(types(by) == math.min(all_types, case.opening), where .. ': every type in the opening (' .. types(by) .. ')')
  check(sm.special_total == case.total, where .. ': ' .. case.total .. ' in all')
  if case.total > case.opening then
    -- a kill during the stagger is refilled, and nothing more comes early
    kill_one(next(by))
    run_to(grace + 2.95)
    check((specials()) <= case.opening, where .. ': a death is refilled, not more')
    local t, last_by = PRESTIGE_SPECIAL_STAGGER, by
    while true do
      local before = specials()
      ok = run_to(grace + t + 2.5)
      local now, now_by = specials()
      local want = Prestige.special_released(case.level, case.total, t)
      check(now == want and ok, where .. ': ' .. want .. ' out ' .. t .. ' s after the opening (' .. now .. ')')
      -- the batch: two of different types where the caps allow
      local added = {}
      for k, v in pairs(now_by) do if v > (last_by[k] or 0) then added[#added + 1] = k end end
      if now - before == 2 then check(#added == 2, where .. ': a batch of two different types') end
      last_by = now_by
      if now >= case.total then break end
      t = t + PRESTIGE_SPECIAL_STAGGER
    end
    check(t == Prestige.special_full_time(case.level, case.total), where .. ': all out by ' .. t .. ' s after the opening')
  end
  run_to(grace + 12)
  check((specials()) == case.total and caps_ok(), where .. ': at the caps, and never over them')
end

print('wave_flow: ' .. passed .. ' checks passed')
