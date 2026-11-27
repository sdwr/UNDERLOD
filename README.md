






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
Each non-boss level is a countdown (20s, 2s longer each level into the zone);
the boss level ends with the boss. Killed enemies drop core particles that a
troop picks up by walking near them, worth more in later zones, and surviving
a level pays a flat bonus (double for the boss). There is a short pickup window
after each level; what is left on the floor is lost. Cores are paid every
run, so any open zone can be farmed; clearing a zone opens the next. The tree
is the only source of power (units, unit levels and set pieces, one branch per
unit) and can be respecced freely between runs.

- `prestige/prestige.lua`: the tree, prices, zones, drops, the survival bonus
  and the difficulty curve. The tuning constants are at the top
  (`PRESTIGE_ZONE_LEVELS`, `PRESTIGE_CORE_DROPS`, `PRESTIGE_ZONE_CORE_VALUE`,
  `PRESTIGE_LEVEL_SECONDS`, `PRESTIGE_LEVEL_BONUS`, `PRESTIGE_PRICE`,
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
