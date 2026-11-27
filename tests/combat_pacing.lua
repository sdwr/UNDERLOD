-- Run: luajit tests/combat_pacing.lua
local function noop() end
local function near(a, b) assert(math.abs(a-b)<0.00001, tostring(a)..' ~= '..tostring(b)) end
dofile('engine/game/object.lua')
dofile('engine/math/math.lua')
system = {load_stats = noop}
dofile('game_constants.lua')
dofile('combat_stats/combat_stats.lua')
State, GameObject = {}, {}
dofile('level_classes/arena.lua')
dofile('world_manager.lua')
input = {escape={}, c={}, x={}, z={}}
local times = {}
local function receiver(key) return {update=function(_,dt) times[key]=dt end} end
Helper = receiver('helper')
LevelManager = {update=function(dt) times.level=dt end}
local arena = receiver('arena'); arena.spawn_manager={state='spawning'}
local wm = setmetatable({current_arena=arena, next_arena=receiver('next'),
  world_ui=receiver('ui'), tutorial=receiver('tutorial'), options_ui=receiver('options'),
  credits=receiver('credits'), update_game_object=noop,
  update_transition=function(_,dt) times.transition=dt end}, WorldManager)
slow_amount=1
for state in pairs(ARENA_COMBAT_STATES) do
  arena.spawn_manager.state=state
  wm:update(0.1)
  for _,key in ipairs({'helper','level','arena','next'}) do near(times[key],0.08) end
  for _,key in ipairs({'ui','tutorial','options','credits'}) do near(times[key],0.1) end
end
slow_amount=0.5; wm:update(0.1); near(times.arena,0.04); near(times.helper,0.04)
slow_amount=1
arena.spawn_manager.state='arena_start'; wm:update(0.1); near(times.arena,0.1)
arena.spawn_manager.state='spawning'
for _,flag in ipairs({'died','won'}) do
  arena[flag]=true; wm:update(0.1); near(times.helper,0.1); arena[flag]=nil
end
wm.transitioning=true; wm:update(0.1); near(times.arena,0.1); near(times.transition,0.1)
wm.transitioning=false; wm.paused=true; times={}; wm:update(0.1)
assert(not times.helper and not times.arena); near(times.ui,0.1)

-- Base health initialization must scale every hostile class once, without
-- altering damage, player HP, or friendly summons; NG+ remains multiplicative.
Player, EnemyCritter, Critter = {}, {}, {}
local function unit(class, kind, faction, archetype)
  return {class=class, type=kind, level=1, faction=faction,
    isEnemy=faction=='enemy' and archetype~=EnemyCritter,
    is=function(_, cls) return cls==archetype end}
end
for _,spec in ipairs({{'regular_enemy','swarmer'}, {'special_enemy','tank'},
  {'miniboss','pulsar'}, {'boss','stompy'}}) do
  local e=unit(spec[1],spec[2],'enemy')
  ENEMY_HP_MULTIPLIER=1; _set_unit_base_stats(e)
  local hp,dmg=e.base_hp,e.base_dmg
  ENEMY_HP_MULTIPLIER=1.25; _set_unit_base_stats(e)
  near(e.base_hp,hp*1.25); near(e.base_dmg,dmg); near(e.baseline_hp,e.base_hp)
  _set_unit_base_stats(e); near(e.base_hp,hp*1.25)
  current_new_game_plus=1; _set_unit_base_stats(e)
  near(e.base_hp,hp*1.25*(1+NG_PLUS_STAT_PER_LEVEL))
  current_new_game_plus=0
end
local enemy=unit(nil,nil,'enemy',EnemyCritter); _set_unit_base_stats(enemy); near(enemy.base_hp,31.25)
local summon=unit(nil,nil,'friendly',Critter); _set_unit_base_stats(summon); near(summon.base_hp,25)
local troop=unit('troop','unit','friendly'); troop.is_troop=true
_set_unit_base_stats(troop); near(troop.base_hp,100); near(troop.base_mvspd,64)
local mini=unit('regular_enemy','swarmer','enemy'); mini.mini_swarmer=true
_set_unit_base_stats(mini); near(mini.base_hp,REGULAR_ENEMY_HP*0.5*1.25)
print('combat pacing: shared combat clocks, responsive UI, pause/transition behavior, hostile HP scaling, and troop speed passed')