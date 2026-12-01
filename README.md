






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

There is no shop. The game starts on the level list: twenty levels in four
rows of five (`PRESTIGE_LEVEL_ROWS`), numbered 1 to 20. A level's number is
its place on the grid, the key of its entry in `LEVEL_SPAWN_POOLS`
(`spawns/levelmanager.lua`), the key its clear is saved under, and what sets
its enemies' hp (`ENEMY_SCALE_BY_LEVEL`). Rows 1 and 3 introduce enemies, one
new thing a level (`LEVEL_INTRODUCES`); rows 2 and 4 combine what came
before and end with a boss: Stompy on 10 and the Dragon on 20
(`BOSS_BY_LEVEL`, read by `Is_Boss_Level`; `level_to_boss_enemy` in
`main.lua` says which boss each sends). Level 1 is open on a new save and
each level opens the next, one chain from 1 to 20
(`PRESTIGE_LEVEL_UNLOCK`). Which levels are cleared, and the last level
played, are the only things kept between runs.

**Before a level: the tree.** The level list shows the levels as a grid of
tiles, four rows of five, with lines along the chain that opens them: along
each row, and from the end of a row down into the gap under it, across, and
down into the start of the next (lit once the next is open). A tile is dim
with a padlock while locked, has a bright edge when open, is green with a
tick when cleared. Under its number an introduction level's tile says what
it brings ("New: Laser", in violet, with a violet mark at the tile's top), a
combination level's its waves ("3 waves"), and a boss level's its boss, with
an ember edge. Under the grid are the selected level's details (what it is
and sends, what its XP is multiplied by and whether its first-clear bonus
is still there, the points and the XP bar, and "Start level", or enter); on the right its prestige tree, drawn at up to
`TREE_VIEW_MAX_SCALE` (1.5). The level selected when the list opens is the
last one played if it is still open, otherwise the lowest open level not yet
cleared.

**The tree and XP.** There is one tree for the whole save
(`state.prestige.tree`, beside `cleared`), the same whichever level is
selected, and any number of its points can be spent on any level. Points
come slowly, as XP (`state.prestige.xp`): each point is one XP bar, and
each bar costs more than the one before (`PRESTIGE_XP_BAR`: 40, 110, 180,
250 ...; n points need 40n + 35n(n - 1) XP: 3 points 330, 8 points 2280,
16 points 9040). XP comes from every core picked up in a level, its value
times the level's multiplier (`PRESTIGE_XP_MULT`: x1 on level 1, +0.06 a
place, x2.14 on level 20), win or lose, the moment it is picked up; cores
still on the floor when a wave's blast goes out pay nothing. A miniboss
wave and a boss level drop no cores, so the kill pays what it would have
dropped (the Great Mortar 70 cores, the second miniboss 100 by the
big-enemy rule; a boss `PRESTIGE_XP_BOSS` = 84, a whole level). Clearing a
level pays `PRESTIGE_XP_CLEAR` (10 cores' worth) every time and
`PRESTIGE_XP_FIRST_CLEAR` (20) more the first time, both times the
multiplier. The debug arena pays nothing. Points free to spend are the
points earned less those held; nodes are bought and handed back freely on
the level list (a respec costs nothing; a node others hang from is kept,
and so is the Archer), never during a level. A fresh save has no XP and no
points, so level 1 is first played with the Archer alone. The level list
shows the points and a bar of the XP towards the next ("2 points", "140 /
250 xp"); after a run its note says what the run earned ("+118 xp (84
cores, 11 clear, 22 first clear), +1 point"). In a level a small "+1
point" rises over the party when a core fills a bar; there is no XP bar
in a level.

The pace (`tests/prestige_tree.lua` prints it): a three-wave level is 20 +
28 + 36 = 84 cores; a clean clear pays (84 + 10 + 20) x the multiplier,
114 on level 1 and 244 on level 20. Points coming into each level, against
the old fresh-tree points a level gave:

| Into level | 2 | 3 | 5 | 8 | 10 | 12 | 15 | 18 | 20 |
|---|---|---|---|---|---|---|---|---|---|
| First try every time | 1.7 | 2.5 | 3.7 | 5.2 | 6.1 | 6.8 | 8.0 | 9.2 | 9.9 |
| Three tries a level | 2.3 | 3.3 | 4.9 | 6.7 | 7.9 | 8.7 | 10.2 | 11.8 | 12.7 |
| Old fresh tree | 3 | 4 | 6 | 7 | 9 | 10 | 12 | 15 | 16 |

("Three tries": two lost tries each picking up half the level's cores, a
lost boss fight paying nothing, then a clean clear.) Both targets cannot
be met at once: three tries pay at most twice a clean clear's cores, and
as bars rise twice the XP buys less than twice the points; the numbers
split the difference: half the old table early and two thirds late at
the first try every time, the old table early and four fifths of it late
at three tries. A lost level-1 try that picked up 40 cores (wave 1's 20
and most of wave 2's 28) fills the first bar, so the second try has a
point.

**A level** is three waves (`PRESTIGE_LEVEL_WAVES`; `PRESTIGE_LEVEL_WAVES_BY_LEVEL` gives a level its own number) played one after another in
the same arena; a boss level is one wave, the boss fight. Killed enemies drop
core particles (`PRESTIGE_CORE_DROPS` by class; a big enemy
`PRESTIGE_BIG_ENEMY_CORES` per swarmer's worth of hp, folded into at most
`PRESTIGE_MAX_DROP_OBJECTS` particles); a troop that walks within
`PRESTIGE_PICKUP_RADIUS` pulls them in, and each pays XP at once. A wave
ends the moment the party has picked up its quota: `PRESTIGE_WAVE_QUOTA`
(20) on wave 1 and `PRESTIGE_WAVE_QUOTA_STEP` (8) more each wave
(`Prestige.wave_quota`). The pickup sound tells how near the quota is: its
pitch goes from 0.7 to 2.4 as the quota fills (`PRESTIGE_PICKUP_PITCH`),
its volume from 0.14 to 0.26 (`PRESTIGE_PICKUP_VOLUME`), and a bright copy
an octave up fades in over it to 0.16 with the square of the share
(`PRESTIGE_PICKUP_BRIGHT`), so the last few cores ring. Enemies keep
coming, refilled up to the wave's caps, until the quota is met; a level's
one-shot specials (used now only by the benched levels: the hive's
spawner, the archer wall's pulsar) come once a wave at their `at` share of
the quota. Swarmers walk in from off screen; every other enemy, the tank
too, comes up on the stage under a telegraph (a tank or a special killed
is replaced the same way). The levels are described under "Levels" below.

**The blast.** When a wave's quota is met a ring goes out from the party
(`WaveBlast`, `PRESTIGE_BLAST_SECONDS`): every enemy it passes dies and drops
nothing, every core left on the floor goes, enemies still on their way are
not sent, and the party is healed and the fallen brought back. A line says
the next wave, and it starts `PRESTIGE_WAVE_START_DELAY` later in the same
arena. After the last wave the same blast clears the level, which opens the
next, and the level list comes back (`PRESTIGE_WAVE_END_DELAY` later). If the
party dies the run is over. There is no timer.

**Miniboss waves.** A level may end with a miniboss in place of a core
quota (`PRESTIGE_MINIBOSS_WAVES` in `prestige/prestige.lua`: level, wave,
type, name, xp_cores; now levels 5 and 15, wave 3). On that wave
`Prestige.wave_quota` is nil and `Prestige.miniboss` gives the miniboss.
As the wave starts (after the usual beat) the arena names it in the middle
of the screen with a cue, and it comes up on the stage, not in from off
screen: a red telegraph on the ground at least 110 px from every troop and
60 px from the screen's edges, and the miniboss there 1.35 s later
(`SpawnManager:spawn_miniboss`, `Spawn_Emerging_Miniboss`). The level's own spawning is off for the
wave: in its place the miniboss's escort (the entry's `escort`, or
`PRESTIGE_MINIBOSS_ESCORT`: three loose swarmers), director setpoints that
are the number alive as written, not grown by the wave's scale and with no
floor, refilled as they die (`SpawnManager:init_spawn_pools`, `slot_cap`,
`swarm_setpoint`). No packs, no other slots, no one-shot specials; `escort =
{}` is the miniboss alone. No cores drop on a miniboss wave (`Spawn_Core_Drops` only drops on a
wave with a quota); the miniboss's kill pays its `xp_cores` (70 and 100)
instead. The wave is won the moment the miniboss dies
(`SpawnManager:quota_met` is its death): the usual blast, the party
restored, the level cleared. Dying to it loses the run, as ever. The HUD's
bar is then the miniboss's hp in red, its name at the left where the count
was, draining as it is hurt (`Wave_Hud` in `ui/progress_bar.lua`). On the
level list a miniboss level's tile has a red diamond in its bottom-left
corner, and its details say "3 waves: collect 20 and 28 cores, then kill
the Great Mortar." (`Level_Waves_Line`). More levels: one line each in
`PRESTIGE_MINIBOSS_WAVES`.

The minibosses are made from the enemy their level introduces
(`Miniboss_Variant` in `enemies/miniboss/variant.lua`: the base type's
functions, its tuning fields set before its own init, the `miniboss`
class, a name, its own colour, an outline, a bigger body, size `miniboss`
34 x 34 against a special's 18). The `miniboss` class now moves, takes
type stats, shows a windup ring, ignores knockback and plays the special
enemies' cue as a special enemy does; its hp is `MINIBOSS_HP` (400) by the
level's scale times its type's `hp`, not halved as specials are.

- **Great Mortar** (level 5; `great_mortar`): red with a gold outline,
  drawn 1.45 times the mortar. 400 x 1.2 x 2.94 = 1411 hp, armour 25, 14
  px/s as the mortar. Every 5 s (the mortar: 6.5) two volleys at once, each
  at its own random troop, of two to four shells (one to three), 0.9 s
  apart (1.2), 34 px across (25), scattered up to 45 px (35); 22 a shell,
  17.6 through a troop's armour, so a troop caught by a whole volley loses
  35-70 of its 125.
- **Great Sprayer** (level 15; `great_sprayer`, in place of the Great
  Pulse Walker, which stays in the code but in no level): orange with a
  white outline, drawn 1.8 times the sprayer, and like it stationary where
  it rose. 400 x 2 x 4.2 = 3360 hp, armour 25. Two streams: two shots every
  0.35 s (5.7 a second, the sprayer's 2.9), each 12 x 6 (8 x 4), 65 px/s,
  20.8 a hit (16.6 through armour). At 100 px it hits three spread troops
  about 0.3 times a second, 5 hp a second; about 13 shots in the air, at
  most 26.

**Each wave a little bigger.** Each wave of a level has
`PRESTIGE_WAVE_GROWTH` (1.15) times the enemies alive at once of the wave
before, and later levels have more alive on every wave: times
`PRESTIGE_LEVEL_ALIVE` (x1 on levels 1-5, the first introductions as they
were tuned, then +5% a level: x1.05 on 6, x1.2 on 9, x1.5 on 15, x1.7 on
19). Both are the wave's scale (`Prestige.wave_scale`: level x 1, 1.15,
1.3225; 1 on a boss level), which the loose swarm, the director's slots and
the packs (their caps and their sizes) all read; a miniboss wave's escort
and a boss's summons are as written. The quotas do not change: more alive
makes the cores come faster, not more of them. The number is set when the
wave starts and does not change while it is fought. The busiest field is
level 18's last wave, 62 alive (58 in packs), under `PRESTIGE_MAX_ALIVE`
(70); no level reaches it. With more specials coming up on the stage, the
spot for one keeps clear of the troops first when the spacing rule cannot
also be met (`Emerge_Point`).
Swarmers alive at once are the level's authored swarm (its `spawn_director`
setpoint) times `PRESTIGE_SWARM_ALIVE.base` (0.33) times the wave's scale,
rounded (5, 6 and 7 on level 2), never fewer than `PRESTIGE_SWARM_MIN` (3),
arriving in clumps (`SWARMER_GROUP_MIX`) at most every
`PRESTIGE_SWARM_SPAWN_GAP` seconds. The director's other slots (tanks, small
archers, specials) may have `floor(setpoint * scale)` alive, so a slot only
grows once its scaled setpoint reaches the next whole number, except that on
a level's last wave (an ordinary one: not a miniboss wave, a boss level or
the debug arena) every such slot has at least one more than on wave 1, so
the last wave always has more special enemies (`Prestige.wave_slot_cap`:
a setpoint of 1 gives 1, 1 and 2); one that comes
up on the stage (every type but the swarmer, the tank too) counts as alive
from its telegraph on, so a slot never sends a second while the first is
rising. **A wave's specials are staggered:** when a wave has more of them
(every slot but the swarm, at its caps) than its opening,
`PRESTIGE_SPECIAL_OPENING` (3 on levels 1-10, 4 from 11), only that many
come up at its start and the rest follow `PRESTIGE_SPECIAL_BATCH` (2) at a
time every `PRESTIGE_SPECIAL_STAGGER` (3) seconds (`Prestige.special_released`,
`SpawnManager:special_plan` and `slot_allowance`). The order is round-robin
over the slots, the level's introduced type first, so the opening has one
of each type where it can and a batch is two different types. A special
killed meanwhile is replaced at once, but what is not released yet is not
room. Swarmers, packs, miniboss waves and boss levels are not staggered.
It touches the last wave of 1-4 and 6-7 (4 specials: 3, then 1 at +3 s),
8's waves 2-3 and 9's wave 1 (4: +3 s), 9's waves 2-3 (7: +6 s), 11, 12,
16 and 18's last wave (5: 4, then 1 at +3 s), 13 and 14 (5, 6, 7: +3, +3,
+6 s), 17 (6, 6, 9: +3, +3, +9 s) and 19 (7, 9, 10: +6, +9, +9 s). No more than `PRESTIGE_MAX_ALIVE` enemies are alive at once. Enemy
hp does not grow from wave to wave; the quota does.

**The HUD** at the top: the wave's core bar with "collected/quota" at its left
end, and the line "level N wave W/3" under the bar. A miniboss wave's bar is
the miniboss's hp, with its name. A boss level shows only the line.

Difficulty: enemy hp is the curve by level number (the table under
"Levels") on a level's first wave
(`PRESTIGE_WAVE_HP`, 1) and the same on every wave after (`PRESTIGE_WAVE_HP_GROWTH`, 1);
a boss level's one wave is 1.5 (`PRESTIGE_BOSS_LEVEL_HP`). Enemy damage is as
authored (`PRESTIGE_ENEMY_DAMAGE`). Special enemies have half their hp
(`PRESTIGE_SPECIAL_HP`).

The tree is the Archer's alone (`Prestige.TREE`, made by
`Prestige.tree_nodes` in `prestige/prestige.lua`: 47 nodes to buy round
the Archer, 17 notables and 30 filler beads). The Archer sits in the
middle: free, held when a level's tree opens, never handed back, and worth
nothing by itself (it is three level-1 troops, `PRESTIGE_UNIT_TROOPS`). The
tree is a web round it, with four sides, each for one kind of trouble, so
that points go on the situation a level brings rather than on more of the
same number. A filler bead is the first step each way out of the middle,
then that side's first notable (Focus, Splash, Bloodlust, Frost): the
first three points are a bead, a notable and one more step. From there the
notables are scattered at different distances, with one to three beads on
every path between two of them:

- straight on along the side: Precision and Frost Nova two beads out,
  Multi-Shot and Point blank one;
- the inner web: one bead between each two neighbouring first notables
  (Focus to Splash, Splash to Frost, Frost to Bloodlust, Bloodlust to
  Focus), so changing side near the middle costs a point;
- the diagonals: from each of those beads two more out to a corner
  notable, the strong ones: Giant slayer between Focus and Spread, Storm
  between Spread and Control, Curse between Control and Frenzy, Repeat
  between Frenzy and Focus. Three beads from a first notable;
- the outer web: one bead between each two neighbouring outer notables
  (Precision, Giant slayer, Multi-Shot, Storm, Frost Nova, Curse, Point
  blank, Repeat and round again), so a corner is also one bead on from the
  notable either side of it.

A node that only deepens another (Deep focus, Wide splash, Volley, Blood
rush) hangs off that node alone, so it can never be held without it. Mend
sits beside Frost and also reaches the diagonal towards Curse. Every node
costs a point. A notable is meant to be worth about a fifth more of
something in its own situation; a filler bead is plain and boring on
purpose, +5% damage or +5% move speed, a quarter of a notable or less, so
the notables stay the prizes. No node is a flat attack-speed bonus. Every
number is a constant at the top of `prestige/prestige.lua`, with the
arithmetic beside it, and the tooltips are made from them. The places are
written on a small grid in `Prestige.tree_nodes` and spread out by
`PRESTIGE_TREE_SPREAD` (1.3).

| Branch | Node | What it does | Hangs off |
|---|---|---|---|
| Focus (up): single targets | Focus | each arrow hit marks the enemy: +5% damage taken from the party per mark, up to 4 (+20%); the marks fall off 3 s after the last arrow (`PRESTIGE_FOCUS`) | Archer, through a bead |
| | Deep focus | up to 8 marks (+40%) | Focus |
| | Precision | 20% crit chance, double damage (Precision set) | Focus, through two beads; one bead from Giant slayer and from Repeat |
| | Giant slayer | +25% damage to enemies with at least 5 swarmers' hp on the level (`PRESTIGE_GIANT`) | the corner between Focus and Splash, three beads from either; one bead from Precision and from Multi-Shot |
| Spread (right): crowds | Splash | 40% of each arrow's damage to the other enemies within 15 px | Archer, through a bead |
| | Wide splash | the splash reaches 1.5 times as far (22.5 px) | Splash |
| | Multi-Shot | two more arrows to the sides each shot, at 25% damage | Splash, through a bead; one bead from Giant slayer and from Storm |
| | Volley | the side arrows deal 50% | Multi-Shot |
| | Storm | 25% of arrow hits throw chain lightning: 8 damage to up to 4 enemies within 60 px, shocking each | the corner between Splash and Frost, three beads from either; one bead from Multi-Shot and from Frost Nova |
| Frenzy (left): tempo | Bloodlust | each kill: +5% attack speed for 5 s to every troop, 5 stacks (+25%) | Archer, through a bead |
| | Blood rush | each Bloodlust stack also +5% move speed | Bloodlust |
| | Point blank | attacks 1.1 / 1.2 / 1.4 times as fast with an enemy within 130 / 100 / 60 px (`PRESTIGE_POINT_BLANK`) | Bloodlust, through a bead; one bead from Curse and from Repeat |
| | Repeat | 20% chance to loose a second arrow at the target | the corner between Bloodlust and Focus, three beads from either; one bead from Point blank and from Precision |
| Control (down): staying alive | Frost | arrows chill: an enemy hit moves 30% slower for 4 s | Archer, through a bead |
| | Mend | every 5 s a healing chain: 18 hp to the most hurt troop and on to up to 3 | Frost; also the first bead of the diagonal towards Curse |
| | Frost Nova | when enemies come within 45 px of the party, a nova 0.75 s later chills every enemy within 48 px; every 5 s at most | Frost, through two beads; one bead from Storm and from Curse |
| | Curse | every 5 s, curses the enemies within 50 px of one near the party for 10 s: +20% damage taken from the party (`PRESTIGE_CURSE_DAMAGE`), -40% armour | the corner between Frost and Bloodlust, three beads from either (two from Mend); one bead from Frost Nova and from Point blank |
| Fillers: the sides | `focus_b0..2`, `spread_b0..1` | +5% damage each (`PRESTIGE_FILLER.damage`) | the first step out of the middle, and between the side's notables |
| | `frenzy_b0..1`, `control_b0..2` | +5% move speed each (`PRESTIGE_FILLER.move`) | the same |
| Fillers: between the sides | `in_ne`, `in_se`, `in_sw`, `in_nw` | damage (ne, se) or move speed (sw, nw) | between two neighbouring first notables |
| | `ne_1..2`, `se_1..2`, `sw_1..2`, `nw_1..2` | damage towards Focus and Spread, move speed towards Frenzy and Control | the diagonals out to the corners |
| | `out_n_ne`, `out_ne_e`, `out_e_se`, `out_se_s`, `out_s_sw`, `out_sw_w`, `out_w_nw`, `out_nw_n` | the same split; fifteen damage beads and fifteen move speed in the whole tree | between two neighbouring outer notables |

Why the branches: **Focus** is the answer to tanks, minibosses and bosses
and is weak against the swarm by its nature: a level-1 swarmer still takes
three arrows with Focus (16.5 + 17.3 < 35), a tank five instead of six, a
laser 13 instead of 15 (12 with Deep focus), and a boss takes 1.4 times the
damage with both. Its marks show as small orange pips over the enemy's
head. **Spread** is for the swarm: Splash turns a swarmer next to the one
hit from three arrows into two; Multi-Shot's side arrows find someone in a
crowd and nothing in the open; Storm is +12% on one target and up to +48%
in a crowd. **Frenzy** is attack speed only when it is earned: Bloodlust by
killing, Point blank by standing close (nearly every shot is within the
95 px range, so 1.2 times; 1.4 with an enemy inside 60 px), Repeat a fifth
more arrows. **Control** keeps the swarm off the party: a 30% slow on
every enemy an arrow touches, a slowing nova round the party, the curse
(which also turns a cursed level-1 swarmer into two arrows), and a heal.
The beads are the plain stuff in between, spread through the whole tree:
four by the middle, four between the first notables, and the rest on the
paths further out. Filler beads add up (+5%, +10% ...) and multiply with
everything else. +5% damage is kept under the level-1 swarmer's breakpoint:
two arrows kill a 35 hp swarmer from +6.1%, so one bead leaves it at three
arrows and two beads make it two (a +10% bead would be that breakpoint by
itself, a notable's worth on levels 1-3). Move speed goes on the troops'
base speed, so Bloodlust's Blood rush stacks multiply on top (four move
beads and five stacks: 100 x 1.2 x 1.25 = 150 px/s). They are granted by
`Prestige.troop_rules`, which puts their sums on a troop as it is made
(`filler_damage`, `filler_move`), and read once by `_set_unit_base_stats`
in `combat_stats/combat_stats.lua`: no cost per frame. A bead's tooltip
also says what the beads of its kind held come to. The tree's box is
`Prestige.VIEW` 700 x 740: the level list draws it at about 1.3 on a
1920x1080 window and 1 on 1440x810.

What the nodes are made of: the set nodes put one item carrying their set
on the Archer (`Prestige.build_units`, any number of them; set bonuses count
the pieces, `PRESTIGE_SET_PIECES` retunes Power, Precision and Repeat).
Point blank, Focus, Deep focus and Giant slayer are rules of the unit's
own (`Prestige.unit_has_perk`): Point blank is the close-range attack speed
(`Helper.Unit:distance_multiplier_for`, its speeds written over
`DISTANCE_TIER_TO_COOLDOWN_MULTIPLIER`), and the other three, with Curse's
+20%, are the party's hit rules: a troop reads them once when it is made
(`Prestige.troop_rules`), and `Helper.Damage:apply_hit` calls
`Prestige.party_hit` only for a troop that holds one, so without them a hit
costs one field read. Focus's marks are two numbers on the enemy
(`focus_stacks`, `focus_until`), not a buff table. Bloodlust is +5% a
stack now (`PRESTIGE_CONSTANTS`; it was 8%), and Point blank's top speed
1.4 (it was 1.6). The rare nodes that deal a fixed amount of damage deal
0.8 times it (`PRESTIGE_FIXED_DAMAGE`, following the first wave's hp), so
Storm's chain is 8.

Saves: the save's state (`state.prestige`: cleared levels, the last
level played, XP and tree) is written by `Prestige.save` where the game
saves anyway: at every wave's end and the level's end
(`Prestige.wave_cleared`), at a death (`Prestige.run_lost`), when a level
is left by any way (`WorldManager:on_exit`, the pause menu's main menu
button too), and after each change on the level list. A core's XP is added
in memory only (it is picked up many times a second). Closing the window
during a level loses the XP since the last wave's end. The run
(`run.prestige_run`) keeps its level, wave, whether it was started, its
tally and the layout it was saved under (see the end of "Levels" for saves
from the ten-level layout). A selection on the level list is saved when the
player picks a level or changes the tree. "Continue" on the main menu: a
level not started comes back selected on the level list; a level started
is played again from wave 1. Death and a cleared level clear the saved
run. "Restart run" goes back to the level list with the same level
selected. "Reset save (hold)" on the main menu wipes the levels cleared,
the XP, the tree and any run.

Old saves: a save from before XP keeps its cleared levels and is given the
XP clean clears of them would have paid (cores, clear and first-clear
bonus: `Prestige.migrate_xp`), with the Archer alone held; a saved run's
own tree and points (when each run had its own) are dropped, and the run
is not started, so it opens on the level list (`Prestige.resume`). A saved
tree's unknown or cut-off nodes are dropped when it is read
(`Prestige.tidy_tree`).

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
  `lua tests/archer_swarmer_stats.lua`, `lua tests/mortar_shell.lua`,
  `lua tests/stompy_pinball.lua`, `lua tests/dart_target.lua`,
  `lua tests/spawner.lua`, `lua tests/enemy_archer_target.lua` and
  `lua tests/small_archer_shoots.lua`.

### Levels

Twenty levels in four rows. Rows 1 and 3 are introductions: each level
brings one enemy no earlier level had (`LEVEL_INTRODUCES`; level 1 brings
three, the swarmer, the small archer and the tank, and level 3 a new form,
the chasing pack), in company only with what came before it, gentlest
first. A tile names what its level brings ("New: Pulsar"), or counts it
when there are more than two ("New: 3 enemies"; the details name them). Rows 2 and 4 combine what the
introductions brought, at least three types a level, rising toward a boss:
Stompy on 10, the Dragon on 20. `tests/level_design.lua` checks this against the configs (what
each level sends, `Level_Uses`), and prints the figures below.

**The numbers.** For three Archer troops at 99 damage a second (3 x 16.5
every 0.5 s, before any tree node; the Archer in the tree's middle adds
nothing, and every node is a choice). Enemies other than the swarmer and the dart have armour 25,
so an arrow does 13.2 to them: "effective hp" is hp x 1.25 for them. Cores
per kill are measured against a swarmer on the same level
(`Prestige.drop_count`), so a wave's quota of 20, 28 and 36 cores is close
to 20, 28 and 36 swarmers' worth of hp whatever the enemy, except that a
small special (tank: five cores for 1.6 swarmers of hp; dart: five for one)
is cheaper. "Seconds" is the quota's effective hp, killed in the mix the
field holds, at 99 dps: time spent shooting, not the wall-clock length of a
wave, which is longer by the walk-ins, the dodging and the pickups (a guess:
two to three times). The splitter's three swarmers are not counted in the
mix, so its levels' times are a little high.

**Enemy hp by level** (`ENEMY_SCALE_BY_LEVEL` and `POST_BOSS_HP_MULT` in
`combat_stats/combat_stats.lua`: base x (1 + 0.2 x scale), x1.25 after
Stompy; damage +10% a scale step). It never falls and never rises more than
a quarter from one level to the next:

| Levels | 1-3 | 4-6 | 7-9 | 10 | 11-12 | 13-15 | 16-17 | 18-19 | 20 |
|---|---|---|---|---|---|---|---|---|---|
| Scale | 0 | 1 | 2 | Stompy | 2 | 3 | 4 | 5 | Dragon |
| Enemy hp | x1 | x1.2 | x1.4 | 3528 | x1.75 | x2 | x2.25 | x2.5 | 9450 |
| A swarmer | 35 | 42 | 49 | | 61 | 70 | 79 | 88 | |

The boss slots keep the enemy scale their boss had
before (1 for Stompy, 3 for the Dragon), which only touches what a boss
summons. Stompy is 1400 x 1.68 (`BOSS_HP_MULT_BY_TYPE`) x 1.5 (a boss
level's one wave, `PRESTIGE_BOSS_LEVEL_HP`) = 3528 hp, as it was. The Dragon
is 1400 x 1.25 (after Stompy) x 3.6 x 1.5 = 9450 (it was 7350 as the tenth
level; it now comes after nine more levels).

**Points before a level**: there are none by level any more; points are
earned as XP and the tree is the save's (see "The tree and XP" above). The
level notes below speak of the points a player who needs three tries a
level has there (5 on level 5, 8 on level 10, 10 on level 15, 13 on level
20), the pace the XP is tuned to.

#### Introductions, 1-5

**1: swarmers, small archers and a tank.** The first thing a new player
sees, on a fresh save with no points, and the one level that brings three
things: the three everything after builds on. Loose Zerglings (4, 5, 5; 35
hp, three arrows, one core) chase at 50 px/s, half the Archer's pace, and
bite; small archers (1, 1, 2; 56 hp, five arrows, five cores) come up on the
stage at least 110 px from the party, post up where they rose, shoot the
nearest troop every 3 s and step 30 px toward the middle between shots; a
tank (1, 1, 2; 77 hp, six arrows, five cores, 12 px/s) comes up and walks
at the party. Kite the swarm, walk out to the archer, focus the tank.
Wave 1 is about 9 kills, 440 hp, 4 s of shooting; wave 2 about 13 kills,
640 hp, 6 s; wave 3 about 13 kills, 730 hp, 7 s. What comes in, at x1.3
enemy damage and through a troop's armour (x0.8), against three 125-hp
Archers: a bolt 13 (10.4) every 3 s an archer, 3.5 dps if every bolt lands
(they fly at 70 px/s from 110 px or more, so most can be walked out of); a
bite 6.5 (5.2) every 0.5 s, 10.5 dps for each swarmer on a troop; the
tank's bump 20, then it stands 0.8 s, so only a party that stands still is
bumped. A guess: wave 1 (about 15 s) costs 50-100 of the party's 375 hp,
wave 3 (about 25 s, two archers and two tanks) 175-275; the blast heals
the party after each. Rewards Spread or Frenzy, and Focus for the tank and the archers.

**2: the pulsar.** Back from the bench as the second level's new enemy,
with the loose swarm (5, 6, 7) and level 1's tanks (1, 1, 2). One pulsar at
a time on waves 1 and 2 and two on the last (a slot, refilled through its
telegraph when one is killed) comes up on the stage and stands
where it rose: every 2.5 s, after a 0.8 s cast, four shots at once along
the compass, the cardinals then the diagonals in turn (26 a shot, 20.8
through armour, 75 px/s, 14 x 5; nothing aimed). 268.8 hp (280 x 0.5 x
1.92), twenty-one arrows, ten cores, big to Giant slayer (five swarmers'
hp, 175 here). Stand off its lines and walk in on a diagonal while the
cardinals fly, with the swarm pushing the party across them and the tank
walking it into them. A slot rather
than a one-shot special, so the lesson is on the field all wave and its
ten cores make it the target worth walking to. Its shots are enemy
projectiles, so they go with the wave's blast. Wave 1 is about 7 kills,
610 hp, 6 s; wave 2 about 11 kills, 860 hp, 9 s; wave 3, two pulsars
crossing their lines, about 11 kills, 1080 hp, 11 s. Rewards Focus and Giant slayer.

**3: chasing packs, small archers and a tank.** No new enemy: a new form
of the swarmer. Zerglings come as tight bunches of 8-12 (9-14, 11-16 on
later waves) every ~9 s, as long as the whole pack fits under the packs'
cap of 18, 20 and 23 members, and hunt the party at 25 px/s, never
leaving; level 1's small archers (1, 1, 2) shoot from where they rose and
its tanks (1, 1, 2) walk in. Backing away from a pack walks into an archer's
line, and walking out to an archer means going round a pack and the tank:
the push and the poke together, with the pulsar left out. Wave 1 is about
14 kills, 570 hp, 6 s; wave 2 about 20.5 kills, 810 hp, 8 s; wave 3 about
23 kills, 950 hp, 10 s. Rewards Spread and Bloodlust.

**4: the laser.** Lasers (1, 1, 2; 235 hp at x1.2: eighteen arrows through
armour, seven cores) come up out of the ground at least 110 px from every
troop, so out of the Archer's 95 px range, aim at a troop for 2 s with the
line locked for the last 1.5 s, fire down the whole line for 22 and do it
again every ~4 s. Unlike the archer they never come to the party: their
cores are the best on the level, and taking them means walking out, past
the swarm (4, 5, 5) and around the tanks (1, 1, 2) of level 1, while
stepping off the line. Wave 1 is about 7.5 kills, 720 hp, 7 s; wave 3 about
11 kills, 1280 hp, 13 s. Rewards Focus and Giant slayer (burst a laser
before its next beam) and Frost for the swarm.

**5: the mortar.** Mortars (1, 1, 2; 235 hp, eighteen arrows, seven cores)
keep to range and lob one to three shells (rolled each volley), 1.2 s apart, round a troop every 6.5 s;
each is seen in flight and lands after 2.4 s, its ground warning showing for
the last second or so. A thin loose swarm (4, 5, 5) keeps the party moving,
which is also the answer to the shells, and a tank (1, 1; 92 hp, seven
arrows) walks the party into them. Last of the five because it is the
first thing that punishes standing still anywhere, and the combinations
lean on it. Wave 1 is about 7.5 kills, 720 hp, 7 s; wave 2 about 11.5 kills, 10
s. Wave 3 is a miniboss wave: the Great Mortar (below) comes with three
loose swarmers and nothing else, and the level is cleared when it dies:
1411 hp, 1764 effective, 18 s at 99 dps, 11 s at the 159 dps of five
points on the Focus side (the three-tries pace on the third try: its
three beads, Focus and Deep focus: 1.4 x 1.15), about 14 s with a fifth of
the arrows going to the swarmers (a guess). Its two volleys at once are the level's lesson at its
loudest: never stand still. Rewards Focus (fifteen arrows a mortar, fewer
with Giant slayer, and the miniboss).

#### Combinations, 6-9

**6: crossing packs, mortars and small archers (packs + 5 + 3).** No
chasers. Crossing packs are a form of the swarmer and need no introduction:
bunches of 8-12 (10-13, 11-15; at most 34, 39, 45 crossing, x1.05 for the
level; 42 hp, three arrows) enter every ~6 s and walk at 26 px/s at where the party stood, out
the far side, cores and all. Mortars (1, 1, 2) shell the ground under the
party, so holding the lane costs, and small archers (1, 1, 2; 67 hp) that
come up away from the party keep chipping, so the best cores are out across
the lanes.
Step out of a lane or mow the pack head-on; a pack that gets past is gone.
It had two mortars from wave 1 before the archers came in; it has one now.
Wave 1 is about 16 kills, 780 hp, 8 s; wave 3 about 25 kills, 14 s.
Rewards Spread and Frenzy.

**7: crossing packs that come back, lasers and a tank (packs + 4 + 1).**
Intercept instead of dodge, at x1.4 hp and x1.1 alive: bunches of 7-10
(8-11, 9-13; at most 29, 34, 39) cross the middle every ~6 s and turn back at the far side until
killed; each Zergling is 49 hp, three arrows. Lasers (1, 2, 2; 274 hp) come
up away from the party and stay, so a laser's line covers the packs' lanes
wherever it rose. A tank (1, 1, 2; 108 hp, nine arrows) follows the party through
the lanes, so waiting in a gap is not free; it is also the cheapest cores
on the field, so the quota fills no slower than before. Cut a pack's path
while stepping off the line, and walk to the laser in a gap. Wave 1 is
about 15 kills, 925 hp, 9 s; wave 3 about 26 kills, 17 s. Rewards
Spread against the packs, Giant slayer for the lasers.

**8: chasing packs, lasers and mortars (3 + 4 + 5).** Level 3's slow mass
(x1.15 alive: packs of 9-14, at most 20, 23, 27) pushes the party back,
and backing away has to dodge a laser's line (1, 2, 2) and the shells (1,
2, 2 mortars) at once: the first
level where the way out is itself dangerous. Wave 1 is about 12.5 kills,
980 hp, 10 s; wave 3 about 19 kills, 18 s. Rewards Spread against the
packs, Focus for the standing targets.

**9: everything that hurts from where it stands, before Stompy (2 + 3 + 4 +
5).** At x1.2 alive: a loose swarm (6, 7, 8) presses while small archers
(1, 2, 2) creep in from the edges, lasers (1, 2, 2) stand off and mortars
(2, 3, 3) shell:
what Stompy's summoned swarmers, lobbed rocks and volleys will ask, in
parts. The hardest of the first ten: every cheap core (the archers) is also
something shooting. Wave 1 is about 6 kills (the cores are in the mortars,
lasers and archers), 885 hp, 9 s; wave 3 about 10 kills, 1560 hp, 16 s.
Rewards Focus and Frenzy; about seven points.

**10: Stompy.** The boss as it stands: a pinball charge that bounces off
the screen's edges, mortar volleys of arcing shells, an avalanche of rocks
every 12 s, and hunter swarmers it summons in threes. One wave; 3528 hp,
about 45 s of shooting at 99 dps with armour 25 (less with about eight points).

#### Introductions, 11-15

The second set is harder enemies, each with something already met, at x1.75
to x2.

**11: the splitter.** A big body (2, 2, 3 at x1.3 alive; 245 hp,
nineteen arrows) that bursts into three swarmers when it dies, in a thin
swarm (5, 6, 7; 61 hp, four arrows), with tanks (1, 1, 2; 135 hp, eleven
arrows). Pop it away from the party, not on top of it. The gentlest of
the five: it only turns into what level 1 taught. Wave 1 is about 8 kills,
1090 hp, 11 s; wave 3 about 13.5 kills, 19 s (a little less with the
splitters' swarmers). Rewards Splash and Control.

**12: the dart.** Darts (2, 2, 3 at x1.35 alive; 59 hp, no armour, four
arrows, five cores) lock onto the nearest troop, cut through the swarm (5,
6, 7) at 55
px/s and explode for 24 in a 28 px radius before they touch (no cores if
they do); the Archer is faster, but the dart keeps its lock. The cheap cores
and the threat at once: shoot them first, while tanks (1, 1, 2; 135 hp)
walk in. Wave 1 is about 8 kills, 590 hp, 6 s; wave 3 about 13.5 kills, 11 s. Rewards Frenzy (more arrows on a dart
sooner) and Frost.

**13: the arcspread.** Arcspreads (2, 2, 3 at x1.4 alive, so
about six rings in the air, nine on the last wave; 280 hp, twenty-two
arrows, five cores) walk to range and every 3 s loose four arcs in a ring:
a quarter-turn apart, each an eighth of a circle wide, growing outward at
40 px/s for 10 s, so about three rings are in the air from each, 26 a hit (21 through a troop's armour). The answer is to
stand in a gap as the ring passes, not to outrun it. Tanks (3, 4, 4; 154
hp, twelve arrows) come up and walk in to bump, so the gap has to be found while slow
bodies close in. A swarm as thin as a swarm gets (3, 3, 4: setpoint 6,
`PRESTIGE_SWARM_MIN`) is the third type every level now has: it presses
without crowding the rings, where a small archer's bolts would be a second
pattern of shots to read across them. It replaced the sniper, whose locked
line read the same as the laser's. Wave 1 is about 6 kills, 1060 hp, 11 s;
wave 3 about 10 kills, 20 s. Rewards Focus or Frenzy.

**14: the roach.** Roaches come in pairs (3, 4, 4 at x1.45
alive; 280 hp, twenty-two arrows) and shoot 26-damage bolts at 80 px, just
inside the Archer's 95, walking at 35 px/s; tanks (2, 2, 3) fill the
field and a thin swarm (3, 3, 4) presses. Shoot from the edge of their
range and keep moving. Wave 1 is about 6 kills, 1180 hp, 12 s; wave 3
about 10 kills, 21 s. Rewards Focus and Giant slayer (fewer stops to
shoot).

**15: the sprayer.** Sprayers (2, 2 at x1.5 alive; 280 hp; in place of the
pulse walker) stand where they came up and never stop shooting: a
small shot every 0.35 s at a random angle, 65 px/s, 21 a hit (16.6 through
armour). Nothing is aimed; the stream is densest beside a sprayer and thins
with distance, so the answer is to keep away and watch the gaps. Level 3's
chasing packs (of 12-18, 14-21; at most 27, 31; 70 hp, five arrows) push
the party back, and backing away has to find a gap in two streams while
the packs close and a tank (1, 1; 154 hp) walks in. Wave 1 is about 14
kills, 1330 hp, 13 s; wave 2 about 21 kills, 19 s. Wave 3 is a miniboss wave: the Great Sprayer (above)
comes with three loose swarmers (no packs, no other sprayers), and the
level is cleared when it dies: 3360 hp, 4200 effective, 42 s at 99 dps, 13
s at the 312 dps of the ten points a player who needed three tries a level
has there, all on one target (Focus, Deep focus and Precision, on to Giant
slayer and to Repeat, five +5% damage beads on the way: 1.4 x 1.2 x 1.25 x
1.2 x 1.25), about 17 s with a fifth of the arrows going to the swarmers
(a guess). Keep a distance from it and shoot through the thin parts of its
two streams. Rewards Spread for the packs, Focus for the miniboss.

#### Combinations, 16-19

**16: darts and a splitter in a thin swarm (12 + 11).** Two priority
targets: one to shoot first, one to shoot away from the party. Swarmers 4,
At x1.55 alive: swarmers 6, 7, 8 (79 hp, five arrows); darts 2, 3, 3 (76
hp); splitters 1, 1, 2 (315 hp). Wave
1 is about 9 kills, 1120 hp, 11 s; wave 3 about 14 kills, 17 s. Rewards
the beads and Precision (fewer arrows per dart) or Frenzy.

**17: roaches, sprayers and a tank, no swarmers (14 + 15 + 1).**
The sprayers stand where they came up, the rest walk close, and all are
slower than the Archer.
At x1.6 alive: roaches (3, 3, 4, in pairs; 315 hp) whose bolts reach 80
px, sprayers (2, 2, 3) whose streams fill the space round them, and tanks
(1, 1, 2; 173 hp, fourteen arrows, five cores) that bump. Kite in wide circles
through the thin parts of the streams; holding ground is what it punishes.
The tanks are the cheap cores. Wave 1 is four kills, 1460 hp, 15 s; wave
3 about seven kills, 2550 hp, 26 s. Rewards Focus;
Point blank only if the player dares.

**18: an arcspread, darts and crossing packs that come back (13 + 12 +
packs).** Rings and lanes, at x2.5 hp and x1.65 alive: packs of 10-15
(11-17, 13-20; at most 44, 51, 58; 88 hp, six arrows) cross the middle and
turn back, an arcspread's rings (30 a hit, 24 through armour; its
setpoint is 0.61 so the level's x1.65 keeps it at one on waves 1 and 2)
have to be slipped, and darts (2, 3, 3) come through the packs. One
arcspread on waves 1 and 2 (its rings every 3 s, about three in the air,
are enough over the crossing swarmers), two on the last wave under the
last-wave rule, which is then the wave with little gap to stand in. Wave 1
is about 16 kills, 1510 hp, 15 s; wave 3 about 27 kills, 2690 hp, 27 s. Rewards
Spread, Frenzy for the darts.

**19: the field is the danger, before the Dragon (2 + 14 + 15 + 5).** At
x1.7 alive: a swarm (7, 8, 9) pushes the party into the roaches' range (3,
3, 4, in pairs) and through the sprayers' streams (2, 3, 3; about 20 shots
in the air on wave 3) while mortars (2, 3, 3; 490 hp) shell where it
stands, as the Dragon's fire breath and walls will. Wave 1 is about 6
kills, 1750 hp, 18 s; wave 3 about 10.5 kills, 3150 hp, 32 s. Rewards Giant slayer and
Control;
about twelve points.

**20: the Dragon.** The boss as it stands: fire breath and fire walls. One
wave; 9450 hp, about 119 s of shooting at 99 dps with armour 25; with
about thirteen points (Focus, Deep focus, Precision, Giant slayer, Repeat
and Point blank with seven +5% damage beads on the way: 1.4 x 1.2 x 1.25 x
1.2 x 1.2 x 1.35) the party's damage is about 4 times that, about 30 s of
shooting (a guess, with every arrow on the Dragon).

**With and without swarmers, crossing packs, three types.** Level 17 is
the one level with no swarmers; it fills its quotas from slots that refill
(roaches, sprayers, a tank); `tests/level_design.lua` checks each wave's
field holds at least a quarter of wave 1's quota in cores at once, and
`tests/wave_flow.lua` plays wave 1 of it (and of 13 and 14, whose swarm is
three or four). **Every non-boss level has at least three types** on every
wave that is not a miniboss wave, counted as `Level_Type_Count` counts
(loose swarmers and packs one type) by what its slots floor to on that
wave; `tests/level_design.lua` checks it. Where a level had two, the third
is a tank (1, 2, 3, 5, 11, 12, 15) or a thin swarm (13, 14), the
introduced enemy's numbers unchanged. Crossing packs that do
not track the party are on 6, 7 and 18; chasing packs on 3, 8 and 15.
Crossing packs need no introduction: they are known once loose swarmers or
packs have been met (`LEVEL_KNOWN_FORMS`). Every combination level (6-9,
16-19) sends at least three types (`Level_Type_Count`: loose swarmers and
packs of either kind are one type between them, every other enemy one).

**Benched levels** (`BENCHED_LEVEL_POOLS` in `spawns/levelmanager.lua`),
kept so they are not lost. `hive`: the swarm, slimes and a spawner; it needs
two enemies the campaign does not introduce. `archer_wall`: a thin swarm,
small archers 1, 2, 2 and a pulsar once a wave; levels 1 and 2 bring these
apart (the pulsar is level 2's new enemy now, through a slot). The sniper is no longer
in any level (its locked line read the same as the laser's), nor the pulse
walker (the sprayer took its place); both stay in the game's code.
To play a benched design, give it a level number in `LEVEL_SPAWN_POOLS` and
an introduction for each enemy it brings.

On wave times: the quota is a number of cores, and the cores are measured in
swarmers' hp, so a wave's shooting time is about its quota x a swarmer's hp
on that level / 99, whatever the enemy (5-8 s on 1-6, 10-18 s on 15-19).
Reaching 30-75 s of shooting would need bigger quotas; the core rules are
unchanged, so the levels are not padded to that, and pressure comes from
what is alive instead.

**Saves and the old layout.** Cleared levels are saved under their number,
with the layout (`PRESTIGE_SAVE_LAYOUT`, 2). A save from the ten-level
layout keeps levels 1-3 cleared (the same levels in the same places, each
only if the ones before it are) and drops the rest, and its last level
played unless that is 1-3 (`Prestige.migrate`); a run saved under it is not
continued (`Prestige.run_current`): "Continue" opens the level list.

### How a level is written

A level is an entry in `LEVEL_SPAWN_POOLS` (`spawns/levelmanager.lua`):

```lua
[6] = {
  spawn_director = {
    setpoints = { mortar = 2.3 },          -- slots: how many alive
    crossing = { size = {8, 11}, every = 6, first = 0.3, packs = 3, aim = 'party' },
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
  cores), `mode` (`'cross'`, the default, or `'chase'`: the pack tracks the
  party like loose swarmers, all of it after one troop, and never leaves; it
  keeps its pace and spacing, with `chase_separation`, 6 px, in place of
  `separation`, and the cap is then all that bounds it), `aim` (`'center'`
  or `'party'`), `spread` (aim jitter, px),
  `speed` (a member's pace as a share of a chasing swarmer's: 0.5, 25 px/s),
  `along` and `across` (px from rank to rank along the heading, 16, and
  between members abreast, 10: a 14 x 7 px body's length and width, plus a
  little), `jitter` (px each way on each place, 1), `separation` (a member
  steers away from a pack-mate only nearer than twice this, 4 px),
  `width` (members abreast; by default about as wide as the pack is long)
  and `edges`. Packs are 8-12 by default, every other rank shifted half a
  place so the pack is a bunch, not a grid, and the whole pack lands at once.
  A pack comes only when it
  fits whole under its cap and `PRESTIGE_MAX_ALIVE`. They count as "Crossing
  pack" ("Swarmer pack" when they chase) on the level list, and under their
  own slot, not the swarm's.
- `specials`: one-shot enemies, once a wave when the wave's collected cores
  reach `at` of its quota.
- `LEVEL_INTRODUCES[n]`: on an introduction level, what it brings that no
  earlier level sent, by `Level_Uses`'s names (a type, or `swarmer_pack`;
  `crossing_pack` needs none, `LEVEL_KNOWN_FORMS`). The level list shows it
  ("New: ...") and `tests/level_design.lua` checks it against every level's
  config, and that a combination level sends at least three types
  (`Level_Type_Count`).
- A boss level is `BOSS_BY_LEVEL[n]` (the boss's name) and
  `level_to_boss_enemy[n]` in `main.lua`, with no spawn table.

**Who comes from where.** Swarmers of every kind (loose swarmers, chasing,
crossing and re-entering packs, a boss's hunter swarmers, a spawner's brood
and a splitter's three) walk in from off screen
(`ENEMY_SPAWN_OFFSCREEN` in `spawns/spawnmanager.lua`). Every other enemy a
level sends, the tank too, comes up on the stage (`Enemy_Spawn_Style` gives `'emerge'`):
at an `Emerge_Point` inside the arena (40 px from the edges, 110 px from
every troop, past the Archer's 95 range, 60 px from any special already up
or any spot already coming up), under a floor telegraph in its own colour
(`enemy_to_color`) and about its size (`Emerge_Radius`) for 1 s
(`EMERGE_TELEGRAPH`), then its body rises over 0.35 s (`EMERGE_RISE`): the
type's own `draw_body` for the laser, mortar, dart and spawner, a plain box
its size for the rest (the tank's 24 x 24). Only then is the enemy made, flagged `emerged`, and
it holds its first attack `EMERGE_SETTLE` (1 s), so nothing fires the
instant it appears. A blast in the meantime cancels the marker. A spawner,
small archer or pulsar that comes up parks where it rose (no walk in). The
bosses, the minibosses (`Spawn_Emerging_Miniboss`), the dragon's eggs and
critters keep their own arrival (`ENEMY_SPAWN_OWN_ARRIVAL`). The paths:
the director's slots and its special pool (`director_spawn`), one-shot
`specials` (`tick_special_events`), the legacy pools and the debug arena all
send through `Spawn_Group_With_Location`, which picks the style; packs
(`Spawn_Crossing_Pack`), brood, splits and summons make swarmers directly,
off screen or beside their maker as before.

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
  and lobs a volley of one to three shells every 6.5 s without stopping (in place of a
  channelled cast). Its stats (hp 1.4, speed 0.7) and cadence. Its shells
  are lobbed like Stompy's rocks (`MortarShell`, the same arc and
  shadow; a slower 2.4 s flight, the ground warning showing only for its last
  45% and completing as the round lands) but in
  their own 'round' style (`MORTAR_SHELL_STYLES`): a 2.5 px dark round in the
  mortar's orange with a bright core, a 7 px streak behind it and a spinning
  notch, a 9 px ring and four sparks on landing, and the warning and landing
  sounds at half the boss's volume, the thud pitched up to 1.6. Each leaves
  the barrel on the side facing its own landing spot.
- **Spawner** (reworked): parks where it comes up on the stage (one sent
  any other way walks to a park point inside the edge it came in by), turns
  static and hatches six brood every 5 s (plus a 1 s cast) while it
  has room under twelve. Brood are half-hp, half-damage Zerglings
  (`mini_swarmer` in `_set_unit_base_stats`); they drop a core each.
- **Laser** (reworked): a 2 s charge, the last 1.5 s locked, a beam that
  lingers 0.8 s and a body that turns with it. Ported with the enemy-side
  parts of `Laser_Spell` (the beam outlives the cast, `face_beam`, and a
  dead caster's spell now ends; the player-weapon parts were left out).
  On this branch it no longer walks in: it comes up out of the ground
  inside the arena and never moves after. `Spawn_Emerging` picks a spot
  (`Emerge_Point`: 40 px from the edges, 110 px from every troop, 60 px from
  another laser, a spawner or a spot already coming up, the furthest of 20
  random candidates from the last 4 spots, marked down past 220 px from the
  party, and the nearest to fitting if none fits) and puts an `EmergeMarker`
  there: a pulsing pool on the floor (now in the enemy's own colour, and
  used by every special: see "Who comes from where") for 1 s (`EMERGE_TELEGRAPH`), then
  a burst of grit with the stomp's impact sound and the laser's own body
  growing and fading in over 0.35 s (`EMERGE_RISE`). Only then is the enemy
  made, so until then there is nothing to hit, target or be hit by; a blast
  in the meantime cancels it. Once up it is a static, knockback-immune body
  (as a parked spawner is) that only turns to aim.
- **Small archer** (improved): steps 30 px toward the middle between shots,
  down to 70 px from it, and shoots the closest troop
  (`Helper.Target:get_closest_troop`, ported). The archer, goblin archer and
  big goblin archer got the same closest-troop targeting. Its range is its
  `base_attack_range` (500): `Unit:calculate_stats`, run at the end of
  `Enemy:init` and every frame, sets `attack_range` from that, so a range
  set only as `attack_range` became 0 and the small archer (and the archer
  and big goblin archer) never had a troop in range and never shot.
- **Splitter** (fixed): its swarmers are sent from the arena's timer (the
  splitter's own timer stops when it dies) and counted as pending spawns;
  here also not when the blast killed it or once a blast has gone off.

- **Arcspread** (in the campaign in place of the sniper, levels 13 and 18;
  `enemies/regular/arcspread.lua`, `Arcspread` and `DamageArc` in
  `helper/spells/v2/instants.lua`): walks to range and every 3 s
  (`enemy_attack_cooldowns`; it was 5 s, too sparse to matter: now about
  three rings are in the air from each) looses four bands of arcs, a
  quarter-turn apart from a random angle, each band an eighth of a circle
  wide and two lines thick, growing outward at 40 px/s for 10 s. A band
  that touches a troop hits it once (26 on level 13, 30 on 18; 21 and 24
  through armour) and flashes out. 280 hp on 13, 350 on 18 (the special's
  140 by the level's scale), five cores. Fixed here: its start angle was
  `math.random(2*math.pi)`, one of six whole numbers; the two lines of a
  band each hit (double damage), now they share their hits; and its arcs
  outlived the wave: a blast, the level ending or the run ending now takes
  every arc away (`DamageArc:wave_over`).
- **Sprayer** (new, in place of the pulse walker: levels 15, 17 and 19;
  `enemies/regular/sprayer.lua`): a round body, size 'large' (24 x 24;
  280 hp on 15, 315 on 17, 350 on 19, as the pulse walker), that stays
  where it comes up on the stage, as the laser does, and never stops
  shooting: one `EnemyProjectile` every `SPRAYER_INTERVAL` (0.35 s) at a
  uniformly random angle, 8 x 4, `SPRAYER_SPEED` 65 px/s, flying straight
  until it hits a troop (once, through armour), a wall, or has flown 300
  px; 0.8 of its damage (20.8 on 15, 16.6 through armour; 24 on 19). Not
  aimed, no windup: the danger is the density of the stream, read by
  watching it. The stream is its own timer, not the cast system; it holds
  while the sprayer is dead, stunned, frozen or silenced, and for
  `EMERGE_SETTLE` after it comes up on the stage. The arithmetic: a troop
  is hit by a shot passing within about 9 px across (collider 5 + shot 4),
  so at a distance d a share 9 / (2 pi d) of the shots: at 60, 100 and 150
  px about 0.068, 0.041 and 0.027 hits a second a troop, 0.2, 0.12 and 0.08
  on three troops spread apart, 3.4, 2.0 and 1.4 hp a second from one
  sprayer against the party's 3 x 125 (a steady tax, not a burst). About 7
  shots in the air from one (at most 14). Enemy projectiles now go with
  their wave as the arcs do: a blast, the level's end, the party falling or
  leaving the level takes every one away (`Enemy_Projectile_Wave_Over` in
  `enemies/regular/shooter.lua`), the roaches' and small archers' bolts too.

Considered and left out: master's tank, swarmer and hunter swarmer changes
(they serve master's level orb, swarm clumping and orb-speed systems, which
this branch does not have), master's critter brood look (no ported enemy
uses it), and master's per-type `hp_scale` (a change to the hp curve).
Tests ported with them: `tests/dart_target.lua`, `tests/spawner.lua`,
`tests/enemy_archer_target.lua`.

### The swarmer

The swarmer is a StarCraft II Zergling (Legacy of the Void multiplayer,
numbers from Liquipedia's unit page). The source numbers are the `SC2`
block near the top of `combat_stats/combat_stats.lua`:

| | HP | Armor | Damage | Attack cooldown | Range | Speed |
|---|---|---|---|---|---|---|
| Zergling | 35 | 0 | 5 | 0.497 s | melee (0.1) | 4.13 |

Times and speeds are the "Faster" game speed values (what SC2 is played at),
not the "Normal" ones, which are 1.4 times slower (`SC2_NORMAL`, kept only
for `tests/archer_swarmer_stats.lua` to check against). Its reach converts
at `SC2_UNIT_PIXELS` (about 31.7 px per SC2 unit). Its speed is not SC2's:
`SWARMER_SPEED`, 50 px/s, half the Archer's 100. The swarmer's
`enemy_type_to_stats` multipliers, armour and cooldown are derived from the
block; level 1-3 swarmers have exactly these numbers, and the authored level
scaling still applies after. A swarmer hits a troop it touches for its
damage every 0.497 s (`Enemy:update_contact_attack`) instead of bumping into
it; an Archer troop's armour of 25 takes that to 4.

The Archer's troops are the game's own archer: 125 hp (`TROOP_HP` x 1.25),
armour 25, an arrow of 16.5 (`TROOP_DAMAGE` x 1.5) every 0.5 s (a 0.05 s
cast and a 0.45 s cooldown), 100 px/s (`TROOP_MS`) and a range of 95
(`TROOP_ARCHER_RANGE`). The arrow is a homing projectile (`ArrowProjectile`);
Multi-Shot fires two more arrows at angles (Volley makes them 50%).

### Visual effects

Everything is in `vfx/vfx.lua` (required from `main.lua`), behind one table of switches. Turn one effect off with one line, for example `VFX.deaths = false`, or all of them with `VFX.on = false`. Every hook in the game code checks `VFX` first, so with a switch off (or the file not loaded) the game draws exactly as before. A hook that errors is caught, prints `[vfx] ...` once, and turns its own switch off. Effects use their own random numbers, never `random` or `math.random`, so they cannot change what the game rolls.

| Switch | What it is | Where it hooks |
| --- | --- | --- |
| `cores` | a short trail on a core flying to a troop; a pop where it lands (white flash, ring, sparks that burst out and curve back into the troop); the core bar flashes and bumps when a core lands, harder near the quota | `CoreParticle:update/collect/draw` (prestige/core_particle.lua), `ProgressBar:update_cores`, `ProgressBarSegment:draw` (ui/progress_bar.lua) |
| `deaths` | a burst in the enemy's colour (white-hot flash, ring, sparks cooling to its colour), bigger for bigger bodies | `Enemy:die` (enemies/enemy.lua), after the kill counting and core drops |
| `splats` | a dark splat on the floor where an enemy died, fading over `VFX.splat_seconds` | the same; drawn in the ground pass under the units |
| `dissolve` | enemies killed by the wave-end blast break into bits blown away from the blast | `WaveBlast:sweep` marks them (`vfx_blast_x/y`), `Enemy:die` dissolves them |
| `arrivals` | cracks spreading from an emerge telegraph as it fills, left as a fading scar; a grit and dust ring when it breaks, sized by `Emerge_Radius`; the seven types with no `draw_body` rise as a dark silhouette in their colour instead of a plain box | `EmergeMarker:init/update/draw_ground`, `EmergeMarker.plain_body` (spawns/spawnmanager.lua) |
| `miniboss_arrival` | a miniboss's telegraph gets bigger cracks, the screen darkens round the edges until it is up, a red flash and a camera shake (`VFX.shake`, `VFX.miniboss_shake`) when it breaks out | the same, for the marker with `no_body` |
| `blast` | a white flash as the wave-end blast goes off, a ripple on the floor following its ring, an inner trailing ring (its sound is untouched) | `WaveBlast:init/draw` |
| `sprayer_shots` | the sprayer's shots get a dark outline and a short trail (other shooters' shots look as before) | `EnemyProjectile:draw` when `source == 'sprayer'` (enemies/regular/shooter.lua) |
| `arc_edges` | an arcspread band's leading arc gets a soft glow and a bright edge | `DamageArc:draw`, for the arcs `Arcspread:create_arcs` marks `lead` (helper/spells/v2/instants.lua) |
| `focus_ring` | Focus marks as a thin orange ring round the enemy: its arc is the marks against the most a troop can lay (4, or 8 with Deep focus), blinking as they run out (instead of the 1-px pips) | `Prestige.draw_focus` (prestige/prestige.lua) |
| `frost_nova` | a white flash, an air ring and a ring racing over the floor, ice shards and flakes, frost left on the floor | `Proc_Frostnova:cast` (procs/procs.lua) |
| `storm` | chain lightning as a jagged bolt struck anew 30 times a second, outlined, with a splash where it lands (replaces the straight `LightningLine`) | `ChainLightning`'s `on_bounce` (helper/spells/v2/chain_spell.lua) |
| `mend` | outlined green crosses pop in and rise off a healed troop, with sparkles and a ring at its feet | `ChainHeal`'s `on_hit` |
| `floor` | a flagstone floor over the level background, its pattern and tint by band (1-5, 6-10, 11-15, 16-20; the boss levels redder), seeded by the level so it is stable, with a darker strip round the screen's edges; low contrast; drawn once per level to a canvas (drawn directly if a canvas fails) | `shared_draw` (shared.lua), in the background canvas |
| `floor_motes` | a dozen slow motes over the floor (embers rising on 16-20) | the same |
| `menus` | the level screen shows '+N points' rising off the points after a run that earned some; in the tree a held notable has a soft breathing glow, and a pulse runs along the links into a node when it is bought | `LevelListScreen:draw_panel`, `TreeView:draw_node/draw_links/click_node` |

Caps: at most `VFX.max_particles` (300) short particles per arena, and per kind `VFX.caps` (sparks 120, core sparks 60, blast bits 160, bolts 10, crosses 30, shards 40, ...); at most `VFX.max_ground` (60) floor decals per arena, per kind `VFX.ground_caps` (splats 40, scars 10, ripples 3, frost 3; a full kind replaces its oldest). The particles live in one list per arena (`VFXLayer` in its effects group, `VFXGround` in its main group for the ground pass) and are reused from a pool, so nothing is made per enemy per frame; both go with the arena. Tunables beside the switches: `splat_seconds`, `scar_seconds`, `spray_trail`, `miniboss_shake`, `floor_contrast`, `floor_motes_count`.

The looks and timings are ported from Sprite Fusion's open pixel-art VFX library (MIT), scaled down for the 480x270 canvas and drawn with the engine's primitives: `pickup` (cores), `impact` (deaths), `ice` nova (Frost Nova), `lightning` arc (Storm), `heal` (Mend). The emerge cracks, the dissolve, the blast's ripple, the floor and the menu touches are this game's own.

`tests/vfx_smoke.lua` makes, runs and draws every effect with checked stub graphics: switches on and off, caps, nil and zero arguments, no arena, a dead arena, a moved-on wave, errors, and the floor with and without canvases.

#### Full-resolution drawing

Some things are drawn at the window's resolution instead of on the 480x270 canvas, so their edges stay crisp at any window size. Three switches:

- `VFX.full_res_lasers` (on): the laser aim line and beam (`Laser_Spell:draw`, which every laser shares).
- `VFX.full_res_specials` (on): the whole draw of every enemy of class `special_enemy` or `miniboss` (tank, small archer, laser, mortar, dart, splitter, arcspread, roach, sprayer, spawner, pulsar, Great Mortar, Great Sprayer, ...): its body or sprite, hit flash, miniboss outline, status tints and curse outline, buff rings, the windup ring, the target ring and the Focus pips, all of which `Enemy:draw` draws. Swarmers (`regular_enemy`, packs, hunters, broods, splits), bosses and troops are left as they were. Their HP bars are in the effects group and stay above.
- `VFX.full_res_projectiles` (off): enemy shots, the party's arrows, mortar shells in flight and the arcspread bands. The code is kept; off is the old drawing.

`VFX.full_res_smooth_lines` (on) gives the lines in that pass smooth edges.

How: those draw methods start with `if Full_Res and Full_Res(self, 'draw', switch) then return end` (`Enemy:draw` through `VFX.full_res_body`). `Full_Res` (vfx/vfx.lua) captures the transform in force (the camera, with its shake and the level scroll) and queues the draw on the full-res world layer (`full_res_character_draws`), where it runs with that transform times `sx, sy`, keeping its world coordinates and world-unit line widths. Entries are pooled (one closure each, made once, at most 2048 a frame). A moved special's sprite is drawn inside that pass in world units, so it follows the camera like its overlays; every other sprite is queued as before. Bodies keep their drop shadow: when any were queued, the shadow pass reads a low-res copy of the game canvas with those bodies drawn into it again (never shown), so the shadow is made exactly as before (sprites never cast one and still do not).

That layer is composited over the game canvas and under the low-res effects, the HUD and the menus: moved things draw over swarmers, troops, floor decals and low-res projectiles, and under the HUD, HP bars, particles and menus. With a switch off, during a transition wipe, while the character cards (`c`) are open, or without a full-res pass, the draw goes the old way. `shared_draw` fills that layer after the effects canvas (its place in the composite is unchanged) so draws queued from the effects pass land in the same frame.

### Dev notes at
design doc:
https://docs.google.com/document/d/1h1HBBKpgfyQK8WC4L8NUQqK6oAXedDW6Qe8LG5zbEEI/edit

unit balance:
https://docs.google.com/spreadsheets/d/1QvwsmUMpfQ2xgpiHGV0wy-ooc-nnkyhdeTN2CoGGme8/edit#gid=0

### LICENSE

All assets have their specific licenses and they are linked to in the game's credits. All code is under the MIT license.
