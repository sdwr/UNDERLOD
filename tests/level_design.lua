-- The eight non-boss levels: every enemy a level names exists and is
-- registered, has stats, a class that drops cores and a round power; the
-- set has levels with and without swarmers and two with crossing packs; a
-- level without swarmers can fill its quotas from its refilling slots; the
-- crossing packs' pure parts (entry, heading, formation, sizes, cap). Prints
-- each wave's arithmetic.   lua tests/level_design.lua
unpack = unpack or table.unpack
math.atan2 = math.atan2 or math.atan
loadstring = loadstring or load
gw, gh = 480, 270
state = {}
dofile('engine/game/object.lua')
dofile('engine/math/math.lua')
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

local NON_BOSS = {1, 2, 3, 4, 7, 8, 9, 10}
check(#PRESTIGE_LEVELS == 10 and PRESTIGE_LEVELS[5] == 6 and PRESTIGE_LEVELS[10] == 11, 'the grid: ten places, bosses at 5 and 10')
for i, level in ipairs(NON_BOSS) do
  check(PRESTIGE_LEVELS[i <= 4 and i or i + 1] == level, 'place order')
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

-- place 1 stays swarmers and a tank
do
  local cfg = LEVEL_SPAWN_POOLS[1]
  local n = 0
  for _ in pairs(cfg.spawn_director.setpoints) do n = n + 1 end
  check(n == 2 and cfg.spawn_director.setpoints.swarmer == 15 and cfg.spawn_director.setpoints.tank == 1
    and not cfg.specials and not cfg.spawn_director.crossing, 'place 1: swarmers and a tank')
end

-- with and without swarmers, and crossing packs
local with, without, crossing = 0, 0, 0
for _, level in ipairs(NON_BOSS) do
  local _, swarmers = level_types(level)
  if swarmers then with = with + 1 else without = without + 1 end
  if LEVEL_SPAWN_POOLS[level].spawn_director.crossing then crossing = crossing + 1 end
end
check(with >= 2 and without >= 2 and crossing >= 2, 'levels with swarmers ' .. with .. ', without ' .. without .. ', with crossing packs ' .. crossing)
-- every level pairs 2 to 4 types (crossing packs count as one)
for _, level in ipairs(NON_BOSS) do
  local cfg = LEVEL_SPAWN_POOLS[level]
  local n = 0
  for slot in pairs(cfg.spawn_director.setpoints) do n = n + 1 end
  if cfg.spawn_director.crossing then n = n + 1 end
  n = n + #(cfg.specials or {})
  check(n >= 2 and n <= 4, 'level ' .. level .. ' pairs ' .. n .. ' types')
end

-- the rosters the level list shows
local ROSTERS = {
  [1] = 'Swarmer,Tank',
  [2] = 'Swarmer,Small archer,Pulsar',
  [3] = 'Crossing pack,Mortar',
  [4] = 'Swarmer,Dart,Splitter',
  [7] = 'Tank,Sniper',
  [8] = 'Crossing pack,Laser',
  [9] = 'Pulse walker,Roach',
  [10] = 'Swarmer,Slime,Spawner',
}
for level, want in pairs(ROSTERS) do
  local got = table.concat(Prestige.level_roster(level), ',')
  check(got == want, 'level ' .. level .. ' roster: ' .. got)
end

-- the arithmetic: hp, cores and the quota of each wave, at 66 dps
local MARINE_SHOT, VOLLEYS = 13.5, 3 / 0.61
local function enemy_numbers(t, level)
  local class = class_of(t)
  local stats = enemy_type_to_stats[t] or {}
  local hp
  if class == 'regular_enemy' then hp = SCALED_ENEMY_HP(level, REGULAR_ENEMY_HP) * (stats.hp or 1)
  else hp = SCALED_ENEMY_HP(level, SPECIAL_ENEMY_HP) * (stats.hp or 1) * PRESTIGE_SPECIAL_HP end
  local def = stats.base_def or 25
  local swarmer_hp = SCALED_ENEMY_HP(level, REGULAR_ENEMY_HP) * enemy_type_to_stats.swarmer.hp
  local per_shot = MARINE_SHOT * 100 / (100 + def)
  return {hp = hp, ehp = hp * (100 + def) / 100, cores = Prestige.drop_count(class, hp, swarmer_hp),
    shots = math.ceil(hp / per_shot - 1e-9)}
end
check(enemy_numbers('swarmer', 1).cores == 1 and enemy_numbers('swarmer', 1).shots == 3, 'a swarmer: one core, three shots')
check(enemy_numbers('tank', 1).cores == 5 and enemy_numbers('dart', 1).shots == 3 and enemy_numbers('dart', 1).cores == 5, 'a tank and a dart: five cores')

local report = {}
for _, level in ipairs(NON_BOSS) do
  local cfg = LEVEL_SPAWN_POOLS[level]
  local d = cfg.spawn_director
  local _, swarmers = level_types(level)
  for wave = 1, Prestige.level_waves(level) do
    local s = Prestige.wave_scale(level, wave)
    local quota = Prestige.wave_quota(level, wave)
    -- the refilling field: each slot at its cap, crossing packs at theirs
    local field = {}
    for slot, sp in pairs(d.setpoints) do
      field[#field + 1] = {t = slot, n = (slot == 'swarmer') and Prestige.swarm_cap(sp, s) or Prestige.slot_cap(sp, s)}
    end
    if d.crossing then field[#field + 1] = {t = 'swarmer', n = Crossing_Cap(Crossing_Config(d.crossing), s), crossing = true} end
    table.sort(field, function(a, b) return a.t < b.t end)
    local cores, ehp, shots, kills, line = 0, 0, 0, 0, {}
    for _, f in ipairs(field) do
      local e = enemy_numbers(f.t, level)
      cores, ehp, shots, kills = cores + f.n * e.cores, ehp + f.n * e.ehp, shots + f.n * e.shots, kills + f.n
      line[#line + 1] = (f.crossing and 'crossing' or f.t) .. ' ' .. f.n
    end
    -- a refilling field can always fill the quota; a level without swarmers
    -- holds at least a quarter of wave 1's quota in cores at once
    check(cores > 0, 'level ' .. level .. ' wave ' .. wave .. ' drops cores')
    if not swarmers then
      check(cores >= PRESTIGE_WAVE_QUOTA / 4, 'level ' .. level .. ' wave ' .. wave .. ' holds ' .. cores .. ' cores')
      for slot, sp in pairs(d.setpoints) do
        check(Prestige.slot_cap(sp, s) >= 1, 'level ' .. level .. ': ' .. slot .. ' refills')
      end
    end
    -- killed in the same mix as the field
    local mixes = quota / cores
    report[#report + 1] = string.format('level %2d (place %d) wave %d: %-34s quota %2d = %4.1f kills, %5.0f hp (%3.0f s at 66 dps; %4.1f s by shots)',
      level, Prestige.level_number(level), wave, table.concat(line, ', '), quota, mixes * kills, mixes * ehp, mixes * ehp / 66, mixes * shots / VOLLEYS)
    if wave == 1 then
      check(mixes * ehp / 66 >= 5 and mixes * ehp / 66 <= 75, 'level ' .. level .. ' wave 1 takes a sane time: ' .. mixes * ehp / 66)
    end
  end
end

-- crossing packs: config, entry, heading, formation, size, cap
do
  local c = Crossing_Config({size = 5})
  check(c.size[1] == 5 and c.size[2] == 5 and c.every == CROSSING_DEFAULTS.every and c.reenter == false and #c.edges == 4, 'defaults fill in')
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
  check(seen.left and seen.right and seen.top and seen.bottom, 'from every edge')
  -- formation: ranks of three, square to the heading, spacing apart
  local f = Crossing_Formation({x = 0, y = 100}, 0, 7, 16, 3)
  check(f[1].y == 84 and f[2].y == 100 and f[3].y == 116 and f[1].x == 0 and f[3].x == 0, 'a first rank of three abreast')
  check(f[4].x == -16 and f[6].x == -16 and f[7].x == -32 and f[7].y == 100, 'later ranks behind, a lone last one centred')
  -- sizes and cap grow with the wave
  check(Crossing_Pack_Size(5, 1) == 5 and Crossing_Pack_Size(5, 1.15) == 6 and Crossing_Pack_Size(7, 1.3225) == 9, 'pack sizes by the wave')
  local c3 = Crossing_Config(LEVEL_SPAWN_POOLS[3].spawn_director.crossing)
  check(Crossing_Cap(c3, 1) == 14 and Crossing_Cap(c3, 1.15) == 16 and Crossing_Cap(c3, 1.3225) == 18, 'level 3: 14, 16, 18 crossing at most')
  check(c3.aim == 'party' and not c3.reenter, 'level 3 packs aim at the party and leave')
  local c8 = Crossing_Config(LEVEL_SPAWN_POOLS[8].spawn_director.crossing)
  check(c8.aim == 'center' and c8.reenter, 'level 8 packs cross the middle and come back')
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
  check(#volleys == 1 and volleys[1].num_shots == 3 and volleys[1].target_offset == 35 and volleys[1].spell_duration == 0 and volleys[1].target == troop, 'its first volley, halfway into its cadence')
  m.t:update(enemy_attack_cooldowns.mortar)
  check(#volleys == 2, 'then one every ' .. enemy_attack_cooldowns.mortar .. ' s')
  m.dead = true
  m.t:update(enemy_attack_cooldowns.mortar)
  check(#volleys == 2, 'none once dead')
  -- the laser: a 2 s charge, the last 1.5 s locked, a beam that lingers
  Laser_Spell = {}
  local l = make('laser')
  local data = l.attack_options[1].spelldata
  check(l.attack_options[1].spellclass == Laser_Spell and data.charge_duration == 2 and data.lock_last_duration == 1.5
    and data.fire_duration == 0.8 and data.face_beam and data.damage_troops and l.draw_body, 'the laser loads')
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
end

for _, line in ipairs(report) do print(line) end
print('level_design: ' .. passed .. ' checks passed')
