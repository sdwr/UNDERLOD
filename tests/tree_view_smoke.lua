-- Drives the tree view (tree_view.lua) on its own, in rectangles of any
-- size, with the engine stubbed out:   lua tests/tree_view_smoke.lua
-- Every draw call is checked for argument types; nothing is rendered.
unpack = unpack or table.unpack
math.atan2 = math.atan2 or math.atan
gw, gh = 480, 270
sx, sy = 4, 4      -- a 1920x1080 window
full_res_draws = {}
IN_TRANSITION = false
state = {}
slow_amount = 1

local function num(v, what) assert(type(v) == 'number' and v == v and math.abs(v) < 1e6, 'bad number for ' .. what .. ': ' .. tostring(v)) end
local function col(c, what) assert(type(c) == 'table' and type(c.r) == 'number' and type(c.a) == 'number', 'bad colour for ' .. what); num(c.r, what); num(c.a, what) end

Color = setmetatable({}, {__call = function(_, r, g, b, a)
  num(r, 'Color r'); num(g, 'Color g'); num(b, 'Color b'); num(a, 'Color a')
  return {r = r, g = g, b = b, a = a}
end})
local function ramp(r, g, b) return setmetatable({}, {__index = function() return {r = r, g = g, b = b, a = 1} end}) end
fg, bg, yellow, red, green, blue, orange, purple, brown, grey, black, white =
  ramp(.85,.85,.85), ramp(.19,.19,.19), ramp(.98,.81,0), ramp(.91,.11,.22), ramp(.55,.75,.25), ramp(0,.6,.84), ramp(.94,.44,.13), ramp(.56,.33,.62), ramp(.45,.33,.25), ramp(.5,.5,.5), ramp(0,0,0), ramp(1,1,1)
character_colors = {archer = yellow[0], sword = white[0], shotgun = orange[0], laser = blue[0]}
modal_transparent = {r = 0, g = 0, b = 0, a = .5}

local function make_font(size) return {h = size, is_font = true, get_text_width = function(self, t) assert(type(t) == 'string'); return #t * size * 0.5 end} end
local font = make_font(8)
pixul_font, fat_font = font, font
local fonts_made = {}
Font = function(name, size)
  assert(name == 'PixelifySans-Medium' or name == 'InstrumentSans-Regular' or name == 'InstrumentSans-Bold', 'font file ' .. tostring(name))
  local f = io.open('assets/fonts/' .. name .. '.ttf', 'rb'); assert(f, name .. '.ttf is in assets/fonts'); f:close()
  num(size, 'font size'); assert(size == math.floor(size) and size >= 6 and size <= 200, 'font size ' .. size)
  fonts_made[name .. size] = true
  return make_font(size)
end

local draws = 0
graphics = {
  push = function(x, y, r, sx, sy) num(x, 'push'); num(y, 'push'); num(sx, 'push sx') end,
  pop = function() end,
  rectangle = function(x, y, w, h, rx, ry, c, lw) num(x, 'rect'); num(y, 'rect'); num(w, 'rect'); num(h, 'rect'); col(c, 'rect'); draws = draws + 1 end,
  circle = function(x, y, r, c, lw) num(x, 'circle'); num(y, 'circle'); num(r, 'circle r'); col(c, 'circle'); draws = draws + 1 end,
  line = function(x1, y1, x2, y2, c, lw) num(x1, 'line'); num(y2, 'line'); col(c, 'line'); num(lw, 'line width'); draws = draws + 1 end,
  polygon = function(v, c, lw) assert(type(v) == 'table' and #v >= 6 and #v % 2 == 0, 'polygon vertices'); for _, n in ipairs(v) do num(n, 'polygon') end; col(c, 'polygon'); draws = draws + 1 end,
  print = function(t, f, x, y, r, sx, sy, ox, oy, c) assert(type(t) == 'string', 'print text'); assert(f.is_font, 'print font'); num(x, 'print'); num(y, 'print'); col(c, 'print'); draws = draws + 1 end,
  translate = function(x, y) num(x, 'translate'); num(y, 'translate') end,
  polyline = function(c, w, pts) col(c, 'polyline'); num(w, 'polyline width'); assert(type(pts) == 'table' and #pts >= 4, 'polyline points'); draws = draws + 1 end,
  gradient_circle = function(x, y, r, a, b) num(x, 'glow'); num(y, 'glow'); num(r, 'glow r'); assert(r >= 0); col(a, 'glow'); col(b, 'glow'); draws = draws + 1 end,
}
graphics.print_centered = graphics.print

local function class(parent)
  local c = {}
  c.__index = c
  c.extend = function(self) return class(self) end
  c.implement = function() end
  c.is = function(self, other) return getmetatable(self) == other end
  return setmetatable(c, {__index = parent, __call = function(cls, ...) local o = setmetatable({}, cls); if o.init then o:init(...) end; return o end})
end
Object = class()
State = {}
GameObject = {}
WorldManager = class()
function Object.init_state(self, name) self.name = name end
function Object.init_game_object(self) self.t = {destroy = function() end} end
function Object.update_game_object(self, dt) num(dt, 'dt') end
Group = function() return {update = function() end, draw = function() end, destroy = function() end} end
Text = function() return {} end
global_text_tags = {}
local transition
TransitionEffect = function(args) transition = args end
local mouse_x, mouse_y = 0, 0
camera = {get_mouse_position = function() return mouse_x, mouse_y end}
local keys = {}
input = setmetatable({}, {__index = function(_, k) keys[k] = keys[k] or {pressed = false, down = false}; return keys[k] end})
local pointer_shown = false
rawset(input, 'set_mouse_visible', function(_, v) pointer_shown = v end)
global_custom_cursor = {}
Kill_All_Cards = function() end
trigger = {tween = function() end, after = function() end}
local went
main = {transitions = {}, add = function() end, go_to = function(_, name, data) went = {name = name, data = data} end}
-- run.txt: what is saved is read back as a copy, as from a file
local function copy(t)
  if type(t) ~= 'table' then return t end
  local out = {}
  for k, v in pairs(t) do out[k] = copy(v) end
  return out
end
_G.copy = copy
saved_run = {}
system = {save_state = function() end, save_run = function(d) saved_run = copy(d or {}) end, load_run = function() return copy(saved_run) end}
set_cursor_simple = function() end
open_options = function(self) self.paused = true end
close_options = function(self) self.paused = false end
random = {float = function() return 1 end}
local played = {}
local snd = {play = function() end}
ui_switch1, ui_transition1 = snd, snd
love = {sound = {newSoundData = function(n) assert(n > 0); return {setSample = function(_, i, v) assert(v >= -1 and v <= 1) end} end}, audio = {newSource = function() return {} end}}
local line_style, scissor = 'rough', false
love.graphics = {
  setLineStyle = function(s) line_style = s end, setLineJoin = function() end,
  setScissor = function(x, y, w, h) scissor = x ~= nil; if x then num(x, 'scissor'); assert(w > 0 and h > 0) end end,
  newMesh = function() return {setVertexAttribute = function(_, i, attr, r, g, b, a) num(r, 'mesh'); num(a, 'mesh') end} end,
  draw = function(m, x, y, r, w, h) num(x, 'mesh draw'); num(w, 'mesh draw'); draws = draws + 1 end,
  getColor = function() return 1, 1, 1, 1 end, setColor = function() end,
}
love.mouse = {getPosition = function() return mouse_x, mouse_y end, setCursor = function() end, getSystemCursor = function(n) assert(n == 'hand'); return {} end}
sfx = {}
ripple = {newSound = function() return {play = function(self, o) assert(o.volume) end} end}
Start_New_Run = function() return {level = 1, units = {}, gold = 8, prestige_run = {}} end
Save_Run = function(d) system.save_run(d) end
Get_Basic_Unit = function(c) return {character = c, level = 1, xp = 0, items = {}} end
UNIT_LEVEL_TO_NUMBER_OF_TROOPS = {[1] = 2, [2] = 3, [3] = 4}
Is_Boss_Level = function(l) return (l == 10 and 'stompy') or (l == 20 and 'dragon') or nil end
LEVEL_SPAWN_POOLS = {[1] = {spawn_director = {setpoints = {swarmer = 15, tank = 1}}}, [2] = {specials = {{type = 'pulsar', at = 0.3}}}}
SCALED_ENEMY_HP = function(level, base) return base end
dofile('items/constants.lua')
dofile('items/items_v2.lua')
dofile('prestige/prestige.lua')
dofile('prestige/prestige_audio.lua')
dofile('prestige/svg_path.lua')
local real_play = PrestigeAudio.play
PrestigeAudio.play = function(name, v) played[name] = (played[name] or 0) + 1; return real_play(name, v) end
dofile('prestige/tree_view.lua')

local function check(cond, msg) if not cond then error('FAILED: ' .. msg, 2) end end
local changes = 0
local view = TreeView{on_change = function() changes = changes + 1 end}
local function frame(n)
  for _ = 1, (n or 1) do
    view:update(1/60, mouse_x, mouse_y, true)
    view:draw()
    view:draw_tooltip()
    assert(not scissor, 'the view leaves the scissor as it found it')
  end
end
local function point_at(id)
  local n = Prestige.NODE[id]
  local L = view.L
  mouse_x, mouse_y = L.ox + n.x*L.s, L.oy + n.y*L.s
end
local function click(id)
  point_at(id)
  frame()
  check(view.hovered and view.hovered.id == id, id .. ' can be pointed at')
  view:click()
  frame()
end

-- one view, any rectangle: the tree is scaled to fit it whole (up to
-- TREE_VIEW_MAX_SCALE) and centred on the Archer
local V = Prestige.VIEW
check(V.w == 700 and V.h == 740 and V.cx == 0 and V.cy == 0, 'the view box is centred on the Archer')
for _, rect in ipairs{{0, 0, 700, 740}, {100, 50, 225, 560}, {700, 80, 1200, 400}, {0, 0, 4000, 4000}} do
  local L = view:set_rect(rect[1], rect[2], rect[3], rect[4], 1)
  check(math.abs(L.s - math.min(rect[3]/V.w, rect[4]/V.h, TREE_VIEW_MAX_SCALE)) < 1e-9, 'scale fits the rectangle')
  check(L.ox == rect[1] + rect[3]/2 and L.oy == rect[2] + rect[4]/2, 'centred in it')
end
check(view.L.s == TREE_VIEW_MAX_SCALE and TREE_VIEW_MAX_SCALE == 1.5, 'never more than 1.5 times its size')
-- a view box off the first node moves the tree so the box's middle is centred
V.cx, V.cy = -100, 50
local L = view:set_rect(0, 0, 700, 740, 1)
check(L.ox == 350 + 100 and L.oy == 370 - 50, 'an off-centre box is centred')
V.cx, V.cy = 0, 0
view:set_rect(200, 100, 900, 600, 0.75)

-- n points free to spend: the save's XP set to buy them
local function give(n)
  local xp = 0
  for i = 1, Prestige.points_spent() + n do xp = xp + Prestige.bar_cost(i) end
  Prestige.progress().xp = xp
end
Prestige.new_run(1)
give(3)
view:reveal()
check(view:node_alpha('focus') == 0 and view.appear.archer.at < view.appear.focus.at, 'dark at first, the held Archer coming up first')
frame(60)
for _, n in ipairs(Prestige.NODES) do check(view:node_alpha(n.id) == 1, n.id .. ' comes up within a second') end

-- pointing: only inside the rectangle
mouse_x, mouse_y = 10, 10; frame()
check(view.hovered == nil, 'nothing is pointed at outside the view')
point_at('focus_b0'); view:update(0, mouse_x, mouse_y, false)
check(view.hovered == nil, 'or while it is not active')
check(view:update(0, mouse_x, mouse_y, true) == true and view.hovered.id == 'focus_b0', 'the bead each way out of the middle can be bought straight away')
check(view:update(0, mouse_x, mouse_y, true) and view:node_title(Prestige.NODE.focus) == 'Focus' and view:node_effect(Prestige.NODE.focus):find('+5% damage taken', 1, true), 'nodes say what they do, with their numbers')
check(view:node_title(Prestige.NODE.archer) == 'Archer' and view:node_effect(Prestige.NODE.archer):find('Always held', 1, true), 'the Archer says it is always held')
check(view:node_title(Prestige.NODE.out_n_ne) == '+5% damage' and view:node_title(Prestige.NODE.out_se_s) == '+5% move speed' and view:node_effect(Prestige.NODE['repeat']) == '20% chance to fire twice', 'beads and set nodes say their numbers')
local tip = view:tooltip_lines(Prestige.NODE.splash)
check(#tip == 3 and tip[1].text == 'Splash' and tip[2].text == 'Arrows splash 40% damage within 15 px' and tip[3].text == 'Not connected', 'a tooltip is three lines: name, what it does, and why it cannot be bought yet')
tip = view:tooltip_lines(Prestige.NODE.spread_b0)
check(#tip == 3 and tip[1].text == '+5% damage' and tip[2].text == 'Stacks with other beads' and tip[3].text == 'Click to buy', 'a bead: name, a few words, click to buy')
for _, n in ipairs(Prestige.NODES) do
  local lines = view:tooltip_lines(n)
  check(#lines == 3, n.id .. ': a three-line tooltip')
  for _, line in ipairs(lines) do check(line.text ~= Prestige.BRANCHES[n.branch].name and not line.text:find(' point', 1, true) or line.text == 'No points left', n.id .. ': no branch line, no price line: ' .. line.text) end
  check(#n.text <= 75 and not n.text:find('\n', 1, true), n.id .. ' says what it does in one short line (' .. #n.text .. ')')
end
point_at('precision'); frame()
check(view:update(0, mouse_x, mouse_y, true) == false, 'a node further out is not clickable yet')
tip = view:tooltip_lines(Prestige.NODE.precision)
check(tip[#tip].text == 'Not connected', 'and its tooltip says why')
for _, n in ipairs(Prestige.NODES) do
  for _, line in ipairs(view:tooltip_lines(n)) do check(not line.text:find('comes first', 1, true), n.id .. ': nothing comes first') end
end

-- buying and handing back
click('precision'); check(played.deny == 1 and view.toast.text == 'Not connected' and changes == 0, 'a node not yet reached is refused')
click('focus'); check(not Prestige.has('focus') and played.deny == 2 and view.toast.text == 'Not connected', 'a first notable waits for its bead')
click('focus_b0'); check(Prestige.has('focus_b0') and played.node == 1 and changes == 1, 'the bead bought, with the small sound, and the host told')
click('focus'); check(Prestige.has('focus') and played.nodeBig == 1 and changes == 2, 'then the notable, with its sound')
click('out_n_ne'); check(not Prestige.has('out_n_ne') and view.toast.text == 'Not connected', 'a bead further out waits for a neighbour')
click('precision'); check(not Prestige.has('precision') and view.toast.text == 'Not connected', 'the next notable waits for the beads before it')
click('in_ne'); check(Prestige.has('in_ne') and changes == 3 and Prestige.points() == 0, 'a step across towards Splash with the third point')
click('splash'); check(not Prestige.has('splash') and view.toast.text == 'No points left', 'no points, no node')
tip = view:tooltip_lines(Prestige.NODE.splash)
check(tip[#tip].text == 'No points left', 'and its tooltip says so')
click('in_ne'); check(not Prestige.has('in_ne') and played.click == 1 and changes == 4, 'handed back')
click('archer'); check(Prestige.has('archer') and view.toast.text == 'Always kept', 'the Archer is kept')
tip = view:tooltip_lines(Prestige.NODE.archer)
check(tip[#tip].text == 'Always kept', 'and says so')
give(10)
click('focus_b1')
check(Prestige.has('focus_b1') and played.node == 3, 'another bead, with the small sound')
tip = view:tooltip_lines(Prestige.NODE.focus_b1)
check(tip[2].text == 'Total: +10% damage' and tip[3].text == 'Click to refund', 'its tooltip says the total held: ' .. tip[2].text)
click('in_ne'); click('splash'); click('spread_b1'); click('multishot'); click('out_e_se'); click('storm')
check(Prestige.has('out_e_se') and Prestige.has('storm') and played.node == 6, 'across to Splash, out to Multi-Shot and round the outer web to Storm')
check(view:node_effect(Prestige.NODE.out_e_se) == 'Total: +25% damage', 'five damage beads held: +25%')
click('splash'); check(Prestige.has('splash') and view.toast.text == 'Other nodes hang from it', 'a node others hang from is kept')
give(100)
for _, n in ipairs(Prestige.NODES) do point_at(n.id); frame(1) end
check(view:click() and view.hovered ~= nil, 'a click on a node is taken')
mouse_x, mouse_y = 0, 0; frame()
check(not view:click(), 'a click off the tree is not')

-- the tree comes up again (another level: the same tree)
local held = Prestige.held_count()
Prestige.new_run(2)
view:reveal()
check(Prestige.held_count() == held and Prestige.has('storm'), 'another level, the same tree')
check(view.toast == nil and view:node_alpha('curse') == 0, 'reveal starts over')
frame(80)
check(view:node_alpha('curse') == 1, 'and the far end comes up')
frame(60 * 4)
check(view.toast == nil, 'toasts go')

print('tree_view_smoke: ok, ' .. draws .. ' draw calls checked')
