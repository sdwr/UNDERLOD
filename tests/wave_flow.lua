-- The waves of a level, played in one arena, with the engine stubbed out:
-- the core quota, drops and pickups, the caps each wave sets, the one-shot
-- specials, and the end-of-wave blast.   lua tests/wave_flow.lua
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
  mortar = {hp = 1.4}, sniper = {hp = 1}, laser = {hp = 1.4}, roach = {hp = 1}, pulse_walker = {hp = 1},
  dart = {hp = 0.24}, splitter = {hp = 1}, slime = {hp = 1.4}, spawner = {hp = 1}}
enemy_to_round_power = {swarmer = 10, tank = 100, small_archer = 100, pulsar = 300, mortar = 200, sniper = 200}
dofile('prestige/prestige.lua')
dofile('spawns/spawnmanager.lua')
dofile('prestige/core_particle.lua')

-- enemies: plain tables that appear where they are sent and die when told
local arena
local sent = {}
Spawn_Enemy = function(a, type, location, offset, heading, extra)
  local swarmer = type == 'swarmer'
  local e = {is_enemy = true, type = type, class = swarmer and 'regular_enemy' or 'special_enemy', x = location.x, y = location.y,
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
  table.insert(a.main.objects, e)
  sent[#sent + 1] = e
end
Get_Offscreen_Spawn_Point = function() return {x = -20, y = 135} end
Get_Random_Offscreen_Point = function() return {x = 500, y = 135} end
Compute_Shared_Path_Heading = function() return nil end

local function check(cond, msg) if not cond then error('FAILED: ' .. msg, 2) end end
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

-- wave 1 of level 1
Prestige.set_position(1, 1)
arena = new_arena(1)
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
check(sm:swarm_setpoint() == 5 and sm:slot_cap('tank') == 1, 'level 1 wave 1: 5 swarmers, one tank')
check(alive('swarmer') == 5, '5 swarmers are alive (' .. alive('swarmer') .. ')')
check(alive('tank') == 1 and alive('small_archer') == 0, 'one tank, and no small archers on level 1')
-- the number alive does not climb while the wave is fought
for _ = 1, 60 * 120 do tick(1/60) end
check(alive('swarmer') == 5 and alive('tank') == 1 and sm:swarm_setpoint() == 5, 'two minutes later: still 5 and one (' .. alive('swarmer') .. ')')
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
kill_one('tank')
for _ = 1, 40 do tick(1/60) end
check(arena.wave_cores == 6, 'a tank drops five: ' .. arena.wave_cores)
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
Prestige.wave_cleared({level = 1})
Prestige.set_position(1, Prestige.run.wave)
arena.wave_cores = 0
arena:init_spawn_manager()
sm = arena.spawn_manager
check(sm.core_quota == 28 and sm:quota_met() == false, 'wave 2 asks for 28')
sm.timer = PRESTIGE_WAVE_START_DELAY
sm:change_state('entry_delay')
for _ = 1, 60 do tick(1/60) end
check(sm.state == 'entry_delay' and math.abs(sm.wave_scale - 1.15) < 1e-9, 'wave 2 waits through the beat, at scale 1.15')
for _ = 1, 600 do tick(1/60) end
check(sm.state == 'spawning' and alive('swarmer') == 6 and alive('tank') == 1, 'the next wave comes: 6 swarmers and one tank (' .. alive('swarmer') .. ')')
check(Prestige.hp_mult(1, 2) == Prestige.hp_mult(1, 1) and Prestige.wave == 2, 'its enemies as tough as before')
for _ = 1, 60 * 120 do tick(1/60) end
check(alive('swarmer') == 6 and alive('tank') == 1, 'and as many two minutes later')

-- the last wave: one more again
Prestige.wave_cleared({level = 1})
Prestige.set_position(1, Prestige.run.wave)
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
check(sm.core_quota == 36 and alive('swarmer') == 7 and alive('tank') == 1, 'wave 3: 36 cores, 7 swarmers and one tank (' .. alive('swarmer') .. ')')

-- never past the overall cap, however big the wave
sm.wave_scale = 1000
for _ = 1, 1200 do tick(1/60) end
check(alive() <= PRESTIGE_MAX_ALIVE and alive() >= PRESTIGE_MAX_ALIVE - 10, 'never more than ' .. PRESTIGE_MAX_ALIVE .. ' alive: ' .. alive())

-- level 2's pulsar comes once a wave, at its share of the quota
Prestige.new_run(2)
Prestige.set_position(2, 1)
arena = new_arena(2)
main.current.current_arena = arena
arena:init_spawn_manager()
sm = arena.spawn_manager
sm.timer = 0
sm:change_state('entry_delay')
for _ = 1, 300 do tick(1/60) end
check(alive('pulsar') == 0, 'no pulsar before its share of the quota')
while arena.wave_cores < 6 do kill_one('swarmer'); tick(1/60) end
for _ = 1, 120 do tick(1/60) end
check(alive('pulsar') == 1, 'the pulsar comes at 30% of the quota')
for _ = 1, 600 do tick(1/60) end
check(alive('pulsar') == 1, 'once')

-- level 3's crossing packs: whole packs on their cadence, under their cap,
-- and no chasing swarmers
do
  local packs = {}
  local real_send = Spawn_Crossing_Pack
  Spawn_Crossing_Pack = function(a, plan, pack)
    packs[#packs + 1] = {at = frame / 60, n = #plan.members, heading = plan.heading, reenter = pack.reenter}
    return real_send(a, plan, pack)
  end
  Prestige.new_run(3)
  Prestige.set_position(3, 1)
  arena = new_arena(3)
  main.current.current_arena = arena
  arena:init_spawn_manager()
  sm = arena.spawn_manager
  sm.timer = 0
  sm:change_state('entry_delay')
  local start = frame / 60
  local most = 0
  local function crossing_alive()
    local n = 0
    for _, e in ipairs(arena.main.objects) do if not e.dead and e.crossing then n = n + 1 end end
    return n
  end
  for _ = 1, 60 * 60 do
    tick(1/60)
    most = math.max(most, crossing_alive())
  end
  check(#packs >= 2 and packs[1].at - start < 3, 'the first pack comes soon: ' .. (packs[1] and packs[1].at - start or -1))
  for i, p in ipairs(packs) do
    check(p.n >= 5 and p.n <= 7 and not p.reenter, 'a pack of 5 to 7 that leaves: ' .. p.n)
    if i > 1 then check(p.at - packs[i - 1].at >= 6 * (1 - SPAWN_DIRECTOR_JITTER) - 1e-6, 'packs keep their cadence') end
  end
  check(most <= 14 and crossing_alive() >= 10, 'at most 14 crossing alive, and the lane fills: ' .. most)
  local chasers, members = 0, 0
  for _, e in ipairs(sent) do
    if e.type == 'swarmer' and not e.crossing and e.sent_at and e.sent_at >= start then chasers = chasers + 1 end
    if e.crossing then
      members = members + 1
      check(e.director_slot == 'crossing' and e.path_heading and e.crossing_pack, 'a member walks its pack\'s heading')
    end
  end
  check(chasers == 0 and members == most, 'no chasing swarmers on level 3')
  check(alive('mortar') == 1, 'and one mortar')
  -- the lane is full: killing members makes room for the next pack
  local n = #packs
  for _ = 1, 8 do kill_one('swarmer') end
  for _ = 1, 60 * 8 do tick(1/60) end
  check(#packs > n, 'room brings the next pack')
  Spawn_Crossing_Pack = real_send
end

-- level 7 (place 6) has no swarmers and fills its quota from its slots
do
  Prestige.new_run(7)
  Prestige.set_position(7, 1)
  arena = new_arena(7)
  main.current.current_arena = arena
  arena:init_spawn_manager()
  sm = arena.spawn_manager
  sm.timer = 0
  sm:change_state('entry_delay')
  local start = #sent
  local done = completed
  for _ = 1, 600 do tick(1/60) end
  check(alive('tank') == 2 and alive('sniper') == 1 and alive('swarmer') == 0, 'two tanks and a sniper')
  local kills = 0
  while completed == done and kills < 50 do
    kill_one(kills % 3 == 2 and 'sniper' or 'tank')
    kills = kills + 1
    for _ = 1, 240 do tick(1/60) end
  end
  check(completed == done + 1 and kills <= 5, 'its refilling tanks and snipers fill wave 1 in ' .. kills .. ' kills')
  for i = start + 1, #sent do check(sent[i].type ~= 'swarmer', 'never a swarmer') end
end

-- no quota on a boss level, and no drops
Prestige.set_position(6, 1)
arena = new_arena(6)
arena.level_list = {[6] = {}}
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
  check(circles == 0 and #prints == 1 and prints[1] == '7/20', 'the core bar shows its count and no circle')
end

print('wave_flow: ' .. passed .. ' checks passed')
