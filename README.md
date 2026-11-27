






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

There is no shop. The game is a row of zones: a handful of levels with a boss
at the end. A run starts at a zone's first level and plays level after level
until the party dies or the boss falls, and then the prestige tree opens.
Killed enemies drop core particles that a troop picks up by walking near
them, worth more in later zones. Each non-boss level is a race against a
countdown (20s, 2s longer each level into the zone): collect the level's quota
of cores (12, 4 more each level into the zone) before it runs out and the next level starts in the same arena with
the countdown full again; run out of time and the run ends. The boss level has
no countdown and ends with the boss. Clearing a level pays a flat bonus (double
for the boss), and there is a short pickup window after each level; what is
left on the floor is lost. Cores are paid every
run, so any open zone can be farmed; clearing a zone opens the next. The tree
is the only source of power (units, unit damage and set pieces, one branch per
unit) and can be respecced freely between runs. Every unit is level 1: the
Archer is three troops and every other unit one (`PRESTIGE_UNIT_TROOPS`), and
no node adds troops.

A new save clears level 1 and loses on level 2 or 3: enemies have five times
their authored hp (`PRESTIGE_ENEMY_HP`; one and a half on a boss level,
`PRESTIGE_BOSS_LEVEL_HP`) and it climbs each level, so by level 3 three bare
archers cannot kill a quota of swarmers before the countdown
ends. The tree's first node, in its middle, is Double damage
(`PRESTIGE_GATE_DAMAGE`, `PRESTIGE_GATE_PRICE`: 2 cores, what that first lost
level pays). Nothing else in the tree is shown or sold until it is held, and
it is never handed back.

A zone pays 100 cores at most, ever, pickups and level bonuses together
(`PRESTIGE_ZONE_CAP`). A third of the particles picked up and of each level's
bonus is paid as cores (`PRESTIGE_CORE_PAYOUT`), so the cap is several runs;
beating the zone's boss pays whatever is left of it. There is one tree and one purse of cores for every zone, but a zone is
played with no more of the tree than its own cores and earlier zones' could
have bought: the newest nodes past that are switched off there (and shown
dimmed when that zone is picked on the tree screen). A big enemy drops cores by its
hp, a quarter more per point than a swarmer (`PRESTIGE_BIG_ENEMY_CORES`), and
special enemies have half their hp (`PRESTIGE_SPECIAL_HP`).

Every level after that is meant to be a wall the tree breaks one or two nodes
at a time. Enemy hp climbs 1.5 times a level inside a zone
(`PRESTIGE_LEVEL_HP_GROWTH`) and 7 times at each new zone
(`PRESTIGE_ZONE_HP_STEP`), so with the quota growing as well each level asks
for 1.6 to 1.8 times the killing of the one before. The nodes are sized to
match: each piece of an arm multiplies what its unit does by 1.3 to 1.5
(`PRESTIGE_SET_PIECES` replaces the shop's set numbers: Power is +50%, +75%,
+125% damage), a unit's two spine nodes are +50% and +100% damage for its own
troops (`PRESTIGE_UNIT_DAMAGE`; x2.5 with both), the Archer's Point blank is up
to 1.6 times the attack speed close in, and the
rare nodes that deal a fixed amount of damage deal four times it
(`PRESTIGE_FIXED_DAMAGE`). Every node after the first costs 8 to 10 cores
(`PRESTIGE_PRICE`; `PRESTIGE_PRICE_SCALE` moves every price at once).

- `prestige/prestige.lua`: the tree, prices, zones, drops, the survival bonus
  and the difficulty curve. The tuning constants are at the top
  (`PRESTIGE_ZONE_LEVELS`, `PRESTIGE_CORE_DROPS`, `PRESTIGE_ZONE_CORE_VALUE`,
  `PRESTIGE_LEVEL_SECONDS`, `PRESTIGE_LEVEL_QUOTA`, `PRESTIGE_LEVEL_BONUS`,
  `PRESTIGE_UNIT_TROOPS`, `PRESTIGE_UNIT_DAMAGE`, `PRESTIGE_PRICE`,
  `PRESTIGE_PRICE_SCALE`, ...).
- `prestige/core_particle.lua`: the core particles in the arena.
- `prestige/prestige_screen.lua`: the screen between runs, drawn at window
  resolution. `prestige/svg_path.lua` reads its icons.
- `prestige/prestige_audio.lua`: its sounds, synthesised (ported from smeltworks-idle).
- `ctrl+g` on the prestige screen gives 100 cores.
- Tests (plain Lua, no LOVE): `lua tests/prestige_tree.lua` and
  `lua tests/prestige_screen_smoke.lua` from the repo root.

### Dev notes at
design doc:
https://docs.google.com/document/d/1h1HBBKpgfyQK8WC4L8NUQqK6oAXedDW6Qe8LG5zbEEI/edit

unit balance:
https://docs.google.com/spreadsheets/d/1QvwsmUMpfQ2xgpiHGV0wy-ooc-nnkyhdeTN2CoGGme8/edit#gid=0

### LICENSE

All assets have their specific licenses and they are linked to in the game's credits. All code is under the MIT license.
