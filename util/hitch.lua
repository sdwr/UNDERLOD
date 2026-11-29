-- Finds what a stutter is. Run the game with the console (love --console .):
-- whenever a frame of a run takes longer than Hitch.threshold seconds, a
-- line is printed with how long it took and Lua's memory, followed by
-- everything that was marked during it (spawns, saves, drops, pickups,
-- state changes), each with its time from the frame's start.
Hitch = {marks = {}, last = nil, threshold = 0.04}

function Hitch.mark(label)
  if not (love and love.timer) then return end
  local m = Hitch.marks
  m[#m + 1] = {t = love.timer.getTime(), label = label}
  if #m > 60 then table.remove(m, 1) end
end

-- call once a frame; `where` names the caller
function Hitch.frame(where)
  if not (love and love.timer) then return end
  -- functions defined after this file loads are timed from the first frame on
  if not Hitch.late_wrapped then
    Hitch.late_wrapped = true
    Hitch.wrap(_G, 'open_options', 'open_options (building the pause menu)')
    Hitch.wrap(_G, 'close_options', 'close_options')
  end
  local now = love.timer.getTime()
  local last = Hitch.last
  Hitch.last = now
  if not last or now - last <= Hitch.threshold or now - last > 2 then return end
  print(string.format('[hitch] %.0f ms frame in %s, lua memory %.1f MB', (now - last)*1000, where, collectgarbage('count')/1024))
  for _, m in ipairs(Hitch.marks) do
    if m.t >= last - 0.02 then print(string.format('[hitch]    %+5.0f ms  %s', (m.t - last)*1000, m.label)) end
  end
end

-- times a function of a table and marks each call with how long it took
function Hitch.wrap(owner, name, label)
  local original = owner and owner[name]
  if type(original) ~= 'function' then return end
  owner[name] = function(...)
    local t = love.timer.getTime()
    local a, b, c = original(...)
    Hitch.mark(string.format('%s took %.1f ms', label or name, (love.timer.getTime() - t)*1000))
    return a, b, c
  end
end

Hitch.wrap(system, 'save_run', 'system.save_run')
Hitch.wrap(system, 'save_state', 'system.save_state')
Hitch.wrap(system, 'save_stats', 'system.save_stats')
