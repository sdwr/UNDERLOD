-- The prestige tree's view, and the kit the prestige pages are drawn with.
-- TreeView draws the run's tree (prestige.lua) into any rectangle of the
-- window, scaled to fit, and handles pointing and clicking on it: a click
-- buys a node, or hands a held one back for its point. The level list
-- (level_list_screen.lua) hosts it beside the list of levels.
--
-- This is smeltworks-idle's Prestige tree, ported: its colours, node
-- shapes, icons, tooltip and timings (js/ui.js treeSVG, css/game.css
-- #tree). It is drawn at the window's own resolution, on the full-res layer
-- (shared.lua full_res_draws), not on the 480x270 game canvas, so
-- everything here is in window pixels. The tree itself is drawn in its own
-- units (Prestige.VIEW), as the SVG was, and scaled to fit.

local RIPPLE = PRESTIGE_RIPPLE
local SPREAD = 0.35        -- how long the fade-in takes to reach the tree's edge
local NODE_FADE = 0.55     -- a node comes up this fast
local GLOW_TIME = 1.3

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
  point = hex'#a86bff', point_light = hex'#f4e8ff', point_dark = hex'#4a2a9a',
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

-- what the level list and the tree view are drawn with
PrestigeUI = {INK = INK, ink = ink, mix = mix, readable = readable, font = font, write = write, gradient = vertical_gradient}

-- the point mark: a small violet diamond
function PrestigeUI.point_mark(x, y, r, a)
  graphics.polygon(diamond(x, y, r), ink(INK.point, a))
  graphics.polygon(diamond(x - r*0.18, y - r*0.22, r*0.38), ink(INK.point_light, 0.8*a))
  graphics.polygon(diamond(x, y, r), ink(INK.point_dark, a), math.max(1, r*0.18))
end

-- a small box with an ember edge for a line of text, at (x, y) top left
function PrestigeUI.toast_box(text, x, y, a, u)
  local f = font('text', 13*u)
  local w, h = f:get_text_width(text) + 26*u, f.h + 14*u
  graphics.rectangle(x + w/2, y + h/2, w, h, 3*u, 3*u, ink(INK.tip, 0.94*a))
  graphics.rectangle(x + w/2, y + h/2, w, h, 3*u, 3*u, ink(INK.line2, a), math.max(1, u))
  graphics.rectangle(x + 1.5*u, y + h/2, 3*u, h, nil, nil, ink(INK.ember, a))
  write(text, f, x + 13*u, y + 7*u, ink(INK.text, a))
  return w, h
end

-- a toast's alpha, or nil once it is over
function PrestigeUI.toast_alpha(toast, time)
  if not toast then return nil end
  local p = (time - toast.at) / 3.6
  if p >= 1 then return nil end
  return p < 0.06 and p/0.06 or (p > 0.85 and (1 - p)/0.15 or 1)
end

-- ---------------------------------------------------------------- the tree view
-- The run's tree, drawn into a rectangle of the window at whatever scale
-- fits it (set_rect). Its host (the level list) feeds it the mouse, passes
-- clicks on, and draws its tooltip last, over everything else.
TreeView = Object:extend()
TreeView.__class_name = 'TreeView'

-- on_change is called after a node is bought or handed back
function TreeView:init(args)
  args = args or {}
  self.on_change = args.on_change
  self.time = 0
  self.icons = {}
  for name, d in pairs(Prestige.ICON) do self.icons[name] = SvgPath.parse(d) end
  self:reveal()
end

-- A fresh tree is shown: what is held comes up first, then the rest from
-- the middle out.
function TreeView:reveal()
  self.appear = {}
  self.pulse = {}
  self.hovered = nil
  self.toast = nil
  self.start_at = self.time
  for _, node in ipairs(Prestige.NODES) do
    if Prestige.has(node.id) or node.id == Prestige.GATE_NODE then
      self.appear[node.id] = {at = self.time, fade = NODE_FADE}
    else
      local d = math.sqrt(node.x*node.x + node.y*node.y)
      self.appear[node.id] = {at = self.time + 0.1 + d/RIPPLE.reach*SPREAD, fade = NODE_FADE, glow = true}
    end
  end
  self.regions_at = self.time + 0.3
end

-- The most the tree is scaled up, so a small tree in a big pane does not
-- grow huge nodes.
TREE_VIEW_MAX_SCALE = 1.5

-- Where the tree goes, in window pixels; u is the page's own unit (a CSS
-- pixel of the web page). The tree is scaled to fit the rectangle whole (up
-- to TREE_VIEW_MAX_SCALE) and centred in it.
function TreeView:set_rect(x, y, w, h, u)
  local L = self.L or {}
  L.tx, L.ty, L.tw, L.th, L.u = x, y, w, h, u
  L.W, L.H = gw*sx, gh*sy
  L.s = math.min(w/Prestige.VIEW.w, h/Prestige.VIEW.h, TREE_VIEW_MAX_SCALE)
  -- where the tree's own 0, 0 lands: the view's middle goes in the rectangle's
  L.ox = x + w/2 - (Prestige.VIEW.cx or 0)*L.s
  L.oy = y + h/2 - (Prestige.VIEW.cy or 0)*L.s
  self.L = L
  return L
end

function TreeView:node_radius(node)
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
function TreeView:node_alpha(id)
  local a = self.appear[id]
  if not a then return 0 end
  local p = math.max(0, math.min(1, (self.time - a.at) / a.fade))
  return 1 - (1 - p)^2
end

-- a node can be pointed at once it has mostly faded in
function TreeView:node_up(id)
  local a = self.appear[id]
  return a ~= nil and self.time >= a.at + a.fade*0.5
end

-- the two swells of brightness as it comes up
function TreeView:node_glow(id)
  local a = self.appear[id]
  if not a or not a.glow then return 1 end
  local p = (self.time - a.at) / GLOW_TIME
  if p <= 0 or p >= 1 then return 1 end
  return keyframes(GLOW_KEYS, p)
end

function TreeView:say(text)
  self.toast = {text = text, at = self.time}
end

-- ---------------------------------------------------------------- input
-- Moves the clock on and finds the node under the mouse (window pixels).
-- With active false nothing is pointed at. Returns whether what is under
-- the mouse can be clicked.
function TreeView:update(dt, mx, my, active)
  self.time = self.time + dt
  self.mx, self.my = mx, my
  self.hovered = nil
  local L = self.L
  if not active or not L or not mx then return false end
  if mx < L.tx or mx > L.tx + L.tw or my < L.ty or my > L.ty + L.th then return false end
  local tx, ty = (mx - L.ox)/L.s, (my - L.oy)/L.s
  local best
  for _, node in ipairs(Prestige.NODES) do
    if self:node_up(node.id) then
      local d = math.sqrt((tx - node.x)^2 + (ty - node.y)^2)
      -- a little slack round small nodes, in window pixels
      if d <= self:node_radius(node) + 7 + 3/L.s and (not best or d < best) then
        best = d
        self.hovered = node
      end
    end
  end
  return self.hovered ~= nil and (Prestige.has(self.hovered.id) or Prestige.can_buy(self.hovered.id))
end

-- a click: on the node under the mouse, if any. Returns whether it was on one.
function TreeView:click()
  if not self.hovered then return false end
  self:click_node(self.hovered)
  return true
end

function TreeView:changed()
  if self.on_change then self.on_change() end
end

function TreeView:click_node(node)
  local id = node.id
  if Prestige.has(id) then
    if Prestige.refund(id) then
      PrestigeAudio.play('click')
      self.pulse[id] = self.time
      self:changed()
    else
      PrestigeAudio.play('deny')
      self:say(Prestige.kept(id) and 'Always kept' or 'Other nodes hang from it')
    end
    return
  end

  if Prestige.buy(id) then
    PrestigeAudio.play(node.shape == 'bead' and 'node' or 'nodeBig')
    self.pulse[id] = self.time
    self:changed()
    return
  end

  PrestigeAudio.play('deny')
  local why = Prestige.blocked_reason(id)
  if why == 'points' then self:say('No points left')
  elseif why == 'party_full' then self:say('The party is full: ' .. PRESTIGE_MAX_PARTY .. ' units')
  elseif why == 'gated' then self:say(Prestige.NODE[Prestige.GATE_NODE].name .. ' comes first')
  else self:say('Not connected') end
end

-- ---------------------------------------------------------------- what a node says
function TreeView:node_color(node)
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

function TreeView:node_title(node)
  if node.kind == 'gate' then return node.name end
  local unit = Prestige.unit_def(node.unit)
  if node.kind == 'unit' then return unit.name end
  if node.kind == 'boost' then return unit.name .. ' damage' end
  if node.kind == 'perk' then return node.name end
  local set_def = ITEM_SETS[node.set]
  return set_def and set_def.name or node.set
end

function TreeView:node_effect(node)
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

local function points_word(n) return n == 1 and ' point' or ' points' end

-- the tooltip's lines: {text, font kind, size, colour, mark = true for the point mark, rule = true for a line above}
function TreeView:tooltip_lines(node)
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
      table.insert(lines, {text = 'Click to hand back for ' .. node.cost .. points_word(node.cost), kind = 'text', size = 13, color = INK.hot, rule = true})
    else
      table.insert(lines, {text = Prestige.kept(node.id) and 'Always kept' or 'Other nodes hang from it', kind = 'text', size = 13, color = INK.dim, rule = true})
    end
    return lines
  end

  local why = Prestige.blocked_reason(node.id)
  table.insert(lines, {text = node.cost .. points_word(node.cost), kind = 'bold', size = 15, color = why == 'points' and INK.bad or INK.text, mark = true, gap = 2})
  local foot, good
  if not why then foot, good = 'Click to buy', true
  elseif why == 'points' then foot = 'No points left'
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
function TreeView:draw_links()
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

function TreeView:draw_icon(node, x, y, color, a)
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

function TreeView:draw_node(node)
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

function TreeView:draw_start()
  local up = math.max(0, math.min(1, (self.time - self.start_at) / NODE_FADE))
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

-- The tree's black pane and the tree in it, clipped to the rectangle.
function TreeView:draw()
  local L = self.L
  if not L then return end
  local u = L.u
  graphics.rectangle(L.tx + L.tw/2, L.ty + L.th/2, L.tw, L.th, 6*u, 6*u, ink(INK.black, 1))
  graphics.rectangle(L.tx + L.tw/2, L.ty + L.th/2, L.tw, L.th, 6*u, 6*u, ink(INK.tree_line, 1), math.max(1, u))

  love.graphics.setScissor(math.floor(L.tx), math.floor(L.ty), math.ceil(L.tw), math.ceil(L.th))
  graphics.push(0, 0, 0, L.s, L.s)
  graphics.translate(L.ox/L.s, L.oy/L.s)
  self:draw_links()
  self:draw_start()
  for _, node in ipairs(Prestige.NODES) do
    if node ~= self.hovered then self:draw_node(node) end
  end
  if self.hovered then self:draw_node(self.hovered) end
  graphics.pop()

  -- lettering is set at its real size, not scaled up from a small one
  -- each quarter's name
  local shown = math.max(0, math.min(1, (self.time - self.regions_at) / 1.6))
  -- (with one unit there are no quarters to name)
  if shown > 0 and #Prestige.UNITS > 1 then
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

  -- why a click was refused, at the pane's bottom left
  local a = PrestigeUI.toast_alpha(self.toast, self.time)
  if a then
    local f = font('text', 13*u)
    PrestigeUI.toast_box(self.toast.text, L.tx + 10*u, L.ty + L.th - 10*u - (f.h + 14*u), a, u)
  else
    self.toast = nil
  end
  love.graphics.setScissor()
end

-- The tooltip of the node under the mouse, in window pixels, kept on the
-- window. Drawn by the host last.
function TreeView:draw_tooltip()
  local node, L = self.hovered, self.L
  if not node or not L or not self.mx then return end
  local u = L.u
  local pad_x, pad_y, max_w = 13*u, 11*u, 334*u
  local rows = {}
  local w, h = 0, 0
  for _, line in ipairs(self:tooltip_lines(node)) do
    local f = font(line.kind, line.size*u)
    local texts = line.wrap and wrap_to(line.text, f, max_w) or {line.text}
    for i, text in ipairs(texts) do
      local row = {text = text, font = f, color = line.color, mark = line.mark, rule = line.rule and i == 1, gap = (i == 1 and (line.gap or 0) or 0)*u}
      if row.rule then row.gap = 13*u end
      row.w = f:get_text_width(text) + (line.mark and 15*u or 0)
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
    if row.mark then
      PrestigeUI.point_mark(tx + 5*u, cy + row.h/2, 5*u, 1)
      tx = tx + 15*u
    end
    write(row.text, row.font, tx, cy, ink(row.color, 1))
    cy = cy + row.h
  end
end
