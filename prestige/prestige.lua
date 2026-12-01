-- Prestige: the level list, the tree, and the waves of a level.
-- The game is a list of levels, each opened by clearing the one before. A
-- run is one level. It starts on the level list (level_list_screen.lua),
-- where the save's tree is bought with points earned as XP (cores picked
-- up, kills of minibosses and bosses, clears), every node a point; what is
-- held is what the level is played with. Then the level:
-- PRESTIGE_LEVEL_WAVES waves in one arena, one after another with no stop
-- (a boss level is one wave, the boss fight). Killed enemies drop cores; a
-- wave ends when the party has picked up its quota of them, with a blast
-- that wipes the field and brings the party back to full. Each wave has a
-- few more enemies alive at once than the one before. Dying ends the run;
-- clearing the last wave clears the level and opens the next. Kept between
-- runs: which levels are cleared, the XP and the tree.

Prestige = {}

-- ---------------------------------------------------------------- tuning
-- The level grid: twenty levels in four rows of five. A level's place is
-- its number (Prestige.level_number), the key of its LEVEL_SPAWN_POOLS entry
-- and what sets its enemies' hp (ENEMY_SCALE_BY_LEVEL). Rows 1 and 3
-- introduce enemies (LEVEL_INTRODUCES), rows 2 and 4 combine them and end
-- with a boss (10 Stompy, 20 the Dragon: Is_Boss_Level).
PRESTIGE_LEVEL_ROWS = {{1, 2, 3, 4, 5}, {6, 7, 8, 9, 10}, {11, 12, 13, 14, 15}, {16, 17, 18, 19, 20}}
-- every level played, by place
PRESTIGE_LEVELS = {}
for _, row in ipairs(PRESTIGE_LEVEL_ROWS) do
  for _, level in ipairs(row) do table.insert(PRESTIGE_LEVELS, level) end
end
-- Which place must be cleared to open a place: one chain, each level opening
-- the next; place 1 is open from the start.
PRESTIGE_LEVEL_UNLOCK = {}
for place = 2, #PRESTIGE_LEVELS do PRESTIGE_LEVEL_UNLOCK[place] = place - 1 end
-- The layout cleared levels are saved under. A save from the ten-level
-- layout (no number) keeps only its levels 1-3, which are the same levels
-- in the same places (PRESTIGE_OLD_SAVE_KEEP); the rest are dropped, as is
-- its saved run.
PRESTIGE_SAVE_LAYOUT = 2
-- Every level open from the start, whatever has been cleared (for trying
-- levels out). false puts the unlock chain back: each level opened by
-- clearing the one before. Clears, first-clear bonuses and XP are
-- unaffected either way.
PRESTIGE_ALL_LEVELS_OPEN = true
PRESTIGE_OLD_SAVE_KEEP = {1, 2, 3}
-- Waves in a level. A boss level is one wave.
PRESTIGE_LEVEL_WAVES = 3
-- Miniboss waves, by level: on that wave a miniboss comes, and the wave is
-- won by killing it, not by collecting cores (no quota, no cores drop). type
-- is an enemy_to_class type of the miniboss class (enemies/miniboss/); name
-- is what the HUD and the level list call it. escort replaces the level's
-- spawning for that wave: director setpoints, each the number alive, as
-- written (not grown by the wave's scale, no floor), refilled as they die;
-- no packs, no other slots, no one-shot specials. escort = {} is the
-- miniboss alone; with no escort, PRESTIGE_MINIBOSS_ESCORT.
PRESTIGE_MINIBOSS_ESCORT = {swarmer = 3}
PRESTIGE_MINIBOSS_WAVES = {
  [5] = {wave = 3, type = 'great_mortar', name = 'Great Mortar', xp_cores = 70},
  [15] = {wave = 3, type = 'great_sprayer', name = 'Great Sprayer', xp_cores = 100},
}
-- levels with a number of waves of their own, e.g. {[4] = 5}
PRESTIGE_LEVEL_WAVES_BY_LEVEL = {}
-- Points: one tree for the whole save (state.prestige.tree), bought with
-- points earned slowly as XP. Each point is one XP bar; bar n costs
-- PRESTIGE_XP_BAR.first + PRESTIGE_XP_BAR.step x (n - 1): 40, 110, 180,
-- 250 ... (so n points need 40n + 35n(n - 1) XP in all: 1 point 40, 3
-- points 330, 5 points 900, 8 points 2280, 10 points 3550, 16 points 9040).
-- XP comes from:
--   cores: every core picked up during a level, its value times the level's
--     XP multiplier, at once, win or lose (Prestige.core_collected). Cores
--     still on the floor when a wave's blast goes out pay nothing.
--   a miniboss or a boss: it drops no cores, so its kill pays its worth: a
--     miniboss its entry's xp_cores (the Great Mortar 70, the Great Sprayer
--     100); a boss PRESTIGE_XP_BOSS cores, a whole level's worth (a boss
--     level is the whole level).
--   clearing a level: PRESTIGE_XP_CLEAR cores' worth every time, and
--     PRESTIGE_XP_FIRST_CLEAR more the first time.
-- All of it times the level's multiplier: PRESTIGE_XP_MULT.first on level
-- 1, PRESTIGE_XP_MULT.per_place more for each place after (1.0 to 2.14).
-- The debug arena pays nothing.
--
-- The pace (worked out in tests/prestige_tree.lua, which prints the table).
-- A three-wave level is its quotas (Prestige.level_cores): 20 + 28 + 36 =
-- 84 cores; levels 5 and 15 are their first two quotas (48) and the
-- miniboss's 70 or 100 (118, 148); a boss level is the boss's 84. A clean
-- clear of level L pays (cores + 10 + 20) x mult(L): 114 on level 1, 237
-- on level 19. Against the old fresh-tree points (3, 3, 4, 4, 6 ... 15, 16):
--   a player who clears every level on the first try comes to level 2 with
--     1.7 points, level 5 with 3.7, level 10 with 6.1, level 20 with 9.9
--     (about half the old table early on, two thirds of it late);
--   one who needs three tries a level (two lost tries picking up half the
--     level's cores each, nothing from a lost boss fight) comes with 2.3,
--     4.9, 7.9 and 12.7 (about the old table early on, four fifths of it
--     late).
-- The two cannot both be met exactly: three tries pay at most twice a
-- clean clear's cores, and with bars that rise twice the XP buys less than
-- twice the points; these numbers split the difference.
-- Level 1 is played with no points at all on a fresh save; a lost try that
-- picked up 40 cores (wave 1's 20 and most of wave 2's 28) fills the first
-- bar, so the second try has a point. Cores still on the floor when a
-- wave's blast goes out are lost: the last few kills' cores, unless the
-- party walks over them first (a few cores a wave).
PRESTIGE_XP_MULT = {first = 1, per_place = 0.06}
PRESTIGE_XP_CLEAR = 10
PRESTIGE_XP_FIRST_CLEAR = 20
PRESTIGE_XP_BOSS = 84
PRESTIGE_XP_BAR = {first = 40, step = 70}
-- What every node costs, in points. The Archer is free.
PRESTIGE_NODE_PRICE = 1
-- Enemy hp, times what the authored curve (SCALED_ENEMY_HP) gives: this on a
-- level's first wave, and this many times more at each wave after. A boss
-- level's one wave has its own number. 1: a level-1 swarmer has the
-- Zergling's hp (SC2 in combat_stats.lua).
PRESTIGE_WAVE_HP = 1
PRESTIGE_WAVE_HP_GROWTH = 1
PRESTIGE_BOSS_LEVEL_HP = 1.5
-- What a boss summons on its level (Stompy's hunter swarmers, the Dragon's)
-- has this times its authored hp: the boss's 1.5 is the boss's alone.
PRESTIGE_BOSS_SUMMON_HP = 1
-- Enemy damage, times the authored curve.
PRESTIGE_ENEMY_DAMAGE = 1.3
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
-- The pickup sound tells how near the wave's quota is. Its pitch goes from
-- the first with none of the quota collected to the second as it is met
-- (0.7 to 2.4: nearly two octaves), it gets louder (volume), and a second,
-- thinner copy an octave up fades in over it (bright: its volume), so the
-- last few cores ring.
PRESTIGE_PICKUP_PITCH = {from = 0.7, to = 2.4}
PRESTIGE_PICKUP_VOLUME = {from = 0.14, to = 0.26}
PRESTIGE_PICKUP_BRIGHT = {from = 0, to = 0.16, pitch = 2}
-- Each wave of a level has this many times the enemies alive at once of the
-- wave before (Prestige.wave_scale). The number alive stays the same while
-- a wave is fought.
PRESTIGE_WAVE_GROWTH = 1.15
-- Later levels have more alive at once: every count of enemies alive (the
-- loose swarm, the director's slots, the crossing and chasing packs) is
-- multiplied by 1 on levels 1 to `from` (the first introductions stay as
-- they were tuned), then `step` more a level: x1.2 on level 9, x1.5 on 15,
-- x1.7 on 19 (Prestige.level_alive). It is part of the wave's scale
-- (Prestige.wave_scale), so a slot gains a body only when its scaled
-- setpoint reaches the next whole one. Not on a miniboss wave's escort (its
-- numbers are the numbers alive), boss levels or the debug arena; and
-- PRESTIGE_MAX_ALIVE still caps it all. Quotas stay as they are: more alive
-- makes the cores come faster, not more of them.
PRESTIGE_LEVEL_ALIVE = {from = 5, step = 0.05}
-- Swarmers alive at once: the level's authored swarm (its spawn_director
-- setpoint) times base times the wave's scale, never fewer than
-- PRESTIGE_SWARM_MIN.
-- New ones come in clumps (SWARMER_GROUP_MIX) whenever there is room, this
-- many seconds apart at the fastest.
-- 0.33: 5 swarmers on level 1's first wave (setpoint 15) against three
-- Archers, then 6, then 7.
PRESTIGE_SWARM_ALIVE = {base = 0.33}
PRESTIGE_SWARM_MIN = 3
PRESTIGE_SWARM_SPAWN_GAP = 0.5
-- The director's other slots (tanks, small archers, specials) may have
-- floor(setpoint * the wave's scale) alive.
-- No more than this many enemies alive at once.
PRESTIGE_MAX_ALIVE = 70
-- A wave's specials (every slot but the swarm, at their caps for the wave)
-- do not all come up at its start: at most `early` of them on levels 1 to
-- `from` - 1, `late` from level `from` on (Prestige.special_opening), the
-- rest PRESTIGE_SPECIAL_BATCH at a time every PRESTIGE_SPECIAL_STAGGER
-- seconds after (Prestige.special_released), spread over the types
-- (SpawnManager:special_plan). Refills after a death are not held back.
PRESTIGE_SPECIAL_OPENING = {early = 3, late = 4, from = 11}
PRESTIGE_SPECIAL_STAGGER = 3
PRESTIGE_SPECIAL_BATCH = 2
-- Special enemies (tanks, the small archer, the pulsar and the rest) have
-- this share of the hp they would otherwise have.
PRESTIGE_SPECIAL_HP = 0.5
-- The end-of-wave blast: its ring takes this long to cross the screen, and
-- the next wave's enemies come this long after it.
PRESTIGE_BLAST_SECONDS = 0.6
PRESTIGE_WAVE_START_DELAY = 0.4
-- How long a cleared level stays on screen before the level list opens.
PRESTIGE_WAVE_END_DELAY = 1.5
PRESTIGE_MAX_PARTY = 3

-- What the tree's nodes give. Every node costs a point and is worth about a
-- fifth more of something in the situation it is for, so that level 1's
-- three points are a real choice and no node is a must-buy. The arithmetic
-- below is for the three Archer troops: an arrow of 16.5 every 0.5 s each
-- (99 dps); a level-1 swarmer has 35 hp and no armour (three arrows); a
-- tank 56 hp and armour 25, so an arrow does 13.2 to it (five arrows); a
-- laser or a mortar 196 (fifteen arrows); minibosses about 1000 to 3500,
-- bosses 3528 and 9450.
--
-- Set pieces: these replace the set bonuses in items/items_v2.lua when the
-- game loads (Prestige.install_tuning). An amount is what that piece adds
-- on its own; pieces add up.
PRESTIGE_SET_PIECES = {
  -- Power (not on the tree: its damage beads are fillers now,
  -- PRESTIGE_FILLER; kept so the set reads right if a node uses it again)
  damage = {stat = 'dmg', amounts = {0.2, 0.2, 0.2}, percent = true, text = '+%d%% damage'},
  -- Precision: a crit is double damage, so 20% is 1.2 times the damage on
  -- average, against anything. A swarmer dies to two arrows when one of them
  -- crits (36% of the time): 2.64 arrows, not 3.
  crit = {stat = 'crit_chance', amounts = {0.2, 0.3, 0.5}, percent = true, text = '+%d%% chance of a critical hit: double damage'},
  -- (Heft and Inferno are not on the tree; their numbers are kept so the
  -- sets read right if a node uses them again.)
  heft = {stat = 'flat_dmg', amounts = {8, 12, 20}, text = '+%d damage on every hit'},
  -- A fire hit only lights a burn: its damage dealt over BURN_DURATION, never
  -- stacking, the strongest winning.
  fire = {stat = 'fire_damage', amounts = {60, 90, 150}, text = 'Hits set enemies alight: +%d burn damage over 5 seconds'},
  -- Repeat: a fifth of all shots are loosed twice (1.2 times the arrows)
  ['repeat'] = {stat = 'repeat_attack_chance', amounts = {0.2}, percent = true, text = '%d%% chance to repeat every attack'},
}
-- Rare nodes whose effect is a fixed amount of damage (the Radiance aura,
-- meteors, lightning balls, and the constants named below: orbs, turrets,
-- Storm's chain lightning) were authored against enemies with a fifth of
-- the hp they had at an hp multiplier of 5, where this was 4. It follows
-- the first wave's multiplier: 4 * 1 / 5.
PRESTIGE_FIXED_DAMAGE = 4 * PRESTIGE_WAVE_HP / 5
PRESTIGE_FIXED_DAMAGE_CONSTANTS = {'ORBITAL_DAMAGE', 'TURRET_DAMAGE', 'SHOCK_PROC_DAMAGE'}
-- other constants of the game's that a node reads
PRESTIGE_CONSTANTS = {
  RESONANCE_DAMAGE_PER_ELEMENT = 0.5,       -- was 0.15 (not on the tree)
  -- Bloodlust: +5% attack speed a kill, five stacks: 1.25 times the
  -- arrows while the party keeps killing (it was 0.08, 1.4 times: more than
  -- any other node, for a swarm level a must-buy). A stack lasts 5 s and
  -- they fall away one at a time.
  BLOODLUST_ASPD_BOOST_PER_STACK = 0.05,
}
PRESTIGE_SET_TEXT = {
  resonance = '+50% damage per element afflicting the target (burn/chill/shock)',
}

-- Focus (new, Prestige.party_hit): each arrow that hits an enemy leaves a
-- mark on it; the enemy takes per_stack more damage from the party's hits
-- for each mark, up to stacks marks (stacks + deep_stacks with Deep focus);
-- all of them fall off seconds after the last arrow. The first arrow is
-- plain, each after it a step stronger.
--   swarmer (35): 16.5 + 17.3 = 33.8, still three arrows: worth nothing,
--     as it should be: Focus is not for the swarm.
--   tank (56, 13.2 an arrow): 13.2 + 13.9 + 14.5 + 15.2 = 56.8: four
--     arrows, not five (a fifth fewer).
--   laser (196): 13 arrows, not 15; 12 with Deep focus.
--   boss or miniboss: 1.2 times the damage once four arrows have landed
--     (two thirds of a second with three troops on it); Deep focus makes it
--     1.4 (1.17 times Focus alone).
PRESTIGE_FOCUS = {per_stack = 0.05, stacks = 4, deep_stacks = 4, seconds = 3}
-- Giant slayer: damage times 1 + damage against enemies with at least
-- `swarmers` times a swarmer's hp on the level (Prestige.giant_hp): lasers
-- and mortars (5.6 swarmers), pulsars (7.7), minibosses and bosses, not
-- tanks (1.6) or swarmers. A laser: 12 arrows, not 15; a boss: 1.25 times.
PRESTIGE_GIANT = {damage = 0.25, swarmers = 5}
-- Curse: enemies it curses take this much more damage from the party (on
-- top of the curse's own -40% armour, which is nothing on a swarmer, which
-- has none). A cursed level-1 swarmer dies to two arrows (19.8 each), not
-- three; a cursed tank to four. Only the clumps it lands on are cursed.
PRESTIGE_CURSE_DAMAGE = 0.2
-- Point blank: how many times as fast the Archer attacks with the nearest
-- enemy within each of TIER_TO_DISTANCE (60, 100, 130 px). The Archer's
-- range is 95, so nearly every shot is at 1.2 times; with an enemy inside
-- 60 px, 1.4. (It was 1.6, 1.3 and 1.15: more than a fifth on every shot.)
-- Written over DISTANCE_TIER_TO_COOLDOWN_MULTIPLIER as 1 / speed.
PRESTIGE_POINT_BLANK = {1.4, 1.2, 1.1}
-- Numbers the game's procs hold themselves (procs/procs.lua, objects.lua),
-- copied here only so the tooltips can say them; tests/prestige_tree.lua
-- reads those files and fails if the two drift apart.
--   Splash (Proc_Splash): 40% of the arrow's damage to every other enemy
--     within 15 px: a swarmer next to the one hit takes 6.6, so it dies to
--     two arrows, not three. Wide splash (Proc_SplashSizeBoost): 1.5 times
--     the reach, 2.25 times the area.
--   Multi-Shot (Proc_Multishot): two more arrows at an angle each shot, at
--     25% damage (4.1): in a crowd about half of them find someone, about
--     +25%; Volley (Proc_MultishotFullDamage) makes them 50%.
--   Storm (Proc_Shock): 25% of arrow hits throw chain lightning, 8 damage
--     (10 x PRESTIGE_FIXED_DAMAGE) to each of up to SHOCK_MAX_CHAINS (4)
--     enemies within 60 px, the one hit first. (Proc_Shock asks for 3, but
--     ChainLightning always chains SHOCK_MAX_CHAINS.) +12% alone (0.25 x 8
--     = 2 a hit against 16.5); in a crowd up to +48% (0.25 x 4 x 8), about
--     +30% with two or three in reach.
--   Curse (Proc_Curse, Unit:curse): every 5 s, the enemies within 50 px of
--     an enemy within 100 px of the party, for 10 s.
--   Frost Nova (Proc_Frostnova): once enemies are within 45 px of the
--     party's middle, a nova 0.75 s later chills all within 48; then 5 s
--     before the next. (Cold damage itself does no damage in this game: a
--     cold hit only chills, CHILL_SLOW_PERCENT for CHILL_DURATION.)
--   Bloodlust (Proc_Bloodlust): a stack lasts 5 s.
PRESTIGE_PROC_NUMBERS = {
  splash_damage = 0.4, splash_radius = 15, splash_wide = 1.5,
  multishot_damage = 0.25, volley_damage = 0.5,
  storm_chance = 0.25,
  curse_every = 5, curse_seek = 100, curse_radius = 50, curse_seconds = 10, curse_armour = 0.4,
  nova_trigger = 45, nova_radius = 48, nova_delay = 0.75, nova_every = 5,
  bloodlust_seconds = 5,
}
-- The filler beads between the notables: plain and small by design, so the
-- notables stay the prizes (each is about a fifth; a bead a quarter of that).
-- They add up with each other (+5%, +10%, +15% ...: 1 + the sum), and
-- multiply with everything else. Every bead costs a point like any node.
--   damage 0.05: an arrow of 16.5 becomes 17.3. Kept under the level-1
--     swarmer's breakpoint: two arrows kill a 35 hp swarmer from +6.1%
--     (2 x 16.5 x 1.061 = 35), so one bead never changes its three arrows
--     and two beads (+10%: 2 x 18.15 = 36.3) do. A +10% bead would be that
--     breakpoint by itself, worth a notable on levels 1-3. Against a tank
--     (56 hp, 13.2 an arrow) two beads make five arrows four (14.5 x 4 = 58).
--   move 0.05: 100 px/s becomes 105, the swarmer's 50 falling a little
--     further behind; as much as one Blood rush stack. It goes on the
--     troops' base speed, so Bloodlust's stacks (+5% each, on the buff
--     multiplier) multiply on top of it: four beads and five stacks are
--     100 x 1.2 x 1.25 = 150 px/s.
PRESTIGE_FILLER = {damage = 0.05, move = 0.05}
PRESTIGE_FILLER_WORDS = {damage = 'damage', move = 'move speed'}
-- The tree's nodes are placed on a small grid (Prestige.tree_nodes) and
-- spread out by this much, so there is room between them.
PRESTIGE_TREE_SPREAD = 1.3
-- Troops in each unit. No node adds troops.
PRESTIGE_UNIT_TROOPS = {archer = 3, sword = 1, shotgun = 1, laser = 1}

-- where the arena is: enemy scaling reads these (set_position)
Prestige.level = 1
Prestige.wave = 1
Prestige.debug = false
-- the hp from which Giant slayer counts an enemy as big (set_position)
Prestige.giant_hp = math.huge
-- the tree's middle: the Archer, free, held from the start, never handed back
Prestige.FREE_NODE = 'archer'

-- ---------------------------------------------------------------- the tree
-- The Archer's tree. The Archer is in the middle (0, 0): free, held from
-- the start, never handed back, and worth nothing more by itself. Four
-- branches go out from it, one for each kind of trouble:
--   Focus (up):      single targets: tanks, minibosses, bosses
--   Spread (right):  crowds: the swarm
--   Frenzy (left):   tempo, when it is earned: kills, standing close
--   Control (down):  staying alive against the swarm
-- The tree is a web, not four lines. A bead is the first step each way
-- out of the middle, then that branch's first notable (Focus, Splash,
-- Bloodlust, Frost): the first three points are a bead, a notable and one
-- more step. From there the notables are scattered at different distances,
-- with one to three filler beads (+5% damage or +5% move speed:
-- PRESTIGE_FILLER) on every path between two of them:
--   - straight on along the branch: Precision and Frost Nova two beads out,
--     Multi-Shot and Point blank one;
--   - the inner web: one bead between each two neighbouring first notables
--     (Focus to Splash, Splash to Frost ...), so changing branch near the
--     middle costs a point;
--   - the diagonals: from each of those beads two more out to a corner
--     notable, the strong ones (Giant slayer between Focus and Spread, Storm
--     between Spread and Control, Curse between Control and Frenzy, Repeat
--     between Frenzy and Focus): three beads from a first notable;
--   - the outer web: one bead between each two neighbouring outer notables
--     (Precision to Giant slayer to Multi-Shot to Storm ...), so a corner
--     is also one bead on from the notable beside it.
-- A node that only deepens another (Deep focus, Wide splash, Volley, Blood
-- rush) hangs off that node and nothing else, so it can never be held
-- without it. Mend sits beside Frost, and also reaches the diagonal towards
-- Curse. Damage beads are on the Focus and Spread side, move speed on the
-- Frenzy and Control side: fifteen of each. 47 nodes to buy (17 notables,
-- 30 beads); the three-tries pace has about 13 points by level 20.
--
-- A node (Prestige.TREE, below):
--   id; x, y   in the tree's own units, y down (the Archer at 0, 0)
--   links      the ids it hangs from ('start' for the Archer)
--   shape      hub, notable or bead (Prestige.RADIUS)
--   icon       Prestige.ICON
--   branch     Prestige.BRANCHES: its colour and the line under its name
--   name, text its tooltip: what it does in a few words, with its numbers
--              (made from the tuning above, so retuning a number retunes
--              its words). Keep them short: one line each.
-- and what it grants, one of:
--   unit = key   the party's unit (the Archer)
--   set = key    one piece of an item set (items/items_v2.lua, retuned by
--                PRESTIGE_SET_PIECES): the unit carries one item for each
--                set node held, however many
--   perk = key   a rule of the unit's own (Prestige.unit_has_perk): haste
--                (Point blank), focus, focus_deep, giant
--   filler = key 'damage' or 'move', with its amount: a filler bead
--                (Prestige.troop_rules adds them up on each troop as it is
--                made; combat_stats.lua's base stats read the sums)
-- (kind is worked out from these: unit, item, perk or filler.)
Prestige.BRANCHES = {
  centre = {name = 'The Archer', color = 'fg'},
  focus = {name = 'Focus: single targets', color = 'orange'},
  spread = {name = 'Spread: crowds', color = 'brown'},
  frenzy = {name = 'Frenzy: tempo', color = 'purple'},
  control = {name = 'Control: staying alive', color = 'blue'},
  between = {name = 'Between two branches', color = 'red'},
}
-- a filler bead is drawn in its kind's colour, whatever its branch
Prestige.FILLER_COLOR = {damage = 'red', move = 'green'}

-- Only the Archer. (The party is built from Prestige.UNITS: a unit is in it
-- when its unit node is held.)
Prestige.UNITS = {
  {key = 'archer', name = 'Archer'},
}

local function pct(x) return math.floor(x*100 + 0.5) .. '%' end
local function num(x)
  if math.abs(x - math.floor(x + 0.5)) < 1e-9 then return tostring(math.floor(x + 0.5)) end
  return (string.format('%.2f', x):gsub('0+$', ''))
end

-- The nodes, with their words made from the numbers they read (called when
-- the tree is built, after the game's numbers are retuned).
function Prestige.tree_nodes()
  local P = PRESTIGE_PROC_NUMBERS
  local F = PRESTIGE_FOCUS
  local blood = BLOODLUST_ASPD_BOOST_PER_STACK or PRESTIGE_CONSTANTS.BLOODLUST_ASPD_BOOST_PER_STACK
  local blood_stacks = MAX_STACKS_BLOODLUST or 5
  local reach = TIER_TO_DISTANCE or {60, 100, 130}
  local B = PRESTIGE_POINT_BLANK
  local storm = SHOCK_PROC_DAMAGE or 10 * PRESTIGE_FIXED_DAMAGE
  -- a filler bead: kind is 'damage' or 'move' (PRESTIGE_FILLER)
  local function bead(id, x, y, branch, kind, links)
    local amount = PRESTIGE_FILLER[kind]
    local what = PRESTIGE_FILLER_WORDS[kind]
    return {id = id, x = x, y = y, shape = 'bead', icon = kind == 'damage' and 'power' or 'stride', branch = branch, links = links,
      filler = kind, amount = amount, name = '+' .. pct(amount) .. ' ' .. what,
      text = 'Stacks with other beads'}
  end
  -- Places are written on a small grid and spread out by
  -- PRESTIGE_TREE_SPREAD (below the table).
  local nodes = {
    {id = 'archer', x = 0, y = 0, shape = 'hub', icon = 'archer', branch = 'centre', links = {'start'}, unit = 'archer',
      name = 'Archer', text = 'Three archers. Always held'},

    -- the first step out of the middle: a bead each way
    bead('focus_b0', 0, -60, 'focus', 'damage', {'archer'}),
    bead('spread_b0', 60, 0, 'spread', 'damage', {'archer'}),
    bead('control_b0', 0, 60, 'control', 'move', {'archer'}),
    bead('frenzy_b0', -60, 0, 'frenzy', 'move', {'archer'}),

    -- Focus, up: one enemy at a time. Precision two beads further up;
    -- Giant slayer in the corner towards Spread
    {id = 'focus', x = 0, y = -115, shape = 'notable', icon = 'focus', branch = 'focus', links = {'focus_b0'}, perk = 'focus',
      name = 'Focus', text = 'Arrows mark enemies: +' .. pct(F.per_stack) .. ' damage taken per mark, up to ' .. F.stacks .. '. Marks last ' .. num(F.seconds) .. ' s'},
    {id = 'focus_deep', x = -50, y = -172, shape = 'notable', icon = 'focus_deep', branch = 'focus', links = {'focus'}, perk = 'focus_deep',
      name = 'Deep focus', text = 'Up to ' .. (F.stacks + F.deep_stacks) .. ' Focus marks'},
    bead('focus_b1', 0, -165, 'focus', 'damage', {'focus'}),
    bead('focus_b2', 0, -207, 'focus', 'damage', {'focus_b1'}),
    {id = 'precision', x = 0, y = -255, shape = 'notable', icon = 'precision', branch = 'focus', links = {'focus_b2'}, set = 'crit',
      name = 'Precision', text = pct(PRESTIGE_SET_PIECES.crit.amounts[1]) .. ' crit chance: double damage'},
    {id = 'giant', x = 210, y = -210, shape = 'notable', icon = 'giant', branch = 'focus', links = {'ne_2'}, perk = 'giant',
      name = 'Giant slayer', text = '+' .. pct(PRESTIGE_GIANT.damage) .. ' damage to enemies with ' .. PRESTIGE_GIANT.swarmers .. 'x a swarmer\'s hp or more'},

    -- Spread, right: the swarm. Multi-Shot a bead further out; Storm in
    -- the corner towards Control
    {id = 'splash', x = 115, y = 0, shape = 'notable', icon = 'splash', branch = 'spread', links = {'spread_b0'}, set = 'splash',
      name = 'Splash', text = 'Arrows splash ' .. pct(P.splash_damage) .. ' damage within ' .. num(P.splash_radius) .. ' px'},
    {id = 'splash_wide', x = 170, y = -50, shape = 'notable', icon = 'splash_wide', branch = 'spread', links = {'splash'}, set = 'splash',
      name = 'Wide splash', text = 'Splash reaches ' .. num(P.splash_radius*P.splash_wide) .. ' px'},
    bead('spread_b1', 175, 0, 'spread', 'damage', {'splash'}),
    {id = 'multishot', x = 235, y = 0, shape = 'notable', icon = 'multi_shot', branch = 'spread', links = {'spread_b1'}, set = 'multi_shot',
      name = 'Multi-Shot', text = '2 side arrows at ' .. pct(P.multishot_damage) .. ' damage'},
    {id = 'multishot_2', x = 198, y = 52, shape = 'notable', icon = 'multi_shot_2', branch = 'spread', links = {'multishot'}, set = 'multi_shot',
      name = 'Volley', text = 'Side arrows deal ' .. pct(P.volley_damage) .. ' damage'},
    {id = 'storm', x = 210, y = 210, shape = 'notable', icon = 'lightning_ball', branch = 'spread', links = {'se_2'}, set = 'shock',
      name = 'Storm', text = pct(P.storm_chance) .. ' chance: chain lightning, ' .. num(storm) .. ' damage to up to ' .. (SHOCK_MAX_CHAINS or 4) .. ' enemies'},

    -- Frenzy, left: faster when it is earned. Point blank a bead further
    -- out; Repeat in the corner towards Focus
    {id = 'bloodlust', x = -115, y = 0, shape = 'notable', icon = 'bloodlust', branch = 'frenzy', links = {'frenzy_b0'}, set = 'bloodlust',
      name = 'Bloodlust', text = 'Kills give +' .. pct(blood) .. ' attack speed for ' .. num(P.bloodlust_seconds) .. ' s, up to ' .. blood_stacks .. ' stacks (+' .. pct(blood*blood_stacks) .. ')'},
    {id = 'frenzy', x = -170, y = -50, shape = 'notable', icon = 'frenzy', branch = 'frenzy', links = {'bloodlust'}, set = 'bloodlust',
      name = 'Blood rush', text = 'Bloodlust stacks also give +' .. pct(BLOODLUST_SPEED_BOOST_PER_STACK or 0.05) .. ' move speed'},
    bead('frenzy_b1', -175, 0, 'frenzy', 'move', {'bloodlust'}),
    {id = 'point_blank', x = -235, y = 0, shape = 'notable', icon = 'haste', branch = 'frenzy', links = {'frenzy_b1'}, perk = 'haste',
      name = 'Point blank', text = 'Shoots faster up close: x' .. num(B[2]) .. ' within ' .. reach[2] .. ' px, x' .. num(B[1]) .. ' within ' .. reach[1]},
    {id = 'repeat', x = -210, y = -210, shape = 'notable', icon = 'repeat', branch = 'frenzy', links = {'nw_2'}, set = 'repeat',
      name = 'Repeat', text = pct(PRESTIGE_SET_PIECES['repeat'].amounts[1]) .. ' chance to fire twice'},

    -- Control, down: keep the swarm off. Mend beside Frost; Frost Nova two
    -- beads further down; Curse in the corner towards Frenzy
    {id = 'frost', x = 0, y = 115, shape = 'notable', icon = 'frost', branch = 'control', links = {'control_b0'}, set = 'cold',
      name = 'Frost', text = 'Arrows slow enemies ' .. pct(CHILL_SLOW_PERCENT or 0.3) .. ' for ' .. num(CHILL_DURATION or 4) .. ' s'},
    {id = 'mend', x = -50, y = 172, shape = 'notable', icon = 'mend', branch = 'control', links = {'frost'}, set = 'mend',
      name = 'Mend', text = 'Every ' .. num(MEND_INTERVAL or 5) .. ' s: heals ' .. num(MEND_HEAL_AMOUNT or 18) .. ' hp, chains to ' .. (MEND_MAX_CHAINS or 3) .. ' troops'},
    bead('control_b1', 0, 165, 'control', 'move', {'frost'}),
    bead('control_b2', 0, 207, 'control', 'move', {'control_b1'}),
    {id = 'frost_nova', x = 0, y = 255, shape = 'notable', icon = 'frost_nova', branch = 'control', links = {'control_b2'}, set = 'frost_nova',
      name = 'Frost Nova', text = 'Enemies within ' .. num(P.nova_trigger) .. ' px set off a slowing nova (' .. num(P.nova_radius) .. ' px, every ' .. num(P.nova_every) .. ' s)'},
    {id = 'curse', x = -210, y = 210, shape = 'notable', icon = 'curse', branch = 'control', links = {'sw_2'}, set = 'curse',
      name = 'Curse', text = 'Every ' .. num(P.curse_every) .. ' s, nearby enemies take +' .. pct(PRESTIGE_CURSE_DAMAGE) .. ' damage for ' .. num(P.curse_seconds) .. ' s'},

    -- the inner web: a bead between each two neighbouring first notables
    bead('in_ne', 84, -84, 'between', 'damage', {'focus', 'splash'}),
    bead('in_se', 84, 84, 'between', 'damage', {'splash', 'frost'}),
    bead('in_sw', -84, 84, 'between', 'move', {'frost', 'bloodlust'}),
    bead('in_nw', -84, -84, 'between', 'move', {'bloodlust', 'focus'}),
    -- the diagonals: two more beads from each of those out to a corner
    -- notable (sw_1 also reaches Mend)
    bead('ne_1', 125, -125, 'between', 'damage', {'in_ne'}),
    bead('ne_2', 165, -165, 'between', 'damage', {'ne_1'}),
    bead('se_1', 125, 125, 'between', 'damage', {'in_se'}),
    bead('se_2', 165, 165, 'between', 'move', {'se_1'}),
    bead('sw_1', -125, 125, 'between', 'move', {'in_sw', 'mend'}),
    bead('sw_2', -165, 165, 'between', 'move', {'sw_1'}),
    bead('nw_1', -125, -125, 'between', 'move', {'in_nw'}),
    bead('nw_2', -165, -165, 'between', 'damage', {'nw_1'}),
    -- the outer web: a bead between each two neighbouring outer notables
    bead('out_n_ne', 110, -248, 'between', 'damage', {'precision', 'giant'}),
    bead('out_ne_e', 240, -105, 'between', 'damage', {'giant', 'multishot'}),
    bead('out_e_se', 240, 105, 'between', 'damage', {'multishot', 'storm'}),
    bead('out_se_s', 110, 248, 'between', 'move', {'storm', 'frost_nova'}),
    bead('out_s_sw', -110, 248, 'between', 'move', {'frost_nova', 'curse'}),
    bead('out_sw_w', -240, 105, 'between', 'move', {'curse', 'point_blank'}),
    bead('out_w_nw', -240, -105, 'between', 'move', {'point_blank', 'repeat'}),
    bead('out_nw_n', -110, -248, 'between', 'damage', {'repeat', 'precision'}),
  }
  for _, n in ipairs(nodes) do n.x, n.y = n.x * PRESTIGE_TREE_SPREAD, n.y * PRESTIGE_TREE_SPREAD end
  return nodes
end
Prestige.TREE = {}

-- Every big node's icon: one path on a 24 by 24 grid, drawn as a line in the
-- node's colour (svg_path.lua reads them). A node has no word on it; its name
-- is in the tooltip. Many are smeltworks-idle's own.
Prestige.ICON = {
  archer = 'M4.5 19.5L14 10M20 4l-9.5 2.8 6.7 6.7zM4.5 19.5v-3.5M4.5 19.5h3.5',
  power = 'M5 12.5l7-7 7 7M5 19l7-7 7 7',
  haste = 'M12 4.5a7.5 7.5 0 1 0 .01 0M12 9.5a2.5 2.5 0 1 0 .01 0M12 1.5v4M12 18.5v4M1.5 12h4M18.5 12h4',
  multi_shot = 'M4 6h14M15 3.5l3 2.5-3 2.5M4 12h14M15 9.5l3 2.5-3 2.5M4 18h14M15 15.5l3 2.5-3 2.5',
  ['repeat'] = 'M4.5 12a7.5 7.5 0 0 1 13-5.2M19.5 3.5V7.2H15.8M19.5 12a7.5 7.5 0 0 1-13 5.2M4.5 20.5v-3.7h3.7',
  bloodlust = 'M12 20.5S3.5 15 3.5 9.2A4.7 4.7 0 0 1 12 6.6a4.7 4.7 0 0 1 8.5 2.6C20.5 15 12 20.5 12 20.5z',
  splash = 'M12 10a2 2 0 1 0 .01 0M12 6.5a5.5 5.5 0 1 0 .01 0M4.3 7.5a9.2 9.2 0 0 0 0 9M19.7 7.5a9.2 9.2 0 0 1 0 9',
  mend = 'M9.5 3.5h5v6h6v5h-6v6h-5v-6h-6v-5h6z',
  frost_nova = 'M12 3v18M4.2 7.5l15.6 9M19.8 7.5l-15.6 9M9.5 4.8l2.5 2 2.5-2M9.5 19.2l2.5-2 2.5 2',
  curse = 'M12 3.5a7 7 0 0 0-7 7c0 2.6 1.2 4.2 3 5.3V19.5h8v-3.7c1.8-1.1 3-2.7 3-5.3a7 7 0 0 0-7-7zM9.3 11v.01M14.7 11v.01M10.5 19.5v-2M13.5 19.5v-2',
  lightning_ball = 'M12.5 2.5L6 13h5l-1.5 8.5L18 10.5h-5zM20.5 17v.01M3.5 6.5v.01',
  -- drawn for this tree
  focus = 'M12 5a7 7 0 1 0 .01 0M12 1.5v6M12 16.5v6M1.5 12h6M16.5 12h6M12 12v.01',
  focus_deep = 'M12 2.5a9.5 9.5 0 1 0 .01 0M12 6.5a5.5 5.5 0 1 0 .01 0M12 10a2 2 0 1 0 .01 0',
  precision = 'M12 2l2.5 7.5L22 12l-7.5 2.5L12 22l-2.5-7.5L2 12l7.5-2.5z',
  giant = 'M3 19.5h18M4 19.5L3 7.5l5 4.5 4-7 4 7 5-4.5-1 12',
  splash_wide = 'M12 10a2 2 0 1 0 .01 0M12 5.5a6.5 6.5 0 1 0 .01 0M12 1.5a10.5 10.5 0 1 0 .01 0',
  multi_shot_2 = 'M4 4.5h13M14.5 2.5l2.5 2-2.5 2M4 9.5h13M14.5 7.5l2.5 2-2.5 2M4 14.5h13M14.5 12.5l2.5 2-2.5 2M4 19.5h13M14.5 17.5l2.5 2-2.5 2',
  frenzy = 'M14 19S6.5 14 6.5 8.8A4.2 4.2 0 0 1 14 6.4a4.2 4.2 0 0 1 7.5 2.4C21.5 14 14 19 14 19zM1.5 9h3M1.5 13h3M2.5 17h4',
  frost = 'M3.5 20.5L14 10M14 10H9M14 10v5M19 2v6M16.4 3.5l5.2 3M16.4 6.5l5.2-3',
  stride = 'M4 6l6 6-6 6M12 6l6 6-6 6',
}

-- Node sizes, in the tree's own units (the screen scales the whole tree to
-- fit): a hub is the biggest thing on it, a notable next, a bead small.
Prestige.RADIUS = {hub = 27, notable = 21, bead = 7.5}
-- The tree is laid out inside this box: its size, and where its middle is
-- in the tree's own coordinates (cx, cy: the Archer, at 0, 0, so the tree
-- is centred on it). The nodes span x -312..312 and y -331.5..331.5; the
-- box leaves room round them for their glow and the price above each. (The
-- level list's pane draws it at about 1.3 on a 1920x1080 window, 1 on
-- 1440x810.)
Prestige.VIEW = {w = 700, h = 740, cx = 0, cy = 0}

Prestige.NODES = {}
Prestige.NODE = {}
Prestige.NEIGHBORS = {}

local function add_node(n)
  n.cost = n.id == Prestige.FREE_NODE and 0 or PRESTIGE_NODE_PRICE
  n.kind = n.unit and 'unit' or n.set and 'item' or n.perk and 'perk' or n.filler and 'filler' or 'none'
  -- every node belongs to the one unit there is
  n.unit = n.unit or Prestige.UNITS[1].key
  n.index = #Prestige.NODES + 1
  table.insert(Prestige.NODES, n)
  Prestige.NODE[n.id] = n
  return n.id
end

local function build_tree()
  Prestige.TREE = Prestige.tree_nodes()
  for _, n in ipairs(Prestige.TREE) do add_node(n) end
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

-- Builds the tree (again): after the game's numbers are retuned, so its
-- words say them, or after Prestige.tree_nodes is changed.
function Prestige.rebuild_tree()
  Prestige.NODES, Prestige.NODE, Prestige.NEIGHBORS = {}, {}, {}
  build_tree()
end
Prestige.rebuild_tree()

function Prestige.unit_def(key)
  for _, u in ipairs(Prestige.UNITS) do
    if u.key == key then return u end
  end
end

-- ---------------------------------------------------------------- saved state
-- What is kept between runs (state.prestige, saved by system.save_state()):
-- which levels are cleared, the last level played, the XP earned (xp) and
-- the tree (tree: the held node ids). (A save from before the level list
-- kept cores, a tree and zones there: that is dropped.)
local checked_progress
function Prestige.progress()
  state = state or {}
  local p = state.prestige
  if type(p) ~= 'table' or type(p.cleared) ~= 'table' then
    p = {cleared = {}, layout = PRESTIGE_SAVE_LAYOUT, xp = 0, tree = {[Prestige.FREE_NODE] = true}}
    state.prestige = p
  end
  if p.layout ~= PRESTIGE_SAVE_LAYOUT then Prestige.migrate(p) end
  -- a save from before the tree was the save's (no xp): see migrate_xp
  if type(p.xp) ~= 'number' then Prestige.migrate_xp(p) end
  if p ~= checked_progress then
    checked_progress = p
    Prestige.tidy_tree(p)
  end
  return p
end

-- A save from the ten-level layout: its levels 1-3 are the same levels in
-- the same places, so those stay cleared (each only if the ones before it
-- are, as the chain opens them); the rest meant other levels and are
-- dropped, with the last level played unless it is one of those.
function Prestige.migrate(p)
  local cleared = {}
  for _, level in ipairs(PRESTIGE_OLD_SAVE_KEEP) do
    if p.cleared[level] ~= true then break end
    cleared[level] = true
  end
  local keep_last = false
  for _, level in ipairs(PRESTIGE_OLD_SAVE_KEEP) do
    if p.last_level == level then keep_last = true end
  end
  if not keep_last then p.last_level = nil end
  p.cleared = cleared
  p.layout = PRESTIGE_SAVE_LAYOUT
end

-- A save from before XP (each level had its own points and a fresh tree):
-- its cleared levels stay cleared, and it is given the XP of a clean clear
-- of each of them (cores, clear and first-clear bonus: what a player who
-- cleared them at the first try would have now), so it does not come back
-- to open levels with nothing. Its tree starts as the Archer alone.
function Prestige.migrate_xp(p)
  local xp = 0
  for _, level in ipairs(PRESTIGE_LEVELS) do
    if p.cleared[level] == true then xp = xp + Prestige.clean_clear_xp(level) end
  end
  p.xp = xp
  p.tree = {[Prestige.FREE_NODE] = true}
end

-- The held nodes of a tree that the middle reaches through held nodes.
local function reached_from_middle(tree, without)
  local reached, queue = {}, {}
  for _, node in ipairs(Prestige.NODES) do
    if node.id ~= without and tree[node.id] then
      for _, l in ipairs(node.links) do
        if l == 'start' and not reached[node.id] then reached[node.id] = true; table.insert(queue, node.id) end
      end
    end
  end
  local i = 1
  while queue[i] do
    for _, other in ipairs(Prestige.NEIGHBORS[queue[i]] or {}) do
      if other ~= 'start' and other ~= without and tree[other] and not reached[other] then
        reached[other] = true
        table.insert(queue, other)
      end
    end
    i = i + 1
  end
  return reached
end

-- Puts a saved tree right: the Archer held; a node the tree no longer has,
-- or one cut off from the middle, dropped (its point is free again, as
-- points are what the XP earned less what is held).
function Prestige.tidy_tree(p)
  if type(p.tree) ~= 'table' then p.tree = {} end
  local tree = p.tree
  for id, held in pairs(tree) do
    if not Prestige.NODE[id] or held ~= true then tree[id] = nil end
  end
  tree[Prestige.FREE_NODE] = true
  local reached = reached_from_middle(tree)
  for _, node in ipairs(Prestige.NODES) do
    if tree[node.id] and not reached[node.id] then tree[node.id] = nil end
  end
end

function Prestige.save()
  if system and system.save_state then system.save_state() end
end

-- Wipes the level list's progress, the XP, the tree and any run in play.
-- Settings, stats and achievements are left alone.
function Prestige.reset()
  state = state or {}
  state.prestige = nil
  Prestige.run = nil
  Prestige.last_result = nil
  Prestige.progress()
  Prestige.save()
end

-- ---------------------------------------------------------------- XP and points
-- a level's XP multiplier, by its place (a level not in the grid: place 1's)
function Prestige.xp_mult(level)
  local i = Prestige.level_index(level) or 1
  return PRESTIGE_XP_MULT.first + PRESTIGE_XP_MULT.per_place * (i - 1)
end

-- what bar n (the n-th point) costs in XP
function Prestige.bar_cost(n)
  return PRESTIGE_XP_BAR.first + PRESTIGE_XP_BAR.step * (n - 1)
end

-- What an amount of XP comes to: the points (bars filled), the XP into the
-- bar being filled, and that bar's cost.
function Prestige.bars(xp)
  xp = math.max(0, xp or 0)
  local n, cost = 0, Prestige.bar_cost(1)
  while xp >= cost - 1e-9 do
    xp = xp - cost
    n = n + 1
    cost = Prestige.bar_cost(n + 1)
  end
  return n, math.max(0, xp), cost
end

function Prestige.xp() return Prestige.progress().xp end
function Prestige.points_earned() return (Prestige.bars(Prestige.xp())) end
function Prestige.points_spent()
  local n = 0
  for _, node in ipairs(Prestige.NODES) do
    if Prestige.has(node.id) then n = n + node.cost end
  end
  return n
end
-- the points free to spend: earned less held (never below 0)
function Prestige.points() return math.max(0, Prestige.points_earned() - Prestige.points_spent()) end

-- Adds XP to the save, in memory only (it is written to disk where the game
-- saves anyway: Prestige.save at a wave's end, the level's end, a death,
-- leaving a level, a change on the level list). kind is what it is for the
-- run's tally: 'cores', 'kill', 'clear' or 'first'. Returns the points it
-- brought (bars filled).
function Prestige.add_xp(amount, kind)
  if not amount or amount <= 0 then return 0 end
  local p = Prestige.progress()
  local before = Prestige.bars(p.xp)
  p.xp = p.xp + amount
  local gained = Prestige.bars(p.xp) - before
  local r = Prestige.run
  if r and kind then
    r.tally = r.tally or {cores = 0, kill = 0, clear = 0, first = 0, points = 0}
    r.tally[kind] = (r.tally[kind] or 0) + amount
    r.tally.points = (r.tally.points or 0) + gained
  end
  return gained
end

-- A core picked up in the run's level: its value times the level's
-- multiplier. Nothing in the debug arena or with no run. Returns the points
-- it brought. (No save here: a core is picked up many times a second.)
function Prestige.core_collected(value)
  local r = Prestige.run
  if not r or not r.level or Prestige.is_debug(r.level) then return 0 end
  return Prestige.add_xp((value or 1) * Prestige.xp_mult(r.level), 'cores')
end

-- The cores a level's miniboss is worth, by the big-enemy rule (its hp
-- against a swarmer's on the level); 0 with no miniboss or no numbers.
function Prestige.miniboss_cores(level)
  local m = PRESTIGE_MINIBOSS_WAVES[level]
  -- an entry's own xp_cores first: the Great Mortar's 70 and the Great
  -- Sprayer's 100 were what the rule below gave before their hp was cut,
  -- and the cut was not meant to cut their XP
  if m and m.xp_cores then return m.xp_cores end
  local stats = m and enemy_type_to_stats and enemy_type_to_stats[m.type]
  local swarmer = enemy_type_to_stats and enemy_type_to_stats.swarmer
  if not stats or not swarmer or type(SCALED_ENEMY_HP) ~= 'function' or not MINIBOSS_HP then return 0 end
  local fn = Prestige.authored_hp_fn or SCALED_ENEMY_HP
  local hp = fn(level, MINIBOSS_HP) * (stats.hp or 1) * Prestige.hp_mult(level, m.wave)
  local swarmer_hp = fn(level, REGULAR_ENEMY_HP) * (swarmer.hp or 1) * Prestige.hp_mult(level, m.wave)
  return Prestige.drop_count('miniboss', hp, swarmer_hp)
end

-- The cores a level pays when every core is picked up: its quotas, and the
-- miniboss's or the boss's worth.
function Prestige.level_cores(level)
  if Prestige.is_boss(level) then return PRESTIGE_XP_BOSS end
  local n = 0
  for wave = 1, Prestige.level_waves(level) do
    if Prestige.miniboss(level, wave) then n = n + Prestige.miniboss_cores(level)
    else n = n + (Prestige.wave_quota(level, wave) or 0) end
  end
  return n
end

-- XP of a level's clear bonus, its first-clear bonus, and a clean clear
-- (every core, the clear and the first-clear bonus)
function Prestige.clear_xp(level) return PRESTIGE_XP_CLEAR * Prestige.xp_mult(level) end
function Prestige.first_clear_xp(level) return PRESTIGE_XP_FIRST_CLEAR * Prestige.xp_mult(level) end
function Prestige.clean_clear_xp(level)
  return (Prestige.level_cores(level) + PRESTIGE_XP_CLEAR + PRESTIGE_XP_FIRST_CLEAR) * Prestige.xp_mult(level)
end

-- ---------------------------------------------------------------- the run
-- The run in play: its level, the wave it is on, whether the level has been
-- started (left the level list), and what it has earned so far (tally).
-- Plain data, saved with the run (run.prestige_run). The tree is the
-- save's, not the run's.
function Prestige.new_run(level)
  Prestige.run = {level = level, wave = 1, started = false, layout = PRESTIGE_SAVE_LAYOUT}
  return Prestige.run
end

-- Whether a saved run's level number means the same level now: a run saved
-- under the ten-level layout does not, and is not continued.
function Prestige.run_current(r)
  return type(r) == 'table' and r.layout == PRESTIGE_SAVE_LAYOUT
end

-- Takes up a run's table (from run.txt) as the run in play, putting right
-- anything missing. A run saved when each run had its own tree and points
-- (r.tree, r.points) loses them (the tree is the save's now) and is no
-- longer started, so it opens on the level list: its party was built from
-- the tree it no longer has. Returns it.
function Prestige.resume(r)
  if type(r) ~= 'table' then return Prestige.new_run(nil) end
  r.wave = math.max(1, math.floor(tonumber(r.wave) or 1))
  r.started = r.started == true
  r.layout = PRESTIGE_SAVE_LAYOUT
  if r.tree ~= nil or r.points ~= nil then
    r.tree, r.points = nil, nil
    r.started = false
  end
  if type(r.tally) ~= 'table' then r.tally = nil end
  Prestige.run = r
  return r
end

function Prestige.run_data() return Prestige.run or Prestige.new_run(nil) end

-- The run is over. (The tree and the XP are the save's: they stay.)
function Prestige.end_run() Prestige.run = nil end

-- The level begins, always from its first wave (a run continued from a save
-- plays its level again), its tally from nothing.
function Prestige.start_level()
  local r = Prestige.run_data()
  r.started = true
  r.wave = 1
  r.tally = {cores = 0, kill = 0, clear = 0, first = 0, points = 0}
  -- the level list selects it next time (kept with the save state)
  if Prestige.level_index(r.level) then Prestige.progress().last_level = r.level end
  return r
end

-- the save's tree: the held node ids
function Prestige.tree() return Prestige.progress().tree end
function Prestige.has(id)
  if id == 'start' then return true end
  return Prestige.progress().tree[id] == true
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

-- whether a unit in the party holds one of its perk nodes (Point blank is
-- 'haste'; 'focus', 'focus_deep', 'giant')
function Prestige.unit_has_perk(unit_key, perk)
  if not unit_key or not Prestige.has(unit_key) then return false end
  for _, node in ipairs(Prestige.NODES) do
    if node.perk == perk and node.unit == unit_key and Prestige.has(node.id) then return true end
  end
  return false
end

-- how many of a set's nodes a unit in the party holds
function Prestige.unit_set_count(unit_key, set_key)
  if not unit_key or not Prestige.has(unit_key) then return 0 end
  local n = 0
  for _, node in ipairs(Prestige.NODES) do
    if node.set == set_key and node.unit == unit_key and Prestige.has(node.id) then n = n + 1 end
  end
  return n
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

-- The whole tree is shown from the start.
function Prestige.visible(id)
  return Prestige.NODE[id] ~= nil
end

-- nil when the node can be bought, otherwise why not:
--   'held' 'not_connected' 'party_full' 'points'
function Prestige.blocked_reason(id)
  local node = Prestige.NODE[id]
  if not node then return 'unknown' end
  if Prestige.has(id) then return 'held' end
  if not Prestige.touches(id) then return 'not_connected' end
  if node.kind == 'unit' and Prestige.party_size() >= PRESTIGE_MAX_PARTY then return 'party_full' end
  if Prestige.points() < node.cost then return 'points' end
  return nil
end

function Prestige.can_buy(id) return Prestige.blocked_reason(id) == nil end

-- Nothing is saved here: the level list saves after a change.
function Prestige.buy(id)
  if not Prestige.can_buy(id) then return false end
  Prestige.tree()[id] = true
  return true
end

-- A held node can be handed back, its point free again, unless it is the
-- Archer in the middle, or another held node would be cut off from the
-- middle without it (a held node with a second way in, round the web, can
-- go). Free: a respec costs nothing.
function Prestige.kept(id) return id == Prestige.FREE_NODE end

function Prestige.can_refund(id)
  if Prestige.kept(id) or not Prestige.NODE[id] or not Prestige.has(id) then return false end
  local tree = Prestige.tree()
  local reached = reached_from_middle(tree, id)
  for _, node in ipairs(Prestige.NODES) do
    if node.id ~= id and tree[node.id] and not reached[node.id] then return false end
  end
  return true
end

function Prestige.refund(id)
  if not Prestige.can_refund(id) then return false end
  Prestige.tree()[id] = nil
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

-- A level's place in PRESTIGE_LEVELS (1 to 20, its own number), or nil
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

-- The level that must be cleared to open this one, or nil.
function Prestige.level_requires(level)
  local i = Prestige.level_index(level)
  local need = i and PRESTIGE_LEVEL_UNLOCK[i]
  return need and PRESTIGE_LEVELS[need] or nil
end

-- the levels that clearing this one opens
function Prestige.levels_opened_by(level)
  local out = {}
  for _, other in ipairs(PRESTIGE_LEVELS) do
    if Prestige.level_requires(other) == level then table.insert(out, other) end
  end
  return out
end

-- Cleared levels are kept by their number (PRESTIGE_SAVE_LAYOUT).
function Prestige.cleared(level) return Prestige.progress().cleared[level] == true end

-- Place 1 is always open; every other opens when the level it requires is
-- cleared (PRESTIGE_LEVEL_UNLOCK).
function Prestige.level_open(level)
  if not Prestige.level_index(level) then return false end
  if PRESTIGE_ALL_LEVELS_OPEN then return true end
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

-- 'boss', 'intro' (it brings something new: LEVEL_INTRODUCES) or 'mix'
-- (it combines what earlier levels brought)
function Prestige.level_kind(level)
  if Prestige.is_boss(level) then return 'boss' end
  if LEVEL_INTRODUCES and LEVEL_INTRODUCES[level] then return 'intro' end
  return 'mix'
end

-- what an introduction level brings, as names the player reads; {} for
-- any other level
function Prestige.level_new(level)
  local out = {}
  for i, key in ipairs((LEVEL_INTRODUCES and LEVEL_INTRODUCES[level]) or {}) do out[i] = pretty(key) end
  return out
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
    local packs = cfg.spawn_director and cfg.spawn_director.crossing
    if packs then add(packs.mode == 'chase' and 'swarmer_pack' or 'crossing_pack') end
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
-- Also works out Giant slayer's line for the level (Prestige.giant_hp).
function Prestige.set_position(level, wave, debug)
  Prestige.level = level or 1
  Prestige.wave = math.max(1, wave or 1)
  Prestige.debug = debug and true or false
  Prestige.giant_hp = Prestige.big_enemy_hp(Prestige.level)
end

-- The hp from which an enemy is big to Giant slayer: PRESTIGE_GIANT.swarmers
-- times a swarmer's hp where the arena is (so it rises with the level, and
-- with a boss level's hp).
function Prestige.big_enemy_hp(level)
  local swarmer = enemy_type_to_stats and enemy_type_to_stats.swarmer
  if type(SCALED_ENEMY_HP) ~= 'function' or not REGULAR_ENEMY_HP or not swarmer then return math.huge end
  return PRESTIGE_GIANT.swarmers * SCALED_ENEMY_HP(level or 1, REGULAR_ENEMY_HP) * (swarmer.hp or 1)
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

-- for everything that is not a boss: on a boss level, what the boss summons
function Prestige.enemy_hp_mult(level, wave)
  local l = level or Prestige.level
  if not (Prestige.debug and not level) and not Prestige.is_debug(l) and Prestige.is_boss(l) then return PRESTIGE_BOSS_SUMMON_HP end
  return Prestige.hp_mult(level, wave)
end

function Prestige.dmg_mult(level, wave)
  if Prestige.debug and not level then return 1 end
  if Prestige.is_debug(level or Prestige.level) then return 1 end
  return PRESTIGE_ENEMY_DAMAGE
end

-- ---------------------------------------------------------------- waves and cores
-- A level's miniboss wave ({wave, type, name}) if it has one
function Prestige.level_miniboss(level)
  return PRESTIGE_MINIBOSS_WAVES[level]
end

-- The miniboss of a wave of a level ({wave, type, name}), or nil
function Prestige.miniboss(level, wave)
  local m = PRESTIGE_MINIBOSS_WAVES[level]
  if not m or Prestige.is_boss(level) or Prestige.is_debug(level) then return nil end
  wave = math.max(1, math.min(Prestige.level_waves(level), wave or 1))
  if m.wave == wave then return m end
  return nil
end

-- What comes with a miniboss (a PRESTIGE_MINIBOSS_WAVES entry): its escort
-- setpoints, or PRESTIGE_MINIBOSS_ESCORT
function Prestige.miniboss_escort(m)
  if not m then return nil end
  return m.escort or PRESTIGE_MINIBOSS_ESCORT
end

-- The cores to pick up on a wave of a level, or nil (a boss level, a
-- miniboss wave and the debug arena have no quota).
function Prestige.wave_quota(level, wave)
  if Prestige.is_boss(level) or Prestige.is_debug(level) then return nil end
  if Prestige.miniboss(level, wave) then return nil end
  wave = math.max(1, math.min(Prestige.level_waves(level), wave or 1))
  return PRESTIGE_WAVE_QUOTA + PRESTIGE_WAVE_QUOTA_STEP * (wave - 1)
end

-- How many times its authored numbers alive at once a level has, by its
-- place (PRESTIGE_LEVEL_ALIVE): 1 up to place `from`, then `step` more a
-- place. 1 off the grid.
function Prestige.level_alive(level)
  local i = Prestige.level_index(level)
  if not i then return 1 end
  return 1 + PRESTIGE_LEVEL_ALIVE.step * math.max(0, i - PRESTIGE_LEVEL_ALIVE.from)
end

-- How many times its authored numbers alive at once a wave of a level has:
-- the level's (Prestige.level_alive), and PRESTIGE_WAVE_GROWTH more a wave.
-- 1 on a boss level and in the debug arena.
function Prestige.wave_scale(level, wave)
  if Prestige.is_boss(level) or Prestige.is_debug(level) then return 1 end
  wave = math.max(1, math.min(Prestige.level_waves(level), wave or 1))
  return Prestige.level_alive(level) * PRESTIGE_WAVE_GROWTH ^ (wave - 1)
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

-- How many specials a wave of a level sends at its start (the rest are
-- staggered): PRESTIGE_SPECIAL_OPENING by the level's place.
function Prestige.special_opening(level)
  local i = Prestige.level_index(level) or 1
  local O = PRESTIGE_SPECIAL_OPENING
  return i >= O.from and O.late or O.early
end

-- How many of a wave's total specials are released t seconds after the
-- opening: the opening, then PRESTIGE_SPECIAL_BATCH more every
-- PRESTIGE_SPECIAL_STAGGER seconds, up to the total.
function Prestige.special_released(level, total, t)
  local opening = Prestige.special_opening(level)
  if total <= opening then return total end
  local batches = math.max(0, math.floor((t or 0) / PRESTIGE_SPECIAL_STAGGER + 1e-9))
  return math.min(total, opening + PRESTIGE_SPECIAL_BATCH * batches)
end

-- Seconds after the opening until a wave's total specials are all released.
function Prestige.special_full_time(level, total)
  local over = total - Prestige.special_opening(level)
  if over <= 0 then return 0 end
  return PRESTIGE_SPECIAL_STAGGER * math.ceil(over / PRESTIGE_SPECIAL_BATCH)
end

-- How many of one of the director's other slots may be alive on a wave of a
-- level: the plain floor (Prestige.slot_cap at the wave's scale), except on
-- a level's last wave when it is an ordinary one (not a miniboss wave, a
-- boss level or the debug arena): there every slot has at least one more
-- than on wave 1, so the last wave always has more special enemies
-- (max(floor(setpoint x its scale), wave 1's + 1)). scale, if given, is
-- used in place of the wave's (the spawn manager passes its own).
function Prestige.wave_slot_cap(level, wave, setpoint, scale)
  scale = scale or Prestige.wave_scale(level, wave)
  local n = Prestige.slot_cap(setpoint, scale)
  if not level or not setpoint or setpoint <= 0 then return n end
  if Prestige.is_boss(level) or Prestige.is_debug(level) then return n end
  local waves = Prestige.level_waves(level)
  wave = math.max(1, math.min(waves, wave or 1))
  if waves < 2 or wave ~= waves or Prestige.miniboss(level, wave) then return n end
  local first = Prestige.slot_cap(setpoint, Prestige.wave_scale(level, 1))
  return math.min(PRESTIGE_MAX_ALIVE, math.max(n, first + 1))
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
function Prestige.pickup_share(collected, quota)
  return (quota and quota > 0) and math.max(0, math.min(1, (collected or 0) / quota)) or 0
end
function Prestige.pickup_pitch(collected, quota)
  local share = Prestige.pickup_share(collected, quota)
  return PRESTIGE_PICKUP_PITCH.from + (PRESTIGE_PICKUP_PITCH.to - PRESTIGE_PICKUP_PITCH.from) * share
end
-- its volume, and the volume of the bright copy over it (the bright copy
-- comes in with the square of the share: quiet until the second half)
function Prestige.pickup_volumes(collected, quota)
  local share = Prestige.pickup_share(collected, quota)
  local V, B = PRESTIGE_PICKUP_VOLUME, PRESTIGE_PICKUP_BRIGHT
  return V.from + (V.to - V.from) * share, B.from + (B.to - B.from) * share * share
end

-- A wave's quota is met (or its miniboss killed, or the boss). A miniboss
-- wave pays its miniboss's cores and a boss level its boss's (their waves
-- drop none). Before the level's last wave the run moves on to the next
-- wave (played in the same arena). The last wave clears the level: the
-- clear bonus, the first-clear bonus if it is the first, the clear saved,
-- the run ended. The XP is saved at every wave's end. Returns {level, wave
-- (the one cleared), waves, level_done, debug, points (gained)}.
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
  local mult = Prestige.xp_mult(level)
  if Prestige.is_boss(level) then
    Prestige.add_xp(PRESTIGE_XP_BOSS * mult, 'kill')
  elseif Prestige.miniboss(level, r.wave) then
    Prestige.add_xp(Prestige.miniboss_cores(level) * mult, 'kill')
  end
  if r.wave >= waves then
    local p = Prestige.progress()
    Prestige.add_xp(Prestige.clear_xp(level), 'clear')
    if not p.cleared[level] then Prestige.add_xp(Prestige.first_clear_xp(level), 'first') end
    p.cleared[level] = true
    Prestige.save()
    out.level_done = true
    Prestige.last_result = {level = level, wave = r.wave, waves = waves, cleared = true, tally = r.tally}
    Prestige.end_run()
    return out
  end
  r.wave = r.wave + 1
  Prestige.save()
  return out
end

-- The party fell: the run is over. What it earned stays (and is saved).
function Prestige.run_lost(run)
  local r = Prestige.run
  local level = (r and r.level) or (run and run.level) or 1
  if not Prestige.is_debug(level) then
    Prestige.last_result = {level = level, wave = (r and r.wave) or 1, waves = Prestige.level_waves(level), cleared = false, tally = r and r.tally}
  end
  Prestige.save()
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
  -- Point blank's speeds, as the cooldown multipliers the game reads
  if type(DISTANCE_TIER_TO_COOLDOWN_MULTIPLIER) == 'table' then
    for tier, speed in ipairs(PRESTIGE_POINT_BLANK) do DISTANCE_TIER_TO_COOLDOWN_MULTIPLIER[tier] = 1 / speed end
  end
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
  -- the nodes' words say the numbers just written
  Prestige.rebuild_tree()
end
Prestige.install_tuning()

-- ---------------------------------------------------------------- the Archer's hit rules
-- Focus, Deep focus, Giant slayer and Curse change what the party's hits do
-- to an enemy. A troop's rules are read once, when it is made (Troop:init
-- calls Prestige.troop_rules); Helper.Damage:apply_hit calls
-- Prestige.party_hit only for a troop that holds one of them, so without
-- these nodes a hit costs one field read. Focus's marks are two numbers on
-- the enemy (focus_stacks, focus_until): no table is made per hit.
function Prestige.troop_rules(troop)
  local key = troop.character
  local stacks = 0
  if Prestige.unit_has_perk(key, 'focus') then stacks = stacks + PRESTIGE_FOCUS.stacks end
  if Prestige.unit_has_perk(key, 'focus_deep') then stacks = stacks + PRESTIGE_FOCUS.deep_stacks end
  troop.focus_max_stacks = stacks
  troop.giant_slayer = Prestige.unit_has_perk(key, 'giant')
  troop.curse_damage = Prestige.unit_set_count(key, 'curse') > 0
  troop.party_hit_rules = stacks > 0 or troop.giant_slayer or troop.curse_damage
  -- the filler beads: read by the troop's base stats (combat_stats.lua
  -- _set_unit_base_stats) when it first works out its stats, so they cost
  -- nothing after
  troop.filler_damage = Prestige.filler_total('damage', key)
  troop.filler_move = Prestige.filler_total('move', key)
  return troop
end

-- What a unit's held filler beads of one kind add up to (0.15 for three
-- +5% beads); 0 with no run.
function Prestige.filler_total(kind, unit_key)
  unit_key = unit_key or Prestige.FREE_NODE
  if not Prestige.has(unit_key) then return 0 end
  local sum = 0
  for _, node in ipairs(Prestige.NODES) do
    if node.filler == kind and node.unit == unit_key and Prestige.has(node.id) then sum = sum + node.amount end
  end
  return sum
end

-- A party hit on an enemy (after its crit, before the enemy's armour):
-- returns the damage it does. primary is an arrow's own hit (it leaves a
-- Focus mark); splash, chains and the rest only feel the marks there are.
-- now is the game's clock (Helper.Time.time).
function Prestige.party_hit(enemy, damage, troop, primary, now)
  local mult = 1
  local cap = troop.focus_max_stacks
  if cap and cap > 0 then
    local stacks = enemy.focus_stacks or 0
    if stacks > 0 and now > (enemy.focus_until or 0) then stacks = 0 end
    mult = 1 + PRESTIGE_FOCUS.per_stack * stacks
    if primary then
      if stacks < cap then stacks = stacks + 1 end
      enemy.focus_until = now + PRESTIGE_FOCUS.seconds
    end
    enemy.focus_stacks = stacks
  end
  if troop.giant_slayer and (enemy.max_hp or 0) >= Prestige.giant_hp then mult = mult * (1 + PRESTIGE_GIANT.damage) end
  if troop.curse_damage and enemy.buffs and enemy.buffs.curse then mult = mult * (1 + PRESTIGE_CURSE_DAMAGE) end
  return damage * mult
end

-- How many Focus marks an enemy has now (0 once they have fallen off).
function Prestige.focus_marks(enemy, now)
  local stacks = enemy.focus_stacks or 0
  if stacks > 0 and now > (enemy.focus_until or 0) then return 0 end
  return stacks
end

-- Focus's marks on an enemy: a small pip each in a row over its head
-- (Unit:draw_buffs calls this only for an enemy with marks).
local FOCUS_PIP_GAP = 3
function Prestige.draw_focus(enemy)
  local stacks = Prestige.focus_marks(enemy, Helper.Time.time)
  if stacks <= 0 then
    enemy.focus_stacks = 0
    return
  end
  local shape = enemy.shape
  local size = (shape and (shape.h or shape.w or (shape.rs and shape.rs*2))) or 8
  -- a ring round it instead of the pips (vfx/vfx.lua), when on
  if VFX and VFX.draw_focus_ring and VFX.draw_focus_ring(enemy, stacks, size) then return end
  local y = enemy.y - size/2 - 4
  local x = enemy.x - (stacks - 1)*FOCUS_PIP_GAP/2
  local color = orange[0]
  for i = 0, stacks - 1 do graphics.circle(x + i*FOCUS_PIP_GAP, y, 1, color) end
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
  -- the authored curve, unscaled
  Prestige.authored_hp_fn = SCALED_ENEMY_HP
  wrap('SCALED_ENEMY_HP', function() return Prestige.enemy_hp_mult() end)
  wrap('SCALED_BOSS_HP', function() return Prestige.hp_mult() end)
  wrap('SCALED_ENEMY_DAMAGE', function() return Prestige.dmg_mult() end)
  wrap('SCALED_BOSS_DAMAGE', function() return Prestige.dmg_mult() end)
end
Prestige.install_scaling()
