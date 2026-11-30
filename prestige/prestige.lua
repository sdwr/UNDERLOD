-- Prestige: the level list, the tree, and the waves of a level.
-- The game is a list of levels, each opened by clearing the one before. A
-- run is one level. It starts on the level list's tree panel
-- (level_list_screen.lua) with a fresh tree (the free Archer and nothing
-- else) and the level's points, every node a point; what is bought is what
-- the level is played with. Then the level:
-- PRESTIGE_LEVEL_WAVES waves in one arena, one after another with no stop
-- (a boss level is one wave, the boss fight). Killed enemies drop cores; a
-- wave ends when the party has picked up its quota of them, with a blast
-- that wipes the field and brings the party back to full. Each wave has a
-- few more enemies alive at once than the one before. Dying ends the run;
-- clearing the last wave clears the level and opens the next. Only which
-- levels are cleared is kept between runs.

Prestige = {}

-- ---------------------------------------------------------------- tuning
-- The level grid: two tracks of five, each a row of authored levels. The
-- player knows a level by its place, 1 to 10, row by row (Prestige.level_number);
-- each track ends with a boss (authored 6, Stompy, and 11, the Dragon:
-- Is_Boss_Level). Authored level 5 is not played.
PRESTIGE_LEVEL_ROWS = {{1, 2, 3, 4, 6}, {7, 8, 9, 10, 11}}
-- every authored level played, by place
PRESTIGE_LEVELS = {}
for _, row in ipairs(PRESTIGE_LEVEL_ROWS) do
  for _, level in ipairs(row) do table.insert(PRESTIGE_LEVELS, level) end
end
-- Which place must be cleared to open a place: place 1 is open from the
-- start, and clearing it opens both tracks.
PRESTIGE_LEVEL_UNLOCK = {[2] = 1, [3] = 2, [4] = 3, [5] = 4, [6] = 1, [7] = 6, [8] = 7, [9] = 8, [10] = 9}
-- Waves in a level. A boss level is one wave.
PRESTIGE_LEVEL_WAVES = 3
-- levels with a number of waves of their own, e.g. {[4] = 5}
PRESTIGE_LEVEL_WAVES_BY_LEVEL = {}
-- Points a run starts with, all spent on the tree before the level: base in
-- the grid's first column, per_level more for each column further right
-- (both tracks alike).
PRESTIGE_LEVEL_POINTS = {base = 2, per_level = 1}
-- What every node costs, in points. The Archer is free.
PRESTIGE_NODE_PRICE = 1
-- Enemy hp, times what the authored curve (SCALED_ENEMY_HP) gives: this on a
-- level's first wave, and this many times more at each wave after. A boss
-- level's one wave has its own number. 1: a level-1 swarmer has the
-- Zergling's hp (SC2 in combat_stats.lua).
PRESTIGE_WAVE_HP = 1
PRESTIGE_WAVE_HP_GROWTH = 1
PRESTIGE_BOSS_LEVEL_HP = 1.5
-- Enemy damage, times the authored curve.
PRESTIGE_ENEMY_DAMAGE = 1
-- Cores the party must pick up to end a wave: this many on the first wave,
-- this many more on each wave after.
PRESTIGE_WAVE_QUOTA = 20
PRESTIGE_WAVE_QUOTA_STEP = 8
-- Core particles dropped by a killed enemy, by its class. One enemy never
-- makes more than PRESTIGE_MAX_DROP_OBJECTS particles (the rest of its drop
-- is folded into those).
PRESTIGE_CORE_DROPS = {regular_enemy = 1, special_enemy = 5, miniboss = 10, boss = 40}
-- A big enemy drops this many cores for each swarmer's worth of hp it has
-- (never fewer than its class above).
PRESTIGE_BIG_ENEMY_CORES = 1.25
PRESTIGE_MAX_DROP_OBJECTS = 8
-- A living troop this close (game pixels) pulls a particle in; it is
-- collected once it is this close to the troop.
PRESTIGE_PICKUP_RADIUS = 26
PRESTIGE_PICKUP_COLLECT_DISTANCE = 4
-- The pickup sound's pitch: from the first with none of the wave's quota
-- collected to the second as the quota is met.
PRESTIGE_PICKUP_PITCH = {from = 0.9, to = 1.8}
-- Each wave of a level has this many times the enemies alive at once of the
-- wave before (Prestige.wave_scale). The number alive stays the same while
-- a wave is fought.
PRESTIGE_WAVE_GROWTH = 1.15
-- Swarmers alive at once: the level's authored swarm (its spawn_director
-- setpoint) times base times the wave's scale, never fewer than
-- PRESTIGE_SWARM_MIN.
-- New ones come in clumps (SWARMER_GROUP_MIX) whenever there is room, this
-- many seconds apart at the fastest.
-- 0.33: 5 Zerglings on level 1's first wave (setpoint 15) against three
-- Marines, then 6, then 7.
PRESTIGE_SWARM_ALIVE = {base = 0.33}
PRESTIGE_SWARM_MIN = 3
PRESTIGE_SWARM_SPAWN_GAP = 0.5
-- The director's other slots (tanks, small archers, specials) may have
-- floor(setpoint * the wave's scale) alive.
-- No more than this many enemies alive at once.
PRESTIGE_MAX_ALIVE = 70
-- Special enemies (tanks, the small archer, the pulsar and the rest) have
-- this share of the hp they would otherwise have.
PRESTIGE_SPECIAL_HP = 0.5
-- The tree's first node, in its middle: every troop's damage times this.
-- Nothing else in the tree can be bought until it is held, and it is never
-- handed back.
PRESTIGE_GATE_DAMAGE = 1.2
-- The end-of-wave blast: its ring takes this long to cross the screen, and
-- the next wave's enemies come this long after it.
PRESTIGE_BLAST_SECONDS = 0.6
PRESTIGE_WAVE_START_DELAY = 1.5
-- How long a cleared level stays on screen before the level list opens.
PRESTIGE_WAVE_END_DELAY = 1.5
PRESTIGE_MAX_PARTY = 3

-- What the tree's nodes give. The shop's numbers were small steps spread
-- over six item slots a unit; here a node is one purchase. The steps are
-- kept small: a node is about a fifth more of something, and a level's few
-- points add up to a build. These replace the set bonuses in items/items_v2.lua when the
-- game loads (Prestige.install_tuning). An amount is what that piece adds
-- on its own; pieces add up.
PRESTIGE_SET_PIECES = {
  -- 1.2, 1.4 and 1.6 times the damage with one, two and three
  damage = {stat = 'dmg', amounts = {0.2, 0.2, 0.2}, percent = true, text = '+%d%% damage'},
  -- 1.15, 1.3 and 1.45 times the attacks
  aspd = {stat = 'aspd', amounts = {0.15, 0.15, 0.15}, percent = true, text = '+%d%% attack speed'},
  -- a crit is double damage: 1.2, 1.5 and 2 times the damage
  crit = {stat = 'crit_chance', amounts = {0.2, 0.3, 0.5}, percent = true, text = '+%d%% chance of a critical hit: double damage'},
  -- added to a troop's damage before its unit's own multiplier
  heft = {stat = 'flat_dmg', amounts = {8, 12, 20}, text = '+%d damage on every hit'},
  -- A fire hit only lights a burn: its damage dealt over BURN_DURATION, never
  -- stacking, the strongest winning. So these are per enemy alight, and
  -- Radiance (the Sword's own rare) keeps every burn in its aura going.
  fire = {stat = 'fire_damage', amounts = {60, 90, 150}, text = 'Hits set enemies alight: +%d burn damage over 5 seconds'},
  ['repeat'] = {stat = 'repeat_attack_chance', amounts = {0.2}, percent = true, text = '%d%% chance to repeat every attack'},
}
-- Rare nodes whose effect is a fixed amount of damage (the Radiance aura,
-- meteors, lightning balls, and the constants named below: orbs, turrets,
-- Storm's chain lightning) were authored against enemies with a fifth of
-- the hp they had at an hp multiplier of 5, where this was 4. It follows
-- the first wave's multiplier: 4 * 1 / 5.
PRESTIGE_FIXED_DAMAGE = 4 * PRESTIGE_WAVE_HP / 5
PRESTIGE_FIXED_DAMAGE_CONSTANTS = {'ORBITAL_DAMAGE', 'TURRET_DAMAGE', 'SHOCK_PROC_DAMAGE'}
-- other constants of the game's that a rare node reads, and its words
PRESTIGE_CONSTANTS = {
  RESONANCE_DAMAGE_PER_ELEMENT = 0.5,       -- was 0.15
}
PRESTIGE_SET_TEXT = {
  resonance = '+50% damage per element afflicting the target (burn/chill/shock)',
  -- the Archer's shots are hitscan: extra shots go to other enemies
  multi_shot = 'Each attack also hits 2 other enemies in range (for 25% damage)',
}
-- Troops in each unit. No node adds troops.
PRESTIGE_UNIT_TROOPS = {archer = 3, sword = 1, shotgun = 1, laser = 1}
-- What a unit's two damage nodes (_l2, _l3) add to its troops' damage. They
-- add up (x1.2 with the first, x1.4 with both) and multiply with the first
-- node and with set pieces.
PRESTIGE_UNIT_DAMAGE = {0.2, 0.2}

-- where the arena is: enemy scaling reads these (set_position)
Prestige.level = 1
Prestige.wave = 1
Prestige.debug = false
Prestige.FREE_NODE = 'archer'
Prestige.GATE_NODE = 'power'

-- ---------------------------------------------------------------- the tree
-- Each unit's branch: the unit's hub, two arms of three common set pieces
-- ending in a rare set, a spine of two damage nodes with a rare set off
-- each, and its perks.
--
-- Where a unit's nodes are, by the end of their id (the hub is 'hub'), in
-- the tree's own units; the first node is at 0, 0. The Archer's branch
-- radiates out from the middle: its hub just above the first node, Power
-- (arm a) sweeping down and to the right, Swift (arm b) down and to the
-- left, the damage spine straight up with Bloodlust off to the left and
-- Splash off to the right, Point blank to the right of the hub.
Prestige.LAYOUT = {
  archer = {
    hub = {0, -75},
    a1 = {70, 24}, a2 = {104, 68}, a3 = {138, 112}, an = {180, 170},
    b1 = {-70, 24}, b2 = {-104, 68}, b3 = {-138, 112}, bn = {-180, 170},
    l2 = {0, -152}, l3 = {0, -228},
    x = {-98, -178}, y = {95, -218},
    haste = {100, -112},
  },
}

Prestige.UNITS = {
  {key = 'archer',  name = 'Archer',  qx = -1, qy = -1, arm_a = 'damage', note_a = 'multi_shot',     arm_b = 'aspd',      note_b = 'repeat',    leaf_x = 'bloodlust', leaf_y = 'splash',
    -- A perk is a rule of the unit's own, one node hung straight off its hub.
    -- Point blank is the close-range attack speed the archer had at
    -- 88092b6c: see DISTANCE_TIER_TO_COOLDOWN_MULTIPLIER and
    -- Helper.Unit:distance_multiplier_for. (x, y place it in the branch's
    -- corner when the unit has no Prestige.LAYOUT.)
    perks = {{key = 'haste', name = 'Point blank', x = 20, y = 130,
      text = 'Attacks faster the closer the party is to an enemy: up to 1.6 times as fast at point blank'}}},
  -- Only the Archer for now. A second unit is a row here: with a
  -- Prestige.LAYOUT table of its own, or without one in its quarter of the
  -- tree (qx, qy), and a Prestige.VIEW big enough for it.
}

-- Every big node's icon: one path on a 24 by 24 grid, drawn as a line in the
-- node's colour (svg_path.lua reads them). A node has no word on it; its name
-- is in the tooltip. Most are smeltworks-idle's own.
Prestige.ICON = {
  archer = 'M4.5 19.5L14 10M20 4l-9.5 2.8 6.7 6.7zM4.5 19.5v-3.5M4.5 19.5h3.5',
  sword = 'M4.5 19.5L19.5 4.5M6 14l4 4M19.5 19.5L4.5 4.5M18 14l-4 4',
  shotgun = 'M3 12h7M12 12l9-5.5M12 12h9M12 12l9 5.5',
  laser = 'M3.5 9.5h5v5h-5zM8.5 12h12.5M13.5 9l1.5 3-1.5 3M17.5 9l1.5 3-1.5 3',
  power = 'M5 12.5l7-7 7 7M5 19l7-7 7 7',
  level = 'M12 2.5l2.4 2.8-2.4 2.8-2.4-2.8zM6 15.5l6-5 6 5M6 20.5l6-5 6 5',
  haste = 'M12 4.5a7.5 7.5 0 1 0 .01 0M12 9.5a2.5 2.5 0 1 0 .01 0M12 1.5v4M12 18.5v4M1.5 12h4M18.5 12h4',
  multi_shot = 'M4 6h14M15 3.5l3 2.5-3 2.5M4 12h14M15 9.5l3 2.5-3 2.5M4 18h14M15 15.5l3 2.5-3 2.5',
  ['repeat'] = 'M4.5 12a7.5 7.5 0 0 1 13-5.2M19.5 3.5V7.2H15.8M19.5 12a7.5 7.5 0 0 1-13 5.2M4.5 20.5v-3.7h3.7',
  bloodlust = 'M12 20.5S3.5 15 3.5 9.2A4.7 4.7 0 0 1 12 6.6a4.7 4.7 0 0 1 8.5 2.6C20.5 15 12 20.5 12 20.5z',
  splash = 'M12 10a2 2 0 1 0 .01 0M12 6.5a5.5 5.5 0 1 0 .01 0M4.3 7.5a9.2 9.2 0 0 0 0 9M19.7 7.5a9.2 9.2 0 0 1 0 9',
  shield = 'M12 2.5l2 5.5 5-2.5-2.5 5 5.5 1.5-5.5 2 2.5 5-5-2.5-2 5.5-2-5.5-5 2.5 2.5-5-5.5-2 5.5-1.5-2.5-5 5 2.5z',
  orbital = 'M12 9.5a2.5 2.5 0 1 0 .01 0M12 3a9 9 0 1 0 .01 0M19.8 7.5v.01',
  mend = 'M9.5 3.5h5v6h6v5h-6v6h-5v-6h-6v-5h6z',
  turret = 'M6.5 20.5h11M12 20.5v-6M6 9h9v5.5H6zM15 11.75h5.5',
  frost_nova = 'M12 3v18M4.2 7.5l15.6 9M19.8 7.5l-15.6 9M9.5 4.8l2.5 2 2.5-2M9.5 19.2l2.5-2 2.5 2',
  curse = 'M12 3.5a7 7 0 0 0-7 7c0 2.6 1.2 4.2 3 5.3V19.5h8v-3.7c1.8-1.1 3-2.7 3-5.3a7 7 0 0 0-7-7zM9.3 11v.01M14.7 11v.01M10.5 19.5v-2M13.5 19.5v-2',
  meteor = 'M10 3c1 3.5 5 5.5 5 10a5 5 0 0 1-10 0c0-2 1-3.2 2-4.2 0 1.6.8 2.6 1.8 2.6C10.2 9.6 9 6.5 10 3zM19 13.5c.5 1.3 2 2.1 2 3.7a2 2 0 0 1-4 0c0-1.2 1.2-2 2-3.7z',
  lightning_ball = 'M12.5 2.5L6 13h5l-1.5 8.5L18 10.5h-5zM20.5 17v.01M3.5 6.5v.01',
  resonance = 'M11 13a1.2 1.2 0 0 1 2.4 0a2.4 2.4 0 0 1-4.8 0a3.6 3.6 0 0 1 7.2 0a4.8 4.8 0 0 1-9.6 0a6 6 0 0 1 12 0M19.5 3v3.4M17.8 4.7h3.4',
}

-- Node sizes, in the tree's own units (the screen scales the whole tree to
-- fit): a hub is the biggest thing on it, a notable next, a bead small.
Prestige.RADIUS = {hub = 27, notable = 21, bead = 7.5}
-- The tree is laid out inside this box: its size, and where its middle is
-- in the tree's own coordinates (cx, cy: the first node, at 0, 0, so the
-- tree is centred on it). The nodes span x -201..201, y -255..191; the box
-- leaves room round them for their glow and the price above each.
Prestige.VIEW = {w = 450, h = 560, cx = 0, cy = 0}

Prestige.NODES = {}
Prestige.NODE = {}
Prestige.NEIGHBORS = {}

local function add_node(n)
  n.cost = n.id == Prestige.FREE_NODE and 0 or PRESTIGE_NODE_PRICE
  n.index = #Prestige.NODES + 1
  table.insert(Prestige.NODES, n)
  Prestige.NODE[n.id] = n
  return n.id
end

local function build_tree()
  -- the first node, in the middle: every unit's hub hangs from it
  add_node{id = Prestige.GATE_NODE, x = 0, y = 0, kind = 'gate', shape = 'notable', icon = 'power', links = {'start'},
    name = '+' .. math.floor((PRESTIGE_GATE_DAMAGE - 1) * 100 + 0.5) .. '% damage',
    text = 'Every troop deals ' .. math.floor((PRESTIGE_GATE_DAMAGE - 1) * 100 + 0.5) .. '% more damage'}

  for _, u in ipairs(Prestige.UNITS) do
    -- a node's place: from the unit's layout, or else its quarter
    local layout = Prestige.LAYOUT[u.key]
    local function at(lx, ly, suffix)
      local p = layout and layout[suffix]
      if p then return p[1], p[2] end
      return (u.qx or 1)*lx, (u.qy or -1)*ly
    end
    local k = u.key
    local x, y = at(90, 70, 'hub')
    add_node{id = k, x = x, y = y, kind = 'unit', shape = 'hub', unit = k, icon = k, links = {Prestige.GATE_NODE}}

    local prev = k
    for i = 1, 3 do
      x, y = at(95 + 55*i, 70, 'a' .. i)
      prev = add_node{id = k .. '_a' .. i, x = x, y = y, kind = 'item', shape = 'bead', unit = k, set = u.arm_a, piece = i, links = {prev}}
    end
    x, y = at(330, 70, 'an')
    add_node{id = k .. '_an', x = x, y = y, kind = 'item', shape = 'notable', unit = k, set = u.note_a, icon = u.note_a, links = {prev}}

    prev = k
    for i = 1, 3 do
      x, y = at(90, 78 + 52*i, 'b' .. i)
      prev = add_node{id = k .. '_b' .. i, x = x, y = y, kind = 'item', shape = 'bead', unit = k, set = u.arm_b, piece = i, links = {prev}}
    end
    x, y = at(90, 300, 'bn')
    add_node{id = k .. '_bn', x = x, y = y, kind = 'item', shape = 'notable', unit = k, set = u.note_b, icon = u.note_b, links = {prev}}

    x, y = at(215, 170, 'l2')
    add_node{id = k .. '_l2', x = x, y = y, kind = 'boost', shape = 'hub', unit = k, amount = PRESTIGE_UNIT_DAMAGE[1], icon = 'level', links = {k}}
    x, y = at(360, 250, 'l3')
    add_node{id = k .. '_l3', x = x, y = y, kind = 'boost', shape = 'hub', unit = k, amount = PRESTIGE_UNIT_DAMAGE[2], icon = 'level', links = {k .. '_l2'}}
    x, y = at(190, 268, 'x')
    add_node{id = k .. '_x', x = x, y = y, kind = 'item', shape = 'notable', unit = k, set = u.leaf_x, icon = u.leaf_x, links = {k .. '_l2'}}
    x, y = at(470, 205, 'y')
    add_node{id = k .. '_y', x = x, y = y, kind = 'item', shape = 'notable', unit = k, set = u.leaf_y, icon = u.leaf_y, links = {k .. '_l3'}}

    for _, perk in ipairs(u.perks or {}) do
      x, y = at(perk.x, perk.y, perk.key)
      add_node{id = k .. '_' .. perk.key, x = x, y = y, kind = 'perk', shape = 'notable', unit = k, perk = perk.key, name = perk.name, text = perk.text, icon = perk.key, links = {k}}
    end
  end

  for _, n in ipairs(Prestige.NODES) do
    Prestige.NEIGHBORS[n.id] = Prestige.NEIGHBORS[n.id] or {}
    for _, l in ipairs(n.links) do
      table.insert(Prestige.NEIGHBORS[n.id], l)
      if l ~= 'start' then
        Prestige.NEIGHBORS[l] = Prestige.NEIGHBORS[l] or {}
        table.insert(Prestige.NEIGHBORS[l], n.id)
      end
    end
  end
end
build_tree()

-- Builds the tree again from Prestige.UNITS, after a unit row is added or
-- taken away.
function Prestige.rebuild_tree()
  Prestige.NODES, Prestige.NODE, Prestige.NEIGHBORS = {}, {}, {}
  build_tree()
end

function Prestige.unit_def(key)
  for _, u in ipairs(Prestige.UNITS) do
    if u.key == key then return u end
  end
end

-- ---------------------------------------------------------------- saved state
-- What is kept between runs: which levels are cleared. It lives in the global
-- `state` table, so system.save_state() keeps it. (A save from before the
-- level list kept cores, a tree and zones there: that is dropped.)
function Prestige.progress()
  state = state or {}
  local p = state.prestige
  if type(p) ~= 'table' or type(p.cleared) ~= 'table' then
    p = {cleared = {}}
    state.prestige = p
  end
  return p
end

function Prestige.save()
  if system and system.save_state then system.save_state() end
end

-- Wipes the level list's progress and any run in play. Settings, stats and
-- achievements are left alone.
function Prestige.reset()
  state = state or {}
  state.prestige = nil
  Prestige.run = nil
  Prestige.last_result = nil
  Prestige.progress()
  Prestige.save()
end

-- ---------------------------------------------------------------- the run
-- The points a run on this level starts with, by its column in the grid
-- (PRESTIGE_LEVEL_POINTS)
function Prestige.level_points(level)
  return PRESTIGE_LEVEL_POINTS.base + PRESTIGE_LEVEL_POINTS.per_level * (Prestige.level_column(level) - 1)
end

-- The run in play: its level, the wave it is on, the points left, the tree
-- bought, and whether the level has been started (left the tree). Plain
-- data, saved with the run (run.prestige_run).
function Prestige.new_run(level)
  Prestige.run = {level = level, wave = 1, points = Prestige.level_points(level), tree = {[Prestige.FREE_NODE] = true}, started = false}
  return Prestige.run
end

-- Takes up a run's table (from run.txt) as the run in play, putting right
-- anything missing or unknown. Returns it.
function Prestige.resume(r)
  if type(r) ~= 'table' then return Prestige.new_run(nil) end
  r.wave = math.max(1, math.floor(tonumber(r.wave) or 1))
  r.points = math.max(0, math.floor(tonumber(r.points) or 0))
  r.started = r.started == true
  if type(r.tree) ~= 'table' then r.tree = {} end
  for id in pairs(r.tree) do
    if not Prestige.NODE[id] or r.tree[id] ~= true then r.tree[id] = nil end
  end
  r.tree[Prestige.FREE_NODE] = true
  Prestige.run = r
  return r
end

function Prestige.run_data() return Prestige.run or Prestige.new_run(nil) end

-- The run is over: its tree and points go with it.
function Prestige.end_run() Prestige.run = nil end

-- The tree is left and the level begins, always from its first wave (a run
-- continued from a save plays its level again with the same tree).
function Prestige.start_level()
  local r = Prestige.run_data()
  r.started = true
  r.wave = 1
  -- the level list selects it next time (kept with the save state)
  if Prestige.level_index(r.level) then Prestige.progress().last_level = r.level end
  return r
end

function Prestige.points() return Prestige.run_data().points end
function Prestige.has(id)
  if id == 'start' then return true end
  local r = Prestige.run
  return r ~= nil and r.tree[id] == true
end

function Prestige.held_count()
  local n = 0
  for _, node in ipairs(Prestige.NODES) do
    if Prestige.has(node.id) then n = n + 1 end
  end
  return n
end

function Prestige.party_size()
  local n = 0
  for _, u in ipairs(Prestige.UNITS) do
    if Prestige.has(u.key) then n = n + 1 end
  end
  return n
end

function Prestige.unit_item_count(unit_key)
  local n = 0
  for _, node in ipairs(Prestige.NODES) do
    if node.kind == 'item' and node.unit == unit_key and Prestige.has(node.id) then n = n + 1 end
  end
  return n
end

-- whether a unit in the party has one of its perk nodes
function Prestige.unit_has_perk(unit_key, perk)
  if not unit_key or not Prestige.NODE[unit_key .. '_' .. perk] then return false end
  return Prestige.has(unit_key) and Prestige.has(unit_key .. '_' .. perk)
end

-- what a unit's troops' damage is multiplied by from its damage nodes
-- (combat_stats reads it); 1 for a unit not in the tree
function Prestige.unit_damage_mult(unit_key)
  if not unit_key or not Prestige.NODE[unit_key] then return 1 end
  local mult = 1
  for _, node in ipairs(Prestige.NODES) do
    if node.kind == 'boost' and node.unit == unit_key and Prestige.has(node.id) then mult = mult + node.amount end
  end
  return mult
end

-- how many troops a unit has
function Prestige.unit_troops(unit_key)
  return PRESTIGE_UNIT_TROOPS[unit_key] or 1
end

function Prestige.touches(id)
  for _, other in ipairs(Prestige.NEIGHBORS[id] or {}) do
    if Prestige.has(other) then return true end
  end
  return false
end

-- The first node is held: the rest of the tree is open for business.
function Prestige.gate_open() return Prestige.has(Prestige.GATE_NODE) end

-- what every troop's damage is multiplied by (combat_stats reads it)
function Prestige.damage_mult()
  return Prestige.has(Prestige.GATE_NODE) and PRESTIGE_GATE_DAMAGE or 1
end

-- The whole tree is shown from the start (the first node still has to be
-- bought before anything else).
function Prestige.visible(id)
  return Prestige.NODE[id] ~= nil
end

-- nil when the node can be bought, otherwise why not:
--   'held' 'gated' 'not_connected' 'party_full' 'points'
function Prestige.blocked_reason(id)
  local node = Prestige.NODE[id]
  if not node then return 'unknown' end
  if Prestige.has(id) then return 'held' end
  if id ~= Prestige.GATE_NODE and not Prestige.gate_open() then return 'gated' end
  if not Prestige.touches(id) then return 'not_connected' end
  if node.kind == 'unit' and Prestige.party_size() >= PRESTIGE_MAX_PARTY then return 'party_full' end
  if Prestige.points() < node.cost then return 'points' end
  return nil
end

function Prestige.can_buy(id) return Prestige.blocked_reason(id) == nil end

-- Nothing is saved here: the tree is saved with the run.
function Prestige.buy(id)
  if not Prestige.can_buy(id) then return false end
  local r = Prestige.run_data()
  r.points = r.points - Prestige.NODE[id].cost
  r.tree[id] = true
  return true
end

-- A held node can be handed back for its price unless it is the free unit,
-- the first node, or another held node would be cut off from the middle
-- without it.
function Prestige.kept(id) return id == Prestige.FREE_NODE or id == Prestige.GATE_NODE end

function Prestige.can_refund(id)
  if Prestige.kept(id) or not Prestige.NODE[id] or not Prestige.has(id) then return false end
  local tree = Prestige.run_data().tree
  local reached, queue = {}, {}
  for _, node in ipairs(Prestige.NODES) do
    if node.id ~= id and tree[node.id] then
      for _, l in ipairs(node.links) do
        if l == 'start' and not reached[node.id] then reached[node.id] = true; table.insert(queue, node.id) end
      end
    end
  end
  local i = 1
  while queue[i] do
    for _, other in ipairs(Prestige.NEIGHBORS[queue[i]] or {}) do
      if other ~= 'start' and other ~= id and tree[other] and not reached[other] then
        reached[other] = true
        table.insert(queue, other)
      end
    end
    i = i + 1
  end
  for _, node in ipairs(Prestige.NODES) do
    if node.id ~= id and tree[node.id] and not reached[node.id] then return false end
  end
  return true
end

function Prestige.refund(id)
  if not Prestige.can_refund(id) then return false end
  local r = Prestige.run_data()
  r.tree[id] = nil
  r.points = r.points + Prestige.NODE[id].cost
  return true
end

-- ---------------------------------------------------------------- the party
function Prestige.make_item(set_key, slot_index)
  local slot_key = ITEM_SLOTS_BY_INDEX and ITEM_SLOTS_BY_INDEX[slot_index] or 'amulet'
  local slot = ITEM_SLOTS and ITEM_SLOTS[slot_key] or {name = slot_key, icon = 'orb'}
  local set_def = ITEM_SETS and ITEM_SETS[set_key]
  local rarity = set_def and set_def.rarity or 'common'
  local item = {
    name = slot.name,
    slot = slot_key,
    rarity = rarity,
    tier = 1,
    icon = slot.icon,
    stats = {},
    sets = {set_key},
    cost = 0,
    procs = {},
    tags = {},
    colors = {},
    prestige = true,
  }
  if set_def and set_def.color then table.insert(item.colors, set_def.color) end
  return item
end

-- The run's units, built from the tree: one per unit hub held, always level
-- 1, with its troop count, carrying one item per set node held.
function Prestige.build_units()
  local units = {}
  for _, u in ipairs(Prestige.UNITS) do
    if Prestige.has(u.key) then
      -- Plain data only, as the buy screen made them. (Get_Basic_Unit adds a
      -- Color object, and the arena deep-copies units, metatables and all:
      -- a class in there never stops copying.)
      local unit = {character = u.key, level = 1, troop_count = Prestige.unit_troops(u.key), xp = 0, reserve = {0, 0}, items = {}}
      local slot = 0
      for _, node in ipairs(Prestige.NODES) do
        -- every set node held, however many: set bonuses count the pieces a
        -- unit carries, and are not tied to the six slots the shop had
        if node.kind == 'item' and node.unit == u.key and Prestige.has(node.id) then
          slot = slot + 1
          unit.items[slot] = Prestige.make_item(node.set, slot)
        end
      end
      table.insert(units, unit)
    end
  end
  return units
end

-- ---------------------------------------------------------------- levels
function Prestige.is_debug(level)
  return DEBUG_LEVEL_NUMBER ~= nil and level == DEBUG_LEVEL_NUMBER
end

function Prestige.is_boss(level)
  return Is_Boss_Level ~= nil and Is_Boss_Level(level) ~= nil and Is_Boss_Level(level) ~= false
end

-- how many waves a level has: one for a boss level
function Prestige.level_waves(level)
  if Prestige.is_boss(level) then return 1 end
  return PRESTIGE_LEVEL_WAVES_BY_LEVEL[level] or PRESTIGE_LEVEL_WAVES
end

-- An authored level's place in PRESTIGE_LEVELS (1 to 10), or nil
function Prestige.level_index(level)
  for i, l in ipairs(PRESTIGE_LEVELS) do
    if l == level then return i end
  end
end

-- The number the player sees for a level: its place. (The debug arena, not
-- in the grid, shows its own number.)
function Prestige.level_number(level)
  return Prestige.level_index(level) or level
end

-- a level's column in the grid, 1 to the row's length (1 if not in it)
function Prestige.level_column(level)
  local i = Prestige.level_index(level)
  if not i then return 1 end
  local row_length = #PRESTIGE_LEVEL_ROWS[1]
  return (i - 1) % row_length + 1
end

-- The authored level that must be cleared to open this one, or nil.
function Prestige.level_requires(level)
  local i = Prestige.level_index(level)
  local need = i and PRESTIGE_LEVEL_UNLOCK[i]
  return need and PRESTIGE_LEVELS[need] or nil
end

-- the authored levels that clearing this one opens
function Prestige.levels_opened_by(level)
  local out = {}
  for _, other in ipairs(PRESTIGE_LEVELS) do
    if Prestige.level_requires(other) == level then table.insert(out, other) end
  end
  return out
end

-- Cleared levels are kept by their authored number.
function Prestige.cleared(level) return Prestige.progress().cleared[level] == true end

-- Place 1 is always open; every other opens when the level it requires is
-- cleared (PRESTIGE_LEVEL_UNLOCK).
function Prestige.level_open(level)
  if not Prestige.level_index(level) then return false end
  local need = Prestige.level_requires(level)
  return need == nil or Prestige.cleared(need)
end

-- 'cleared', 'open' or 'locked'
function Prestige.level_state(level)
  if not Prestige.level_open(level) then return 'locked' end
  if Prestige.cleared(level) then return 'cleared' end
  return 'open'
end

-- The level the level list selects by itself: the last one played if it is
-- still open, otherwise the lowest open level not yet cleared, otherwise
-- place 1.
function Prestige.default_level()
  local last = Prestige.progress().last_level
  if last and Prestige.level_index(last) and Prestige.level_state(last) ~= 'locked' then return last end
  for _, level in ipairs(PRESTIGE_LEVELS) do
    if Prestige.level_state(level) == 'open' then return level end
  end
  return PRESTIGE_LEVELS[1]
end

local function pretty(key)
  local s = tostring(key):gsub('_', ' ')
  return s:sub(1, 1):upper() .. s:sub(2)
end

function Prestige.level_boss(level)
  local boss = Is_Boss_Level and Is_Boss_Level(level)
  return boss and pretty(boss) or nil
end

-- what a level sends at the party, read from its spawn table
function Prestige.level_roster(level)
  local seen, out = {}, {}
  local function add(key)
    if key and not seen[key] then seen[key] = true; table.insert(out, key) end
  end
  local cfg = LEVEL_SPAWN_POOLS and LEVEL_SPAWN_POOLS[level]
  if cfg then
    local points = cfg.spawn_director and cfg.spawn_director.setpoints
    for _, key in ipairs({'swarmer', 'tank', 'small_archer', 'special'}) do
      if points and points[key] then add(key) end
    end
    if cfg.spawn_director and cfg.spawn_director.crossing then add('crossing_pack') end
    local rest = {}
    for key in pairs(points or {}) do
      if not seen[key] then table.insert(rest, key) end
    end
    table.sort(rest)
    for _, key in ipairs(rest) do add(key) end
    for _, special in ipairs(cfg.specials or {}) do add(special.type) end
    for _, key in ipairs(cfg.special_pool or {}) do add(key) end
  end
  for i, key in ipairs(out) do out[i] = pretty(key) end
  return out
end

-- Tells enemy scaling where the arena is. The debug arena is unscaled.
function Prestige.set_position(level, wave, debug)
  Prestige.level = level or 1
  Prestige.wave = math.max(1, wave or 1)
  Prestige.debug = debug and true or false
end

-- enemy hp on top of the authored curve: PRESTIGE_WAVE_HP, growing each
-- wave; PRESTIGE_BOSS_LEVEL_HP on a boss level
function Prestige.hp_mult(level, wave)
  if Prestige.debug and not level then return 1 end
  level, wave = level or Prestige.level, wave or Prestige.wave
  if Prestige.is_debug(level) then return 1 end
  if Prestige.is_boss(level) then return PRESTIGE_BOSS_LEVEL_HP end
  wave = math.max(1, math.min(Prestige.level_waves(level), wave or 1))
  return PRESTIGE_WAVE_HP * PRESTIGE_WAVE_HP_GROWTH ^ (wave - 1)
end

function Prestige.dmg_mult(level, wave)
  if Prestige.debug and not level then return 1 end
  if Prestige.is_debug(level or Prestige.level) then return 1 end
  return PRESTIGE_ENEMY_DAMAGE
end

-- ---------------------------------------------------------------- waves and cores
-- The cores to pick up on a wave of a level, or nil (a boss level and the
-- debug arena have no quota).
function Prestige.wave_quota(level, wave)
  if Prestige.is_boss(level) or Prestige.is_debug(level) then return nil end
  wave = math.max(1, math.min(Prestige.level_waves(level), wave or 1))
  return PRESTIGE_WAVE_QUOTA + PRESTIGE_WAVE_QUOTA_STEP * (wave - 1)
end

-- How many times wave 1's enemies alive at once a wave of a level has:
-- PRESTIGE_WAVE_GROWTH a wave. 1 on a boss level and in the debug arena.
function Prestige.wave_scale(level, wave)
  if Prestige.is_boss(level) or Prestige.is_debug(level) then return 1 end
  wave = math.max(1, math.min(Prestige.level_waves(level), wave or 1))
  return PRESTIGE_WAVE_GROWTH ^ (wave - 1)
end

-- how many swarmers may be alive: setpoint is the level's authored swarm,
-- scale the wave's (Prestige.wave_scale)
function Prestige.swarm_cap(setpoint, scale)
  local n = math.floor((setpoint or 0) * PRESTIGE_SWARM_ALIVE.base * (scale or 1) + 0.5)
  return math.min(PRESTIGE_MAX_ALIVE, math.max(PRESTIGE_SWARM_MIN, n))
end

-- how many of one of the director's other slots may be alive: whole ones
-- only, so a slot grows when the scaled setpoint reaches the next one
function Prestige.slot_cap(setpoint, scale)
  local n = math.floor((setpoint or 0) * (scale or 1) + 1e-9)
  return math.min(PRESTIGE_MAX_ALIVE, n)
end

-- How many cores an enemy drops: what its class drops, or more for a big
-- one, by its hp against a swarmer's on the same level (a swarmer is one).
-- Bosses drop their class.
function Prestige.drop_count(enemy_class, max_hp, swarmer_hp)
  local base = PRESTIGE_CORE_DROPS[enemy_class] or 0
  if base <= 0 or enemy_class == 'boss' or not max_hp or not swarmer_hp or swarmer_hp <= 0 then return base end
  return math.max(base, math.floor(PRESTIGE_BIG_ENEMY_CORES * max_hp / swarmer_hp + 0.5))
end

-- The particles a drop of this many cores is made of: a list of values, one
-- per particle, at most PRESTIGE_MAX_DROP_OBJECTS long, adding up to count.
-- When folded into fewer particles the odd cores go on the first ones.
function Prestige.drop_values(count)
  count = math.floor(count or 0)
  if count <= 0 then return {} end
  local objects = math.min(count, PRESTIGE_MAX_DROP_OBJECTS)
  local base = math.floor(count / objects)
  local extra = count - base * objects
  local out = {}
  for i = 1, objects do out[i] = base + (i <= extra and 1 or 0) end
  return out
end

-- The living troops of a list of teams (Helper.Unit.teams), as one list.
function Prestige.living_troops(teams)
  local out = {}
  for _, team in ipairs(teams or {}) do
    for _, troop in ipairs(team.troops or {}) do
      if troop and not troop.dead and troop.x and troop.y then table.insert(out, troop) end
    end
  end
  return out
end

-- Which troop pulls in a particle at (x, y): the nearest living one within
-- the radius, or nil.
function Prestige.pickup_target(x, y, troops, radius)
  radius = radius or PRESTIGE_PICKUP_RADIUS
  local best, best_d
  for _, troop in ipairs(troops or {}) do
    if troop and not troop.dead and troop.x and troop.y then
      local d = math.sqrt((troop.x - x)^2 + (troop.y - y)^2)
      if d <= radius and (not best_d or d < best_d) then best, best_d = troop, d end
    end
  end
  return best
end

-- A flying particle is collected once it is this close to its troop.
function Prestige.pickup_reached(x, y, troop)
  if not troop or troop.dead then return false end
  return math.sqrt((troop.x - x)^2 + (troop.y - y)^2) <= PRESTIGE_PICKUP_COLLECT_DISTANCE
end

-- the pitch of a pickup with this much of the wave's quota collected
function Prestige.pickup_pitch(collected, quota)
  local share = (quota and quota > 0) and math.max(0, math.min(1, (collected or 0) / quota)) or 0
  return PRESTIGE_PICKUP_PITCH.from + (PRESTIGE_PICKUP_PITCH.to - PRESTIGE_PICKUP_PITCH.from) * share
end

-- A wave's quota is met. Before the level's last wave the run moves on to
-- the next wave (played in the same arena). The last wave clears the level
-- (and saves that) and ends the run. Returns {level, wave (the one cleared),
-- waves, level_done, debug}.
function Prestige.wave_cleared(run)
  local r = Prestige.run_data()
  local level = r.level or (run and run.level) or 1
  local waves = Prestige.level_waves(level)
  local out = {level = level, wave = r.wave, waves = waves}
  if Prestige.is_debug(level) then
    out.debug, out.level_done = true, true
    Prestige.end_run()
    return out
  end
  if r.wave >= waves then
    Prestige.progress().cleared[level] = true
    Prestige.save()
    out.level_done = true
    Prestige.last_result = {level = level, wave = r.wave, waves = waves, cleared = true}
    Prestige.end_run()
    return out
  end
  r.wave = r.wave + 1
  return out
end

-- The party fell: the run is over, and its tree with it.
function Prestige.run_lost(run)
  local r = Prestige.run
  local level = (r and r.level) or (run and run.level) or 1
  if not Prestige.is_debug(level) then
    Prestige.last_result = {level = level, wave = (r and r.wave) or 1, waves = Prestige.level_waves(level), cleared = false}
  end
  Prestige.end_run()
end

-- ---------------------------------------------------------------- the game's numbers, retuned
-- Writes the tuning at the top of this file over the game's own tables:
-- what a set piece gives and says, and the fixed damage of the rare nodes.
-- Runs once, when this file loads (after items/items_v2.lua and
-- combat_stats).
function Prestige.install_tuning()
  if Prestige.tuning_installed then return end
  Prestige.tuning_installed = true
  for set_key, piece in pairs(PRESTIGE_SET_PIECES) do
    local set_def = ITEM_SETS and ITEM_SETS[set_key]
    local stat = ITEM_STATS and ITEM_STATS[piece.stat]
    if set_def and stat then
      for i, amount in ipairs(piece.amounts) do
        -- a set bonus is counted in the stat's increments
        set_def.bonuses[i] = {stats = {[piece.stat] = amount / (stat.increment or 1)}}
        set_def.descriptions[i] = string.format(piece.text, piece.percent and math.floor(amount * 100 + 0.5) or amount)
      end
    end
  end
  for set_key, text in pairs(PRESTIGE_SET_TEXT) do
    local set_def = ITEM_SETS and ITEM_SETS[set_key]
    if set_def then set_def.descriptions[1] = text end
  end
  for name, value in pairs(PRESTIGE_CONSTANTS) do _G[name] = value end
  for _, name in ipairs(PRESTIGE_FIXED_DAMAGE_CONSTANTS) do
    if type(_G[name]) == 'number' then _G[name] = _G[name] * PRESTIGE_FIXED_DAMAGE end
  end
end
Prestige.install_tuning()

-- ---------------------------------------------------------------- enemy scaling
local function wrap(name, mult)
  local original = _G[name]
  if type(original) ~= 'function' then return end
  _G[name] = function(level, base) return original(level, base) * mult() end
end

function Prestige.install_scaling()
  if Prestige.scaling_installed then return end
  Prestige.scaling_installed = true
  -- the authored curve, unscaled
  Prestige.authored_hp_fn = SCALED_ENEMY_HP
  wrap('SCALED_ENEMY_HP', function() return Prestige.hp_mult() end)
  wrap('SCALED_BOSS_HP', function() return Prestige.hp_mult() end)
  wrap('SCALED_ENEMY_DAMAGE', function() return Prestige.dmg_mult() end)
  wrap('SCALED_BOSS_DAMAGE', function() return Prestige.dmg_mult() end)
end
Prestige.install_scaling()
