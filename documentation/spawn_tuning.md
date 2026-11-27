# UNDERLOD Spawn Tuning Guide

How enemies get onto the field on campaign levels, and which knobs shape it.
Source files: `spawns/spawnmanager.lua`, `spawns/levelmanager.lua`,
`game_constants.lua`.

Every campaign level is a **roster released over a clock**. The level config
says how many of each enemy exist and how long the release takes; what the
player kills only changes *when* things arrive, never *how many*. Victory
requires an empty enemy group and zero pending spawns once the roster is
spent. Kill score alone never clears the level, and survivors are never
automatically killed. Offspring and summons are extra enemies that must also
be defeated. Bosses keep their all-enemies-dead rule; the debug arena finishes
after its manual queue is exhausted and the field is cleared.

---

## 1. Level config

```lua
[3] = {
  spawn_director = {
    length = 37.5,                              -- seconds
    swarmer = { cap = 14, total = 75 },       -- alive ceiling, roster
    timeline = { small_archer = 5 },          -- specials: totals only
    clustered_only = true,                    -- optional
    one_of = { { laser = 1 }, { mortar = { total = 1, at = 0.3 } } }, -- optional: one fragment per run
  },
  specials = { {type = 'pulsar', at = 0.5} }, -- optional scripted beats
},
```

- `length` — simulation seconds over which the roster is released. The level usually
  runs longer than this: leftover swarmers spill afterward, and the player
  still has to clear the field.
- `swarmer.cap` / `swarmer.total` — at most `cap` swarmers alive (ramped, see
  §2); `total` spawn over the level.
- `timeline` — `{type = total}` or `{type = {total = n, group = g}}` for
  enemies that spawn in groups (linker pairs). Specials have **no alive cap**.
- Swarmers always arrive at one shared spawn point per clump. Scatter is
  disabled; the legacy `clustered_only` field is no longer needed.
- `specials` events — one-shot spawns at a fraction of `length`. They bypass
  caps and the opening grace, so `at = 0` is the deliberate "nasty thing from
  second one" override.

The spawn budget (`kill_quota`) is **derived**: every swarmer, timeline
special and scripted event priced by `enemy_to_round_power`
(`Director_Spawn_Quota`). It is exact, so there is no overshoot, and it is
the progress bar's total. `LEVEL_PACING` only carries `round_power` (the
gold-per-kill denominator) now.

## 2. Swarmer lane

`SpawnManager:tick_swarmer_lane`. The roster is metered through a **bank**:

- The bank opens at `cap`, so the field fills to cap immediately (clumps
  fire `SWARMER_LANE_MIN_GAP` apart).
- It then accrues at `(total - cap) / length` per second — the even release
  rate. A clump fires only when the bank holds a whole clump's worth and the
  cap has room; a full cap just delays it, the bank keeps growing.
- When the clock passes `length`, the whole remainder is banked and spills
  as fast as the cap frees up.
- The cap ramps `SPAWN_DIRECTOR_RAMP_FROM -> _TO` (0.8 -> 1.2) across the
  clock, so the standing swarm grows about 50% over a level. Per-level
  `ramp = {from=, to=}` overrides.

Combat runs at 80% speed (COMBAT_SPEED), including projectiles, attack
clocks, physics, and spawning. UI and transitions retain normal speed.
Enemy HP is 25% higher; damage per hit is unchanged. Troop base movement
is 64 (51.2 pixels per real second during combat), making covering separate
approaches more useful than shuttling the entire army between them.
Roster release lengths are 25% longer to compensate for higher durability.

Rates below use simulation seconds (opening burst excluded). Divide lengths
by 0.8 for real seconds; multiply rates by 0.8. L1 releases over 31.25 real
seconds, before any spillover and cleanup:

| level | cap | total | length | drip after opening |
|---|---|---|---|---|
| L1 | 15 | 45 | 25s | 1.20/s |
| L2 | 15 | 55 | 31.25s | 1.28/s |
| L3 | 14 | 75 | 37.5s | 1.63/s |
| L4 | 22 | 70 | 43.75s | 1.10/s |
| L5 | 22 | 80 | 50s | 1.16/s |
| L7-10 | 22-26 | 90-120 | 56.25-75s | 1.09-1.32/s |

A player who clears fast sees a thinner field between clumps; a slow player
sits at cap and the bank spills at the end. Either way the count is fixed.

## 3. Specials timeline

`SpawnManager:tick_special_timeline`. At level start each timeline type is
spread evenly over `length`: `n` entries at `length * (i - 0.5) / n`, each
shifted by up to `SPAWN_TIMELINE_JITTER` (20%) of that spacing, clamped to
`[SPAWN_DIRECTOR_OPENING_GRACE, length]`. All types merge into one sorted
schedule. An entry fires when the spawn clock reaches it, **regardless of
how many specials are alive** — only `SPAWN_DIRECTOR_GLOBAL_CAP` (200, a
performance backstop) can delay it. Killing a special never summons another;
ignoring one never prevents the next.

## 4. Knobs

### Per-level (`LEVEL_SPAWN_POOLS[n].spawn_director`)

| you want | knob | effect |
|---|---|---|
| a longer/shorter level | `length` | stretches both the swarmer drip and the special schedule |
| denser/thinner standing swarm | `swarmer.cap` | alive ceiling; also the size of the opening burst |
| more/fewer swarmers overall | `swarmer.total` | roster; with `length` sets the drip rate |
| more/other specials | `timeline` | totals per type; evenly interleaved |
| a special earlier/later | `timeline.<type> = {total=, at=}` | `at` pins the first slot to that fraction of `length`; the rest keep their spacing |
| per-run variety | `one_of` | list of timeline fragments; one is merged in when the level list is built (`Resolve_Spawn_Config`) |
| front-load the swarm | `ramp = {from = 1.2, to = 0.8}` | cap opens high and eases off |
| scripted opening punch | `specials = {{type='brute', at=0}}` | fires immediately, ignores caps and grace |
| larger clumps | `SWARMER_GROUP_MIN_SIZE` / `SWARMER_GROUP_MIX` | every swarmer group is clustered |

### Global (`game_constants.lua`)

| knob | default | meaning |
|---|---|---|
| `SPAWN_DIRECTOR_DEFAULT_LENGTH` | 60 | length for configs that omit one |
| `SPAWN_DIRECTOR_RAMP_FROM/TO` | 0.8 / 1.2 | swarmer cap scaling across the clock |
| `SPAWN_DIRECTOR_OPENING_GRACE` | 2 | earliest second a timeline special can be scheduled |
| `SPAWN_TIMELINE_JITTER` | 0.2 | per-special schedule shift, as a fraction of its spacing |
| `SWARMER_GROUP_MIN_SIZE` | 6 | wait for room for a full group |
| `SWARMER_GROUP_MIX` | 6–9 clustered | final groups can merge leftovers to preserve exact roster totals |
| `SWARMER_LANE_MIN_GAP` | 0.75 | shortest gap between clumps (opening burst cadence) |
| `SWARMER_LANE_RETRY` | 0.5 | recheck delay when a fire is skipped |
| `SPAWN_DIRECTOR_JITTER` | 0.25 | jitter on the swarmer gap |
| `SPAWN_DIRECTOR_GLOBAL_CAP` | 200 | hard total-alive backstop |

Mental model: **total = how much, cap = how thick, length = how fast, ramp
= the shape within a level, group mix = the texture.**

## Tier 2 spawner

Levels 7 and 10 each include one spawner. It walks to a point 55 pixels
inside the arena, becomes stationary, and hatches six mini swarmers after
a one-second windup. Its five-second attack cooldown separates waves.
It waits for space for a full wave under a twelve-living-child cap.
Mini swarmers are smaller and have half normal swarmer health and damage.
They seek the orb, survive their parent's death, and must be cleared before
victory. They do not consume the director's authored spawn budget.

Regular, colored, and hunter swarmers move 20% slower in this balance pass.
Swarmer speed depends on distance to the orb, not distance to troops. Within
80 pixels they slow smoothly to half speed at 20 pixels. Beyond half the
screen height they accelerate smoothly, reaching double speed at one full
screen height. This replaces their entry boost in orb arenas, so the two
multipliers never stack. It applies to colored, mini, and hunter swarmers.
Without an orb, there is no proximity slowdown and the usual entry boost remains.