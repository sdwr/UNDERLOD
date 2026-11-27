-- A small SVG path reader, enough for the prestige tree's icons (one path
-- each on a 24 by 24 grid, drawn as a line). It turns a path's `d` string
-- into polylines: curves and arcs are flattened.
-- Commands understood: M L H V C S A Z, absolute and relative.

SvgPath = {}

local function tokenize(d)
  local out, i, n = {}, 1, #d
  while i <= n do
    local c = d:sub(i, i)
    if c:match('[%a]') then
      table.insert(out, c)
      i = i + 1
    elseif c:match('[%s,]') then
      i = i + 1
    else
      local s, e = d:find('^[+-]?%d*%.?%d+', i)
      if not s then error('svg path: cannot read "' .. d:sub(i, i + 8) .. '"') end
      table.insert(out, tonumber(d:sub(s, e)))
      i = e + 1
    end
  end
  return out
end

local function cubic(points, x0, y0, x1, y1, x2, y2, x3, y3)
  local steps = 12
  for k = 1, steps do
    local t = k / steps
    local m = 1 - t
    table.insert(points, m*m*m*x0 + 3*m*m*t*x1 + 3*m*t*t*x2 + t*t*t*x3)
    table.insert(points, m*m*m*y0 + 3*m*m*t*y1 + 3*m*t*t*y2 + t*t*t*y3)
  end
end

-- an elliptical arc given the SVG way: by its two ends
local function arc(points, x0, y0, rx, ry, rotation, large, sweep, x1, y1)
  if rx == 0 or ry == 0 or (x0 == x1 and y0 == y1) then
    table.insert(points, x1); table.insert(points, y1)
    return
  end
  rx, ry = math.abs(rx), math.abs(ry)
  local phi = math.rad(rotation)
  local cp, sp = math.cos(phi), math.sin(phi)
  local dx, dy = (x0 - x1) / 2, (y0 - y1) / 2
  local xp, yp = cp*dx + sp*dy, -sp*dx + cp*dy
  local lambda = (xp*xp) / (rx*rx) + (yp*yp) / (ry*ry)
  if lambda > 1 then
    local k = math.sqrt(lambda)
    rx, ry = rx*k, ry*k
  end
  local num = rx*rx*ry*ry - rx*rx*yp*yp - ry*ry*xp*xp
  local den = rx*rx*yp*yp + ry*ry*xp*xp
  local coef = math.sqrt(math.max(0, num / den))
  if large == sweep then coef = -coef end
  local cxp, cyp = coef * rx * yp / ry, -coef * ry * xp / rx
  local cx, cy = cp*cxp - sp*cyp + (x0 + x1) / 2, sp*cxp + cp*cyp + (y0 + y1) / 2
  local function angle(ux, uy, vx, vy)
    local a = math.atan2(vy, vx) - math.atan2(uy, ux)
    return a
  end
  local theta = math.atan2((yp - cyp) / ry, (xp - cxp) / rx)
  local delta = angle((xp - cxp) / rx, (yp - cyp) / ry, (-xp - cxp) / rx, (-yp - cyp) / ry)
  while delta > math.pi * 2 do delta = delta - math.pi * 2 end
  while delta < -math.pi * 2 do delta = delta + math.pi * 2 end
  if sweep == 0 and delta > 0 then delta = delta - 2*math.pi
  elseif sweep == 1 and delta < 0 then delta = delta + 2*math.pi end
  local steps = math.max(2, math.ceil(math.abs(delta) / (math.pi / 12)))
  for k = 1, steps do
    local a = theta + delta * k / steps
    local ex, ey = rx * math.cos(a), ry * math.sin(a)
    table.insert(points, cp*ex - sp*ey + cx)
    table.insert(points, sp*ex + cp*ey + cy)
  end
  points[#points - 1], points[#points] = x1, y1
end

-- Returns a list of subpaths: {points = {x1, y1, x2, y2, ...}, dot = bool}.
-- A closed subpath ends where it began. A subpath too short to see is a dot.
function SvgPath.parse(d)
  local t = tokenize(d)
  local paths, cur = {}, nil
  local x, y, sx, sy = 0, 0, 0, 0
  local last_cx, last_cy
  local i, cmd = 1, nil
  local function num()
    local v = t[i]
    if type(v) ~= 'number' then error('svg path: number expected in "' .. d .. '"') end
    i = i + 1
    return v
  end
  local function start(nx, ny)
    cur = {points = {nx, ny}}
    table.insert(paths, cur)
    x, y, sx, sy = nx, ny, nx, ny
  end
  local function line(nx, ny)
    if not cur then start(x, y) end
    table.insert(cur.points, nx); table.insert(cur.points, ny)
    x, y = nx, ny
  end
  while i <= #t do
    if type(t[i]) == 'string' then cmd = t[i]; i = i + 1 end
    local rel = cmd == cmd:lower()
    local c = cmd:upper()
    local bx, by = rel and x or 0, rel and y or 0
    local curve = false
    if c == 'M' then
      local nx, ny = num() + bx, num() + by
      start(nx, ny)
      cmd = rel and 'l' or 'L'
    elseif c == 'L' then
      local nx, ny = num() + bx, num() + by
      line(nx, ny)
    elseif c == 'H' then
      line(num() + bx, y)
    elseif c == 'V' then
      line(x, num() + by)
    elseif c == 'C' or c == 'S' then
      local x1, y1
      if c == 'C' then x1, y1 = num() + bx, num() + by
      elseif last_cx then x1, y1 = 2*x - last_cx, 2*y - last_cy
      else x1, y1 = x, y end
      local x2, y2 = num() + bx, num() + by
      local x3, y3 = num() + bx, num() + by
      if not cur then start(x, y) end
      cubic(cur.points, x, y, x1, y1, x2, y2, x3, y3)
      x, y = x3, y3
      last_cx, last_cy = x2, y2
      curve = true
    elseif c == 'A' then
      local rx, ry, rot, large, sweep = num(), num(), num(), num(), num()
      local nx, ny = num() + bx, num() + by
      if not cur then start(x, y) end
      arc(cur.points, x, y, rx, ry, rot, large, sweep, nx, ny)
      x, y = nx, ny
    elseif c == 'Z' then
      if cur then
        table.insert(cur.points, sx); table.insert(cur.points, sy)
        x, y = sx, sy
        cur = nil
      end
    else
      error('svg path: command ' .. cmd .. ' is not understood')
    end
    if not curve then last_cx, last_cy = nil, nil end
  end
  for _, p in ipairs(paths) do
    local len = 0
    for k = 3, #p.points, 2 do
      len = len + math.sqrt((p.points[k] - p.points[k - 2])^2 + (p.points[k + 1] - p.points[k - 1])^2)
    end
    if len < 0.2 then p.dot = true end
  end
  return paths
end
