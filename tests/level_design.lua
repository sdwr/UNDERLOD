-- The twenty places: bosses at 10 and 20; levels 1-5 and 11-15 each bring
-- one new thing and the others only what came before; every enemy a level
-- names exists and is registered, has stats, a class that drops cores and a
-- round power; the set has levels with and without swarmers and with
-- crossing packs; a level without swarmers can fill its quotas from its
-- refilling slots; the hp by place and the bosses' hp; the crossing packs'
-- pure parts (entry, heading, formation, sizes, cap). Prints each wave's
-- arithmetic.   lua tests/level_design.lua
unpack = unpack or table.unpack
math.atan2 = math.atan2 or math.atan
loadstring = loadstring or load
gw, gh = 480, 270
state = {}
dofile('engine/game/object.lua')
dofile('engine/math/math.lua')
love = love or {timer = {getTime = function() return 0 end}}
system = system or setmetatable({}, {__index = function() return function() return {} end end})
dofile('engine/game/trigger.lua')
dofile('game_constants.lua')
dofile('items/constants.lua')
dofile('items/items_v2.lua')
dofile('combat_stats/combat_stats.lua')
dofile('spawns/levelmanager.lua')
dofile('prestige/prestige.lua')
Helper = {Time = {time = 0}, Unit = {teams = {}}}
dofile('spawns/spawnmanager.lua')

local passed = 0
local function check(cond, msg)
  if not cond then error('FAILED: ' .. msg, 2) end
  passed = passed + 1
end
local function read(path)
  local f = assert(io.open(path, 'rb'))
  local s = f:read('*a'):gsub('\r\n', '\n')
  f:close()
  return s
end

-- what the game registers, read from the files (they need LOVE to load)
local includes = read('enemies/enemy_includes.lua')
local main_lua = read('main.lua')
local power_block = main_lua:match('enemy_to_round_power = (%b{})')
local sizes_block = read('animations/animations.lua'):match('enemy_type_to_size = (%b{})')
check(power_block and sizes_block, 'the round power and size tables are found')
local function registered(t)
  local path = 'enemies/regular/' .. t .. '.lua'
  local f = io.open(path, 'rb')
  if not f then return false, 'no file ' .. path end
  f:close()
  local src = read(path)
  if not includes:find("require 'enemies/regular/" .. t .. "'", 1, true) then return false, 'not required' end
  if not src:find("enemy_to_class['" .. t .. "'] = fns", 1, true) then return false, 'not in enemy_to_class' end
  return true, src
end
local function class_of(t)
  local _, src = registered(t)
  return src:match("self%.class = '([%w_]+)'")
end
local function round_power(t)
  return tonumber(power_block:match("%['" .. t .. "'%] = (%d+)"))
end

-- the types a level sends: its slots, crossing packs, one-shot specials,
-- and the swarmers its enemies make (splitter bursts, spawner brood)
local MAKES_SWARMERS = {splitter = true, spawner = true}
local function level_types(level)
  local cfg = LEVEL_SPAWN_POOLS[level]
  local types, swarmers = {}, false
  local d = cfg.spawn_director
  for slot in pairs(d.setpoints) do
    if slot == 'swarmer' then swarmers = true end
    if slot ~= 'special' then types[slot] = true end
  end
  for _, t in ipairs(d.special_pool or cfg.special_pool or {}) do types[t] = true end
  for _, s in ipairs(cfg.specials or {}) do types[s.type] = true end
  if d.crossing then types.swarmer = true; swarmers = true end
  for t in pairs(types) do if MAKES_SWARMERS[t] then swarmers = true end end
  return types, swarmers
end

-- the twenty places: bosses at 10 and 20, the rest three-wave levels
local NON_BOSS = {}
check(#PRESTIGE_LEVELS == 20 and #PRESTIGE_LEVEL_ROWS == 4, 'the grid: twenty places, four rows')
for place, level in ipairs(PRESTIGE_LEVELS) do
  check(level == place and Prestige.level_number(level) == place, 'place ' .. place .. ' is level ' .. place)
  local boss = Is_Boss_Level(level)
  check((boss ~= nil) == (place == 10 or place == 20), 'place ' .. place .. (boss and ' is' or ' is not') .. ' a boss level')
  if boss then
    check(LEVEL_SPAWN_POOLS[level] == nil and Prestige.level_waves(level) == 1, 'a boss level has no spawn table and one wave')
  else
    check(LEVEL_SPAWN_POOLS[level] and LEVEL_SPAWN_POOLS[level].spawn_director and Prestige.level_waves(level) == 3, 'place ' .. place .. ' has a level of three waves')
    NON_BOSS[#NON_BOSS + 1] = level
  end
end
check(Is_Boss_Level(10) == 'stompy' and Is_Boss_Level(20) == 'dragon' and Is_Boss_Level(16) == nil and Is_Boss_Level(6) == nil and Is_Boss_Level(11) == nil, 'Stompy on 10, the Dragon on 20, and nothing else')
check(#NON_BOSS == 18, 'eighteen ordinary levels')
do
  local main_src = read('main.lua')
  local block = main_src:match('level_to_boss_enemy = (%b{})')
  check(block and block:find("[10] = 'stompy'", 1, true) and block:find("[20] = 'dragon'", 1, true) and not block:find('[6]', 1, true) and not block:find('[16]', 1, true), 'the boss spawned on each boss level')
  check(NUMBER_OF_ROUNDS == 20 and BOSS_ROUNDS[1] == 10 and BOSS_ROUNDS[2] == 20 and #BOSS_ROUNDS == 2, 'the level list is built for 20 levels, bosses at 10 and 20')
  check(DEBUG_LEVEL_NUMBER > 20, 'the debug arena is past the campaign')
end

-- every type is real and complete
for _, level in ipairs(NON_BOSS) do
  local types = level_types(level)
  for t in pairs(types) do
    local ok, why = registered(t)
    check(ok, 'level ' .. level .. ': ' .. t .. ' ' .. tostring(not ok and why or ''))
    check(enemy_type_to_stats[t] ~= nil, t .. ' has stats')
    local class = class_of(t)
    check(class and (PRESTIGE_CORE_DROPS[class] or 0) > 0, t .. ' has a class that drops cores: ' .. tostring(class))
    check(round_power(t), t .. ' has a round power')
    check(sizes_block:find("['" .. t .. "']", 1, true), t .. ' has a size')
  end
end
-- the ones brought over from master, whether a level uses them or not
for _, t in ipairs({'dart', 'mortar', 'spawner', 'laser', 'small_archer', 'splitter'}) do
  check(registered(t) and enemy_type_to_stats[t] and round_power(t) and class_of(t) == 'special_enemy', t .. ' is registered')
end
check(enemy_type_to_stats.dart.base_def == 0 and enemy_type_to_stats.mortar.hp == 1.4 and enemy_type_to_stats.laser.hp == 1.4, 'their stats')
check(enemy_attack_cooldowns.mortar == 6.5 and enemy_attack_cooldowns.spawner == 5, 'and cadences')

-- place 1 is loose swarmers, small archers and a tank; place 2 loose
-- swarmers and the pulsar (a slot: one alive at a time); place 3 chasing
-- packs and small archers
do
  local function slots(cfg)
    local n = 0
    for _ in pairs(cfg.spawn_director.setpoints) do n = n + 1 end
    return n
  end
  local cfg = LEVEL_SPAWN_POOLS[1]
  local sp = cfg.spawn_director.setpoints
  check(slots(cfg) == 3 and sp.swarmer == 12 and sp.small_archer == 1.6 and sp.tank == 1 and not cfg.specials and not cfg.spawn_director.crossing,
    'place 1: swarmers, small archers and a tank')
  -- what is alive: 4, 5, 5 swarmers; 1, 1, 2 small archers; 1, 1, 2 tanks
  local want = {{4, 1, 1}, {5, 1, 1}, {5, 2, 2}}
  for wave = 1, 3 do
    local s = Prestige.wave_scale(1, wave)
    local got = {Prestige.swarm_cap(sp.swarmer, s), Prestige.wave_slot_cap(1, wave, sp.small_archer), Prestige.wave_slot_cap(1, wave, sp.tank)}
    check(got[1] == want[wave][1] and got[2] == want[wave][2] and got[3] == want[wave][3], 'place 1 wave ' .. wave .. ': ' .. table.concat(got, ', '))
  end
  cfg = LEVEL_SPAWN_POOLS[2]
  sp = cfg.spawn_director.setpoints
  check(slots(cfg) == 3 and sp.swarmer == 15 and sp.pulsar == 1 and sp.tank == 1 and not cfg.specials and not cfg.spawn_director.crossing, 'place 2: swarmers, the pulsar and a tank')
  for wave = 1, 3 do
    local want_n = wave == 3 and 2 or 1
    check(Prestige.wave_slot_cap(2, wave, sp.pulsar) == want_n and Prestige.wave_slot_cap(2, wave, sp.tank) == want_n, 'place 2 wave ' .. wave .. ': ' .. want_n .. ' pulsar(s) and tank(s): 1, 1, 2')
  end
  cfg = LEVEL_SPAWN_POOLS[3]
  local c = cfg.spawn_director.crossing
  check(slots(cfg) == 2 and cfg.spawn_director.setpoints.small_archer == 1.6 and cfg.spawn_director.setpoints.tank == 1 and not cfg.specials and c and c.mode == 'chase'
    and not c.reenter and not c.size and not c.speed, 'place 3: chasing packs of the default size and pace, small archers and a tank')
end

-- the rule: every non-boss level sends at least three types on every wave
-- that is not a miniboss wave, counted as Level_Type_Count counts (loose
-- swarmers and packs one type), by what its setpoints and packs put on the
-- field on that wave (a slot that floors to 0 alive does not count)
for _, level in ipairs(PRESTIGE_LEVELS) do
  if not Is_Boss_Level(level) then
    local d = LEVEL_SPAWN_POOLS[level].spawn_director
    check(Level_Type_Count(LEVEL_SPAWN_POOLS[level]) >= 3, 'level ' .. level .. ' names three types or more')
    for wave = 1, Prestige.level_waves(level) do
      if not Prestige.miniboss(level, wave) then
        local s = Prestige.wave_scale(level, wave)
        local n, swarm = 0, d.crossing ~= nil
        for slot, sp in pairs(d.setpoints) do
          if slot == 'swarmer' then swarm = swarm or Prestige.swarm_cap(sp, s) > 0
          elseif Prestige.wave_slot_cap(level, wave, sp) >= 1 then n = n + 1 end
        end
        if swarm then n = n + 1 end
        n = n + #(LEVEL_SPAWN_POOLS[level].specials or {})
        check(n >= 3, 'level ' .. level .. ' wave ' .. wave .. ' has ' .. n .. ' types alive, three at least')
      end
    end
  end
end

-- the last wave has more special enemies: on a level's last wave, when it
-- is an ordinary one, every slot that is not the swarm has more alive than
-- on wave 1 (Prestige.wave_slot_cap: one more at least), middle waves as
-- the floor gives and never more than the last; not on a miniboss wave
for _, level in ipairs(PRESTIGE_LEVELS) do
  if not Is_Boss_Level(level) then
    local last = Prestige.level_waves(level)
    for slot, sp in pairs(LEVEL_SPAWN_POOLS[level].spawn_director.setpoints) do
      if slot ~= 'swarmer' then
        local first, top = Prestige.wave_slot_cap(level, 1, sp), Prestige.wave_slot_cap(level, last, sp)
        if Prestige.miniboss(level, last) then
          check(top == Prestige.slot_cap(sp, Prestige.wave_scale(level, last)), 'level ' .. level .. ': a miniboss wave keeps the plain floor')
        else
          check(top > first, 'level ' .. level .. ' ' .. slot .. ': ' .. first .. ' on wave 1, ' .. top .. ' on the last')
        end
        for wave = 2, last - 1 do
          local mid = Prestige.wave_slot_cap(level, wave, sp)
          check(mid == Prestige.slot_cap(sp, Prestige.wave_scale(level, wave)) and mid >= first and (Prestige.miniboss(level, last) or mid <= top), 'level ' .. level .. ' ' .. slot .. ' wave ' .. wave .. ': the floor, between the two')
        end
      end
    end
  end
end
check(Prestige.wave_slot_cap(10, 1, 1) == 1 and Prestige.wave_slot_cap(30, 1, 1) == 1, 'a boss level and the debug arena as the floor gives')

-- introductions and combinations: what each level sends (Level_Uses), the
-- first time each thing is sent, and LEVEL_INTRODUCES saying so
do
  local INTRO = {[1] = true, [2] = true, [3] = true, [4] = true, [5] = true, [11] = true, [12] = true, [13] = true, [14] = true, [15] = true}
  local seen = {}
  for _, level in ipairs(PRESTIGE_LEVELS) do
    local uses = Level_Uses(LEVEL_SPAWN_POOLS[level])
    local fresh = {}
    for key in pairs(uses) do
      -- a form of the swarmer needs no introduction once another form is known
      if not seen[key] and LEVEL_KNOWN_FORMS[key] then
        for _, form in ipairs(LEVEL_KNOWN_FORMS[key]) do
          if seen[form] then seen[key] = math.min(seen[key] or math.huge, seen[form]) end
        end
      end
      if not seen[key] then fresh[#fresh + 1] = key end
    end
    table.sort(fresh)
    local listed = {}
    for _, key in ipairs(LEVEL_INTRODUCES[level] or {}) do listed[#listed + 1] = key end
    table.sort(listed)
    check(table.concat(fresh, ',') == table.concat(listed, ','), 'level ' .. level .. ' brings ' .. table.concat(fresh, ',') .. ', and says ' .. table.concat(listed, ','))
    if INTRO[level] then
      check(#fresh == (level == 1 and 3 or 1), 'introduction level ' .. level .. ' brings one new thing (level 1: the swarmer, the small archer and the tank)')
      check(Prestige.level_kind(level) == 'intro' and #Prestige.level_new(level) == #fresh, 'and is shown as an introduction')
    elseif Is_Boss_Level(level) then
      check(Prestige.level_kind(level) == 'boss', 'level ' .. level .. ' is a boss level')
    else
      check(#fresh == 0 and Prestige.level_kind(level) == 'mix' and #Prestige.level_new(level) == 0, 'combination level ' .. level .. ' brings nothing new')
      -- a combination has at least three types, the swarmer's forms one
      -- between them
      local n = Level_Type_Count(LEVEL_SPAWN_POOLS[level])
      check(n >= 3, 'combination level ' .. level .. ' combines ' .. n .. ' types')
    end
    for _, key in ipairs(fresh) do seen[key] = level end
  end
  -- 6-9 use only what 1-5 brought; 16-19 only what 1-15 brought
  for level = 6, 9 do
    for key in pairs(Level_Uses(LEVEL_SPAWN_POOLS[level])) do check(seen[key] <= 5, 'level ' .. level .. ' uses ' .. key .. ' from levels 1-5') end
  end
  for level = 16, 19 do
    for key in pairs(Level_Uses(LEVEL_SPAWN_POOLS[level])) do check(seen[key] <= 15, 'level ' .. level .. ' uses ' .. key .. ' from levels 1-15') end
  end
  -- every introduction keeps company only with what came before it
  for level in pairs(INTRO) do check(LEVEL_INTRODUCES[level], 'level ' .. level .. ' says what it introduces') end
  for level in pairs(LEVEL_INTRODUCES) do check(INTRO[level], 'only levels 1-5 and 11-15 introduce') end
  -- crossing packs were never introduced, and are used by combinations
  check(seen.crossing_pack and seen.crossing_pack <= 2, 'crossing packs are known from the swarmer')
  for level in pairs(LEVEL_INTRODUCES) do
    for _, key in ipairs(LEVEL_INTRODUCES[level]) do check(key ~= 'crossing_pack', 'crossing packs are not introduced') end
  end
  check(seen.swarmer == 1 and seen.small_archer == 1 and seen.tank == 1 and seen.pulsar == 2 and seen.swarmer_pack == 3 and seen.laser == 4 and seen.mortar == 5,
    'the swarmer, small archer and tank on 1, the pulsar on 2, chasing packs on 3, the laser on 4, the mortar on 5')
  check(table.concat(LEVEL_INTRODUCES[1], ',') == 'swarmer,small_archer,tank' and LEVEL_INTRODUCES[2][1] == 'pulsar', 'and LEVEL_INTRODUCES says so')
  -- the counting rule: loose swarmers and a pack are one type between them
  check(Level_Type_Count({spawn_director = {setpoints = {swarmer = 12, tank = 1}, crossing = {}}}) == 2
    and Level_Type_Count({spawn_director = {setpoints = {laser = 1}, crossing = {mode = 'chase'}}}) == 2
    and Level_Type_Count({spawn_director = {setpoints = {laser = 1, mortar = 1, small_archer = 1}}}) == 3, 'swarmers and packs count once')
  -- the second set is harder: each of its enemies is new at 11-15
  for _, key in ipairs({'splitter', 'dart', 'arcspread', 'roach', 'sprayer'}) do check(seen[key] and seen[key] >= 11 and seen[key] <= 15, key .. ' comes in at 11-15') end
  -- the pulse walker is out of the campaign (the sprayer took its place)
  check(seen.pulse_walker == nil and seen.great_pulse_walker == nil, 'no level sends the pulse walker')
  for level, cfg in pairs(LEVEL_SPAWN_POOLS) do
    local d = cfg.spawn_director or {}
    check(not (d.setpoints or {}).pulse_walker, 'level ' .. level .. ' does not name the pulse walker')
  end
  check(LEVEL_INTRODUCES[15][1] == 'sprayer' and #LEVEL_INTRODUCES[15] == 1, 'level 15 introduces the sprayer')
  -- the sniper is out of the campaign (the arcspread took its place): no
  -- level's setpoints, specials or pools name it, nor a benched design
  check(seen.sniper == nil, 'no level sends the sniper')
  local function names_sniper(cfg)
    local d = cfg.spawn_director or {}
    if (d.setpoints or {}).sniper then return true end
    for _, t in ipairs(d.special_pool or cfg.special_pool or {}) do if t == 'sniper' then return true end end
    for _, s in ipairs(cfg.specials or {}) do if s.type == 'sniper' then return true end end
    return false
  end
  for level, cfg in pairs(LEVEL_SPAWN_POOLS) do check(not names_sniper(cfg), 'level ' .. level .. ' does not name the sniper') end
  for name, cfg in pairs(BENCHED_LEVEL_POOLS) do check(not names_sniper(cfg), 'benched ' .. name .. ' does not name the sniper') end
  check(LEVEL_INTRODUCES[13][1] == 'arcspread' and #LEVEL_INTRODUCES[13] == 1, 'level 13 introduces the arcspread')
  check(Level_Type_Count(LEVEL_SPAWN_POOLS[18]) >= 3 and LEVEL_SPAWN_POOLS[18].spawn_director.setpoints.arcspread and LEVEL_SPAWN_POOLS[18].spawn_director.crossing, 'level 18: arcspreads, darts and packs, three types')
end

-- the benched levels: designs no level plays, kept and complete
do
  check(read('spawns/levelmanager.lua'):find('Benched', 1, true), 'the levelmanager says they are benched')
  local hive = BENCHED_LEVEL_POOLS.hive
  check(hive.spawn_director.setpoints.swarmer == 21 and hive.spawn_director.setpoints.slime == 1.6
    and hive.specials[1].type == 'spawner', 'the hive is kept')
  local wall = BENCHED_LEVEL_POOLS.archer_wall
  check(wall.spawn_director.setpoints.swarmer == 12 and wall.spawn_director.setpoints.small_archer == 1.75
    and wall.specials[1].type == 'pulsar' and wall.specials[1].at == 0.4, 'the small archers and pulsar are kept')
  for _, t in ipairs({'slime', 'spawner', 'small_archer', 'pulsar'}) do check(registered(t) and enemy_type_to_stats[t] and round_power(t), 'benched ' .. t .. ' is complete') end
  for _, bench in pairs(BENCHED_LEVEL_POOLS) do
    for level, cfg in pairs(LEVEL_SPAWN_POOLS) do check(cfg ~= bench, 'no level plays a benched design') end
  end
end

-- with and without swarmers, and crossing packs
local with, without, crossing = 0, 0, 0
for _, level in ipairs(NON_BOSS) do
  local _, swarmers = level_types(level)
  if swarmers then with = with + 1 else without = without + 1 end
  local c = LEVEL_SPAWN_POOLS[level].spawn_director.crossing
  if c and c.mode ~= 'chase' then crossing = crossing + 1 end
end
-- (17 is the one level left with no swarm: every other level has three
-- types or more, and a swarm or a pack is the gentlest third)
check(with >= 2 and without >= 1 and crossing >= 2, 'levels with swarmers ' .. with .. ', without ' .. without .. ', with crossing packs ' .. crossing)
-- every level names 3 to 4 types (crossing packs count as one)
for _, level in ipairs(NON_BOSS) do
  local cfg = LEVEL_SPAWN_POOLS[level]
  local n = 0
  for slot in pairs(cfg.spawn_director.setpoints) do n = n + 1 end
  if cfg.spawn_director.crossing then n = n + 1 end
  n = n + #(cfg.specials or {})
  check(n >= 3 and n <= 4, 'level ' .. level .. ' names ' .. n .. ' types')
end

-- the rosters the level list shows
local ROSTERS = {
  [1] = 'Swarmer,Tank,Small archer',
  [2] = 'Swarmer,Tank,Pulsar',
  [3] = 'Tank,Small archer,Swarmer pack',
  [4] = 'Swarmer,Tank,Laser',
  [5] = 'Swarmer,Tank,Mortar',
  [6] = 'Small archer,Crossing pack,Mortar',
  [7] = 'Tank,Crossing pack,Laser',
  [8] = 'Swarmer pack,Laser,Mortar',
  [9] = 'Swarmer,Small archer,Laser,Mortar',
  [11] = 'Swarmer,Tank,Splitter',
  [12] = 'Swarmer,Tank,Dart',
  [13] = 'Swarmer,Tank,Arcspread',
  [14] = 'Swarmer,Tank,Roach',
  [15] = 'Tank,Swarmer pack,Sprayer',
  [16] = 'Swarmer,Dart,Splitter',
  [17] = 'Tank,Roach,Sprayer',
  [18] = 'Crossing pack,Arcspread,Dart',
  [19] = 'Swarmer,Mortar,Roach,Sprayer',
}
for _, level in ipairs(NON_BOSS) do
  local got = table.concat(Prestige.level_roster(level), ',')
  check(got == ROSTERS[level], 'level ' .. level .. ' roster: ' .. got)
end

-- enemy hp by place: rising gently, never falling; Stompy and the Dragon
do
  local want = {1, 1, 1, 1.2, 1.2, 1.2, 1.4, 1.4, 1.4, nil, 1.75, 1.75, 2, 2, 2, 2.25, 2.25, 2.5, 2.5}
  local last = 0
  for _, level in ipairs(NON_BOSS) do
    local m = SCALED_ENEMY_HP(level, 100) / 100
    check(math.abs(m - want[level]) < 1e-9, 'level ' .. level .. ' enemy hp x' .. m)
    check(m >= last and m <= last * 1.26 + (last == 0 and 1 or 0), 'level ' .. level .. ' rises gently from the one before: ' .. last .. ' to ' .. m)
    last = m
    check(SCALED_ENEMY_DAMAGE(level, 10) >= SCALED_ENEMY_DAMAGE(level > 1 and level - 1 or 1, 10) or Is_Boss_Level(level - 1), 'damage never falls')
  end
  -- the bosses, as the arena builds them (combat_stats' boss class), on
  -- their one wave (PRESTIGE_BOSS_LEVEL_HP)
  local function boss_hp(level, kind)
    return SCALED_BOSS_HP(level, BOSS_HP) * BOSS_HP_MULT_BY_TYPE[kind] * PRESTIGE_BOSS_LEVEL_HP
  end
  local stompy, dragon = boss_hp(10, 'stompy'), boss_hp(20, 'dragon')
  check(math.abs(stompy - 3528) < 1e-6, 'Stompy has 3528 hp, as before: ' .. stompy)
  check(math.abs(dragon - 9450) < 1e-6, 'the Dragon has 9450 hp (was 7350): ' .. dragon)
  check(math.abs(SCALED_BOSS_DAMAGE(10, 10) - 13) < 1e-9 and math.abs(SCALED_BOSS_DAMAGE(20, 10) - 13) < 1e-9, 'their damage: the authored 10 times PRESTIGE_ENEMY_DAMAGE (1.3), the same on both')
  check(SCALED_ENEMY_HP(10, 100) == 120 and math.abs(SCALED_ENEMY_HP(20, 100) - 200) < 1e-9, 'what they summon: x1.2 and x2 hp')
  check(SCALED_ENEMY_HP(30, 100) == 100 * 2.6 * 1.7, 'the debug arena as it was')
end

-- the arithmetic: hp, cores and the quota of each wave, for the three
-- Archer troops before the tree (an arrow of 16.5 every 0.5 s each: 99 dps)
local ARROW = TROOP_DAMAGE * unit_stat_multipliers.archer.dmg
local VOLLEYS = PRESTIGE_UNIT_TROOPS.archer / (troop_attack_cooldowns.archer + troop_cast_times.archer)
local DPS = ARROW * VOLLEYS
check(math.abs(ARROW - 16.5) < 1e-9 and math.abs(VOLLEYS - 6) < 1e-9 and math.abs(DPS - 99) < 1e-9, 'three Archer troops: 16.5 an arrow, six arrows a second, 99 dps')
local function enemy_numbers(t, level)
  local class = class_of(t)
  local stats = enemy_type_to_stats[t] or {}
  local hp
  if class == 'regular_enemy' then hp = SCALED_ENEMY_HP(level, REGULAR_ENEMY_HP) * (stats.hp or 1)
  else hp = SCALED_ENEMY_HP(level, SPECIAL_ENEMY_HP) * (stats.hp or 1) * PRESTIGE_SPECIAL_HP end
  local def = stats.base_def or 25
  local swarmer_hp = SCALED_ENEMY_HP(level, REGULAR_ENEMY_HP) * enemy_type_to_stats.swarmer.hp
  local per_shot = ARROW * 100 / (100 + def)
  return {hp = hp, ehp = hp * (100 + def) / 100, cores = Prestige.drop_count(class, hp, swarmer_hp),
    shots = math.ceil(hp / per_shot - 1e-9)}
end
check(enemy_numbers('swarmer', 1).cores == 1 and enemy_numbers('swarmer', 1).shots == 3, 'a swarmer: one core, three shots')
check(enemy_numbers('tank', 1).cores == 5 and enemy_numbers('dart', 1).shots == 3 and enemy_numbers('dart', 1).cores == 5, 'a tank and a dart: five cores')
-- level 1's enemies, and level 2's pulsar: 268.8 hp (280 x 0.5 x 1.92),
-- twenty-one arrows through armour, ten cores, big to Giant slayer (five
-- swarmers' hp, 175)
check(enemy_numbers('small_archer', 1).hp == 56 and enemy_numbers('small_archer', 1).shots == 5 and enemy_numbers('small_archer', 1).cores == 5, 'a small archer: 56 hp, five arrows, five cores')
check(math.abs(enemy_numbers('tank', 1).hp - 77) < 1e-9 and enemy_numbers('tank', 1).shots == 6, 'a tank: 77 hp, six arrows')
do
  local p = enemy_numbers('pulsar', 2)
  check(math.abs(p.hp - 268.8) < 1e-9 and p.shots == 21 and p.cores == 10, 'the pulsar: 268.8 hp, 21 arrows, ten cores (' .. p.hp .. ', ' .. p.shots .. ', ' .. p.cores .. ')')
  local was = {Prestige.level, Prestige.wave, Prestige.debug}
  Prestige.set_position(2, 1)
  check(p.hp >= Prestige.giant_hp and Prestige.giant_hp == 175, 'and big to Giant slayer (' .. Prestige.giant_hp .. ')')
  Prestige.set_position(was[1], was[2], was[3])
  check(enemy_attack_cooldowns.pulsar == 2.5 and enemy_cast_times.pulsar == 0.8, 'a volley every 2.5 s after a 0.8 s cast')
end

local report = {}
-- the party's damage a second on a miniboss at the two miniboss levels,
-- with the points a player has there spent on one target. (Re-based on the
-- points earned as XP: there are no points by level any more. The points
-- are those of the three-tries pace the XP is tuned to (prestige.lua): a
-- player who needed three tries at every level before, and is on the
-- third, clearing try here after two lost ones that picked up half the
-- level's cores before its miniboss. Worked out below: 5 points on level
-- 5, 10 on level 15. The trees before assumed 6 and 12 points by level.)
-- The single-target nodes are on the Focus side. Level 5, 5 points: the
-- bead, Focus and Deep focus (eight marks, 1.4 times once they are up) and
-- the two beads past Focus, three +5% beads: 99 x 1.4 x 1.15 (Precision
-- would be the sixth). Level 15, 10 points: those five, Precision (1.2 on
-- average), the bead on to Giant slayer (1.25) and the bead on to Repeat (a
-- second arrow one time in five: 1.2), five +5% beads in all: 99 x 1.4 x
-- 1.2 x 1.25 x 1.2 x 1.25.
-- the cores of a level's waves that are not its miniboss's (a lost try
-- picks up half of them)
local function wave_cores(l)
  local n = 0
  for wave = 1, Prestige.level_waves(l) do
    if not Prestige.miniboss(l, wave) then n = n + (Prestige.wave_quota(l, wave) or 0) end
  end
  return n
end
local function three_tries_points(level)
  local xp = 0
  for place = 1, Prestige.level_index(level) - 1 do
    local l = PRESTIGE_LEVELS[place]
    xp = xp + Prestige.clean_clear_xp(l) + 2 * (wave_cores(l) / 2) * Prestige.xp_mult(l)
  end
  -- and the two lost tries at this level
  xp = xp + 2 * (wave_cores(level) / 2) * Prestige.xp_mult(level)
  return (Prestige.bars(xp))
end
local F = PRESTIGE_FOCUS
local MARKS = 1 + F.per_stack * (F.stacks + F.deep_stacks)
local CRIT = 1 + PRESTIGE_SET_PIECES.crit.amounts[1]
local GIANT = 1 + PRESTIGE_GIANT.damage
local REPEAT = 1 + PRESTIGE_SET_PIECES['repeat'].amounts[1]
local BEAD = PRESTIGE_FILLER.damage
MINIBOSS_BUILD_DPS = {
  [5] = {points = 5, dps = 99 * MARKS * (1 + 3 * BEAD)},
  [15] = {points = 10, dps = 99 * MARKS * CRIT * GIANT * REPEAT * (1 + 5 * BEAD)},
}
check(three_tries_points(5) == 5 and three_tries_points(15) == 10, 'three tries a level: 5 points on level 5, 10 on level 15 (' .. three_tries_points(5) .. ', ' .. three_tries_points(15) .. ')')
check(math.abs(MINIBOSS_BUILD_DPS[5].dps - 99 * 1.4 * 1.15) < 1e-9 and math.abs(MINIBOSS_BUILD_DPS[15].dps - 99 * 1.4 * 1.2 * 1.25 * 1.2 * 1.25) < 1e-9, 'the Focus builds: 1.4 x 1.15, and 1.4 x 1.2 x 1.25 x 1.2 x 1.25')
do
  -- the builds are nodes that can be held together with those points
  local function try(points, ids)
    state.prestige = nil
    local xp = 0
    for i = 1, points do xp = xp + Prestige.bar_cost(i) end
    Prestige.progress().xp = xp
    local ok = Prestige.points() == points
    for _, id in ipairs(ids) do ok = ok and Prestige.buy(id) end
    return ok and Prestige.points() == 0
  end
  check(try(10, {'focus_b0', 'focus', 'focus_deep', 'focus_b1', 'focus_b2', 'precision', 'out_n_ne', 'giant', 'out_nw_n', 'repeat'}) and math.abs(Prestige.filler_total('damage') - 5 * BEAD) < 1e-9, 'the level-15 build fits its ten points')
  check(try(5, {'focus_b0', 'focus', 'focus_deep', 'focus_b1', 'focus_b2'}) and math.abs(Prestige.filler_total('damage') - 3 * BEAD) < 1e-9, 'and the level-5 build its five')
  state.prestige = nil
end
do
  -- every miniboss is big to Giant slayer (the arena's position put back after)
  local was = {Prestige.level, Prestige.wave, Prestige.debug}
  for level, m in pairs(PRESTIGE_MINIBOSS_WAVES) do
    Prestige.set_position(level, m.wave)
    local hp = SCALED_ENEMY_HP(level, MINIBOSS_HP) * enemy_type_to_stats[m.type].hp
    check(hp >= Prestige.giant_hp, m.name .. ' is big to Giant slayer (' .. hp .. ' against ' .. Prestige.giant_hp .. ')')
  end
  Prestige.set_position(was[1], was[2], was[3])
end
local miniboss_seconds = {}
for _, level in ipairs(NON_BOSS) do
  local cfg = LEVEL_SPAWN_POOLS[level]
  local d = cfg.spawn_director
  local _, swarmers = level_types(level)
  for wave = 1, Prestige.level_waves(level) do
    local s = Prestige.wave_scale(level, wave)
    local quota = Prestige.wave_quota(level, wave)
    -- the refilling field: each slot at its cap, crossing packs at theirs
    local field = {}
    local escort = Prestige.miniboss_escort(Prestige.miniboss(level, wave))
    if escort then
      -- a miniboss wave: its escort in place of the level, the numbers as written
      for slot, n in pairs(escort) do field[#field + 1] = {t = slot, n = n} end
    else
      for slot, sp in pairs(d.setpoints) do
        field[#field + 1] = {t = slot, n = (slot == 'swarmer') and Prestige.swarm_cap(sp, s) or Prestige.wave_slot_cap(level, wave, sp)}
      end
      if d.crossing then field[#field + 1] = {t = 'swarmer', n = Crossing_Cap(Crossing_Config(d.crossing), s), crossing = true} end
    end
    table.sort(field, function(a, b) return a.t < b.t end)
    local miniboss = Prestige.miniboss(level, wave)
    if miniboss then quota = nil end
    local cores, ehp, shots, kills, line = 0, 0, 0, 0, {}
    for _, f in ipairs(field) do
      local e = enemy_numbers(f.t, level)
      cores, ehp, shots, kills = cores + f.n * e.cores, ehp + f.n * e.ehp, shots + f.n * e.shots, kills + f.n
      line[#line + 1] = (f.crossing and 'pack' or f.t) .. ' ' .. f.n
    end
    -- a refilling field can always fill the quota; a level without swarmers
    -- holds at least a quarter of wave 1's quota in cores at once
    check(cores > 0, 'level ' .. level .. ' wave ' .. wave .. ' drops cores')
    if not swarmers then
      check(cores >= PRESTIGE_WAVE_QUOTA / 4, 'level ' .. level .. ' wave ' .. wave .. ' holds ' .. cores .. ' cores')
      for slot, sp in pairs(d.setpoints) do
        check(Prestige.wave_slot_cap(level, wave, sp) >= 1, 'level ' .. level .. ': ' .. slot .. ' refills')
      end
    end
    -- a miniboss wave: the miniboss's kill, at 99 dps and with the level's
    -- points spent (MINIBOSS_BUILD_DPS), all arrows on it
    if miniboss then
      local hp = SCALED_ENEMY_HP(level, MINIBOSS_HP) * enemy_type_to_stats[miniboss.type].hp
      local ehp = hp * 1.25
      local build = MINIBOSS_BUILD_DPS[level]
      report[#report + 1] = string.format('level %2d wave %d: %-34s kill the %s: %5.0f hp, %5.0f effective (%3.0f s at %d dps; %3.0f s at %.0f dps with %d points)',
        level, wave, table.concat(line, ', '), miniboss.name, hp, ehp, ehp / DPS, DPS, ehp / build.dps, build.dps, build.points)
      miniboss_seconds[level] = ehp / build.dps
    end
    -- killed in the same mix as the field
    local mixes = quota and quota / cores
    if quota then report[#report + 1] = string.format('level %2d wave %d: %-34s quota %2d = %4.1f kills, %5.0f hp (%3.0f s at %d dps; %4.1f s by shots)',
      level, wave, table.concat(line, ', '), quota, mixes * kills, mixes * ehp, mixes * ehp / DPS, DPS, mixes * shots / VOLLEYS) end
    if wave == 1 then
      check(mixes * ehp / DPS >= 4 and mixes * ehp / DPS <= 75, 'level ' .. level .. ' wave 1 takes a sane time: ' .. mixes * ehp / DPS)
    end
  end
end
-- a level's cores (the XP arithmetic) are its quotas and its miniboss's
for _, level in ipairs(NON_BOSS) do
  local sum = 0
  for wave = 1, Prestige.level_waves(level) do
    sum = sum + (Prestige.wave_quota(level, wave) or 0)
    if Prestige.miniboss(level, wave) then sum = sum + Prestige.miniboss_cores(level) end
  end
  check(Prestige.level_cores(level) == sum, 'level ' .. level .. ' pays its quotas\' cores: ' .. sum)
end
check(Prestige.wave_quota(10, 1) == nil and Prestige.wave_quota(20, 1) == nil and Prestige.wave_quota(30, 1) == nil, 'no quota on a boss level or in the debug arena')

-- the miniboss waves: levels 5 and 15, their last wave, a bigger version
-- of what each level introduces
do
  local n = 0
  for _ in pairs(PRESTIGE_MINIBOSS_WAVES) do n = n + 1 end
  check(n == 2 and PRESTIGE_MINIBOSS_WAVES[5].wave == 3 and PRESTIGE_MINIBOSS_WAVES[5].type == 'great_mortar'
    and PRESTIGE_MINIBOSS_WAVES[15].wave == 3 and PRESTIGE_MINIBOSS_WAVES[15].type == 'great_sprayer' and PRESTIGE_MINIBOSS_WAVES[15].name == 'Great Sprayer', 'Great Mortar on 5, Great Sprayer on 15, on wave 3')
  check(LEVEL_INTRODUCES[5][1] == 'mortar' and LEVEL_INTRODUCES[15][1] == 'sprayer', 'each the level\'s new enemy, made great')
  for level, m in pairs(PRESTIGE_MINIBOSS_WAVES) do
    check(m.wave == Prestige.level_waves(level) and not Prestige.is_boss(level), 'the last wave of an ordinary level')
    check(Prestige.wave_quota(level, m.wave) == nil and Prestige.wave_quota(level, 1) == 20 and Prestige.miniboss(level, 1) == nil and Prestige.miniboss(level, m.wave) == m, 'no quota on the miniboss wave; the others as ever')
  end
  check(Prestige.miniboss(4, 3) == nil and Prestige.wave_quota(4, 3) == 36, 'other levels as ever')
  -- the escort: three loose swarmers, the number alive as written
  check(PRESTIGE_MINIBOSS_ESCORT.swarmer == 3 and next(PRESTIGE_MINIBOSS_ESCORT, next(PRESTIGE_MINIBOSS_ESCORT)) == nil, 'the default escort is three swarmers and nothing else')
  for level, m in pairs(PRESTIGE_MINIBOSS_WAVES) do
    local e = Prestige.miniboss_escort(m)
    check(e and (e.swarmer or 0) == 3 and e.swarmer_pack == nil and e.crossing == nil, 'level ' .. level .. '\'s miniboss comes with three swarmers')
    check(Prestige.miniboss_escort(Prestige.miniboss(level, 1)) == nil, 'and its other waves have none')
  end
end

-- the minibosses' kills: with a fifth of the arrows going to the three
-- escorting swarmers, 8-20 s of shooting on level 5 and 10-25 s on 15
-- (their hp was cut by 30% and then by 40%: they were 25-40 s and 35-50 s)
do
  check(miniboss_seconds[5] and miniboss_seconds[15], 'both miniboss waves are worked out')
  local a, b = miniboss_seconds[5] / 0.8, miniboss_seconds[15] / 0.8
  check(a >= 8 and a <= 20, 'the Great Mortar takes ' .. a .. ' s with its escort about')
  check(b >= 10 and b <= 25, 'the Great Sprayer takes ' .. b .. ' s with its escort about')
  check(math.abs(SCALED_ENEMY_HP(5, MINIBOSS_HP) * enemy_type_to_stats.great_mortar.hp - 1411.2) < 1e-6 and math.abs(SCALED_ENEMY_HP(15, MINIBOSS_HP) * enemy_type_to_stats.great_sprayer.hp - 3360) < 1e-6, 'their hp: 1411 and 3360')
  check(math.abs(SCALED_ENEMY_DAMAGE(5, MINIBOSS_DAMAGE) - 22 * 1.3) < 1e-9 and math.abs(SCALED_ENEMY_DAMAGE(15, MINIBOSS_DAMAGE) * (enemy_type_to_stats.great_sprayer.dmg or 1) * 0.8 - 20.8 * 1.3) < 1e-9, 'their damage: 28.6 a shell, 27 a shot (x1.3)')
  check(enemy_type_to_stats.sprayer.hp == enemy_type_to_stats.pulse_walker.hp, 'the sprayer has the pulse walker\'s hp')
end

-- crossing packs: config, entry, heading, formation, size, cap
do
  local c = Crossing_Config({size = 5})
  check(c.size[1] == 5 and c.size[2] == 5 and c.every == CROSSING_DEFAULTS.every and c.reenter == false and #c.edges == 4, 'defaults fill in')
  local cd = Crossing_Config()
  check(cd.size[1] == 8 and cd.size[2] == 12 and cd.speed == 0.5 and cd.width == nil, 'packs of 8 to 12, as wide as long, at half a swarmer\'s pace')
  check(math.abs(SWARMER_SPEED * cd.speed - 25) < 1e-9, 'a member walks at 25 px/s')
  -- crossing times at that pace: the middle of the arena, edge to edge
  local across_h = (gw + CROSSING_EDGE_MARGIN + CROSSING_EXIT_BUFFER) / (SWARMER_SPEED * cd.speed)
  local across_v = (gh + CROSSING_EDGE_MARGIN + CROSSING_EXIT_BUFFER) / (SWARMER_SPEED * cd.speed)
  check(math.abs(across_h - 21.2) < 0.01 and math.abs(across_v - 12.8) < 0.01, 'a pack takes 12.8 to 21.2 s to cross')
  -- a tight bunch: ranks a 14 px body's length apart, members abreast a
  -- 7 px body's width apart, close but not on top of one another
  local body = enemy_size_to_xy and enemy_size_to_xy.swarmer or {x = 14, y = 7}
  check(cd.along >= body.x and cd.along <= body.x + 4 and cd.across >= body.y and cd.across <= body.y + 4, 'ranks ' .. cd.along .. ' px, abreast ' .. cd.across .. ' px')
  check(cd.along - 2 * cd.jitter >= body.x - 1 and cd.across - 2 * cd.jitter >= body.y, 'jitter never lands two members on top of each other')
  check(2 * cd.separation < cd.across, 'pack-mates steer apart only nearer than members abreast stand')
  -- no head start: the whole pack lands after the one spawn warning
  local sm_src = read('spawns/spawnmanager.lua')
  check(sm_src:find('arena.t:after(WAVE_SPAWN_WARNING_TIME or 1.25, function()', 1, true), 'a pack lands at once')
  local enemy_src = read('enemies/enemy.lua')
  check(enemy_src:find('if self.crossing_pack and self.crossing_pack == other.crossing_pack then return false end', 1, true)
    and enemy_src:find('self:steering_separate(pack.separation or 4', 1, true), 'pack-mates separate only at close range')
  -- a pace with no level overriding it: every pack level crosses at the default
  for _, level in ipairs(NON_BOSS) do
    local cr = LEVEL_SPAWN_POOLS[level].spawn_director.crossing
    if cr and not cr.reenter and cr.mode ~= 'chase' then
      local cc = Crossing_Config(cr)
      check(cc.speed == 0.5, 'level ' .. level .. ' packs at the default pace')
      -- at most this many packs would be on the field if none were killed
      -- (the longest crossing over the cadence): no more than the cap holds
      local average = (cc.size[1] + cc.size[2]) / 2
      check(across_h / cc.every * average <= Crossing_Cap(cc, 1) + average / 2,
        'level ' .. level .. ' packs do not back up at the cap: ' .. across_h / cc.every * average .. ' against ' .. Crossing_Cap(cc, 1))
    end
  end
  -- the pace is a share of the unit's own speed, applied before max_v
  local objects = read('objects.lua')
  local share = objects:find('if self.speed_share then self.mvspd = self.mvspd * self.speed_share end', 1, true)
  local max_v = objects:find('self.max_v = self.mvspd', 1, true)
  check(share and max_v and share < max_v, 'calculate_stats slows a member by its share')
  check(read('spawns/spawnmanager.lua'):find('speed = c.speed', 1, true), 'and the lane hands the pack its pace')
  -- caps against the overall cap
  for _, level in ipairs(NON_BOSS) do
    local cr = LEVEL_SPAWN_POOLS[level].spawn_director.crossing
    if cr then
      local cc = Crossing_Config(cr)
      for wave = 1, 3 do
        local s = Prestige.wave_scale(level, wave)
        check(Crossing_Cap(cc, s) >= Crossing_Pack_Size(cc.size[2], s) and Crossing_Cap(cc, s) < PRESTIGE_MAX_ALIVE,
          'level ' .. level .. ' wave ' .. wave .. ': the largest pack fits its cap, under the overall cap')
      end
    end
  end
  for _, edge in ipairs(CROSSING_EDGES) do
    local p = Crossing_Entry(edge, 0.5)
    local outside = p.x < 0 or p.x > gw or p.y < 0 or p.y > gh
    check(outside, edge .. ' entry is outside the screen')
  end
  check(Crossing_Entry('left', 0.25).y == gh / 4 and Crossing_Entry('top', 0.5).x == gw / 2, 'and along its edge')
  -- many plans: each enters from an edge and heads across, at its aim
  local seed = 3
  local function rand(lo, hi) seed = (seed * 1103515245 + 12345) % 2147483648; return lo + (hi - lo) * seed / 2147483648 end
  local c2 = Crossing_Config({size = {5, 7}, spread = 50})
  local seen = {}
  for i = 1, 200 do
    local n = 5 + i % 3
    local plan = Crossing_Pack_Plan(c2, n, {x = gw / 2, y = gh / 2}, rand)
    seen[plan.edge] = true
    local e = plan.entry
    check(e.x < 0 or e.x > gw or e.y < 0 or e.y > gh, 'the entry is outside')
    check(math.abs(plan.aim.x - gw / 2) <= 50 and math.abs(plan.aim.y - gh / 2) <= 50, 'the aim is near the target')
    local hx, hy = math.cos(plan.heading), math.sin(plan.heading)
    check(hx * (gw / 2 - e.x) + hy * (gh / 2 - e.y) > 0, 'the heading points into the arena')
    -- the line from the entry along the heading passes through the aim
    local ax, ay = plan.aim.x - e.x, plan.aim.y - e.y
    check(math.abs(hx * ay - hy * ax) < 1e-6, 'and through the aim')
    -- far enough along it, it is out the other side
    local far = {x = e.x + hx * 1000, y = e.y + hy * 1000}
    check(far.x < 0 or far.x > gw or far.y < 0 or far.y > gh, 'and leaves across the arena')
    check(#plan.members == n, 'a member place each')
    for _, m in ipairs(plan.members) do
      check((m.x - e.x) * hx + (m.y - e.y) * hy <= 1e-6, 'members start at or behind the entry')
      check(m.x < 0 or m.x > gw or m.y < 0 or m.y > gh, 'outside the screen')
    end
  end
  -- the biggest pack spawns beside the arena it enters
  local cw = Crossing_Config()
  for i = 1, 200 do
    local plan = Crossing_Pack_Plan(cw, 16, {x = gw / 2, y = gh / 2}, rand)
    for _, m in ipairs(plan.members) do
      check(m.x < 0 or m.x > gw or m.y < 0 or m.y > gh, 'a pack of 16 starts outside the screen')
      if plan.edge == 'left' or plan.edge == 'right' then check(m.y > 0 and m.y < gh, 'alongside its edge')
      else check(m.x > 0 and m.x < gw, 'alongside its edge') end
    end
  end
  check(seen.left and seen.right and seen.top and seen.bottom, 'from every edge')
  -- formation: ranks square to the heading, along px apart, members across
  -- px apart, every other full rank shifted half a place
  local f = Crossing_Formation({x = 0, y = 100}, 0, 7, 16, 10, 3)
  check(f[1].y == 90 and f[2].y == 100 and f[3].y == 110 and f[1].x == 0 and f[3].x == 0, 'a first rank of three abreast')
  check(f[4].x == -16 and f[4].y == 95 and f[6].y == 115 and f[7].x == -32 and f[7].y == 100, 'the next rank behind and shifted, a lone last one centred')
  check(Crossing_Width(12, 16, 10) == 4 and Crossing_Width(16, 16, 10) == 5 and Crossing_Width(8, 16, 10) == 4 and Crossing_Width(9, 16, 10, 2) == 2, 'by default about as wide as long')
  -- a default pack is a bunch: about as wide as it is long, every member
  -- within a body or two of a neighbour and none on top of another
  for _, n in ipairs({8, 12, 16}) do
    local p = Crossing_Formation({x = 0, y = 0}, 0, n, cd.along, cd.across, nil, cd.jitter, rand)
    local minx, maxx, miny, maxy = 0, 0, 0, 0
    for i, m in ipairs(p) do
      minx, maxx, miny, maxy = math.min(minx, m.x), math.max(maxx, m.x), math.min(miny, m.y), math.max(maxy, m.y)
      local nearest = math.huge
      for j, o in ipairs(p) do
        if i ~= j then
          local dx, dy = math.abs(m.x - o.x), math.abs(m.y - o.y)
          check(dx >= body.x - 1 or dy >= body.y, 'pack of ' .. n .. ': members do not overlap')
          nearest = math.min(nearest, math.sqrt(dx * dx + dy * dy))
        end
      end
      check(nearest <= cd.along + cd.jitter * 2, 'pack of ' .. n .. ': each member beside another')
    end
    local long, wide = maxx - minx + body.x, maxy - miny + body.y
    check(long / wide <= 1.6 and wide / long <= 1.6, 'pack of ' .. n .. ' is round-ish: ' .. long .. ' x ' .. wide)
  end
  -- sizes and cap grow with the wave
  check(Crossing_Pack_Size(5, 1) == 5 and Crossing_Pack_Size(5, 1.15) == 6 and Crossing_Pack_Size(7, 1.3225) == 9, 'pack sizes by the wave')
  check(Crossing_Pack_Size(12, 1.15) == 14 and Crossing_Pack_Size(8, 1.3225) == 11 and Crossing_Pack_Size(12, 1.3225) == 16, 'the default pack: 8-12, 9-14, 11-16')
  -- chasing packs never leave, so their cap is what bounds them: at most
  -- 18, 20 and 23 pack members on place 3, and the largest pack still fits
  local c1 = Crossing_Config(LEVEL_SPAWN_POOLS[3].spawn_director.crossing)
  check(Crossing_Cap(c1, 1) == 18 and Crossing_Cap(c1, 1.15) == 20 and Crossing_Cap(c1, 1.3225) == 23, 'place 3: 18, 20, 23 pack members at most')
  for wave = 1, 3 do
    local s = Prestige.wave_scale(3, wave)
    check(Crossing_Pack_Size(c1.size[2], s) <= Crossing_Cap(c1, s), 'place 3 wave ' .. wave .. ': the largest pack fits')
  end
  check(c1.mode == 'chase' and c1.speed == 0.5 and c1.every == 9 and c1.separation == c1.chase_separation and c1.separation == 6, 'place 3 packs chase, slowly, a little further apart')
  -- the mode: crossing by default; a member's flags
  check(Crossing_Config().mode == 'cross' and Crossing_Config().separation == 4 and Crossing_Config({mode = 'chase', separation = 5}).separation == 5, 'packs cross unless told to chase')
  local cross_args = Crossing_Member_Args({speed = 0.5, reenter = true})
  check(cross_args.crossing and cross_args.crossing_reenter and cross_args.director_slot == 'crossing' and cross_args.speed_share == 0.5, 'a crossing member walks across and re-enters')
  local chase_pack = {speed = 0.5, chase = true, reenter = true}
  local chase_args = Crossing_Member_Args(chase_pack)
  check(not chase_args.crossing and not chase_args.crossing_reenter and chase_args.crossing_pack == chase_pack
    and chase_args.director_slot == 'crossing' and chase_args.speed_share == 0.5, 'a chasing member tracks, never leaves, keeps its pace and slot')
  local c4 = Crossing_Config(LEVEL_SPAWN_POOLS[6].spawn_director.crossing)
  check(c4.packs == 3 and c4.every == 6 and Crossing_Cap(c4, 1) == 33 and Crossing_Cap(c4, 1.15) == 37 and Crossing_Cap(c4, 1.3225) == 43, 'place 6: a pack every 6 s, 33, 37, 43 crossing at most')
  check(c4.aim == 'party' and not c4.reenter, 'place 6 packs aim at the party and leave')
  for _, level in ipairs({6, 7, 18}) do
    check(Crossing_Config(LEVEL_SPAWN_POOLS[level].spawn_director.crossing).mode == 'cross', 'place ' .. level .. ' crosses')
  end
  for _, level in ipairs({3, 8, 15}) do
    check(Crossing_Config(LEVEL_SPAWN_POOLS[level].spawn_director.crossing).mode == 'chase', 'place ' .. level .. ' chases')
  end
  for _, level in ipairs({7, 18}) do
    local c9 = Crossing_Config(LEVEL_SPAWN_POOLS[level].spawn_director.crossing)
    check(c9.packs == 3 and c9.every == 6 and Crossing_Cap(c9, 1) == 27 and Crossing_Cap(c9, 1.15) == 31 and Crossing_Cap(c9, 1.3225) == 35, 'place ' .. level .. ': a pack every 6 s, 27, 31, 35 crossing at most')
    check(c9.aim == 'center' and c9.reenter, 'place ' .. level .. ' packs cross the middle and come back')
  end
  -- a member leaving turns back in, and its pack shares the heading
  random = {float = function(_, lo, hi) return (lo + hi) / 2 end}
  local pack = {spread = 50}
  local a = {x = gw + 40, y = 100, crossing_pack = pack}
  local b = {x = gw + 40, y = 120, crossing_pack = pack}
  local ha, hb = Crossing_Return_Heading(a), Crossing_Return_Heading(b)
  check(math.cos(ha) < 0 and ha == hb and a.crossing_passes == 1, 'back in, together')
  local stray = {x = -40, y = 100, crossing_pack = pack}
  local hs = Crossing_Return_Heading(stray)
  check(math.cos(hs) > 0, 'one that left by another edge still turns back in')
  local again = Crossing_Return_Heading(a)
  check(a.crossing_passes == 2 and math.cos(again) < 0, 'each pass')
end

-- where an emerging laser comes up (Emerge_Point)
do
  local seed = 11
  local function rand(lo, hi) seed = (seed * 1103515245 + 12345) % 2147483648; return lo + (hi - lo) * seed / 2147483648 end
  local R = EMERGE_PLACEMENT
  check(R.margin == 40 and R.min_troop == 110 and R.min_spacing == 60, 'the rules: 40 px margins, 110 px from troops, 60 px apart')
  local troops = {{x = 240, y = 135}, {x = 250, y = 140}, {x = 230, y = 130}}
  local recent, points, fits = {}, {}, 0
  for i = 1, 300 do
    local others = {}
    for j = math.max(1, #points - 1), #points do others[#others + 1] = points[j] end
    local p, ok = Emerge_Point(gw, gh, troops, others, recent, rand)
    check(p.x >= R.margin and p.x <= gw - R.margin and p.y >= R.margin and p.y <= gh - R.margin, 'inside the margins')
    if ok then
      fits = fits + 1
      for _, t in ipairs(troops) do check(math.distance(p.x, p.y, t.x, t.y) >= R.min_troop, 'clear of every troop') end
      for _, o in ipairs(others) do check(math.distance(p.x, p.y, o.x, o.y) >= R.min_spacing, 'clear of the other lasers') end
    end
    points[#points + 1] = p
    recent[#recent + 1] = p
    if #recent > R.history then table.remove(recent, 1) end
  end
  -- spread: successive spots land in different quarters of the arena
  local quarters = {}
  for i = 2, #points do
    local q1 = (points[i].x < gw / 2 and 1 or 2) + (points[i].y < gh / 2 and 0 or 2)
    local q0 = (points[i - 1].x < gw / 2 and 1 or 2) + (points[i - 1].y < gh / 2 and 0 or 2)
    quarters[q1] = true
    if q1 ~= q0 then quarters.moved = (quarters.moved or 0) + 1 end
  end
  check(fits >= 290, 'with the party in the middle and two lasers up, a spot fits almost always: ' .. fits .. ' of 300')
  check(quarters[1] and quarters[2] and quarters[3] and quarters[4], 'every quarter of the arena gets lasers')
  check(quarters.moved >= 0.6 * (#points - 1), 'and the next one mostly lands in another quarter: ' .. quarters.moved)
  -- not always the far corner: a party at one side gets lasers on its side too
  local left = {{x = 60, y = 135}}
  local near = 0
  for i = 1, 200 do
    local p = Emerge_Point(gw, gh, left, {}, {}, rand)
    if p.x < gw / 2 then near = near + 1 end
  end
  check(near > 20, 'a party at the left still sees lasers on its half: ' .. near)
  -- nothing fits: the spot that comes closest
  local crowd = {}
  for x = 0, gw, 40 do for y = 0, gh, 40 do crowd[#crowd + 1] = {x = x, y = y} end end
  local p, ok = Emerge_Point(gw, gh, crowd, {}, {}, rand)
  check(p and not ok and p.x >= R.margin and p.x <= gw - R.margin, 'nothing fits: the best spot there is, still inside')
  local p2, ok2 = Emerge_Point(gw, gh, {}, {}, {}, rand)
  check(p2 and ok2, 'an empty arena always fits')
  -- crowded with enemies coming up but room away from the troops: the troop
  -- rule wins (the later levels' extra enemies can fill the spacing rule)
  local crowded = {}
  for x = 40, gw - 40, 30 do for y = 40, gh - 40, 30 do crowded[#crowded + 1] = {x = x, y = y} end end
  for _ = 1, 50 do
    local p3, ok3 = Emerge_Point(gw, gh, troops, crowded, {}, rand)
    check(not ok3, 'the spacing cannot be met')
    for _, t in ipairs(troops) do check(math.distance(p3.x, p3.y, t.x, t.y) >= R.min_troop, 'but the spot is still clear of every troop') end
  end
end

-- the ported enemies, loaded under stubs
do
  love = love or {timer = {getTime = function() return 0 end}}
  dofile('engine/graphics/color.lua')
  local serial = 0
  random = {
    uid = function() serial = serial + 1; return serial end,
    float = function(_, lo, hi) return (lo + hi) / 2 end,
    int = function(_, lo, hi) return lo end,
  }
  dofile('engine/game/trigger.lua')
  local c = {clone = function(self) return self end}
  orange, blue, green, purple, bg, red = {[0] = c, [5] = c}, {[0] = c}, {[0] = c, [3] = c}, {[0] = c}, {[0] = c}, {[0] = c}
  Set_Enemy_Shape = function(self) self.shape = {w = 18, h = 18} end
  Circle = function(x, y, r) return {x = x, y = y, rs = r} end
  main = {current = {main = {}, current_arena = nil}}
  enemy_to_class = {}
  local function make(kind, args)
    dofile('enemies/regular/' .. kind .. '.lua')
    local u = {x = 100, y = 100, level = 1, dmg = 20, size = 'special', t = Trigger(), state_change_functions = {}}
    for k, v in pairs(args or {}) do u[k] = v end
    for k, v in pairs(enemy_to_class[kind]) do u[k] = v end
    u:init_enemy()
    return u
  end
  -- the mortar: a volley every enemy_attack_cooldowns.mortar, three shells
  -- scattered round a troop, no channel
  local volleys = {}
  Mortar_Spell = function(args) volleys[#volleys + 1] = args end
  local troop = {x = 200, y = 100}
  Helper.Target = {get_random_enemy = function() return troop end, get_closest_enemy = function() return troop end}
  local m = make('mortar')
  check(m.class == 'special_enemy' and m.knockback_immune and m.draw_body, 'the mortar loads')
  m.t:update(enemy_attack_cooldowns.mortar * 0.5 + 0.01)
  check(#volleys == 1 and volleys[1].num_shots == 1 and MORTAR_SHOTS[1] == 1 and MORTAR_SHOTS[2] == 3 and volleys[1].target_offset == 35 and volleys[1].spell_duration == 0 and volleys[1].target == troop, 'its first volley, halfway into its cadence')
  m.t:update(enemy_attack_cooldowns.mortar)
  check(#volleys == 2, 'then one every ' .. enemy_attack_cooldowns.mortar .. ' s')
  m.dead = true
  m.t:update(enemy_attack_cooldowns.mortar)
  check(#volleys == 2, 'none once dead')
  check(volleys[1].rs == 25 and volleys[1].shot_interval == MORTAR_SHOT_INTERVAL, 'the mortar keeps its own shells')
  -- the minibosses: a variant of the base type, the miniboss class, its own
  -- numbers, the base's behaviour
  yellow, white = {[0] = c}, {[0] = c}
  dofile('enemies/miniboss/variant.lua')
  dofile('enemies/miniboss/great_mortar.lua')
  local function make_variant(kind, args)
    local u = {x = 100, y = 100, level = 5, dmg = 22, size = 'miniboss', t = Trigger(), state_change_functions = {}}
    for k, v in pairs(args or {}) do u[k] = v end
    for k, v in pairs(enemy_to_class[kind]) do u[k] = v end
    u:init_enemy()
    return u
  end
  volleys = {}
  local gm = make_variant('great_mortar')
  check(gm.class == 'miniboss' and gm.miniboss_name == 'Great Mortar' and MINIBOSS_NAMES.great_mortar == 'Great Mortar' and gm.knockback_immune and gm.outline_color and gm.draw_body ~= enemy_to_class.mortar.draw_body, 'the Great Mortar loads: a miniboss, named, outlined, drawn bigger')
  gm.t:update(5 * 0.5 + 0.01)
  check(#volleys == 2 and volleys[1].rs == 34 and volleys[1].target_offset == 45 and volleys[1].shot_interval == 0.9 and volleys[1].num_shots >= 2 and volleys[1].num_shots <= 4, 'two volleys at once, of bigger, wider shells')
  gm.t:update(5.1)
  check(#volleys == 4, 'every 5 s: ' .. #volleys)
  check(enemy_to_class.mortar.init_enemy ~= enemy_to_class.great_mortar.init_enemy and enemy_to_class.great_mortar.fire_volley == enemy_to_class.mortar.fire_volley, 'built on the mortar, not a copy of its file')
  local areas = {}
  Area = function(args) areas[#areas + 1] = args end
  camera = {shake = function() end}
  main.current.floor = {}
  dofile('enemies/regular/pulse_walker.lua')
  dofile('enemies/miniboss/great_pulse_walker.lua')
  local pw = make_variant('pulse_walker', {size = 'special', level = 15, dmg = 26})
  pw.class = 'special_enemy'
  local gp = make_variant('great_pulse_walker', {level = 15, dmg = 39})
  check(gp.class == 'miniboss' and gp.miniboss_name == 'Great Pulse Walker' and gp.outline_color, 'the Great Pulse Walker loads')
  -- a ring (no damage) then the pulse, every pulse_interval
  local function pulses(u, seconds)
    areas = {}
    for _ = 1, math.floor(seconds * 100) do u.t:update(0.01) end
    local rings, hits = {}, {}
    for _, a in ipairs(areas) do
      if a.dmg == 0 then rings[#rings + 1] = a else hits[#hits + 1] = a end
    end
    return rings, hits
  end
  local rings, hits = pulses(gp, 10)
  check(#rings >= 4 and #rings <= 5 and rings[1].r == 85 and rings[1].duration == 0.8, 'its ring: 85 px, for 0.8 s, every 2.4 s (' .. #rings .. ' in 10 s)')
  check(#hits >= 3 and hits[1].r == 85 and hits[1].dmg == 39, 'then its pulse, the whole of its damage')
  rings, hits = pulses(pw, 10)
  check(#rings == 3 and rings[1].r == PULSE_WALKER_RADIUS and rings[1].duration == PULSE_WALKER_TELEGRAPH and math.abs(hits[1].dmg - 26 * 0.9) < 1e-9, 'the pulse walker keeps its own pulse (' .. #rings .. ' in 10 s)')
  -- the sprayer: one shot every SPRAYER_INTERVAL at a random angle, straight,
  -- 0.8 of its damage; none dead, stunned or before it has settled
  do
    local shots = {}
    EnemyProjectile = function(args) shots[#shots + 1] = args end
    Helper.Time = {time = 0}
    unit_states = {stunned = 'stunned', frozen = 'frozen', idle = 'idle'}
    local seed = 7
    local real_float = random.float
    random.float = function(_, lo, hi) seed = (seed * 1103515245 + 12345) % 2147483648; return lo + (hi - lo) * seed / 2147483648 end
    yellow, white = {[0] = c, [3] = c}, {[0] = c}
    dofile('enemies/regular/sprayer.lua')
    dofile('enemies/miniboss/great_sprayer.lua')
    local function run(u, seconds)
      shots = {}
      for _ = 1, math.floor(seconds * 100 + 0.5) do Helper.Time.time = Helper.Time.time + 0.01; u.t:update(0.01) end
      return shots
    end
    local s = make_variant('sprayer', {size = 'special', level = 15, dmg = 26})
    s.class = 'special_enemy'
    check(SPRAYER_INTERVAL == 0.35 and SPRAYER_SPEED == 65 and SPRAYER_SHOT_W == 8 and SPRAYER_SHOT_H == 4 and SPRAYER_DAMAGE == 0.8 and SPRAYER_RANGE == 300, 'the sprayer\'s numbers: every 0.35 s, 65 px/s, 8 x 4, 0.8 of its damage, 300 px')
    local fired = run(s, 10)
    check(#fired >= 27 and #fired <= 29, 'it fires every 0.35 s, never stopping: ' .. #fired .. ' in 10 s')
    local f = fired[1]
    check(math.abs(f.damage - 26 * 0.8) < 1e-9 and f.v == 65 and f.width == 8 and f.height == 4 and f.max_distance == 300 and f.unit == s and f.x == s.x and f.y == s.y, 'a shot: 20.8 on level 15, straight from where it stands')
    -- a few hundred shots spread over the whole circle
    local octants = {}
    for _, shot in ipairs(run(s, 120)) do
      local o = math.floor(shot.r / (math.pi / 4)) % 8 + 1
      octants[o] = (octants[o] or 0) + 1
    end
    for o = 1, 8 do check((octants[o] or 0) >= 20, 'every eighth of the circle gets shots: ' .. o .. ': ' .. tostring(octants[o])) end
    s.state = 'stunned'
    check(#run(s, 2) == 0, 'none while stunned')
    s.state = 'frozen'
    check(#run(s, 2) == 0, 'or frozen')
    s.state = 'idle'
    s.silenced = true
    check(#run(s, 2) == 0, 'or silenced')
    s.silenced = nil
    check(#run(s, 2) >= 5, 'and it starts again')
    s.dead = true
    check(#run(s, 2) == 0, 'none once dead')
    -- one that came up on the stage holds its fire EMERGE_SETTLE
    EMERGE_SETTLE = EMERGE_SETTLE or 1
    local e = make_variant('sprayer', {size = 'special', level = 15, dmg = 26, emerged = true})
    local early = run(e, EMERGE_SETTLE - 0.05)
    check(#early == 0 and #run(e, 1) >= 2, 'one that came up holds its fire for ' .. EMERGE_SETTLE .. ' s, then sprays')
    -- the Great Sprayer: two shots a tick, larger
    local g = make_variant('great_sprayer', {level = 15, dmg = 26})
    check(g.class == 'miniboss' and g.miniboss_name == 'Great Sprayer' and g.outline_color, 'the Great Sprayer loads')
    local gs = run(g, 10)
    check(#gs >= 54 and #gs <= 58 and gs[1].width == 12 and gs[1].height == 6 and math.abs(gs[1].damage - 26 * 0.8) < 1e-9, 'two streams of larger shots: ' .. #gs .. ' in 10 s')
    check(gs[1].r ~= gs[2].r, 'each at its own angle')
    -- its marker can draw it rising: the body reads only x and y
    local drawn = 0
    graphics = graphics or {}
    local real_circle, real_line = graphics.circle, graphics.rectangle
    graphics.circle = function(x, y, r, col) assert(type(x) == 'number' and type(r) == 'number'); drawn = drawn + 1 end
    graphics.rectangle = function(x, y, w, h, rx, ry, col, lw) assert(type(w) == 'number' and type(h) == 'number'); drawn = drawn + 1 end
    -- it turns: a push by an angle round its own middle, and a pop
    local real_push, real_pop, depth, turns = graphics.push, graphics.pop, 0, 0
    graphics.push = function(x, y, r) assert(x == 50 and y == 60 and type(r) == 'number' and r >= 0 and r < 2 * math.pi); depth = depth + 1; turns = turns + 1 end
    graphics.pop = function() depth = depth - 1 end
    enemy_to_class.sprayer.draw_body({x = 50, y = 60}, c)
    check(turns == 1 and depth == 0 and SPRAYER_SPIN > 0, 'the sprayer\'s body turns, and leaves the transform as it found it')
    graphics.push, graphics.pop = function() end, function() end
    enemy_to_class.sprayer.draw_body({x = 50, y = 60}, c, 2, 1)
    check(drawn == 6, 'its body draws from x and y alone (a marker can rise it)')
    graphics.circle, graphics.rectangle = real_circle, real_line
    random.float = real_float
    -- its shots go with their wave: a blast, the level's end, leaving
    local src = read('enemies/regular/shooter.lua')
    local a = src:find('function Enemy_Projectile_Wave_Over', 1, true)
    local b = src:find('function EnemyProjectile:update', 1, true)
    check(a and b and src:find('if Enemy_Projectile_Wave_Over(self) then self.dead = true; return end', b, true), 'the enemy projectile asks whether its wave is over every frame')
    assert(loadstring(src:sub(a, b - 1)))()
    local arena = {spawn_epoch = 3}
    main.current.current_arena = arena
    local p = {arena = arena, epoch = 3}
    check(Enemy_Projectile_Wave_Over(p) == false, 'a shot in its wave flies on')
    arena.spawn_epoch = 4
    check(Enemy_Projectile_Wave_Over(p), 'a blast takes it away')
    arena.spawn_epoch = 3; arena.level_cleared = true
    check(Enemy_Projectile_Wave_Over(p), 'so does the level\'s end')
    arena.level_cleared = nil; arena.died = true
    check(Enemy_Projectile_Wave_Over(p), 'and the party falling')
    arena.died = nil; main.current.current_arena = {}
    check(Enemy_Projectile_Wave_Over(p), 'and the arena being left')
    check(Enemy_Projectile_Wave_Over({}) == false, 'one fired outside an arena flies on')
    main.current.current_arena = nil
  end
  -- registered as the game loads them
  for _, t in ipairs({'great_mortar', 'great_pulse_walker', 'great_sprayer'}) do
    check(includes:find("require 'enemies/miniboss/" .. t .. "'", 1, true) and includes:find("require 'enemies/miniboss/variant'", 1, true), t .. ' is required')
    check(includes:find("require 'enemies/miniboss/variant'", 1, true) > includes:find("require 'enemies/regular/pulse_walker'", 1, true), 'after the enemies it is made from')
    check(enemy_type_to_stats[t] and round_power(t) and sizes_block:find("['" .. t .. "'] = 'miniboss'", 1, true) and read('enemies/enemy_utils.lua'):find('miniboss = {x = 34, y = 34}', 1, true), t .. ' has stats, a round power and the miniboss size')
  end
  for level, m in pairs(PRESTIGE_MINIBOSS_WAVES) do
    check(enemy_to_class[m.type] and MINIBOSS_NAMES[m.type] == m.name, 'level ' .. level .. '\'s miniboss is a loaded type with its name')
  end
  -- the laser: a 2 s charge, the last 1.5 s locked, a beam that lingers
  Laser_Spell = {}
  local l = make('laser', {body = {setType = function(self, kind) self.kind = kind end}})
  local data = l.attack_options[1].spelldata
  check(l.attack_options[1].spellclass == Laser_Spell and data.charge_duration == 2 and data.lock_last_duration == 1.5
    and data.fire_duration == 0.35 and data.face_beam and data.damage_troops and l.draw_body, 'the laser loads')
  -- it stands where it rose: a static body, knockback-immune, held in
  -- place, never moving, firing whenever the beam is ready
  check(l.body.kind == 'static' and l.knockback_immune and l.holds_position and l.movement_options[1] == MOVEMENT_TYPE_NONE and MOVEMENT_TYPE_NONE, 'a laser is static')
  local attack = l.attack_options[1]
  local kind, what = l:custom_action_selector({attack}, {MOVEMENT_TYPE_SEEK})
  check(kind == 'attack' and what == attack, 'it fires when ready')
  check(l:custom_action_selector({}, {MOVEMENT_TYPE_SEEK}) == 'retry', 'and otherwise waits, never moves')
  check(Enemy_Spawn_Style('laser') == 'emerge' and Enemy_Spawn_Style('tank') == 'emerge' and Enemy_Spawn_Style('swarmer') == nil, 'it comes up out of the ground, as the tank does; swarmers walk in')
  check(Enemy_Spawn_Delay('laser') == EMERGE_TELEGRAPH + EMERGE_RISE and Enemy_Spawn_Delay('swarmer') == WAVE_SPAWN_WARNING_TIME, 'after its telegraph and rise')
  -- knockback does nothing to it (Helper.Unit's enemy knockback, as written)
  local src = read('helper/helper_unit.lua')
  local a = src:find('function Helper.Unit:apply_knockback_enemy', 1, true)
  local b = src:find('function Helper.Unit:apply_knockback(', 1, true)
  local saved = Helper.Unit
  Helper.Unit = {}
  assert(loadstring(src:sub(a, b - 1)))()
  local pushed = false
  l.get_velocity = function() return 0, 0 end
  l.apply_impulse = function() pushed = true end
  Helper.Unit:apply_knockback_enemy(l, 500, 0)
  check(not pushed, 'knockback never moves it')
  Helper.Unit = saved
  -- the splitter: three swarmers, but not from the blast or across it
  local spawned = {}
  Enemy = function(args) spawned[#spawned + 1] = args end
  local arena = {t = Trigger(), spawn_epoch = 1, main = {}, spawn_manager = {pending_spawns = 0}}
  main.current.current_arena = arena
  local s = make('splitter')
  s.state_change_functions['death'](s)
  check(arena.spawn_manager.pending_spawns == 3, 'a splitter readies three')
  arena.t:update(0.1)
  check(#spawned == 3 and spawned[1].type == 'swarmer' and arena.spawn_manager.pending_spawns == 0, 'and they come')
  local blasted = make('splitter', {no_core_drop = true})
  blasted.state_change_functions['death'](blasted)
  arena.t:update(0.1)
  check(#spawned == 3, 'one the blast killed does not split')
  local late = make('splitter')
  late.state_change_functions['death'](late)
  arena.spawn_epoch = 2
  arena.t:update(0.1)
  check(#spawned == 3 and arena.spawn_manager.pending_spawns == 0, 'nor across a blast')
  -- a pack member: a crossing one walks a heading; a chasing one seeks like
  -- any swarmer, wanders less, and shares its pack's target
  SC2_Pixels = SC2_Pixels or function(u) return u * 30 end
  grey = {[0] = c}
  local walker = make('swarmer', {crossing = true, crossing_pack = {}})
  check(walker.movement_options[1] == MOVEMENT_TYPE_PATH_ACROSS and walker.contact_attack, 'a crossing member walks across, and bites')
  local pack = {chase = true}
  local chaser = make('swarmer', {crossing_pack = pack})
  check(chaser.movement_options == nil and chaser.seek_wander_mult < 0.6 and chaser.contact_attack, 'a chasing member seeks, wanders less, and bites')
  Unit = Object:extend(); GameObject, Physics = GameObject or {}, Physics or {}
  dofile('enemies/enemy.lua')
  local troops = {{x = 10, y = 0}, {x = 300, y = 0}}
  Helper.Target.get_closest_enemy = function(_, u)
    local best, bd
    for _, t in ipairs(troops) do
      if not t.dead then
        local d = math.abs(t.x - u.x)
        if not bd or d < bd then best, bd = t, d end
      end
    end
    return best
  end
  local m1, m2 = {x = 0, y = 0, crossing_pack = pack}, {x = 290, y = 0, crossing_pack = pack}
  check(Enemy.acquire_target_seek(m1) and Enemy.acquire_target_seek(m2) and m1.target == troops[1] and m2.target == troops[1], 'pack-mates chase one troop')
  troops[1].dead = true
  check(Enemy.acquire_target_seek(m2) and m2.target == troops[2] and Enemy.acquire_target_seek(m1) and m1.target == troops[2], 'and the next once it falls')

  -- the dart: one that explodes drops nothing
  usurer1 = {play = function() end}
  GroundFlash, HitCircle, HitParticle = function() end, function() end, function() end
  main.current.friendlies = {}
  main.current.effects = {}
  main.current.main = {get_objects_in_shape = function() return {} end}
  local d = make('dart', {state_always_run_functions = {}})
  d.die = function(self) self.died = true end
  d:explode()
  check(d.died and d.no_core_drop and d.exploded, 'an exploding dart drops no cores')

  -- the arcspread: four bands of arcs in a ring, a random start angle, each
  -- band hitting a troop once; arcs go with the wave that loosed them
  do
    local src = read('helper/spells/v2/instants.lua')
    local a = src:find('Arcspread = Object:extend()', 1, true)
    local b = src:find('Avalanche = Object:extend()', 1, true)
    check(a and b, 'the arcspread spell is found')
    check(enemy_attack_cooldowns.arcspread == 3 and enemy_cast_times.arcspread == cast_times['instant'], 'an arcspread looses a ring every 3 s: with 10 s a ring, about three in the air')
    GameObject = {init_game_object = function(self, args)
      for k, v in pairs(args or {}) do self[k] = v end
      self.t = Trigger()
      self.spring = {x = 1}
    end, update_game_object = function(self, dt) self.t:update(dt) end}
    Physics = {}
    get_dmg_value = function(v) if type(v) == 'function' then return v() end return v end
    Helper.Geometry = {
      move_point_radians = function(_, x, y, r, d) return x + math.cos(r) * d, y + math.sin(r) * d end,
      move_point = function(_, x, y, r, d) return x + math.cos(r) * d, y + math.sin(r) * d end,
    }
    local hits_by = {}
    local troop = {x = 0, y = 0, hit = function(self, dmg, from) hits_by[#hits_by + 1] = dmg end}
    Line = function(...) return {...} end
    local arena = {spawn_epoch = 4}
    main.current.current_arena = arena
    main.current.main = {get_objects_by_classes = function() return {troop} end}
    friendly_classes = {}
    table.contains = table.contains or function(t, v) for i, u in ipairs(t) do if u == v then return i end end end
    main.current.effects = {}
    dot1 = {play = function() end}
    white = {[0] = {clone = function(self) return self end}}
    local made = {}
    local uid = 1000
    random = {float = function(_, lo, hi) return lo + (hi - lo) * 0.37 end, int = function(_, lo) return lo end, uid = function() uid = uid + 1; return uid end}
    assert(loadstring(src:sub(a, b - 1)))()
    local real_arc = DamageArc
    DamageArc = function(args) local o = setmetatable({}, {__index = real_arc}); real_arc.init(o, args); made[#made + 1] = o; return o end
    local spell = setmetatable({}, {__index = Arcspread})
    Arcspread.init(spell, {x = 0, y = 0, unit = {}, color = c, damage = function() return 26 end, pierce = 0, thickness = 2, numArcs = 4, speed = 40})
    check(#made == 8 and spell.dead, 'four bands of two arcs, the spell gone at once')
    check(math.abs(made[1].angle - (2 * math.pi * 0.37 + math.pi / 2)) < 1e-9, 'from a random start angle, a quarter-turn apart')
    check(made[1].targets_hit == made[2].targets_hit and made[1].targets_hit ~= made[3].targets_hit, 'the two arcs of a band share their hits')
    check(made[1].speed == 40 and made[1].duration == 10 and made[1].damage == 26 and made[1].grow, 'growing at 40 px/s for 10 s, 26 a hit')
    -- hits are by the drawn curve, not the straight line between its ends
    do
      local arc = setmetatable({x = 0, y = 0, radius = 200, angle = 0, width = math.pi / 4}, {__index = real_arc})
      local mid = math.pi / 8
      check(arc:touches(200 * math.cos(mid), 200 * math.sin(mid), 5), 'a troop on the middle of the curve is hit')
      check(not arc:touches(185 * math.cos(mid), 185 * math.sin(mid), 5), 'one 15 px inside it, where the straight line was, is not')
      check(not arc:touches(215 * math.cos(mid), 215 * math.sin(mid), 5), 'nor one 15 px outside')
      check(arc:touches(200, -3, 5) and arc:touches(200 * math.cos(math.pi / 4 + 0.02), 200 * math.sin(math.pi / 4 + 0.02), 5), 'a body overlapping either end is hit')
      check(not arc:touches(200 * math.cos(-0.3), 200 * math.sin(-0.3), 5) and not arc:touches(-200, 0, 5), 'and nothing outside its sweep')
    end
    -- the troop stands on the first band's leading arc
    troop.x = made[1].x + math.cos(made[1].angle + made[1].width / 2) * (made[1].radius + 4)
    troop.y = made[1].y + math.sin(made[1].angle + made[1].width / 2) * (made[1].radius + 4)
    made[3]:update(0.1)
    check(#hits_by == 0 and not made[3].in_death_flash, 'another band, pointing elsewhere, passes it by')
    made[1]:update(0.1)
    made[2]:update(0.1)
    check(#hits_by == 1 and hits_by[1] == 26, 'a band hits a troop once: ' .. #hits_by)
    arena.spawn_epoch = 5
    made[5]:update(0.1)
    check(made[5].dead, 'a wave\'s blast takes its arcs away')
    arena.spawn_epoch = 4
    arena.level_cleared = true
    made[7]:update(0.1)
    check(made[7].dead, 'and so does the level ending')
    DamageArc = real_arc
  end

  -- every type the levels send that comes up on the stage: its marker can
  -- be made, updated through the telegraph and the rise, and drawn, with the
  -- type's real functions loaded and every draw call checked
  do
    enemy_type_to_size = assert(loadstring('return ' .. sizes_block))()
    local saved_shape = Set_Enemy_Shape
    dofile('enemies/enemy_utils.lua')
    Set_Enemy_Shape = saved_shape
    local emerging = {}
    for _, pools in ipairs({LEVEL_SPAWN_POOLS, BENCHED_LEVEL_POOLS}) do
      for _, cfg in pairs(pools) do
        for t in pairs(Level_Uses(cfg)) do
          if not LEVEL_SWARM_FORMS[t] and Enemy_Spawn_Style(t) == 'emerge' then emerging[t] = true end
        end
      end
    end
    check(emerging.arcspread and emerging.mortar and emerging.dart and emerging.laser and emerging.sprayer and not emerging.pulse_walker and emerging.tank and not emerging.swarmer, 'the specials and the tank come up on the stage (the sprayer too); swarmers do not')
    local function num(v, what) assert(type(v) == 'number' and v == v, 'bad ' .. what .. ': ' .. tostring(v)) end
    local function col(c, what) assert(type(c) == 'table', 'bad colour for ' .. what) end
    local calls = 0
    graphics = {
      push = function(x, y, r, sx, sy) num(x, 'push x'); num(y, 'push y'); num(sx or 1, 'push scale') end,
      pop = function() end,
      polygon = function(v, c) for _, n in ipairs(v) do num(n, 'polygon') end; col(c, 'polygon'); calls = calls + 1 end,
      rectangle = function(x, y, w, h, rx, ry, c) num(x, 'rect x'); num(w, 'rect w'); num(h, 'rect h'); col(c, 'rect'); calls = calls + 1 end,
      circle = function(x, y, r, c) num(x, 'circle x'); num(r, 'circle r'); col(c, 'circle'); calls = calls + 1 end,
      gradient_circle = function(x, y, r, a, b) num(r, 'glow r'); col(a, 'glow'); col(b, 'glow'); calls = calls + 1 end,
    }
    bg = bg or {}
    bg[0] = bg[0] or {r = 0, g = 0, b = 0, a = 1}
    EmergeMarker.init_game_object = GameObject.init_game_object
    EmergeMarker.update_game_object = GameObject.update_game_object
    local arena = {spawn_epoch = 1, effects = {}, spawn_manager = {pending_spawns = 1}, emerging = {}}
    local made_enemy
    Spawn_Enemy = function(a, t, p, _, _, extra) made_enemy = {type = t, x = p.x, y = p.y, extra = extra, attack_cooldown_timer = 0,
      set_attack_cooldown_timer = function(self, v) self.attack_cooldown_timer = v end}; return made_enemy end
    HitParticle = function() end
    earth2 = nil
    local color = {r = 0.4, g = 0.6, b = 1, a = 1, clone = function(self) return {r = self.r, g = self.g, b = self.b, a = self.a, clone = self.clone} end}
    local n = 0
    for t in pairs(emerging) do
      if not enemy_to_class[t] then dofile('enemies/regular/' .. t .. '.lua') end
      check(enemy_to_class[t], t .. ' is loaded')
      local m = EmergeMarker{group = {}, arena = arena, x = 200, y = 100, r = 0.5, enemy_type = t, epoch = 1, color = color}
      check(m.rs == Emerge_Radius(t) and m.rs >= 10, t .. ': a telegraph of its size (' .. m.rs .. ')')
      check(m.draw_body ~= nil, t .. ': something to rise')
      local steps = 0
      made_enemy = nil
      while not m.dead and steps < 200 do
        m:update(0.05)
        m:draw_ground()
        m:draw()
        steps = steps + 1
      end
      check(m.dead and made_enemy and made_enemy.type == t and made_enemy.extra.emerged, t .. ': the marker draws, rises and makes the enemy')
      check(made_enemy.attack_cooldown_timer >= EMERGE_SETTLE, t .. ': which waits before its first attack')
      arena.spawn_manager.pending_spawns = 1
      n = n + 1
    end
    check(n >= 10 and calls > 0, n .. ' types make their markers')
    check(Emerge_Radius('pulsar') > Emerge_Radius('mortar') and Emerge_Radius('mortar') > Emerge_Radius('small_archer'), 'a telegraph is the size of its enemy')
    check(Enemy_Spawn_Style('great_mortar') == nil and Enemy_Spawn_Style('great_pulse_walker') == nil, 'the minibosses keep their own arrival')
  end
end

for _, line in ipairs(report) do print(line) end
print('level_design: ' .. passed .. ' checks passed')
