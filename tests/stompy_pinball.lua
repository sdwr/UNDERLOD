-- Run from the repository root: luajit tests/stompy_pinball.lua (or texlua).
-- Checks the pieces of Stompy's pinball charge that run without LOVE:
-- the wall-clipped signal line (Launch_Spell:distance_to_wall), the
-- screen-edge reflection and overlap hits (Enemy:update_launch), and the
-- diagonal-normal corner case in Unit:bounce.
loadstring = loadstring or load
unpack = unpack or table.unpack

local function source_between(path, first, last)
  local file = assert(io.open(path)); local text = file:read('*a'); file:close()
  text = text:gsub('\r\n', '\n')
  return text:sub(assert(text:find(first, 1, true)), assert(text:find(last, 1, true)) - 1)
end

gw, gh = 480, 270
-- Screen bounds helper and charge constants come from game_constants.lua.
assert(loadstring(source_between('game_constants.lua',
  'function Get_Arena_Bounds(arena)', '-- Unit constants')))()
PINBALL_EDGE_MARGIN, PINBALL_REHIT_DELAY, LAUNCH_MAX_V = 2, 0.6, 200

-- Launch_Spell:distance_to_wall
Launch_Spell = {}
assert(loadstring(source_between('helper/spells/v2/launch.lua',
  'function Launch_Spell:distance_to_wall(r)', 'function Launch_Spell:update(dt)')))()
main = {current = {current_arena = {offset_x = 0, offset_y = 0}, friendlies = {}}}
local spell = {x = 100, y = 135, unit = {shape = {rs = 20}}}
for k, v in pairs(Launch_Spell) do spell[k] = v end
local d = spell:distance_to_wall(0)
assert(math.abs(d - (gw - 2 - 20 - 100)) < 1e-6, 'line to right edge: ' .. d)
d = spell:distance_to_wall(math.pi)
assert(math.abs(d - (100 - 2 - 20)) < 1e-6, 'line to left edge: ' .. d)
d = spell:distance_to_wall(math.pi / 2)
assert(math.abs(d - (gh - 2 - 20 - 135)) < 1e-6, 'line to bottom edge: ' .. d)
main.current.current_arena = {offset_x = 480, offset_y = 0}
spell.x = 580
d = spell:distance_to_wall(math.pi)
assert(math.abs(d - (100 - 2 - 20)) < 1e-6, 'arena offset respected: ' .. d)
main.current.current_arena = {offset_x = 0, offset_y = 0}

-- Enemy:update_launch
Enemy = {}
assert(loadstring(source_between('enemies/enemy.lua',
  'function Enemy:update_launch(dt)', 'function Enemy:set_idle()')))()
Helper = {Time = {time = 10}}
Circle = function(x, y, rs) return {x = x, y = y, rs = rs} end
local troop = {id = 7, x = 0, y = 0}
local bounces, hits = 0, {}
local boss = {x = gw - 2 - 20, y = 135, shape = {rs = 20}, pinball_charging = true,
  pinball_heading = 0, pinball_speed = 180,
  set_velocity = function(self, vx, vy) self.vx, self.vy = vx, vy end,
  get_objects_in_shape = function(self, shape) return {troop} end,
  on_pinball_bounce = function() bounces = bounces + 1 end,
  on_pinball_hit = function(_, t) hits[#hits + 1] = t end}
for k, v in pairs(Enemy) do boss[k] = v end
boss:update_launch(0.016)
assert(bounces == 1 and math.abs(boss.vx + 180) < 1e-6 and math.abs(boss.vy) < 1e-6, 'reflects off right edge')
assert(#hits == 1 and hits[1] == troop, 'overlap hit')
Helper.Time.time = 10.3
boss:update_launch(0.016)
assert(bounces == 1 and #hits == 1, 'no rehit inside delay, no double bounce while heading away')
Helper.Time.time = 10.7
boss:update_launch(0.016)
assert(#hits == 2, 'rehit after delay')
troop.dead = true
Helper.Time.time = 20
boss:update_launch(0.016)
assert(#hits == 2, 'dead troops are not hit')
-- corner: both axes reflect
boss.x, boss.y, boss.pinball_heading = 2 + 20, 2 + 20, math.atan2(-1, -1)
boss:update_launch(0.016)
assert(boss.vx > 0 and boss.vy > 0 and bounces == 2, 'corner reflects both axes')
boss.pinball_charging = nil
boss.vx = nil
boss:update_launch(0.016)
assert(boss.vx == nil, 'no-op when not charging')

-- Unit:bounce corner case
Unit = {}
assert(loadstring(source_between('objects.lua', 'function Unit:bounce(nx, ny)', '--self is enemy, other is player')))()
local u = {r = 0.5, get_velocity = function() return 3, 4 end,
  set_velocity = function(self, vx, vy) self.vx, self.vy = vx, vy end}
for k, v in pairs(Unit) do u[k] = v end
u:bounce(0, 1); assert(u.vx == 3 and u.vy == -4)
u:bounce(1, 0); assert(u.vx == -3 and u.vy == 4)
u.r = 0.5
u:bounce(0.7071, 0.7071); assert(u.vx == -3 and u.vy == -4 and math.abs(u.r - (0.5 + math.pi)) < 1e-9, 'corner')
print('Stompy pinball checks passed: wall-clipped line, edge reflection, corner reflection, overlap hits with rehit delay, Unit:bounce corner.')
