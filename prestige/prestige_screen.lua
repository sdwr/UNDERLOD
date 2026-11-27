-- The prestige screen: what the game shows when a run ends. It holds the
-- tree (prestige.lua). Cores banked by the run buy nodes; a held node can be
-- handed back for its price; the one way out is to begin the next run.
--
-- This is smeltworks-idle's Prestige window, ported: its layout, colours,
-- node shapes, icons, tooltip and timings (js/ui.js treeSVG, css/game.css
-- #prestige and #tree). It is drawn at the window's own resolution, on the
-- full-res layer (shared.lua full_res_draws), not on the 480x270 game canvas,
-- so everything here is in window pixels. The tree itself is drawn in its own
-- units, as the SVG was, and scaled to fit.

PrestigeScreen = Object:extend()
PrestigeScreen.__class_name = 'PrestigeScreen'
PrestigeScreen:implement(State)
PrestigeScreen:implement(GameObject)

local RIPPLE = PRESTIGE_RIPPLE
local REVEAL = {spread = 2.5, pause = 1.05}
local HELD_FADE = 2.2      -- what is held comes up out of the dark this slowly
local NODE_FADE = 0.55     -- everything else, as the ripple reaches it
local GLOW_TIME = 1.3
local RING_REACH = 740     -- a ripple's ring is drawn out to here

-- ---------------------------------------------------------------- colours
local function hex(s)
  return {r = tonumber(s:sub(2, 3), 16)/255, g = tonumber(s:sub(4, 5), 16)/255, b = tonumber(s:sub(6, 7), 16)/255}
end
local INK = {
  box = hex'#0b0910', box_line = hex'#5a3a14', tree_line = hex'#221d2b',
  text = hex'#e9dfcd', dim = hex'#a39a88', dimmer = hex'#6b6458', hot = hex'#ffd27a', ember = hex'#ff8a2a', bad = hex'#ff8a7a',
  line = hex'#2b2634', line2 = hex'#3d3549', tip = hex'#0d0b12',
  ring = hex'#13101a', ring_big = hex'#17131f', ring_line = hex'#4b4459', locked_line = hex'#3a3446',
  link = hex'#2a2534', held_line = hex'#fff6dc', held_ink = hex'#17100a', grey = hex'#777777',
  price = hex'#b9a7e8', price_open = hex'#fff3d6', wave = hex'#ffd98a',
  start = hex'#ffe6a8', start_line = hex'#fff8e0', start_glow = hex'#ffc860',
  button_top = hex'#b4521a', button_bottom = hex'#7c3210', button_line = hex'#ff9a4a', button_text = hex'#fff3df',
  core = hex'#a86bff', core_light = hex'#f4e8ff', core_dark = hex'#4a2a9a',
  white = hex'#ffffff', black = hex'#000000',
  panel = hex'#14121a', panel3 = hex'#231f2c', good = hex'#7dff8a',
}

-- a Color from one of the above: alpha, and brightness (clamped: the engine
-- reads a channel above 1 as 0-255)
local function ink(c, a, k)
  k = k or 1
  return Color(math.min(1, c.r*k), math.min(1, c.g*k), math.min(1, c.b*k), math.max(0, math.min(1, a or 1)))
end

local function mix(c1, share, c2)
  return {r = c1.r*share + c2.r*(1 - share), g = c1.g*share + c2.g*(1 - share), b = c1.b*share + c2.b*(1 - share)}
end

-- Dark colours cannot be read on the black page: lift them.
local function readable(c)
  local sum = c.r + c.g + c.b
  if sum >= 1.2 then return {r = c.r, g = c.g, b = c.b} end
  local lift = (1.2 - sum) / 3
  return {r = c.r + lift, g = c.g + lift, b = c.b + lift}
end

-- ---------------------------------------------------------------- fonts
-- Headings and numbers are a pixel face, small text a plain sans, as on the
-- web page. Sizes are made as they are asked for.
local FONT_FILE = {head = 'PixelifySans-Medium', text = 'InstrumentSans-Regular', bold = 'InstrumentSans-Bold'}
local fonts = {}
local function font(kind, size)
  size = math.max(6, math.floor(size + 0.5))
  local key = kind .. size
  if fonts[key] == nil then
    local ok, made = pcall(Font, FONT_FILE[kind], size)
    if not ok then print('prestige screen: font ' .. FONT_FILE[kind] .. ' failed: ' .. tostring(made)) end
    fonts[key] = ok and made or pixul_font
  end
  return fonts[key]
end

local function write(text, f, x, y, color, align)
  if align == 'center' then x = x - f:get_text_width(text)/2
  elseif align == 'right' then x = x - f:get_text_width(text) end
  graphics.print(text, f, math.floor(x + 0.5), math.floor(y + 0.5), 0, 1, 1, 0, 0, color)
end

-- ---------------------------------------------------------------- small drawing helpers
local function hexagon(x, y, r)
  local v = {}
  for i = 0, 5 do
    local a = math.pi/3*i + math.pi/6
    v[#v + 1] = x + math.cos(a)*r
    v[#v + 1] = y + math.sin(a)*r
  end
  return v
end

local function diamond(x, y, r)
  return {x, y - r, x + r, y, x, y + r, x - r, y}
end

-- a line of dashes that can be slid along itself
local function dashed(x1, y1, x2, y2, dash, gap, offset, color, width)
  local len = math.sqrt((x2 - x1)^2 + (y2 - y1)^2)
  if len <= 0 then return end
  local ux, uy = (x2 - x1)/len, (y2 - y1)/len
  local period = dash + gap
  local pos = (offset % period) - period
  while pos < len do
    local a, b = math.max(0, pos), math.min(len, pos + dash)
    if b > a then graphics.line(x1 + ux*a, y1 + uy*a, x1 + ux*b, y1 + uy*b, color, width) end
    pos = pos + period
  end
end

local gradient_mesh
local function vertical_gradient(x, y, w, h, top, bottom)
  if not gradient_mesh then
    gradient_mesh = love.graphics.newMesh({{0, 0, 0, 0, 1, 1, 1, 1}, {1, 0, 0, 0, 1, 1, 1, 1}, {1, 1, 0, 0, 1, 1, 1, 1}, {0, 1, 0, 0, 1, 1, 1, 1}}, 'fan', 'stream')
  end
  gradient_mesh:setVertexAttribute(1, 3, top.r, top.g, top.b, top.a)
  gradient_mesh:setVertexAttribute(2, 3, top.r, top.g, top.b, top.a)
  gradient_mesh:setVertexAttribute(3, 3, bottom.r, bottom.g, bottom.b, bottom.a)
  gradient_mesh:setVertexAttribute(4, 3, bottom.r, bottom.g, bottom.b, bottom.a)
  local r, g, b, a = love.graphics.getColor()
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.draw(gradient_mesh, x, y, 0, w, h)
  love.graphics.setColor(r, g, b, a)
end

-- a keyframed value: {{at, value}, ...} with `at` running 0..1
local function keyframes(frames, p)
  if p <= frames[1][1] then return frames[1][2] end
  for i = 2, #frames do
    if p <= frames[i][1] then
      local a, b = frames[i - 1], frames[i]
      return a[2] + (b[2] - a[2]) * (p - a[1]) / (b[1] - a[1])
    end
  end
  return frames[#frames][2]
end
local GLOW_KEYS = {{0, 1}, {0.2, 1.32}, {0.46, 1}, {0.68, 1.2}, {1, 1}}
local WAVE_KEYS = {{0, 0}, {0.08, 0.32}, {0.6, 0.16}, {1, 0}}

-- ---------------------------------------------------------------- the state
function PrestigeScreen:init(name)
  self:init_state(name)
  self:init_game_object()
end

function PrestigeScreen:on_enter(from)
  camera.x, camera.y = gw/2, gh/2
  set_cursor_simple()
  Prestige.set_position(1, 1)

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
  self.over_button = false
  self.toast = nil
  self.rings = {}
  self.pulse = {}
  self.appear = {}
  self.icons = {}
  self.whole = Prestige.whole_tree_shown()
  self.reveal_at = nil
  self.summary = Prestige.last_run
  Prestige.last_run = nil

  -- Which zone the next run will play: the one just played, or the next if
  -- it was cleared.
  local last = self.summary
  self.zone = last and not last.cleared and last.zone or Prestige.highest_unlocked()
  if not Prestige.zone_unlocked(self.zone) then self.zone = Prestige.highest_unlocked() end
  -- the tree on show is that zone's build
  Prestige.select_zone(self.zone)
  self.whole = Prestige.whole_tree_shown()

  for name, d in pairs(Prestige.ICON) do self.icons[name] = SvgPath.parse(d) end

  -- When the page opens, what is held comes up out of the dark first. With
  -- the whole tree open the rest waits for a ripple from the middle; before
  -- that there is no ripple, and everything on show fades in together.
  for _, node in ipairs(Prestige.NODES) do
    if Prestige.has(node.id) or (not self.whole and Prestige.visible(node.id)) then
      self.appear[node.id] = {at = RIPPLE.dark, fade = HELD_FADE, slow = true}
    elseif Prestige.visible(node.id) then
      local d = math.sqrt(node.x*node.x + node.y*node.y)
      self.appear[node.id] = {at = RIPPLE.hold + d/RIPPLE.reach*RIPPLE.spread, fade = NODE_FADE, glow = true}
    end
  end
  if self.whole then
    local ring = RIPPLE.spread * RING_REACH / RIPPLE.reach
    table.insert(self.rings, {at = RIPPLE.hold + 0.12, time = ring})
    table.insert(self.rings, {at = RIPPLE.hold + 0.12 + RIPPLE.gap, time = ring})
    self.regions_at = RIPPLE.hold + 0.5
    self.intro_until = RIPPLE.hold + RIPPLE.gap + RIPPLE.spread + NODE_FADE
  else
    self.intro_until = RIPPLE.dark + HELD_FADE
  end

  PrestigeAudio.warm()
  if main_song_instance then
    trigger:tween(1, main_song_instance, {volume = 0.2, pitch = 1}, math.linear)
  end
end

function PrestigeScreen:on_exit()
  self:show_pointer(false)
  for _, name in ipairs({'main', 'effects', 'ui', 'ui_top', 'overlay_ui', 'tutorial', 'options_ui'}) do
    if self[name] then self[name]:destroy() end
    self[name] = nil
  end
  if self.t then self.t:destroy() end
  self.t = nil
  self.springs = nil
  self.flashes = nil
  self.hfx = nil
end

-- The page is drawn over the game's own cursor, so the system's pointer is
-- shown while it is up, with a hand over what can be clicked.
function PrestigeScreen:show_pointer(on, hand)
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

function PrestigeScreen:begin_run()
  if self.transitioning or self.paused then return end
  if Prestige.enter_blocked(self.zone) then
    PrestigeAudio.play('deny')
    self:say('Clear zone ' .. (self.zone - 1) .. ' first')
    return
  end
  local zone = self.zone
  self.transitioning = true
  PrestigeAudio.play('level')
  ui_switch1:play{pitch = random:float(0.95, 1.05), volume = 0.5}
  ui_transition1:play{pitch = random:float(0.95, 1.05), volume = 0.5}
  TransitionEffect{group = main.transitions, x = gw/2, y = gh/2, color = state.dark_transitions and bg[-2] or fg[0], transition_action = function()
    Prestige_Start_Run(zone)
  end}
end

-- the zone picker: one step back or on, among the zones that are open
function PrestigeScreen:step_zone(by)
  local zone = self.zone + by
  if zone < 1 then return end
  if not Prestige.zone_unlocked(zone) then
    PrestigeAudio.play('deny')
    self:say('Clear zone ' .. self.zone .. ' to open zone ' .. zone)
    return
  end
  self.zone = zone
  PrestigeAudio.play('click')
  -- the tree becomes that zone's build
  Prestige.select_zone(zone)
  Prestige.save()
  self.whole = Prestige.whole_tree_shown()
  self.reveal_at = nil
  self.reveal_sound_pending = false
  self.rings = {}
  self.pulse = {}
  self.appear = {}
  for _, node in ipairs(Prestige.NODES) do
    if Prestige.visible(node.id) then self.appear[node.id] = {at = self.time, fade = NODE_FADE} end
  end
end

-- ---------------------------------------------------------------- layout
-- Where everything is, in window pixels. `u` is one CSS pixel of the web
-- page; `s` is one unit of the tree.
function PrestigeScreen:layout()
  local W, H = gw*sx, gh*sy
  local u = math.max(0.75, math.floor(H/1080*4 + 0.5)/4)
  local L = {W = W, H = H, u = u}
  L.bw, L.bh = math.min(1760*u, 0.98*W), 0.96*H
  L.bx, L.by = (W - L.bw)/2, (H - L.bh)/2
  L.head_y, L.head_h = L.by + 10*u, 38*u
  -- the zone bar, between the header and the tree
  L.bar_x, L.bar_y, L.bar_w, L.bar_h = L.bx + 14*u, L.head_y + L.head_h + 6*u, L.bw - 28*u, 36*u
  local zf = font('head', 17*u)
  local arrow = 24*u
  L.prev_x, L.arrow_y, L.arrow = L.bar_x + 8*u, L.bar_y + (L.bar_h - arrow)/2, arrow
  L.zone_label = 'Zone ' .. self.zone
  L.zone_label_x = L.prev_x + arrow + 10*u
  L.next_x = L.zone_label_x + zf:get_text_width(L.zone_label) + 10*u
  L.detail_x = L.next_x + arrow + 18*u
  L.tx, L.ty = L.bx + 14*u, L.bar_y + L.bar_h + 8*u
  L.tw, L.th = L.bw - 28*u, L.by + L.bh - 8*u - L.ty
  L.s = math.min(L.tw/Prestige.VIEW.w, L.th/Prestige.VIEW.h)
  L.ox, L.oy = L.tx + L.tw/2, L.ty + L.th/2

  local f = font('bold', 15*u)
  local label = 'Begin zone ' .. self.zone
  L.button_label = label
  L.button_w, L.button_h = f:get_text_width(label) + 40*u, f.h + 18*u
  L.button_x, L.button_y = L.bx + L.bw - 14*u - L.button_w, L.head_y + (L.head_h - L.button_h)/2
  self.L = L
  return L
end

function PrestigeScreen:node_radius(node)
  return Prestige.RADIUS[node.shape]
end

-- how far a node's outline is from its middle: where a path to it stops
local function edge_of(node)
  if not node then return 11 end
  if node.shape == 'hub' then return Prestige.RADIUS.hub * 0.866 end
  return Prestige.RADIUS[node.shape]
end

-- ---------------------------------------------------------------- timing
-- 0 while a node is still dark, 1 once it has come up
function PrestigeScreen:node_alpha(id)
  local a = self.appear[id]
  if not a then return 0 end
  local p = math.max(0, math.min(1, (self.time - a.at) / a.fade))
  if a.slow then return p^2.6 end      -- eases in: dark for a while, then it comes
  return 1 - (1 - p)^2
end

-- a node can be pointed at once it has mostly faded in
function PrestigeScreen:node_up(id)
  local a = self.appear[id]
  return a ~= nil and self.time >= a.at + a.fade*0.5
end

-- the two swells of brightness as a ripple passes
function PrestigeScreen:node_glow(id)
  local a = self.appear[id]
  if not a or not a.glow then return 1 end
  local p = (self.time - a.at) / GLOW_TIME
  if p <= 0 or p >= 1 then return 1 end
  return keyframes(GLOW_KEYS, p)
end

function PrestigeScreen:say(text)
  self.toast = {text = text, at = self.time}
end

function PrestigeScreen:skip_intro()
  for _, a in pairs(self.appear) do
    if a.at + a.fade > self.time then a.at = self.time - a.fade; a.glow = false end
  end
  self.rings = {}
  if self.regions_at then self.regions_at = math.min(self.regions_at, self.time - 2) end
  self.intro_until = 0
end

-- Nodes that have just come into view: beside what was bought they fade in;
-- when the whole tree opens they come with its ripple.
function PrestigeScreen:refresh_visible()
  for _, node in ipairs(Prestige.NODES) do
    if not self.appear[node.id] and Prestige.visible(node.id) then
      if self.reveal_at then
        local d = math.sqrt(node.x*node.x + node.y*node.y)
        self.appear[node.id] = {at = self.reveal_at + d/RIPPLE.reach*REVEAL.spread, fade = NODE_FADE, glow = true}
      else
        self.appear[node.id] = {at = self.time, fade = NODE_FADE}
      end
    end
  end
end

-- ---------------------------------------------------------------- input
function PrestigeScreen:click_node(node)
  local id = node.id
  if Prestige.has(id) then
    if Prestige.refund(id) then
      PrestigeAudio.play('click')
      self.pulse[id] = self.time
    else
      PrestigeAudio.play('deny')
      self:say(Prestige.kept(id) and 'Always kept' or 'Other nodes hang from it')
    end
    return
  end

  if Prestige.buy(id) then
    PrestigeAudio.play(node.shape == 'bead' and 'node' or 'nodeBig')
    self.pulse[id] = self.time
    -- The purchase that opens the whole tree: a beat, with what was just
    -- bought standing lit, and then it ripples out with its music.
    if not self.whole and Prestige.whole_tree_shown() then
      self.whole = true
      self.reveal_at = self.time + REVEAL.pause
      local ring = REVEAL.spread * RING_REACH / RIPPLE.reach
      table.insert(self.rings, {at = self.reveal_at + 0.12, time = ring})
      table.insert(self.rings, {at = self.reveal_at + 0.12 + RIPPLE.gap, time = ring})
      self.regions_at = self.reveal_at + 0.5
      self.reveal_sound_pending = true
    end
    self:refresh_visible()
    return
  end

  PrestigeAudio.play('deny')
  local why = Prestige.blocked_reason(id)
  if why == 'cores' then
    local short = node.cost - Prestige.cores()
    self:say(short .. (short == 1 and ' core short' or ' cores short'))
  elseif why == 'party_full' then self:say('The party is full: ' .. PRESTIGE_MAX_PARTY .. ' units')
  elseif why == 'gated' then self:say(Prestige.NODE[Prestige.GATE_NODE].name .. ' comes first')
  else self:say('Not connected') end
end

function PrestigeScreen:update_tree(dt)
  local L = self:layout()

  if self.reveal_sound_pending and self.time >= self.reveal_at then
    self.reveal_sound_pending = false
    PrestigeAudio.play('unlock3')
  end

  local mx, my = love.mouse.getPosition()
  self.mx, self.my = mx, my
  local tx, ty = (mx - L.ox)/L.s, (my - L.oy)/L.s

  self.hovered = nil
  local best
  for _, node in ipairs(Prestige.NODES) do
    if self:node_up(node.id) then
      local d = math.sqrt((tx - node.x)^2 + (ty - node.y)^2)
      if d <= self:node_radius(node) + 7 and (not best or d < best) then
        best = d
        self.hovered = node
      end
    end
  end
  local function inside(x, y, w, h) return mx >= x and mx <= x + w and my >= y and my <= y + h end
  self.over_button = inside(L.button_x, L.button_y, L.button_w, L.button_h)
  self.over_prev = inside(L.prev_x, L.arrow_y, L.arrow, L.arrow)
  self.over_next = inside(L.next_x, L.arrow_y, L.arrow, L.arrow)

  local clickable = self.over_button or self.over_prev or self.over_next
    or (self.hovered ~= nil and (Prestige.has(self.hovered.id) or Prestige.can_buy(self.hovered.id)))
  self:show_pointer(true, clickable)

  if self.transitioning then return end

  if input.m1.pressed then
    if self.over_button then
      self:begin_run()
    elseif self.over_prev then
      self:step_zone(-1)
    elseif self.over_next then
      self:step_zone(1)
    elseif self.hovered then
      self:click_node(self.hovered)
    elseif self.time < self.intro_until then
      self:skip_intro()
    end
  end

  if input.enter.pressed then self:begin_run() end

  if (input['lctrl'].down or input['rctrl'].down) and input['g'].pressed then
    local p = Prestige.data()
    p.cores = p.cores + 100
    p.extra = p.extra + 100
    Prestige.save()
  end
end

function PrestigeScreen:update(dt)
  if main_song_instance and main_song_instance:isStopped() then
    main_song_instance = title_music:play{volume = 1}
  end

  self:update_game_object(dt*slow_amount)

  -- The page is not drawn while a wipe is crossing the screen, so its clock
  -- (and the music that is timed to it) waits for the wipe to finish.
  local showing = not IN_TRANSITION and not self.paused
  if not IN_TRANSITION then
    if not self.opened then
      self.opened = true
      PrestigeAudio.play(self.whole and 'treeOpen' or 'treeOpenQuiet')
    end
    self.time = self.time + dt
  end

  if showing then
    self:update_tree(dt)
  else
    self.hovered = nil
    self.over_button, self.over_prev, self.over_next = false, false, false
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

-- ---------------------------------------------------------------- what a node says
function PrestigeScreen:node_color(node)
  local c
  if node.kind == 'gate' then
    c = INK.start
  elseif node.kind == 'item' then
    local set_def = ITEM_SETS[node.set]
    local ramp = set_def and set_def.color and _G[set_def.color]
    c = ramp and ramp[0]
  else
    c = character_colors and character_colors[node.unit]
  end
  return readable(c or fg[0])
end

function PrestigeScreen:node_title(node)
  if node.kind == 'gate' then return node.name end
  local unit = Prestige.unit_def(node.unit)
  if node.kind == 'unit' then return unit.name end
  if node.kind == 'boost' then return unit.name .. ' damage' end
  if node.kind == 'perk' then return node.name end
  local set_def = ITEM_SETS[node.set]
  return set_def and set_def.name or node.set
end

function PrestigeScreen:node_effect(node)
  if node.kind == 'gate' then
    return node.text
  elseif node.kind == 'unit' then
    local name = Prestige.unit_def(node.unit).name
    local troops = Prestige.unit_troops(node.unit)
    if troops == 1 then return 'Adds a ' .. name .. ' to your party' end
    return 'Adds ' .. troops .. ' ' .. name .. 's to your party'
  elseif node.kind == 'boost' then
    return '+' .. math.floor(node.amount * 100 + 0.5) .. '% damage for the ' .. Prestige.unit_def(node.unit).name
  elseif node.kind == 'perk' then
    return node.text
  end
  local set_def = ITEM_SETS[node.set]
  local text = set_def and set_def.descriptions and (set_def.descriptions[node.piece or 1] or set_def.descriptions[1])
  return text or 'A set piece'
end

local function cores_word(n) return n == 1 and ' core' or ' cores' end

-- the tooltip's lines: {text, font kind, size, colour, core = true for the core mark, rule = true for a line above}
function PrestigeScreen:tooltip_lines(node)
  local unit = Prestige.unit_def(node.unit)
  local lines = {{text = self:node_title(node), kind = 'head', size = 19, color = self:node_color(node)}}
  if node.kind == 'item' then
    table.insert(lines, {text = unit.name .. ' set piece', kind = 'text', size = 13, color = INK.dim})
  elseif node.kind == 'perk' then
    table.insert(lines, {text = unit.name, kind = 'text', size = 13, color = INK.dim})
  end
  table.insert(lines, {text = self:node_effect(node), kind = 'bold', size = 15, color = INK.text, wrap = true, gap = 4})

  if Prestige.has(node.id) then
    if Prestige.can_refund(node.id) then
      table.insert(lines, {text = 'Click to hand back for ' .. node.cost .. cores_word(node.cost), kind = 'text', size = 13, color = INK.hot, rule = true})
    else
      table.insert(lines, {text = Prestige.kept(node.id) and 'Always kept' or 'Other nodes hang from it', kind = 'text', size = 13, color = INK.dim, rule = true})
    end
    return lines
  end

  local why = Prestige.blocked_reason(node.id)
  table.insert(lines, {text = tostring(node.cost), kind = 'bold', size = 15, color = why == 'cores' and INK.bad or INK.text, core = true, gap = 2})
  local foot, good
  if not why then foot, good = 'Click to buy', true
  elseif why == 'cores' then foot = (node.cost - Prestige.cores()) .. ' short'
  elseif why == 'party_full' then foot = 'The party is full: ' .. PRESTIGE_MAX_PARTY .. ' units'
  elseif why == 'gated' then foot = Prestige.NODE[Prestige.GATE_NODE].name .. ' comes first'
  else foot = 'Not connected' end
  table.insert(lines, {text = foot, kind = 'text', size = 13, color = good and INK.hot or INK.dim, rule = true})
  return lines
end

local function wrap_to(text, f, width)
  local out, line = {}, ''
  for word in text:gmatch('%S+') do
    local try = (#line > 0) and (line .. ' ' .. word) or word
    if #line > 0 and f:get_text_width(try) > width then
      table.insert(out, line)
      line = word
    else
      line = try
    end
  end
  if #line > 0 then table.insert(out, line) end
  return out
end

-- ---------------------------------------------------------------- drawing: the tree (in its own units)
function PrestigeScreen:draw_core_mark(x, y, r, a)
  graphics.polygon(diamond(x, y, r), ink(INK.core, a))
  graphics.polygon(diamond(x - r*0.18, y - r*0.22, r*0.38), ink(INK.core_light, 0.8*a))
  graphics.polygon(diamond(x, y, r), ink(INK.core_dark, a), math.max(1, r*0.18))
end

function PrestigeScreen:draw_links()
  for _, node in ipairs(Prestige.NODES) do
    local a = self:node_alpha(node.id)
    if a > 0 then
      local color = self:node_color(node)
      local glow = self:node_glow(node.id)
      for _, link in ipairs(node.links) do
        local other = Prestige.NODE[link]
        local ax, ay, la = 0, 0, a
        if other then
          ax, ay = other.x, other.y
          la = math.min(a, self:node_alpha(link))
        end
        local len = math.sqrt((node.x - ax)^2 + (node.y - ay)^2)
        if la > 0 and len > 0 then
          local ux, uy = (node.x - ax)/len, (node.y - ay)/len
          local ta, tn = edge_of(other) - 0.6, edge_of(node) - 0.6
          local x1, y1, x2, y2 = ax, ay, node.x, node.y
          if ta + tn < len - 1 then
            x1, y1, x2, y2 = ax + ux*ta, ay + uy*ta, node.x - ux*tn, node.y - uy*tn
          end
          local on = Prestige.has(node.id) and Prestige.has(link)
          local next_up = not on and Prestige.has(link) and Prestige.can_buy(node.id)
          if on then
            graphics.line(x1, y1, x2, y2, ink(color, 0.22*la), 11)
            graphics.line(x1, y1, x2, y2, ink(color, la, glow), 4)
          elseif next_up then
            dashed(x1, y1, x2, y2, 3, 6, self.time*18/1.1, ink(color, 0.55*la, glow), 3)
          else
            graphics.line(x1, y1, x2, y2, ink(INK.link, la, glow), 3)
          end
        end
      end
    end
  end
end

function PrestigeScreen:draw_icon(node, x, y, color, a)
  local paths = self.icons[node.icon]
  if not paths then return end
  local k = node.shape == 'hub' and 1.3 or 1
  local width = node.shape == 'hub' and 1.6 or 1.8
  local c = ink(color, a)
  graphics.push(x, y, 0, k, k)
  graphics.translate(x - 12, y - 12)
  for _, p in ipairs(paths) do
    if p.dot then graphics.circle(p.points[1], p.points[2], width*0.6, c)
    else graphics.polyline(c, width, p.points) end
  end
  graphics.pop()
end

function PrestigeScreen:draw_node(node)
  local a = self:node_alpha(node.id)
  if a <= 0 then return end
  local x, y = node.x, node.y
  local R = self:node_radius(node)
  local color = self:node_color(node)
  local held = Prestige.has(node.id)
  local edge = not held and Prestige.touches(node.id)
  local open = edge and Prestige.can_buy(node.id)
  local hovered = self.hovered == node
  local big = node.shape ~= 'bead'
  local glow = self:node_glow(node.id)
  if not held and not open then a = a * 0.78 end

  -- a swell when it is bought or handed back
  local scale = 1
  local pulsed = self.pulse[node.id]
  if pulsed and self.time - pulsed < 0.35 then scale = 1 + 0.28*math.sin(math.pi*(self.time - pulsed)/0.35) end
  local beat = 0.5 - 0.5*math.cos(self.time * 2*math.pi / 1.3)

  -- the light round it: steady when held, breathing when it can be bought
  if held then
    graphics.gradient_circle(x, y, (R + 9)*scale, ink(color, 0.5*a, glow), ink(color, 0))
  elseif open then
    graphics.gradient_circle(x, y, R + 5 + 8*beat, ink(color, (0.3 + 0.3*beat)*a), ink(color, 0))
  end

  local fill, line, line_w, inner
  if held then
    fill, line, line_w = ink(color, a, glow), ink(INK.held_line, a, glow), big and 2.5 or 2
    inner = ink(INK.held_ink, 0.45*a)
  elseif open then
    fill, line, line_w = ink(big and INK.ring_big or INK.ring, a), ink(color, a, glow), (big and 2.5 or 2) + 0.7*beat
    inner = ink(color, 0.6*a)
  else
    local stroke
    if edge then stroke = mix(color, 0.45, INK.ring_line)
    elseif big then stroke = mix(color, 0.38, INK.locked_line)
    else stroke = INK.ring_line end
    fill, line, line_w = ink(big and INK.ring_big or INK.ring, a), ink(stroke, a, glow), big and 2.5 or 2
    inner = ink(INK.ring_line, 0.5*a)
  end
  if hovered then line = ink(INK.white, a) end

  graphics.push(x, y, 0, scale, scale)
  if node.shape == 'hub' then
    local v = hexagon(x, y, R)
    graphics.polygon(v, fill)
    graphics.polygon(v, line, line_w)
    graphics.polygon(hexagon(x, y, R - 5.5), inner, 1)
  elseif node.shape == 'notable' then
    graphics.circle(x, y, R, fill)
    graphics.circle(x, y, R, line, line_w)
    graphics.circle(x, y, R - 4.5, inner, 1)
  else
    graphics.circle(x, y, R, fill)
    graphics.circle(x, y, R, line, line_w)
    if held then
      graphics.gradient_circle(x - R*0.3, y - R*0.35, R*0.75, ink(INK.white, 0.5*a), ink(INK.white, 0))
    else
      local pip = ink(color, (open and 1 or 0.5)*a)
      graphics.circle(x, y, 2.6, pip)
      graphics.circle(x, y, 2.6, pip, 0.6)
    end
  end
  if big then
    local icon_color = held and INK.held_ink or (open or edge) and color or mix(color, 0.7, INK.grey)
    self:draw_icon(node, x, y, icon_color, a)
  end
  graphics.pop()
end

function PrestigeScreen:draw_start()
  local up = math.max(0, math.min(1, (self.time - RIPPLE.dark) / HELD_FADE))^2.6
  if up <= 0 then return end
  -- the halo: a ring of short dashes
  local r, n = 35, 36
  local halo = ink(INK.wave, 0.35*up)
  for i = 0, n - 1 do
    local a1 = i/n * 2*math.pi + self.time*0.05
    local a2 = a1 + 2/r
    graphics.line(math.cos(a1)*r, math.sin(a1)*r, math.cos(a2)*r, math.sin(a2)*r, halo, 1.5)
  end
  -- the light behind the first node, which sits here
  graphics.gradient_circle(0, 0, 33, ink(INK.start_glow, 0.4*up), ink(INK.start_glow, 0))
end

function PrestigeScreen:draw_tree(L)
  love.graphics.setScissor(math.floor(L.tx), math.floor(L.ty), math.ceil(L.tw), math.ceil(L.th))
  graphics.push(0, 0, 0, L.s, L.s)
  graphics.translate(L.ox/L.s, L.oy/L.s)

  -- the ripples themselves: thin rings going out from the middle
  for _, ring in ipairs(self.rings) do
    local p = (self.time - ring.at) / ring.time
    if p > 0 and p < 1 then
      graphics.circle(0, 0, p*RING_REACH, ink(INK.wave, keyframes(WAVE_KEYS, p)), 1.2/L.s)
    end
  end

  self:draw_links()
  self:draw_start()
  for _, node in ipairs(Prestige.NODES) do
    if node ~= self.hovered then self:draw_node(node) end
  end
  if self.hovered then self:draw_node(self.hovered) end
  graphics.pop()

  -- lettering is set at its real size, not scaled up from a small one
  -- each quarter's name, once the whole tree is open
  if self.whole and self.regions_at then
    local shown = math.max(0, math.min(1, (self.time - self.regions_at) / 1.6))
    if shown > 0 then
      local f = font('head', 15*L.s)
      local spacing = 6*L.s
      for _, unit in ipairs(Prestige.UNITS) do
        local c = readable(character_colors and character_colors[unit.key] or fg[0])
        local name = unit.name:upper()
        local width = 0
        for i = 1, #name do width = width + f:get_text_width(name:sub(i, i)) + spacing end
        local x = L.ox + unit.qx*575*L.s - (unit.qx > 0 and width or 0)
        local y = L.oy + (unit.qy < 0 and -332 or 330)*L.s
        for i = 1, #name do
          local ch = name:sub(i, i)
          write(ch, f, x, y, ink(c, 0.3*shown))
          x = x + f:get_text_width(ch) + spacing
        end
      end
    end
  end

  -- what the next steps cost: always above the node
  local pf = font('bold', 9.5*L.s)
  for _, node in ipairs(Prestige.NODES) do
    local a = self:node_alpha(node.id)
    if a > 0 and not Prestige.has(node.id) and Prestige.touches(node.id) then
      local open = Prestige.can_buy(node.id)
      local x = L.ox + node.x*L.s
      local y = L.oy + (node.y - self:node_radius(node) - 5)*L.s - pf.h
      local label = tostring(node.cost)
      local dark = ink(INK.box, a)
      for dx = -1, 1 do
        for dy = -1, 1 do
          if dx ~= 0 or dy ~= 0 then write(label, pf, x + dx*1.5, y + dy*1.5, dark, 'center') end
        end
      end
      write(label, pf, x, y, ink(open and INK.price_open or INK.price, a * (open and 1 or 0.78)), 'center')
    end
  end
  love.graphics.setScissor()
end

-- ---------------------------------------------------------------- drawing: the page round it (window pixels)
function PrestigeScreen:draw_header(L, up)
  local u = L.u
  local p = Prestige.data()
  local mid = L.head_y + L.head_h/2
  local x = L.bx + 14*u

  local hf = font('head', 22*u)
  write('Prestige', hf, x, mid - hf.h/2, ink(INK.hot, up))
  x = x + hf:get_text_width('Prestige') + 16*u

  self:draw_core_mark(x + 6*u, mid, 6.5*u, up)
  x = x + 17*u
  local nf = font('bold', 18*u)
  local count = tostring(p.cores)
  graphics.gradient_circle(x + nf:get_text_width(count)/2, mid, nf.h*0.9, ink(INK.hot, 0.16*up), ink(INK.hot, 0))
  write(count, nf, x, mid - nf.h/2, ink(INK.hot, up))
  x = x + nf:get_text_width(count) + 5*u
  local sf = font('text', 13*u)
  write(p.cores == 1 and 'core' or 'cores', sf, x, mid - sf.h/2 + 1*u, ink(INK.dim, up))
  x = x + sf:get_text_width('cores') + 22*u

  -- the note: how the last run went, or how the tree works
  local note
  if self.summary then
    local last = self.summary
    local what = 'Zone ' .. last.zone
    note = what .. (last.cleared and ' cleared' or (': level ' .. (last.level or 1) .. ' of ' .. (last.length or Prestige.zone_length(last.zone))))
      .. '   ·   +' .. (last.earned or 0) .. cores_word(last.earned or 0)
  else
    note = 'Click a node to buy it. Click one you hold to hand it back.'
  end
  local tf = font('text', 12.5*u)
  if x + tf:get_text_width(note) < L.button_x - 16*u then
    write(note, tf, x, mid - tf.h/2 + 1*u, ink(self.summary and INK.text or INK.dim, up))
  end

  -- Begin run
  local bx, by, bw, bh = L.button_x, L.button_y, L.button_w, L.button_h
  local lift = self.over_button and 1.18 or 1
  vertical_gradient(bx, by, bw, bh, ink(INK.button_top, up, lift), ink(INK.button_bottom, up, lift))
  graphics.rectangle(bx + bw/2, by + bh/2, bw, bh, 3*u, 3*u, ink(self.over_button and INK.white or INK.button_line, up), math.max(1, u))
  local bf = font('bold', 15*u)
  write(L.button_label, bf, bx + bw/2, by + (bh - bf.h)/2, ink(INK.button_text, up), 'center')
end

-- The zone bar: which zone the next run plays, what is in it, and how far
-- the player has got through it.
function PrestigeScreen:draw_zone_bar(L, up)
  local u = L.u
  local zone = self.zone
  local mid = L.bar_y + L.bar_h/2
  graphics.rectangle(L.bar_x + L.bar_w/2, mid, L.bar_w, L.bar_h, 4*u, 4*u, ink(INK.panel, up))
  graphics.rectangle(L.bar_x + L.bar_w/2, mid, L.bar_w, L.bar_h, 4*u, 4*u, ink(INK.line, up), math.max(1, u))

  -- back and on
  local function arrow(x, dir, over, can)
    local cx, cy, r = x + L.arrow/2, mid, 5*u
    graphics.rectangle(cx, cy, L.arrow, L.arrow, 3*u, 3*u, ink(INK.panel3, up))
    graphics.rectangle(cx, cy, L.arrow, L.arrow, 3*u, 3*u, ink(over and can and INK.white or INK.line2, up), math.max(1, u))
    graphics.polyline(ink(can and INK.text or INK.dimmer, up), math.max(1.5, 2*u), {cx - dir*r*0.5, cy - r, cx + dir*r*0.5, cy, cx - dir*r*0.5, cy + r})
  end
  arrow(L.prev_x, -1, self.over_prev, zone > 1)
  arrow(L.next_x, 1, self.over_next, Prestige.zone_unlocked(zone + 1))

  local zf = font('head', 17*u)
  write(L.zone_label, zf, L.zone_label_x, mid - zf.h/2, ink(INK.hot, up))

  -- how far, at the right end
  local tf = font('text', 13*u)
  local bf = font('bold', 13*u)
  local cleared = Prestige.zone_cleared(zone)
  local record = cleared and 'Cleared' or ('Best: level ' .. Prestige.best_level(zone) .. ' of ' .. Prestige.zone_length(zone))
  local right = L.bar_x + L.bar_w - 14*u
  write(record, bf, right, mid - bf.h/2, ink(cleared and INK.good or INK.text, up), 'right')
  right = right - bf:get_text_width(record) - 18*u

  -- what is in it
  local x = L.detail_x
  local function part(text, f, color)
    if x + f:get_text_width(text) > right then return end
    write(text, f, x, mid - f.h/2, ink(color, up))
    x = x + f:get_text_width(text)
  end
  local length = Prestige.zone_length(zone)
  -- what the zone has paid of all it ever will
  local paid, cap = Prestige.zone_cores(zone), Prestige.zone_cap(zone)
  part('Cores ', tf, INK.dim)
  part(paid .. '/' .. cap, bf, paid >= cap and INK.dim or INK.core_light)
  part('   ·   ', tf, INK.dim)
  part(length .. ' levels', bf, INK.text)
  local boss = Prestige.zone_boss(zone)
  if boss then
    part('   ·   Boss: ', tf, INK.dim)
    part(boss, bf, INK.text)
  end
  local roster = Prestige.zone_roster(zone)
  if #roster > 0 then
    part('   ·   ', tf, INK.dim)
    part(table.concat(roster, ', '), tf, INK.dim)
  end
end

function PrestigeScreen:draw_tooltip(L, node)
  local u = L.u
  local pad_x, pad_y, max_w = 13*u, 11*u, 334*u
  local rows = {}
  local w, h = 0, 0
  for _, line in ipairs(self:tooltip_lines(node)) do
    local f = font(line.kind, line.size*u)
    local texts = line.wrap and wrap_to(line.text, f, max_w) or {line.text}
    for i, text in ipairs(texts) do
      local row = {text = text, font = f, color = line.color, core = line.core, rule = line.rule and i == 1, gap = (i == 1 and (line.gap or 0) or 0)*u}
      if row.rule then row.gap = 13*u end
      row.w = f:get_text_width(text) + (line.core and 15*u or 0)
      row.h = math.floor(f.h * 1.18 + 0.5)
      w = math.max(w, row.w)
      h = h + row.gap + row.h
      table.insert(rows, row)
    end
  end
  local bw, bh = w + 2*pad_x, h + 2*pad_y
  local x, y = self.mx + 18*u, self.my + 20*u
  if x + bw > L.W - 6*u then x = self.mx - 14*u - bw end
  if y + bh > L.H - 6*u then y = self.my - 14*u - bh end
  x, y = math.max(6*u, x), math.max(6*u, y)

  graphics.rectangle(x + bw/2 + 2*u, y + bh/2 + 6*u, bw, bh, 4*u, 4*u, ink(INK.black, 0.45))
  graphics.rectangle(x + bw/2, y + bh/2, bw, bh, 4*u, 4*u, ink(INK.tip, 1))
  graphics.rectangle(x + bw/2, y + bh/2, bw, bh, 4*u, 4*u, ink(INK.line2, 1), math.max(1, u))
  local cy = y + pad_y
  for _, row in ipairs(rows) do
    if row.rule then graphics.line(x + pad_x, cy + 6*u, x + bw - pad_x, cy + 6*u, ink(INK.line, 1), math.max(1, u)) end
    cy = cy + row.gap
    local tx = x + pad_x
    if row.core then
      self:draw_core_mark(tx + 5*u, cy + row.h/2, 5*u, 1)
      tx = tx + 15*u
    end
    write(row.text, row.font, tx, cy, ink(row.color, 1))
    cy = cy + row.h
  end
end

function PrestigeScreen:draw_toast(L)
  if not self.toast then return end
  local p = (self.time - self.toast.at) / 3.6
  if p >= 1 then self.toast = nil; return end
  local u = L.u
  local a = p < 0.06 and p/0.06 or (p > 0.85 and (1 - p)/0.15 or 1)
  local slide = p < 0.06 and (1 - p/0.06)*-30*u or 0
  local f = font('text', 13*u)
  local w, h = f:get_text_width(self.toast.text) + 26*u, f.h + 14*u
  local x, y = L.tx + 10*u + slide, L.ty + L.th - 10*u - h
  graphics.rectangle(x + w/2, y + h/2, w, h, 3*u, 3*u, ink(INK.tip, 0.94*a))
  graphics.rectangle(x + w/2, y + h/2, w, h, 3*u, 3*u, ink(INK.line2, a), math.max(1, u))
  graphics.rectangle(x + 1.5*u, y + h/2, 3*u, h, nil, nil, ink(INK.ember, a))
  write(self.toast.text, f, x + 13*u, y + 7*u, ink(INK.text, a))
end

function PrestigeScreen:draw_page()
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
  -- the tree's own black pane
  graphics.rectangle(L.tx + L.tw/2, L.ty + L.th/2, L.tw, L.th, 6*u, 6*u, ink(INK.black, up))
  graphics.rectangle(L.tx + L.tw/2, L.ty + L.th/2, L.tw, L.th, 6*u, 6*u, ink(INK.tree_line, up), math.max(1, u))

  self:draw_header(L, up)
  self:draw_zone_bar(L, up)
  self:draw_tree(L)
  self:draw_toast(L)
  if self.hovered and self.mx then self:draw_tooltip(L, self.hovered) end

  love.graphics.setLineJoin('miter')
  love.graphics.setLineStyle('rough')
end

-- The game canvas under the page: black, so a wipe crosses black and not the
-- menu's checkerboard; and the options menu, which is drawn there.
function PrestigeScreen:draw()
  graphics.rectangle(gw/2, gh/2, 2*gw, 2*gh, nil, nil, Color(0, 0, 0, 1))
  if self.paused then
    graphics.rectangle(gw/2, gh/2, 2*gw, 2*gh, nil, nil, modal_transparent)
  elseif self.opened then
    table.insert(full_res_draws, function() self:draw_page() end)
  end
  self.options_ui:draw()
end

-- ---------------------------------------------------------------- getting here, and leaving
-- Whatever run is in progress ends: its cores are banked.
local function bank_current_run()
  local run = main and main.current
  if not (run and run.is and WorldManager and run:is(WorldManager)) then
    run = system.load_run()
    if not (run and run.level and run.units and #run.units > 0) then run = nil end
  end
  if run then Prestige.bank_run(run) end
end

-- Opens the tree: from the main menu, and whenever a run ends.
function Go_To_Prestige_Screen()
  bank_current_run()
  system.save_run()
  if Kill_All_Cards then Kill_All_Cards() end
  slow_amount = 1
  music_slow_amount = 1
  main:add(PrestigeScreen'prestige_screen')
  main:go_to('prestige_screen')
  -- The state just left saves its run as it exits: clear it again.
  system.save_run()
end

-- Starts a run at the first level of a zone with the party the tree gives.
-- The tree's Begin button comes here, and so does "restart run".
function Prestige_Start_Run(zone)
  -- With no zone named: "restart run" plays the same zone again, and the
  -- main menu the furthest one open.
  local current = main and main.current
  if not zone and current and current.is and WorldManager and current:is(WorldManager) and current.zone and not Prestige.is_debug(current.level) then
    zone = current.zone
  end
  bank_current_run()
  Prestige.last_run = nil
  zone = zone or Prestige.highest_unlocked()
  if Prestige.enter_blocked(zone) then zone = Prestige.highest_unlocked() end
  local run = Start_New_Run()
  -- the run is played with its zone's build
  Prestige.select_zone(zone)
  run.units = Prestige.build_units()
  run.zone = zone
  run.level = 1
  run.run_cores = 0
  run.gold = 0
  Save_Run(run)
  if Kill_All_Cards then Kill_All_Cards() end
  slow_amount = 1
  music_slow_amount = 1
  camera.x, camera.y = gw/2, gh/2
  main:add(WorldManager'world_manager')
  main:go_to('world_manager', run)
  -- The state just left may have saved its own run as it exited.
  Save_Run(run)
end
