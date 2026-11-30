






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
one-shot specials (the pulsar on level 2) come once a wave at their `at`
share of the quota.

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
  `lua tests/wave_flow.lua` and `lua tests/sc2_stats.lua`.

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
