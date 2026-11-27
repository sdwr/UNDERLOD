-- Drives the prestige screen with the engine stubbed out, to catch errors in
-- its own code without LOVE:   lua tests/prestige_screen_smoke.lua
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
system = {save_state = function() end, save_run = function() end, load_run = function() return {} end}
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
Start_New_Run = function() return {level = 1, units = {}, gold = 8} end
Save_Run = function() end
Get_Basic_Unit = function(c) return {character = c, level = 1, xp = 0, items = {}} end
UNIT_LEVEL_TO_NUMBER_OF_TROOPS = {[1] = 2, [2] = 3, [3] = 4}
Is_Boss_Level = function(l) return (l == 6 and 'stompy') or (l == 11 and 'dragon') or nil end
LEVEL_SPAWN_POOLS = {[1] = {spawn_director = {setpoints = {swarmer = 15, tank = 1}}}, [2] = {specials = {{type = 'pulsar', at = 0.3}}}}
dofile('items/constants.lua')
dofile('items/items_v2.lua')
dofile('prestige/prestige.lua')
dofile('prestige/prestige_audio.lua')
dofile('prestige/svg_path.lua')
local real_play = PrestigeAudio.play
PrestigeAudio.play = function(name, v) played[name] = (played[name] or 0) + 1; return real_play(name, v) end
dofile('prestige/prestige_screen.lua')

local function check(cond, msg) if not cond then error('FAILED: ' .. msg, 2) end end
local screen = PrestigeScreen('prestige_screen')
local function frame(n)
  for _ = 1, (n or 1) do
    screen:update(1/60)
    screen:draw()
    local queued = full_res_draws
    full_res_draws = {}
    if not IN_TRANSITION then for _, fn in ipairs(queued) do fn() end end
    assert(line_style == 'rough' and not scissor, 'the page leaves the line style and scissor as it found them')
    for _, k in pairs(keys) do k.pressed = false end
  end
end
local function point_at(id)
  local n = Prestige.NODE[id]
  local L = screen:layout()
  mouse_x, mouse_y = L.ox + n.x*L.s, L.oy + n.y*L.s
end
local function click(id)
  point_at(id)
  frame()
  check(screen.hovered and screen.hovered.id == id, id .. ' can be pointed at')
  input.m1.pressed = true
  frame()
end

-- a new save: the archer alone, the rest coming up with the ripple
local start_cores = PRESTIGE_GATE_PRICE + Prestige.NODE['archer_a1'].cost + Prestige.NODE['archer_a2'].cost + 5
Prestige.data().extra = start_cores
screen:on_enter()
IN_TRANSITION = true
frame(30)
check(screen.time == 0 and not played.treeOpenQuiet, 'the page waits for the wipe to cross')
IN_TRANSITION = false
frame(1)
check(played.treeOpenQuiet == 1, 'the quiet opening plays on a small tree')
check(pointer_shown == true, 'the system pointer is shown over the page')
frame(20)
check(screen:node_alpha('archer') == 0, 'dark at first')
frame(60 * 4)
check(screen:node_alpha('archer') == 1 and screen:node_alpha('power') == 1, 'the archer and the first node are up')
check(screen:node_alpha('archer_a1') == 0 and screen:node_alpha('sword') == 0, 'and nothing else is shown')
point_at('archer_a1'); frame(2); check(screen.hovered == nil, 'what is not shown cannot be pointed at')

-- the first node: double damage
point_at('power'); frame(2)
check(screen.hovered and screen.hovered.id == 'power' and screen:tooltip_lines(screen.hovered)[1].text == 'Double damage', 'it has its tooltip')
click('power'); check(Prestige.has('power') and played.nodeBig == 1 and Prestige.cores() == start_cores - PRESTIGE_GATE_PRICE, 'it is bought, with its sound')
frame(40)
check(screen:node_alpha('archer_a1') == 1 and screen:node_alpha('sword') == 1, 'its neighbours and the archer\'s come up')
check(screen:node_alpha('archer_a2') == 0, 'the rest of the tree is not shown yet')

-- buying walks the arm and opens the whole tree
click('archer_a1'); check(Prestige.has('archer_a1') and played.node == 1, 'a bead is bought, with its sound')
frame(40)
click('archer_a2'); frame(40)
click('archer_a3')
check(not Prestige.has('archer_a3') and Prestige.cores() == 5, 'the third bead costs more than is left')
check(played.deny == 1 and screen.toast ~= nil, 'and is refused with a sound and a reason')
Prestige.data().cores = 100000; Prestige.data().extra = 100000 + Prestige.spent(Prestige.data().tree)
click('archer_a3'); check(screen.whole and screen.reveal_at ~= nil, 'the fifth node opens the whole tree')
frame(60 * 7)
check(played.unlock3 == 1, 'the reveal has its music')
check(screen:node_alpha('laser_y') == 1, 'and the far end of the tree is up')
click('archer_an'); check(played.nodeBig == 2, 'a notable rings out')
click('sword'); click('sword_l2'); click('sword_l3')
check(Prestige.unit_damage_mult('sword') == 2.5 and Prestige.unit_damage_mult('archer') == 1, 'damage nodes are bought')
check(screen:node_title(Prestige.NODE['sword_l2']) == 'Sword damage' and screen:node_effect(Prestige.NODE['sword_l2']) == '+50% damage for the Sword', 'and say what they do')
check(screen:node_effect(Prestige.NODE['sword_l3']) == '+100% damage for the Sword', 'both of them')
check(screen:node_effect(Prestige.NODE['sword']) == 'Adds a Sword to your party' and screen:node_effect(Prestige.NODE['archer']) == 'Adds 3 Archers to your party', 'a unit says what it adds')

-- every node's tooltip, held or not
for _, n in ipairs(Prestige.NODES) do point_at(n.id); frame(2) end

-- handing back
click('archer_an'); check(not Prestige.has('archer_an') and played.click == 1, 'a held leaf is handed back')
click('archer'); check(Prestige.has('archer') and played.deny == 2, 'the free unit is kept')
click('power'); check(Prestige.has('power') and played.deny == 3 and screen.toast.text == 'Always kept', 'and so is the first node')

-- the options menu pauses the tree
input.escape.pressed = true; frame(); check(screen.paused, 'escape opens options')
input.escape.pressed = true; frame(); check(not screen.paused, 'and closes them')

-- the zone bar: the next zone is shut until this one is cleared
do
  local L = screen:layout()
  mouse_x, mouse_y = L.next_x + L.arrow/2, L.arrow_y + L.arrow/2
  local denied = played.deny
  input.m1.pressed = true; frame()
  check(screen.zone == 1 and played.deny == denied + 1, 'zone 2 is shut')
  Prestige.data().zones[1] = 1
  input.m1.pressed = true; frame()
  check(screen.zone == 2, 'and open once zone 1 is cleared')
  L = screen:layout()
  mouse_x, mouse_y = L.prev_x + L.arrow/2, L.arrow_y + L.arrow/2
  input.m1.pressed = true; frame()
  check(screen.zone == 1, 'and back again')
  L = screen:layout()
  check(screen.challenge == nil and L.challenge_x == nil and PrestigeScreen.toggle_challenge == nil, 'there is no challenge switch')
  check(L.button_label == 'Begin zone 1', 'the button names the zone')
  frame(3)
end

-- beginning the run
do
  local L = screen:layout()
  mouse_x, mouse_y = L.button_x + L.button_w/2, L.button_y + L.button_h/2
  frame(); check(screen.over_button, 'the button can be pointed at')
  input.m1.pressed = true; frame()
end
check(transition and screen.transitioning and played.level == 1, 'begin run starts the transition')
transition.transition_action()
check(went and went.name == 'world_manager', 'and goes to the arena')
check(#went.data.units == 2 and went.data.level == 1 and went.data.run_cores == 0, 'with the party the tree gives')
check(went.data.zone == 1 and went.data.challenge == nil, 'in the zone that was chosen')
check(went.data.units[2].character == 'sword' and went.data.units[2].level == 1 and went.data.units[2].troop_count == 1, 'one sword troop, at level 1')
check(went.data.units[1].troop_count == 3, 'and three archers')
screen:on_exit()
check(pointer_shown == false, 'the system pointer is hidden again on the way out')

-- coming back from a run
went = nil
main.current = nil
system.load_run = function() return {zone = 2, level = 4, run_cores = 7, units = {{}}} end
local before = Prestige.data().runs
Go_To_Prestige_Screen()
check(Prestige.data().runs == before + 1, 'an unfinished saved run is counted as over')
check(went and went.name == 'prestige_screen', 'and the tree opens')
local again = PrestigeScreen('prestige_screen')
again:on_enter()
screen = again
frame(1)
check(again.summary and again.summary.earned == 7 and again.summary.level == 4 and again.summary.length == 5 and not again.summary.cleared, 'with the run summary')
check(again.zone == 2 and played.treeOpen == 1, 'its zone chosen, and the full opening')
frame(60 * 9)

local n = 0
for _ in pairs(fonts_made) do n = n + 1 end
check(n >= 6, 'the page set its own fonts (' .. n .. ')')

-- the main menu and "restart run" start a run without showing the tree
went = nil
main.current = nil
system.load_run = function() return {} end
Start_New_Run_And_Go_To_Buy_Screen = function() Prestige_Start_Run() end
Start_New_Run_And_Go_To_Buy_Screen()
check(went and went.name == 'world_manager' and went.data.level == 1 and #went.data.units >= 1, 'a new run goes straight to level 1')
check(went.data.zone == Prestige.highest_unlocked() and went.data.zone == 2, 'of the furthest zone that is open')

print('prestige_screen_smoke: ok, ' .. draws .. ' draw calls checked')
