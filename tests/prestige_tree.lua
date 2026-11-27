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
check(#Prestige.NODES == 54, 'tree has 54 nodes, got ' .. #Prestige.NODES)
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
check(#units == 1 and units[1].character == 'archer' and units[1].level == 1 and units[1].troop_count == 3, 'party is one level-1 archer of three troops')

-- the first node: double damage, in the middle, and nothing else until it is held
do
  local gate = Prestige.NODE[Prestige.GATE_NODE]
  check(gate and gate.kind == 'gate' and gate.x == 0 and gate.y == 0 and gate.links[1] == 'start', 'the first node is in the middle')
  check(gate.cost == PRESTIGE_GATE_PRICE and gate.cost < PRESTIGE_LEVEL_QUOTA, 'its price is not scaled: less than a level-1 quota of cores')
  check(gate.name == 'Double damage' and gate.text == 'Every troop deals twice the damage', 'and it says what it does')
  for _, u in ipairs(Prestige.UNITS) do check(Prestige.NODE[u.key].links[1] == Prestige.GATE_NODE, u.key .. ' hangs from it') end
  check(Prestige.visible(Prestige.GATE_NODE) and Prestige.visible('archer'), 'a new save shows it and the archer')
  check(not Prestige.visible('archer_a1') and not Prestige.visible('sword') and not Prestige.visible('archer_haste'), 'and nothing else')
  check(Prestige.blocked_reason(Prestige.GATE_NODE) == 'cores', 'it cannot be bought with no cores')
  check(Prestige.damage_mult() == 1 and not Prestige.gate_open(), 'damage is as authored without it')
  p.cores = 1000
  check(Prestige.blocked_reason('archer_a1') == 'gated' and Prestige.blocked_reason('sword') == 'gated' and not Prestige.buy('archer_a1'), 'nothing else can be bought first, whatever is in the bank')
  check(not Prestige.whole_tree_shown(), 'and the whole tree stays shut')
  check(Prestige.buy(Prestige.GATE_NODE) and p.cores == 1000 - PRESTIGE_GATE_PRICE, 'it is bought for its price')
  check(Prestige.gate_open() and Prestige.damage_mult() == PRESTIGE_GATE_DAMAGE and PRESTIGE_GATE_DAMAGE == 2, 'and doubles damage')
  check(not Prestige.can_refund(Prestige.GATE_NODE) and not Prestige.refund(Prestige.GATE_NODE), 'it is never handed back')
  check(Prestige.held_count() == 2 and #Prestige.build_units() == 1 and next(Prestige.build_units()[1].items) == nil, 'it is not a unit or an item')
end
check(Prestige.visible('archer_a1') and Prestige.visible('sword'), 'neighbours of held nodes show')
check(not Prestige.visible('archer_a2') and not Prestige.visible('sword_a1'), 'the rest is hidden')

-- buying
p.cores = 0
check(Prestige.blocked_reason('archer_a1') == 'cores', 'cannot buy with no cores')
p.cores = 100000
check(Prestige.blocked_reason('archer_a2') == 'not_connected', 'cannot skip along a path')
check(Prestige.buy('archer_a1') and p.cores == 100000 - PRESTIGE_PRICE.bead[1] * PRESTIGE_PRICE_SCALE, 'a bead costs its price scaled by PRESTIGE_PRICE_SCALE')
check(Prestige.NODE['archer'].cost == 0 and Prestige.NODE['sword'].cost == PRESTIGE_PRICE.unit.sword * PRESTIGE_PRICE_SCALE
  and Prestige.NODE['archer_a3'].cost == PRESTIGE_PRICE.bead[3] * PRESTIGE_PRICE_SCALE and Prestige.NODE['laser_l3'].cost == PRESTIGE_PRICE.level3 * PRESTIGE_PRICE_SCALE, 'every price is scaled, the archer stays free')
check(Prestige.buy('archer_a2') and not Prestige.whole_tree_shown() and not Prestige.visible('laser_y'), 'four nodes held: the far end is still dark')
check(Prestige.buy('archer_a3') and Prestige.whole_tree_shown() and Prestige.visible('laser_y'), 'whole tree opens at five nodes')
check(Prestige.buy('archer_an'), 'walk the arm')
-- the spine: two damage nodes for the unit's own troops, no troops
do
  for _, u in ipairs(Prestige.UNITS) do
    local l2, l3 = Prestige.NODE[u.key .. '_l2'], Prestige.NODE[u.key .. '_l3']
    check(l2.kind == 'boost' and l3.kind == 'boost' and l2.amount == 0.5 and l3.amount == 1.0, u.key .. ' has +50% and +100% damage nodes')
    check(l2.links[1] == u.key and l3.links[1] == u.key .. '_l2' and l2.shape == 'hub', u.key .. ' keeps its spine')
  end
  check(Prestige.unit_damage_mult('archer') == 1 and Prestige.unit_damage_mult(nil) == 1 and Prestige.unit_damage_mult('nobody') == 1, 'no damage nodes, no change')
  check(Prestige.buy('archer_l2') and Prestige.unit_damage_mult('archer') == 1.5, 'the first damage node is x1.5')
  check(Prestige.buy('archer_l3') and Prestige.unit_damage_mult('archer') == 2.5, 'both are x2.5')
  for _, k in ipairs{'sword', 'shotgun', 'laser'} do check(Prestige.unit_damage_mult(k) == 1, 'and ' .. k .. ' is untouched') end
  check(Prestige.damage_mult() == PRESTIGE_GATE_DAMAGE, 'the first node is its own factor')
end
units = Prestige.build_units()
check(units[1].level == 1 and units[1].troop_count == 3, 'the archer stays level 1 with three troops')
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

-- a perk: Point blank, the archer's close-range attack speed
do
  local node = Prestige.NODE['archer_haste']
  check(node and node.kind == 'perk' and node.shape == 'notable' and node.links[1] == 'archer', 'Point blank hangs off the archer')
  check(node.cost == PRESTIGE_PRICE.perk.haste * PRESTIGE_PRICE_SCALE and Prestige.ICON.haste ~= nil, 'with its own price and icon')
  check(node.text:find('up to 1.6 times as fast', 1, true), 'it tops out at 1.6 times the attack speed')
  check(not Prestige.unit_has_perk('archer', 'haste') and not Prestige.unit_has_perk('sword', 'haste'), 'nobody has it until it is bought')
  local items_before = Prestige.unit_item_count('archer')
  p.cores = p.cores + node.cost
  check(Prestige.buy('archer_haste') and Prestige.unit_has_perk('archer', 'haste'), 'the archer has it once bought')
  check(not Prestige.unit_has_perk('sword', 'haste') and not Prestige.unit_has_perk('laser', 'haste'), 'and only the archer')
  check(Prestige.unit_item_count('archer') == items_before, 'it is not a set piece')
  local n_items = 0
  for _ in pairs(Prestige.build_units()[1].items) do n_items = n_items + 1 end
  check(n_items == items_before, 'and puts no item on the unit')
  check(Prestige.refund('archer_haste') and not Prestige.unit_has_perk('archer', 'haste'), 'handing it back takes it away')
end

-- no cap on set pieces: a unit carries every set node it holds
p.cores = p.cores + 100000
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
units = Prestige.build_units()
check(#units == 3, 'party of three')
for _, unit in ipairs(units) do
  check(unit.level == 1 and type(unit.troop_count) == 'number' and unit.troop_count == (unit.character == 'archer' and 3 or 1), unit.character .. ' has ' .. tostring(unit.troop_count) .. ' troops')
end
check(Prestige.unit_troops('laser') == 1 and Prestige.unit_troops('sword') == 1, 'every other unit is one troop')
plain(units, 'units')
p.cores = p.cores + 100000
check(Prestige.buy('sword_l2') and Prestige.unit_damage_mult('sword') == 1.5 and Prestige.unit_damage_mult('archer') == 2.5 and Prestige.unit_damage_mult('shotgun') == 1, 'a unit\'s damage nodes are its own')
check(Prestige.build_units()[2].troop_count == 1 and Prestige.build_units()[2].level == 1, 'and add no troops')
check(Prestige.refund('sword_l2') and Prestige.unit_damage_mult('sword') == 1, 'handing one back takes it away')

-- refunds
check(not Prestige.can_refund('archer'), 'the free unit is kept')
check(not Prestige.can_refund(Prestige.GATE_NODE), 'and so is the first node')
check(not Prestige.can_refund('archer_a1'), 'a node others hang from is kept')
check(not Prestige.can_refund('archer_l2'), 'the first damage node is kept while the second hangs from it')
local before = p.cores
check(Prestige.refund('archer_an') and p.cores == before + Prestige.NODE['archer_an'].cost and Prestige.NODE['archer_an'].cost > 0, 'a leaf comes back for its price')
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
check(Prestige.level_core_quota(1, 1) == 12 and Prestige.level_core_quota(1, 2) == 16 and Prestige.level_core_quota(1, 5) == 28, 'the quota to beat the countdown: 12 cores, then 4 more each place')
check(Prestige.level_core_quota(2, 1) == 12 * Prestige.core_value(2), 'and bigger in cores where a particle is worth more')
for index = 1, 6 do
  check(math.abs(Prestige.level_core_quota(1, index) / Prestige.level_seconds(index) - (12 + 4*(index - 1)) / (20 + 2*(index - 1))) < 1e-9, 'level ' .. index .. ' asks for the kills a second it did at 20s')
end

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
-- a big enemy pays for its hp: more cores a point of damage than a swarmer
do
  local swarmer = 126
  check(Prestige.drop_count('regular_enemy', swarmer, swarmer) == 1, 'a swarmer is one core')
  check(Prestige.drop_count('special_enemy', swarmer * 4.4, swarmer) == 6 and Prestige.drop_count('special_enemy', swarmer * 21, swarmer) == 26, 'a tank or a pulsar pays by its hp, and a quarter more')
  for _, times in ipairs{2, 4.4, 9, 21, 40} do
    local cores = Prestige.drop_count('special_enemy', swarmer * times, swarmer)
    check(cores / times >= 1, times .. ' swarmers of hp pays at least ' .. times .. ' cores (' .. cores .. ')')
  end
  check(Prestige.drop_count('special_enemy', 10, swarmer) == PRESTIGE_CORE_DROPS.special_enemy, 'never less than its class pays')
  check(Prestige.drop_count('boss', swarmer * 500, swarmer) == PRESTIGE_CORE_DROPS.boss and Prestige.drop_count('special_enemy', nil, nil) == PRESTIGE_CORE_DROPS.special_enemy, 'a boss, or an enemy of unknown hp, pays its class')
  check(Prestige.drop_count('enemy_critter', 999, 1) == 0, 'and what drops nothing still drops nothing')
  local big = Prestige.drop_values('special_enemy', 1, 26)
  local sum = 0
  for _, v in ipairs(big) do sum = sum + v end
  check(#big == PRESTIGE_MAX_DROP_OBJECTS and sum == 26, 'a big drop is folded into a few particles')
end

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

-- cores: pickups and the survival bonus, every time, every run (the zone's cap out of the way)
local real_cap, real_payout = PRESTIGE_ZONE_CAP, PRESTIGE_CORE_PAYOUT
PRESTIGE_ZONE_CAP = 100000
PRESTIGE_CORE_PAYOUT = 1
state = {}; p = Prestige.data()
check(Prestige.zone_unlocked(1) and not Prestige.zone_unlocked(2) and Prestige.highest_unlocked() == 1, 'a new save has zone 1 only')
check(Prestige.enter_blocked(2) == 'locked' and Prestige.enter_blocked(1) == nil, 'zone 2 is shut')
local run = {zone = 1, level = 1, run_cores = 0}
check(Prestige.collect(run, 3) == 3 and p.cores == 3 and run.run_cores == 3, 'a pickup goes to the save and the run')
check(Prestige.collect(run, 0) == 0 and Prestige.collect(nil, 2) == 2 and p.cores == 5 and run.run_cores == 3, 'nothing for nothing, and no run is fine')
check(Prestige.level_bonus(1) == 15 and Prestige.level_bonus(2) == 45, 'the survival bonus')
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
check(a.zone_done and a.bonus > 0 and Prestige.zone_cores(1) == PRESTIGE_ZONE_CAP and Prestige.zone_cleared(1), 'the boss pays all that is left of the zone\'s cap and clears the zone')
check(run2.run_cores == PRESTIGE_ZONE_CAP - 35 and a.bonus == PRESTIGE_ZONE_CAP - 35 - 12 - 5*15, 'the run gained its pickups, every bonus and the rest: ' .. run2.run_cores)
check(Prestige.zone_unlocked(2) and Prestige.highest_unlocked() == 2 and not Prestige.zone_unlocked(3), 'and opens the next')
Prestige.bank_run(run2)
check(Prestige.last_run.cleared and Prestige.last_run.level == 6 and Prestige.last_run.earned == run2.run_cores, 'the summary says the zone was cleared')
local before = p.cores
local run3 = {zone = 1, level = 6, run_cores = 0}
check(Prestige.level_cleared(run3).bonus == 0 and p.cores == before, 'a zone that has paid its cap has nothing left for a replay')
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

-- a zone pays up to its cap, ever, and a zone's build is bought with its own cores and earlier zones'
PRESTIGE_ZONE_CAP = real_cap
do
  state = {}; p = Prestige.data()
  check(PRESTIGE_ZONE_CAP == 100 and Prestige.zone_cap(1) == 100 and Prestige.zone_cores(1) == 0 and Prestige.budget(1) == 0, 'a zone pays 100 cores at most')
  local r = {zone = 1, level = 1, run_cores = 0}
  check(Prestige.collect(r, 60) == 60 and Prestige.zone_cores(1) == 60 and p.cores == 60, 'pickups count towards it')
  check(Prestige.level_cleared(r).bonus == 15 and Prestige.zone_cores(1) == 75, 'and so do level bonuses')
  check(Prestige.collect(r, 40) == 25 and Prestige.zone_cores(1) == 100 and p.cores == 100 and r.run_cores == 100, 'the last of it is paid in part')
  check(Prestige.collect(r, 5) == 0 and Prestige.level_cleared(r).bonus == 0 and p.cores == 100 and r.run_cores == 100, 'and then the zone pays nothing, pickup or bonus')
  check(Prestige.collect({zone = 1, run_cores = 0}, 9) == 0, 'on any later run either')
  -- one tree, one purse: zone 1's cores buy nodes, and all of them are in play in zone 1
  check(Prestige.buy('power') and Prestige.buy('archer_a1') and Prestige.buy('archer_a2'), 'the tree is bought with what zone 1 paid')
  local left1 = p.cores
  check(left1 == 100 - PRESTIGE_GATE_PRICE - 8 - 9 and Prestige.budget(1) == 100, 'out of its 100')
  check(Prestige.on('archer_a2', 1) and next(Prestige.off_nodes(1)) == nil and Prestige.damage_mult() == PRESTIGE_GATE_DAMAGE, 'and all of it is in play in zone 1')
  -- zone 2 pays into the same purse; what is left over from zone 1 is still there
  p.zones[1] = 1
  local r2 = {zone = 2, level = 1, run_cores = 0}
  check(Prestige.collect(r2, 30) == 30 and p.cores == left1 + 30 and Prestige.zone_cores(2) == 30, 'zone 2\'s cores join the unspent ones from zone 1')
  check(Prestige.budget(2) == 130 and Prestige.budget(1) == 100, 'zone 2 can use everything, zone 1 its own 100')
  -- spend zone 1's leftovers: still all in play in zone 1
  local spend = {'archer_a3', 'archer_b1', 'archer_b2', 'archer_b3', 'sword', 'archer_l2', 'archer_l3', 'archer_an', 'archer_bn', 'archer_haste', 'archer_x', 'sword_a1'}
  local i = 0
  while Prestige.spent(p.tree) + Prestige.NODE[spend[i + 1]].cost <= 100 do i = i + 1; check(Prestige.buy(spend[i]), 'buys ' .. spend[i]) end
  check(next(Prestige.off_nodes(1)) == nil and p.cores >= 30, 'nodes bought within zone 1\'s 100 are on in zone 1')
  -- and then past it, with zone 2's cores
  local past = {}
  for k = i + 1, i + 3 do check(Prestige.buy(spend[k]), 'buys ' .. spend[k] .. ' with zone 2\'s cores'); table.insert(past, spend[k]) end
  check(Prestige.spent(p.tree) > 100 and Prestige.spent(p.tree) + p.cores == 130, 'the tree now costs more than zone 1 paid')
  for _, id in ipairs(past) do check(Prestige.has(id) and not Prestige.on(id, 1) and Prestige.on(id, 2), id .. ' is held, off in zone 1 and on in zone 2') end
  check(Prestige.on(spend[i], 1) and Prestige.on('power', 1) and Prestige.on('archer', 1), 'what came before stays on')
  local n1, n2 = 0, 0
  for _, u in ipairs(Prestige.build_units(1)) do for _ in pairs(u.items) do n1 = n1 + 1 end end
  for _, u in ipairs(Prestige.build_units(2)) do for _ in pairs(u.items) do n2 = n2 + 1 end end
  check(n2 >= n1 and (#Prestige.build_units(2) > #Prestige.build_units(1) or n2 > n1 or Prestige.unit_damage_mult('archer') >= 1), 'a zone 2 run carries more than a zone 1 run')
  Prestige.set_position(1, 1)
  local in1 = Prestige.unit_damage_mult('archer') * #Prestige.build_units()
  Prestige.set_position(2, 1)
  check(Prestige.on(past[1]) and not Prestige.on(past[1], 1), 'the zone being played decides, unless one is named')
  Prestige.set_position(1, 1)
  check(not Prestige.on(past[1]), 'back in zone 1 it is off again')
  -- handing back an older node lets a newer one back in
  local cost_before = Prestige.spent(p.tree)
  check(Prestige.refund(past[3]) and Prestige.refund(past[2]) and Prestige.spent(p.tree) < cost_before, 'handing nodes back')
  check(Prestige.spent(p.tree) > 100 == (not Prestige.on(past[1], 1)), 'a node is off in zone 1 only while the tree costs more than zone 1 paid')
  -- an older save, with a tree a zone: the furthest zone's tree is kept
  state = {prestige = {cores = 5, extra = 10, selected = 1, zones = {1}, zone_cores = {100, 20},
    builds = {{archer = true, power = true, archer_a1 = true}, {archer = true, power = true, archer_a1 = true, archer_a2 = true, sword = true}}}}
  state.prestige.tree = state.prestige.builds[1]
  p = Prestige.data()
  check(Prestige.has('sword') and Prestige.has('archer_a2') and p.builds == nil and p.extra == nil, 'a save with a tree a zone keeps the furthest one')
  check(p.cores == 130 - Prestige.spent(p.tree) and Prestige.budget(2) == 130 and Prestige.budget(1) == 110, 'and everything it earned')
  -- a save from before any of it
  state = {prestige = {cores = 40, tree = {archer = true, power = true, archer_a1 = true}, zones = {}}}
  p = Prestige.data()
  check(p.cores == 40 and Prestige.has('archer_a1') and Prestige.budget(1) == 40 + PRESTIGE_GATE_PRICE + 8 and Prestige.on('archer_a1', 1), 'an older save keeps what it had, all of it in play')
end

-- particles to cores: a third, the odd part carried; the boss fills the cap
PRESTIGE_CORE_PAYOUT = real_payout
do
  state = {}; p = Prestige.data()
  check(math.abs(PRESTIGE_CORE_PAYOUT - 1/3) < 1e-9, 'a third of what is picked up is paid')
  local r = {zone = 1, level = 1, run_cores = 0}
  check(Prestige.collect(r, 1) == 0 and Prestige.collect(r, 1) == 0 and Prestige.collect(r, 1) == 1 and p.cores == 1, 'three particles make a core')
  check(Prestige.collect(r, 5) == 1 and Prestige.collect(r, 1) == 1 and r.run_cores == 3, 'the odd part is carried to the next pickup')
  check(Prestige.level_cleared(r).bonus == 5, 'a level\'s bonus is paid at the same rate')
  -- a run that dies on level 2 having met level 1's quota and half of level 2's
  state = {}; p = Prestige.data()
  local died = {zone = 1, level = 1, run_cores = 0}
  Prestige.collect(died, Prestige.level_core_quota(1, 1)); Prestige.level_cleared(died)
  died.level = 2; Prestige.collect(died, Prestige.level_core_quota(1, 2) / 2)
  check(died.run_cores >= 8 and died.run_cores <= 15, 'a run that dies on level 2 pays about a node (' .. died.run_cores .. ')')
  check(died.run_cores >= PRESTIGE_GATE_PRICE and math.floor(7 * PRESTIGE_CORE_PAYOUT) >= PRESTIGE_GATE_PRICE, 'and a handful of kills on a lost first level pays for the first node')
  -- a run through every timed level, quota and bonus each time, leaves room under the cap
  state = {}; p = Prestige.data()
  local full = {zone = 1, level = 1, run_cores = 0}
  for level = 1, 5 do
    full.level = level
    Prestige.collect(full, Prestige.level_core_quota(1, level))
    Prestige.level_cleared(full)
  end
  check(full.run_cores < PRESTIGE_ZONE_CAP * 0.7 and full.run_cores > PRESTIGE_ZONE_CAP * 0.4, 'reaching the boss pays about half the cap (' .. full.run_cores .. ')')
  full.level = 6
  local boss = Prestige.level_cleared(full)
  check(boss.zone_done and boss.bonus == PRESTIGE_ZONE_CAP - (full.run_cores - boss.bonus) and Prestige.zone_cores(1) == PRESTIGE_ZONE_CAP, 'and beating it pays the rest of the cap (' .. boss.bonus .. ')')
  check(Prestige.level_cleared({zone = 1, level = 6, run_cores = 0}).bonus == 0, 'once')
end

-- resetting the save
Prestige.reset()
p = Prestige.data()
check(p.cores == 0 and p.runs == 0 and Prestige.held_count() == 1 and Prestige.has('archer'), 'a reset leaves the free unit and nothing else')
check(Prestige.budget(3) == 0 and Prestige.zone_cores(1) == 0 and #p.order == 1, 'no cores in any zone')
check(Prestige.highest_unlocked() == 1 and Prestige.best(1) == 0 and Prestige.best(2) == 0 and Prestige.last_run == nil, 'and no zone records')

-- difficulty: a shallow climb inside a zone, a step up at the next
Prestige.set_position(1, 1)
check(SCALED_ENEMY_HP(1, 100) == 100 * PRESTIGE_ENEMY_HP and SCALED_ENEMY_DAMAGE(1, 10) == 10, 'the first level: hp times PRESTIGE_ENEMY_HP, damage as authored')
Prestige.set_position(1, 5)
check(math.abs(SCALED_ENEMY_HP(5, 100) - 100 * PRESTIGE_ENEMY_HP * PRESTIGE_LEVEL_HP_GROWTH^4) < 1e-6, 'hp climbs level by level')
check(SCALED_ENEMY_DAMAGE(5, 10) > 10, 'and damage with it')
Prestige.set_position(1, 6)
check(SCALED_ENEMY_HP(6, 100) == 100 * PRESTIGE_BOSS_LEVEL_HP and SCALED_ENEMY_DAMAGE(6, 10) == 10, 'the boss level does not take the climb: its own hp number, damage as authored')
check(Prestige.hp_mult(2, 5) == PRESTIGE_BOSS_LEVEL_HP * PRESTIGE_ZONE_HP_STEP, 'and a later boss takes its zone step only')
check(Prestige.hp_mult(2, 1) > Prestige.hp_mult(1, 5) * 1.2, 'a new zone starts above where the last one ended')
check(Prestige.hp_mult(3, 1) == PRESTIGE_ENEMY_HP * PRESTIGE_ZONE_HP_STEP^2, 'and each zone is a step on the last')

-- the pickup sound climbs as the quota fills
check(Prestige.pickup_pitch(0, 12) == PRESTIGE_PICKUP_PITCH.from and Prestige.pickup_pitch(12, 12) == PRESTIGE_PICKUP_PITCH.to and Prestige.pickup_pitch(40, 12) == PRESTIGE_PICKUP_PITCH.to, 'pitch runs from its low to its high at the quota, and no higher')
check(Prestige.pickup_pitch(6, 12) > Prestige.pickup_pitch(3, 12) and Prestige.pickup_pitch(5, nil) == PRESTIGE_PICKUP_PITCH.from and Prestige.pickup_pitch(nil, 0) == PRESTIGE_PICKUP_PITCH.from, 'rising between, and low where there is no quota')

-- swarmers on a timed level: a handful alive, more as the countdown runs
check(Prestige.swarm_cap(15, 0) == 8 and Prestige.swarm_cap(15, 1) == 18, 'level 1 has 8 swarmers alive at its start and 18 at its end')
check(Prestige.swarm_cap(15, 0.5) > Prestige.swarm_cap(15, 0) and Prestige.swarm_cap(15, 0.5) < Prestige.swarm_cap(15, 1), 'climbing between')
check(Prestige.swarm_cap(22, 1) == 26 and Prestige.swarm_cap(1, 0) == PRESTIGE_SWARM_MIN and Prestige.swarm_cap(15, 7) == 18, 'more on a bigger level, never fewer than the floor, and no more past the end')

-- every level of a zone is a wall: it asks for well over the killing of the one before
for zone = 1, 2 do
  for index = 2, Prestige.zone_length(zone) - 1 do
    local step = Prestige.level_demand(zone, index) / Prestige.level_demand(zone, index - 1)
    check(step >= 1.5 and step <= 2, 'zone ' .. zone .. ' level ' .. index .. ' asks for ' .. step .. ' times the level before')
  end
end

-- what the nodes give: every piece of an arm is felt
do
  local function totals(set_key, stat)
    local out, sum = {}, 0
    for i = 1, 3 do
      local bonus = ITEM_SETS[set_key].bonuses[i]
      sum = sum + bonus.stats[stat] * ITEM_STATS[stat].increment
      out[i] = sum
    end
    return out
  end
  local function near(a, b) return math.abs(a - b) < 1e-9 end
  local dmg, aspd, crit, heft = totals('damage', 'dmg'), totals('aspd', 'aspd'), totals('crit', 'crit_chance'), totals('heft', 'flat_dmg')
  check(near(dmg[1], 0.5) and near(dmg[2], 1.25) and near(dmg[3], 2.5), 'Power: 1.5, 2.25 and 3.5 times the damage')
  check(near(aspd[1], 0.3) and near(aspd[2], 0.7) and near(aspd[3], 1.3), 'Swift: 1.3, 1.7 and 2.3 times the attacks')
  check(near(crit[1], 0.2) and near(crit[2], 0.5) and near(crit[3], 1), 'Precision: every hit a crit with all three')
  for _, t in ipairs{dmg, aspd, crit} do
    local last = 1
    for i = 1, 3 do
      check((1 + t[i]) / last >= 1.19, 'a piece multiplies what the unit does by a fifth at the least')
      last = 1 + t[i]
    end
  end
  local base = 11 * PRESTIGE_GATE_DAMAGE
  check((base + heft[1]) / base > 1.3 and (base + heft[3]) / (base + heft[2]) > 1.3, 'Heft is felt against a doubled troop')
  check(ITEM_SETS.damage.descriptions[1] == '+50% damage' and ITEM_SETS.damage.descriptions[3] == '+125% damage', 'and the tooltips say the new numbers')
  check(ITEM_SETS.aspd.descriptions[2] == '+40% attack speed' and ITEM_SETS.heft.descriptions[1] == '+8 damage on every hit', 'for every retuned set')
  check(ITEM_SETS.fire.descriptions[1] == 'Hits set enemies alight: +60 burn damage over 5 seconds', 'fire says what it does')
  check(near(ITEM_SETS['repeat'].bonuses[1].stats.repeat_attack_chance * ITEM_STATS.repeat_attack_chance.increment, 0.5), 'Repeat: half of all attacks')
  check(RESONANCE_DAMAGE_PER_ELEMENT == 0.5 and BLOODLUST_ASPD_BOOST_PER_STACK == 0.15 and ITEM_SETS.resonance.descriptions[1]:find('+50%%'), 'rare nodes read their retuned constants')
  -- no arm is made of a set that kills nothing
  for _, u in ipairs(Prestige.UNITS) do
    for _, arm in ipairs{u.arm_a, u.arm_b} do check(arm ~= 'cold' and arm ~= 'range_set', u.key .. ' has no dead arm') end
  end
  -- fixed damage is scaled once, and only where the game defines it
  ORBITAL_DAMAGE, TURRET_DAMAGE, SHOCK_PROC_DAMAGE = 8, 9, 10
  Prestige.tuning_installed = false
  local saved = {}
  for k, piece in pairs(PRESTIGE_SET_PIECES) do saved[k] = ITEM_SETS[k].bonuses[1].stats[piece.stat] end
  Prestige.install_tuning()
  check(ORBITAL_DAMAGE == 8 * PRESTIGE_FIXED_DAMAGE and TURRET_DAMAGE == 9 * PRESTIGE_FIXED_DAMAGE and SHOCK_PROC_DAMAGE == 10 * PRESTIGE_FIXED_DAMAGE, 'orbs, turrets and chain lightning are scaled')
  Prestige.install_tuning()
  check(ORBITAL_DAMAGE == 8 * PRESTIGE_FIXED_DAMAGE, 'once')
  for k, piece in pairs(PRESTIGE_SET_PIECES) do check(ITEM_SETS[k].bonuses[1].stats[piece.stat] == saved[k], 'and set pieces are written, not multiplied') end
  UNIT_LEVEL_TO_NUMBER_OF_TROOPS = {[0] = 3, 3, 4, 5, 6, 7}
  Prestige.tuning_installed = false
  ORBITAL_DAMAGE, TURRET_DAMAGE, SHOCK_PROC_DAMAGE = nil, nil, nil
  Prestige.install_tuning()
  check(UNIT_LEVEL_TO_NUMBER_OF_TROOPS[1] == 3 and UNIT_LEVEL_TO_NUMBER_OF_TROOPS[2] == 4 and UNIT_LEVEL_TO_NUMBER_OF_TROOPS[3] == 5, 'troops by level are left as the game has them')
  check(PRESTIGE_TROOPS == nil and Prestige.unit_level == nil, 'no unit levels')
end

-- prices: the first node is its own price, the archer is free, every other node is 8 to 10 cores
for _, n in ipairs(Prestige.NODES) do
  if n.id == Prestige.GATE_NODE then check(n.cost == PRESTIGE_GATE_PRICE, 'the first node keeps its price')
  elseif n.id == Prestige.FREE_NODE then check(n.cost == 0, 'the archer is free')
  else check(n.cost >= 8 and n.cost <= 10, n.id .. ' costs 8 to 10 cores, not ' .. n.cost) end
end
check(PRESTIGE_PRICE.bead[1] <= PRESTIGE_PRICE.bead[2] and PRESTIGE_PRICE.bead[2] <= PRESTIGE_PRICE.bead[3], 'and an arm is never cheaper further along')

-- A new save wins level 1 and cannot win level 3: its first run ends on
-- level 2 or 3. The first node gets it past level 2. A
-- swarmer's authored hp and an archer's arrow after enemy defence
-- (combat_stats: swarmer hp 0.28 of 45; arrow 11 * 1.5, defence 25), three
-- archers each loosing one every 0.5 s.
do
  local arrow = 11 * 1.5 * 100 / (100 + 25)
  local arrows_a_second = 3 / 0.5
  -- the most kills a level allows, over the kills its quota wants
  local function room(level, damage_mult)
    local hp = 45 * 0.28 * Prestige.hp_mult(1, level)
    local most = arrows_a_second * Prestige.level_seconds(level) / math.ceil(hp / (arrow * damage_mult) - 1e-9)
    return most / Prestige.level_core_quota(1, level)
  end
  check(room(1, 1) >= 1.8, 'bare archers clear level 1 with room to spare (' .. room(1, 1) .. ' times its quota at best)')
  check(room(2, 1) < 1.2 and room(2, 1) > 0.8, 'level 2 is on the edge for them (' .. room(2, 1) .. ')')
  check(room(3, 1) < 0.8, 'and level 3 is out of reach (' .. room(3, 1) .. ')')
  check(room(2, PRESTIGE_GATE_DAMAGE) >= 1.5 and room(3, PRESTIGE_GATE_DAMAGE) < 1.4, 'the first node clears level 2 and makes level 3 the wall (' .. room(3, PRESTIGE_GATE_DAMAGE) .. ')')
end
Prestige.set_position(1, 30, true)
check(SCALED_ENEMY_HP(30, 100) == 100, 'the debug arena is unscaled')

print('prestige_tree: ' .. passed .. ' checks passed')
