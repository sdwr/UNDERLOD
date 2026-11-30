
function Is_Boss_Level(level)
  if level == 6 then
    return 'stompy'
  elseif level == 11 then
    return 'dragon'
  elseif level == 16 then
    return 'heigan'
  else
    return nil
  end
end

-- Per-level spawn config. Campaign levels use spawn_director and one-shot
-- `specials` (below). The SpawnManager still honours the older keys, used by
-- no level now:
--   basic        - the continuous swarmer clump filler (+ optional tank
--                  substitution via replace_type/replace_every).
--   special_pool - a flat list of special enemy types. The SpawnManager draws
--                  one at random each time the dynamic cadence fires (see
--                  SPECIAL_CADENCE_* in game_constants). Per-type group sizes
--                  are handled centrally by Special_Cadence_Group_Size (roach
--                  in 2-3s, linker as a tethered pair, everything else single).
-- Boss levels are handled separately and have no entry here.

-- BENCHED: no level uses these; the debug arena still spawns one of each.
-- 'snakearrow', 'cleaver', 'brute', 'orb', 'boomerang', 'plasma',
-- 'drone_carrier', 'linker' and the older specials (burst, turret, ...):
-- not reworked for the Marine and the core drops, or too close to a type a
-- level already uses (the brute to the tank, the orb to the pulsar; the
-- linker's beam does ~39 damage a second to a 45 hp Marine).

-- D: per-level spawn_director configs. setpoints = ideal alive count per slot.
-- A slot is 'swarmer' (the chasing swarm, kept at Prestige.swarm_cap: the
-- setpoint times PRESTIGE_SWARM_ALIVE.base times the wave's scale), any
-- enemy type by name (tank, small_archer, mortar, dart, ...: kept at
-- Prestige.slot_cap, floor(setpoint * the wave's scale), refilled as they
-- die), or 'special' (a random type from special_pool, counted over that
-- pool). A fractional setpoint grows a slot over the three waves (1.6: 1, 1
-- and 2 alive; 2.6: 2, 2 and 3). Other keys:
--   groups   - {type = n}: how many of a type come at once (default
--              Special_Cadence_Group_Size: roaches 2-3, linkers 2, others 1).
--   crossing - packs of swarmers that cross the arena on a heading instead
--              of chasing (Crossing_Config in spawnmanager.lua for the keys
--              and defaults: size, every, first, packs, reenter, aim,
--              spread, spacing, width, edges).
-- A level's one-shot `specials` = {{type =, at = share of the wave's quota}}
-- come once a wave. Tuning falls back to the SPAWN_DIRECTOR_* globals:
-- fill_time, ramp = {from=, to=} (the debug arena; see
-- documentation/spawn_tuning.md). The README's "Levels" section has each
-- level's full rationale and arithmetic.
LEVEL_SPAWN_POOLS = {
  -- Place 1. Chasers and one slow, armoured body: learn to kite, focus fire
  -- and walk over the cores. Waves: 5, 6, 7 swarmers and a tank.
  [1] = {
    spawn_director = {
      setpoints = { swarmer = 15, tank = 1 },
    },
  },
  -- Place 2. Ranged pressure behind a thin swarm: small archers post up at
  -- the edges and creep in between shots, and a pulsar parks once a wave and
  -- fires compass volleys. Pick targets (an archer is five cores for six
  -- shots) and step between the pulsar's lines. Waves: 4, 5, 5 swarmers; 1,
  -- 2, 2 archers; a pulsar at 40% of each quota.
  [2] = {
    spawn_director = {
      setpoints = { swarmer = 12, small_archer = 1.75 },
    },
    specials = {
      {type = 'pulsar', at = 0.4},
    },
  },
  -- Place 3. No chasers: packs of swarmers stampede across the arena at
  -- where the party stands (dodge them, or hold the lane and mow them
  -- head-on before they arrive), while mortars shell the ground under the
  -- party, so standing still in the lane costs too. Waves: packs of 5-7
  -- (6-8, 7-9) every ~6 s, 14/16/18 crossing alive at most; 1, 1, 2 mortars.
  [3] = {
    spawn_director = {
      setpoints = { mortar = 1.6 },
      crossing = { size = {5, 7}, every = 6, first = 2, packs = 2, aim = 'party' },
    },
  },
  -- Place 4. Priority targets inside a swarm: darts cut straight through
  -- the swarm faster than the party moves and blow up on it, and splitters
  -- burst into three more swarmers. Shoot the darts first, pop splitters
  -- away from the party. Waves: 6, 7, 8 swarmers; 1, 1, 2 darts; 1, 1, 2
  -- splitters.
  [4] = {
    spawn_director = {
      setpoints = { swarmer = 18, dart = 1.6, splitter = 1.6 },
    },
  },
  -- 5 is not played; 6 is the Stompy boss.
  [5] = {
    spawn_director = {
      setpoints = { swarmer = 22, tank = 2, small_archer = 2 },
    },
  },
  -- Place 6, the first no-swarmer level (opens with place 2). Slow tanks
  -- walk in to bump the party while snipers aim a telegraphed line from
  -- anywhere on the map: keep moving (the sniper) without backing into a
  -- tank, and spend the shots on tanks (five cores for 11 shots).
  -- Waves: 2, 2, 3 tanks; 1, 1, 2 snipers.
  [7] = {
    spawn_director = {
      setpoints = { tank = 2.6, sniper = 1.6 },
    },
  },
  -- Place 7. Intercept: packs cross the middle and turn back at the far
  -- side until killed, so the party has to cut across their lane, while
  -- lasers lock a beam onto a troop and fire it 1.5 s later: step off the
  -- line, then back into the pack's path. Waves: packs of 4-6 (5-7, 5-8)
  -- every ~8 s, 12/13/15 crossing alive at most; 1, 1, 2 lasers.
  [8] = {
    spawn_director = {
      setpoints = { laser = 1.6 },
      crossing = { size = {4, 6}, every = 8, first = 2, packs = 2, reenter = true, aim = 'center' },
    },
  },
  -- Place 8, no swarmers. Both enemies want to be close: roach pairs shoot
  -- at 80 px and pulse walkers burst 55 px around themselves, and both are
  -- slower than the Marine, whose range is 159. Kite: never hold ground.
  -- Waves: 2, 2, 3 roaches (in pairs); 1, 1, 2 pulse walkers.
  [9] = {
    spawn_director = {
      setpoints = { roach = 2.6, pulse_walker = 1.6 },
      groups = { roach = 2 },
    },
  },
  -- Place 9, before the Dragon. A hatchery parks at an edge once a wave and
  -- hatches brood while the swarm presses and slimes cross the arena leaving
  -- poison: push through to the spawner or farm its brood, without being
  -- pinned in the pools. Waves: 7, 8, 9 swarmers (brood count among them);
  -- 1, 1, 2 slimes; a spawner at 25% of each quota.
  [10] = {
    spawn_director = {
      setpoints = { swarmer = 21, slime = 1.6 },
    },
    specials = {
      {type = 'spawner', at = 0.25},
    },
  },
}

-- Per-type spawn group size for the dynamic cadence. Each group member counts
-- toward the cadence's "specials on screen" increment.
function Special_Cadence_Group_Size(enemy_type)
  if enemy_type == 'roach' then return random:int(2, 3) end
  -- Linkers spawn as a tethered pair so the beam has two endpoints.
  if enemy_type == 'linker' then return 2 end
  return 1
end

local function get_spawn_config_for_level(level)
  if LEVEL_SPAWN_POOLS[level] then return LEVEL_SPAWN_POOLS[level] end
  -- Pick the highest defined level <= this one as a fallback so later levels
  -- aren't empty if they haven't been authored yet.
  local best = nil
  for i = 1, level do
    if LEVEL_SPAWN_POOLS[i] then best = LEVEL_SPAWN_POOLS[i] end
  end
  return best or LEVEL_SPAWN_POOLS[1]
end

-- Debug arena: a non-shipping level for inspecting every special enemy in
-- isolation. Reachable via the "debug" button on the main menu. Nothing spawns
-- on a timer; instead the player presses DEBUG_SPAWN_KEY to spawn the next
-- enemy in a randomized "one of each special" queue, one at a time, with an
-- on-screen prompt telling them which key to press and what spawns next.
DEBUG_LEVEL_NUMBER = 30
DEBUG_SPAWN_KEY = 'f5'

local DEBUG_SPECIAL_TYPES = {
  -- Roughly the order of appearance in the normal campaign, then the
  -- unused-but-functional specials, then the four custom additions.
  'slime', 'roach', 'sniper', 'brute', 'orb', 'cleaver', 'snakearrow', 'mortar',
  'bomb', 'selfburst', 'burst', 'arcspread', 'aim_spread',
  'singlemortar', 'line_mortar', 'boomerang', 'plasma',
  'archer', 'goblin_archer', 'big_goblin_archer',
  'firewall_caster', 'turret', 'shooter', 'spawner', 'tank', 'pulsar',
  -- Custom specials added in this pass:
  'splitter', 'pulse_walker', 'drone_carrier', 'linker', 'dart',
}

function Build_Debug_Level_Entry()
  local queue = {}
  local total_power = 0
  -- One of each special, in a random order each run (shuffle a copy so the
  -- source list keeps its documented ordering). These are spawned manually,
  -- one queue entry per DEBUG_SPAWN_KEY press, rather than on timers.
  local spawn_order = table.shuffle(table.copy(DEBUG_SPECIAL_TYPES))
  for _, t in ipairs(spawn_order) do
    local count = 1
    if t == 'linker' then
      -- Linkers pair up at spawn time; deploy two so the tether is visible.
      count = 2
    end
    table.insert(queue, {type = t, count = count})

    -- Tally the round_power this entry contributes when its members die.
    -- kill_quota = sum across the queue so the level only completes once the
    -- player has actually spawned and cleared every special.
    total_power = total_power + (enemy_to_round_power[t] or 0) * count
    if t == 'splitter' then
      -- Splitter bursts into 3 swarmers on death — include their power so
      -- the quota only completes after the splits are cleared too.
      total_power = total_power + 3 * (enemy_to_round_power['swarmer'] or 0)
    end
  end

  return {
    level = DEBUG_LEVEL_NUMBER,
    -- round_power is the divisor for gold-per-kill (each kill grants its
    -- enemy_to_round_power as a fraction of this total). Match it to the
    -- kill_quota so gold-per-kill curves like a normal level.
    round_power = total_power,
    color = grey[0],
    environmental_hazards = {},
    -- No auto pools: the SpawnManager spawns straight from debug_spawn_queue
    -- on key press instead, so the arena stays empty until the player acts.
    spawn_config = {specials = {}},
    debug_spawn_queue = queue,
    -- Quota = exact sum of every expected enemy's round_power, so the
    -- progress bar fills naturally as the player clears the field and the
    -- level only completes when the last expected enemy is dead.
    kill_quota = total_power,
    waves_power = {total_power},
  }
end

-- Per-level pacing, one row per non-boss level (6/11/16/21/25 are bosses).
-- round_power: gold-per-kill denominator — each kill grants its
--   enemy_to_round_power as a fraction of this total.
-- kill_quota: level-completion gate — cumulative killed round_power needed
--   to clear the level.
LEVEL_PACING = {
  [1]  = { round_power = 900,  kill_quota = 1020 },
  [2]  = { round_power = 1100, kill_quota = 1020 },
  [3]  = { round_power = 1300, kill_quota = 1020 },
  [4]  = { round_power = 1600, kill_quota = 1620 },
  [5]  = { round_power = 1800, kill_quota = 1930 },
  [7]  = { round_power = 2200, kill_quota = 2610 },
  [8]  = { round_power = 2400, kill_quota = 2970 },
  [9]  = { round_power = 2600, kill_quota = 3370 },
  [10] = { round_power = 2800, kill_quota = 3790 },
}
-- Fallback for any level past the authored rows.
LEVEL_PACING_DEFAULT = { round_power = 2800, kill_quota = 3790 }

function Build_Level_List(max_level)
  local level_list = {}
  for i = 1, max_level do
      level_list[i] = {level = i, round_power = 0, color = grey[0], environmental_hazards = {}}
  end
  -- Inject the debug entry so WorldManager can index level_list[DEBUG_LEVEL_NUMBER]
  -- when the run is started via Start_Debug_Run. Harmless for normal play (the
  -- level_map only iterates 1..NUMBER_OF_ROUNDS).
  level_list[DEBUG_LEVEL_NUMBER] = Build_Debug_Level_Entry()

  for i = 1, max_level do
    if Is_Boss_Level(i) then
      level_list[i].boss = Is_Boss_Level(i)
      level_list[i].color = black[0]
      level_list[i].round_power = BOSS_ROUND_POWER

    else
      level_list[i].spawn_config = get_spawn_config_for_level(i)

      if LEVEL_TO_PERKS[i] then
        level_list[i].color = orange[5]
      end

      local environmental_hazards = Decide_on_Environmental_Hazards(i)
      level_list[i].environmental_hazards = environmental_hazards

      local pacing = LEVEL_PACING[i] or LEVEL_PACING_DEFAULT
      level_list[i].round_power = pacing.round_power
      level_list[i].kill_quota = pacing.kill_quota
      level_list[i].waves_power = {pacing.kill_quota}
    end
  end

  return level_list
end

function Decide_on_Environmental_Hazards(level)
  if level % 4 == 0 then
    return {type = 'laser', level = level / 4}
  else
    return {}
  end
end
