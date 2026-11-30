-- Logic tests for the prestige tree, the levels and their waves. No LOVE
-- needed:
--   lua tests/prestige_tree.lua     (run from the repo root)
unpack = unpack or table.unpack
math.atan2 = math.atan2 or math.atan
state = {}
dofile('items/constants.lua')
dofile('items/items_v2.lua')
dofile('combat_stats/combat_stats.lua')
dofile('spawns/levelmanager.lua')
local authored_dmg = SCALED_ENEMY_DAMAGE
dofile('prestige/prestige.lua')
dofile('prestige/svg_path.lua')

local passed = 0
local function check(cond, msg)
  if not cond then error('FAILED: ' .. msg, 2) end
  passed = passed + 1
end

-- the tree itself
check(#Prestige.NODES == 15 and #Prestige.UNITS == 1 and Prestige.UNITS[1].key == 'archer', 'the tree is the Archer\'s: 15 nodes, got ' .. #Prestige.NODES)
local seen = {}
for _, n in ipairs(Prestige.NODES) do
  check(not seen[n.id], 'duplicate id ' .. n.id)
  seen[n.id] = true
  check(type(n.cost) == 'number' and n.cost >= 0, 'cost on ' .. n.id)
  local r = Prestige.RADIUS[n.shape]
  -- inside the view box, with room for a glow round it and its price above
  local V = Prestige.VIEW
  check(math.abs(n.x - V.cx) + r + 13 <= V.w/2 and n.y + r + 13 <= V.cy + V.h/2 and n.y - r - 16 >= V.cy - V.h/2, n.id .. ' fits inside the view')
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

-- the layout: centred on the first node, radiating out from it
do
  local links = {}
  for _, n in ipairs(Prestige.NODES) do
    for _, l in ipairs(n.links) do if Prestige.NODE[l] then links[#links + 1] = {n, Prestige.NODE[l]} end end
  end
  local function side(a, b, c) return (b.x - a.x)*(c.y - a.y) - (b.y - a.y)*(c.x - a.x) end
  for i, p in ipairs(links) do
    for j, q in ipairs(links) do
      if i < j then
        local crosses = side(p[1], p[2], q[1]) * side(p[1], p[2], q[2]) < 0 and side(q[1], q[2], p[1]) * side(q[1], q[2], p[2]) < 0
        check(not crosses, p[1].id .. '-' .. p[2].id .. ' crosses ' .. q[1].id .. '-' .. q[2].id)
      end
    end
    -- a link keeps clear of every node it does not join
    for _, n in ipairs(Prestige.NODES) do
      if n ~= p[1] and n ~= p[2] then
        local ax, ay, dx, dy = p[1].x, p[1].y, p[2].x - p[1].x, p[2].y - p[1].y
        local t = math.max(0, math.min(1, ((n.x - ax)*dx + (n.y - ay)*dy) / (dx*dx + dy*dy)))
        local d = math.sqrt((ax + t*dx - n.x)^2 + (ay + t*dy - n.y)^2)
        check(d >= Prestige.RADIUS[n.shape] + 15, p[1].id .. '-' .. p[2].id .. ' runs over ' .. n.id)
      end
    end
  end
  local x0, x1, y0, y1 = 0, 0, 0, 0
  for _, n in ipairs(Prestige.NODES) do
    x0, x1, y0, y1 = math.min(x0, n.x), math.max(x1, n.x), math.min(y0, n.y), math.max(y1, n.y)
  end
  check(Prestige.NODE.power.x == 0 and Prestige.NODE.power.y == 0 and Prestige.VIEW.cx == 0 and Prestige.VIEW.cy == 0, 'the first node is the middle of the view')
  check(x0 == -x1 and x1 > 150 and y0 < -150 and y1 > 150, 'the branches go out on every side of it')
  check(Prestige.NODE.archer_an.x > 0 and Prestige.NODE.archer_bn.x < 0 and Prestige.NODE.archer_l3.y < Prestige.NODE.archer_l2.y and Prestige.NODE.archer_l2.y < Prestige.NODE.archer.y, 'Power to the right, Swift to the left, the spine up')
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

-- points by column: 2 in the grid's first column, one more each column, both tracks alike
check(PRESTIGE_LEVEL_POINTS.base == 2 and PRESTIGE_LEVEL_POINTS.per_level == 1, 'level points start at 2, +1 a column')
local want_points = {2, 3, 4, 5, 6, 2, 3, 4, 5, 6}
for place, level in ipairs(PRESTIGE_LEVELS) do
  check(Prestige.level_column(level) == (place - 1) % 5 + 1, 'place ' .. place .. ' is in column ' .. ((place - 1) % 5 + 1))
  check(Prestige.level_points(level) == want_points[place], 'place ' .. place .. ' gives ' .. want_points[place] .. ' points, got ' .. Prestige.level_points(level))
end
check(Prestige.level_points(30) == 2 and Prestige.level_column(nil) == 1, 'a level not in the grid gives the base')

-- a new run: the archer, nothing else, the level's points, not started
local r = Prestige.new_run(1)
check(Prestige.run == r and r.level == 1 and r.wave == 1 and r.points == 2 and r.started == false, 'a run starts on its level\'s tree with its points')
check(Prestige.has('archer') and Prestige.held_count() == 1, 'holding the archer alone')
local units = Prestige.build_units()
check(#units == 1 and units[1].character == 'archer' and units[1].level == 1 and units[1].troop_count == 3, 'party is one level-1 archer of three troops')

-- prices: a point a node, the archer free
for _, n in ipairs(Prestige.NODES) do
  if n.id == Prestige.FREE_NODE then check(n.cost == 0, 'the archer is free')
  else check(n.cost == 1 and PRESTIGE_NODE_PRICE == 1, n.id .. ' costs one point, not ' .. n.cost) end
end

-- the first node: double damage, in the middle, and nothing else until it is held
do
  local gate = Prestige.NODE[Prestige.GATE_NODE]
  check(gate and gate.kind == 'gate' and gate.x == 0 and gate.y == 0 and gate.links[1] == 'start', 'the first node is in the middle')
  check(gate.name == '+20% damage' and gate.text == 'Every troop deals 20% more damage', 'and it says what it does')
  for _, u in ipairs(Prestige.UNITS) do check(Prestige.NODE[u.key].links[1] == Prestige.GATE_NODE, u.key .. ' hangs from it') end
  for _, n in ipairs(Prestige.NODES) do check(Prestige.visible(n.id), 'the whole tree is shown from the start: ' .. n.id) end
  check(not Prestige.visible('nonsense'), 'but not what is not in it')
  r.points = 0
  check(Prestige.blocked_reason(Prestige.GATE_NODE) == 'points', 'it cannot be bought with no points')
  check(Prestige.damage_mult() == 1 and not Prestige.gate_open(), 'damage is as authored without it')
  r.points = 100
  check(Prestige.blocked_reason('archer_a1') == 'gated' and Prestige.blocked_reason('archer_haste') == 'gated' and not Prestige.buy('archer_a1'), 'nothing else can be bought first, whatever is in hand')
  check(Prestige.buy(Prestige.GATE_NODE) and r.points == 99, 'it is bought for a point')
  check(Prestige.gate_open() and Prestige.damage_mult() == PRESTIGE_GATE_DAMAGE and PRESTIGE_GATE_DAMAGE == 1.2, 'and gives +20% damage')
  check(not Prestige.can_refund(Prestige.GATE_NODE) and not Prestige.refund(Prestige.GATE_NODE), 'it is never handed back')
  check(Prestige.held_count() == 2 and #Prestige.build_units() == 1 and next(Prestige.build_units()[1].items) == nil, 'it is not a unit or an item')
end
check(Prestige.can_buy('archer_a1') and Prestige.can_buy('archer_b1') and not Prestige.can_buy('archer_a2'), 'then the archer\'s branch can be bought, a step at a time')

-- buying
r.points = 0
check(Prestige.blocked_reason('archer_a1') == 'points' and not Prestige.buy('archer_a1'), 'cannot buy with no points')
r.points = 1000
check(Prestige.blocked_reason('archer_a2') == 'not_connected', 'cannot skip along a path')
check(Prestige.buy('archer_a1') and r.points == 999, 'a bead costs a point')
check(Prestige.buy('archer_a2') and Prestige.buy('archer_a3') and Prestige.buy('archer_an'), 'walk the arm')
-- the spine: two damage nodes for the unit's own troops, no troops
do
  for _, u in ipairs(Prestige.UNITS) do
    local l2, l3 = Prestige.NODE[u.key .. '_l2'], Prestige.NODE[u.key .. '_l3']
    check(l2.kind == 'boost' and l3.kind == 'boost' and l2.amount == 0.2 and l3.amount == 0.2, u.key .. ' has two +20% damage nodes')
    check(l2.links[1] == u.key and l3.links[1] == u.key .. '_l2' and l2.shape == 'hub', u.key .. ' keeps its spine')
  end
  check(Prestige.unit_damage_mult('archer') == 1 and Prestige.unit_damage_mult(nil) == 1 and Prestige.unit_damage_mult('nobody') == 1, 'no damage nodes, no change')
  check(Prestige.buy('archer_l2') and math.abs(Prestige.unit_damage_mult('archer') - 1.2) < 1e-9, 'the first damage node is x1.2')
  check(Prestige.buy('archer_l3') and math.abs(Prestige.unit_damage_mult('archer') - 1.4) < 1e-9, 'both are x1.4')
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
-- The run's tree is saved with the run, so it is plain data too.
local function plain(t, path)
  if type(t) ~= 'table' then return end
  check(getmetatable(t) == nil, path .. ' is plain data, but has a metatable')
  for k, v in pairs(t) do
    check(type(k) == 'string' or type(k) == 'number', path .. ' has a plain key')
    check(type(v) ~= 'function' and type(v) ~= 'userdata', path .. '.' .. tostring(k) .. ' is plain data')
    plain(v, path .. '.' .. tostring(k))
  end
end
plain(Prestige.build_units(), 'units')
plain(Prestige.run, 'the run')

-- a perk: Point blank, the archer's close-range attack speed
do
  local node = Prestige.NODE['archer_haste']
  check(node and node.kind == 'perk' and node.shape == 'notable' and node.links[1] == 'archer', 'Point blank hangs off the archer')
  check(node.cost == 1 and Prestige.ICON.haste ~= nil, 'with a price and an icon')
  check(node.text:find('up to 1.6 times as fast', 1, true), 'it tops out at 1.6 times the attack speed')
  check(not Prestige.unit_has_perk('archer', 'haste') and not Prestige.unit_has_perk(nil, 'haste'), 'nobody has it until it is bought')
  local items_before = Prestige.unit_item_count('archer')
  check(Prestige.buy('archer_haste') and Prestige.unit_has_perk('archer', 'haste'), 'the archer has it once bought')
  check(not Prestige.unit_has_perk('sword', 'haste'), 'and only the archer')
  check(Prestige.unit_item_count('archer') == items_before, 'it is not a set piece')
  local n_items = 0
  for _ in pairs(Prestige.build_units()[1].items) do n_items = n_items + 1 end
  check(n_items == items_before, 'and puts no item on the unit')
  check(Prestige.refund('archer_haste') and not Prestige.unit_has_perk('archer', 'haste'), 'handing it back takes it away')
end

-- no cap on set pieces: a unit carries every set node it holds
check(Prestige.buy('archer_b1') and Prestige.buy('archer_b2'), 'six set pieces')
check(Prestige.unit_item_count('archer') == 6, 'six items')
check(Prestige.buy('archer_b3') and Prestige.buy('archer_x'), 'a seventh and an eighth are bought like any other')
units = Prestige.build_units()
n = 0
for _, item in pairs(units[1].items) do n = n + 1 end
check(n == 8 and units[1].items[7].sets[1] == 'aspd' and units[1].items[8].sets[1] == 'bloodlust', 'and the unit carries all eight')

-- refunds: the point comes back
check(not Prestige.can_refund('archer'), 'the free unit is kept')
check(not Prestige.can_refund(Prestige.GATE_NODE), 'and so is the first node')
check(not Prestige.can_refund('archer_a1'), 'a node others hang from is kept')
check(not Prestige.can_refund('archer_l2'), 'the first damage node is kept while the second hangs from it')
local before = r.points
check(Prestige.refund('archer_an') and r.points == before + 1, 'a leaf comes back for its point')

-- More units are rows of Prestige.UNITS: with three more (test-only, put
-- back as they were afterwards) the party rules still hold.
do
  local archer_tree = {}
  for id in pairs(r.tree) do archer_tree[id] = true end
  table.insert(Prestige.UNITS, {key = 'sword', name = 'Sword', qx = 1, qy = -1, arm_a = 'heft', note_a = 'shield', arm_b = 'fire', note_b = 'orbital', leaf_x = 'mend', leaf_y = 'turret'})
  table.insert(Prestige.UNITS, {key = 'shotgun', name = 'Shotgun', qx = -1, qy = 1, arm_a = 'aspd', note_a = 'frost_nova', arm_b = 'crit', note_b = 'curse', leaf_x = 'bloodlust', leaf_y = 'meteor'})
  table.insert(Prestige.UNITS, {key = 'laser', name = 'Laser', qx = 1, qy = 1, arm_a = 'shock', note_a = 'lightning_ball', arm_b = 'damage', note_b = 'resonance', leaf_x = 'orbital', leaf_y = 'repeat'})
  Prestige.rebuild_tree()
  check(#Prestige.NODES == 54 and Prestige.NODE['sword'].links[1] == Prestige.GATE_NODE and Prestige.has('archer_l3'), 'a unit added is a branch off the first node, and the tree held stays held')
  check(Prestige.buy('sword') and Prestige.buy('shotgun'), 'second and third unit')
  check(Prestige.blocked_reason('laser') == 'party_full', 'fourth unit refused')
  units = Prestige.build_units()
  check(#units == 3, 'party of three')
  for _, unit in ipairs(units) do
    check(unit.level == 1 and type(unit.troop_count) == 'number' and unit.troop_count == (unit.character == 'archer' and 3 or 1), unit.character .. ' has ' .. tostring(unit.troop_count) .. ' troops')
  end
  check(Prestige.unit_troops('laser') == 1 and Prestige.unit_troops('sword') == 1, 'every other unit is one troop')
  plain(units, 'units')
  check(Prestige.buy('sword_l2') and math.abs(Prestige.unit_damage_mult('sword') - 1.2) < 1e-9 and math.abs(Prestige.unit_damage_mult('archer') - 1.4) < 1e-9 and Prestige.unit_damage_mult('shotgun') == 1, 'a unit\'s damage nodes are its own')
  check(not Prestige.unit_has_perk('sword', 'haste'), 'and so are its perks')
  check(Prestige.build_units()[2].troop_count == 1 and Prestige.build_units()[2].level == 1, 'and add no troops')
  check(Prestige.refund('sword_l2') and Prestige.unit_damage_mult('sword') == 1, 'handing one back takes it away')
  check(Prestige.refund('shotgun') and Prestige.can_buy('laser'), 'handing a unit back frees its place')
  for _ = 1, 3 do table.remove(Prestige.UNITS) end
  Prestige.rebuild_tree()
  for id in pairs(r.tree) do if not archer_tree[id] then r.tree[id] = nil end end
  check(#Prestige.NODES == 15 and Prestige.NODE['sword'] == nil and #Prestige.build_units() == 1, 'and the tree is the Archer\'s again')
end

-- the next run starts from nothing again
Prestige.end_run()
check(Prestige.run == nil and not Prestige.has('archer') and Prestige.damage_mult() == 1 and Prestige.unit_damage_mult('archer') == 1, 'an ended run leaves no tree behind')
r = Prestige.new_run(2)
check(r.points == 3 and Prestige.held_count() == 1 and Prestige.has('archer') and not Prestige.has('power') and #Prestige.build_units() == 1, 'every run gets a fresh tree')

-- a run saved and loaded (run.txt holds plain tables) is taken up as it was
do
  local saved = {level = 3, wave = 2, points = 1, tree = {archer = true, power = true, nonsense = true}, started = true}
  local got = Prestige.resume(saved)
  check(got == saved and Prestige.run == saved and Prestige.has('power') and not Prestige.has('nonsense') and Prestige.points() == 1 and got.started == true, 'a saved run comes back with its tree, points and start')
  check(Prestige.start_level() == saved and saved.wave == 1 and saved.started and Prestige.points() == 1 and Prestige.has('power'), 'a started level is played again from wave 1 with the same tree, its points still spent')
  got = Prestige.resume({level = 3, tree = {archer = true}, started = 'yes'})
  check(got.started == false, 'only true counts as started')
  got = Prestige.resume({})
  check(got.wave == 1 and got.points == 0 and Prestige.has('archer') and Prestige.held_count() == 1 and got.started == false, 'an empty one is a fresh run')
  got = Prestige.resume(nil)
  check(Prestige.run == got and got.wave == 1 and not got.started, 'and so is none')
end

-- the levels
check(#PRESTIGE_LEVEL_ROWS == 2 and #PRESTIGE_LEVEL_ROWS[1] == 5 and #PRESTIGE_LEVEL_ROWS[2] == 5, 'two tracks of five')
check(table.concat(PRESTIGE_LEVELS, ',') == '1,2,3,4,6,7,8,9,10,11', 'places 1 to 10 play authored 1, 2, 3, 4, 6 and 7, 8, 9, 10, 11')
check(Prestige.level_index(5) == nil and Prestige.level_state(5) == 'locked', 'authored 5 is not played')
for place, level in ipairs(PRESTIGE_LEVELS) do check(Prestige.level_number(level) == place and Prestige.level_index(level) == place, 'authored ' .. level .. ' is shown as level ' .. place) end
check(Prestige.level_number(30) == 30, 'the debug arena keeps its own number')
check(Prestige.is_boss(PRESTIGE_LEVELS[5]) and Prestige.is_boss(PRESTIGE_LEVELS[10]) and not Prestige.is_boss(PRESTIGE_LEVELS[4]), 'each track ends with its boss')
check(Prestige.level_boss(6) == 'Stompy' and Prestige.level_boss(11) == 'Dragon' and Prestige.level_boss(3) == nil, 'two of them bosses')
check(PRESTIGE_LEVEL_WAVES == 3 and Prestige.level_waves(1) == 3 and Prestige.level_waves(2) == 3 and Prestige.level_waves(10) == 3 and Prestige.level_waves(6) == 1 and Prestige.level_waves(11) == 1, 'three waves a level, one on a boss level')
PRESTIGE_LEVEL_WAVES_BY_LEVEL[4] = 5
check(Prestige.level_waves(4) == 5 and Prestige.level_waves(5) == 3, 'unless a level is given its own number')
PRESTIGE_LEVEL_WAVES_BY_LEVEL[4] = nil
check(LEVEL_SPAWN_POOLS[1].spawn_director.setpoints.small_archer == nil and LEVEL_SPAWN_POOLS[2].spawn_director.setpoints.small_archer ~= nil, 'no small archers on level 1')
if LEVEL_SPAWN_POOLS then
  local roster = table.concat(Prestige.level_roster(2), ',')
  check(roster == 'Swarmer,Small archer,Pulsar', 'the roster is read from the spawn table: ' .. roster)
  check(#Prestige.level_roster(6) == 0, 'a boss level has none')
end
state = {}
check(Prestige.level_state(1) == 'open' and Prestige.level_state(2) == 'locked' and Prestige.level_state(7) == 'locked' and Prestige.default_level() == 1, 'a new save has place 1 open, the rest locked')
-- what opens what, by place
do
  local need = {[2] = 1, [3] = 2, [4] = 3, [5] = 4, [6] = 1, [7] = 6, [8] = 7, [9] = 8, [10] = 9}
  for place, level in ipairs(PRESTIGE_LEVELS) do
    local req = Prestige.level_requires(level)
    check((req and Prestige.level_index(req)) == need[place], 'place ' .. place .. ' needs place ' .. tostring(need[place]))
  end
  check(table.concat(Prestige.levels_opened_by(1), ',') == '2,7', 'place 1 opens places 2 and 6')
  check(#Prestige.levels_opened_by(6) == 0 and #Prestige.levels_opened_by(11) == 0, 'the bosses open nothing')
end
check(Prestige.level_state(99) == 'locked', 'a level not in the list is never open')

-- a level played through: its points spent first, none earned, then cleared
do
  local saves = 0
  system = {save_state = function() saves = saves + 1 end}
  r = Prestige.new_run(1)
  check(Prestige.buy('power') and Prestige.buy('archer_l2') and r.points == 0, 'the level\'s two points buy two nodes')
  check(not Prestige.buy('archer_a1'), 'and no more')
  Prestige.start_level()
  local run = {level = 1}
  local waves = Prestige.level_waves(1)
  for wave = 1, waves - 1 do
    local a = Prestige.wave_cleared(run)
    check(a.wave == wave and a.waves == waves and a.points == nil and not a.level_done, 'wave ' .. wave .. ' is cleared')
    check(r.wave == wave + 1 and Prestige.run == r and r.points == 0 and r.between_waves == nil, 'and the run moves on to the next wave, with no point earned')
  end
  check(saves == 0 and not Prestige.cleared(1), 'nothing is kept until the level is cleared')
  check(Prestige.has('archer_l2'), 'the tree is the same all level')
  local a = Prestige.wave_cleared(run)
  check(a.level_done and a.wave == waves, 'the last wave clears the level')
  check(Prestige.cleared(1) and saves == 1 and Prestige.level_state(1) == 'cleared' and Prestige.level_state(2) == 'open' and Prestige.level_state(7) == 'open' and Prestige.level_state(3) == 'locked' and Prestige.level_state(8) == 'locked', 'place 1 is cleared and both tracks open: saved once')
  check(Prestige.run == nil and Prestige.damage_mult() == 1, 'the run is over and its tree zeroed')
  check(Prestige.last_result.cleared and Prestige.last_result.level == 1, 'the level list is told')
  check(state.prestige.last_level == 1 and Prestige.default_level() == 1, 'the last level played is selected again')
  state.prestige.last_level = nil
  check(Prestige.default_level() == 2, 'or else the lowest open level not cleared')
  state.prestige.last_level = 99
  check(Prestige.default_level() == 2, 'a last level not in the grid is ignored')
  state.prestige.last_level = 8
  check(Prestige.default_level() == 2, 'and so is one that is locked')
  state.prestige.last_level = nil
end

-- a boss level is one wave: clearing it clears the level
do
  for _, level in ipairs{2, 3} do state.prestige.cleared[level] = true end
  check(Prestige.level_state(6) == 'locked' and Prestige.level_state(4) == 'open', 'Stompy waits for place 4')
  state.prestige.cleared[4] = true
  check(Prestige.level_state(6) == 'open' and Prestige.level_state(8) == 'locked', 'and opens after it; the second track is its own')
  Prestige.new_run(6)
  local a = Prestige.wave_cleared({level = 6})
  check(a.level_done and a.waves == 1 and Prestige.cleared(6) and #Prestige.levels_opened_by(6) == 0, 'one wave and the boss level is cleared')
  check(Prestige.wave_quota(6, 1) == nil and Prestige.level_points(6) == 6, 'a boss level has no core quota: the boss fight is as it was')
  for _, level in ipairs{7, 8, 9} do
    check(Prestige.level_state(Prestige.levels_opened_by(level)[1]) == 'locked', 'the second track opens a step at a time')
    state.prestige.cleared[level] = true
  end
  check(Prestige.level_state(10) == 'open' and Prestige.level_state(11) == 'locked', 'the Dragon waits for place 9')
  state.prestige.cleared[7], state.prestige.cleared[8], state.prestige.cleared[9] = nil, nil, nil
end

-- dying ends the run
do
  r = Prestige.new_run(7)
  Prestige.wave_cleared({level = 7})
  Prestige.buy('power')
  Prestige.run_lost({level = 7})
  check(Prestige.run == nil and not Prestige.cleared(7) and Prestige.level_state(7) == 'open', 'a lost run clears nothing')
  local last = Prestige.last_result
  check(last and not last.cleared and last.level == 7 and last.wave == 2 and last.waves == Prestige.level_waves(7), 'and says how far it got')
end

-- the debug arena pays nothing and clears nothing
DEBUG_LEVEL_NUMBER = 30
do
  Prestige.last_result = nil
  Prestige.new_run(30)
  local a = Prestige.wave_cleared({level = 30})
  check(a.debug and a.level_done and Prestige.run == nil and not Prestige.cleared(30) and Prestige.last_result == nil, 'the debug arena clears nothing')
  Prestige.new_run(30)
  Prestige.run_lost({level = 30})
  check(Prestige.last_result == nil, 'and leaves no result')
  Prestige.set_position(30, 1, true)
  check(SCALED_ENEMY_HP(30, 100) == Prestige.authored_hp_fn(30, 100), 'and is unscaled')
end

-- resetting the save
Prestige.new_run(3)
Prestige.reset()
check(Prestige.run == nil and Prestige.last_result == nil and not Prestige.cleared(1) and Prestige.level_state(2) == 'locked', 'a reset clears every level and any run')
check(type(state.prestige) == 'table' and next(state.prestige.cleared) == nil, 'leaving an empty record')
state = {prestige = {cores = 40, tree = {archer = true}, zones = {1}}}
check(Prestige.level_state(2) == 'locked' and type(Prestige.progress().cleared) == 'table' and state.prestige.cores == nil, 'a save from before the level list starts over')

-- difficulty: hp by wave, damage as authored
Prestige.set_position(1, 1)
check(math.abs(SCALED_ENEMY_HP(1, 100) - 100 * PRESTIGE_WAVE_HP) < 1e-9 and PRESTIGE_WAVE_HP == 1, 'a first wave: hp as the authored curve')
check(SCALED_ENEMY_DAMAGE(1, 10) == authored_dmg(1, 10), 'damage as authored')
check(PRESTIGE_WAVE_HP_GROWTH == 1 and Prestige.hp_mult(1, 5) == Prestige.hp_mult(1, 1), 'enemies have the same hp on every wave')
for wave = 2, 5 do
  check(math.abs(Prestige.hp_mult(1, wave) / Prestige.hp_mult(1, wave - 1) - PRESTIGE_WAVE_HP_GROWTH) < 1e-9, 'wave ' .. wave .. ' has PRESTIGE_WAVE_HP_GROWTH times the hp of the one before')
end
check(Prestige.hp_mult(1, 9) == Prestige.hp_mult(1, 5), 'and no wave past the last')
Prestige.set_position(4, 3)
check(math.abs(SCALED_ENEMY_HP(4, 100) - Prestige.authored_hp_fn(4, 100) * PRESTIGE_WAVE_HP * PRESTIGE_WAVE_HP_GROWTH^2) < 1e-6, 'the authored curve is kept under it')
check(Prestige.hp_mult(7, 1) == Prestige.hp_mult(1, 1) and Prestige.hp_mult(10, 5) == Prestige.hp_mult(2, 5), 'nothing more from level to level')
check(Prestige.hp_mult(6, 1) == 1.5 and Prestige.hp_mult(11, 3) == 1.5 and PRESTIGE_BOSS_LEVEL_HP == 1.5, 'a boss level: 1.5')
check(math.abs(PRESTIGE_FIXED_DAMAGE - 0.8) < 1e-9, 'fixed damage follows the first wave\'s hp: 4 at 5, 0.8 at 1')

-- the waves' quotas: 20 cores, 8 more each wave
check(PRESTIGE_WAVE_QUOTA == 20 and PRESTIGE_WAVE_QUOTA_STEP == 8, 'quota 20, +8 a wave')
for wave = 1, 3 do check(Prestige.wave_quota(2, wave) == 20 + 8*(wave - 1), 'wave ' .. wave .. ' asks for ' .. (20 + 8*(wave - 1))) end
check(Prestige.wave_quota(2, 9) == Prestige.wave_quota(2, 3), 'no wave past the last')
check(Prestige.wave_quota(6, 1) == nil and Prestige.wave_quota(11, 1) == nil and Prestige.wave_quota(30, 1) == nil, 'no quota on a boss level or in the debug arena')
check(Prestige.wave_plan == nil and PRESTIGE_WAVE_POINTS == nil and PRESTIGE_WAVE_SECONDS == nil and PRESTIGE_PARTY_DPS == nil and PRESTIGE_WAVE_COUNT_GROWTH == nil and PRESTIGE_REVEAL_AT == nil, 'wave budgets and wave points are gone')

-- drops: by class, more for a big enemy by its hp, folded into a few particles
do
  check(Prestige.drop_count('regular_enemy') == 1 and Prestige.drop_count('special_enemy') == 5 and Prestige.drop_count('boss') == 40, 'drops by class')
  check(Prestige.drop_count('enemy_critter') == 0 and Prestige.drop_count(nil) == 0, 'critters drop nothing')
  -- a level-1 swarmer, as core_particle.lua measures it: the Zergling's 35
  local swarmer = REGULAR_ENEMY_HP * enemy_type_to_stats.swarmer.hp
  check(math.abs(swarmer - 35) < 1e-9, 'a level-1 swarmer has 35 hp: ' .. swarmer)
  check(Prestige.drop_count('regular_enemy', swarmer, swarmer) == 1, 'a swarmer drops one')
  local tank = 280 * 0.4 * PRESTIGE_SPECIAL_HP
  check(Prestige.drop_count('special_enemy', tank, swarmer) == 5, 'a tank (56 hp) drops its class\'s five: ' .. Prestige.drop_count('special_enemy', tank, swarmer))
  check(Prestige.drop_count('special_enemy', 280, swarmer) == 10, 'a bigger one drops 1.25 per swarmer of hp')
  check(Prestige.drop_count('special_enemy', 20, swarmer) == 5, 'never fewer than its class')
  check(Prestige.drop_count('boss', 1e6, swarmer) == 40, 'a boss drops its class')
  local v = Prestige.drop_values(27)
  local sum = 0
  for _, x in ipairs(v) do sum = sum + x end
  check(#v == PRESTIGE_MAX_DROP_OBJECTS and sum == 27 and v[1] == 4 and v[8] == 3, 'a big drop is folded into eight particles that add up')
  check(#Prestige.drop_values(3) == 3 and #Prestige.drop_values(0) == 0, 'a small drop is a particle a core')
end

-- pickups: the nearest living troop in reach pulls a particle in
do
  local a, b, dead = {x = 10, y = 0}, {x = 20, y = 0}, {x = 1, y = 0, dead = true}
  local troops = Prestige.living_troops({{troops = {a, dead}}, {troops = {b}}})
  check(#troops == 2 and troops[1] == a and troops[2] == b, 'the fallen are left out')
  check(Prestige.pickup_target(0, 0, troops) == a, 'the nearest pulls it in')
  check(Prestige.pickup_target(100, 0, troops) == nil, 'nobody out of reach (' .. PRESTIGE_PICKUP_RADIUS .. ')')
  check(Prestige.pickup_target(0, 0, {dead}) == nil, 'and never the fallen')
  check(Prestige.pickup_reached(10, 3, a) and not Prestige.pickup_reached(10, 5, a) and not Prestige.pickup_reached(1, 0, dead), 'collected within ' .. PRESTIGE_PICKUP_COLLECT_DISTANCE)
  check(Prestige.pickup_pitch(0, 20) == 0.9 and Prestige.pickup_pitch(20, 20) == 1.8 and Prestige.pickup_pitch(40, 20) == 1.8, 'the pickup pitch rises with the quota')
  check(math.abs(Prestige.pickup_pitch(10, 20) - 1.35) < 1e-9 and Prestige.pickup_pitch(5, nil) == 0.9, 'halfway between, and low with no quota')
end

-- each wave a little bigger than the one before: PRESTIGE_WAVE_GROWTH
do
  check(PRESTIGE_WAVE_GROWTH == 1.15 and PRESTIGE_WAVE_HP_GROWTH == 1, 'waves grow by 1.15 in numbers, not in hp')
  check(Prestige.wave_scale(1, 1) == 1 and math.abs(Prestige.wave_scale(1, 2) - 1.15) < 1e-9 and math.abs(Prestige.wave_scale(1, 3) - 1.15^2) < 1e-9, 'wave scale 1, 1.15, 1.3225')
  check(Prestige.wave_scale(1, 99) == Prestige.wave_scale(1, Prestige.level_waves(1)) and Prestige.wave_scale(1, 0) == 1 and Prestige.wave_scale(1, nil) == 1, 'clamped to the level\'s waves')
  check(Prestige.wave_scale(6, 1) == 1 and Prestige.wave_scale(11, 3) == 1 and Prestige.wave_scale(30, 3) == 1, '1 on a boss level and in the debug arena')
  local function caps(level)
    local sp = LEVEL_SPAWN_POOLS[level].spawn_director.setpoints
    local out = {}
    for wave = 1, Prestige.level_waves(level) do
      local s = Prestige.wave_scale(level, wave)
      out[wave] = {swarm = Prestige.swarm_cap(sp.swarmer, s), tank = Prestige.slot_cap(sp.tank or 0, s), small = Prestige.slot_cap(sp.small_archer or 0, s)}
    end
    return out
  end
  local c1 = caps(1)
  check(c1[1].swarm == 5 and c1[2].swarm == 6 and c1[3].swarm == 7, 'level 1: 5, 6 and 7 swarmers alive')
  check(c1[1].tank == 1 and c1[2].tank == 1 and c1[3].tank == 1 and c1[3].small == 0, 'level 1: one tank every wave, no small archers')
  local c2 = caps(2)
  check(c2[1].swarm == 4 and c2[2].swarm == 5 and c2[3].swarm == 5, 'level 2: 4, 5 and 5 swarmers alive')
  check(c2[1].tank == 0 and c2[1].small == 1 and c2[2].small == 2 and c2[3].small == 2, 'level 2: no tanks, small archers 1, 2 and 2')
  local c10 = caps(10)
  check(c10[1].swarm == 7 and c10[2].swarm == 8 and c10[3].swarm == 9, 'level 10: 7, 8 and 9 swarmers alive')
  check(c10[1].small == 0, 'and no small archers')
  check(Prestige.slot_cap(4, 1.15) == 4 and Prestige.slot_cap(4, 1.15^2) == 5 and Prestige.slot_cap(1, 1) == 1 and Prestige.slot_cap(2, 1.15) == 2, 'a slot grows only when the scaled setpoint reaches the next one')
  check(Prestige.slot_cap(20, 1.25) == 25, 'whole numbers count exactly')
  check(Prestige.swarm_cap(1, 1) == PRESTIGE_SWARM_MIN and PRESTIGE_SWARM_MIN == 3 and Prestige.swarm_cap(15, 100) == PRESTIGE_MAX_ALIVE and Prestige.slot_cap(3, 1000) == PRESTIGE_MAX_ALIVE, 'never fewer than the floor, never more than the overall cap')
  -- every level has more alive on its last wave than its first: the swarm,
  -- the named slots and the crossing packs together
  local function alive_at(level, wave)
    local d = LEVEL_SPAWN_POOLS[level].spawn_director
    local s = Prestige.wave_scale(level, wave)
    local n = 0
    for slot, sp in pairs(d.setpoints) do
      n = n + ((slot == 'swarmer') and Prestige.swarm_cap(sp, s) or Prestige.slot_cap(sp, s))
    end
    if d.crossing then n = n + Prestige.slot_cap(d.crossing.packs * d.crossing.size[2], s) end
    return n
  end
  for _, level in ipairs{1, 2, 3, 4, 7, 8, 9, 10} do
    check(alive_at(level, 3) > alive_at(level, 1), 'level ' .. level .. ' sends more on its last wave than its first')
  end
end

check(Prestige.zone == nil and Prestige.cores == nil and Prestige.collect == nil and Prestige.budget == nil and Prestige.off_nodes == nil, 'zones and banked cores are gone')
check(PRESTIGE_ZONE_CAP == nil and PRESTIGE_PRICE == nil and PRESTIGE_CORE_PAYOUT == nil, 'and their numbers')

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
  check(near(dmg[1], 0.2) and near(dmg[2], 0.4) and near(dmg[3], 0.6), 'Power: 1.2, 1.4 and 1.6 times the damage')
  check(near(aspd[1], 0.15) and near(aspd[2], 0.3) and near(aspd[3], 0.45), 'Swift: 1.15, 1.3 and 1.45 times the attacks')
  check(near(crit[1], 0.2) and near(crit[2], 0.5) and near(crit[3], 1), 'Precision (off the tree for now): every hit a crit with all three')
  check(near(heft[1], 8) and near(heft[3], 40), 'Heft (off the tree for now) as before')
  check(ITEM_SETS.damage.descriptions[1] == '+20% damage' and ITEM_SETS.damage.descriptions[3] == '+20% damage', 'and the tooltips say the new numbers')
  check(ITEM_SETS.aspd.descriptions[2] == '+15% attack speed' and ITEM_SETS.heft.descriptions[1] == '+8 damage on every hit', 'for every retuned set')
  check(ITEM_SETS.fire.descriptions[1] == 'Hits set enemies alight: +60 burn damage over 5 seconds', 'fire says what it does')
  check(near(ITEM_SETS['repeat'].bonuses[1].stats.repeat_attack_chance * ITEM_STATS.repeat_attack_chance.increment, 0.2), 'Repeat: a fifth of all attacks')
  check(ITEM_SETS['repeat'].descriptions[1] == '20% chance to repeat every attack', 'and says so')
  check(RESONANCE_DAMAGE_PER_ELEMENT == 0.5 and ITEM_SETS.resonance.descriptions[1]:find('+50%%'), 'rare nodes read their retuned constants')
  check(BLOODLUST_ASPD_BOOST_PER_STACK == 0.08, 'Bloodlust is as the game has it')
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
end

print('prestige_tree: ' .. passed .. ' checks passed')
