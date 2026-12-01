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
-- the unlock chain is what is tested here; the game may ship with every
-- level open (PRESTIGE_ALL_LEVELS_OPEN)
local ALL_LEVELS_OPEN_SHIPPED = PRESTIGE_ALL_LEVELS_OPEN
PRESTIGE_ALL_LEVELS_OPEN = false
dofile('prestige/svg_path.lua')

local passed = 0
local function check(cond, msg)
  if not cond then error('FAILED: ' .. msg, 2) end
  passed = passed + 1
end
-- the XP that earns n points in all
local function xp_for(n)
  local s = 0
  for i = 1, n do s = s + Prestige.bar_cost(i) end
  return s
end
-- sets the save's XP so that n points are free to spend
local function set_points(n) Prestige.progress().xp = xp_for(Prestige.points_spent() + n) end

-- the tree itself: the Archer in the middle and 47 nodes to buy, every one
-- a point, every one with a name, words with its numbers, an icon and a
-- branch, laid out in the view with nothing crowding anything
check(#Prestige.NODES == 48 and #Prestige.UNITS == 1 and Prestige.UNITS[1].key == 'archer', 'the tree is the Archer\'s: 48 nodes, got ' .. #Prestige.NODES)
local seen = {}
local V = Prestige.VIEW
for _, n in ipairs(Prestige.NODES) do
  check(not seen[n.id], 'duplicate id ' .. n.id)
  seen[n.id] = true
  check(type(n.cost) == 'number' and n.cost >= 0, 'cost on ' .. n.id)
  local r = Prestige.RADIUS[n.shape]
  check(r ~= nil, n.id .. ' has a shape')
  -- inside the view box, with room for a glow round it and its price above
  check(math.abs(n.x - V.cx) + r + 13 <= V.w/2 and n.y + r + 13 <= V.cy + V.h/2 and n.y - r - 16 >= V.cy - V.h/2, n.id .. ' fits inside the view')
  check(Prestige.ICON[n.icon] ~= nil, n.id .. ' has an icon')
  check(Prestige.BRANCHES[n.branch] ~= nil, n.id .. ' is on a branch')
  check(type(n.name) == 'string' and #n.name > 0 and type(n.text) == 'string' and #n.text > 10, n.id .. ' says what it is and does')
  check(n.unit == 'archer', n.id .. ' is the Archer\'s')
  local grants = (n.kind == 'unit' and 1 or 0) + (n.set and 1 or 0) + (n.perk and 1 or 0) + (n.filler and 1 or 0)
  check(grants == 1 and (n.kind == 'unit' or n.kind == 'item' or n.kind == 'perk' or n.kind == 'filler'), n.id .. ' grants one thing')
  check((n.shape == 'bead') == (n.kind == 'filler'), n.id .. ': the beads, and only they, are fillers')
  if n.kind == 'item' then check(ITEM_SETS[n.set] ~= nil, n.id .. ' names a real set: ' .. tostring(n.set)) end
  for _, l in ipairs(n.links) do check(l == 'start' or Prestige.NODE[l], n.id .. ' links to a real node') end
end
check(not seen.power and not seen.archer_a1 and not seen.archer_l2 and not seen.archer_haste and Prestige.GATE_NODE == nil, 'the old nodes and the gate are gone')
check(Prestige.damage_mult == nil and Prestige.unit_damage_mult == nil and Prestige.gate_open == nil and PRESTIGE_GATE_DAMAGE == nil and PRESTIGE_UNIT_DAMAGE == nil, 'and their rules with them')
for i, a in ipairs(Prestige.NODES) do
  for j, b in ipairs(Prestige.NODES) do
    if i < j then
      local d = math.sqrt((a.x - b.x)^2 + (a.y - b.y)^2)
      check(d >= Prestige.RADIUS[a.shape] + Prestige.RADIUS[b.shape] + 20, a.id .. ' and ' .. b.id .. ' crowd each other (' .. d .. ')')
    end
  end
end

-- the layout: centred on the Archer, a web out from it on every side; no
-- link crosses another or runs over a node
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
  local centre = Prestige.NODE[Prestige.FREE_NODE]
  check(centre.x == 0 and centre.y == 0 and V.cx == 0 and V.cy == 0 and centre.shape == 'hub' and centre.links[1] == 'start' and #centre.links == 1, 'the Archer is the middle of the view, and the only node hanging from the start')
  check(x0 == -x1 and y0 == -y1 and x1 >= 300 and y1 >= 300 and x1 <= 340 and y1 <= 340, 'the web goes out as far on every side')
  check(Prestige.NODE.focus.y < 0 and Prestige.NODE.splash.x > 0 and Prestige.NODE.bloodlust.x < 0 and Prestige.NODE.frost.y > 0, 'Focus up, Spread right, Frenzy left, Control down')
  -- four beads start on the Archer, each with its branch's first notable behind it
  local firsts = {}
  for _, n in ipairs(Prestige.NODES) do
    for _, l in ipairs(n.links) do
      if l == Prestige.FREE_NODE then firsts[#firsts + 1] = n.id; check(n.shape == 'bead', n.id .. ': a bead is the first step out of the middle') end
    end
  end
  table.sort(firsts)
  check(table.concat(firsts, ',') == 'control_b0,focus_b0,frenzy_b0,spread_b0', 'four beads start on the Archer: ' .. table.concat(firsts, ','))
  for first, bead in pairs{focus = 'focus_b0', splash = 'spread_b0', bloodlust = 'frenzy_b0', frost = 'control_b0'} do
    check(Prestige.NODE[first].shape == 'notable' and Prestige.NODE[first].links[1] == bead, first .. ' is the first notable of its branch, one bead out')
  end
  local shapes = {}
  for _, n in ipairs(Prestige.NODES) do shapes[n.shape] = (shapes[n.shape] or 0) + 1 end
  check(shapes.hub == 1 and shapes.notable == 17 and shapes.bead == 30, 'the Archer, 17 notables and 30 beads')
  -- two notables are never side by side, but for a node that deepens
  -- another, and Mend beside Frost
  local beside = {focus_deep = 'focus', splash_wide = 'splash', multishot_2 = 'multishot', frenzy = 'bloodlust', mend = 'frost'}
  for _, n in ipairs(Prestige.NODES) do
    if n.shape ~= 'bead' then
      for _, o in ipairs(Prestige.NEIGHBORS[n.id]) do
        if o ~= 'start' and Prestige.NODE[o].shape ~= 'bead' then
          check(beside[n.id] == o or beside[o] == n.id, n.id .. ' and ' .. o .. ' have a bead between them')
        end
      end
    end
  end
  -- on a path from one notable to the next are one to three beads, and all
  -- three happen
  local gaps = {}
  for _, n in ipairs(Prestige.NODES) do
    if n.shape ~= 'bead' then
      local dist, queue = {}, {}
      for _, o in ipairs(Prestige.NEIGHBORS[n.id]) do
        if o ~= 'start' and Prestige.NODE[o].shape == 'bead' then dist[o] = 1; queue[#queue + 1] = o end
      end
      local i = 1
      while queue[i] do
        local d = dist[queue[i]]
        for _, o in ipairs(Prestige.NEIGHBORS[queue[i]]) do
          if o ~= n.id and Prestige.NODE[o].shape ~= 'bead' then
            check(d >= 1 and d <= 3, n.id .. ' to ' .. o .. ': ' .. d .. ' beads')
            gaps[d] = true
          elseif o ~= n.id and not dist[o] then
            dist[o] = d + 1; queue[#queue + 1] = o
          end
        end
        i = i + 1
      end
    end
  end
  check(gaps[1] and gaps[2] and gaps[3], 'there are paths of one, two and three beads')
  -- the corners: the strong notables, on the diagonals, each with three
  -- ways in: its diagonal, and one bead from the outer notable either side
  for corner, sides in pairs{giant = {'precision', 'multishot'}, storm = {'multishot', 'frost_nova'}, curse = {'frost_nova', 'point_blank'}, ['repeat'] = {'point_blank', 'precision'}} do
    local nb = Prestige.NEIGHBORS[corner]
    local beads = 0
    for _, o in ipairs(nb) do if Prestige.NODE[o].shape == 'bead' then beads = beads + 1 end end
    check(#nb == 3 and beads == 3, corner .. ' is a corner with three ways in')
    check(math.abs(math.abs(Prestige.NODE[corner].x) - math.abs(Prestige.NODE[corner].y)) < 1e-9, corner .. ' is on a diagonal')
    for _, other in ipairs(sides) do
      local joined = false
      for _, o in ipairs(nb) do
        for _, p in ipairs(Prestige.NEIGHBORS[o]) do if p == other then joined = true end end
      end
      check(joined, corner .. ' is one bead from ' .. other)
    end
  end
  -- damage beads on the Focus and Spread side, move speed on the Frenzy and
  -- Control side
  local fill, kinds = {}, {damage = 0, move = 0}
  for _, n in ipairs(Prestige.NODES) do
    if n.filler then
      fill[n.branch .. n.filler] = (fill[n.branch .. n.filler] or 0) + 1
      kinds[n.filler] = kinds[n.filler] + 1
      if n.branch ~= 'between' then check(n.filler == ((n.branch == 'focus' or n.branch == 'spread') and 'damage' or 'move'), n.id .. ' is its branch\'s kind of bead') end
    end
  end
  check(kinds.damage == 15 and kinds.move == 15, 'fifteen beads of each kind')
  check(fill.focusdamage == 3 and fill.spreaddamage == 2 and fill.frenzymove == 2 and fill.controlmove == 3 and fill.betweendamage == 10 and fill.betweenmove == 10, 'ten beads on the branches, twenty between them')
  -- the beads are spread through the tree, not a ring round its edge: at
  -- every depth, and no more than a third of them out by the rim
  do
    local reach = 0
    for _, n in ipairs(Prestige.NODES) do reach = math.max(reach, math.sqrt(n.x^2 + n.y^2)) end
    local bands = {0, 0, 0, 0, 0}
    for _, n in ipairs(Prestige.NODES) do
      if n.shape == 'bead' then
        local band = math.min(5, math.floor(math.sqrt(n.x^2 + n.y^2) / reach * 5) + 1)
        bands[band] = bands[band] + 1
      end
    end
    check(bands[1] + bands[2] >= 4 and bands[3] >= 4 and bands[4] >= 4 and bands[5] >= 4 and bands[5] <= 10, 'beads at every depth: ' .. table.concat(bands, ', '))
  end
  -- every node is reachable from the middle
  local reached, queue = {[Prestige.FREE_NODE] = true}, {Prestige.FREE_NODE}
  local i = 1
  while queue[i] do
    for _, o in ipairs(Prestige.NEIGHBORS[queue[i]]) do
      if o ~= 'start' and not reached[o] then reached[o] = true; queue[#queue + 1] = o end
    end
    i = i + 1
  end
  for _, n in ipairs(Prestige.NODES) do check(reached[n.id], n.id .. ' is reachable from the Archer') end
  -- a node that deepens another hangs off it alone
  for id, base in pairs{focus_deep = 'focus', splash_wide = 'splash', multishot_2 = 'multishot', frenzy = 'bloodlust'} do
    local nb = Prestige.NEIGHBORS[id]
    check(#nb == 1 and nb[1] == base, id .. ' can only be reached through ' .. base)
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

-- XP and points: no points by level any more; one tree for the save,
-- bought with points from XP bars that rise
do
  local buyable = 0
  for _, n in ipairs(Prestige.NODES) do if n.cost > 0 then buyable = buyable + 1 end end
  check(buyable == 47, 'the tree has 47 nodes to buy')
  for place, level in ipairs(PRESTIGE_LEVELS) do
    check(Prestige.level_column(level) == (place - 1) % 5 + 1, 'place ' .. place .. ' is in column ' .. ((place - 1) % 5 + 1))
  end
  check(PRESTIGE_LEVEL_POINTS == nil and Prestige.level_points == nil, 'no points by level')
  check(Prestige.xp_mult(1) == 1 and math.abs(Prestige.xp_mult(20) - 2.14) < 1e-9 and Prestige.xp_mult(30) == 1, 'XP x1 on level 1 rising 0.06 a place to x2.14 on 20 (x1 off the grid)')
  for place = 2, 20 do check(Prestige.xp_mult(place) > Prestige.xp_mult(place - 1), 'later levels pay more: ' .. place) end
  for n = 1, 30 do check(Prestige.bar_cost(n + 1) > Prestige.bar_cost(n), 'each bar costs more than the one before: ' .. n) end
  check(Prestige.bar_cost(1) == 40 and Prestige.bar_cost(2) == 110 and Prestige.bar_cost(3) == 180, 'bars of 40, 110, 180 ...')
  local n, into, cost = Prestige.bars(0)
  check(n == 0 and into == 0 and cost == 40, 'no XP, no points, 40 to the first')
  n, into, cost = Prestige.bars(39.5)
  check(n == 0 and into == 39.5, 'just short of a bar is no point')
  n, into, cost = Prestige.bars(40)
  check(n == 1 and into == 0 and cost == 110, 'a full bar is a point')
  n, into, cost = Prestige.bars(330 + 5)
  check(n == 3 and into == 5 and cost == 250, 'three points need 330')
  for k = 1, 16 do check(Prestige.bars(xp_for(k)) == k and Prestige.bars(xp_for(k) - 1) == k - 1, k .. ' points need ' .. xp_for(k)) end
  check(xp_for(16) == 9040 and xp_for(8) == 2280, '8 points 2280, 16 points 9040')

  -- what a level pays
  check(Prestige.level_cores(1) == 84 and Prestige.level_cores(2) == 84 and Prestige.level_cores(19) == 84, 'a three-wave level: 20 + 28 + 36 = 84 cores')
  check(Prestige.miniboss_cores(5) == 70 and Prestige.level_cores(5) == 48 + 70 and Prestige.miniboss_cores(15) == 100 and Prestige.level_cores(15) == 48 + 100, 'the minibosses are worth 70 and 100 cores (their hp in swarmers x 1.25)')
  check(Prestige.level_cores(10) == PRESTIGE_XP_BOSS and Prestige.level_cores(20) == 84, 'a boss level: the boss is worth a level, 84')
  check(math.abs(Prestige.clean_clear_xp(1) - 114) < 1e-9 and math.abs(Prestige.clean_clear_xp(20) - 114 * 2.14) < 1e-9, 'a clean clear: (84 + 10 + 20) x the multiplier')

  -- The pace: points coming into each level for a player who clears each
  -- level at the first try, and for one who needs three (two lost tries
  -- picking up half the level's cores, a lost boss fight nothing), against
  -- the old fresh-tree table.
  local old = {3, 3, 4, 4, 6, 6, 7, 7, 9, 9, 9, 10, 10, 12, 12, 13, 13, 15, 15, 16}
  local function pts(xp) local k, a, c = Prestige.bars(xp); return k + a / c end
  local first, three = 0, 0
  local into = {}
  print('XP pace: level, mult, cores, clear, first clear, clean-clear XP | points coming in: first try, three tries, old table')
  for place, level in ipairs(PRESTIGE_LEVELS) do
    local m = Prestige.xp_mult(level)
    local cores = Prestige.level_cores(level)
    local quota_cores = 0
    for wave = 1, Prestige.level_waves(level) do quota_cores = quota_cores + ((not Prestige.miniboss(level, wave)) and (Prestige.wave_quota(level, wave) or 0) or 0) end
    into[place] = {pts(first), pts(three)}
    print(string.format('  %2d  x%.2f  %3d  %4.1f  %4.1f  %5.1f | %4.1f  %4.1f  %2d', place, m, cores, Prestige.clear_xp(level), Prestige.first_clear_xp(level),
      Prestige.clean_clear_xp(level), into[place][1], into[place][2], old[place]))
    first = first + Prestige.clean_clear_xp(level)
    three = three + Prestige.clean_clear_xp(level) + 2 * (quota_cores / 2) * m
    check(into[place][2] >= into[place][1], 'three tries never fewer points than one')
  end
  check(into[1][1] == 0 and into[1][2] == 0, 'level 1 is played with nothing')
  check(Prestige.bars(Prestige.level_cores(1) / 2 * Prestige.xp_mult(1)) >= 1 and Prestige.bars(40) == 1, 'a lost level-1 try with half its cores (42) is a point for the next try')
  check(into[2][1] >= 1 and into[2][1] <= 2.5 and into[20][1] >= 8 and into[20][1] <= 11, 'first try every time: 1-2 points into level 2, 8-11 into level 20')
  check(into[2][2] >= 2 and into[2][2] <= 3.5 and into[20][2] >= 12 and into[20][2] <= 16, 'three tries a level: 2-3 into level 2, 12-16 into level 20')
  for place = 2, 20 do check(into[place][1] <= old[place] and into[place][1] >= old[place] * 0.4, 'first try: under the old table, at least about half: ' .. place) end
end

-- a new run: the Archer held already, free, and nothing else
local r = Prestige.new_run(1)
check(Prestige.run == r and r.level == 1 and r.wave == 1 and r.points == nil and r.tree == nil and r.started == false, 'a run is its level, its wave and whether it has started: no points or tree of its own')
check(Prestige.xp() == 0 and Prestige.points() == 0 and Prestige.points_earned() == 0, 'a fresh save has no XP and no points')
check(Prestige.has('archer') and Prestige.held_count() == 1 and Prestige.NODE.archer.cost == 0, 'holding the free Archer alone')
local units = Prestige.build_units()
check(#units == 1 and units[1].character == 'archer' and units[1].level == 1 and units[1].troop_count == 3 and next(units[1].items) == nil, 'party is one level-1 archer of three troops, carrying nothing: the middle gives no bonus')
check(not Prestige.can_refund('archer') and not Prestige.refund('archer') and Prestige.kept('archer'), 'the Archer is never handed back')

-- prices: a point a node, the archer free
for _, n in ipairs(Prestige.NODES) do
  if n.id == Prestige.FREE_NODE then check(n.cost == 0, 'the archer is free')
  else check(n.cost == 1 and PRESTIGE_NODE_PRICE == 1, n.id .. ' costs one point, not ' .. n.cost) end
end

-- nothing is gated: the bead each way out of the middle can be bought
-- straight away, and the next step only once the one before it is held
for _, n in ipairs(Prestige.NODES) do check(Prestige.visible(n.id), 'the whole tree is shown from the start: ' .. n.id) end
check(not Prestige.visible('nonsense'), 'but not what is not in it')
check(Prestige.blocked_reason('focus_b0') == 'points', 'with no points nothing can be bought')
set_points(4)
for _, id in ipairs{'focus_b0', 'spread_b0', 'frenzy_b0', 'control_b0'} do check(Prestige.can_buy(id), id .. ' can be bought first') end
for _, id in ipairs{'focus', 'splash', 'bloodlust', 'frost'} do check(Prestige.blocked_reason(id) == 'not_connected', id .. ' waits for its bead') end
for _, n in ipairs(Prestige.NODES) do
  local why = Prestige.blocked_reason(n.id)
  check(why ~= 'gated', n.id .. ' is never gated')
  if n.id ~= 'archer' and n.links[1] ~= 'archer' then check(why == 'not_connected', n.id .. ' waits for a neighbour: ' .. tostring(why)) end
end
set_points(0)
check(Prestige.blocked_reason('focus_b0') == 'points' and not Prestige.buy('focus_b0'), 'cannot buy with no points')
set_points(3)
check(Prestige.buy('focus_b0') and Prestige.buy('focus') and Prestige.buy('focus_deep') and Prestige.points() == 0, 'three points: a bead, a notable and the node that deepens it')
check(not Prestige.buy('spread_b0') and Prestige.blocked_reason('spread_b0') == 'points', 'and no more')
check(Prestige.refund('focus_deep') and Prestige.points() == 1 and Prestige.buy('in_ne') and Prestige.points() == 0 and Prestige.blocked_reason('splash') == 'points', 'or a step across towards Splash')
check(Prestige.refund('in_ne') and Prestige.refund('focus') and Prestige.refund('focus_b0') and Prestige.points() == 3 and Prestige.held_count() == 1, 'handed back, the points return')

-- no flat attack speed anywhere: no node is a set piece that adds aspd
for _, n in ipairs(Prestige.NODES) do
  if n.set then
    for i = 1, 4 do
      local bonus = ITEM_SETS[n.set].bonuses[i]
      check(not (bonus and bonus.stats and bonus.stats.aspd), n.id .. ' adds no attack speed')
    end
  end
  check(n.set ~= 'aspd' and not n.text:find('attack speed', 1, true) or n.id == 'bloodlust', n.id .. ' is no attack speed node')
end
check(PRESTIGE_SET_PIECES.aspd == nil, 'the Swift pieces are gone')
check(Prestige.NODE.bloodlust.set == 'bloodlust' and Prestige.NODE.point_blank.perk == 'haste', 'the conditional ones stay: Bloodlust (on a kill) and Point blank (close in)')

-- buying a whole branch and more: items follow the set nodes, however many
set_points(1000)
check(Prestige.blocked_reason('multishot') == 'not_connected', 'cannot skip along a path')
check(Prestige.blocked_reason('focus') == 'not_connected' and Prestige.buy('focus_b0') and Prestige.buy('focus') and Prestige.blocked_reason('precision') == 'not_connected' and Prestige.buy('focus_b1') and Prestige.blocked_reason('precision') == 'not_connected', 'beads stand between two notables: two before Precision')
check(Prestige.refund('focus_b1') and Prestige.refund('focus') and Prestige.refund('focus_b0'), 'handed back')
for _, id in ipairs{'spread_b0', 'splash', 'splash_wide', 'spread_b1', 'multishot', 'multishot_2', 'out_e_se', 'storm',
    'in_ne', 'focus', 'focus_b1', 'focus_b2', 'precision', 'out_n_ne', 'giant',
    'in_se', 'frost', 'control_b1', 'control_b2', 'frost_nova', 'out_s_sw', 'curse', 'out_se_s'} do
  check(Prestige.buy(id), 'buys ' .. id)
end
units = Prestige.build_units()
check(units[1].level == 1 and units[1].troop_count == 3, 'the archer stays level 1 with three troops')
local n = 0
local sets = {}
for _, item in pairs(units[1].items) do n = n + 1; sets[item.sets[1]] = (sets[item.sets[1]] or 0) + 1; check(item.sets[1] ~= nil and item.colors[1] ~= nil, 'item has a set and a colour') end
check(n == 9 and Prestige.unit_item_count('archer') == 9, 'the archer carries nine items: no cap of six, and no item for a bead (' .. n .. ')')
check(sets.splash == 2 and sets.multi_shot == 2 and sets.damage == nil and sets.shock == 1 and sets.crit == 1 and sets.cold == 1, 'two pieces of Splash and Multi-Shot, one of the rest')
-- the beads add up: eight damage beads, four move speed
local function near(a, b) return math.abs(a - b) < 1e-9 end
check(near(Prestige.filler_total('damage'), 8 * PRESTIGE_FILLER.damage) and near(Prestige.filler_total('move'), 4 * PRESTIGE_FILLER.move), 'eight damage beads are +40%, four move beads +20%: ' .. Prestige.filler_total('damage') .. ', ' .. Prestige.filler_total('move'))
do
  local t = Prestige.troop_rules({character = 'archer'})
  check(near(t.filler_damage, 0.4) and near(t.filler_move, 0.2), 'and a troop made now carries the sums')
end
check(Prestige.unit_set_count('archer', 'splash') == 2 and Prestige.unit_set_count('archer', 'curse') == 1 and Prestige.unit_set_count('archer', 'mend') == 0, 'set pieces are counted')
check(Prestige.unit_has_perk('archer', 'focus') and Prestige.unit_has_perk('archer', 'giant') and not Prestige.unit_has_perk('archer', 'focus_deep') and not Prestige.unit_has_perk('archer', 'haste'), 'perks are held as bought')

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
  local node = Prestige.NODE.point_blank
  check(node and node.kind == 'perk' and node.links[1] == 'frenzy_b1', 'Point blank follows Bloodlust, a bead between')
  check(node.text:find('1.4 within 60', 1, true) and node.text:find('1.2 within 100', 1, true), 'it says its speeds: ' .. node.text)
  check(math.abs(DISTANCE_TIER_TO_COOLDOWN_MULTIPLIER[1] - 1/1.4) < 1e-9 and math.abs(DISTANCE_TIER_TO_COOLDOWN_MULTIPLIER[2] - 1/1.2) < 1e-9 and math.abs(DISTANCE_TIER_TO_COOLDOWN_MULTIPLIER[3] - 1/1.1) < 1e-9, 'and the game reads them')
  check(not Prestige.unit_has_perk('archer', 'haste') and not Prestige.unit_has_perk(nil, 'haste'), 'nobody has it until it is bought')
  local items_before = Prestige.unit_item_count('archer')
  check(Prestige.buy('frenzy_b0') and Prestige.buy('bloodlust') and Prestige.buy('frenzy_b1') and Prestige.buy('point_blank') and Prestige.unit_has_perk('archer', 'haste'), 'the archer has it once bought')
  check(not Prestige.unit_has_perk('sword', 'haste'), 'and only the archer')
  check(Prestige.unit_item_count('archer') == items_before + 1, 'it is not a set piece (Bloodlust is)')
  check(Prestige.refund('point_blank') and not Prestige.unit_has_perk('archer', 'haste'), 'handing it back takes it away')
end

-- refunds: never one that cuts a held node off from the middle
check(not Prestige.can_refund('archer'), 'the free unit is kept')
check(not Prestige.can_refund('splash'), 'Splash is kept while Wide splash hangs from it')
check(not Prestige.can_refund('multishot'), 'Multi-Shot is kept while Volley hangs from it')
-- Giant slayer is held one way, through Precision, until the bead that
-- joins it to Multi-Shot is bought too
check(not Prestige.can_refund('precision') and not Prestige.can_refund('out_n_ne'), 'Precision and the bead past it hold Giant slayer up')
check(Prestige.buy('out_ne_e'), 'the bead between Giant slayer and Multi-Shot bought')
check(Prestige.can_refund('focus') and Prestige.can_refund('precision') and Prestige.can_refund('out_n_ne'), 'so Focus or Precision can go: Giant slayer still reaches the middle round the web')
check(Prestige.refund('out_ne_e'), 'that bead handed back')
check(not Prestige.can_refund('precision'), 'and now Precision holds Giant slayer up again')
check(Prestige.buy('out_ne_e') and Prestige.can_refund('focus'), 'bought again, there are two ways again')
check(Prestige.can_refund('frenzy_b1') and not Prestige.can_refund('out_s_sw'), 'a bead with nothing past it can go; one that holds Curse cannot')
local before = Prestige.points()
check(Prestige.refund('multishot_2') and Prestige.points() == before + 1, 'a leaf comes back for its point')
-- every held node's refund is allowed exactly when the rest still reach the middle
for _, node in ipairs(Prestige.NODES) do
  if Prestige.has(node.id) and node.id ~= 'archer' then
    local tree = {}
    for id in pairs(Prestige.tree()) do if id ~= node.id then tree[id] = true end end
    local reached, queue = {archer = true}, {'archer'}
    local i = 1
    while queue[i] do
      for _, o in ipairs(Prestige.NEIGHBORS[queue[i]]) do
        if o ~= 'start' and tree[o] and not reached[o] then reached[o] = true; queue[#queue + 1] = o end
      end
      i = i + 1
    end
    local whole = true
    for id in pairs(tree) do if not reached[id] then whole = false end end
    check(Prestige.can_refund(node.id) == whole, node.id .. ': refund allowed only if nothing is orphaned')
  end
end

-- the tree is the save's: it outlasts a run, a change of level, a loss
Prestige.end_run()
check(Prestige.run == nil and Prestige.has('archer') and Prestige.has('precision'), 'an ended run leaves the tree as it was')
local held = Prestige.held_count()
local free = Prestige.points()
r = Prestige.new_run(3)
check(Prestige.held_count() == held and Prestige.points() == free and Prestige.has('focus'), 'another level has the same tree and points')
r = Prestige.new_run(7)
Prestige.start_level()
Prestige.run_lost({level = 7})
check(Prestige.held_count() == held and Prestige.points() == free, 'a lost run leaves the tree')

-- a run saved and loaded (run.txt holds plain tables) is taken up as it was
do
  local saved = {level = 3, wave = 2, started = true, layout = PRESTIGE_SAVE_LAYOUT}
  local got = Prestige.resume(saved)
  check(got == saved and Prestige.run == saved and got.started == true and Prestige.has('focus_b1') and Prestige.held_count() == held, 'a saved run comes back with its level and start, on the save\'s tree')
  check(Prestige.start_level() == saved and saved.wave == 1 and saved.started and Prestige.points() == free, 'a started level is played again from wave 1')
  got = Prestige.resume({level = 3, started = 'yes'})
  check(got.started == false, 'only true counts as started')
  got = Prestige.resume({})
  check(got.wave == 1 and got.started == false and got.tree == nil and got.points == nil, 'an empty one is a fresh run')
  got = Prestige.resume(nil)
  check(Prestige.run == got and got.wave == 1 and not got.started, 'and so is none')
  -- a run saved when each run had its own tree and points: they are dropped,
  -- the save's tree is used, and the run goes back to the level list
  local old = {level = 5, wave = 1, points = 0, started = true, layout = PRESTIGE_SAVE_LAYOUT,
    tree = {archer = true, power = true, archer_a1 = true, focus_b0 = true}}
  check(Prestige.run_current(old), 'an old run is of the current level layout')
  got = Prestige.resume(old)
  check(got.tree == nil and got.points == nil and got.started == false and Prestige.held_count() == held and Prestige.points() == free, 'an old run loses its own tree and points, not started; the save\'s tree is untouched')
  plain(got, 'the old run')
end

-- the levels
check(#PRESTIGE_LEVEL_ROWS == 4, 'four rows')
for r = 1, 4 do check(#PRESTIGE_LEVEL_ROWS[r] == 5, 'of five') end
check(table.concat(PRESTIGE_LEVELS, ',') == '1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20', 'places 1 to 20 are levels 1 to 20')
for place, level in ipairs(PRESTIGE_LEVELS) do check(Prestige.level_number(level) == place and Prestige.level_index(level) == place, 'level ' .. level .. ' is shown as level ' .. place) end
check(Prestige.level_number(30) == 30 and Prestige.level_index(21) == nil, 'the debug arena keeps its own number; nothing past 20')
for place = 1, 20 do
  check(Prestige.is_boss(place) == (place == 10 or place == 20), 'place ' .. place .. (Prestige.is_boss(place) and ' is' or ' is not') .. ' a boss level')
end
check(Prestige.level_boss(10) == 'Stompy' and Prestige.level_boss(20) == 'Dragon' and Prestige.level_boss(6) == nil and Prestige.level_boss(11) == nil and Prestige.level_boss(16) == nil, 'Stompy on 10, the Dragon on 20')
check(Prestige.level_kind(3) == 'intro' and Prestige.level_kind(7) == 'mix' and Prestige.level_kind(10) == 'boss' and Prestige.level_kind(13) == 'intro' and Prestige.level_kind(18) == 'mix', 'introductions, combinations and bosses')
check(table.concat(Prestige.level_new(3), ',') == 'Swarmer pack' and table.concat(Prestige.level_new(2), ',') == 'Pulsar' and table.concat(Prestige.level_new(4), ',') == 'Laser' and table.concat(Prestige.level_new(1), ',') == 'Swarmer,Small archer,Tank' and table.concat(Prestige.level_new(15), ',') == 'Sprayer' and table.concat(Prestige.level_new(13), ',') == 'Arcspread' and #Prestige.level_new(9) == 0, 'what an introduction brings, by name')
check(PRESTIGE_LEVEL_WAVES == 3 and Prestige.level_waves(1) == 3 and Prestige.level_waves(2) == 3 and Prestige.level_waves(19) == 3 and Prestige.level_waves(10) == 1 and Prestige.level_waves(20) == 1, 'three waves a level, one on a boss level')
PRESTIGE_LEVEL_WAVES_BY_LEVEL[4] = 5
check(Prestige.level_waves(4) == 5 and Prestige.level_waves(5) == 3, 'unless a level is given its own number')
PRESTIGE_LEVEL_WAVES_BY_LEVEL[4] = nil
check(LEVEL_SPAWN_POOLS[1].spawn_director.setpoints.small_archer ~= nil and LEVEL_SPAWN_POOLS[1].spawn_director.setpoints.swarmer ~= nil and LEVEL_SPAWN_POOLS[1].spawn_director.setpoints.tank ~= nil
  and LEVEL_SPAWN_POOLS[2].spawn_director.setpoints.pulsar ~= nil and LEVEL_SPAWN_POOLS[3].spawn_director.crossing ~= nil and LEVEL_SPAWN_POOLS[4].spawn_director.setpoints.laser ~= nil,
  'level 1 has swarmers, small archers and a tank; level 2 the pulsar; level 3 packs; level 4 lasers')
check(table.concat(Prestige.level_roster(1), ',') == 'Swarmer,Tank,Small archer' and table.concat(Prestige.level_roster(2), ',') == 'Swarmer,Tank,Pulsar', 'level 1\'s roster is the swarmer, the tank and the small archer; level 2 has the pulsar')
if LEVEL_SPAWN_POOLS then
  local roster = table.concat(Prestige.level_roster(4), ',')
  check(roster == 'Swarmer,Tank,Laser', 'the roster is read from the spawn table: ' .. roster)
  check(#Prestige.level_roster(10) == 0 and #Prestige.level_roster(20) == 0, 'a boss level has none')
end
state = {}
check(Prestige.level_state(1) == 'open' and Prestige.level_state(2) == 'locked' and Prestige.level_state(7) == 'locked' and Prestige.default_level() == 1, 'a new save has place 1 open, the rest locked')
-- what opens what, by place: one chain
do
  for place, level in ipairs(PRESTIGE_LEVELS) do
    local req = Prestige.level_requires(level)
    check((req and Prestige.level_index(req)) == (place > 1 and place - 1 or nil), 'place ' .. place .. ' needs place ' .. tostring(place - 1))
    local opens = Prestige.levels_opened_by(level)
    if place < 20 then check(#opens == 1 and opens[1] == place + 1, 'place ' .. place .. ' opens place ' .. (place + 1))
    else check(#opens == 0, 'the Dragon opens nothing') end
  end
  check(table.concat(Prestige.levels_opened_by(10), ',') == '11', 'Stompy opens level 11')
end
check(Prestige.level_state(99) == 'locked', 'a level not in the list is never open')

-- a level played through: cores pay XP as they are picked up, every wave's
-- end saves it, the clear pays its bonus and (the first time) the
-- first-clear bonus; no save for a core
do
  local saves, run_saves = 0, 0
  system = {save_state = function() saves = saves + 1 end, save_run = function() run_saves = run_saves + 1 end}
  state = {}
  r = Prestige.new_run(1)
  Prestige.start_level()
  check(Prestige.xp() == 0 and Prestige.points() == 0, 'a fresh save plays level 1 with nothing')
  local gained = 0
  for i = 1, 20 do gained = gained + Prestige.core_collected(1) end
  check(Prestige.xp() == 20 and gained == 0 and saves == 0 and run_saves == 0, 'twenty cores on level 1 are 20 XP, in memory: no save for a core')
  for i = 1, 20 do gained = gained + Prestige.core_collected(1) end
  check(Prestige.xp() == 40 and gained == 1 and Prestige.points() == 1 and saves == 0, 'the fortieth fills the first bar: a point')
  local run = {level = 1}
  local waves = Prestige.level_waves(1)
  local a = Prestige.wave_cleared(run)
  check(a.wave == 1 and not a.level_done and r.wave == 2 and saves == 1, 'wave 1 is cleared and the XP saved')
  for i = 1, 28 + 36 - 20 do Prestige.core_collected(1) end
  check(Prestige.xp() == 84, 'a whole level\'s cores: 84 XP on level 1')
  a = Prestige.wave_cleared(run)
  check(saves == 2 and not Prestige.cleared(1), 'wave 2 saved too')
  a = Prestige.wave_cleared(run)
  check(a.level_done and Prestige.cleared(1) and saves == 3, 'the last wave clears the level, saved')
  check(math.abs(Prestige.xp() - (84 + PRESTIGE_XP_CLEAR + PRESTIGE_XP_FIRST_CLEAR)) < 1e-9, 'with the clear bonus and the first-clear bonus: 114')
  local t = Prestige.last_result.tally
  check(t and t.cores == 84 and t.clear == 10 and t.first == 20 and t.kill == 0 and t.points == 1, 'the result has its tally: 84 cores, 10 clear, 20 first clear, a point')
  check(Prestige.run == nil and Prestige.last_result.cleared and Prestige.last_result.level == 1, 'the run is over and the level list is told')
  check(state.prestige.last_level == 1 and Prestige.default_level() == 1, 'the last level played is selected again')
  -- the same level again: the clear bonus, not the first-clear one
  local before = Prestige.xp()
  r = Prestige.new_run(1)
  Prestige.start_level()
  for w = 1, 3 do Prestige.wave_cleared(run) end
  check(math.abs(Prestige.xp() - before - PRESTIGE_XP_CLEAR) < 1e-9 and Prestige.last_result.tally.first == 0, 'a second clear: the clear bonus only, the first-clear bonus is paid once')
  -- a later level pays more for the same
  r = Prestige.new_run(2)
  Prestige.start_level()
  before = Prestige.xp()
  Prestige.core_collected(3)
  check(math.abs(Prestige.xp() - before - 3 * 1.06) < 1e-9, 'a core of 3 on level 2 is 3 x 1.06 XP')
  -- a lost run keeps what it picked up, and is saved
  saves = 0
  Prestige.run_lost({level = 2})
  check(saves == 1 and Prestige.last_result.tally.cores > 0 and not Prestige.last_result.cleared, 'a lost run keeps its XP, saved once, and tells its tally')
  state.prestige.last_level = nil
  check(Prestige.default_level() == 2, 'or else the lowest open level not cleared')
  state.prestige.last_level = 99
  check(Prestige.default_level() == 2, 'a last level not in the grid is ignored')
  state.prestige.last_level = 8
  check(Prestige.default_level() == 2, 'and so is one that is locked')
  state.prestige.last_level = nil
  -- no run (a level started outside the level list): nothing
  Prestige.end_run()
  before = Prestige.xp()
  check(Prestige.core_collected(5) == 0 and Prestige.xp() == before, 'no run, no XP')
end

-- a boss level is one wave: clearing it clears the level, and the boss's
-- kill pays a level's worth of cores
do
  for level = 2, 8 do state.prestige.cleared[level] = true end
  check(Prestige.level_state(10) == 'locked' and Prestige.level_state(9) == 'open', 'Stompy waits for place 9')
  state.prestige.cleared[9] = true
  check(Prestige.level_state(10) == 'open' and Prestige.level_state(11) == 'locked', 'and opens after it; level 11 after Stompy')
  Prestige.new_run(10)
  Prestige.start_level()
  local before = Prestige.xp()
  local a = Prestige.wave_cleared({level = 10})
  check(a.level_done and a.waves == 1 and Prestige.cleared(10) and Prestige.level_state(11) == 'open', 'one wave and the boss level is cleared, opening level 11')
  local m = Prestige.xp_mult(10)
  check(math.abs(Prestige.xp() - before - (PRESTIGE_XP_BOSS + PRESTIGE_XP_CLEAR + PRESTIGE_XP_FIRST_CLEAR) * m) < 1e-6, 'Stompy pays 84 cores, the clear and the first clear, times 1.54')
  check(Prestige.last_result.tally.kill > 0 and Prestige.wave_quota(10, 1) == nil, 'the kill is in the tally; a boss level has no core quota')
  for level = 11, 18 do
    check(Prestige.level_state(level + 1) == 'locked', 'the chain opens a step at a time')
    state.prestige.cleared[level] = true
  end
  check(Prestige.level_state(19) == 'open' and Prestige.level_state(20) == 'locked', 'the Dragon waits for place 19')
  for level = 7, 18 do state.prestige.cleared[level] = nil end
  state.prestige.cleared[10] = nil
  -- a miniboss wave pays the miniboss's cores when it dies
  state.prestige.cleared[4] = true
  state.prestige.cleared[5] = nil
  r = Prestige.new_run(5)
  Prestige.start_level()
  Prestige.wave_cleared({level = 5})
  Prestige.wave_cleared({level = 5})
  before = Prestige.xp()
  a = Prestige.wave_cleared({level = 5})
  check(a.level_done and math.abs(Prestige.xp() - before - (70 + PRESTIGE_XP_CLEAR + PRESTIGE_XP_FIRST_CLEAR) * Prestige.xp_mult(5)) < 1e-6, 'the Great Mortar pays 70 cores, with the clear and the first clear: ' .. (Prestige.xp() - before) .. ' ' .. tostring(Prestige.miniboss_cores(5)) .. ' ' .. tostring(a.wave))
end

-- dying ends the run
do
  r = Prestige.new_run(7)
  Prestige.wave_cleared({level = 7})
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
  Prestige.start_level()
  local before = Prestige.xp()
  check(Prestige.core_collected(5) == 0, 'no XP for a core in the debug arena')
  local a = Prestige.wave_cleared({level = 30})
  check(a.debug and a.level_done and Prestige.run == nil and not Prestige.cleared(30) and Prestige.last_result == nil and Prestige.xp() == before, 'the debug arena clears nothing and pays nothing')
  Prestige.new_run(30)
  Prestige.run_lost({level = 30})
  check(Prestige.last_result == nil, 'and leaves no result')
  Prestige.set_position(30, 1, true)
  check(SCALED_ENEMY_HP(30, 100) == Prestige.authored_hp_fn(30, 100), 'and is unscaled')
end

-- the save's XP and tree: a save/load round trip, a respec, a reset
do
  state = {}
  Prestige.progress().xp = xp_for(5)
  check(Prestige.buy('focus_b0') and Prestige.buy('focus') and Prestige.buy('spread_b0') and Prestige.points() == 2, 'five points, three spent')
  -- written as system.save_state does it, read back
  local function copy(t) if type(t) ~= 'table' then return t end local o = {} for k, v in pairs(t) do o[k] = copy(v) end return o end
  plain(state.prestige, 'the save')
  state = copy(state)
  check(Prestige.points() == 2 and Prestige.has('focus') and Prestige.xp() == xp_for(5), 'the XP and the tree come back as they were')
  check(Prestige.refund('focus') and Prestige.refund('focus_b0') and Prestige.refund('spread_b0') and Prestige.points() == 5 and Prestige.held_count() == 1, 'a respec: everything handed back, free')
  -- a saved tree with nodes the tree no longer has, or cut off: tidied
  state = {prestige = {cleared = {}, layout = PRESTIGE_SAVE_LAYOUT, xp = xp_for(3), tree = {archer = true, power = true, precision = true, focus_b0 = true}}}
  check(Prestige.has('focus_b0') and not Prestige.has('power') and not Prestige.has('precision') and Prestige.points() == 2, 'unknown and cut-off nodes are dropped, their points free')
  Prestige.reset()
  check(Prestige.xp() == 0 and Prestige.held_count() == 1 and Prestige.points() == 0, 'a reset clears the XP and the tree with the rest')
  -- a save from before XP: its cleared levels stay, and it gets what clean
  -- clears of them would have paid
  state = {prestige = {cleared = {[1] = true, [2] = true, [3] = true}, layout = PRESTIGE_SAVE_LAYOUT, last_level = 3}}
  local want = Prestige.clean_clear_xp(1) + Prestige.clean_clear_xp(2) + Prestige.clean_clear_xp(3)
  check(Prestige.cleared(3) and math.abs(Prestige.xp() - want) < 1e-9 and Prestige.points() == Prestige.bars(want) and Prestige.held_count() == 1 and state.prestige.last_level == 3, 'an old save keeps its clears and gets ' .. want .. ' XP (' .. Prestige.points() .. ' points)')
  state = {}
end

-- resetting the save
Prestige.new_run(3)
Prestige.reset()
check(Prestige.run == nil and Prestige.last_result == nil and not Prestige.cleared(1) and Prestige.level_state(2) == 'locked', 'a reset clears every level and any run')
check(type(state.prestige) == 'table' and next(state.prestige.cleared) == nil, 'leaving an empty record')
state = {prestige = {cores = 40, tree = {archer = true}, zones = {1}}}
check(Prestige.level_state(2) == 'locked' and type(Prestige.progress().cleared) == 'table' and state.prestige.cores == nil, 'a save from before the level list starts over')
-- a save from the ten-level layout: its levels 1-3 are the same levels, so
-- they stay cleared; the rest (old 4 and the old bosses on 6 and 11, and
-- the second track) meant other levels and are dropped
state = {prestige = {cleared = {[1] = true, [2] = true, [3] = true, [4] = true, [6] = true, [7] = true, [11] = true}, last_level = 7}}
check(Prestige.cleared(1) and Prestige.cleared(2) and Prestige.cleared(3) and not Prestige.cleared(4) and not Prestige.cleared(6) and not Prestige.cleared(11), 'an old save keeps levels 1-3 cleared, nothing else')
check(Prestige.level_state(4) == 'open' and Prestige.level_state(5) == 'locked' and state.prestige.last_level == nil and state.prestige.layout == PRESTIGE_SAVE_LAYOUT, 'level 4 is open next; its last level is dropped; it is the new layout now')
check(Prestige.default_level() == 4, 'and the list selects level 4')
state = {prestige = {cleared = {[2] = true, [3] = true, [7] = true}, last_level = 2}}
check(not Prestige.cleared(2) and not Prestige.cleared(3) and Prestige.level_state(2) == 'locked' and state.prestige.last_level == 2, 'only an unbroken start of the chain is kept')
state = {prestige = {cleared = {[1] = true, [5] = true, [9] = true}, layout = PRESTIGE_SAVE_LAYOUT}}
check(Prestige.cleared(5) and Prestige.cleared(9), 'a save in the new layout is read as it is')
check(Prestige.run_current(Prestige.new_run(3)) and not Prestige.run_current({level = 3, tree = {}}) and not Prestige.run_current(nil), 'a run saved in the old layout is not continued')
Prestige.end_run()
state = {}

-- difficulty: hp by wave, damage as authored
Prestige.set_position(1, 1)
check(math.abs(SCALED_ENEMY_HP(1, 100) - 100 * PRESTIGE_WAVE_HP) < 1e-9 and PRESTIGE_WAVE_HP == 1, 'a first wave: hp as the authored curve')
check(PRESTIGE_ENEMY_DAMAGE == 1.3 and math.abs(SCALED_ENEMY_DAMAGE(1, 10) - 1.3 * authored_dmg(1, 10)) < 1e-9, 'damage 1.3 times the authored')
check(PRESTIGE_WAVE_HP_GROWTH == 1 and Prestige.hp_mult(1, 5) == Prestige.hp_mult(1, 1), 'enemies have the same hp on every wave')
for wave = 2, 5 do
  check(math.abs(Prestige.hp_mult(1, wave) / Prestige.hp_mult(1, wave - 1) - PRESTIGE_WAVE_HP_GROWTH) < 1e-9, 'wave ' .. wave .. ' has PRESTIGE_WAVE_HP_GROWTH times the hp of the one before')
end
check(Prestige.hp_mult(1, 9) == Prestige.hp_mult(1, 5), 'and no wave past the last')
Prestige.set_position(4, 3)
check(math.abs(SCALED_ENEMY_HP(4, 100) - Prestige.authored_hp_fn(4, 100) * PRESTIGE_WAVE_HP * PRESTIGE_WAVE_HP_GROWTH^2) < 1e-6, 'the authored curve is kept under it')
check(Prestige.hp_mult(7, 1) == Prestige.hp_mult(1, 1) and Prestige.hp_mult(9, 5) == Prestige.hp_mult(2, 5), 'nothing more from level to level')
check(Prestige.hp_mult(10, 1) == 1.5 and Prestige.hp_mult(20, 3) == 1.5 and PRESTIGE_BOSS_LEVEL_HP == 1.5, 'a boss level: 1.5')
check(Prestige.enemy_hp_mult(10, 1) == 1 and Prestige.enemy_hp_mult(20, 1) == 1 and PRESTIGE_BOSS_SUMMON_HP == 1 and Prestige.enemy_hp_mult(3, 2) == Prestige.hp_mult(3, 2), 'but what a boss summons has its authored hp: the 1.5 is the boss\'s alone')
check(enemy_type_to_stats == nil or enemy_type_to_stats.hunter_swarmer == nil or enemy_type_to_stats.hunter_swarmer.hp == 1, 'and a hunter swarmer has a swarmer\'s hp')
check(Prestige.hp_mult(6, 1) == 1 and Prestige.hp_mult(16, 1) == 1, 'levels 6 and 16 are ordinary now')
check(math.abs(PRESTIGE_FIXED_DAMAGE - 0.8) < 1e-9, 'fixed damage follows the first wave\'s hp: 4 at 5, 0.8 at 1')

-- the waves' quotas: 20 cores, 8 more each wave
check(PRESTIGE_WAVE_QUOTA == 20 and PRESTIGE_WAVE_QUOTA_STEP == 8, 'quota 20, +8 a wave')
for wave = 1, 3 do check(Prestige.wave_quota(2, wave) == 20 + 8*(wave - 1), 'wave ' .. wave .. ' asks for ' .. (20 + 8*(wave - 1))) end
check(Prestige.wave_quota(2, 9) == Prestige.wave_quota(2, 3), 'no wave past the last')
check(Prestige.wave_quota(10, 1) == nil and Prestige.wave_quota(20, 1) == nil and Prestige.wave_quota(30, 1) == nil and Prestige.wave_quota(16, 1) == 20, 'no quota on a boss level or in the debug arena')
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
  check(Prestige.pickup_pitch(0, 20) == 0.7 and Prestige.pickup_pitch(20, 20) == 2.4 and Prestige.pickup_pitch(40, 20) == 2.4, 'the pickup pitch rises with the quota')
  check(math.abs(Prestige.pickup_pitch(10, 20) - 1.55) < 1e-9 and Prestige.pickup_pitch(5, nil) == 0.7, 'halfway between, and low with no quota')
  do
    local v0, b0 = Prestige.pickup_volumes(0, 20)
    local v1, b1 = Prestige.pickup_volumes(10, 20)
    local v2, b2 = Prestige.pickup_volumes(20, 20)
    check(v0 == 0.14 and b0 == 0 and v1 > v0 and v2 > v1 and math.abs(v2 - 0.26) < 1e-9, 'it gets louder towards the quota')
    check(math.abs(b1 - 0.04) < 1e-9 and math.abs(b2 - 0.16) < 1e-9, 'and the bright copy comes in over the second half: ' .. b1 .. ', ' .. b2)
  end
end

-- each wave a little bigger than the one before: PRESTIGE_WAVE_GROWTH
do
  check(PRESTIGE_WAVE_GROWTH == 1.15 and PRESTIGE_WAVE_HP_GROWTH == 1, 'waves grow by 1.15 in numbers, not in hp')
  check(Prestige.wave_scale(1, 1) == 1 and math.abs(Prestige.wave_scale(1, 2) - 1.15) < 1e-9 and math.abs(Prestige.wave_scale(1, 3) - 1.15^2) < 1e-9, 'wave scale 1, 1.15, 1.3225')
  check(Prestige.wave_scale(1, 99) == Prestige.wave_scale(1, Prestige.level_waves(1)) and Prestige.wave_scale(1, 0) == 1 and Prestige.wave_scale(1, nil) == 1, 'clamped to the level\'s waves')
  check(Prestige.wave_scale(10, 1) == 1 and Prestige.wave_scale(20, 3) == 1 and Prestige.wave_scale(30, 3) == 1, '1 on a boss level and in the debug arena')
  local function caps(level)
    local sp = LEVEL_SPAWN_POOLS[level].spawn_director.setpoints
    local out = {}
    for wave = 1, Prestige.level_waves(level) do
      local s = Prestige.wave_scale(level, wave)
      out[wave] = {swarm = Prestige.swarm_cap(sp.swarmer, s), tank = Prestige.wave_slot_cap(level, wave, sp.tank or 0), small = Prestige.wave_slot_cap(level, wave, sp.small_archer or 0)}
    end
    return out
  end
  local c1 = caps(1)
  check(c1[1].swarm == 4 and c1[2].swarm == 5 and c1[3].swarm == 5, 'level 1: 4, 5 and 5 swarmers alive')
  check(c1[1].small == 1 and c1[2].small == 1 and c1[3].small == 2, 'level 1: small archers 1, 1 and 2')
  check(c1[1].tank == 1 and c1[2].tank == 1 and c1[3].tank == 2, 'level 1: tanks 1, 1 and 2')
  local c2 = caps(2)
  check(c2[1].swarm == 5 and c2[2].swarm == 6 and c2[3].swarm == 7, 'level 2: 5, 6 and 7 swarmers alive')
  check(c2[1].tank == 1 and c2[3].tank == 2 and Prestige.wave_slot_cap(2, 1, LEVEL_SPAWN_POOLS[2].spawn_director.setpoints.pulsar) == 1 and Prestige.wave_slot_cap(2, 3, LEVEL_SPAWN_POOLS[2].spawn_director.setpoints.pulsar) == 2, 'and pulsars and tanks 1, 1 and 2')
  local c3 = caps(3)
  check(LEVEL_SPAWN_POOLS[3].spawn_director.setpoints.swarmer == nil and LEVEL_SPAWN_POOLS[3].spawn_director.crossing, 'level 3: swarmer packs, no loose swarm')
  check(c3[1].small == 1 and c3[2].small == 1 and c3[3].small == 2 and c3[1].tank == 1 and c3[3].tank == 2, 'level 3: small archers 1, 1 and 2, tanks 1, 1 and 2')
  local c4 = caps(4)
  check(c4[1].swarm == 4 and c4[3].swarm == 5 and c4[1].tank == 1 and c4[2].tank == 1 and c4[3].tank == 2 and c4[1].small == 0, 'level 4: 4 to 5 swarmers, tanks 1, 1 and 2')
  local l3 = LEVEL_SPAWN_POOLS[4].spawn_director.setpoints.laser
  check(Prestige.slot_cap(l3, 1) == 1 and Prestige.slot_cap(l3, 1.15) == 1 and Prestige.slot_cap(l3, 1.15^2) == 2, 'and lasers 1, 1 and 2')
  local c11 = caps(11)
  check(c11[1].swarm == 5 and c11[2].swarm == 6 and c11[3].swarm == 7 and c11[1].small == 0, 'level 11 (x1.3 alive): 5, 6 and 7 swarmers alive (4, 5, 5 before)')
  -- later levels have more alive: x1 to level 5, then 0.05 a level
  check(PRESTIGE_LEVEL_ALIVE.from == 5 and PRESTIGE_LEVEL_ALIVE.step == 0.05, 'x1 to level 5, +5% a level after')
  for place = 1, 5 do check(Prestige.level_alive(place) == 1, 'level ' .. place .. ' as tuned') end
  check(math.abs(Prestige.level_alive(9) - 1.2) < 1e-9 and math.abs(Prestige.level_alive(15) - 1.5) < 1e-9 and math.abs(Prestige.level_alive(19) - 1.7) < 1e-9 and Prestige.level_alive(99) == 1, 'x1.2 on 9, x1.5 on 15, x1.7 on 19; x1 off the grid')
  check(math.abs(Prestige.wave_scale(9, 3) - 1.2 * 1.15^2) < 1e-9 and Prestige.wave_scale(10, 1) == 1 and Prestige.wave_scale(20, 1) == 1, 'it is part of the wave scale, not on boss levels')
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
      n = n + ((slot == 'swarmer') and Prestige.swarm_cap(sp, s) or Prestige.wave_slot_cap(level, wave, sp))
    end
    -- (CROSSING_DEFAULTS in spawnmanager.lua: two packs of up to 12)
    if d.crossing then n = n + Prestige.slot_cap((d.crossing.packs or 2) * (d.crossing.size or {8, 12})[2], s) end
    return n
  end
  for _, level in ipairs(PRESTIGE_LEVELS) do
    if not Prestige.is_boss(level) then
      check(alive_at(level, 3) > alive_at(level, 1), 'level ' .. level .. ' sends more on its last wave than its first')
    end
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
  local dmg, crit, heft = totals('damage', 'dmg'), totals('crit', 'crit_chance'), totals('heft', 'flat_dmg')
  check(near(dmg[1], 0.2) and near(dmg[2], 0.4) and near(dmg[3], 0.6), 'Power (off the tree): 1.2, 1.4 and 1.6 times the damage')
  -- the fillers: small next to a notable, and one damage bead stays under
  -- the level-1 swarmer's breakpoint (three arrows) while two cross it
  check(PRESTIGE_FILLER.damage == 0.05 and PRESTIGE_FILLER.move == 0.05, 'beads are +5% damage or +5% move speed')
  check(PRESTIGE_FILLER.damage * 4 <= PRESTIGE_SET_PIECES.crit.amounts[1] + 1e-9 and PRESTIGE_FILLER.damage * 4 <= PRESTIGE_FOCUS.per_stack * PRESTIGE_FOCUS.stacks + 1e-9, 'a bead is a quarter of a notable or less')
  check(2 * 16.5 * (1 + PRESTIGE_FILLER.damage) < 35 and 2 * 16.5 * (1 + 2 * PRESTIGE_FILLER.damage) >= 35, 'one damage bead leaves a swarmer at three arrows, two make it two')
  check(Prestige.NODE.focus_b1.name == '+5% damage' and Prestige.NODE.frenzy_b1.name == '+5% move speed' and Prestige.NODE.out_se_s.name == '+5% move speed', 'and say so')
  check(near(crit[1], 0.2) and near(crit[2], 0.5) and near(crit[3], 1), 'Precision: one node is a 20% crit chance')
  check(near(heft[1], 8) and near(heft[3], 40), 'Heft (off the tree) as before')
  check(ITEM_SETS.damage.descriptions[1] == '+20% damage' and ITEM_SETS.damage.descriptions[3] == '+20% damage', 'and the tooltips say the new numbers')
  check(ITEM_SETS.aspd.bonuses[1].stats.aspd == 1 and ITEM_SETS.aspd.descriptions[1] == '+5% attack speed', 'Swift is left as the game has it: no node uses it')
  check(ITEM_SETS.heft.descriptions[1] == '+8 damage on every hit', 'for every retuned set')
  check(ITEM_SETS.fire.descriptions[1] == 'Hits set enemies alight: +60 burn damage over 5 seconds', 'fire says what it does')
  check(near(ITEM_SETS['repeat'].bonuses[1].stats.repeat_attack_chance * ITEM_STATS.repeat_attack_chance.increment, 0.2), 'Repeat: a fifth of all attacks')
  check(ITEM_SETS['repeat'].descriptions[1] == '20% chance to repeat every attack', 'and says so')
  check(RESONANCE_DAMAGE_PER_ELEMENT == 0.5 and ITEM_SETS.resonance.descriptions[1]:find('+50%%'), 'rare nodes read their retuned constants')
  check(BLOODLUST_ASPD_BOOST_PER_STACK == 0.05 and MAX_STACKS_BLOODLUST == 5, 'Bloodlust: +5% a kill, five stacks (1.25 at most)')
  check(Prestige.NODE.bloodlust.text:find('+5% attack speed', 1, true) and Prestige.NODE.bloodlust.text:find('(+25%)', 1, true), 'and says so')
  check(Prestige.NODE.storm.text:find('8 damage', 1, true) and Prestige.NODE.storm.text:find('up to 4 enemies', 1, true), 'Storm says its chain: ' .. Prestige.NODE.storm.text)
  -- the numbers the procs hold themselves are the ones the tooltips say
  local function source(path)
    local f = assert(io.open(path, 'rb')); local text = f:read('*a'):gsub('\r\n', '\n'); f:close(); return text
  end
  local function between(text, first, last)
    local a = assert(text:find(first, 1, true), first)
    return text:sub(a, assert(text:find(last, a + 1, true), last) - 1)
  end
  local procs, objects = source('procs/procs.lua'), source('objects.lua')
  local P = PRESTIGE_PROC_NUMBERS
  local function says(text, s, what) check(text:find(s, 1, true) ~= nil, what .. ': the game has "' .. s .. '"') end
  local splash = between(procs, 'Proc_Splash = Proc:extend()', 'Proc_SplashSizeBoost = Proc:extend()')
  says(splash, 'args.radius or ' .. P.splash_radius, 'Splash radius')
  says(splash, 'args.damageMulti or ' .. P.splash_damage, 'Splash damage')
  says(between(procs, 'Proc_SplashSizeBoost = Proc:extend()', 'Proc_SplashSizeBoost2'), 'self.radiusMulti = ' .. P.splash_wide, 'Wide splash')
  says(between(procs, 'Proc_Multishot = Proc:extend()', 'function Proc_Multishot:get_damage_multi'), 'self.damageMulti = ' .. P.multishot_damage, 'Multi-Shot')
  says(between(procs, 'Proc_MultishotFullDamage = Proc:extend()', 'Proc_Overkill'), 'self.damageMulti = ' .. P.volley_damage, 'Volley')
  says(between(procs, 'function Proc_Shock:get_chance', 'function Proc_Shock:get_max_targets'), 'return ' .. P.storm_chance, 'Storm chance')
  says(source('helper/spells/v2/chain_spell.lua'), 'max_chains = SHOCK_MAX_CHAINS', 'Storm chains SHOCK_MAX_CHAINS')
  local curse = between(procs, 'Proc_Curse = Proc:extend()', 'Proc_CurseHeal = Proc:extend()')
  says(curse, 'self.seek_radius = ' .. P.curse_seek, 'Curse reach')
  says(curse, 'self.baseTickInterval = ' .. P.curse_every, 'Curse interval')
  says(curse, 'self.data.radius or ' .. P.curse_radius, 'Curse radius')
  says(between(objects, 'function Unit:curse(from)', 'function Unit:start_backswing'), 'duration = ' .. P.curse_seconds .. ', damage_taken = 0, stats = {percent_def = -' .. P.curse_armour .. '}', 'Curse duration and armour')
  local nova = between(procs, 'Proc_Frostnova = Proc:extend()', 'function Proc_Frostnova:get_living_troops')
  says(nova, 'self.data.radius or ' .. P.nova_trigger, 'Frost Nova trigger')
  says(nova, 'self.data.radius_boost or ' .. (P.nova_radius - P.nova_trigger), 'Frost Nova radius')
  says(nova, 'self.baseCooldown = ' .. P.nova_every, 'Frost Nova cooldown')
  says(nova, 'self.data.procDelay or ' .. P.nova_delay, 'Frost Nova delay')
  says(between(procs, 'Proc_Bloodlust = Proc:extend()', 'function Proc_Bloodlust:onKill'), 'self.data.buffDuration or ' .. P.bloodlust_seconds, 'Bloodlust duration')

  -- Focus: marks add up, stop at the cap, and fall off; nothing without it
  do
    local F = PRESTIGE_FOCUS
    local troop = Prestige.troop_rules({character = 'archer'})
    check(troop.focus_max_stacks == 0 and not troop.giant_slayer and not troop.curse_damage and not troop.party_hit_rules, 'with no run, a troop has no hit rules (and apply_hit never asks)')
    local run = Prestige.new_run(1)
    set_points(100)
    troop = Prestige.troop_rules({character = 'archer'})
    check(not troop.party_hit_rules, 'nor with only the Archer held')
    check(Prestige.buy('focus_b0') and Prestige.buy('focus'), 'Focus bought')
    troop = Prestige.troop_rules({character = 'archer'})
    check(troop.party_hit_rules and troop.focus_max_stacks == F.stacks, 'a troop with Focus has its marks: ' .. troop.focus_max_stacks)
    local enemy = {max_hp = 1000, buffs = {}}
    local got = {}
    for i = 1, 7 do got[i] = Prestige.party_hit(enemy, 100, troop, true, i * 0.5) end
    check(near(got[1], 100) and near(got[2], 105) and near(got[3], 110) and near(got[4], 115) and near(got[5], 120), 'each arrow hits 5% harder than the last: ' .. table.concat(got, ', '))
    check(near(got[6], 120) and near(got[7], 120) and enemy.focus_stacks == 4, 'and stops at four marks: +20%')
    check(near(Prestige.party_hit(enemy, 50, troop, false, 4), 60) and enemy.focus_stacks == 4, 'a splash or a chain feels the marks and adds none')
    check(Prestige.focus_marks(enemy, 3.5 + F.seconds - 0.01) == 4 and Prestige.focus_marks(enemy, 3.5 + F.seconds + 0.01) == 0, 'they fall off ' .. F.seconds .. ' s after the last arrow')
    check(near(Prestige.party_hit(enemy, 100, troop, true, 3.5 + F.seconds + 0.01), 100) and enemy.focus_stacks == 1, 'and the next arrow starts over')
    check(Prestige.buy('focus_deep'), 'Deep focus bought')
    troop = Prestige.troop_rules({character = 'archer'})
    check(troop.focus_max_stacks == F.stacks + F.deep_stacks, 'eight marks with Deep focus')
    enemy = {max_hp = 1000, buffs = {}}
    local last
    for i = 1, 12 do last = Prestige.party_hit(enemy, 100, troop, true, i * 0.2) end
    check(near(last, 140) and enemy.focus_stacks == 8, 'a boss under steady fire takes 1.4 times: ' .. last)
    -- the arithmetic the numbers were picked by
    local function arrows(hp, per_arrow, cap)
      local e, t, n = {max_hp = hp, buffs = {}}, {focus_max_stacks = cap}, 0
      local left = hp
      while left > 1e-9 do n = n + 1; left = left - Prestige.party_hit(e, per_arrow, t, true, n * 0.2) end
      return n
    end
    check(arrows(35, 16.5, 0) == 3 and arrows(35, 16.5, 4) == 3, 'a swarmer still takes three arrows: Focus is not for the swarm')
    check(arrows(56, 13.2, 0) == 5 and arrows(56, 13.2, 4) == 4, 'a tank takes four arrows, not five')
    check(arrows(196, 13.2, 0) == 15 and arrows(196, 13.2, 4) == 13 and arrows(196, 13.2, 8) == 12, 'a laser 13 (12 with Deep focus), not 15')
    -- an enemy nobody marks keeps no fields
    local other = {max_hp = 10, buffs = {}}
    check(Prestige.party_hit(other, 10, {}, true, 1) == 10 and other.focus_stacks == nil, 'a troop without Focus leaves no marks')

    -- Giant slayer: +25% against enemies of five swarmers' hp or more
    Prestige.set_position(1, 1)
    check(near(Prestige.giant_hp, 5 * 35), 'on level 1 a big enemy has 175 hp or more: ' .. Prestige.giant_hp)
    local giant = {giant_slayer = true}
    check(near(Prestige.party_hit({max_hp = 196, buffs = {}}, 100, giant, true, 1), 125) and near(Prestige.party_hit({max_hp = 56, buffs = {}}, 100, giant, true, 1), 100), 'a laser takes +25%, a tank nothing')
    Prestige.set_position(10, 1)
    check(Prestige.giant_hp > 5 * 35, 'the line rises with the level\'s hp: ' .. Prestige.giant_hp)
    Prestige.set_position(1, 1)
    -- Curse: cursed enemies take +20% from the party
    local curser = {curse_damage = true}
    check(near(Prestige.party_hit({max_hp = 35, buffs = {curse = {}}}, 16.5, curser, true, 1), 19.8) and near(Prestige.party_hit({max_hp = 35, buffs = {}}, 16.5, curser, true, 1), 16.5), 'a cursed swarmer takes 19.8 an arrow: two arrows, not three')
    check(Prestige.buy('control_b0') and Prestige.buy('frost') and Prestige.buy('control_b1') and Prestige.buy('control_b2') and Prestige.buy('frost_nova') and Prestige.buy('out_s_sw') and Prestige.buy('curse') and Prestige.troop_rules({character = 'archer'}).curse_damage, 'Curse held, troops know it')
    -- they multiply
    local all = {focus_max_stacks = 4, giant_slayer = true, curse_damage = true}
    local boss = {max_hp = 5000, buffs = {curse = {}}, focus_stacks = 4, focus_until = 10}
    check(near(Prestige.party_hit(boss, 100, all, true, 1), 100 * 1.2 * 1.25 * 1.2), 'Focus, Giant slayer and Curse multiply')
    Prestige.end_run()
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

-- every level open: the switch opens them all without clearing any
do
  state = {}
  PRESTIGE_ALL_LEVELS_OPEN = true
  for _, level in ipairs(PRESTIGE_LEVELS) do
    check(Prestige.level_open(level) and Prestige.level_state(level) == 'open' and not Prestige.cleared(level), 'level ' .. level .. ' is open and not cleared with every level open')
  end
  check(not Prestige.level_open(999), 'a level that is not in the grid stays shut')
  PRESTIGE_ALL_LEVELS_OPEN = false
  check(Prestige.level_open(PRESTIGE_LEVELS[1]) and not Prestige.level_open(PRESTIGE_LEVELS[2]), 'and with it off the chain is back')
  check(ALL_LEVELS_OPEN_SHIPPED == true, 'the game ships with every level open for now')
end

print('prestige_tree: ' .. passed .. ' checks passed')
