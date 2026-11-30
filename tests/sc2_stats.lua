-- The Archer is an SC2 Marine and the swarmer a Zergling: their stats as the
-- game computes them (Unit:calculate_stats and the real combat_stats.lua),
-- the swarmer's contact attack, and the Archer's hitscan shot. No LOVE
-- needed:   lua tests/sc2_stats.lua     (run from the repo root)
unpack = unpack or table.unpack
loadstring = loadstring or load
math.atan2 = math.atan2 or math.atan
love = {timer = {getTime = function() return 0 end}}
state = {}
dofile('engine/game/object.lua')
dofile('engine/math/math.lua')
dofile('engine/datastructures/table.lua')
dofile('engine/graphics/color.lua')
random = {uid = (function() local n = 0; return function() n = n + 1; return n end end)(),
  float = function(_, lo, hi) return (lo or 0) end}
dofile('engine/game/trigger.lua')
dofile('items/constants.lua')
dofile('items/items_v2.lua')
dofile('combat_stats/combat_stats.lua')
dofile('spawns/levelmanager.lua')
dofile('prestige/prestige.lua')

local passed = 0
local function check(cond, msg)
  if not cond then error('FAILED: ' .. msg, 2) end
  passed = passed + 1
end
local function near(a, b, eps) return math.abs(a - b) <= (eps or 1e-9) end
local function source_between(path, first, last)
  local file = assert(io.open(path, 'rb')); local text = file:read('*a'):gsub('\r\n', '\n'); file:close()
  return text:sub(assert(text:find(first, 1, true), first), assert(text:find(last, 1, true), last) - 1)
end

-- the source table: Faster speed, not Normal
check(SC2.marine.hp == 45 and SC2.marine.armor == 0 and SC2.marine.damage == 6 and SC2.marine.cooldown == 0.61 and SC2.marine.range == 5 and SC2.marine.speed == 3.15, 'the Marine as Liquipedia lists it')
check(SC2.zergling.hp == 35 and SC2.zergling.armor == 0 and SC2.zergling.damage == 5 and SC2.zergling.cooldown == 0.497 and SC2.zergling.speed == 4.13, 'the Zergling as Liquipedia lists it')
check(SC2_FASTER_PER_NORMAL == 1.4, 'Faster is 1.4 times Normal')
for _, name in ipairs{'marine', 'zergling'} do
  local fast, normal = SC2[name], SC2_NORMAL[name]
  check(near(fast.cooldown, normal.cooldown / SC2_FASTER_PER_NORMAL, fast.cooldown * 0.01) and fast.cooldown < normal.cooldown, name .. ': the cooldown is the Faster one (Normal / 1.4)')
  check(near(fast.speed, normal.speed * SC2_FASTER_PER_NORMAL, fast.speed * 0.01) and fast.speed > normal.speed, name .. ': the speed is the Faster one (Normal * 1.4)')
end
check(near(SC2_UNIT_PIXELS, TROOP_MS / 3.15) and near(SC2_UNIT_PIXELS, 31.746, 0.001), 'one SC2 unit is about 31.7 px')

-- Unit:calculate_stats, from objects.lua, on bare units
Unit = {}
Helper = {Unit = {get_survivor_damage_boost = function() return 1 end}}
assert(loadstring(source_between('objects.lua', 'function Unit:calculate_stats(first_run)', 'function Unit:onTickCallbacks(dt)')))()
assert(loadstring(source_between('objects.lua', 'function Unit:calculate_damage(dmg)', '--can only have 1 buff with the each name')))()
local function make_unit(fields, buffs)
  local u = {is = function() return false end, count_elemental_afflictions = function() return 0 end,
    process_buffs_to_stats = function() return buffs or {} end,
    process_items_to_stats = function() return {} end, process_set_bonuses_to_stats = function() return {} end,
    preprocess_perks_to_stats = function() return {} end, process_team_meta_to_stats = function() return {} end,
    add_stats = function(self, stats) if stats.aspd then self.buff_aspd_m = self.buff_aspd_m + stats.aspd end end,
    init_stats = function(self) _set_unit_base_stats(self) end}
  for k, v in pairs(fields) do u[k] = v end
  for k, v in pairs(Unit) do u[k] = v end
  u:calculate_stats(true)
  return u
end
Prestige.end_run()
Prestige.set_position(1, 1)
check(PRESTIGE_WAVE_HP == 1 and PRESTIGE_BOSS_LEVEL_HP == 1.5, 'enemies have the authored hp on a level, 1.5 on a boss level')

local marine = make_unit{is_troop = true, character = 'archer', level = 1, faction = 'friendly', base_attack_range = TROOP_ARCHER_RANGE}
check(marine.max_hp == 45, 'a Marine has 45 hp: ' .. marine.max_hp)
check(near(marine.dmg, 6 * SC2_MARINE_DAMAGE_MULT) and near(marine.dmg, 13.5), 'and deals 13.5 a shot, SC2\'s 6 times SC2_MARINE_DAMAGE_MULT: ' .. marine.dmg)
check(marine.def == 0, 'and has no armour: ' .. marine.def)
check(near(marine.cast_time + marine.attack_cooldown, 0.61 / SC2_MARINE_FIRE_RATE) and SC2_MARINE_FIRE_RATE == 1, 'one shot every 0.61 s (cast and cooldown), SC2\'s own: ' .. (marine.cast_time + marine.attack_cooldown))
check(near(marine.mvspd, 100 * SC2_SPEED_SCALE) and near(marine.max_v, 100 * SC2_SPEED_SCALE) and SC2_SPEED_SCALE == 0.5, 'at 50 px/s: SC2 speed at half scale')
check(near(marine.attack_range, 5 * SC2_UNIT_PIXELS) and near(marine.attack_range, 158.73, 0.01), 'with a range of 5 SC2 units: ' .. marine.attack_range)
local swift = make_unit({is_troop = true, character = 'archer', level = 1, faction = 'friendly'}, {aspd = 0.15})
check(near(swift.cast_time + swift.attack_cooldown, 0.61 / SC2_MARINE_FIRE_RATE / 1.15), 'attack speed shortens the whole cycle')

local zergling = make_unit{class = 'regular_enemy', type = 'swarmer', level = 1, faction = 'enemy'}
check(near(zergling.max_hp, 35), 'a level-1 Zergling has 35 hp: ' .. zergling.max_hp)
check(near(zergling.dmg, 5), 'deals 5 a hit: ' .. zergling.dmg)
check(zergling.def == 0, 'has no armour: ' .. zergling.def)
check(near(zergling.attack_cooldown, 0.497) and zergling.cast_time == 0, 'hits every 0.497 s')
check(near(zergling.mvspd / marine.mvspd, SC2_ZERGLING_SPEED_RATIO) and near(zergling.mvspd, 50 * SC2_ZERGLING_SPEED_RATIO), 'moves at SC2_ZERGLING_SPEED_RATIO times the Marine, not SC2\'s 1.31: ' .. zergling.mvspd)
check(near(marine:calculate_damage(zergling.dmg), 5), 'a Marine takes the full 5')
check(near(zergling:calculate_damage(marine.dmg), 13.5), 'a Zergling takes the full 13.5')
local tank = make_unit{class = 'special_enemy', type = 'tank', level = 1, faction = 'enemy'}
check(tank.def == 25 and near(tank.max_hp, 280 * 0.4 * PRESTIGE_SPECIAL_HP), 'other enemies keep their armour and hp: ' .. tank.max_hp)
check(Prestige.drop_count('special_enemy', tank.max_hp, SCALED_ENEMY_HP(1, REGULAR_ENEMY_HP) * enemy_type_to_stats.swarmer.hp) == 5, 'a tank drops five')
local sword = make_unit{is_troop = true, character = 'sword', level = 1, faction = 'friendly'}
check(sword.max_hp == TROOP_HP * 1.4 and near(sword.dmg, TROOP_DAMAGE * 1.3) and sword.def == 25 * 1.2, 'other troops keep their stats')

-- the Zergling's contact attack, from enemies/enemy.lua: 60 frames a second
-- for ten seconds against a troop it touches
Enemy = {}
unit_states = {stunned = 'stunned', frozen = 'frozen', idle = 'idle'}
DAMAGE_TYPE_PHYSICAL = 'physical'
Circle = function(x, y, rs) return {x = x, y = y, rs = rs} end
assert(loadstring(source_between('enemies/enemy.lua', '-- A contact attacker (the swarmer) hits', 'function Enemy:set_idle()')))()
local taken = {}
local troop = {x = 10, y = 0, hit = function(_, damage, from, damage_type) taken[#taken + 1] = damage end}
local touching = true
main = {current = {friendlies = {}, enemies = {}, effects = {}}}
local z = {x = 0, y = 0, dmg = zergling.dmg, attack_cooldown = zergling.attack_cooldown, attack_cooldown_timer = 0, state = 'idle',
  shape = {rs = 4}, contact_reach = SC2_Pixels(SC2.zergling.range),
  get_objects_in_shape = function() return touching and {troop} or {} end,
  distance_to_object = function(_, o) return math.distance(0, 0, o.x, o.y) end}
for k, v in pairs(Enemy) do z[k] = v end
local dt = 1/60
for _ = 1, 600 do
  z.attack_cooldown_timer = z.attack_cooldown_timer - dt
  z:update_contact_attack(dt)
end
local expected = 10 / 0.497
check(math.abs(#taken - expected) <= 1 and taken[1] == 5, 'a held contact hits every 0.497 s: ' .. #taken .. ' hits in 10 s')
touching = false
local n = #taken
for _ = 1, 60 do z.attack_cooldown_timer = z.attack_cooldown_timer - dt; z:update_contact_attack(dt) end
check(#taken == n, 'and nothing out of contact')
touching = true
z.state = 'stunned'
for _ = 1, 60 do z.attack_cooldown_timer = z.attack_cooldown_timer - dt; z:update_contact_attack(dt) end
check(#taken == n, 'or while stunned')
z.state = 'idle'
z:update_contact_attack(dt)
check(#taken == n + 1, 'and hits as soon as it touches again')

-- the hitscan shot, from helper/spells/v2/instants.lua
local hits, tracers = {}, {}
Helper.Damage = {primary_hit = function(_, target, damage, from, damage_type, effects) hits[#hits + 1] = {target = target, damage = damage, from = from, type = damage_type} end}
local sound = {play = function() end}
table.random = function(t) return t[1] end
arrow_release1, arrow_release2, arrow_release3 = sound, sound, sound
blue = {[0] = Color('#019bd6')}
get_dmg_value = function(v) return type(v) == 'function' and v() or v end
GameObject = {init_game_object = function(self, args)
  for k, v in pairs(args) do self[k] = v end
  self.t = Trigger()
  tracers[#tracers + 1] = self
end, update_game_object = function(self, dt) self.t:update(dt) end}
assert(loadstring(source_between('helper/spells/v2/instants.lua', '-- Whether a hitscan shot from unit can hit target now', 'Arcspread = Object:extend()')))()
local shooter = {x = 0, y = 0, attack_sensor = {rs = marine.attack_range}}
local target = {x = 150, y = 0}
HitscanShot{unit = shooter, target = target, damage = function() return marine.dmg end, color = blue[0]}
check(#hits == 1 and hits[1].target == target and hits[1].damage == 13.5 and hits[1].from == shooter and hits[1].type == 'physical', 'a shot is one primary hit at once, for the Marine\'s damage')
check(#tracers == 1 and tracers[1].duration >= 0.06 and tracers[1].duration <= 0.1 and tracers[1].x2 == 150, 'with a tracer to the target that fades in under 0.1 s')
for _ = 1, 10 do tracers[1]:update(1/60) end
check(tracers[1].dead and tracers[1].color.a <= 0, 'and is gone after it')
HitscanShot{unit = shooter, target = {x = 170, y = 0}, damage = 6}
HitscanShot{unit = shooter, target = {x = 10, y = 0, dead = true}, damage = 6}
check(#hits == 1 and #tracers == 1, 'nothing out of range or at the dead')

-- a cast whose target is not valid when it lands is cancelled, not fired
dofile('helper/spells/v2/spell.lua')
local fired, cancelled = 0, 0
local unit = {x = 0, y = 0, cancel_cast = function() cancelled = cancelled + 1 end, end_cast = function() end}
local cast = {unit = unit, target = {dead = true}, spelldata = {}, spellclass = function() fired = fired + 1 end,
  valid_on_cast = function(c) return not c.target.dead end, die = Cast.die, cancel = Cast.cancel}
Cast.cast(cast)
check(fired == 0 and cancelled == 1, 'a shot at a target that died during the cast is cancelled')

print('sc2_stats: ' .. passed .. ' checks passed')
