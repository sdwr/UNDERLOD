






# UNDERLOD


https://github.com/user-attachments/assets/c212c69d-0a9b-45ef-93de-4ba5ca17bd11





### Running

Windows:

Download this repository, `cd` into it and then run `engine/love/love.exe --console .`

Linux:

Install love with `sudo apt install love`

Download the repo, `cd` into it

Link the libraries with 

  export LD_LIBRARY_PATH=PATH_TO_REPO:$LD_LIBRARY_PATH

Then run with 

  love .


### Build

https://love2d.org/wiki/Game_Distribution#Creating_a_Windows_Executable

For Windows,

Make a .zip file containing all project files (except /builds)
Move to /builds/windows
Rename to .love - powershell: (Rename-Item .\UNDERLOD.zip UNDERLOD.love)
Combine with love.exe - powershell: (cmd /c copy /b love.exe+UNDERLOD.love UNDERLOD.exe)

must be run in folder with .dlls, so rezip to upload?


### Controls
1-9 to select unit class

RMB rallies units of the selected class

LMB moves units of the selected class

SPACE moves all units

DEBUG:
ctrl+a shows fps

ctrl+g gives 100 gold

ctrl+u toggles level select buttons

ctrl+p toggles basic profiler

f11 clears all achievements (and tries to clear from steam as well)

d makes damage circle
s makes sweep spell

### Prestige loop

There is no shop. The game starts on the level list: ten levels in two
tracks of five (`PRESTIGE_LEVEL_ROWS`), numbered 1 to 10 by their place. The
first track plays authored levels 1, 2, 3, 4 and the Stompy boss (authored
6); the second authored 7, 8, 9, 10 and the Dragon boss (authored 11).
Authored level 5 is not played. Everything the player reads shows the place
number (`Prestige.level_number`); cleared levels are saved by their authored
number. Place 1 is open on a new save; clearing it opens both 2 and 6, and
along each track clearing a level opens the next (`PRESTIGE_LEVEL_UNLOCK`).
Which levels are cleared, and the last level played, are the only things
kept between runs.

**Before a level: the tree.** The level list shows the levels as a grid of
tiles, a row a track, with lines between them showing what opens what (lit
once the next is open); a tile is dim with a padlock while locked, has a
bright edge when open, is green with a tick when cleared, and a boss's edge
is ember. Under the grid are the selected level's details (what it is and
sends, its points and "Start level", or enter); on the right its prestige
tree, drawn at up to `TREE_VIEW_MAX_SCALE` (1.5). The level selected when
the list opens is the last one played if it is still open, otherwise the
lowest open level not yet cleared. Selecting an open level gives it a fresh
tree (the free Archer, three troops) and the level's points by its column:
`PRESTIGE_LEVEL_POINTS.base` (2) in the first column and `.per_level` (1)
more each column to the right, the same on both tracks (2, 3, 4, 5 and 6 for
the boss). Selecting another level throws the tree away and starts a fresh
one. Every node costs a point
(`PRESTIGE_NODE_PRICE`; the Archer is free) and a held node can be handed back
for it. The whole tree is shown; the centre node, +20% damage
(`PRESTIGE_GATE_DAMAGE` = 1.2), must be bought before anything else and is
never handed back. Points left unspent are allowed and lost. No points are earned
during a level.

**A level** is three waves (`PRESTIGE_LEVEL_WAVES`; `PRESTIGE_LEVEL_WAVES_BY_LEVEL` gives a level its own number) played one after another in
the same arena; a boss level is one wave, the boss fight. Killed enemies drop
core particles (`PRESTIGE_CORE_DROPS` by class; a big enemy
`PRESTIGE_BIG_ENEMY_CORES` per swarmer's worth of hp, folded into at most
`PRESTIGE_MAX_DROP_OBJECTS` particles); a troop that walks within
`PRESTIGE_PICKUP_RADIUS` pulls them in. A wave ends the moment the party has
picked up its quota: `PRESTIGE_WAVE_QUOTA` (20) on wave 1 and
`PRESTIGE_WAVE_QUOTA_STEP` (8) more each wave. The pickup sound rises in pitch
as the quota fills (`PRESTIGE_PICKUP_PITCH`). Cores are only the objective:
nothing is kept. Enemies keep coming until the quota is met; a level's
one-shot specials (the pulsar on place 2, the spawner on place 9) come once
a wave at their `at` share of the quota. The levels are described under
"Levels" below.

**The blast.** When a wave's quota is met a ring goes out from the party
(`WaveBlast`, `PRESTIGE_BLAST_SECONDS`): every enemy it passes dies and drops
nothing, every core left on the floor goes, enemies still on their way are
not sent, and the party is healed and the fallen brought back. A line says
the next wave, and it starts `PRESTIGE_WAVE_START_DELAY` later in the same
arena. After the last wave the same blast clears the level, which opens the
next, and the level list comes back (`PRESTIGE_WAVE_END_DELAY` later). If the
party dies the run is over. There is no timer.

**Each wave a little bigger.** Each wave of a level has
`PRESTIGE_WAVE_GROWTH` (1.15) times the enemies alive at once of the wave
before (`Prestige.wave_scale`: 1, 1.15, 1.3225; 1 on a boss level). The
number is set when the wave starts and does not change while it is fought.
Swarmers alive at once are the level's authored swarm (its `spawn_director`
setpoint) times `PRESTIGE_SWARM_ALIVE.base` (0.33) times the wave's scale,
rounded (5, 6 and 7 on level 1), never fewer than `PRESTIGE_SWARM_MIN` (3),
arriving in clumps (`SWARMER_GROUP_MIX`) at most every
`PRESTIGE_SWARM_SPAWN_GAP` seconds. The director's other slots (tanks, small
archers, specials) may have `floor(setpoint * scale)` alive, so a slot only
grows once its scaled setpoint reaches the next whole number. No more than
`PRESTIGE_MAX_ALIVE` enemies are alive at once. Enemy hp does not grow from
wave to wave; the quota does.

**The HUD** at the top: the wave's core bar with "collected/quota" at its left
end, and the line "level N wave W/3" under the bar. A boss level shows only the line.

Difficulty: enemy hp is the authored curve on a level's first wave
(`PRESTIGE_WAVE_HP`, 1) and the same on every wave after (`PRESTIGE_WAVE_HP_GROWTH`, 1);
a boss level's one wave is 1.5 (`PRESTIGE_BOSS_LEVEL_HP`). Enemy damage is as
authored (`PRESTIGE_ENEMY_DAMAGE`). Special enemies have half their hp
(`PRESTIGE_SPECIAL_HP`).

The tree is the Archer's alone for now (`Prestige.UNITS`, 15 nodes),
centred on the +20% damage node and radiating out from it
(`Prestige.LAYOUT`): the Archer hub just above it, Power (three beads, then
Multi-shot) down and to the right, Swift (three beads, then Repeat) down and
to the left, the damage spine straight up with Bloodlust and Splash off it,
and Point blank beside the hub. The steps are small: each Power piece is +20%
damage (1.2, 1.4, 1.6 times), each Swift piece +15% attack speed (1.15, 1.3,
1.45 times), Repeat repeats 20% of attacks (`PRESTIGE_SET_PIECES` replaces
the shop's set numbers), and the two spine nodes are +20% each for the
Archer's own troops (`PRESTIGE_UNIT_DAMAGE`; x1.4 with both). Point blank is
up to 1.6 times the attack speed close in, and the rare nodes that deal a
fixed amount of damage deal 0.8 times it (`PRESTIGE_FIXED_DAMAGE`, following
the first wave's hp). The Archer is level 1 and three troops
(`PRESTIGE_UNIT_TROOPS`). Another unit is one row of `Prestige.UNITS` (with
its own `Prestige.LAYOUT` table, or placed in its quarter by `qx`, `qy`) and
a bigger `Prestige.VIEW`; a party is three units at most.

Saves: the run (`run.prestige_run`) keeps its level, wave, points, tree and
whether the level was started. A selection on the level list is saved when
the player picks a level or changes the tree. "Continue" on the main menu: a
level not started comes back selected on the level list with its tree; a
level started is played again from wave 1 with the same tree (points spent
stay spent). Death and a cleared level clear the saved run. "Restart run"
goes back to the level list with the same level selected and a fresh tree.
"Reset save (hold)" on the main menu wipes the levels cleared and any run.

- `prestige/prestige.lua`: the tree, the levels, quotas, drops, pickups,
  wave scaling and the difficulty curve, with every tuning constant at the
  top.
- `prestige/core_particle.lua`: core particles, their drops, and the
  end-of-wave blast.
- `prestige/level_list_screen.lua`: the level list (the grid, the selected
  level's details and its tree), the start screen; starting a level.
- `prestige/tree_view.lua`: the tree's view (drawn into any rectangle, scaled
  to fit) and the drawing kit both use. Both are drawn at window resolution;
  `prestige/svg_path.lua` reads the tree's icons.
- `prestige/prestige_audio.lua`: their sounds, synthesised (ported from
  smeltworks-idle).
- `world_manager.lua`: `start_next_wave_in_place` and `restore_party`;
  `level_classes/combat_level.lua`: `wave_complete` (the blast) and
  `level_clear`; `spawns/spawnmanager.lua`: the core quota and the caps each
  wave sets.
- `ctrl+g` on the level list gives a point.
- Tests (plain Lua, no LOVE), from the repo root: `lua tests/prestige_tree.lua`,
  `lua tests/level_list_smoke.lua`, `lua tests/tree_view_smoke.lua`,
  `lua tests/wave_flow.lua`, `lua tests/level_design.lua`,
  `lua tests/sc2_stats.lua`, `lua tests/mortar_shell.lua`,
  `lua tests/stompy_pinball.lua`, `lua tests/dart_target.lua`,
  `lua tests/spawner.lua` and `lua tests/enemy_archer_target.lua`.

### Levels

The numbers below are for three Marines at 66 damage a second (3 x 13.5
every 0.61 s, before any tree node; the +20% centre node, always bought,
makes it 79). Enemies other than the swarmer and the dart have armour 25,
so a shot does 10.8 to them: "effective hp" below is hp x 1.25 for them.
Enemy hp follows the authored curve by the level's authored number: x1 on
1-3, x1.2 on 4, x1.96 on 7-9 and x2.24 on 10, so the second row's enemies
have about twice the first row's hp; damage grows +10% a step (x1.2 on 7-9,
x1.3 on 10). Cores per kill are measured against a swarmer on the same level
(`Prestige.drop_count`), so a wave's quota of 20, 28 and 36 cores is close
to 20, 28 and 36 swarmers' worth of hp whatever the enemy, except that a
small special (tank, small archer: five cores for 1.6 swarmers of hp; the
dart: five cores for one) is cheaper. "Seconds" is the quota's effective hp,
killed in the mix the field holds, at 66 dps: time spent shooting, not the
wall-clock length of a wave, which is longer by the walk-ins, the dodging and
the pickups (a guess: two to three times). With the quotas as they are, no
level's wave 1 reaches 30 s of shooting; see the end of this section.
`tests/level_design.lua` prints these figures.

**Place 1 (authored 1): swarmers and a tank.** The first thing a new player
sees, kept as it was: 5, 6 and 7 Zerglings alive and one tank (56 hp, 12
px/s, bumps for 20). Chasers at the Marine's own speed teach kiting and
walking over the cores; the tank is the first thing worth focusing (five
cores for six shots). Wave 1 is about 12 kills, 490 hp, 7 s of shooting;
wave 3 about 24 kills, 14 s. Rewards Swift (attack speed) or Power.

**Place 2 (authored 2): swarmers, small archers and a pulsar.** Ranged
pressure behind a thin swarm (4, 5, 5 alive). Small archers (1, 2, 2) post up
at the edges and creep 30 px toward the middle between aimed shots, so they
end up in range if left alone; a pulsar (269 hp, ten cores) parks once a
wave at 40% of the quota and fires four-way volleys that alternate between
the compass axes and the diagonals. It asks the player to pick targets (an
archer is five cores for six shots, the best trade on the level) and to
stand between the pulsar's lines while shooting the swarm. Wave 1 is about
11 kills, 470 hp, 7 s (plus the pulsar's 336 effective hp for ten cores).
Rewards Power, then Multi-shot.

**Place 3 (authored 3): crossing packs and mortars.** No chasers at all.
Packs of 5-7 Zerglings (6-8, 7-9 on later waves; at most 14, 16, 18 crossing)
enter from an edge every ~6 s in ranks of three and run in a straight line at
where the party stood, out the far side; they hit any troop they run
through. Mortars (1, 1, 2; 196 hp, seven cores) keep to range and drop three
shells round a troop every 6.5 s after a 1.5 s warning. The packs say "get
out of the lane, or hold it and mow the pack head-on" (a pack of six is 18
shots, about 3.7 s, and it closes 159 px in 3.2 s); the mortars punish
holding still, and a pack that gets past is gone with its cores. Wave 1 is
about 14 kills, 700 hp, 11 s. Rewards Multi-shot and Splash (the packs are
dense) and attack speed.

**Place 4 (authored 4): swarmers, darts and splitters.** The last level
before Stompy, at x1.2 hp: 6, 7, 8 Zerglings (5% of them poison swarmers, as
the level had), with darts (1, 1, 2) and splitters (1, 1, 2). A dart locks
onto the nearest troop, cuts straight through the swarm at 54 px/s (faster
than the Marine, so it cannot be outrun) and explodes for 22 in a 28 px
radius; it is 40 hp with no armour, three shots, and five cores if shot down
(none if it explodes). A splitter (168 hp) bursts into three swarmers when it
dies. Picking the dart out of the crowd is the level's skill; splitters are
best popped at range. Running punishes the player here: the dart closes and
the splits fan out. Wave 1 is about 10 kills, 630 hp, 10 s. Rewards Power
(fewer shots per dart), Point blank and Splash.

**Place 5: Stompy (authored 6).** The boss as it stands: a pinball charge
that bounces off the screen's edges, mortar volleys of arcing shells, an
avalanche of rocks every 12 s, and hunter swarmers it summons in threes. One
wave; 3528 hp (x1.5 for a boss level), about 67 s of shooting with armour 25.

**Place 6 (authored 7): tanks and snipers, no swarmers.** Opens with place
2 and has the same feel of a few targets that matter, but nothing chases:
tanks (2, 2, 3; 110 hp, 12 px/s, bump for 20) walk in slowly and snipers (1,
1, 2; 274 hp) wander and aim a red line from anywhere on the map, locking it
0.75 s before a 24-damage shot. Keep moving to slip the line without backing
into a tank; the cores are in the tanks (five for eleven shots). Wave 1 is
four kills, 820 hp, 12 s; wave 3 about seven kills, 24 s. Only two points:
Power or Swift, nothing else.

**Place 7 (authored 8): crossing packs that come back, and lasers.**
Intercept instead of dodge: packs of 4-6 (5-7, 5-8; at most 12, 13, 15
crossing) cross the middle every ~8 s and turn back at the far side, in
formation, until killed; each Zergling is 69 hp here, six shots. Lasers (1,
1, 2; 384 hp, seven cores) charge a beam at a troop for 2 s, lock its line for
the last 1.5 s and fire it for 24 down the whole line. The party has to cut
across a pack's path to shoot it head-on and step off a locked line at the
same time. Wave 1 is about 14 kills, 1370 hp, 21 s. Rewards Multi-shot and
Splash against the packs, attack speed.

**Place 8 (authored 9): roaches and pulse walkers, no swarmers.** Both
want to be close: roaches come in pairs (2, 2, 3; 274 hp) and shoot 24-damage
bolts at 80 px; pulse walkers (1, 1, 2; 274 hp, 20 px/s) burst 55 px around
themselves every 3.2 s after a 0.6 s ring. Both are slower than the Marine
(32 and 20 px/s against 50) and the Marine's range is 159, so the level is
kiting: holding ground is what it punishes. Wave 1 is four kills, 1370 hp,
21 s; wave 3 about seven kills, 37 s. Rewards Power (fewer stops to shoot)
and Point blank only if the player dares.

**Place 9 (authored 10): swarmers, slimes and a spawner.** The last level
before the Dragon, at x2.24 hp: 7, 8, 9 Zerglings (78 hp, six shots), slimes
(1, 1, 2; 439 hp, seven cores) that cross the arena at 14 px/s laying a
poison trail that lasts 30 s, and once a wave, at 25% of the quota, a spawner
(314 hp) that parks inside the edge it came from and hatches six brood (half
a Zergling: 39 hp, three shots, one core each) every 6 s while it has six
or fewer. The slime trails close off the arena the player kites in, the
swarm pins them against the trails, and the spawner is the choice: push
through to kill it, or farm its cheap brood. Brood count among the swarmers
alive, so the swarm thins while the brood are out. Wave 1 is about 11 kills,
1570 hp, 24 s before the spawner. Rewards Splash and Multi-shot for the brood,
Power for the spawner.

**Place 10: the Dragon (authored 11).** The boss as it stands: fire breath
and fire walls. One wave; 7350 hp (x1.4 after Stompy, x1.5 for a boss
level), about 140 s of shooting with armour 25.

On wave 1 times: the quota is a number of cores, and the cores are measured
in swarmers' hp, so a wave's shooting time is about its quota x a swarmer's
hp on that level / 66 (11 s on place 1, 21-24 s on places 7-9), whatever the
enemy. Reaching 30-75 s of shooting would need bigger quotas; place 1 has to
stay as it is and the core rules are unchanged, so the levels are not padded
to that, and pressure comes from what is alive instead.

### How a level is written

A level is an entry in `LEVEL_SPAWN_POOLS` (`spawns/levelmanager.lua`):

```lua
[3] = {
  spawn_director = {
    setpoints = { mortar = 1.6 },          -- slots: how many alive
    crossing = { size = {5, 7}, every = 6, first = 2, packs = 2, aim = 'party' },
    groups = { roach = 2 },                -- optional: how many come at once
  },
  specials = { {type = 'pulsar', at = 0.4} }, -- optional: once a wave
},
```

- `setpoints`: a slot is `swarmer` (the chasing swarm: `Prestige.swarm_cap`,
  setpoint x `PRESTIGE_SWARM_ALIVE.base` x the wave's scale), any enemy type
  by name (`Prestige.slot_cap`: floor(setpoint x the wave's scale), refilled
  as they die), or `special` (a random type from `special_pool`). A
  fractional setpoint grows over the waves: 1.6 gives 1, 1 and 2 alive, 2.6
  gives 2, 2 and 3. Tanks wait for half the swarm to be in when the level has
  a swarm.
- `groups`: a type's group size; by default `Special_Cadence_Group_Size`
  (roaches 2-3, linkers 2, the rest 1), cut to the slot's room.
- `crossing`: packs of Zerglings that cross on a heading instead of chasing
  (`Crossing_Config` in `spawns/spawnmanager.lua`): `size` (rolled, grown by
  the wave's scale), `every` and `first` (seconds), `packs` (packs' worth of
  members alive at once, at the largest size), `reenter` (turn back at the
  far side until killed; otherwise a member that leaves is gone, with no
  cores), `aim` (`'center'` or `'party'`), `spread` (aim jitter, px),
  `spacing`, `width` (members abreast) and `edges`. A pack comes only when it
  fits whole under its cap and `PRESTIGE_MAX_ALIVE`. They count as "Crossing
  pack" on the level list and under their own slot, not the swarm's.
- `specials`: one-shot enemies, once a wave when the wave's collected cores
  reach `at` of its quota.

A level without swarmers must name at least one refilling slot, since
one-shot specials do not come back; `tests/level_design.lua` checks each
wave's field can hold a quarter of wave 1's quota in cores at once.

### Enemies brought over from master

From master (c6754307), with what they need:

- **Dart** (`enemies/regular/dart.lua`, new): a fast angular seeker that
  locks onto the nearest troop, passes through other enemies (the
  `passes_through` check in `Enemy`'s separation), shows a ring round its
  target and explodes before it touches. Ported with its stats (`base_def` 0
  here, so three shots at level 1), round power, colour, size, seek weight,
  and the `draw_body` hook in `Enemy`'s fallback drawing. An exploding dart
  drops no cores.
- **Mortar** (reworked): a slow, knockback-immune walker that keeps to range
  and lobs a three-shell volley every 6.5 s without stopping (in place of a
  channelled cast). Its stats (hp 1.4, speed 0.7) and cadence. Its shells are
  this branch's flat Stomp (`Mortar_Spell` without a `shell_style`).
- **Spawner** (reworked): walks to a park point inside the edge it came in
  by, turns static and hatches six brood every 5 s (plus a 1 s cast) while it
  has room under twelve. Brood are half-hp, half-damage Zerglings
  (`mini_swarmer` in `_set_unit_base_stats`); they drop a core each.
- **Laser** (reworked): a 2 s charge, the last 1.5 s locked, a beam that
  lingers 0.8 s and a body that turns with it. Ported with the enemy-side
  parts of `Laser_Spell` (the beam outlives the cast, `face_beam`, and a
  dead caster's spell now ends; the player-weapon parts were left out).
- **Small archer** (improved): steps 30 px toward the middle between shots,
  down to 70 px from it, and shoots the closest troop
  (`Helper.Target:get_closest_troop`, ported). The archer, goblin archer and
  big goblin archer got the same closest-troop targeting.
- **Splitter** (fixed): its swarmers are sent from the arena's timer (the
  splitter's own timer stops when it dies) and counted as pending spawns;
  here also not when the blast killed it or once a blast has gone off.

Considered and left out: master's tank, swarmer and hunter swarmer changes
(they serve master's level orb, swarm clumping and orb-speed systems, which
this branch does not have), master's critter brood look (no ported enemy
uses it), and master's per-type `hp_scale` (a change to the hp curve).
Tests ported with them: `tests/dart_target.lua`, `tests/spawner.lua`,
`tests/enemy_archer_target.lua`.

### Marine and Zergling

The Archer is a StarCraft II Marine and the swarmer a Zergling (Legacy of
the Void multiplayer, numbers from Liquipedia's unit pages). The source
numbers are the `SC2` block near the top of `combat_stats/combat_stats.lua`:

| | HP | Armor | Damage | Attack cooldown | Range | Speed |
|---|---|---|---|---|---|---|
| Marine | 45 | 0 | 6 | 0.61 s | 5 | 3.15 |
| Zergling | 35 | 0 | 5 | 0.497 s | melee (0.1) | 4.13 |

Times and speeds are the "Faster" game speed values (what SC2 is played at),
not the "Normal" ones, which are 1.4 times slower (`SC2_NORMAL`, kept only
for `tests/sc2_stats.lua` to check against). Distances convert at
`SC2_UNIT_PIXELS = TROOP_MS / 3.15` (about 31.7 px per SC2 unit), so the
Marine's range is about 159 px. Movement is slowed by `SC2_SPEED_SCALE`
(0.5): the Marine moves at 50 px/s. The Zergling's speed is not SC2's: it
moves at `SC2_ZERGLING_SPEED_RATIO` (1) times the Marine, the same 50 px/s. The
Marine hits for 13.5 (`SC2_MARINE_DAMAGE_MULT`, 2.25) at SC2's own 0.61 s
(`SC2_MARINE_FIRE_RATE`, 1), not SC2's 6. Everything else is derived from the block: the archer's
`TROOP_BASE_STATS` (in place of `TROOP_HP`, `TROOP_DAMAGE`, `TROOP_MS` and the
default armour of 25), its cast (`SC2_MARINE_WINDUP`, 0.05 s) and cooldown
(the rest of the 0.61 s), `TROOP_ARCHER_RANGE`, and the swarmer's
`enemy_type_to_stats` multipliers, armour and cooldown. Level 1-3 swarmers
have exactly these numbers; the authored level scaling still applies after.

The Marine's shot is hitscan (`HitscanShot` in
`helper/spells/v2/instants.lua`): as the cast ends the target takes the hit
at once, with a short tracer line. Multi-shot's extra shots hit other enemies
in range. A Zergling hits a troop it touches for its damage every 0.497 s
(`Enemy:update_contact_attack`) instead of bumping into it.

### Dev notes at
design doc:
https://docs.google.com/document/d/1h1HBBKpgfyQK8WC4L8NUQqK6oAXedDW6Qe8LG5zbEEI/edit

unit balance:
https://docs.google.com/spreadsheets/d/1QvwsmUMpfQ2xgpiHGV0wy-ooc-nnkyhdeTN2CoGGme8/edit#gid=0

### LICENSE

All assets have their specific licenses and they are linked to in the game's credits. All code is under the MIT license.
