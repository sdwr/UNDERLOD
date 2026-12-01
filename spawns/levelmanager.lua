
-- The campaign is twenty levels; Stompy ends the first half and the Dragon
-- the second.
BOSS_BY_LEVEL = {[10] = 'stompy', [20] = 'dragon'}

function Is_Boss_Level(level)
  return BOSS_BY_LEVEL[level]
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
-- not reworked for the Archer and the core drops, or too close to a type a
-- level already uses (the brute to the tank, the orb to the pulsar; the
-- linker's beam does ~39 damage a second).

-- D: per-level spawn_director configs. setpoints = ideal alive count per slot.
-- A slot is 'swarmer' (the chasing swarm, kept at Prestige.swarm_cap: the
-- setpoint times PRESTIGE_SWARM_ALIVE.base times the wave's scale), any
-- enemy type by name (tank, small_archer, mortar, dart, ...: kept at
-- Prestige.wave_slot_cap: floor(setpoint * the wave's scale), refilled as
-- they die, and on a level's last ordinary wave at least one more than on
-- wave 1, so the last wave always has more special enemies; 1 gives 1, 1
-- and 2), or 'special' (a random type from special_pool, counted over that
-- pool). A fractional setpoint grows a slot over the three waves (1.6: 1, 1
-- and 2 alive; 2.6: 2, 2 and 3). A wave with more specials than its
-- opening (PRESTIGE_SPECIAL_OPENING: 3 on levels 1-10, 4 after) sends that
-- many at its start and the rest two every 3 s (SpawnManager:slot_allowance).
-- Other keys:
--   groups   - {type = n}: how many of a type come at once (default
--              Special_Cadence_Group_Size: roaches 2-3, linkers 2, others 1).
--   crossing - packs of swarmers: tight, slow bunches, bigger than the
--              swarm's clumps, under a cap of their own. mode 'cross' (the
--              default) walks a heading across the arena; mode 'chase'
--              tracks the party and never leaves. Crossing_Config in
--              spawnmanager.lua has the keys and defaults: mode, size, speed,
--              every, first, packs, reenter, aim, spread, along, across,
--              jitter, separation, chase_separation, width, edges.
-- A level's one-shot `specials` = {{type =, at = share of the wave's quota}}
-- come once a wave. Tuning falls back to the SPAWN_DIRECTOR_* globals:
-- fill_time, ramp = {from=, to=} (the debug arena; see
-- documentation/spawn_tuning.md). The README's "Levels" section has each
-- level's full rationale and arithmetic.
LEVEL_SPAWN_POOLS = {
  -- ------------------------------------------------ introductions, 1-5
  -- 1. The first level, on a fresh save with no points: loose swarmers,
  -- small archers and a tank, the three things everything after builds on.
  -- Swarmers (35 hp, three arrows, one core; 50 px/s, half the Archer's
  -- pace) chase and bite; the small archer (56 hp, five arrows, five cores)
  -- comes up on the stage away from the party and shoots the nearest troop
  -- every 3 s, stepping in between shots; the tank (77 hp, six arrows, five
  -- cores; 12 px/s) comes up and walks at the party and bumps. Kite the
  -- swarm, walk out to the archer, focus the tank. Wave 3 adds a second (the last wave has one more of each special).
  -- Alive: 4, 5, 5 swarmers; 1, 1, 2 small archers; 1, 1, 2 tanks.
  -- To the quota at 99 dps (three Archers, no points): wave 1 about 9
  -- kills, 440 effective hp, 4 s of shooting; wave 2 about 13 kills, 640
  -- hp, 6 s; wave 3 about 13 kills, 730 hp, 7 s.
  -- Coming in, at x1.3 enemy damage, through a troop's armour 25 (x0.8),
  -- against 3 x 125 hp: a small archer's bolt 13 (10.4), one every 3 s:
  -- 3.5 dps if every bolt lands (70 px/s, seen from 110 px or more, so most
  -- can be walked out of); a swarmer's bite 6.5 (5.2) every 0.5 s: 10.5 dps
  -- for each one on a troop; the tank's bump 20, then it stands 0.8 s and
  -- walks on at 12 px/s, so it lands only on a party that stands still.
  -- Wave 1 is 4 swarmers, an archer and the tank: about 15 s, perhaps 50-100
  -- of 375 hp lost (two or three bolts, a few bites). Wave 3 is 5 swarmers,
  -- two archers and two tanks: 7 dps of bolts if they land, two slow bodies
  -- to walk round (a bump is 20 only if the party stands), about 25 s:
  -- perhaps 175-275 lost, healed by the blast after each wave.
  [1] = {
    spawn_director = {
      setpoints = { swarmer = 12, small_archer = 1.6, tank = 1 },
    },
  },
  -- 2. The pulsar, with loose swarmers and a tank. It comes up on the stage
  -- (one alive at a time: a slot, refilled through its telegraph when
  -- killed) and stands where it rose, firing four shots at once along the
  -- compass every 2.5 s after a 0.8 s cast, cardinals then diagonals in turn
  -- (26 a shot, 20.8 through armour; 75 px/s; 14 x 5). Nothing is aimed:
  -- stand off its lines, then walk in on a diagonal while the cardinals fly.
  -- 268.8 hp (280 x 0.5 x 1.92), twenty-one arrows, ten cores, big to Giant
  -- slayer. The swarm keeps the party moving across the lines and the tank
  -- (level 1's) walks it into them. A slot rather than a one-shot special:
  -- the lesson is on the field the whole wave, and its ten cores make it
  -- the target worth walking to. Alive: 5, 6, 7 swarmers; 1, 1, 2 pulsars
  -- (two on the last wave, crossing their lines); 1, 1, 2 tanks.
  -- Wave 1 about 7 kills, 610 effective hp, 6 s at 99 dps; wave 2 about 11
  -- kills, 860 hp, 9 s; wave 3 about 11 kills, 1080 hp, 11 s.
  [2] = {
    spawn_director = {
      setpoints = { swarmer = 15, pulsar = 1, tank = 1 },
    },
  },
  -- 3. Chasing packs, small archers and a tank. The swarmer comes as tight,
  -- slow bunches (8-12; 25 px/s, half a loose swarmer's pace) that hunt the
  -- party and never leave, while small archers (1) shoot from where they
  -- rose and a tank (1) walks in: backing away from a pack walks into an
  -- archer's line, and walking out to an archer means going round a pack
  -- and the tank. No new enemy, a new form of one; the pulsar sits this out
  -- so the push and the poke are the lesson. Alive: packs of 8-12 (9-14,
  -- 11-16) every ~9 s while the whole pack fits, 18, 20, 23 pack members at
  -- most; 1, 1, 2 small archers; 1, 1, 2 tanks. Wave 1 about 14 kills, 570
  -- effective hp, 6 s at 99 dps; wave 2 about 20.5 kills, 810 hp, 8 s; wave
  -- 3 about 23 kills, 950 hp, 10 s.
  [3] = {
    spawn_director = {
      setpoints = { small_archer = 1.6, tank = 1 },
      crossing = { mode = 'chase', packs = 1.5, every = 9, first = 0.3 },
    },
  },
  -- 4. The laser: it comes up out of the ground at least 110 px from the
  -- party and stays where it rose, beaming down a line that locks 1.5 s
  -- before it fires. The swarm and tanks of level 1 press meanwhile; the
  -- lasers are the cores worth having and, unlike the archer, will never
  -- come to you. Waves: 4, 5, 5 swarmers; 1, 1, 2 tanks; 1, 1, 2 lasers.
  [4] = {
    spawn_director = {
      setpoints = { swarmer = 12, tank = 1.6, laser = 1.6 },
    },
  },
  -- 5. The mortar: it keeps its distance and lobs one to three shells round a troop
  -- every 6.5 s, each seen in flight and marked on the ground before it
  -- lands. A thin loose swarm keeps the party moving, which is the answer to
  -- the shells too, and a tank (1; 92 hp, seven arrows) walks the party
  -- into them. Waves: 4, 5 swarmers; 1, 1 mortars; 1, 1 tanks (about 7.5
  -- and 11.5 kills, 7 and 10 s at 99 dps). Wave 3 is the Great Mortar
  -- (PRESTIGE_MINIBOSS_WAVES), with only three loose swarmers: the shells
  -- are the fight, and the swarmers keep the party from standing.
  [5] = {
    spawn_director = {
      setpoints = { swarmer = 12, mortar = 1.6, tank = 1 },
    },
  },
  -- ------------------------------------------------ combinations, 6-9
  -- 6. Crossing packs, mortars (5) and small archers (3): no chasers. Packs
  -- (a swarmer form, no introduction) walk at where the party stands while
  -- mortars shell the ground under it, so holding the lane costs too, and
  -- archers that came up away from the party keep chipping: the cores are out there,
  -- across the lanes. One mortar fewer than the two-enemy version had, for
  -- the archers. Waves (x1.05 alive on this level, PRESTIGE_LEVEL_ALIVE):
  -- packs of 8-12 (10-13, 11-15; the sizes grow with the scale too) every
  -- ~6 s, 34/39/45 crossing at most (it was 33/37/43); 1, 1, 2 mortars; 1, 1, 2 small archers.
  [6] = {
    spawn_director = {
      setpoints = { mortar = 1.6, small_archer = 1.6 },
      crossing = { size = {8, 11}, every = 6, first = 0.3, packs = 3, aim = 'party' },
    },
  },
  -- 7. Crossing packs that come back, lasers (4) and a tank (1): intercept.
  -- Packs cross the middle and turn back at the far side until killed; a
  -- laser's line covers their lanes wherever it rose; a slow tank follows
  -- the party through the lanes, so standing in a gap to wait is not free.
  -- Step off the line, cut a pack, walk to the laser in a gap. The tank is
  -- cheap cores (five for nine arrows), so the quota fills no slower. Waves:
  -- packs of 7-10 (8-11, 9-13) every ~6 s, 29/34/39 crossing at most (x1.1
  -- alive on this level; it was 27/31/35); 1, 2, 2 lasers (1, 1, 2); 1, 1,
  -- 2 tanks.
  [7] = {
    spawn_director = {
      setpoints = { laser = 1.6, tank = 1 },
      crossing = { size = {6, 9}, every = 6, first = 0.3, packs = 3, reenter = true, aim = 'center' },
    },
  },
  -- 8. Chasing packs (1), lasers (4) and mortars (5): the slow mass pushes
  -- the party back, and backing away has to dodge both a laser's line and
  -- the shells. Waves (x1.15 alive on this level): packs as level 1 but of
  -- 9-14 (11-16, 12-18), 20/23/27 at most (18/20/23); 1, 2, 2 lasers; 1, 2, 2 mortars (each 1,
  -- 1, 2).
  [8] = {
    spawn_director = {
      setpoints = { laser = 1.6, mortar = 1.6 },
      crossing = { mode = 'chase', packs = 1.5, every = 9, first = 0.3 },
    },
  },
  -- 9. Before Stompy: everything that hurts from where it stands, with a
  -- swarm on top. The swarm presses (2), small archers come up away from
  -- the party and creep in (3), lasers stand off (4) and mortars shell (5), as Stompy's
  -- summons, rocks and volleys will. The hardest of 1-9: every cheap core
  -- (the archers) is also something shooting. Waves (x1.2 alive on this
  -- level): 6, 7, 8 swarmers (5, 6, 7); 1, 2, 2 small archers; 1, 2, 2
  -- lasers (each 1, 1, 2); 2, 3, 3 mortars (2, 2, 3).
  [9] = {
    spawn_director = {
      setpoints = { swarmer = 15, small_archer = 1.6, laser = 1.6, mortar = 2.3 },
    },
  },
  -- 10 is Stompy.
  -- ------------------------------------------------ introductions, 11-15
  -- 11. The splitter: a big body that bursts into three swarmers when it
  -- dies. A thin swarm (2) and a tank (1; 135 hp, eleven arrows) around it;
  -- pop it away from the party, not on top of it. Waves (x1.3 alive on this
  -- level): 5, 6, 7 swarmers (4, 5, 5); 2, 2, 3 splitters (1, 1, 2); 1, 1, 2
  -- tanks.
  [11] = {
    spawn_director = {
      setpoints = { swarmer = 12, splitter = 1.6, tank = 1 },
    },
  },
  -- 12. The dart: it locks onto the nearest troop, cuts through the swarm
  -- and explodes before it touches (no cores if it does). Cheap cores and
  -- the threat at once: shoot the darts first, while a tank (1; 135 hp)
  -- walks in. Waves (x1.35 alive on this level): 5, 6, 7 swarmers (4, 5,
  -- 5); 2, 2, 3 darts (1, 2, 2); 1, 1, 2 tanks.
  [12] = {
    spawn_director = {
      setpoints = { swarmer = 12, dart = 1.75, tank = 1 },
    },
  },
  -- 13. The arcspread: it walks to range and every 3 s looses four arcs in
  -- a ring (a quarter-turn apart, each an eighth of a circle wide) that grow
  -- outward at 40 px/s for 10 s, so about three rings are in the air from
  -- each arcspread, 120 px apart; a troop an arc touches takes 26 (21
  -- through armour). The answer is to stand in a gap as the ring passes,
  -- not to run from it. Tanks (1) come up and walk in to bump, so the gap
  -- has to be found while slow bodies close in. The third type is a thin
  -- swarm, as thin as a swarm gets (setpoint 6: PRESTIGE_SWARM_MIN's 3, 4 on
  -- wave 3): it was left out so the rings read, and three swarmers press
  -- without crowding them, where a small archer's bolts would be a second
  -- pattern of shots to read across the rings. The tanks are the cores
  -- (five for twelve arrows), the arcspread five for twenty-two. Waves (x1.4
  -- alive on this level): 3, 4, 4 tanks (2, 2, 3); 2, 2, 3 arcspreads (1,
  -- 1, 2), so about six rings in the air; 3, 3, 4 swarmers. Wave 1: about 6
  -- kills, 1060 effective hp, 11 s at 99 dps; wave 3: about 11 kills, 1850,
  -- 19 s.
  [13] = {
    spawn_director = {
      setpoints = { tank = 2.6, arcspread = 1.6, swarmer = 6 },
    },
  },
  -- 14. The roach: pairs that shoot bolts at 80 px, just inside the
  -- Archer's 95, and walk slower than it; tanks (1) fill the field and a
  -- thin swarm (setpoint 6: 3, 3, 4) presses. Shoot from the edge of their
  -- range and keep moving. Waves (x1.45 alive on this level): 3, 4, 4
  -- roaches (in pairs; 2, 2, 3); 2, 2, 3 tanks (1, 1, 2); 3, 3, 4 swarmers.
  [14] = {
    spawn_director = {
      setpoints = { roach = 2.6, tank = 1.6, swarmer = 6 },
      groups = { roach = 2 },
    },
  },
  -- 15. The sprayer: a body that stands where it rose and never stops
  -- shooting, a small projectile every 0.35 s at a random angle (65 px/s, 21
  -- a hit). Nothing is aimed: the stream is densest beside it and thins with
  -- distance, so the answer is to keep away from it and watch the gaps. The
  -- chasing packs of level 3 push the party back, and backing away has to
  -- find a gap in two streams while the packs close and a tank (1; 154 hp)
  -- walks in: the push and the hazard together. Waves (x1.5 alive on this
  -- level): packs as level 3 but of 12-18 (14-21), 27/31 at most; 2, 2
  -- sprayers; 1, 1 tanks. Wave 3 is the Great Sprayer
  -- (PRESTIGE_MINIBOSS_WAVES: two streams, larger shots), with only three
  -- loose swarmers: no packs, so the fight is keeping a distance and reading
  -- its stream while shooting it.
  [15] = {
    spawn_director = {
      setpoints = { sprayer = 1.6, tank = 1 },
      crossing = { mode = 'chase', packs = 1.5, every = 9, first = 0.3 },
    },
  },
  -- ------------------------------------------------ combinations, 16-19
  -- 16. Darts (12) and a splitter (11) in a thin swarm: two priority
  -- targets, one to shoot first and one to shoot away from the party.
  -- Waves (x1.55 alive on this level): 6, 7, 8 swarmers (4, 5, 5); 2, 3, 3
  -- darts (1, 2, 2); 1, 1, 2 splitters (a splitter).
  [16] = {
    spawn_director = {
      setpoints = { swarmer = 12, dart = 1.75, splitter = 1 },
    },
  },
  -- 17. Roaches (14), sprayers (15) and a tank (1), no swarmers: the sprayers
  -- stand where they rose, the rest walk close, all slower than the Archer. The
  -- roaches' bolts reach 80 px, the sprayers' streams fill the space round
  -- them, the tank bumps: kite in wide circles through the thin parts of the
  -- streams; never hold ground. The tank is the cheap cores (five for fourteen
  -- arrows). Waves (x1.6 alive on this level): 3, 3, 4 roaches (in pairs;
  -- 2, 2, 2); 2, 2, 3 sprayers (1, 1, 2); 1, 1, 2 tanks (a tank).
  [17] = {
    spawn_director = {
      setpoints = { roach = 2, sprayer = 1.6, tank = 1 },
      groups = { roach = 2 },
    },
  },
  -- 18. An arcspread (13), darts (12) and re-entering crossing packs (as on
  -- 7): rings and lanes. Cut the packs' path while slipping between the
  -- arcs, and shoot the dart that comes through the pack. One arcspread on
  -- waves 1 and 2 (its rings every 3 s, about three in the air, are enough
  -- over the crossing swarmers), two on the last wave, as every level's
  -- last wave has one more of each special: that wave is the one with
  -- little gap to stand in. Waves (x1.65 alive on this level): packs of
  -- 10-15 (11-17, 13-20) every ~6 s, 44/51/58 crossing at most (27/31/35);
  -- 1, 1, 2 arcspreads; 2, 3, 3 darts (1, 1, 2). Wave 1: about 16 kills,
  -- 1510 effective hp, 15 s at 99 dps; wave 3: about 27 kills, 2690, 27 s.
  [18] = {
    spawn_director = {
      -- (0.61: one arcspread on waves 1 and 2 with the level's x1.65: 0.61
      -- x 1.65 = 1.01, x 1.3225 on wave 3 = 1.33, raised to 2 there by the
      -- last-wave rule, Prestige.wave_slot_cap)
      setpoints = { arcspread = 0.61, dart = 1.6 },
      crossing = { size = {6, 9}, every = 6, first = 0.3, packs = 3, reenter = true, aim = 'center' },
    },
  },
  -- 19. Before the Dragon: the field is the danger. A swarm (2) pushes the
  -- party into roach range (14) and through the sprayers' streams (15) while
  -- mortars (5) shell where it stands, as the Dragon's breath and walls
  -- will. Waves (x1.7 alive on this level): 7, 8, 9 swarmers (4, 5, 5); 3,
  -- 3, 4 roaches (in pairs; 2, 2, 2); 2, 3, 3 sprayers (1, 1, 2); 2, 3, 3
  -- mortars (1, 1, 2).
  [19] = {
    spawn_director = {
      setpoints = { swarmer = 12, roach = 2, sprayer = 1.6, mortar = 1.6 },
      groups = { roach = 2 },
    },
  },
  -- 20 is the Dragon.
}

-- What each introduction level brings that no earlier level had, by the
-- names Level_Uses gives. Level 1 brings two (its packs and the tank); the
-- others one each. Every other level uses only what came before it, and
-- every combination level at least three types (Level_Type_Count);
-- tests/level_design.lua checks all three.
LEVEL_INTRODUCES = {
  [1] = {'swarmer', 'small_archer', 'tank'},
  [2] = {'pulsar'},
  [3] = {'swarmer_pack'},
  [4] = {'laser'},
  [5] = {'mortar'},
  [11] = {'splitter'},
  [12] = {'dart'},
  [13] = {'arcspread'},
  [14] = {'roach'},
  [15] = {'sprayer'},
}

-- Forms of the swarmer that need no introduction: known once any of the
-- listed forms has been met.
LEVEL_KNOWN_FORMS = {
  crossing_pack = {'swarmer', 'swarmer_pack'},
}

-- The swarmer's forms count as one type between them.
LEVEL_SWARM_FORMS = {swarmer = true, swarmer_pack = true, crossing_pack = true}

-- How many enemy types a level config sends: loose swarmers and packs of
-- either kind together count as one; every other type as one.
function Level_Type_Count(cfg)
  local n, swarm = 0, false
  for key in pairs(Level_Uses(cfg)) do
    if LEVEL_SWARM_FORMS[key] then swarm = true else n = n + 1 end
  end
  return n + (swarm and 1 or 0)
end

-- What a level config sends, as a set of names: its slots (a 'special'
-- slot by its pool), 'swarmer_pack' for chasing packs and 'crossing_pack'
-- for crossing ones, and its one-shot specials.
function Level_Uses(cfg)
  local out = {}
  if not cfg then return out end
  local d = cfg.spawn_director or {}
  for slot in pairs(d.setpoints or {}) do
    if slot ~= 'special' then out[slot] = true end
  end
  for _, t in ipairs(d.special_pool or cfg.special_pool or {}) do out[t] = true end
  if d.crossing then out[d.crossing.mode == 'chase' and 'swarmer_pack' or 'crossing_pack'] = true end
  for _, s in ipairs(cfg.specials or {}) do out[s.type] = true end
  return out
end

-- Benched levels: designs no level plays now, kept so they are not lost.
-- The hive needs two enemies the campaign never introduces (the slime and
-- the spawner); the archer wall one (the pulsar: its small archers are
-- introduced on 3). To play one, give it a level number in
-- LEVEL_SPAWN_POOLS (the number sets its enemies' hp) after levels that
-- introduce what it sends.
BENCHED_LEVEL_POOLS = {
  -- The swarm, slimes and a spawner. A hatchery comes up and parks once a
  -- wave and hatches brood while the swarm presses and slimes cross leaving
  -- poison. Waves: 7, 8, 9 swarmers (brood count among them); 1, 1, 2
  -- slimes; a spawner at 25% of each quota.
  hive = {
    spawn_director = {
      setpoints = { swarmer = 21, slime = 1.6 },
    },
    specials = {
      {type = 'spawner', at = 0.25},
    },
  },
  -- Small archers and a pulsar behind a thin swarm (levels 1 and 2 bring
  -- these apart). Small archers come up
  -- away from the party and creep in between shots; a pulsar parks once a wave and
  -- fires compass volleys. Waves: 4, 5, 5 swarmers; 1, 2, 2 archers; a
  -- pulsar at 40% of each quota.
  archer_wall = {
    spawn_director = {
      setpoints = { swarmer = 12, small_archer = 1.75 },
    },
    specials = {
      {type = 'pulsar', at = 0.4},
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
  'splitter', 'pulse_walker', 'drone_carrier', 'linker', 'dart', 'sprayer',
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

-- Per-level pacing (the debug arena's kill quota and the old gold numbers;
-- a wave of a campaign level ends on its core quota instead).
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
