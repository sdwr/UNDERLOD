-- The level list: the screen the game starts on, and where every run ends.
-- On the left a grid of tiles, four rows of five (PRESTIGE_LEVEL_ROWS),
-- each level shown by its number, 1 to 20: under the number its boss, what
-- it brings that is new (an introduction level, with a violet mark), or its
-- waves (a level that combines), and whether it is locked, open or cleared
-- by how it looks; lines between the tiles follow the chain that opens them,
-- along each row and from the end of a row to the start of the next. Under
-- the grid the selected level's details, its points and the Start level
-- button; on the right its tree (TreeView, tree_view.lua).
--
-- The tree is the save's: the same whichever level is selected, bought
-- with the points the XP has earned (the bar in the details: points free,
-- and the XP to the next). Nodes are bought and handed back freely in the
-- panel (each change is saved), and Start level (or Enter) plays the
-- selected level with what is held. Drawn at the window's own resolution, with the tree view's fonts
-- and colours (PrestigeUI).

LevelListScreen = Object:extend()
LevelListScreen.__class_name = 'LevelListScreen'
LevelListScreen:implement(State)
LevelListScreen:implement(GameObject)

local UI = PrestigeUI
local INK, ink, font, write = UI.INK, UI.ink, UI.font, UI.write

-- the level to select when the screen next opens (Go_To_Level_List)
local select_next

-- the grid's share of the page's width (the tree has the rest)
local GRID_SHARE = 0.48

function LevelListScreen:init(name)
  self:init_state(name)
  self:init_game_object()
end

function LevelListScreen:on_enter(from)
  camera.x, camera.y = gw/2, gh/2
  set_cursor_simple()

  -- the engine's own layers: only the options menu uses them here
  self.main = Group()
  self.effects = Group()
  self.ui = Group()
  self.ui_top = Group()
  self.overlay_ui = Group()
  self.tutorial = Group()
  self.options_ui = Group()

  self.time = 0
  self.opened = false
  self.transitioning = false
  self.paused = false
  self.hovered = nil
  self.over_start = false
  self.toast = nil
  -- how the last run ended, said once
  self.result = Prestige.last_result
  Prestige.last_result = nil
  -- the points the run just earned, shown rising off the count once
  local tally = type(self.result) == 'table' and self.result.tally
  self.points_gained = type(tally) == 'table' and type(tally.points) == 'number' and tally.points or 0
  -- a change to the tree is saved at once (with the save's state), and the
  -- selection with it
  self.tree = TreeView{on_change = function() Prestige.save(); self:save_run() end}

  -- What is selected: the level asked for; or a run on its tree not yet
  -- started (continued from the main menu), with that tree; or the level
  -- Prestige.default_level picks.
  local want = select_next
  select_next = nil
  local r = Prestige.run
  if want and Prestige.level_state(want) ~= 'locked' then
    self:select(want, true)
  elseif r and r.level and not r.started and Prestige.level_state(r.level) ~= 'locked' then
    self.selected = r.level
    self.tree:reveal()
  else
    self:select(Prestige.default_level(), false)
  end

  PrestigeAudio.warm()
  if main_song_instance then
    trigger:tween(1, main_song_instance, {volume = 0.2, pitch = 1}, math.linear)
  end
end

function LevelListScreen:on_exit()
  self:show_pointer(false)
  for _, name in ipairs({'main', 'effects', 'ui', 'ui_top', 'overlay_ui', 'tutorial', 'options_ui'}) do
    if self[name] then self[name]:destroy() end
    self[name] = nil
  end
  if self.t then self.t:destroy() end
  self.t = nil
end

-- The system's pointer is shown while the page is up, with a hand over what
-- can be clicked.
function LevelListScreen:show_pointer(on, hand)
  if self.pointer_on ~= on then
    self.pointer_on = on
    input:set_mouse_visible(on or not global_custom_cursor)
  end
  local want = on and hand or false
  if self.pointer_hand ~= want then
    self.pointer_hand = want
    pcall(function()
      if want then love.mouse.setCursor(love.mouse.getSystemCursor('hand')) else love.mouse.setCursor() end
    end)
  end
end

function LevelListScreen:say(text)
  self.toast = {text = text, at = self.time}
end

-- The selected level's run, on its tree, is saved so "continue" comes back
-- to it. Only when the player changes something: a selection or a node.
function LevelListScreen:save_run()
  local r = Prestige.run
  if not r or not r.level then return end
  local data = Create_Blank_Save_Data()
  data.level = r.level
  data.prestige_run = r
  data.units = Prestige.build_units()
  data.gold = 0
  system.save_run(data)
end

-- Selects a level (a run on it, not started). The tree stays as it is.
-- save: whether the player chose it (a selection made for them is not
-- saved).
function LevelListScreen:select(level, save)
  if Prestige.level_state(level) == 'locked' then
    PrestigeAudio.play('deny')
    local need = Prestige.level_requires(level)
    self:say(need and ('Clear level ' .. Prestige.level_number(need) .. ' first') or 'Locked')
    return
  end
  local r = Prestige.run
  if level == self.selected and r and r.level == level and not r.started then return end
  self.selected = level
  Prestige.end_run()
  Prestige.new_run(level)
  if save then
    PrestigeAudio.play('click')
    self:save_run()
  end
end

-- ---------------------------------------------------------------- layout
-- Where everything is, in window pixels. `u` is one CSS pixel of the web
-- page the tree was ported from. The details box under the grid gets the
-- height its lines need; the grid's tiles are as wide as its share of the
-- page allows and as tall as the rest of the height allows (at most 0.92 of
-- their width); the tree is scaled to fit the rest of the panel
-- (TreeView:set_rect, up to TREE_VIEW_MAX_SCALE) and centred.
function LevelListScreen:layout()
  local W, H = gw*sx, gh*sy
  local u = math.max(0.75, math.floor(H/1080*4 + 0.5)/4)
  local L = {W = W, H = H, u = u}
  L.bw, L.bh = math.min(1840*u, 0.98*W), 0.96*H
  L.bx, L.by = (W - L.bw)/2, (H - L.bh)/2
  L.head_y, L.head_h = L.by + 10*u, 38*u
  local top = L.head_y + L.head_h + 8*u
  local bottom = L.by + L.bh - 12*u
  local inner = L.bw - 28*u
  -- the grid: four rows of five tiles (PRESTIGE_LEVEL_ROWS), the gaps wide
  -- enough to show the links between them
  local cols, rows = #PRESTIGE_LEVEL_ROWS[1], #PRESTIGE_LEVEL_ROWS
  L.gap, L.row_gap = 14*u, 22*u
  L.grid_x, L.grid_y, L.grid_w = L.bx + 14*u, top, math.floor(inner*GRID_SHARE)
  -- the details box's lines, from its top: the title, the roster, the
  -- points, Start level, the toast and three lines of notes
  local tf = font('text', 13*u)
  local d_title = 14*u
  local d_roster = d_title + font('head', 22*u).h + 6*u
  local d_points = d_roster + tf.h + 16*u
  local f = font('bold', 16*u)
  local d_start = d_points + font('bold', 20*u).h + 14*u
  local start_h = f.h + 20*u
  local d_toast = d_start + start_h + 14*u
  local d_info = d_toast + tf.h + 14*u + 16*u
  L.details_h = d_info + 4*(tf.h + 6*u) + 10*u
  local grid_h = bottom - top - 16*u - L.details_h
  L.tile_w = (L.grid_w - (cols - 1)*L.gap) / cols
  L.tile_h = math.min(L.tile_w * 0.92, (grid_h - (rows - 1)*L.row_gap) / rows)
  L.tiles = {}
  local place = 0
  for r, row in ipairs(PRESTIGE_LEVEL_ROWS) do
    for c, level in ipairs(row) do
      place = place + 1
      L.tiles[place] = {level = level, place = place, row = r, col = c, w = L.tile_w, h = L.tile_h,
        x = L.grid_x + (c - 1)*(L.tile_w + L.gap), y = top + (r - 1)*(L.tile_h + L.row_gap)}
    end
  end
  L.grid_bottom = top + rows*L.tile_h + (rows - 1)*L.row_gap
  -- the selected level's details, under the grid
  L.px, L.pw = L.grid_x, L.grid_w
  L.py = L.grid_bottom + 16*u
  L.ph = bottom - L.py
  L.title_y = L.py + d_title
  L.roster_y = L.py + d_roster
  L.points_y = L.py + d_points
  -- Start level, under the points
  L.start_label = 'Start level'
  L.start_w, L.start_h = f:get_text_width(L.start_label) + 48*u, start_h
  L.start_x = L.px + 14*u
  L.start_y = L.py + d_start
  L.toast_y = L.py + d_toast
  -- what the level brings, what it asks and what it opens, under the toast
  L.info_y = L.py + d_info
  -- the tree, beside it all, scaled to fit (up to TREE_VIEW_MAX_SCALE) and
  -- centred
  L.tree_x = L.grid_x + L.grid_w + 14*u
  L.tree_y = top
  L.tree_w = L.bx + L.bw - 14*u - L.tree_x
  L.tree_h = bottom - top
  self.tree:set_rect(L.tree_x, L.tree_y, L.tree_w, L.tree_h, u)
  self.L = L
  return L
end

-- ---------------------------------------------------------------- input
-- Plays the selected level with the tree as bought.
function LevelListScreen:start()
  if self.transitioning or self.paused then return end
  local level = self.selected
  local r = Prestige.run
  if not level or not r or r.level ~= level or Prestige.level_state(level) == 'locked' then return end
  self.transitioning = true
  PrestigeAudio.play('level')
  ui_switch1:play{pitch = random:float(0.95, 1.05), volume = 0.5}
  ui_transition1:play{pitch = random:float(0.95, 1.05), volume = 0.5}
  TransitionEffect{group = main.transitions, x = gw/2, y = gh/2, color = state.dark_transitions and bg[-2] or fg[0], transition_action = function()
    Prestige_Begin_Level()
  end}
end

function LevelListScreen:update_list(dt)
  local L = self:layout()
  local mx, my = love.mouse.getPosition()
  self.mx, self.my = mx, my
  self.hovered = nil
  for _, tile in ipairs(L.tiles) do
    if mx >= tile.x and mx <= tile.x + tile.w and my >= tile.y and my <= tile.y + tile.h then self.hovered = tile.level end
  end
  self.over_start = mx >= L.start_x and mx <= L.start_x + L.start_w and my >= L.start_y and my <= L.start_y + L.start_h
  local tree_click = self.tree:update(dt, mx, my, not self.transitioning)
  local hand = self.over_start or tree_click
    or (self.hovered ~= nil and self.hovered ~= self.selected and Prestige.level_state(self.hovered) ~= 'locked')
  self:show_pointer(true, hand)

  if self.transitioning then return end
  if input.m1.pressed then
    if self.over_start then self:start()
    elseif self.hovered then self:select(self.hovered, true)
    else self.tree:click() end
  end
  if input.enter.pressed then self:start() end

  -- a point for testing: the XP the bar being filled still needs
  if (input['lctrl'].down or input['rctrl'].down) and input['g'].pressed then
    local _, into, cost = Prestige.bars(Prestige.xp())
    Prestige.add_xp(cost - into)
    Prestige.save()
  end
end

function LevelListScreen:update(dt)
  if main_song_instance and main_song_instance:isStopped() then
    main_song_instance = title_music:play{volume = 1}
  end

  self:update_game_object(dt*slow_amount)

  -- The page is not drawn while a wipe is crossing the screen, so its clock
  -- waits for the wipe to finish.
  if not IN_TRANSITION then
    self.opened = true
    self.time = self.time + dt
  end

  if not IN_TRANSITION and not self.paused then
    self:update_list(dt)
  else
    self.hovered = nil
    self.over_start = false
    self.tree:update(0, nil, nil, false)
    self:show_pointer(false)
  end
  self.options_ui:update(dt*slow_amount)

  if input.escape.pressed and not self.transitioning then
    if not self.paused then
      open_options(self)
    else
      close_options(self, self.in_tutorial)
    end
  end
end

-- ---------------------------------------------------------------- drawing (window pixels)
-- '+N points' over the count, after a run that earned some: a burst of
-- light and the words rising and fading, once, as the page opens
local GAIN_START, GAIN_TIME = 0.35, 1.8
function LevelListScreen:draw_points_gained(cx, cy, nf, u)
  local n = self.points_gained or 0
  if n <= 0 or not (UI.menu_fx and UI.menu_fx()) then return end
  local p = ((self.time or 0) - GAIN_START) / GAIN_TIME
  if p < 0 or p >= 1 then return end
  local burst = math.min(1, p*4)
  graphics.gradient_circle(cx, cy, nf.h*(0.9 + 1.4*burst), ink(INK.hot, 0.45*(1 - burst)), ink(INK.hot, 0))
  local a = p < 0.1 and p/0.1 or (p > 0.7 and (1 - p)/0.3 or 1)
  local f = font('bold', 15*u)
  local text = '+' .. n .. (n == 1 and ' point' or ' points')
  write(text, f, cx, cy - nf.h*0.9 - 22*u*(1 - (1 - p)*(1 - p)) - f.h, ink(INK.hot, a), 'center')
end

-- the line under the title: how the last run ended, or what to do
function LevelListScreen:note()
  local r = self.result
  local number = r and Prestige.level_number(r.level)
  if r and r.cleared then
    local opened = {}
    for _, level in ipairs(Prestige.levels_opened_by(r.level)) do table.insert(opened, tostring(Prestige.level_number(level))) end
    local rest
    if #opened == 0 then rest = '.'
    elseif #opened == 1 then rest = '. Level ' .. opened[1] .. ' is open.'
    else rest = '. Levels ' .. table.concat(opened, ', ', 1, #opened - 1) .. ' and ' .. opened[#opened] .. ' are open.' end
    local tally = Level_Tally_Line(r.tally)
    return 'Level ' .. number .. ' cleared' .. rest .. (tally and (' ' .. tally .. '.') or ''), INK.good
  elseif r then
    local fell = r.waves == 1 and ('Level ' .. number .. ': the party fell.') or ('Level ' .. number .. ': the party fell on wave ' .. r.wave .. ' of ' .. r.waves .. '.')
    local tally = Level_Tally_Line(r.tally)
    return fell .. (tally and (' ' .. tally .. '.') or ''), INK.bad
  end
  return 'Pick a level, spend your points on the tree, and start.', INK.dim
end

-- what the last run earned, in one line: '+118 xp (84 cores, 11 clear,
-- 22 first clear), +1 point'; nil if it earned nothing
function Level_Tally_Line(tally)
  if type(tally) ~= 'table' then return nil end
  local function n(x) return math.floor((x or 0) + 0.5) end
  local total = (tally.cores or 0) + (tally.kill or 0) + (tally.clear or 0) + (tally.first or 0)
  if total <= 0 then return nil end
  local parts = {}
  if n(tally.cores) > 0 then table.insert(parts, n(tally.cores) .. ' cores') end
  if n(tally.kill) > 0 then table.insert(parts, n(tally.kill) .. ' kill') end
  if n(tally.clear) > 0 then table.insert(parts, n(tally.clear) .. ' clear') end
  if n(tally.first) > 0 then table.insert(parts, n(tally.first) .. ' first clear') end
  local line = '+' .. n(total) .. ' xp'
  if #parts > 1 then line = line .. ' (' .. table.concat(parts, ', ') .. ')' end
  local points = tally.points or 0
  if points > 0 then line = line .. ', +' .. points .. (points == 1 and ' point' or ' points') end
  return line
end

-- what a level is: its boss, or its waves
local function level_what(level)
  local boss = Prestige.level_boss(level)
  return boss and ('Boss: ' .. boss) or (Prestige.level_waves(level) .. ' waves'), boss ~= nil
end

-- a padlock, centred on (x, y), r its half-width
local function lock_mark(x, y, r, color, u)
  graphics.circle(x, y - r*0.55, r*0.62, color, math.max(1, 1.6*u))
  graphics.rectangle(x, y + r*0.35, r*2, r*1.5, r*0.25, r*0.25, color)
end

-- a tick, centred on (x, y), r its half-width
local function check_mark(x, y, r, color, u)
  graphics.polyline(color, math.max(1.5, 2.6*u), {x - r, y, x - r*0.3, y + r*0.7, x + r, y - r*0.7})
end

-- One level's tile: its number large, and under it its boss, 'New: ' and
-- what it brings (an introduction level, which also has a violet mark at
-- its top), or its waves (a level that combines). Locked is dim with a
-- padlock, open has a bright edge, cleared is filled green with a tick; a
-- boss level's edge is ember. The selected tile is lit and has a thick white
-- edge.
function LevelListScreen:draw_tile(L, tile, up)
  local u = L.u
  local level = tile.level
  local status = Prestige.level_state(level)
  local locked, cleared = status == 'locked', status == 'cleared'
  local chosen = self.selected == level
  local over = self.hovered == level and not locked
  local boss = Prestige.level_boss(level)
  local x, y, w, h = tile.x, tile.y, tile.w, tile.h
  local cx, cy = x + w/2, y + h/2
  local a = up * (locked and 0.5 or 1)

  local fill = cleared and UI.mix(INK.good, 0.16, INK.panel) or ((chosen or over) and INK.panel3 or INK.panel)
  if chosen then graphics.rectangle(cx, cy, w + 10*u, h + 10*u, 9*u, 9*u, ink(INK.hot, 0.18*up)) end
  graphics.rectangle(cx, cy, w, h, 6*u, 6*u, ink(fill, a))
  local edge, edge_w
  if chosen then edge, edge_w = INK.white, 3*u
  elseif locked then edge, edge_w = INK.line, u
  else edge, edge_w = (boss and INK.ember) or (cleared and INK.good) or INK.hot, (over and 2.5 or 1.5)*u end
  if boss and not chosen and not locked then edge = INK.ember end
  graphics.rectangle(cx, cy, w, h, 6*u, 6*u, ink(edge, locked and 0.8*up or up), math.max(1, edge_w))

  -- the number
  local nf = font('head', math.min(h*0.42, w*0.42))
  local number_color = locked and INK.dimmer or (cleared and INK.good or INK.hot)
  write(tostring(tile.place), nf, cx, cy - nf.h*0.62, ink(number_color, a), 'center')

  -- its boss, what it brings, or its waves; shrunk to fit the tile
  local new = Prestige.level_new(level)
  local what, what_color = Prestige.level_waves(level) .. ' waves', INK.dim
  if boss then what, what_color = boss, INK.ember
  elseif #new > 0 then
    -- one or two names fit a tile; more (level 1's swarmer, small archer
    -- and tank) are counted, and named in the details
    local names = #new > 2 and (#new .. ' enemies') or table.concat(new, ' & ')
    what, what_color = 'New: ' .. names, INK.price
    graphics.rectangle(cx, y + 7*u, w*0.36, math.max(2, 3*u), 1.5*u, 1.5*u, ink(INK.point, a))
  end
  local size = math.max(10, math.min(14*u, h*0.11))
  local sf = font('bold', size)
  while size > 8 and sf:get_text_width(what) > w - 12*u do
    size = size - 1
    sf = font('bold', size)
  end
  write(what, sf, cx, cy + nf.h*0.45, ink(what_color, a), 'center')

  -- a miniboss level: a red diamond in the bottom left corner
  if Prestige.level_miniboss(level) then
    local d = math.max(4, math.min(7*u, h*0.06))
    local dx, dy = x + d + 9*u, y + h - d - 9*u
    graphics.polygon({dx, dy - d, dx + d, dy, dx, dy + d, dx - d, dy}, ink(INK.bad, a))
  end

  -- the state's mark, in the top right corner
  local r = math.max(5, math.min(9*u, h*0.07))
  local mx, my = x + w - r - 9*u, y + r + 9*u
  if locked then lock_mark(mx, my, r, ink(INK.dimmer, up), u)
  elseif cleared then check_mark(mx, my, r, ink(INK.good, up), u) end
end

-- What a level's waves ask, in one line: the cores of each wave, and on a
-- miniboss level the kill that ends its miniboss wave.
function Level_Waves_Line(level)
  local waves = Prestige.level_waves(level)
  local quotas, kill = {}, nil
  for w = 1, waves do
    local m = Prestige.miniboss(level, w)
    if m then kill = m.name else quotas[#quotas + 1] = tostring(Prestige.wave_quota(level, w)) end
  end
  local list = #quotas > 1 and (table.concat(quotas, ', ', 1, #quotas - 1) .. ' and ' .. quotas[#quotas]) or quotas[1]
  if kill and list then
    return waves .. ' waves: collect ' .. list .. ' cores, then kill the ' .. kill .. '.'
  elseif kill then
    return waves .. ' waves: kill the ' .. kill .. '.'
  end
  return waves .. ' waves: collect ' .. list .. ' cores.'
end

-- the selected level's details: its number, what it is and sends, its
-- points, Start level
function LevelListScreen:draw_panel(L, up)
  local u = L.u
  graphics.rectangle(L.px + L.pw/2, L.py + L.ph/2, L.pw, L.ph, 6*u, 6*u, ink(INK.panel, up))
  graphics.rectangle(L.px + L.pw/2, L.py + L.ph/2, L.pw, L.ph, 6*u, 6*u, ink(INK.line, up), math.max(1, u))
  local level = self.selected
  if not level then return end

  local x = L.px + 14*u
  local right = L.px + L.pw - 14*u
  local hf = font('head', 22*u)
  local title = 'Level ' .. Prestige.level_number(level)
  write(title, hf, x, L.title_y, ink(INK.hot, up))
  local bf = font('bold', 15*u)
  local what, boss = level_what(level)
  write(what, bf, x + hf:get_text_width(title) + 12*u, L.title_y + (hf.h - bf.h)/2, ink(boss and INK.ember or INK.text, up))

  -- what it sends, as many names as there is room for
  local tf = font('text', 13*u)
  local line = ''
  for _, name in ipairs(Prestige.level_roster(level)) do
    local try = (#line > 0) and (line .. ', ' .. name) or name
    if x + tf:get_text_width(try) > right then break end
    line = try
  end
  if #line > 0 then write(line, tf, x, L.roster_y, ink(INK.dim, up)) end

  -- the points free to spend, and the XP bar towards the next
  local nf = font('bold', 20*u)
  local mid = L.points_y + nf.h/2
  local points = Prestige.points()
  local count = tostring(points)
  local rest = points == 1 and ' point' or ' points'
  UI.point_mark(x + 6*u, mid, 7*u, up)
  local px = x + 18*u
  graphics.gradient_circle(px + nf:get_text_width(count)/2, mid, nf.h*0.9, ink(INK.hot, 0.16*up), ink(INK.hot, 0))
  write(count, nf, px, L.points_y, ink(INK.hot, up))
  write(rest, tf, px + nf:get_text_width(count), mid - tf.h/2 + 1*u, ink(INK.dim, up))
  self:draw_points_gained(px + nf:get_text_width(count)/2, mid, nf, u)
  local _, into, cost = Prestige.bars(Prestige.xp())
  local label = math.floor(into) .. ' / ' .. math.floor(cost + 0.5) .. ' xp'
  local barx = px + nf:get_text_width(count) + tf:get_text_width(rest) + 16*u
  local barw = math.max(40*u, math.min(220*u, right - barx - tf:get_text_width(label) - 12*u))
  local barh = 8*u
  graphics.rectangle(barx + barw/2, mid, barw, barh, 3*u, 3*u, ink(INK.panel3, up))
  local share = math.max(0, math.min(1, into / cost))
  if share > 0 then graphics.rectangle(barx + barw*share/2, mid, barw*share, barh, 3*u, 3*u, ink(INK.point, up)) end
  graphics.rectangle(barx + barw/2, mid, barw, barh, 3*u, 3*u, ink(INK.line2, up), math.max(1, u))
  write(label, tf, barx + barw + 10*u, mid - tf.h/2 + 1*u, ink(INK.dim, up))

  -- Start level
  local bx, by, bw, bh = L.start_x, L.start_y, L.start_w, L.start_h
  local lift = self.over_start and 1.18 or 1
  UI.gradient(bx, by, bw, bh, ink(INK.button_top, up, lift), ink(INK.button_bottom, up, lift))
  graphics.rectangle(bx + bw/2, by + bh/2, bw, bh, 3*u, 3*u, ink(self.over_start and INK.white or INK.button_line, up), math.max(1, u))
  local sf = font('bold', 16*u)
  write(L.start_label, sf, bx + bw/2, by + (bh - sf.h)/2, ink(INK.button_text, up), 'center')
  write('or press Enter', tf, bx + bw + 14*u, by + (bh - tf.h)/2, ink(INK.dimmer, up))

  -- what it pays, what it brings, what it asks, and what clearing it opens
  local lines = {}
  local mult = string.format('%.2f', Prestige.xp_mult(level)):gsub('0$', ''):gsub('%.0$', '')
  table.insert(lines, 'XP x' .. mult .. '. ' .. (Prestige.cleared(level) and 'First-clear bonus taken.'
    or ('First clear: +' .. math.floor(Prestige.first_clear_xp(level) + 0.5) .. ' xp.')))
  local new = Prestige.level_new(level)
  if #new > 0 then
    local list = #new > 1 and (table.concat(new, ', ', 1, #new - 1) .. ' and ' .. new[#new]) or new[1]
    table.insert(lines, 'New here: ' .. list .. '.')
  elseif not boss then
    table.insert(lines, 'Combines enemies from the levels before it.')
  end
  if boss then
    table.insert(lines, 'One wave: the boss fight.')
  else
    table.insert(lines, Level_Waves_Line(level))
  end
  local opened = {}
  for _, other in ipairs(Prestige.levels_opened_by(level)) do table.insert(opened, tostring(Prestige.level_number(other))) end
  if #opened == 1 then table.insert(lines, 'Clearing it opens level ' .. opened[1] .. '.')
  elseif #opened > 1 then table.insert(lines, 'Clearing it opens levels ' .. table.concat(opened, ', ', 1, #opened - 1) .. ' and ' .. opened[#opened] .. '.')
  else table.insert(lines, 'The last level.') end
  local y = L.info_y
  for _, text in ipairs(lines) do
    if y + tf.h <= L.py + L.ph - 10*u then write(text, tf, x, y, ink(INK.text, 0.8*up)) end
    y = y + tf.h + 6*u
  end
end

function LevelListScreen:draw_toast(L)
  local a = UI.toast_alpha(self.toast, self.time)
  if not a then self.toast = nil; return end
  UI.toast_box(self.toast.text, L.px + 14*L.u, L.toast_y, a, L.u)
end

-- The links between tiles: from each level to the one it opens, lit once
-- that one is open. Along a row a straight line between the tiles; from the
-- end of a row to the start of the next, down into the gap under the row,
-- across it and down into the next tile.
function LevelListScreen:draw_links(L, up)
  local u = L.u
  local by_level = {}
  for _, tile in ipairs(L.tiles) do by_level[tile.level] = tile end
  for _, tile in ipairs(L.tiles) do
    local from = by_level[Prestige.level_requires(tile.level) or false]
    if from then
      local open = Prestige.level_state(tile.level) ~= 'locked'
      local color = open and ink(INK.hot, 0.7*up) or ink(INK.line, up)
      local width = math.max(1, (open and 2.5 or 1.5)*u)
      if from.row == tile.row then
        local y = tile.y + tile.h/2
        graphics.line(from.x + from.w, y, tile.x, y, color, width)
      else
        local x1, x2 = from.x + from.w/2, tile.x + tile.w/2
        local mid = (from.y + from.h + tile.y)/2
        graphics.polyline(color, width, {x1, from.y + from.h, x1, mid, x2, mid, x2, tile.y})
      end
    end
  end
end

function LevelListScreen:draw_page()
  local L = self.L or self:layout()
  local u = L.u
  local up = math.max(0, math.min(1, self.time / 0.4))

  love.graphics.setLineStyle('smooth')
  love.graphics.setLineJoin('bevel')

  graphics.rectangle(L.W/2, L.H/2, L.W, L.H, nil, nil, ink(INK.black, 1))
  -- the box, with its ember edge
  graphics.rectangle(L.bx + L.bw/2, L.by + L.bh/2, L.bw + 14*u, L.bh + 14*u, 12*u, 12*u, ink(INK.ember, 0.05*up))
  graphics.rectangle(L.bx + L.bw/2, L.by + L.bh/2, L.bw, L.bh, 8*u, 8*u, ink(INK.box, up))
  graphics.rectangle(L.bx + L.bw/2, L.by + L.bh/2, L.bw, L.bh, 8*u, 8*u, ink(INK.box_line, up), math.max(1, u))

  -- the title and the note
  local mid = L.head_y + L.head_h/2
  local x = L.bx + 14*u
  local hf = font('head', 22*u)
  write('Levels', hf, x, mid - hf.h/2, ink(INK.hot, up))
  x = x + hf:get_text_width('Levels') + 16*u
  local note, color = self:note()
  local tf = font('text', 12.5*u)
  write(note, tf, x, mid - tf.h/2 + 1*u, ink(color, up))
  local keys = 'Click a node to buy it, a held one to hand it back.'
  if x + tf:get_text_width(note) + 30*u + tf:get_text_width(keys) < L.bx + L.bw - 14*u then
    write(keys, tf, L.bx + L.bw - 14*u, mid - tf.h/2 + 1*u, ink(INK.dimmer, up), 'right')
  end

  self:draw_links(L, up)
  for _, tile in ipairs(L.tiles) do self:draw_tile(L, tile, up) end
  self:draw_panel(L, up)
  self.tree:draw()
  self:draw_toast(L)
  self.tree:draw_tooltip()

  love.graphics.setLineJoin('miter')
  love.graphics.setLineStyle('rough')
end

-- The game canvas under the page: black, so a wipe crosses black; and the
-- options menu, which is drawn there.
function LevelListScreen:draw()
  graphics.rectangle(gw/2, gh/2, 2*gw, 2*gh, nil, nil, Color(0, 0, 0, 1))
  if self.paused then
    graphics.rectangle(gw/2, gh/2, 2*gw, 2*gh, nil, nil, modal_transparent)
  elseif self.opened then
    table.insert(full_res_draws, function() self:draw_page() end)
  end
  self.options_ui:draw()
end

-- ---------------------------------------------------------------- getting here, and leaving
-- Opens the level list: from the main menu, and whenever a run ends. With a
-- level, that level is selected.
function Go_To_Level_List(level)
  if Kill_All_Cards then Kill_All_Cards() end
  slow_amount = 1
  music_slow_amount = 1
  select_next = level
  main:add(LevelListScreen'level_list')
  main:go_to('level_list')
end

local function go_to_run(run)
  if Kill_All_Cards then Kill_All_Cards() end
  slow_amount = 1
  music_slow_amount = 1
  camera.x, camera.y = gw/2, gh/2
  main:add(WorldManager'world_manager')
  main:go_to('world_manager', run)
  -- The state just left may have saved its own run as it exited.
  Save_Run(run)
end

-- "restart run": the run's level again, back on the level list (the tree
-- as it is). With no level, the run's own (or Prestige.default_level).
function Prestige_Start_Run(level)
  local current = Prestige.run
  if not level and current and current.level and not Prestige.is_debug(current.level) then level = current.level end
  if not level or Prestige.level_state(level) == 'locked' then level = Prestige.default_level() end
  Prestige.end_run()
  Prestige.last_result = nil
  Go_To_Level_List(level)
end

-- Plays the run in play (the selected level, with its tree) from its first
-- wave: the party built from the tree.
function Prestige_Begin_Level()
  local r = Prestige.run
  if not r or not r.level then
    Go_To_Level_List()
    return
  end
  Prestige.start_level()
  local run = Start_New_Run()
  run.level = r.level
  run.prestige_run = r
  run.units = Prestige.build_units()
  run.gold = 0
  Save_Run(run)
  go_to_run(run)
end
