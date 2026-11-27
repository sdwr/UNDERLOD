-- Prestige: cores, the tree, and the zones that feed them.
-- The game is a row of zones: a handful of levels with a boss at the end. A
-- run starts at the first level of a zone and plays on until the party dies
-- or the boss falls. Each level is a countdown; the boss level ends with the
-- boss. Killed enemies drop core particles that the party picks up by walking
-- near them, and every level survived pays a flat bonus. Both are paid on
-- every run, so any zone can be farmed; a cleared zone opens the next.
-- The tree (prestige_screen.lua) is the only source of power: units, unit
-- levels and set pieces. It can be respecced freely between runs.

Prestige = {}

-- ---------------------------------------------------------------- tuning
-- The authored levels each zone plays, in order; the last is its boss. Zones
-- past these play them again from the first, a zone's step tougher each time.
PRESTIGE_ZONE_LEVELS = {
  {1, 2, 3, 4, 5, 6},
  {7, 8, 9, 10, 11},
}
-- Enemy hp and damage, on top of the authored curve: a shallow climb from
-- level to level inside a zone, and a step up at each new zone.
PRESTIGE_ZONE_HP_STEP = 3.5
PRESTIGE_LEVEL_HP_GROWTH = 1.2
PRESTIGE_ZONE_DMG_STEP = 1.3
PRESTIGE_LEVEL_DMG_GROWTH = 1.04
-- A zone's boss level takes the zone's step but not the climb inside the
-- zone: the boss and what it summons are as tough as they were authored.
-- Set to true to have the climb reach the boss level too.
PRESTIGE_BOSS_LEVEL_CLIMBS = false
-- Core particles dropped by a killed enemy, by its class. Each particle is
-- worth PRESTIGE_ZONE_CORE_VALUE ^ (zone - 1) cores; one enemy never makes
-- more than PRESTIGE_MAX_DROP_OBJECTS particles (the rest of the value is
-- folded into those).
PRESTIGE_CORE_DROPS = {regular_enemy = 1, special_enemy = 5, miniboss = 10, boss = 40}
PRESTIGE_ZONE_CORE_VALUE = 3
PRESTIGE_MAX_DROP_OBJECTS = 8
-- A living troop this close (game pixels) pulls a particle in; it is
-- collected once it is this close to the troop.
PRESTIGE_PICKUP_RADIUS = 26
PRESTIGE_PICKUP_COLLECT_DISTANCE = 4
-- After a level ends, the party has this long to pick up what is left.
PRESTIGE_PICKUP_WINDOW = 1.5
-- A non-boss level lasts this long at a zone's first place, and this much
-- longer at each next place.
PRESTIGE_LEVEL_SECONDS = 20
PRESTIGE_LEVEL_SECONDS_STEP = 2
-- Surviving a level pays this many particles' worth; the boss level more.
PRESTIGE_LEVEL_BONUS = 15
PRESTIGE_BOSS_LEVEL_BONUS_MULT = 2
-- Every node's price in PRESTIGE_PRICE is multiplied by this.
PRESTIGE_PRICE_SCALE = 10
-- Between levels: how much faster than usual the wipe runs, and how long the
-- next level waits before the party is pulled in and before enemies come.
PRESTIGE_LEVEL_WIPE_SPEED = 2.5
PRESTIGE_LEVEL_START_DELAY = 0.25
PRESTIGE_MAX_PARTY = 3
-- The whole tree is shown once this many nodes are held.
PRESTIGE_REVEAL_AT = 4

PRESTIGE_PRICE = {
  unit = {archer = 0, sword = 5, shotgun = 8, laser = 12},
  bead = {2, 3, 5},
  notable = 8,
  leaf_x = 10,
  leaf_y = 14,
  level2 = 10,
  level3 = 24,
}

-- where the arena is: enemy scaling reads these (set_position)
Prestige.zone = 1
Prestige.zone_index = 1
Prestige.debug = false
Prestige.FREE_NODE = 'archer'

-- ---------------------------------------------------------------- the tree
-- One quarter of the screen per unit. Each branch: the unit's hub, two arms
-- of three common set pieces ending in a rare set, and a spine of two unit
-- levels with a rare set off each.
Prestige.UNITS = {
  {key = 'archer',  name = 'Archer',  qx = -1, qy = -1, arm_a = 'damage', note_a = 'multi_shot',     arm_b = 'aspd',      note_b = 'repeat',    leaf_x = 'bloodlust', leaf_y = 'splash'},
  {key = 'sword',   name = 'Sword',   qx =  1, qy = -1, arm_a = 'heft',   note_a = 'shield',         arm_b = 'fire',      note_b = 'orbital',   leaf_x = 'mend',      leaf_y = 'turret'},
  {key = 'shotgun', name = 'Shotgun', qx = -1, qy =  1, arm_a = 'cold',   note_a = 'frost_nova',     arm_b = 'crit',      note_b = 'curse',     leaf_x = 'bloodlust', leaf_y = 'meteor'},
  {key = 'laser',   name = 'Laser',   qx =  1, qy =  1, arm_a = 'shock',  note_a = 'lightning_ball', arm_b = 'range_set', note_b = 'resonance', leaf_x = 'orbital',   leaf_y = 'repeat'},
}

-- Every big node's icon: one path on a 24 by 24 grid, drawn as a line in the
-- node's colour (svg_path.lua reads them). A node has no word on it; its name
-- is in the tooltip. Most are smeltworks-idle's own.
Prestige.ICON = {
  archer = 'M4.5 19.5L14 10M20 4l-9.5 2.8 6.7 6.7zM4.5 19.5v-3.5M4.5 19.5h3.5',
  sword = 'M4.5 19.5L19.5 4.5M6 14l4 4M19.5 19.5L4.5 4.5M18 14l-4 4',
  shotgun = 'M3 12h7M12 12l9-5.5M12 12h9M12 12l9 5.5',
  laser = 'M3.5 9.5h5v5h-5zM8.5 12h12.5M13.5 9l1.5 3-1.5 3M17.5 9l1.5 3-1.5 3',
  level = 'M12 2.5l2.4 2.8-2.4 2.8-2.4-2.8zM6 15.5l6-5 6 5M6 20.5l6-5 6 5',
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
-- The tree is laid out inside this box, centred on the middle.
Prestige.VIEW = {w = 1230, h = 744}

Prestige.NODES = {}
Prestige.NODE = {}
Prestige.NEIGHBORS = {}

local function add_node(n)
  n.cost = (n.cost or 0) * PRESTIGE_PRICE_SCALE
  n.index = #Prestige.NODES + 1
  table.insert(Prestige.NODES, n)
  Prestige.NODE[n.id] = n
  return n.id
end

local function build_tree()
  for _, u in ipairs(Prestige.UNITS) do
    local function at(lx, ly) return u.qx*lx, u.qy*ly end
    local k = u.key
    local x, y = at(90, 70)
    add_node{id = k, x = x, y = y, kind = 'unit', shape = 'hub', unit = k, icon = k, links = {'start'}, cost = PRESTIGE_PRICE.unit[k] or 5}

    local prev = k
    for i = 1, 3 do
      x, y = at(95 + 55*i, 70)
      prev = add_node{id = k .. '_a' .. i, x = x, y = y, kind = 'item', shape = 'bead', unit = k, set = u.arm_a, piece = i, links = {prev}, cost = PRESTIGE_PRICE.bead[i]}
    end
    x, y = at(330, 70)
    add_node{id = k .. '_an', x = x, y = y, kind = 'item', shape = 'notable', unit = k, set = u.note_a, icon = u.note_a, links = {prev}, cost = PRESTIGE_PRICE.notable}

    prev = k
    for i = 1, 3 do
      x, y = at(90, 78 + 52*i)
      prev = add_node{id = k .. '_b' .. i, x = x, y = y, kind = 'item', shape = 'bead', unit = k, set = u.arm_b, piece = i, links = {prev}, cost = PRESTIGE_PRICE.bead[i]}
    end
    x, y = at(90, 300)
    add_node{id = k .. '_bn', x = x, y = y, kind = 'item', shape = 'notable', unit = k, set = u.note_b, icon = u.note_b, links = {prev}, cost = PRESTIGE_PRICE.notable}

    x, y = at(215, 170)
    add_node{id = k .. '_l2', x = x, y = y, kind = 'level', shape = 'hub', unit = k, level = 2, icon = 'level', links = {k}, cost = PRESTIGE_PRICE.level2}
    x, y = at(360, 250)
    add_node{id = k .. '_l3', x = x, y = y, kind = 'level', shape = 'hub', unit = k, level = 3, icon = 'level', links = {k .. '_l2'}, cost = PRESTIGE_PRICE.level3}
    x, y = at(190, 268)
    add_node{id = k .. '_x', x = x, y = y, kind = 'item', shape = 'notable', unit = k, set = u.leaf_x, icon = u.leaf_x, links = {k .. '_l2'}, cost = PRESTIGE_PRICE.leaf_x}
    x, y = at(470, 205)
    add_node{id = k .. '_y', x = x, y = y, kind = 'item', shape = 'notable', unit = k, set = u.leaf_y, icon = u.leaf_y, links = {k .. '_l3'}, cost = PRESTIGE_PRICE.leaf_y}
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

function Prestige.unit_def(key)
  for _, u in ipairs(Prestige.UNITS) do
    if u.key == key then return u end
  end
end

-- ---------------------------------------------------------------- saved state
-- Lives in the global `state` table, so system.save_state() keeps it.
function Prestige.data()
  state = state or {}
  local p = state.prestige
  if type(p) ~= 'table' then p = {}; state.prestige = p end
  p.cores = p.cores or 0
  if type(p.zones) ~= 'table' then p.zones = {} end
  p.challenges = nil
  p.runs = p.runs or 0
  if type(p.tree) ~= 'table' then p.tree = {} end
  p.tree[Prestige.FREE_NODE] = true
  return p
end

function Prestige.save()
  if system and system.save_state then system.save_state() end
end

-- Wipes the prestige save: cores, the tree, every zone's record. Settings,
-- stats and achievements are left alone.
function Prestige.reset()
  state = state or {}
  state.prestige = nil
  Prestige.last_run = nil
  Prestige.data()
  Prestige.save()
end

function Prestige.cores() return Prestige.data().cores end
function Prestige.has(id) return id == 'start' or Prestige.data().tree[id] == true end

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

function Prestige.unit_level(unit_key)
  local level = 1
  if Prestige.has(unit_key .. '_l2') then level = level + 1 end
  if Prestige.has(unit_key .. '_l3') then level = level + 1 end
  return level
end

function Prestige.touches(id)
  for _, other in ipairs(Prestige.NEIGHBORS[id] or {}) do
    if Prestige.has(other) then return true end
  end
  return false
end

function Prestige.whole_tree_shown()
  return Prestige.held_count() >= PRESTIGE_REVEAL_AT
end

-- A node is drawn when it is held, when it touches something held, or once
-- the whole tree has opened.
function Prestige.visible(id)
  return Prestige.has(id) or Prestige.touches(id) or Prestige.whole_tree_shown()
end

-- nil when the node can be bought, otherwise why not:
--   'held' 'not_connected' 'party_full' 'cores'
function Prestige.blocked_reason(id)
  local node = Prestige.NODE[id]
  if not node then return 'unknown' end
  if Prestige.has(id) then return 'held' end
  if not Prestige.touches(id) then return 'not_connected' end
  if node.kind == 'unit' and Prestige.party_size() >= PRESTIGE_MAX_PARTY then return 'party_full' end
  if Prestige.cores() < node.cost then return 'cores' end
  return nil
end

function Prestige.can_buy(id) return Prestige.blocked_reason(id) == nil end

function Prestige.buy(id)
  if not Prestige.can_buy(id) then return false end
  local p = Prestige.data()
  p.cores = p.cores - Prestige.NODE[id].cost
  p.tree[id] = true
  Prestige.save()
  return true
end

-- A held node can be handed back for its price unless it is the free unit or
-- another held node would be cut off from the middle without it.
function Prestige.can_refund(id)
  if id == Prestige.FREE_NODE or not Prestige.NODE[id] or not Prestige.has(id) then return false end
  local p = Prestige.data()
  local reached, queue = {}, {}
  for _, node in ipairs(Prestige.NODES) do
    if node.id ~= id and p.tree[node.id] then
      for _, l in ipairs(node.links) do
        if l == 'start' and not reached[node.id] then reached[node.id] = true; table.insert(queue, node.id) end
      end
    end
  end
  local i = 1
  while queue[i] do
    for _, other in ipairs(Prestige.NEIGHBORS[queue[i]] or {}) do
      if other ~= 'start' and other ~= id and p.tree[other] and not reached[other] then
        reached[other] = true
        table.insert(queue, other)
      end
    end
    i = i + 1
  end
  for _, node in ipairs(Prestige.NODES) do
    if node.id ~= id and p.tree[node.id] and not reached[node.id] then return false end
  end
  return true
end

function Prestige.refund(id)
  if not Prestige.can_refund(id) then return false end
  local p = Prestige.data()
  p.tree[id] = nil
  p.cores = p.cores + Prestige.NODE[id].cost
  Prestige.save()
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

-- The run's units, built from the tree: one per unit hub held, at the level
-- its level nodes give, carrying one item per set node held.
function Prestige.build_units()
  local units = {}
  for _, u in ipairs(Prestige.UNITS) do
    if Prestige.has(u.key) then
      -- Plain data only, as the buy screen made them. (Get_Basic_Unit adds a
      -- Color object, and the arena deep-copies units, metatables and all:
      -- a class in there never stops copying.)
      local unit = {character = u.key, level = Prestige.unit_level(u.key), xp = 0, reserve = {0, 0}, items = {}}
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

-- ---------------------------------------------------------------- zones
function Prestige.zone_levels(zone)
  return PRESTIGE_ZONE_LEVELS[((zone - 1) % #PRESTIGE_ZONE_LEVELS) + 1]
end

function Prestige.zone_length(zone) return #Prestige.zone_levels(zone) end

-- the authored level an arena plays for a place in a zone
function Prestige.content_level(zone, index)
  local levels = Prestige.zone_levels(zone)
  return levels[math.max(1, math.min(#levels, index))]
end

function Prestige.is_debug(level)
  return DEBUG_LEVEL_NUMBER ~= nil and level == DEBUG_LEVEL_NUMBER
end

-- Tells enemy scaling where the arena is. The debug arena is unscaled.
function Prestige.set_position(zone, index, debug)
  Prestige.zone = math.max(1, zone or 1)
  Prestige.zone_index = math.max(1, index or 1)
  Prestige.debug = debug and true or false
end

-- how many steps of the in-zone climb a place in a zone has taken
function Prestige.climb(zone, index)
  if not PRESTIGE_BOSS_LEVEL_CLIMBS and Is_Boss_Level and Is_Boss_Level(Prestige.content_level(zone, index)) then return 0 end
  return math.max(0, index - 1)
end

function Prestige.hp_mult(zone, index)
  if Prestige.debug and not zone then return 1 end
  zone, index = zone or Prestige.zone, index or Prestige.zone_index
  return PRESTIGE_ZONE_HP_STEP ^ (zone - 1) * PRESTIGE_LEVEL_HP_GROWTH ^ Prestige.climb(zone, index)
end

function Prestige.dmg_mult(zone, index)
  if Prestige.debug and not zone then return 1 end
  zone, index = zone or Prestige.zone, index or Prestige.zone_index
  return PRESTIGE_ZONE_DMG_STEP ^ (zone - 1) * PRESTIGE_LEVEL_DMG_GROWTH ^ Prestige.climb(zone, index)
end

local function pretty(key)
  local s = tostring(key):gsub('_', ' ')
  return s:sub(1, 1):upper() .. s:sub(2)
end

function Prestige.zone_boss(zone)
  local levels = Prestige.zone_levels(zone)
  local boss = Is_Boss_Level and Is_Boss_Level(levels[#levels])
  return boss and pretty(boss) or nil
end

-- what a zone's levels send at the party, read from their spawn tables
function Prestige.zone_roster(zone)
  local seen, out = {}, {}
  local function add(key)
    if key and not seen[key] then seen[key] = true; table.insert(out, key) end
  end
  for _, level in ipairs(Prestige.zone_levels(zone)) do
    local cfg = LEVEL_SPAWN_POOLS and LEVEL_SPAWN_POOLS[level]
    if cfg then
      local points = cfg.spawn_director and cfg.spawn_director.setpoints
      for _, key in ipairs({'swarmer', 'tank', 'small_archer', 'special'}) do
        if points and points[key] then add(key) end
      end
      for key in pairs(points or {}) do
        if not seen[key] then add(key) end
      end
      for _, special in ipairs(cfg.specials or {}) do add(special.type) end
      for _, key in ipairs(cfg.special_pool or {}) do add(key) end
    end
  end
  for i, key in ipairs(out) do out[i] = pretty(key) end
  return out
end

-- ---------------------------------------------------------------- cores
-- what one core particle is worth in a zone
function Prestige.core_value(zone)
  return math.max(1, math.floor(PRESTIGE_ZONE_CORE_VALUE ^ ((zone or 1) - 1) + 0.5))
end

-- The particles an enemy of this class drops in a zone: a list of values,
-- one per particle, at most PRESTIGE_MAX_DROP_OBJECTS long. The whole drop
-- is always count * core_value; when it is folded into fewer particles the
-- odd cores go on the first ones.
function Prestige.drop_values(enemy_class, zone)
  local count = PRESTIGE_CORE_DROPS[enemy_class] or 0
  if count <= 0 then return {} end
  local total = count * Prestige.core_value(zone)
  local objects = math.min(count, PRESTIGE_MAX_DROP_OBJECTS)
  local base = math.floor(total / objects)
  local extra = total - base * objects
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

-- Credits cores to the save and to the run (anything with run_cores, the
-- WorldManager in game). Nothing is saved here: the run saves at level end,
-- at death and on purchases.
function Prestige.collect(run, value)
  value = math.floor((value or 0) + 0.5)
  if value <= 0 then return 0 end
  local p = Prestige.data()
  p.cores = p.cores + value
  if run then run.run_cores = (run.run_cores or 0) + value end
  return value
end

-- how long a non-boss level at this place in its zone lasts, in seconds
function Prestige.level_seconds(index)
  return PRESTIGE_LEVEL_SECONDS + PRESTIGE_LEVEL_SECONDS_STEP * math.max(0, (index or 1) - 1)
end

-- what surviving a level pays; `boss` for the zone's last level
function Prestige.level_bonus(zone, boss)
  return PRESTIGE_LEVEL_BONUS * Prestige.core_value(zone) * (boss and PRESTIGE_BOSS_LEVEL_BONUS_MULT or 1)
end

-- the furthest the player has ever got through a zone: the share of its
-- levels cleared, 0 to 1. It only opens the next zone and is shown.
function Prestige.best(zone)
  return Prestige.data().zones[zone] or 0
end

-- the furthest level of a zone a run has reached
function Prestige.best_level(zone)
  local length = Prestige.zone_length(zone)
  return math.min(length, math.floor(Prestige.best(zone) * length + 1e-6) + 1)
end

function Prestige.zone_cleared(zone) return Prestige.best(zone) >= 1 end
function Prestige.zone_unlocked(zone) return zone <= 1 or Prestige.zone_cleared(zone - 1) end

function Prestige.highest_unlocked()
  local zone = 1
  while Prestige.zone_cleared(zone) do zone = zone + 1 end
  return zone
end

-- nil when a run may start there, otherwise why not: 'locked'
function Prestige.enter_blocked(zone)
  if not Prestige.zone_unlocked(zone) then return 'locked' end
  return nil
end

-- A level is cleared: `run` is the state that holds the run (the
-- WorldManager), with zone, level (its place in the zone) and run_cores.
-- The zone's record moves on if this is further than ever, and the survival
-- bonus is paid, every time. State is saved.
function Prestige.level_cleared(run)
  local zone = run.zone or 1
  local length = Prestige.zone_length(zone)
  local level = run.level or 1
  if Prestige.is_debug(level) then
    return {zone = zone, level = level, length = length, zone_done = false, bonus = 0, run_total = run.run_cores or 0}
  end
  local zone_done = level >= length
  local fraction = math.max(0, math.min(1, level / length))
  local p = Prestige.data()
  if fraction > (p.zones[zone] or 0) then p.zones[zone] = fraction end
  run.reached = math.max(run.reached or 0, fraction)
  local bonus = Prestige.collect(run, Prestige.level_bonus(zone, zone_done))
  Prestige.save()
  return {zone = zone, level = level, length = length, zone_done = zone_done, bonus = bonus, run_total = run.run_cores or 0}
end

-- The run is over, by defeat or by clearing its zone. Its cores were paid as
-- it went; this counts it and keeps what the tree screen says about it. Safe
-- to call twice. Returns the cores the run gained.
function Prestige.bank_run(run)
  if not run or run.prestige_banked then return 0 end
  run.prestige_banked = true
  local p = Prestige.data()
  p.runs = p.runs + 1
  local zone = run.zone or 1
  if not Prestige.is_debug(run.level) then
    local length = Prestige.zone_length(zone)
    Prestige.last_run = {
      zone = zone,
      level = math.max(1, math.min(length, run.level or 1)),
      length = length,
      cleared = (run.reached or 0) >= 1,
      earned = run.run_cores or 0,
    }
  end
  Prestige.save()
  return run.run_cores or 0
end

-- ---------------------------------------------------------------- enemy scaling
local function wrap(name, mult)
  local original = _G[name]
  if type(original) ~= 'function' then return end
  _G[name] = function(level, base) return original(level, base) * mult() end
end

function Prestige.install_scaling()
  if Prestige.scaling_installed then return end
  Prestige.scaling_installed = true
  wrap('SCALED_ENEMY_HP', function() return Prestige.hp_mult() end)
  wrap('SCALED_BOSS_HP', function() return Prestige.hp_mult() end)
  wrap('SCALED_ENEMY_DAMAGE', function() return Prestige.dmg_mult() end)
  wrap('SCALED_BOSS_DAMAGE', function() return Prestige.dmg_mult() end)
end
Prestige.install_scaling()
