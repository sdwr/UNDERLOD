-- Drives the level list and its tree with the engine stubbed out, to catch errors in its
-- own code without LOVE:   lua tests/level_list_smoke.lua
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

-- as tall as LÖVE makes the game's fonts: ascent plus descent, 1.2 to 1.22
-- times the size (assets/fonts' hhea tables)
local function make_font(size) return {h = math.floor(size * 1.22 + 0.5), is_font = true, get_text_width = function(self, t) assert(type(t) == 'string'); return #t * size * 0.5 end} end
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
state_saves = 0
system = {save_state = function() state_saves = state_saves + 1 end, save_run = function(d) saved_run = copy(d or {}) end, load_run = function() return copy(saved_run) end}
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
Create_Blank_Save_Data = function() return {level = 1, units = {}, gold = 0, prestige_run = {}} end
Save_Run = function(d) system.save_run(d) end
Get_Basic_Unit = function(c) return {character = c, level = 1, xp = 0, items = {}} end
UNIT_LEVEL_TO_NUMBER_OF_TROOPS = {[1] = 2, [2] = 3, [3] = 4}
Is_Boss_Level = function(l) return (l == 10 and 'stompy') or (l == 20 and 'dragon') or nil end
-- the real levels, so the panel's roster lines are the ones the game shows
dofile('spawns/levelmanager.lua')
SCALED_ENEMY_HP = function(level, base) return base end
dofile('items/constants.lua')
dofile('items/items_v2.lua')
dofile('prestige/prestige.lua')
-- the unlock chain is what is tested here; the game may ship with every
-- level open (PRESTIGE_ALL_LEVELS_OPEN)
local ALL_LEVELS_OPEN_SHIPPED = PRESTIGE_ALL_LEVELS_OPEN
PRESTIGE_ALL_LEVELS_OPEN = false
dofile('prestige/prestige_audio.lua')
dofile('prestige/svg_path.lua')
local real_play = PrestigeAudio.play
PrestigeAudio.play = function(name, v) played[name] = (played[name] or 0) + 1; return real_play(name, v) end
dofile('prestige/tree_view.lua')
dofile('prestige/level_list_screen.lua')

local function check(cond, msg) if not cond then error('FAILED: ' .. msg, 2) end end
local texts = {}
local real_print = graphics.print
graphics.print = function(t, ...) texts[t] = true; return real_print(t, ...) end
local screen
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
local function point_at(level)
  local L = screen:layout()
  for _, tile in ipairs(L.tiles) do
    if tile.level == level then mouse_x, mouse_y = tile.x + tile.w/2, tile.y + tile.h/2 end
  end
end
-- outlined rectangles drawn, to see which tile is lit
local outlines = {}
local real_rect = graphics.rectangle
graphics.rectangle = function(x, y, w, h, rx, ry, c, lw)
  if lw then outlines[#outlines + 1] = {x = x, y = y, w = w, h = h, lw = lw, c = c} end
  return real_rect(x, y, w, h, rx, ry, c, lw)
end
-- the grid, the panel and the tree: where they are and how big
local function check_layout(where, min_scale)
  local L = screen:layout()
  local cols, rows = #PRESTIGE_LEVEL_ROWS[1], #PRESTIGE_LEVEL_ROWS
  check(cols == 5 and rows == 4 and #L.tiles == 20, where .. ': four rows of five tiles')
  for i, a in ipairs(L.tiles) do
    check(a.place == i and a.level == PRESTIGE_LEVELS[i] and a.row == math.floor((i - 1) / 5) + 1 and a.col == (i - 1) % 5 + 1, where .. ': tile ' .. i .. ' is in its row and column')
    check(a.x >= L.grid_x - 0.01 and a.x + a.w <= L.grid_x + L.grid_w + 0.01 and a.y >= L.head_y + L.head_h and a.y + a.h <= L.py, where .. ': tile ' .. i .. ' is inside the grid, above the details')
    check(a.w >= 100 and a.h >= 90 and a.h <= 0.92 * a.w + 0.01 and a.h >= 0.75 * a.w, where .. ': tile ' .. i .. ' is square-ish and big enough to click (' .. a.w .. 'x' .. a.h .. ')')
    for j, b in ipairs(L.tiles) do
      if i < j then
        local apart = a.x + a.w <= b.x or b.x + b.w <= a.x or a.y + a.h <= b.y or b.y + b.h <= a.y
        check(apart, where .. ': tiles ' .. i .. ' and ' .. j .. ' do not overlap')
      end
    end
  end
  for r = 2, rows do
    local first, above = L.tiles[(r - 1) * 5 + 1], L.tiles[(r - 2) * 5 + 1]
    check(first.x == above.x and first.y >= above.y + above.h + 10 * L.u, where .. ': row ' .. r .. ' is under row ' .. (r - 1) .. ', with room for a link')
  end
  check(Prestige.level_boss(L.tiles[10].level) == 'Stompy' and Prestige.level_boss(L.tiles[20].level) == 'Dragon' and L.tiles[10].col == 5 and L.tiles[20].col == 5, where .. ': the bosses end rows 2 and 4')
  -- every tile's words fit inside it
  do
    local labels = 0
    local real = graphics.print
    graphics.print = function(t, f, x, y, ...)
      if y < L.grid_bottom and x < L.grid_x + L.grid_w and (t:find('^New: ') or t == '3 waves' or t == 'Stompy' or t == 'Dragon' or t:match('^%d+$')) then
        local inside = false
        for _, tile in ipairs(L.tiles) do
          if x >= tile.x + 2*L.u and x + f:get_text_width(t) <= tile.x + tile.w - 2*L.u and y >= tile.y and y + f.h <= tile.y + tile.h then inside = true end
        end
        check(inside, where .. ': "' .. t .. '" fits its tile')
        labels = labels + 1
      end
      return real(t, f, x, y, ...)
    end
    frame()
    graphics.print = real
    check(labels >= 40, where .. ': every tile has its number and its line (' .. labels .. ')')
  end
  check(L.details_h and L.ph >= L.details_h - 0.01, where .. ': the details box is as tall as its lines need (' .. L.ph .. ' for ' .. L.details_h .. ')')
  print(where .. ': tiles ' .. string.format('%.0f x %.0f', L.tiles[1].w, L.tiles[1].h) .. ', details ' .. string.format('%.0f x %.0f', L.pw, L.ph) .. ', tree pane ' .. string.format('%.0f x %.0f', L.tree_w, L.tree_h))
  check(L.grid_w >= 0.44 * (L.bw - 28*L.u) and L.grid_w <= 0.52 * (L.bw - 28*L.u), where .. ': the grid has about half the width')
  check(L.px == L.grid_x and L.py >= L.grid_bottom and L.py + L.ph <= L.by + L.bh and L.px + L.pw < L.tree_x, where .. ': the details are under the grid, inside the page, clear of the tree')
  check(L.start_x >= L.px and L.start_x + L.start_w <= L.px + L.pw and L.start_y > L.points_y and L.start_y + L.start_h <= L.py + L.ph and L.toast_y + 40*L.u <= L.info_y and L.info_y + 60*L.u <= L.py + L.ph, where .. ': Start level, the toast and the notes are in the details, in that order')
  check(L.tree_x > L.grid_x + L.grid_w and L.tree_x + L.tree_w <= L.bx + L.bw + 0.01 and L.tree_y >= L.head_y + L.head_h and L.tree_y + L.tree_h <= L.by + L.bh, where .. ': the tree pane is beside the grid, inside the page')
  local T = screen.tree.L
  local s = T.s
  check(s >= min_scale and s <= TREE_VIEW_MAX_SCALE and Prestige.VIEW.w * s <= L.tree_w + 0.01 and Prestige.VIEW.h * s <= L.tree_h + 0.01, where .. ': the tree fits its pane at ' .. s)
  check(Prestige.RADIUS.hub * s >= 24 and Prestige.RADIUS.bead * s >= 6, where .. ': a hub is ' .. Prestige.RADIUS.hub * s .. ' pixels across the middle, a bead ' .. Prestige.RADIUS.bead * s)
  check(math.abs(T.ox - (L.tree_x + L.tree_w/2)) < 1e-6 and math.abs(T.oy - (L.tree_y + L.tree_h/2)) < 1e-6, where .. ': centred on the first node in its pane')
  for _, tile in ipairs(L.tiles) do
    point_at(tile.level); frame()
    check(screen.hovered == tile.level, where .. ': tile ' .. tile.place .. ' can be pointed at')
  end
  -- the selected tile has the thick edge, and only it
  outlines = {}
  frame()
  for _, tile in ipairs(L.tiles) do
    local lit = false
    for _, o in ipairs(outlines) do
      if math.abs(o.x - (tile.x + tile.w/2)) < 0.01 and math.abs(o.y - (tile.y + tile.h/2)) < 0.01 and math.abs(o.w - tile.w) < 0.01 and o.lw >= 3*L.u - 1e-9 then lit = true end
    end
    check(lit == (tile.level == screen.selected), where .. ': tile ' .. tile.place .. (lit and ' is' or ' is not') .. ' lit')
  end
  return s
end
local function click(level)
  point_at(level)
  frame()
  check(screen.hovered == level, 'level ' .. level .. ' can be pointed at')
  input.m1.pressed = true
  frame()
end
local function point_at_node(id)
  local n = Prestige.NODE[id]
  local L = screen.tree.L
  mouse_x, mouse_y = L.ox + n.x*L.s, L.oy + n.y*L.s
end
local function click_node(id)
  point_at_node(id)
  frame()
  check(screen.tree.hovered and screen.tree.hovered.id == id, id .. ' can be pointed at')
  input.m1.pressed = true
  frame()
end
local function click_start()
  local L = screen:layout()
  mouse_x, mouse_y = L.start_x + L.start_w/2, L.start_y + L.start_h/2
  frame()
  check(screen.over_start, 'Start level can be pointed at')
  input.m1.pressed = true
  frame()
end
local function open_screen()
  texts = {}
  went, transition = nil, nil
  screen = LevelListScreen('level_list')
  screen:on_enter()
  frame(30)
end

-- a new save: level 1 open, the rest locked, level 1 selected
IN_TRANSITION = true
open_screen()
check(screen.time == 0 and not screen.opened, 'the page waits for the wipe to cross')
IN_TRANSITION = false
frame(60)
check(pointer_shown == true, 'the system pointer is shown over the page')
check(texts['Levels'] and texts['Pick a level, spend your points on the tree, and start.'], 'it has its title and note')
for i = 1, #PRESTIGE_LEVELS do check(texts[tostring(i)], 'place ' .. i .. ' has a tile') end
check(texts['20'] and not texts['21'], 'twenty tiles')
check(texts['Stompy'] and texts['Dragon'] and texts['3 waves'], 'boss tiles say their boss, combination tiles their waves')
check(texts['New: Laser'] and texts['New: 3 enemies'] and texts['New: Pulsar'] and texts['New: Swarmer pack'] and texts['New: Sprayer'] and not texts['New: Pulse walker'] and not texts['New: Small archer'] and texts['New: Arcspread'] and not texts['New: Sniper'] and not texts['New: Crossing pack'], 'introduction tiles say what they bring')
check(screen.selected == 1 and Prestige.run and Prestige.run.level == 1 and Prestige.run.points == nil and not Prestige.run.started, 'place 1 is selected')
check(texts['Level 1'] and texts['Swarmer, Tank, Small archer'] and texts['0'] and texts[' points'] and texts['0 / 40 xp'] and texts['Start level'], 'the panel shows the level, what it sends, the points (none on a fresh save), the XP bar and Start level')
check(texts['XP x1. First clear: +20 xp.'], 'and what the level pays')
check(next(saved_run) == nil, 'a selection made for the player is not saved')
check(texts['Clearing it opens level 2.'], 'the details say what clearing it opens')
check(texts['New here: Swarmer, Small archer and Tank.'], 'and what the level brings: its three enemies, named in the details')
local q = {}
for w = 1, Prestige.level_waves(1) do q[w] = tostring(Prestige.wave_quota(1, w)) end
check(texts[#q .. ' waves: collect ' .. table.concat(q, ', ', 1, #q - 1) .. ' and ' .. q[#q] .. ' cores.'], 'and what its waves ask')
local s = check_layout('1920x1080', 1.0)
print('tree scale at 1920x1080: ' .. s)
check(s >= 1.25 and s < TREE_VIEW_MAX_SCALE and TREE_VIEW_MAX_SCALE == 1.5, 'the tree is drawn at about 1.3 on a 1920x1080 window: ' .. s)
for _, n in ipairs(Prestige.NODES) do check(screen.tree:node_alpha(n.id) == 1, 'the whole tree is up: ' .. n.id) end

-- a locked level refuses
click(2)
check(not transition and played.deny == 1 and screen.toast and screen.toast.text == 'Clear level 1 first', 'a locked level is refused, with a sound and a reason')
check(screen.selected == 1, 'and the selection stays')
frame(5)
check(not screen.pointer_hand, 'and is not shown as clickable')

-- the tree in the panel
check(Prestige.has('archer') and Prestige.points() == 0, 'the Archer is held before anything is bought, and no points yet')
point_at_node('frenzy_b0'); frame(2)
check(screen.tree:tooltip_lines(screen.tree.hovered)[3].text == 'No points left', 'with no points nothing can be bought')
-- ctrl+g (a point for testing) fills the bar being filled
local saves_before = state_saves
for _ = 1, 3 do input.lctrl.down = true; input.g.pressed = true; frame(); input.lctrl.down = false end
check(Prestige.points() == 3 and Prestige.xp() == 40 + 110 + 180 and state_saves == saves_before + 3, 'ctrl+g thrice: three bars, three points, saved')
frame(2)
check(texts['3'] and texts['0 / 250 xp'], 'the bar shows the next one')
point_at_node('frenzy_b0'); frame(2)
check(screen.tree.hovered and screen.tree:tooltip_lines(screen.tree.hovered)[1].text == '+5% move speed', 'the bead on the way to Bloodlust has its tooltip')
check(#screen.tree:tooltip_lines(screen.tree.hovered) == 3 and screen.tree:tooltip_lines(screen.tree.hovered)[3].text == 'Click to buy', 'three short lines, the last what a click does')
check(screen.pointer_hand, 'and is shown as clickable: nothing comes first')
click_node('bloodlust')
check(not Prestige.has('bloodlust') and played.deny == 2 and screen.tree.toast.text == 'Not connected', 'a node further out waits for the one before it')
click_node('frenzy_b0'); check(Prestige.has('frenzy_b0') and played.node == 1 and Prestige.points() == 2, 'the bead is bought, with the small sound')
check(saved_run.level == 1 and saved_run.prestige_run.tree == nil and state.prestige.tree.frenzy_b0 == true and not saved_run.prestige_run.started, 'the tree is the save\'s, saved with it, and the selection saved too')
click_node('bloodlust'); check(Prestige.has('bloodlust') and played.nodeBig == 1 and Prestige.points() == 1, 'then Bloodlust, with its sound')
click_node('frenzy_b1'); check(Prestige.has('frenzy_b1') and played.node == 2 and Prestige.points() == 0, 'then the bead before Point blank')
click_node('in_nw')
check(not Prestige.has('in_nw') and played.deny == 3 and screen.tree.toast.text == 'No points left', 'with no point left a node is refused, with a sound and a reason')
click_node('frenzy_b1'); check(not Prestige.has('frenzy_b1') and played.click and Prestige.points() == 1, 'a held node is handed back for its point')
check(state.prestige.tree.frenzy_b1 == nil, 'and the save without it')
click_node('archer'); check(Prestige.has('archer') and screen.tree.toast.text == 'Always kept', 'the Archer is kept')
click_node('in_sw'); check(Prestige.has('in_sw') and Prestige.points() == 0, 'the bead across towards Frost is bought')
for _, n in ipairs(Prestige.NODES) do point_at_node(n.id); frame(2) end
input.lctrl.down = true; input.g.pressed = true; frame(); input.lctrl.down = false
check(Prestige.points() == 1, 'ctrl+g gives a point')
click_node('frost'); check(Prestige.has('frost') and Prestige.points() == 0, 'and it buys Frost, the first notable of another branch')

-- the options menu
input.escape.pressed = true; frame(); check(screen.paused, 'escape opens options')
frame(3); check(screen.tree.hovered == nil, 'and nothing can be pointed at under it')
input.escape.pressed = true; frame(); check(not screen.paused, 'and closes them')

-- Start level
click_start()
check(transition and screen.transitioning and played.level == 1, 'Start level starts the transition')
transition.transition_action()
check(went and went.name == 'world_manager' and went.data.level == 1 and went.data.prestige_run.started and went.data.prestige_run.wave == 1, 'into level 1, started, at its first wave')
check(#went.data.units == 1 and went.data.units[1].character == 'archer' and went.data.units[1].troop_count == 3 and #went.data.units[1].items == 2 and went.data.units[1].items[1].sets[1] == 'bloodlust' and went.data.units[1].items[2].sets[1] == 'cold', 'with the party the tree gives')
check(went.data.prestige_run == Prestige.run and Prestige.points() == 0 and Prestige.has('frost') and Prestige.has('in_sw'), 'and the tree as bought')
check(saved_run.prestige_run.started and saved_run.level == 1, 'the started run is saved')
screen:on_exit()
check(pointer_shown == false, 'the system pointer is hidden again on the way out')

-- n more points free to spend: the save's XP set to buy them
local function give(n)
  local xp = 0
  for i = 1, Prestige.points_spent() + n do xp = xp + Prestige.bar_cost(i) end
  state.prestige.xp = xp
end
-- back from a cleared level: the next one open; the tree as it was
check(state.prestige.last_level == 1, 'the level started is remembered')
Prestige.wave_cleared({level = 1}); Prestige.end_run()
state.prestige.cleared[1] = true
Prestige.last_result = {level = 1, wave = 3, waves = 3, cleared = true, tally = {cores = 84, kill = 0, clear = 10, first = 20, points = 1}}
saved_run = {}
open_screen()
check(Prestige.last_result == nil and texts['Level 1 cleared. Level 2 is open. +114 xp (84 cores, 10 clear, 20 first clear), +1 point.'], 'the list says the level was cleared, what it opened and what it earned')
check(texts['XP x1. First-clear bonus taken.'], 'a cleared level says its first-clear bonus is taken')
check(screen.selected == 1, 'the last level played is selected again')
do
  local lines, lit, elbows = 0, 0, {}
  local real_line, real_polyline = graphics.line, graphics.polyline
  graphics.line = function(x1, y1, x2, y2, c, lw)
    lines = lines + 1; if lw >= 2.5*screen.L.u - 1e-9 then lit = lit + 1 end
    check(y1 == y2, 'a link along a row is level')
    return real_line(x1, y1, x2, y2, c, lw)
  end
  graphics.polyline = function(c, lw, pts) lines = lines + 1; elbows[#elbows + 1] = pts; return real_polyline(c, lw, pts) end
  screen:draw_links(screen.L, 1)
  graphics.line, graphics.polyline = real_line, real_polyline
  check(lines == 19 and lit == 1, 'nineteen links along the chain, the one to the open level lit (' .. lines .. ', ' .. lit .. ')')
  -- the three from the end of a row to the start of the next: down from
  -- tile 5 (10, 15), across under the row, down into tile 6 (11, 16)
  check(#elbows == 3, 'three links between rows')
  local T = screen.L.tiles
  for i, pts in ipairs(elbows) do
    local from, to = T[i * 5], T[i * 5 + 1]
    check(pts[1] == from.x + from.w/2 and pts[2] == from.y + from.h and pts[#pts - 1] == to.x + to.w/2 and pts[#pts] == to.y, 'link ' .. i .. ' runs from the end of row ' .. i .. ' to the start of the next')
    check(pts[4] > from.y + from.h and pts[4] < to.y and pts[4] == pts[6], 'through the gap between the rows')
  end
end
click(2)
check(screen.selected == 2 and Prestige.run.level == 2 and Prestige.points() == 0 and Prestige.has('frost') and texts['Level 2'], 'place 2 is selected, with the same tree')
frame(60)
check(texts['Swarmer, Tank, Pulsar'] and texts['New here: Pulsar.'], 'its roster line, and what it brings: the pulsar')
check(texts['XP x1.06. First clear: +21 xp.'], 'level 2 pays a little more')
give(3)
click_node('spread_b0'); check(Prestige.points() == 2, 'a node is bought there')
click(3)
check(screen.selected == 2 and screen.toast.text == 'Clear level 2 first', 'place 3 waits for place 2')
click(6)
check(screen.selected == 2 and screen.toast.text == 'Clear level 5 first', 'place 6 waits for place 5')
-- further on: a combination level and a boss
for level = 2, 8 do state.prestige.cleared[level] = true end
click(9)
check(screen.selected == 9 and Prestige.run.level == 9 and Prestige.points() == 2 and Prestige.has('spread_b0') and Prestige.has('frost'), 'selecting place 9 keeps the tree and the points')
frame(2)
check(texts['Level 9'] and texts['Clearing it opens level 10.'] and texts['Combines enemies from the levels before it.'], 'a combination level says so')
check(texts['Swarmer, Small archer, Laser, Mortar'], 'with its roster line')
click(10)
check(screen.selected == 9 and screen.toast.text == 'Clear level 9 first', 'Stompy waits for place 9')
-- a miniboss level: its details say the kill that ends its last wave, and
-- its tile has a red diamond
do
  click(5)
  frame(1)
  local diamonds = 0
  local real_polygon = graphics.polygon
  graphics.polygon = function(v, c, lw)
    if #v == 8 and c.r > 0.9 and c.g < 0.6 then diamonds = diamonds + 1 end
    return real_polygon(v, c, lw)
  end
  frame(1)
  graphics.polygon = real_polygon
  check(screen.selected == 5 and texts['3 waves: collect 20 and 28 cores, then kill the Great Mortar.'], 'level 5 says its miniboss wave')
  check(diamonds == 2, 'the miniboss levels\' tiles have their mark (' .. diamonds .. ')')
  check(Level_Waves_Line(15) == '3 waves: collect 20 and 28 cores, then kill the Great Sprayer.' and Level_Waves_Line(4) == '3 waves: collect 20, 28 and 36 cores.', 'and level 15 its own; the others their quotas')
end
for level = 2, 8 do state.prestige.cleared[level] = nil end
click(1)
check(screen.selected == 1 and Prestige.run.level == 1 and Prestige.points() == 2 and Prestige.has('spread_b0'), 'selecting another level keeps the tree')
check(saved_run.level == 1 and saved_run.prestige_run.points == nil, 'and saves the selection')
click(1)
check(Prestige.points() == 2, 'selecting it again changes nothing')
input.enter.pressed = true; frame()
transition.transition_action()
check(went and went.data.level == 1 and went.data.prestige_run.started, 'enter starts the selected level')
screen:on_exit()

-- continue: a level not started comes back selected, with its tree
do
  local r = Prestige.new_run(2)
  Prestige.buy('focus_b0')
  local saved = copy(r)
  Prestige.end_run()
  Prestige.resume(saved)
  open_screen()
  check(screen.selected == 2 and Prestige.has('focus_b0') and Prestige.points() == 1, 'a continued run is back on its level, with the tree')
  screen:on_exit()
end
-- continue: a run saved when each run had its own tree and points comes
-- back on the level list, on the save's tree
do
  Prestige.end_run()
  local held = Prestige.held_count()
  Prestige.resume({level = 2, wave = 1, points = 0, started = true, layout = PRESTIGE_SAVE_LAYOUT, tree = {archer = true, power = true, archer_b1 = true}})
  check(Prestige.run and not Prestige.run.started and Prestige.run.tree == nil and Prestige.held_count() == held, 'an old run loses its own tree and is not started')
  open_screen()
  frame(2)
  check(screen.selected == 2 and Prestige.points() == 1 and Prestige.has('focus_b0'), 'and opens on the level list, the save\'s tree and points')
  screen:on_exit()
end

-- restart run: the level again, with a fresh tree
went = nil
Prestige_Start_Run()
check(went and went.name == 'level_list', 'restart run goes to the level list')
open_screen()
check(screen.selected == 2 and Prestige.has('focus_b0') and Prestige.points() == 1, 'with the same level selected and the same tree')
screen:on_exit()

-- back from a lost run
Prestige.last_result = {level = 2, wave = 3, waves = 5, cleared = false, tally = {cores = 31.8, kill = 0, clear = 0, first = 0, points = 0}}
open_screen()
check(texts['Level 2: the party fell on wave 3 of 5. +32 xp.'], 'the list says where the run ended and what it earned')
frame(60 * 4)
check(screen.toast == nil or (screen.time - screen.toast.at) < 3.6, 'toasts fade')
screen:on_exit()

-- a 1440x810 window: the tree is smaller but its nodes stay a fair size
sx, sy = 3, 3
open_screen()
s = check_layout('1440x810', 0.9)
print('tree scale at 1440x810: ' .. s)
click(1)
check(screen.selected == 1, 'a tile is clicked there too')
frame(60)
for _, n in ipairs(Prestige.NODES) do point_at_node(n.id); frame(1); check(screen.tree.hovered == n, n.id .. ' can be pointed at there too') end
screen:on_exit()
sx, sy = 4, 4

-- getting here
went = nil
Go_To_Level_List()
check(went and went.name == 'level_list', 'Go_To_Level_List opens it')
Prestige.end_run()
local listed = false
local real_go = Go_To_Level_List
Go_To_Level_List = function() listed = true end
Prestige_Begin_Level()
check(listed, 'with no run to begin, the level list')
Go_To_Level_List = real_go
check(PrestigeScreen == nil and Go_To_Prestige_Screen == nil, 'there is no separate tree screen')

local n = 0
for _ in pairs(fonts_made) do n = n + 1 end
check(n >= 6, 'the page set its own fonts (' .. n .. ')')

print('level_list_smoke: ok, ' .. draws .. ' draw calls checked')
