-- The prestige screen's sounds, ported from smeltworks-idle (js/audio.js).
-- Nothing is loaded from disk: every sound is built from oscillators and
-- filtered noise, the same recipes the web version plays through WebAudio,
-- rendered once into a SoundData and cached.

PrestigeAudio = {}

local RATE = 44100
-- The web version's levels are far below this game's other effects.
PRESTIGE_AUDIO_GAIN = 2.0

-- What the tree's opening music is timed to: black for `dark`, what is held
-- fades in, the ripple starts at `hold` and a second follows `gap` later.
-- (tree_view.lua reads `reach` for its fade-in.)
PRESTIGE_RIPPLE = {spread = 1.5, reach = 560, fade = 1.3, gap = 0.62, dark = 0.5, hold = 3.2}

local TAU = 2 * math.pi

local function wave(kind, ph)
  if kind == 'triangle' then
    if ph < 0.25 then return 4 * ph elseif ph < 0.75 then return 2 - 4 * ph else return 4 * ph - 4 end
  elseif kind == 'square' then
    return ph < 0.5 and 1 or -1
  elseif kind == 'sawtooth' then
    return 2 * ph - 1
  end
  return math.sin(TAU * ph)
end

-- one oscillator with a pitch slide and a decay envelope
local function tone(buf, o)
  local start = math.floor((o.at or 0) * RATE)
  local n = math.floor(o.dur * RATE)
  local vol, atk = o.vol or 0.2, o.atk or 0.005
  local f0, f1 = o.f, o.to and math.max(20, o.to) or nil
  local hold_end = atk + (o.sus or 0)
  local kind = o.type or 'sine'
  local phase = 0
  for i = 0, n - 1 do
    local t = i / RATE
    local freq = f1 and f0 * (f1 / f0) ^ (t / o.dur) or f0
    phase = phase + freq / RATE
    local g
    if t < atk then
      if o.lin then g = 0.0001 + (vol - 0.0001) * t / atk
      else g = 0.0001 * (vol / 0.0001) ^ (t / atk) end
    elseif t < hold_end then
      g = vol
    else
      g = vol * (0.0001 / vol) ^ ((t - hold_end) / math.max(0.0001, o.dur - hold_end))
    end
    local k = start + i + 1
    buf[k] = (buf[k] or 0) + wave(kind, phase % 1) * g
  end
end

-- white noise through a swept band-pass or low-pass filter, decaying
local function noise(buf, o)
  local start = math.floor((o.at or 0) * RATE)
  local n = math.floor(o.dur * RATE)
  local vol = o.vol or 0.2
  local f0, f1 = o.f or 1200, o.to
  local lowpass = o.ft == 'lowpass'
  local q = o.q or 1
  if lowpass then q = 10 ^ (q / 20) end
  local b0, b1, b2, a1, a2 = 0, 0, 0, 0, 0
  local x1, x2, y1, y2 = 0, 0, 0, 0
  for i = 0, n - 1 do
    local t = i / RATE
    if i % 32 == 0 then
      local freq = f1 and f0 * (f1 / f0) ^ (t / o.dur) or f0
      local w0 = TAU * math.min(freq, RATE * 0.45) / RATE
      local cw, alpha = math.cos(w0), math.sin(w0) / (2 * q)
      local a0 = 1 + alpha
      if lowpass then
        b0, b1, b2 = (1 - cw) / 2 / a0, (1 - cw) / a0, (1 - cw) / 2 / a0
      else
        b0, b1, b2 = alpha / a0, 0, -alpha / a0
      end
      a1, a2 = -2 * cw / a0, (1 - alpha) / a0
    end
    local x = math.random() * 2 - 1
    local y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
    x2, x1, y2, y1 = x1, x, y1, y
    local g = vol * (0.0001 / vol) ^ (t / o.dur)
    local k = start + i + 1
    buf[k] = (buf[k] or 0) + y * g
  end
end

local function run_of(buf, freqs, each)
  for i, f in ipairs(freqs) do tone(buf, each(f, i - 1)) end
end

local RECIPES = {}

RECIPES.click = function(b) tone(b, {f = 700, to = 500, dur = 0.035, type = 'triangle', vol = 0.06}) end
RECIPES.deny = function(b) tone(b, {f = 160, to = 110, dur = 0.14, type = 'square', vol = 0.07}) end

-- a node of the tree taken: a bead is a small bright set
RECIPES.node = function(b)
  tone(b, {f = 784, dur = 0.14, type = 'triangle', vol = 0.12})
  tone(b, {f = 1175, dur = 0.2, type = 'sine', vol = 0.08, at = 0.05})
  noise(b, {f = 3200, dur = 0.03, vol = 0.1, q = 1.5})
  tone(b, {f = 160, to = 90, dur = 0.08, type = 'sine', vol = 0.14})
end

-- a hub or a notable rings out
RECIPES.nodeBig = function(b)
  run_of(b, {523, 784, 1047, 1568}, function(f, i) return {f = f, dur = 0.45, type = 'triangle', vol = 0.11, at = i * 0.05} end)
  noise(b, {f = 2600, dur = 0.04, vol = 0.14, q = 1.2})
  tone(b, {f = 110, to = 55, dur = 0.3, type = 'sine', vol = 0.26})
end

-- a level cleared, and a run beginning
RECIPES.level = function(b)
  run_of(b, {523, 659, 784, 1047, 1319}, function(f, i) return {f = f, dur = 0.35, type = 'triangle', vol = 0.14, at = i * 0.08} end)
  tone(b, {f = 131, dur = 0.8, type = 'sine', vol = 0.25})
end

RECIPES.death = function(b)
  run_of(b, {294, 262, 220, 147}, function(f, i) return {f = f, dur = 0.5, type = 'triangle', vol = 0.16, at = i * 0.18} end)
end

-- more of the tree is revealed: a low swell under two rising runs of notes
local function unlock(part)
  return function(b)
    tone(b, {f = 55, to = 82, dur = part == 1 and 1.5 or 2.2, type = 'sine', vol = part == 1 and 0.2 or 0.28})
    noise(b, {f = 900, dur = part == 1 and 0.9 or 1.4, vol = part == 1 and 0.035 or 0.05, q = 0.6})
    local runs = {{196, 294, 392, 587}, {262, 392, 523, 784, 1047}}
    for k, w in ipairs(runs) do
      for i, f in ipairs(w) do
        local skip = k == 2 and (part == 1 or (part == 2 and i == #w))
        if not skip then
          tone(b, {f = f, dur = 0.9, type = 'triangle', vol = 0.09, at = 0.1 + (k - 1) * 0.62 + (i - 1) * 0.11})
        end
      end
    end
  end
end
RECIPES.unlock1 = unlock(1)
RECIPES.unlock2 = unlock(2)
RECIPES.unlock3 = unlock(3)

-- the page opens: a soft chord swells through the dark and the fade and
-- hangs; then two slow rising runs, one as each ripple goes out
local function tree_open(arp)
  return function(b)
    local R = PRESTIGE_RIPPLE
    local lead = 0.25
    for _, c in ipairs({{165, 0.06}, {220, 0.05}, {277.2, 0.035}}) do
      tone(b, {f = c[1], dur = R.hold + 3.15 - R.dark, atk = 1.25, type = 'sine', vol = c[2]})
    end
    if not arp then return end
    noise(b, {f = 500, to = 900, dur = 2.4, vol = 0.012, q = 0.5, ft = 'lowpass', at = R.hold - lead})
    local runs = {{220, 330, 440, 554.4}, {277.2, 440, 554.4, 659.3, 880}}
    for k, w in ipairs(runs) do
      for i, f in ipairs(w) do
        tone(b, {f = f, dur = 1.6, atk = 0.09, type = 'sine', vol = 0.05 - (k - 1) * 0.008, at = R.hold - lead + 0.12 + (k - 1) * R.gap + (i - 1) * 0.17})
      end
    end
  end
end
RECIPES.treeOpen = tree_open(true)
RECIPES.treeOpenQuiet = tree_open(false)

-- Renders a recipe to a plain array of samples in -1..1.
function PrestigeAudio.render(name)
  local recipe = RECIPES[name]
  if not recipe then return nil end
  local buf = {}
  recipe(buf)
  local n = 0
  for k in pairs(buf) do if k > n then n = k end end
  local tanh = math.tanh or function(x) local e = math.exp(2 * x); return (e - 1) / (e + 1) end
  for i = 1, n do buf[i] = tanh((buf[i] or 0) * PRESTIGE_AUDIO_GAIN) end
  return buf, n
end

local cache = {}

local function build(name)
  local buf, n = PrestigeAudio.render(name)
  if not buf or n == 0 then return false end
  local data = love.sound.newSoundData(n, RATE, 16, 1)
  for i = 1, n do data:setSample(i - 1, buf[i]) end
  local source = love.audio.newSource(data, 'static')
  return ripple.newSound(source, {tags = {sfx}})
end

function PrestigeAudio.get(name)
  if cache[name] == nil then
    local ok, sound = pcall(build, name)
    if not ok then print('prestige audio: ' .. name .. ' failed: ' .. tostring(sound)) end
    cache[name] = ok and sound or false
  end
  return cache[name]
end

function PrestigeAudio.play(name, volume)
  local sound = PrestigeAudio.get(name)
  if sound then sound:play{volume = volume or 1, pitch = 1} end
end

-- Builds the short sounds ahead of time so the first click does not hitch.
function PrestigeAudio.warm()
  for _, name in ipairs({'click', 'deny', 'node', 'nodeBig'}) do PrestigeAudio.get(name) end
end
