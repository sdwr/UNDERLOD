-- Run from the repository root: luajit tests/mortar_shell.lua (or texlua).
-- Ported from master's tests/mortar_shell.lua for the Stompy port on this
-- branch: the 3D MortarShell is used only by Stompy here (Mortar_Spell with a
-- shell_style, and the Avalanche), so the volley checks pass shell_style and
-- the LineMortar rock checks (master-only change) are left out. Plain
-- mortars without a shell_style must still spawn the flat ground Stomp.
loadstring = loadstring or load
unpack = unpack or table.unpack
love = love or {timer = {getTime = function() return 0 end}}
dofile('engine/game/object.lua')
dofile('engine/math/math.lua')
dofile('engine/graphics/color.lua')
local serial = 0
random = {
  uid = function() serial = serial + 1; return serial end,
  float = function(_, lo, hi) return (lo + hi) / 2 end,
  -- the mortar's volley size: the test sets what is rolled
  int = function(_, lo, hi) return math.max(lo, math.min(hi, rolled_int or hi)) end,
}
dofile('engine/game/trigger.lua')
local spawned = {}
GameObject = {
  init_game_object = function(self, args)
    for k, v in pairs(args) do self[k] = v end
    self.x, self.y, self.r = self.x or 0, self.y or 0, self.r or 0
    self.t = Trigger()
    self.spring = {x = 1, pull = function() end}
    spawned[#spawned + 1] = self
  end,
  update_game_object = function(self, dt) self.t:update(dt) end,
}
Physics = {}
Circle = function(x, y, rs)
  return {x = x, y = y, rs = rs, move_to = function(self, nx, ny) self.x, self.y = nx, ny end}
end
orange, red, fg, yellow, black = {[0]=Color('#f07021')}, {[0]=Color('#e91d39')},
  {[0]=Color('#dadada')}, {[0]=Color('#facf00')}, {[0]=Color('#000000')}
grey = {[0] = Color('#808080')}
local sound = {play = function() end}
orb1, earth2, turret_hit_wall2, cannoneer1 = sound, sound, sound, sound
get_dmg_value = function(value) return value end
HitCircle, HitParticle = function() end, function() end
Helper = {Time = {time = 0}, Target = {get_random_enemy = function() return nil end}}
unit_states = {channeling = 'channeling'}
dofile('helper/spells/v2/spell.lua')
-- Match startup order: spells are loaded before miscellaneous_objects.
dofile('helper/spells/v2/mortar.lua')
local f = assert(io.open('miscellaneous_objects.lua'))
local source = f:read('*a'); f:close()
local effects = source:sub(assert(source:find('Stomp = Object:extend()', 1, true)),
  assert(source:find('GroundFlash = Object:extend()', 1, true)) - 1)
assert(loadstring(effects))()
local hits = 0
local victim = {x = 200, y = 160, color = fg[0],
  slow = function() end, hit = function(_, damage) assert(damage == 20); hits = hits + 1 end}
main = {current = {effects = {}, friendlies = {}, main = {get_objects_in_shape = function(_, shape)
  assert(shape.x == 200 and shape.y == 160 and shape.rs == 25)
  return {victim}
end}}}
local caster = {x = 40, y = 160, r = 0}
local target = {x = 200, y = 160}
local volley = Mortar_Spell{unit = caster, target = target, damage = 20, target_offset = 0, shell_style = 'rock'}
volley:fire()
local shell = spawned[#spawned]
assert(shell:is(MortarShell) and shell.chargeTime == 1.5)
local x, y, height = shell:flight_position()
assert(x == 52 and y == 160 and height == 0, 'must launch from current muzzle')
target.x, target.y = 350, 250
caster.x, caster.y = 80, 200
assert(shell.x == 200 and shell.y == 160, 'landing must not follow the target')
for i = 1, 75 do shell:update(0.01) end
x, y, height = shell:flight_position()
assert(math.abs(x - 126) < 0.001 and height > 40 and hits == 0, 'midflight arc without damage')
caster.dead = true
local count = #spawned
volley:update(1)
assert(volley.dead and #spawned == count, 'dead mortar cannot launch more shells')
for i = 1, 76 do shell:update(0.01) end
x, y, height = shell:flight_position()
assert(x == 200 and y == 160 and height == 0)
assert(shell.visual_phase == 'impact' and hits == 1, 'airborne shell lands after caster death')
for i = 1, 30 do shell:update(0.01) end
assert(shell.dead and hits == 1, 'one explosion and cleanup')
caster.dead = false
local next_volley = Mortar_Spell{unit = caster, target = target, damage = 20, target_offset = 0, shell_style = 'rock'}
next_volley:fire()
local next_shell = spawned[#spawned]
assert(next_shell.x == 350 and next_shell.y == 250 and next_shell.source_x == 92)
local flat = Mortar_Spell{unit = caster, target = target, damage = 20, target_offset = 0}
flat:fire()
local flat_shell = spawned[#spawned]
assert(flat_shell:is(Stomp) and not flat_shell:is(MortarShell), 'mortars without shell_style keep the flat Stomp')
print('Mortar checks passed: startup order, fixed target, muzzle position, arc, impact timing, caster death, single damage, cleanup, flat Stomp without shell_style.')

-- Boss rock barrages and line patterns share the same flight/impact code.
grey = {[0] = Color('#808080')}
unit_states.idle, unit_states.casting, unit_states.frozen = 'idle', 'casting', 'frozen'
Helper.Unit = {set_state = function(_, unit, state) unit.state = state end, get_list = function() return {} end}
get_dmg_value = function(value) return type(value) == 'function' and value() or value end
main.current.main.world = {}
main.current.main.get_objects_in_shape = function() return {} end
local before
local function source_between(path, first, last)
  local file = assert(io.open(path)); local text = file:read('*a'); file:close()
  return text:sub(assert(text:find(first, 1, true)), assert(text:find(last, 1, true)) - 1)
end
assert(loadstring(source_between('helper/spells/v2/instants.lua',
  'Avalanche = Object:extend()', 'Boomerang = Object:extend()')))()
Unit = {}
assert(loadstring(source_between('objects.lua', 'function Unit:pick_action()', 'function Unit:update_cast_cooldown(dt)')))()
assert(loadstring(source_between('objects.lua', 'function Unit:end_cast()', 'function Unit:end_channel()')))()
enemy_to_class = {}
dofile('enemies/bosses/stompy.lua')
Set_Enemy_Shape = function(unit) unit.shape = {w = 56, rs = 28} end
get_movement_type_by_enemy_type = function() return 'seek' end
Has_Static_Proc = function() return false end
GOLEM_CAST_TIME, HITS_BEFORE_RETARGETING = 0.5, 5
enemy_attack_cooldowns = {stompy_avalanche = 12}
usurer1 = sound
local boss = {x = 240, y = 135, dmg = 20, type = 'stompy', in_arena_radius = true,
  attack_cooldown_timer = 0, get_random_object_in_shape = function() end,
  put_attack_on_cooldown = function() end, clear_my_target = function() end,
  cast = function(self, attack) self.selected_attack = attack end}
for name, fn in pairs(Unit) do boss[name] = fn end
for name, fn in pairs(enemy_to_class.stompy) do boss[name] = fn end
Helper.Time.time = 100
boss:init_enemy()
local rotation = {}
for _, attack in ipairs(boss.attack_options) do rotation[#rotation + 1] = attack.name end
assert(table.concat(rotation, ',') == 'mortar,summon,avalanche,charge', 'stomp is out of the rotation: ' .. table.concat(rotation, ','))
local avalanche_attack
for _, attack in ipairs(boss.attack_options) do
  if attack.name == 'avalanche' then avalanche_attack = attack end
  if attack.name == 'mortar' then assert(attack.spelldata.shell_style == 'rock') end
end
assert(avalanche_attack and avalanche_attack.priority)
Helper.Time.time = 111
assert(not avalanche_attack.viable())
Helper.Time.time = 112
assert(boss:pick_action() and boss.selected_attack == avalanche_attack, 'avalanche must win the priority selection')
avalanche_attack.oncast()
local args = Deep_Copy_Cast(avalanche_attack)
args.unit = boss
local cast = Cast(args)
boss.castObject = cast
Helper.Time.time = 113
cast:update(1)
local avalanche = spawned[#spawned]
assert(avalanche:is(Avalanche) and boss.state == 'frozen', 'avalanche must survive cast completion')
local start_index = #spawned
for i = 1, 541 do avalanche:update(0.01) end
local rocks = {}
for i = start_index + 1, #spawned do
  local object = spawned[i]
  if object:is(MortarShell) then rocks[#rocks + 1] = object end
end
assert(#rocks == 48, 'six waves of eight rocks')
for _, rock in ipairs(rocks) do
  assert(rock.shell_style == 'rock' and rock.chargeTime == 0.9)
  assert(rock.source_x == 240 and rock.source_y == 123)
end
assert(avalanche.dead and boss.state == 'idle', 'boss must resume after avalanche')
assert(not avalanche_attack.viable(), 'avalanche cadence must reset on cast')

local interrupted = Avalanche{group = main.current.main, unit = boss, team = 'enemy', damage = 20}
interrupted:update(0.01)
local live_rock = spawned[#spawned]
boss.dead = true
before = #spawned
interrupted:update(5)
assert(interrupted.dead and #spawned == before, 'boss death must stop future waves')
for i = 1, 91 do live_rock:update(0.01) end
assert(live_rock.visual_phase == 'impact', 'airborne avalanche rocks must land')
print('Stompy checks passed: fixed pattern, avalanche priority, full 48-rock cast, recovery, death handling.')

-- The mortar enemy lobs its volley as 'round' shells: three, from the
-- muzzle facing each landing spot, each landing as its warning completes
-- and hitting once; never the flat Stomp. Stompy's rocks keep their look.
do
  MORTAR_SHOTS, MORTAR_SHOT_INTERVAL, MORTAR_TARGET_OFFSET = nil, nil, nil
  enemy_attack_cooldowns.mortar = 6.5
  local mortar_hits = 0
  local troop = {x = 300, y = 135, color = fg[0], slow = function() end,
    hit = function(_, damage) assert(damage == 20); mortar_hits = mortar_hits + 1 end}
  Helper.Target.get_random_enemy = function() return troop end
  Helper.Target.get_closest_enemy = function() return troop end
  local rings = 0
  -- (Stomp's own hit marker on a troop is a 6 px circle; the round's ring is its own)
  HitCircle = function(args) if args.rs == MORTAR_SHELL_STYLES.round.ring then rings = rings + 1 end end
  main.current.main.get_objects_in_shape = function(_, shape)
    if math.distance(shape.x, shape.y, troop.x, troop.y) <= shape.rs then return {troop} end
    return {}
  end
  dofile('enemies/regular/mortar.lua')
  local m = {x = 100, y = 135, r = math.pi, dmg = 20, level = 1, t = Trigger()}
  for k, v in pairs(enemy_to_class.mortar) do m[k] = v end
  m:init_enemy()
  assert(m.knockback_immune and MORTAR_SHOTS[1] == 1 and MORTAR_SHOTS[2] == 3 and MORTAR_SHOT_INTERVAL == 1.2 and MORTAR_TARGET_OFFSET == 35)
  -- a volley is one, two or three shells, rolled each time
  do
    local real_spell = Mortar_Spell
    local asked = {}
    Mortar_Spell = function(args) asked[#asked + 1] = args.num_shots end
    for _, n in ipairs({1, 2, 3}) do rolled_int = n; m:fire_volley() end
    rolled_int = 0; m:fire_volley()
    rolled_int = 9; m:fire_volley()
    Mortar_Spell = real_spell
    rolled_int = 3
    assert(asked[1] == 1 and asked[2] == 2 and asked[3] == 3 and asked[4] == 1 and asked[5] == 3, 'one to three shells a volley, never fewer or more')
  end
  local first = #spawned
  m.t:update(6.5 * 0.5 + 0.001)
  local volley = spawned[#spawned]
  assert(volley:is(Mortar_Spell) and volley.shell_style == 'round' and volley.spell_duration == 0, 'a volley of rounds, no channel')
  local shells = {}
  for _ = 1, 800 do
    if not volley.dead then volley:update(0.01) end
    for i = first + 1, #spawned do
      local o = spawned[i]
      if o:is(Stomp) and not o.counted then
        o.counted = true
        assert(o:is(MortarShell), 'the mortar never uses the flat Stomp')
        shells[#shells + 1] = {shell = o, born = Helper.Time.time}
      end
    end
    for _, s in ipairs(shells) do if not s.shell.dead then s.shell:update(0.01) end end
    Helper.Time.time = Helper.Time.time + 0.01
  end
  assert(#shells == 3, 'three shells in a volley that rolls three: ' .. #shells)
  for i, s in ipairs(shells) do
    local shell = s.shell
    assert(shell.shell_style == 'round' and shell.style == MORTAR_SHELL_STYLES.round and shell.chargeTime == MORTAR_SHELL_STYLES.round.flight and shell.chargeTime == 2.4)
    assert(shell.shell_color.r == orange[0].r and shell.round_dark.r < shell.shell_color.r and shell.round_core.g >= shell.shell_color.g, 'in the mortar\'s colour, a dark body and a bright core')
    assert(shell.sound_volume == 0.25 and shell.impact_pitch == 1.6, 'lighter sounds than the boss\'s')
    -- from the muzzle, 12 px from the body toward its own landing spot
    local a = math.atan2(shell.y - 135, shell.x - 100)
    assert(math.abs(shell.source_x - (100 + 12 * math.cos(a))) < 1e-6 and math.abs(shell.source_y - (135 + 12 * math.sin(a))) < 1e-6, 'muzzle faces its landing spot')
    assert(math.abs(shell.x - 300) <= 35 and math.abs(shell.y - 135) <= 35, 'lands within 35 px of the troop')
    assert(shell.dead and shell.visual_phase == 'impact', 'landed and gone')
    if i > 1 then assert(math.abs(s.born - shells[i - 1].born - 1.2) < 0.02, 'staggered 1.2 s apart') end
  end
  assert(mortar_hits == 3 and rings == 3, 'each lands once, with its ring: ' .. mortar_hits)
  -- a shell lands when its warning completes, not before
  local shell = MortarShell{group = main.current.main, unit = m, team = 'enemy', x = 300, y = 135, shell_style = 'round',
    shell_color = orange[0], source_x = 112, source_y = 135, rs = 25, chargeTime = 1.5, damage = 20}
  mortar_hits = 0
  assert(shell.chargeTime == 2.4, 'a round flies for its own 2.4 s, whatever the caller gave')
  -- the landing circle is hidden for the first 55% of the flight, then fills from empty
  local circles = {}
  local real_graphics = graphics
  graphics = {push = function() end, pop = function() end, circle = function() end}
  local real_draw_ground = Stomp.draw_ground
  Stomp.draw_ground = function(self) circles[#circles + 1] = self.currentTime / self.chargeTime end
  shell:draw_ground()
  assert(#circles == 0, 'no landing circle at launch')
  for _ = 1, 130 do shell:update(0.01) end
  shell:draw_ground()
  assert(#circles == 0, 'nor at 1.3 s, 54% of the way')
  for _ = 1, 5 do shell:update(0.01) end
  shell:draw_ground()
  assert(#circles == 1 and circles[1] >= 0 and circles[1] < 0.05, 'it shows from 1.32 s, starting empty: ' .. tostring(circles[1]))
  assert(math.abs(shell.currentTime - 1.35) < 1e-6 and shell.chargeTime == 2.4, 'and the flight\'s own clock is left alone')
  for _ = 1, 104 do shell:update(0.01) end
  shell:draw_ground()
  assert(#circles == 2 and circles[2] > 0.95 and circles[2] <= 1, 'and is full as the round lands: ' .. tostring(circles[2]))
  Stomp.draw_ground = real_draw_ground
  local x, y, height = shell:flight_position()
  assert(shell.visual_phase == 'charging' and mortar_hits == 0 and height > 0, 'in the air until the warning ends')
  for _ = 1, 2 do shell:update(0.01) end
  assert(shell.visual_phase == 'impact' and mortar_hits == 1, 'then it lands')
  -- a rock's circle shows from launch, as before
  local rock_circles = 0
  Stomp.draw_ground = function() rock_circles = rock_circles + 1 end
  MortarShell{group = main.current.main, unit = m, team = 'enemy', x = 300, y = 135, shell_style = 'rock',
    source_x = 112, source_y = 135, rs = 25, chargeTime = 0.9, damage = 20}:draw_ground()
  Stomp.draw_ground = real_draw_ground
  graphics = real_graphics
  assert(rock_circles == 1, 'a rock keeps its circle for the whole flight')
  -- the mortar dies mid-flight: what is in the air lands, nothing more is fired
  mortar_hits = 0
  local before = #spawned
  m.dead = false
  m:fire_volley()
  local v2 = spawned[#spawned]
  v2:update(0.25)
  local airborne = spawned[#spawned]
  assert(airborne:is(MortarShell) and #spawned == before + 2)
  m.dead = true
  v2:update(5)
  assert(v2.dead and #spawned == before + 2, 'a dead mortar fires no more shells')
  for _ = 1, 300 do airborne:update(0.01) end
  assert(mortar_hits == 1, 'the shell already in the air still lands')
  -- Stompy's style is untouched: no style entry, its boulder look
  assert(MORTAR_SHELL_STYLES.rock == nil)
  local rock = MortarShell{group = main.current.main, unit = m, team = 'enemy', x = 300, y = 135, shell_style = 'rock',
    source_x = 112, source_y = 135, rs = 25, chargeTime = 1.5, damage = 20}
  assert(rock.style == nil and rock.rock_size and rock.sound_volume == 0.5 and rock.impact_pitch == nil, 'a rock is a rock')
end
print('Mortar enemy checks passed: three lobbed rounds from the muzzle, warning-timed landings, single hits, rounds style, caster death, rocks unchanged.')
