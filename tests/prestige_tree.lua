-- Logic tests for the prestige tree. No LOVE needed:
--   lua tests/prestige_tree.lua     (run from the repo root)
unpack = unpack or table.unpack
math.atan2 = math.atan2 or math.atan
state = {}
dofile('items/constants.lua')
dofile('items/items_v2.lua')
Is_Boss_Level = function(level) return (level == 6 and 'stompy') or (level == 11 and 'dragon') or nil end
pcall(dofile, 'spawns/levelmanager.lua')
SCALED_ENEMY_HP = function(level, base) return base end
SCALED_ENEMY_DAMAGE = function(level, base) return base end
dofile('prestige/prestige.lua')
dofile('prestige/svg_path.lua')

local passed = 0
local function check(cond, msg)
  if not cond then error('FAILED: ' .. msg, 2) end
  passed = passed + 1
end

-- the tree itself
check(#Prestige.NODES == 52, 'tree has 52 nodes, got ' .. #Prestige.NODES)
local seen = {}
for _, n in ipairs(Prestige.NODES) do
  check(not seen[n.id], 'duplicate id ' .. n.id)
  seen[n.id] = true
  check(type(n.cost) == 'number' and n.cost >= 0, 'cost on ' .. n.id)
  local r = Prestige.RADIUS[n.shape]
  check(math.abs(n.x) + r <= Prestige.VIEW.w/2 - 60 and math.abs(n.y) + r <= Prestige.VIEW.h/2 - 40, n.id .. ' fits inside the view')
  if n.shape ~= 'bead' then
    check(Prestige.ICON[n.icon] ~= nil, n.id .. ' has an icon')
  end
  if n.kind == 'item' then check(ITEM_SETS[n.set] ~= nil, n.id .. ' names a real set: ' .. tostring(n.set)) end
  for _, l in ipairs(n.links) do check(l == 'start' or Prestige.NODE[l], n.id .. ' links to a real node') end
end
for i, a in ipairs(Prestige.NODES) do
  for j, b in ipairs(Prestige.NODES) do
    if i < j then
      local d = math.sqrt((a.x - b.x)^2 + (a.y - b.y)^2)
      check(d >= Prestige.RADIUS[a.shape] + Prestige.RADIUS[b.shape] + 20, a.id .. ' and ' .. b.id .. ' crowd each other (' .. d .. ')')
    end
  end
end

-- every icon reads as a path that stays on its 24 by 24 grid
for name, d in pairs(Prestige.ICON) do
  local paths = SvgPath.parse(d)
  check(#paths >= 1, name .. ' icon has something to draw')
  for _, p in ipairs(paths) do
    check(#p.points >= 4 and #p.points % 2 == 0, name .. ' icon subpath has points')
    for _, v in ipairs(p.points) do check(v == v and v >= 0.5 and v <= 23.5, name .. ' icon stays on the grid: ' .. tostring(v)) end
  end
end
local ring = SvgPath.parse('M12 3a9 9 0 1 0 .01 0')[1].points
local far = 0
for k = 1, #ring, 2 do far = math.max(far, math.abs(math.sqrt((ring[k] - 12)^2 + (ring[k + 1] - 12)^2) - 9)) end
check(far < 0.05, 'an arc that is nearly a whole circle keeps its radius (' .. far .. ')')
local c = SvgPath.parse('M0 0c0-2 1-3.2 2-4.2 0 1.6.8 2.6 1.8 2.6')[1].points
check(math.abs(c[#c - 1] - 3.8) < 1e-9 and math.abs(c[#c] + 1.6) < 1e-9, 'repeated relative curves end where they should')

-- a new save
local p = Prestige.data()
check(p.cores == 0 and Prestige.has('archer'), 'new save holds the archer and no cores')
check(Prestige.held_count() == 1, 'one node held')
local units = Prestige.build_units()
check(#units == 1 and units[1].character == 'archer' and units[1].level == 1, 'party is one level-1 archer')
check(Prestige.visible('archer_a1') and Prestige.visible('sword'), 'neighbours of held nodes show')
check(not Prestige.visible('archer_a2') and not Prestige.visible('sword_a1'), 'the rest is hidden')

-- buying
check(Prestige.blocked_reason('archer_a1') == 'cores', 'cannot buy with no cores')
p.cores = 1000
check(Prestige.blocked_reason('archer_a2') == 'not_connected', 'cannot skip along a path')
check(Prestige.buy('archer_a1') and p.cores == 980, 'bead costs 20 (2 scaled by PRESTIGE_PRICE_SCALE)')
check(Prestige.NODE['archer'].cost == 0 and Prestige.NODE['sword'].cost == 50 and Prestige.NODE['archer_a3'].cost == 50 and Prestige.NODE['laser_l3'].cost == 240, 'every price is scaled, the archer stays free')
check(Prestige.buy('archer_a2') and Prestige.buy('archer_a3') and Prestige.buy('archer_an'), 'walk the arm')
check(Prestige.whole_tree_shown() and Prestige.visible('laser_y'), 'whole tree opens at four nodes')
check(Prestige.buy('archer_l2') and Prestige.buy('archer_l3'), 'unit levels')
units = Prestige.build_units()
check(units[1].level == 3, 'archer is level 3')
local n = 0
for _, item in pairs(units[1].items) do n = n + 1; check(item.sets[1] ~= nil and item.colors[1] ~= nil, 'item has a set and a colour') end
check(n == 4, 'archer carries four items')
check(units[1].items[1].sets[1] == 'damage' and units[1].items[4].sets[1] == 'multi_shot', 'items follow the nodes')

-- The arena deep-copies units with the engine's table.copy, which follows
-- metatables: an object anywhere in a unit (a Color, say) overflows the stack.
local function plain(t, path)
  if type(t) ~= 'table' then return end
  check(getmetatable(t) == nil, 'units are plain data, but ' .. path .. ' has a metatable')
  for k, v in pairs(t) do plain(v, path .. '.' .. tostring(k)) end
end
Get_Basic_Unit = function(c) return {character = c, level = 1, items = {}, color = setmetatable({}, {__index = {}})} end
plain(Prestige.build_units(), 'units')
Get_Basic_Unit = nil

-- no cap on set pieces: a unit carries every set node it holds
p.cores = p.cores + 1000
check(Prestige.buy('archer_b1') and Prestige.buy('archer_b2'), 'six set pieces')
check(Prestige.unit_item_count('archer') == 6, 'six items')
check(Prestige.buy('archer_b3') and Prestige.buy('archer_x'), 'a seventh and an eighth are bought like any other')
units = Prestige.build_units()
n = 0
for _, item in pairs(units[1].items) do n = n + 1 end
check(n == 8 and units[1].items[7].sets[1] == 'aspd' and units[1].items[8].sets[1] == 'bloodlust', 'and the unit carries all eight')

-- the party cap
check(Prestige.buy('sword') and Prestige.buy('shotgun'), 'second and third unit')
check(Prestige.blocked_reason('laser') == 'party_full', 'fourth unit refused')
check(#Prestige.build_units() == 3, 'party of three')

-- refunds
check(not Prestige.can_refund('archer'), 'the free unit is kept')
check(not Prestige.can_refund('archer_a1'), 'a node others hang from is kept')
check(not Prestige.can_refund('archer_l2'), 'level 2 is kept while level 3 hangs from it')
local before = p.cores
check(Prestige.refund('archer_an') and p.cores == before + 80, 'a leaf comes back for its price')
check(Prestige.refund('shotgun') and Prestige.can_buy('laser'), 'handing a unit back frees its place')

-- zones
check(Prestige.zone_length(1) == 6 and Prestige.zone_length(2) == 5 and Prestige.zone_length(3) == 6, 'zone lengths, and they come round again')
check(Prestige.content_level(1, 1) == 1 and Prestige.content_level(2, 5) == 11 and Prestige.content_level(3, 6) == 6, 'a place in a zone is an authored level')
check(Prestige.zone_boss(1) == 'Stompy' and Prestige.zone_boss(2) == 'Dragon', 'each zone ends in its boss')
if LEVEL_SPAWN_POOLS then
  local roster = table.concat(Prestige.zone_roster(1), ',')
  check(roster:find('Swarmer') and roster:find('Tank'), 'the roster is read from the spawn tables: ' .. roster)
end
check(Prestige.zone_pool == nil and Prestige.challenge_budget == nil and Prestige.record == nil and Prestige.tree_value == nil, 'the pool and challenge economy is gone')

-- level length: a countdown that grows with the place in the zone
check(Prestige.level_seconds(1) == 20 and Prestige.level_seconds(2) == 22 and Prestige.level_seconds(5) == 28, 'levels last 20s, then 2s more each place')

-- drops: how many particles of what value
check(Prestige.core_value(1) == 1 and Prestige.core_value(2) == 3 and Prestige.core_value(3) == 9, 'a particle is worth 3^(zone-1)')
local function sum(t) local s = 0; for _, v in ipairs(t) do s = s + v end; return s end
local d = Prestige.drop_values('regular_enemy', 1)
check(#d == 1 and d[1] == 1, 'a regular enemy drops one core in zone 1')
d = Prestige.drop_values('special_enemy', 1)
check(#d == 5 and sum(d) == 5, 'a special drops five')
d = Prestige.drop_values('special_enemy', 2)
check(#d == 5 and sum(d) == 15 and d[1] == 3, 'worth three each in zone 2')
d = Prestige.drop_values('miniboss', 1)
check(#d == 8 and sum(d) == 10 and d[1] == 2 and d[2] == 2 and d[3] == 1 and d[8] == 1, 'a miniboss folds ten into eight particles')
d = Prestige.drop_values('boss', 2)
check(#d == 8 and sum(d) == 120 and d[1] == 15, 'a zone 2 boss drops 40 particles worth of value in eight')
d = Prestige.drop_values('boss', 3)
check(#d == 8 and sum(d) == 360, 'and the zone 3 boss 360')
check(#Prestige.drop_values('enemy_critter', 1) == 0 and #Prestige.drop_values(nil, 1) == 0, 'critters and unknown classes drop nothing')

-- pickup: the nearest living troop within the radius pulls a particle in
local teams = {
  {troops = {{x = 100, y = 100}, {x = 110, y = 100, dead = true}}},
  {troops = {{x = 120, y = 100}}},
}
local troops = Prestige.living_troops(teams)
check(#troops == 2, 'dead troops are left out')
check(Prestige.pickup_target(112, 100, troops) == teams[2].troops[1], 'the nearest living troop takes it, not the dead one nearer')
check(Prestige.pickup_target(100, 100 + PRESTIGE_PICKUP_RADIUS + 1, troops) == nil, 'nothing outside the radius')
check(Prestige.pickup_target(100, 100 + PRESTIGE_PICKUP_RADIUS, troops) == teams[1].troops[1], 'the edge of the radius counts')
check(not Prestige.pickup_reached(100, 110, teams[1].troops[1]) and Prestige.pickup_reached(100, 103, teams[1].troops[1]), 'collected only on arrival')
check(not Prestige.pickup_reached(110, 100, teams[1].troops[2]) and not Prestige.pickup_reached(1, 1, nil), 'never by a dead troop or none')

-- cores: pickups and the survival bonus, every time, every run
state = {}; p = Prestige.data()
check(Prestige.zone_unlocked(1) and not Prestige.zone_unlocked(2) and Prestige.highest_unlocked() == 1, 'a new save has zone 1 only')
check(Prestige.enter_blocked(2) == 'locked' and Prestige.enter_blocked(1) == nil, 'zone 2 is shut')
local run = {zone = 1, level = 1, run_cores = 0}
check(Prestige.collect(run, 3) == 3 and p.cores == 3 and run.run_cores == 3, 'a pickup goes to the save and the run')
check(Prestige.collect(run, 0) == 0 and Prestige.collect(nil, 2) == 2 and p.cores == 5 and run.run_cores == 3, 'nothing for nothing, and no run is fine')
check(Prestige.level_bonus(1) == 15 and Prestige.level_bonus(1, true) == 30 and Prestige.level_bonus(2) == 45, 'the survival bonus')
local a = Prestige.level_cleared(run)
check(a.bonus == 15 and a.zone == 1 and not a.zone_done and a.run_total == 18 and p.cores == 20 and run.run_cores == 18, 'clearing a level pays its bonus')
check(Prestige.best(1) == 1/6 and Prestige.best_level(1) == 2, 'and moves the record on')
local again = {zone = 1, level = 1, run_cores = 0}
a = Prestige.level_cleared(again)
check(a.bonus == 15 and p.cores == 35 and again.run_cores == 15, 'the same level again pays again')
check(Prestige.best(1) == 1/6, 'the record does not move back or on')
check(Prestige.bank_run(run) == 18 and p.runs == 1, 'the run is counted when it ends')
local last = Prestige.last_run
check(last.zone == 1 and last.level == 1 and last.length == 6 and not last.cleared and last.earned == 18, 'with its summary: ' .. tostring(last.level))
check(Prestige.bank_run(run) == 0 and p.runs == 1 and Prestige.last_run == last, 'and only once')

local run2 = {zone = 1, level = 1, run_cores = 0}
for level = 1, 6 do
  run2.level = level
  Prestige.collect(run2, 2)
  a = Prestige.level_cleared(run2)
end
check(a.zone_done and a.bonus == 30 and Prestige.zone_cleared(1), 'the boss level pays double and clears the zone')
check(run2.run_cores == 12 + 5*15 + 30, 'the run gained its pickups and every bonus: ' .. run2.run_cores)
check(Prestige.zone_unlocked(2) and Prestige.highest_unlocked() == 2 and not Prestige.zone_unlocked(3), 'and opens the next')
Prestige.bank_run(run2)
check(Prestige.last_run.cleared and Prestige.last_run.level == 6 and Prestige.last_run.earned == run2.run_cores, 'the summary says the zone was cleared')
local before = p.cores
local run3 = {zone = 1, level = 6, run_cores = 0}
check(Prestige.level_cleared(run3).bonus == 30 and p.cores == before + 30, 'replaying a cleared zone still pays')
local run4 = {zone = 2, level = 2, run_cores = 0}
check(Prestige.level_cleared(run4).bonus == 45 and Prestige.best(2) == 2/5 and Prestige.zone_cleared(1), 'zone 2 pays by its own value and keeps its own record')
local runs = p.runs
local dbg = {zone = 1, level = 99, run_cores = 0}
DEBUG_LEVEL_NUMBER = 99
a = Prestige.level_cleared(dbg)
check(a.bonus == 0 and dbg.run_cores == 0 and Prestige.best(1) == 1, 'the debug arena pays nothing')
Prestige.last_run = nil
Prestige.bank_run(dbg)
check(Prestige.last_run == nil and p.runs == runs + 1, 'and leaves no summary')
DEBUG_LEVEL_NUMBER = nil

-- resetting the save
Prestige.reset()
p = Prestige.data()
check(p.cores == 0 and p.runs == 0 and Prestige.held_count() == 1 and Prestige.has('archer'), 'a reset leaves the free unit and nothing else')
check(Prestige.highest_unlocked() == 1 and Prestige.best(1) == 0 and Prestige.best(2) == 0 and Prestige.last_run == nil, 'and no zone records')

-- difficulty: a shallow climb inside a zone, a step up at the next
Prestige.set_position(1, 1)
check(SCALED_ENEMY_HP(1, 100) == 100, 'the first level is unscaled')
Prestige.set_position(1, 5)
check(math.abs(SCALED_ENEMY_HP(5, 100) - 100 * PRESTIGE_LEVEL_HP_GROWTH^4) < 1e-6, 'hp climbs level by level')
check(SCALED_ENEMY_DAMAGE(5, 10) > 10, 'and damage with it')
Prestige.set_position(1, 6)
check(SCALED_ENEMY_HP(6, 100) == 100 and SCALED_ENEMY_DAMAGE(6, 10) == 10, 'the boss level does not take the climb: zone 1 boss is as authored')
check(Prestige.hp_mult(2, 5) == PRESTIGE_ZONE_HP_STEP, 'and a later boss takes its zone step only')
check(Prestige.hp_mult(2, 1) > Prestige.hp_mult(1, 5) * 1.2, 'a new zone starts above where the last one ended')
check(Prestige.hp_mult(3, 1) == PRESTIGE_ZONE_HP_STEP^2, 'and each zone is a step on the last')
Prestige.set_position(1, 30, true)
check(SCALED_ENEMY_HP(30, 100) == 100, 'the debug arena is unscaled')

print('prestige_tree: ' .. passed .. ' checks passed')
