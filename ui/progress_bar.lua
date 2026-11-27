ProgressBar = Object:extend()
ProgressBar.__class_name = 'ProgressBar'
ProgressBar:implement(GameObject)
function ProgressBar:init(args)
  self:init_game_object(args)
  self.shape = Rectangle(self.x, self.y, self.w, self.h)
  self.interact_with_mouse = false
  self.progress = args.progress or 0
  self.max_progress = args.max_progress or 1
  self.number_of_waves = #args.waves_power
  self.waves_power = args.waves_power or {self.max_progress}
  self.bgcolor = args.bgcolor or bg[-1]:clone()

  self.fade_in_duration = args.fade_in_duration or 1
  if self.fade_in then
    self.bgcolor.a = 0
  end
  
  self.segments = {}
  local spacing = 4 -- Spacing between segments in pixels
  local width_minus_spacing = self.shape.w - (self.number_of_waves - 1) * spacing
  local segment_width = width_minus_spacing / self.number_of_waves
  local segment_x = self.x - (self.shape.w / 2) + (segment_width / 2)

  for i = 1, self.number_of_waves do
    self.segments[i] = ProgressBarSegment{
      group = self.group,
      parent = self, segment_index = i, max_segment_index = self.number_of_waves, color = self.color, bgcolor = self.bgcolor, wave_power = self.waves_power[i],
      x = segment_x + (segment_width * (i - 1)) + (spacing * (i - 1)),
      y = self.y,
      w = self.shape.w / self.number_of_waves,
      h = self.shape.h,
      fade_in = self.fade_in,
    }
  end

  self.active_wave = 1
end

function ProgressBar:update(dt)
  self:update_game_object(dt)
  if self.timed then self:update_countdown() end
end

-- A timed bar is the level's countdown (its parent is the arena): it starts
-- full and drains, blinks in the last seconds, and shows the seconds left on
-- its right. On its left: the cores collected this level against the quota
-- that ends it.
PROGRESS_BAR_WARN_SECONDS = 5
CORE_BAR_OFFSET = 9
CORE_BAR_HEIGHT = 4
function ProgressBar:update_countdown()
  local sm = self.parent and self.parent.spawn_manager
  local seg = self.segments[1]
  if not sm or not sm.level_progress or not seg then return end
  if sm.state ~= 'finished' and sm.state ~= 'waiting_for_clear' then
    seg.progress = (1 - sm:level_progress()) * seg.max_progress
  end
  self.time_left = sm.time_left and sm:time_left() or nil
  local counting = sm.state == 'spawning' and self.time_left ~= nil
  self.show_seconds = counting
  if counting and self.time_left <= PROGRESS_BAR_WARN_SECONDS then
    self.warn_color = (math.floor(self.time_left*4) % 2 == 0) and red[0] or nil
  else
    self.warn_color = nil
  end
end

function ProgressBar:begin_fade_in()
  self.t:tween(self.fade_in_duration, self.bgcolor, {a = 1}, math.linear)
  for i = 1, #self.segments do
    self.segments[i]:begin_fade_in(self.fade_in_duration)
  end
end

function ProgressBar:draw()
  local background_padding = 6 -- Add some padding for visual separation
  -- Draw the background for the entire progress bar, offset slightly
  graphics.push(self.x, self.y, 0, self.spring.x, self.spring.y)
    graphics.rectangle(
      self.x, self.y, self.shape.w + background_padding, self.shape.h + background_padding, 
      6, 6, self.bgcolor -- Use a slightly larger corner radius for the background
    )
  graphics.pop()

  if self.timed and self.show_seconds and self.time_left then
    self.label_color = self.label_color or fg[0]:clone()
    local base = self.time_left <= PROGRESS_BAR_WARN_SECONDS and red[0] or fg[0]
    self.label_color.r, self.label_color.g, self.label_color.b = base.r, base.g, base.b
    self.label_color.a = math.min(1, self.bgcolor.a or 1)
    graphics.print_centered(tostring(math.ceil(self.time_left)), pixul_font, self.x + self.shape.w/2 + 16, self.y, 0, 1, 1, nil, nil, self.label_color)

    local sm = self.parent and self.parent.spawn_manager
    if sm and sm.core_quota then
      local have = math.min(self.parent.level_cores or 0, sm.core_quota)
      self.quota_color = self.quota_color or Color(0.78, 0.62, 1, 1)
      self.quota_color.a = self.label_color.a
      -- the core bar, under the countdown: how much of the quota is collected
      local bar_y, bar_h = self.y + CORE_BAR_OFFSET, CORE_BAR_HEIGHT
      self.core_bg = self.core_bg or fg[-10]:clone()
      self.core_bg.a = self.label_color.a
      graphics.rectangle(self.x, bar_y, self.shape.w, bar_h, 2, 2, self.core_bg)
      local share = sm.core_quota > 0 and have / sm.core_quota or 0
      -- eases towards what is collected, so a pickup is seen to land
      self.core_shown = (self.core_shown or 0) + (share - (self.core_shown or 0)) * 0.2
      if self.core_shown > 0.005 then
        local w = self.shape.w * math.min(1, self.core_shown)
        graphics.rectangle(self.x - self.shape.w/2 + w/2, bar_y, w, bar_h, 2, 2, self.quota_color)
      end
      -- right-aligned against the bar's left end, however long it is
      local quota_text = have .. '/' .. sm.core_quota
      local quota_w = pixul_font:get_text_width(quota_text)
      graphics.print_centered(quota_text, pixul_font, self.x - self.shape.w/2 - 8 - quota_w/2, self.y + CORE_BAR_OFFSET, 0, 1, 1, nil, nil, self.quota_color)
    end
  end
end

function ProgressBar:highest_wave_complete()
  for i = 1, self.number_of_waves do
    if self.wave_cumulative_power and #self.wave_cumulative_power >= i then
      if self.progress >= self.wave_cumulative_power[i] then
        return i
      end
    end
  end
  return 0
end

function ProgressBar:increase_with_particles(roundPower, x, y)
  if self.timed then return end
  local seg = self.segments[self.active_wave] or self.segments[#self.segments]
  if not seg then return end
  seg:create_progress_particle(roundPower, x, y)
end

function ProgressBar:complete_wave(wave_index)
  self.segments[wave_index]:complete_wave()
  if self.active_wave <= wave_index then
    self.active_wave = self.active_wave + 1
  end
end

-- Visual celebration when the whole level finishes. Snaps any partially-
-- filled segments to full, pulses the bar's spring, brightens each segment,
-- and bursts a wide spray of particles across the bar.
function ProgressBar:flash_level_complete()
  if self.dead then return end

  -- 1. Make sure every segment shows full.
  for i = 1, #self.segments do
    local seg = self.segments[i]
    if seg and not seg.dead then
      if seg.complete_wave then seg:complete_wave() end
    end
  end

  -- 2. Spring pulse on the bar.
  if self.spring and self.spring.pull then
    self.spring:pull(0.4, 200, 10)
  end

  -- 3. Brighten each segment briefly, then ease back.
  for i = 1, #self.segments do
    local seg = self.segments[i]
    if seg and seg.segment_color then
      local original = {
        r = seg.segment_color.r,
        g = seg.segment_color.g,
        b = seg.segment_color.b,
      }
      seg.segment_color.r = math.min(1, original.r * 1.6)
      seg.segment_color.g = math.min(1, original.g * 1.6)
      seg.segment_color.b = math.min(1, original.b * 1.6)
      self.t:tween(0.6, seg.segment_color, original, math.linear)
      if seg.spring and seg.spring.pull then
        seg.spring:pull(0.3, 200, 10)
      end
    end
  end

  -- 4. Wide spray of particles across every segment.
  for i = 1, #self.segments do
    local seg = self.segments[i]
    if seg then
      local cx, cy = seg.x, seg.y
      for j = 1, 18 do
        HitParticle{
          group = main.current.effects,
          x = cx + random:float(-seg.shape.w / 2, seg.shape.w / 2),
          y = cy,
          color = seg.segment_color or yellow[0],
        }
      end
    end
  end

  -- 5. Audible cue.
  if spawn_mark2 then
    spawn_mark2:play{pitch = random:float(1.0, 1.1), volume = 0.7}
  end
end

function ProgressBar:die()
  self.dead = true
end

ProgressBarSegment = Object:extend()
ProgressBarSegment.__class_name = 'ProgressBarSegment'
ProgressBarSegment:implement(GameObject)
function ProgressBarSegment:init(args)
  self:init_game_object(args)
  self.parent = args.parent
  self.segment_index = args.segment_index
  self.max_segment_index = args.max_segment_index

  self.segment_color = args.segment_color or yellow[-4]:clone()
  self.segment_bgcolor = args.segment_bgcolor or fg[-10]:clone()

  if self.fade_in then
    self.segment_color.a = 0
    self.segment_bgcolor.a = 0
  end

  self.wave_power = args.wave_power or 100
  self.progress = args.progress or 0
  self.max_progress = args.max_progress or self.wave_power

  self.shape = Rectangle(self.x, self.y, self.w, self.h)
  self.interact_with_mouse = false
end

function ProgressBarSegment:begin_fade_in(duration)
  self.t:tween(duration, self.segment_bgcolor, {a = 1}, math.linear)
  self.t:tween(duration, self.segment_color, {a = 1}, math.linear)
end

function ProgressBarSegment:update(dt)
  self:update_game_object(dt)
end

function ProgressBarSegment:draw()
  local progressPct = math.min(self.progress / self.max_progress, 1)
  local width = self.shape.w * progressPct
  local new_center_x = self.x - self.shape.w/2 + width/2
  
  graphics.push(self.x, self.y, 0, self.spring.x, self.spring.y)
    graphics.rectangle(
      self.x, self.y, self.shape.w, self.shape.h, 
      4, 4, self.segment_bgcolor
    )
    -- This rectangle should be a solid block of color
    if progressPct > 0 then
      graphics.rectangle(
        new_center_x, self.y, width, self.shape.h, 
        4, 4, (self.parent and self.parent.warn_color) or self.segment_color
      )
    end
  graphics.pop()
end

function ProgressBarSegment:increase_progress(amount)
  self.progress = self.progress + amount

  if self.progress >= self.max_progress then
    self:complete_wave()
  end

  alert1:play{pitch = random:float(0.95, 1.05), volume = 0.2}

  self:create_particles()
end

function ProgressBarSegment:get_progress_location()
  local progress_location = {x = self.x, y = self.y}
  progress_location.x = progress_location.x - self.shape.w/2 + self.shape.w*self.progress/self.max_progress
  return progress_location
end

function ProgressBarSegment:create_progress_particle(roundPower, x, y)
  -- Progress particles have been disabled; the bar now ticks up immediately on
  -- enemy death instead of waiting for a flying particle to arrive. The
  -- function is kept (and still called from ProgressBar:increase_with_particles)
  -- so the existing call site doesn't need to know about the change.
  self:increase_progress(roundPower)
end

function ProgressBarSegment:complete_wave()
  if self.progress < self.max_progress then
    self.progress = self.max_progress
    self:create_particles()
  end
end

function ProgressBarSegment:create_particles()
  local progress_location = self:get_progress_location()
  for i = 1, 10 do
    HitParticle{group = main.current.effects, x = progress_location.x, y = progress_location.y, color = self.color}
  end
end

function ProgressBarSegment:die()
  self.dead = true
  for i = 1, self.max_segment_index do
    if self.parent.segments[i] then
      self.parent.segments[i]:die()
    end
  end
end
