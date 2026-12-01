-- The Archer's troops and the swarmer: their stats as the game computes
-- them (Unit:calculate_stats and the real combat_stats.lua), the Archer's
-- arrow and Multi-shot, and the swarmer's contact attack. No LOVE needed:
--   lua tests/archer_swarmer_stats.lua     (run from the repo root)
unpack = unpack or table.unpack
loadstring = loadstring or load
math.atan2 = math.atan2 or math.atan
love = {timer = {getTime = function() return 0 end}}
state = {}
dofile('engine/game/object.lua')
dofile('engine/math/math.lua')
dofile('engine/datastructures/table.lua')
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

-- the Zergling's source row: Faster speed, not Normal
check(SC2.zergling.hp == 35 and SC2.zergling.armor == 0 and SC2.zergling.damage == 5 and SC2.zergling.cooldown == 0.497 and SC2.zergling.range == 0.1 and SC2.zergling.speed == 4.13, 'the Zergling as Liquipedia lists it')
check(SC2_FASTER_PER_NORMAL == 1.4, 'Faster is 1.4 times Normal')
do
  local fast, normal = SC2.zergling, SC2_NORMAL.zergling
  check(near(fast.cooldown, normal.cooldown / SC2_FASTER_PER_NORMAL, fast.cooldown * 0.01) and fast.cooldown < normal.cooldown, 'the cooldown is the Faster one (Normal / 1.4)')
  check(near(fast.speed, normal.speed * SC2_FASTER_PER_NORMAL, fast.speed * 0.01) and fast.speed > normal.speed, 'the speed is the Faster one (Normal * 1.4)')
end
check(near(SC2_UNIT_PIXELS, 31.746, 0.001), 'one SC2 unit is about 31.7 px')
check(SC2.marine == nil and TROOP_BASE_STATS == nil, 'no Marine stats for the Archer')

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
    add_stats = function(self, stats)
      if stats.aspd then self.buff_aspd_m = self.buff_aspd_m + stats.aspd end
      if stats.mvspd then self.buff_mvspd_m = self.buff_mvspd_m + stats.mvspd end
    end,
    init_stats = function(self) _set_unit_base_stats(self) end}
  for k, v in pairs(fields) do u[k] = v end
  for k, v in pairs(Unit) do u[k] = v end
  u:calculate_stats(true)
  return u
end
Prestige.end_run()
Prestige.set_position(1, 1)
check(PRESTIGE_WAVE_HP == 1 and PRESTIGE_BOSS_LEVEL_HP == 1.5, 'enemies have the authored hp on a level, 1.5 on a boss level')

-- The Archer's troop: TROOP_HP, TROOP_DAMAGE and TROOP_MS, the default
-- armour of 25, the archer's multipliers (hp 1.25, damage 1.5), a 0.05 s
-- cast and a 0.45 s cooldown, and a range of 95.
local archer = make_unit{is_troop = true, character = 'archer', level = 1, faction = 'friendly', base_attack_range = TROOP_ARCHER_RANGE}
check(near(archer.max_hp, 125), 'an Archer troop has 125 hp: ' .. archer.max_hp)
check(near(archer.dmg, 16.5), 'and an arrow does 16.5 before the tree: ' .. archer.dmg)
check(archer.def == 25, 'and has armour 25: ' .. archer.def)
check(near(archer.cast_time, 0.05) and near(archer.attack_cooldown, 0.45), 'an arrow every 0.5 s (0.05 s cast, 0.45 s cooldown): ' .. (archer.cast_time + archer.attack_cooldown))
check(archer.mvspd == 100 and archer.max_v == 100, 'at 100 px/s: ' .. archer.mvspd)
check(archer.attack_range == 95, 'with a range of 95: ' .. archer.attack_range)
local swift = make_unit({is_troop = true, character = 'archer', level = 1, faction = 'friendly'}, {aspd = 0.15})
check(near(swift.cast_time + swift.attack_cooldown, 0.5 / 1.15), 'attack speed shortens the whole cycle')

local zergling = make_unit{class = 'regular_enemy', type = 'swarmer', level = 1, faction = 'enemy'}
check(near(zergling.max_hp, 35), 'a level-1 swarmer has 35 hp: ' .. zergling.max_hp)
check(near(zergling.dmg, 5 * PRESTIGE_ENEMY_DAMAGE) and near(zergling.dmg, 6.5), 'deals 6.5 a hit (5 x 1.3): ' .. zergling.dmg)
check(zergling.def == 0, 'has no armour: ' .. zergling.def)
check(near(zergling.attack_cooldown, 0.497) and zergling.cast_time == 0, 'hits every 0.497 s')
check(near(zergling.mvspd, 50) and near(zergling.mvspd, SWARMER_SPEED) and near(zergling.mvspd / archer.mvspd, 0.5), 'moves at 50 px/s, half the Archer: ' .. zergling.mvspd)
check(near(archer:calculate_damage(zergling.dmg), 5.2), 'an Archer troop takes 5.2 of the 6.5 (armour 25)')
check(near(zergling:calculate_damage(archer.dmg), 16.5), 'a swarmer takes the full 16.5')
local tank = make_unit{class = 'special_enemy', type = 'tank', level = 1, faction = 'enemy'}
check(tank.def == 25 and near(tank.max_hp, 280 * 0.55 * PRESTIGE_SPECIAL_HP), 'other enemies keep their armour; a tank has 77 hp: ' .. tank.max_hp)
check(near(tank:calculate_damage(archer.dmg), 13.2), 'and take 13.2 of an arrow')
check(Prestige.drop_count('special_enemy', tank.max_hp, SCALED_ENEMY_HP(1, REGULAR_ENEMY_HP) * enemy_type_to_stats.swarmer.hp) == 5, 'a tank drops five')
local sword = make_unit{is_troop = true, character = 'sword', level = 1, faction = 'friendly'}
check(sword.max_hp == TROOP_HP * 1.4 and near(sword.dmg, TROOP_DAMAGE * 1.3) and sword.def == 25 * 1.2, 'other troops keep their stats')

-- the Archer's attack, from units/player/archer_troop.lua: an arrow
-- projectile, and Multi-shot's extra arrows at angles
Troop = Object:extend()
do
  local f = assert(io.open('game_constants.lua', 'rb')); local text = f:read('*a'); f:close()
  MULTISHOT_ANGLE_OFFSET = assert(loadstring('return ' .. text:match('MULTISHOT_ANGLE_OFFSET = ([^\r\n]+)')))()
end
main = {current = {main = {}, friendlies = {}, enemies = {}, effects = {}}}
blue = {[0] = 'blue'}
local arrows, casts = {}, {}
ArrowProjectile = function(data) arrows[#arrows + 1] = data end
Cast = function(data) casts[#casts + 1] = data; return data end
local procs = {multishot = {get_damage_multi = function() return 0.25 end}}
Get_Static_Proc = function(_, name) return procs[name] end
dofile('units/player/archer_troop.lua')
local a = {dmg = archer.dmg, backswing = 0.1, attack_sensor = {rs = archer.attack_range}}
for k, v in pairs(Archer_Troop) do if type(v) == 'function' then a[k] = v end end
local target = {x = 50, y = 0}
a:setup_cast(target)
local spell = casts[1]
check(spell.spellclass == ArrowProjectile and spell.target == target and spell.instantspell and spell.name == 'arrow', 'an attack casts an arrow at its target')
check(spell.spelldata.homing and spell.spelldata.speed == 210 and spell.spelldata.pierce == false and spell.spelldata.spell_duration == 10 and spell.spelldata.on_attack_callbacks, 'a homing, non-piercing arrow at 210 px/s')
check(spell.spelldata.damage() == 16.5, 'for the troop\'s damage')
a:multishot(0, target)
check(#arrows == 2 and near(arrows[1].angle, MULTISHOT_ANGLE_OFFSET) and near(arrows[2].angle, -MULTISHOT_ANGLE_OFFSET), 'Multi-shot fires two more arrows at angles')
check(near(arrows[1].damage(), 16.5 * 0.25) and not arrows[1].target and arrows[1].on_attack_callbacks == false, 'at its damage share, with no target and no attack callbacks')
procs.extraMultishot = {}
a:multishot(0, target)
check(#arrows == 6 and near(arrows[5].angle, MULTISHOT_ANGLE_OFFSET / 2) and near(arrows[6].angle, -MULTISHOT_ANGLE_OFFSET / 2), 'and two more with its third piece')
a:instant_attack(target)
check(#arrows == 7 and arrows[7].target == target and arrows[7].on_attack_callbacks == false, 'a repeat is another arrow at the target')
Prestige.install_tuning()
check(ITEM_SETS.multi_shot.descriptions[1] == 'Shoot extra attacks at an angle (for 25% damage)', 'Multi-shot\'s words fit arrows: ' .. ITEM_SETS.multi_shot.descriptions[1])

-- the swarmer's contact attack, from enemies/enemy.lua: 60 frames a second
-- for ten seconds against a troop it touches
Enemy = {}
unit_states = {stunned = 'stunned', frozen = 'frozen', idle = 'idle'}
DAMAGE_TYPE_PHYSICAL = 'physical'
Circle = function(x, y, rs) return {x = x, y = y, rs = rs} end
assert(loadstring(source_between('enemies/enemy.lua', '-- A contact attacker (the swarmer) hits', 'function Enemy:set_idle()')))()
local taken = {}
local troop = {x = 10, y = 0, hit = function(_, damage, from, damage_type) taken[#taken + 1] = damage end}
local touching = true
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
check(math.abs(#taken - expected) <= 1 and near(taken[1], 6.5), 'a held contact hits every 0.497 s: ' .. #taken .. ' hits in 10 s')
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

-- The tree's filler beads reach the troop's own stats: Prestige.troop_rules
-- puts their sums on the troop before its stats are first worked out, and
-- the base damage and speed read them (Bloodlust's move speed multiplies on
-- top)
do
  state = {}
  Prestige.progress().xp = 1e6
  local run = Prestige.new_run(20)
  for _, id in ipairs{'focus_b0', 'focus', 'focus_b1', 'frenzy_b0', 'bloodlust', 'frenzy_b1', 'point_blank'} do
    check(Prestige.buy(id), 'buys ' .. id)
  end
  local fields = Prestige.troop_rules({character = 'archer'})
  check(near(fields.filler_damage, 0.1) and near(fields.filler_move, 0.1), 'two damage beads and two move beads held: +10% each')
  local t = make_unit{is_troop = true, character = 'archer', level = 1, faction = 'friendly', filler_damage = fields.filler_damage, filler_move = fields.filler_move}
  check(near(t.dmg, 16.5 * 1.1) and near(t.mvspd, 110) and near(t.max_v, 110), 'the troop\'s arrow is 18.15 and it walks at 110: ' .. t.dmg .. ', ' .. t.mvspd)
  local fast = make_unit({is_troop = true, character = 'archer', level = 1, faction = 'friendly', filler_move = 0.2}, {mvspd = 5 * BLOODLUST_SPEED_BOOST_PER_STACK})
  check(near(fast.mvspd, 100 * 1.2 * 1.25), 'four move beads and five Blood rush stacks multiply: 150 px/s: ' .. fast.mvspd)
  check(near(make_unit{is_troop = true, character = 'archer', level = 1, faction = 'friendly'}.dmg, 16.5), 'with no beads, the arrow as authored')
  Prestige.end_run()
end

-- The tree's hit rules through the game's own Helper.Damage:apply_hit: a
-- troop with Focus marks the enemy it hits and the marks raise what the
-- party's hits do; a troop without it goes the old way, touching nothing.
do
  check(archer.party_hit_rules == nil and near(archer.dmg, 16.5), 'with no tree an Archer troop has no hit rules and the authored arrow: the middle gives nothing')
  dofile('engine/datastructures/table.lua')
  default_to = function(v, d) if v == nil then return d end return v end
  hit_slow = function() end
  random = {float = function(_, a, b) return (a + b) / 2 end}
  DAMAGE_TYPE_PHYSICAL = 'physical'
  ELEMENTAL_HIT_DAMAGE_TYPES = {'fire', 'lightning', 'cold'}
  ELEMENTAL_EFFECT_TYPES = {'burn', 'lightning', 'cold'}
  Has_Static_Proc = function() return false end
  player_hit2 = {play = function() end}
  Helper.Time = {time = 0}
  Helper.Unit.teams = {}
  main = {current = {damage_dealt = 0}}
  dofile('helper/helper_damage.lua')
  -- (no particles or sounds here)
  Helper.Damage.apply_death_effects = function() end
  local function enemy(hp, def)
    local e = {hp = hp, max_hp = hp, def = def, isEnemy = true, buffs = {}, class = 'special_enemy', spritesheet = true,
      hfx = {use = function() end}, show_damage_number = function() end, onGotHitCallbacks = function() end,
      onDeathCallbacks = function() end, die = function(self) self.dead = true end}
    e.calculate_damage = Unit.calculate_damage
    return e
  end
  local function troop(rules)
    local t = {is_troop = true, character = 'archer', crit_chance = 0, dmg = 16.5,
      onPrimaryHitCallbacks = function() end, onHitCallbacks = function() end, onKillCallbacks = function() end,
      get_elemental_damage_stats = function() return {burn = 0, lightning = 0, cold = 0} end}
    for k, v in pairs(rules or {}) do t[k] = v end
    return t
  end
  local function arrows_to_kill(e, t)
    local n = 0
    while not e.dead and n < 100 do
      n = n + 1
      Helper.Time.time = Helper.Time.time + 0.2
      Helper.Damage:primary_hit(e, t.dmg, t, DAMAGE_TYPE_PHYSICAL, true)
    end
    return n
  end
  local plain_troop = troop()
  local tank = enemy(56, 25)
  check(arrows_to_kill(tank, plain_troop) == 5 and tank.focus_stacks == nil, 'without Focus a tank takes five arrows and is left unmarked')
  state = {}
  Prestige.progress().xp = 1e6
  local run = Prestige.new_run(1)
  check(Prestige.buy('focus_b0') and Prestige.buy('focus'), 'Focus bought')
  local focus_troop = troop()
  Prestige.troop_rules(focus_troop)
  check(focus_troop.party_hit_rules and focus_troop.focus_max_stacks == 4, 'a troop made with Focus held has the rule')
  tank = enemy(56, 25)
  check(arrows_to_kill(tank, focus_troop) == 4, 'with Focus a tank takes four arrows, through the game\'s own hit')
  local swarmer = enemy(35, 0)
  check(arrows_to_kill(swarmer, focus_troop) == 3, 'and a swarmer still three')
  local boss = enemy(1e6, 25)
  for _ = 1, 10 do Helper.Damage:primary_hit(boss, 16.5, focus_troop, DAMAGE_TYPE_PHYSICAL, true) end
  check(boss.focus_stacks == 4 and near(1e6 - boss.hp, 13.2 * (1 + 1.05 + 1.1 + 1.15 + 6 * 1.2)), 'a boss: four marks, then +20% an arrow')
  local hp = boss.hp
  Helper.Damage:indirect_hit(boss, 10, focus_troop, DAMAGE_TYPE_PHYSICAL, false)
  check(near(hp - boss.hp, 8 * 1.2) and boss.focus_stacks == 4, 'a splash feels the marks and adds none')
  Helper.Time.time = Helper.Time.time + PRESTIGE_FOCUS.seconds + 0.1
  hp = boss.hp
  Helper.Damage:primary_hit(boss, 16.5, focus_troop, DAMAGE_TYPE_PHYSICAL, true)
  check(near(hp - boss.hp, 13.2) and boss.focus_stacks == 1, 'after ' .. PRESTIGE_FOCUS.seconds .. ' s without an arrow the marks are gone')
  Prestige.end_run()
end

print('archer_swarmer_stats: ' .. passed .. ' checks passed')
