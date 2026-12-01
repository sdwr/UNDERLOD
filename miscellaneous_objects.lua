Area = Object:extend()
Area.__class_name = 'Area'
Area:implement(GameObject)
function Area:init(args)
  self:init_game_object(args)

  self.damage = get_dmg_value(self.damage)

  self.unit = args.unit
  self.r = args.r or 32
  self.r = Helper.Unit:apply_area_size_multiplier(self.unit, self.r)

  if self.areatype == 'target' then
    if self.target then
      self.x, self.y = self.target.x, self.target.y
    end
  end
  if self.pick_shape == 'circle' then
    local w = 1.2*self.r
    self.shape = Circle(self.x, self.y, w)
  else
    local w = 1.5*self.w
    local h = self.h and 1.5*self.h or 1.5*w
    self.shape = Rectangle(self.x, self.y, w, h, self.r)
  end

  self.damage = get_dmg_value(self.damage)
  self.damage_type = self.damage_type or DAMAGE_TYPE_PHYSICAL
  self.flashFactor = self.damage / 30
  if self.flashFactor == 0 then self.flashFactor = 0.5 end

  self.color = self.color or fg[0]
  self.color_transparent = Color(args.color.r, args.color.g, args.color.b, 0.08)
  self.fill_whole_area = args.fill_whole_area or false

  self.w = 0
  self.hidden = false

  self.is_troop = args.is_troop or false

  self.duration = args.duration or 0.2
  self.current_time = 0

  self.damage_ticks = args.damage_ticks or false
  self.tick_rate = args.tick_rate or 0.1

  if self.tick_immediately then
    self.current_time = self.tick_rate
  end
  
  self.active = true

  if not self.damage_ticks then
    self:try_damage()
  end

  --self.t:tween(0.05, self, {w = args.w}, math.cubic_in_out, function() self.spring:pull(0.15 * self.flashFactor) end)
  self.t:after(self.duration, function()
    self.color = args.color
    self.active = false
    self.t:every_immediate(0.05, function() self.hidden = not self.hidden end, 7, function() self.dead = true end)
  end)
end

function Area:try_damage()

  local targets = {}
  if self.is_troop then
    targets = main.current.main:get_objects_in_shape(self.shape, main.current.enemies)
  else
    targets = main.current.main:get_objects_in_shape(self.shape, main.current.friendlies)
  end

  --healing area
  if self.heal then
    for _, target in ipairs(targets) do
      target:heal(self.heal)
    end

  --root targets
  elseif self.rootDuration then
    for _, target in ipairs(targets) do
      if self:can_hit_with_effect(target, 'rooted') then
        target:root(self.rootDuration, self.unit)
        target:hit(self.damage, self.unit, self.damage_type, true, true)
        self:apply_hit_effect(target)
      end
    end

  elseif self.shockDuration then
    for _, target in ipairs(targets) do
      if self:can_hit_with_effect(target, 'shocked') then
        target:shock(self.unit)
        target:hit(self.damage, self.unit, self.damage_type, true, true)
        self:apply_hit_effect(target)
      end
    end

  --changed stun to flat duration based on enemy type
  elseif self.stunsTargets then
    local stun_chance = self.stunChance or 1
    for _, target in ipairs(targets) do

      if self:can_hit_with_effect(target, 'stunned') then
        if math.random() < stun_chance then
          target:stun()
          target:hit(self.damage, self.unit, self.damage_type, true, true)
          self:apply_hit_effect(target)
        end
      end
    end

  elseif self.chillAmount then
    for _, target in ipairs(targets) do
      if self:can_hit_with_effect(target, 'chilled') then
        target:chill(self.damage, self.unit)
        target:hit(self.damage, self.unit, self.damage_type, true, true)
        self:apply_hit_effect(target)
      end
    end

  elseif self.burnDps then
    for _, target in ipairs(targets) do
      target:burn(self.burnDps, BURN_DURATION, self.unit)
    end
  
  elseif self.knockback_force then
    for _, target in ipairs(targets) do
      local angle = target:angle_from_object(self.unit or self)
      if self:can_hit_with_knockback(target) then
        target:hit(self.damage, self.unit, self.damage_type, true, true)
        target:push(self.knockback_force, angle, nil, self.knockback_duration)
        self:apply_hit_effect(target)
      end
    end
  elseif self.debuff then
    for _, target in ipairs(targets) do
      target:add_buff(self.debuff)
    end
  elseif self.damage > 0 then
    for _, target in ipairs(targets) do
      target:hit(self.damage, self.unit, self.damage_type, true, true)
      self:apply_hit_effect(target)
    end
  end
end

function Area:apply_hit_effect(target)
  HitCircle{group = main.current.effects, x = target.x, y = target.y, rs = 6, color = fg[0], duration = 0.1}
  for i = 1, 1 do HitParticle{group = main.current.effects, x = target.x, y = target.y, color = self.color} end
  for i = 1, 1 do HitParticle{group = main.current.effects, x = target.x, y = target.y, color = target.color} end
  hit2:play{pitch = random:float(0.95, 1.05), volume = 0.35}
end

function Area:can_hit_with_effect(target, effectName)
  if self.only_multi_hit_after_effect_ends then
    if not target:has_buff(effectName) then
      return true
    else
      return false
    end
  else
    return true
  end
end

function Area:can_hit_with_knockback(target)
  -- Knockback is now handled as damage impulse, so always allow
  return true
end

function Area:update(dt)
  self:update_game_object(dt)
  if self.damage_ticks and self.active then
    self:update_ticks(dt)
  end
  if self.unit and self.unit.dead ~= true and self.follow_unit then
    self.x, self.y = self.unit.x, self.unit.y
  end
end

function Area:update_ticks(dt)
  self.current_time = self.current_time + dt
  if self.current_time >= self.tick_rate and self.active 
    and self.damage > 0 then
    self:try_damage()
    self.current_time = 0
  end
end


function Area:draw()
  if self.hidden then return end
  graphics.push(self.x, self.y, self.r, self.spring.x, self.spring.x)

  local w = self.w/2
  local w10 = self.w/10
  local x1, y1 = self.x - w, self.y - w
  local x2, y2 = self.x + w, self.y + w
  local lw = math.remap(w, 32, 256, 2, 4)
  if self.pick_shape == 'circle' then
    if self.fill_whole_area then
      graphics.circle(self.x, self.y, self.r, self.color)
    else
      graphics.circle(self.x, self.y, self.r, self.color_transparent)
      graphics.circle(self.x, self.y, self.r, self.color, 1 * self.flashFactor)
    end
  else
    graphics.polyline(self.color, lw, x1, y1 + w10, x1, y1, x1 + w10, y1)
    graphics.polyline(self.color, lw, x2 - w10, y1, x2, y1, x2, y1 + w10)
    graphics.polyline(self.color, lw, x2 - w10, y2, x2, y2, x2, y2 - w10)
    graphics.polyline(self.color, lw, x1, y2 - w10, x1, y2, x1 + w10, y2)
    if self.fill_whole_area then
      graphics.rectangle((x1+x2)/2, (y1+y2)/2, x2-x1, y2-y1, nil, nil, self.color)
    else
      graphics.rectangle((x1+x2)/2, (y1+y2)/2, x2-x1, y2-y1, nil, nil, self.color_transparent)
      graphics.rectangle((x1+x2)/2, (y1+y2)/2, x2-x1, y2-y1, nil, nil, self.color, 1 * self.flashFactor)
    end
  end
  graphics.pop()
end


DotArea = Object:extend()
DotArea.__class_name = 'DotArea'
DotArea:implement(GameObject)
DotArea:implement(Physics)
function DotArea:init(args)
  self:init_game_object(args)
  self:make_shape()

  self.damage = get_dmg_value(self.damage)

  self.closest_sensor = Circle(self.x, self.y, 128)

  if not self.character or self.character == 'base' then
    self.t:every(0.2, function()
      local targets = {}
      if self.team == 'enemy' then
        targets = main.current.main:get_objects_in_shape(self.shape, main.current.friendlies)
      else
        targets = main.current.main:get_objects_in_shape(self.shape, main.current.enemies)
      end
      for _, target in ipairs(targets) do
        target:hit(self.damage/5, self.parent, self.damage_type, true, true)
        for i = 1, 1 do HitParticle{group = main.current.effects, x = target.x, y = target.y, color = self.color} end
        for i = 1, 1 do HitParticle{group = main.current.effects, x = target.x, y = target.y, color = target.color} end
      end
    end, nil, nil, 'dot')
  
  elseif self.character == 'wizard' then
    self.t:every(0.2, function()
    local enemies = main.current.main:get_objects_in_shape(self.shape, main.current.enemies)
    if #enemies > 0 then self.spring:pull(0.05, 200, 10) end
    for _, enemy in ipairs(enemies) do
      enemy:hit(self.damage/5, self.parent, self.damage_type, true, true)
      enemy:slow(0.8, 1, nil)
      HitCircle{group = main.current.effects, x = enemy.x, y = enemy.y, rs = 6, color = fg[0], duration = 0.1}
      for i = 1, 1 do HitParticle{group = main.current.effects, x = enemy.x, y = enemy.y, color = self.color} end
      for i = 1, 1 do HitParticle{group = main.current.effects, x = enemy.x, y = enemy.y, color = enemy.color} end
    end
    end, nil, nil, 'dot')
end

  self.color = fg[0]
  self.color_transparent = Color(args.color.r, args.color.g, args.color.b, 0.18)
  self.rs = 0
  self.hidden = false
  self.t:tween(0.05, self, {rs = args.rs}, math.cubic_in_out, function() self.spring:pull(0.15) end)
  self.t:after(0.2, function() self.color = args.color end)
  if self.duration and self.duration > 0.5 then
    self.t:after(self.duration - 0.35, function()
      self.t:every_immediate(0.05, function() self.hidden = not self.hidden end, 7, function() self.dead = true end)
    end)
  end

  self.vr = 0
  self.dvr = random:float(-math.pi/4, math.pi/4)

  if self.void_rift then
    self.dvr = random:table{random:float(-4*math.pi, -2*math.pi), random:float(2*math.pi, 4*math.pi)}
  end
end

function DotArea:make_shape()
  if self.area_type == 'circle' or not self.area_type then
    self.shape = Circle(self.x, self.y, self.rs)
  elseif self.area_type == 'triangle' then
    self.shape = Polygon(self.caster:make_triangle_from_origin(math.pi / 4, self.rs))
    self.shape:move_to(((self.shape.x2 - self.shape.x1) / 2) + self.shape.x1, ((self.shape.y2 - self.shape.y1) / 2) + self.shape.y1)
    self.x, self.y = self.shape.x, self.shape.y
  else
    error('dot area shape type ' .. self.area_type .. ' not found')
  end
end


function DotArea:update(dt)
  self:update_game_object(dt)

  if self.caster and self.follows_caster then
    self:make_shape()
  end

  self.t:set_every_multiplier('dot', (main.current.chronomancer_dot or 1))
  self.vr = self.vr + self.dvr*dt

  if self.parent then
    if (self.character == 'plague_doctor' and self.level == 3 and not self.plague_doctor_unmovable) or self.character == 'cryomancer' or self.character == 'pyromancer' then
      self.x, self.y = self.parent.x, self.parent.y
      self.shape:move_to(self.x, self.y)
    end
  end

  if self.character == 'witch' then
    self.x, self.y = self.x + self.v*math.cos(self.r)*dt, self.y + self.v*math.sin(self.r)*dt
    if self.x >= main.current.x2 - self.shape.rs/2 or self.x <= main.current.x1 + self.shape.rs/2 then
      self.r = math.pi - self.r
    end
    if self.y >= main.current.y2 - self.shape.rs/2 or self.y <= main.current.y1 + self.shape.rs/2 then
      self.r = 2*math.pi - self.r
    end
    self.shape:move_to(self.x, self.y)
  end
end


function DotArea:draw()
  if self.hidden then return end

  --graphics.push(self.x, self.y, 0, self.spring.x, self.spring.x)
    -- graphics.circle(self.x, self.y, self.shape.rs + random:float(-1, 1), self.color, 2)
    if self.area_type == 'circle' or not self.area_type then
      graphics.circle(self.x, self.y, self.shape.rs, self.color_transparent)
    elseif self.area_type == 'triangle' then
      graphics.polygon(self.shape.vertices, self.color_transparent)
    else
      error('dot area shape ' .. self.area_type .. 'not found')
    end
    --local lw = math.remap(self.shape.rs, 32, 256, 2, 4)
    --for i = 1, 4 do graphics.arc('open', self.x, self.y, self.shape.rs, (i-1)*math.pi/2 + math.pi/4 - math.pi/8, (i-1)*math.pi/2 + math.pi/4 + math.pi/8, self.color, lw) end
  --graphics.pop()
end


function DotArea:scale(v)
  self.shape = Circle(self.x, self.y, (v or 1)*self.rs)
end



--leave as reference for future items
ForceArea = Object:extend()
ForceArea.__class_name = 'ForceArea'
ForceArea:implement(GameObject)
ForceArea:implement(Physics)
function ForceArea:init(args)
  self:init_game_object(args)
  self.shape = Circle(self.x, self.y, self.rs)
  
  self.color = fg[0]
  self.color_transparent = Color(args.color.r, args.color.g, args.color.b, 0.08)
  self.rs = 0
  self.hidden = false
  self.t:tween(0.05, self, {rs = args.rs}, math.cubic_in_out, function() self.spring:pull(0.15) end)
  self.t:after(0.2, function() self.color = args.color end)

  self.vr = 0
  self.dvr = random:table{random:float(-6*math.pi, -4*math.pi), random:float(4*math.pi, 6*math.pi)}

  if self.character == 'psykino' then
    elementor1:play{pitch = random:float(0.9, 1.1), volume = 0.5}
    self.t:tween(2, self, {dvr = 0}, math.linear)

    self.t:during(2, function()
      local enemies = main.current.main:get_objects_in_shape(self.shape, main.current.enemies)
      local t = self.t:get_during_elapsed_time('psykino')
      for _, enemy in ipairs(enemies) do
        enemy:apply_steering_force(600*(1-t), enemy:point_to_angle(self.x, self.y))
      end
    end, nil, 'psykino')
    self.t:after(2 - 0.35, function()
      self.t:every_immediate(0.05, function() self.hidden = not self.hidden end, 7, function() self.dead = true end)
      if self.level == 3 then
        elementor1:play{pitch = random:float(0.9, 1.1), volume = 0.5}
        local enemies = main.current.main:get_objects_in_shape(self.shape, main.current.enemies)
        for _, enemy in ipairs(enemies) do
          enemy:hit(4*self.parent.dmg, self.parent, self.damage_type, true, true)
          enemy:push(50*(self.knockback_m or 1), self:angle_to_object(enemy))
        end
      end
    end)

  elseif self.character == 'gravity_field' then
    elementor1:play{pitch = random:float(0.9, 1.1), volume = 0.4}
    self.t:tween(1, self, {dvr = 0}, math.linear)

    self.t:during(1, function()
      local enemies = main.current.main:get_objects_in_shape(self.shape, main.current.enemies)
      local t = self.t:get_during_elapsed_time('gravity_field')
      for _, enemy in ipairs(enemies) do
        enemy:apply_steering_force(400*(1-t), enemy:point_to_angle(self.x, self.y))
      end
    end, nil, 'gravity_field')
    self.t:after(1 - 0.35, function()
      self.t:every_immediate(0.05, function() self.hidden = not self.hidden end, 7, function() self.dead = true end)
    end)
  end
end


function ForceArea:update(dt)
  self:update_game_object(dt)
  self.vr = self.vr + self.dvr*dt
end


function ForceArea:draw()
  if self.hidden then return end

  graphics.push(self.x, self.y, self.r + self.vr, self.spring.x, self.spring.x)
    graphics.circle(self.x, self.y, self.shape.rs, self.color_transparent)
    local lw = math.remap(self.shape.rs, 32, 256, 2, 4)
    for i = 1, 4 do graphics.arc('open', self.x, self.y, self.shape.rs, (i-1)*math.pi/2 + math.pi/4 - math.pi/8, (i-1)*math.pi/2 + math.pi/4 + math.pi/8, self.color, lw) end
  graphics.pop()
end

--leave as reference for future items
ForceField = Object:extend()
ForceField.__class_name = 'ForceField'
ForceField:implement(GameObject)
ForceField:implement(Physics)
function ForceField:init(args)
  self:init_game_object(args)
  self:set_as_circle((self.parent and self.parent.magnify and (self.parent.magnify == 1 and 14) or (self.parent.magnify == 2 and 17) or (self.parent.magnify == 3 and 20)) or 12, 'static', 'force_field')
  self.hfx:add('hit', 1)
  
  self.color = fg[0]
  self.color_transparent = Color(yellow[0].r, yellow[0].g, yellow[0].b, 0.08)
  self.rs = 0
  self.hidden = false
  self.t:tween(0.05, self, {rs = args.rs}, math.cubic_in_out, function() self.spring:pull(0.15) end)
  self.t:after(0.2, function() self.color = yellow[0] end)

  self.t:after(6, function()
    self.t:every_immediate(0.05, function() self.hidden = not self.hidden end, 7, function() self.dead = true end)
    dot1:play{pitch = random:float(0.95, 1.05), volume = 0.5}
  end)
end


function ForceField:update(dt)
  self:update_game_object(dt)
  if not self.parent then self.dead = true; return end
  if self.parent and self.parent.dead then self.dead = true; return end
  self:set_position(self.parent.x, self.parent.y)
end


function ForceField:draw()
  if self.hidden then return end
  graphics.push(self.x, self.y, 0, self.spring.x*self.hfx.hit.x, self.spring.x*self.hfx.hit.x)
    graphics.circle(self.x, self.y, self.shape.rs, self.hfx.hit.f and fg[0] or self.color, 2)
    graphics.circle(self.x, self.y, self.shape.rs, self.hfx.hit.f and fg_transparent[0] or self.color_transparent)
  graphics.pop()
end


function ForceField:on_collision_enter(other, contact)
  local x, y = contact:getPositions()
  if table.any(main.current.enemies, function(v) return other:is(v) end) then
    other:push(random:float(15, 20)*(self.parent.knockback_m or 1), self.parent:angle_to_object(other))
    other:hit(0)
    HitCircle{group = main.current.effects, x = x, y = y, rs = 6, color = fg[0], duration = 0.1}
    for i = 1, 2 do HitParticle{group = main.current.effects, x = x, y = y, color = self.color} end
    for i = 1, 2 do HitParticle{group = main.current.effects, x = x, y = y, color = other.color} end
    self.hfx:use('hit', 0.2)
    dot1:play{pitch = random:float(0.95, 1.05), volume = 0.3}
  end
end

BreatheFire = Object:extend()
BreatheFire.__class_name = 'BreatheFire'
BreatheFire:implement(GameObject)
BreatheFire:implement(Physics)
function BreatheFire:init(args)
  self:init_game_object(args)
  if not self.group.world then self.dead = true; return end

  self.damage = get_dmg_value(self.damage)


  self.currentTime = 0
  self.dot_area = DotArea{follows_caster = true, area_type = 'triangle', team = self.team,
    group = main.current.effects, x = self.x, y = self.y, rs = self.rs, caster = self.parent, parent = self, damage = self.damage, duration = self.duration,
    color = self.color}
  Helper.Unit:set_state(self.parent, unit_states['channeling'])
  pyro1:play{volume=0.9}
end

function BreatheFire:update(dt)
  if not self.parent or self.parent.dead then self.dead = true end
  self.currentTime = self.currentTime + dt
  if self.currentTime > self.duration then
    self:recover()
  end
end

function BreatheFire:recover()
  Helper.Unit:set_state(self.parent, unit_states['idle'])
  self.dead = true
end

function BreatheFire:draw()
  --happens in dotArea
end


Charge = Object:extend()
Charge.__class_name = 'Charge'
Charge:implement(GameObject)
Charge:implement(Physics)
function Charge:init(args)
  self:init_game_object(args)
  self.currentTime = 0

  self.state = "charging"

  Helper.Unit:set_state(self.parent, unit_states['frozen'])

  orb1:play({volume = 0.9})

  self.chargeDamage = self.damage or 20
  self.chargeDistance = self.chargeDistance or 100
  self.chargeSpeed = self.chargeSpeed or 200

  self.chargeTime = self.chargeTime or 1
  self.chargeDuration = self.chargeDuration or 0.5
  self.recoveryTime = self.recoveryTime or 1.5

  self.color = self.color or red[0]
  self.transparency = self.transparency or 0.2
  self.lineWidth = self.lineWidth or 8

  self.destX = self.x
  self.destY = self.y
end

function Charge:update(dt)
  if self.parent and self.parent.dead then self.dead = true; return end
  self:update_game_object(dt)
  self.currentTime = self.currentTime + dt

  if self.state == 'charging' and self.currentTime > self.chargeTime then
    self:charge()
  elseif self.state == 'mid_charge' then
    local timeRemaining = self.chargeTime - self.currentTime
    self.parent:move_towards_point(self.destX, self.destY, self.chargeSpeed, timeRemaining)
    if timeRemaining < 0 then
      self:recover()
    end
  elseif self.state == 'recovering' and self.currentTime > self.recoveryTime then
    if self.parent and self.parent.state == 'frozen' then self.parent.state = 'normal' end
    self.dead = true
  end
end

function Charge:charge()
  self.currentTime = 0
  self.state = "mid_charge"
  usurer1:play{pitch = random:float(0.95, 1.05), volume = 1.7}
  

  --try seek_point or move_towrads_point
  --need to launch the unit forward here
  --don't really know how collisions work with this
  --can maybe set the unit to a kinematic body and then apply a force to it
end

function Charge:recover()
  self.currentTime = 0
  self.state = "recovering"
end

function Charge:draw()
  --just targets whichever direction the unit is facing
  if self.state == 'charging' then
    local lengthPerc = math.min(self.currentTime / self.chargeTime, 1)
    local length = self.chargeDistance * lengthPerc
    self.destX = self.x + length * math.cos(self.parent.r)
    self.destY = self.y + length * math.sin(self.parent.r)
    local color = self.color:clone()
    color.a = self.transparency
    graphics.line(self.x, self.y, self.destX, self.destY, self.color, self.lineWidth)
  end
end
Stomp = Object:extend()
Stomp.__class_name = 'Stomp'
Stomp:implement(GameObject)
Stomp:implement(Physics)

function Stomp:init(args)
    self:init_game_object(args)
    self.attack_sensor = Circle(self.x, self.y, self.rs)
    self.currentTime = 0
    self.knockback = self.knockback or false
    self.draw_under_units = true
    self.damage = get_dmg_value(self.damage)
    self.cancel_on_death = self.cancel_on_death

    self.state = "charging"
    self.visual_phase = "charging" -- charging, impact

    if self.target then
      self.x = self.target.x + math.random(-self.target_offset or 0, self.target_offset or 0)
      self.y = self.target.y + math.random(-self.target_offset or 0, self.target_offset or 0)
    end

    self.sound_volume = self.sound_volume or 0.5
    orb1:play({volume = self.sound_volume})

    -- Main effect colors
    self.color = (self.color or red[0]):clone()
    self.color.a = 0.5
    self.white_color = fg[0]:clone()
    self.white_color.a = 0.8
    self.impact_color = yellow[0]:clone()
    self.impact_color.a = 0.5

    -- Ground gradient colors: a soft pool over the full impact area plus an
    -- edge-weighted fill that grows with charge progress.
    self.pool_inner = self.color:clone(); self.pool_inner.a = 0.26
    self.pool_outer = self.color:clone(); self.pool_outer.a = 0.03
    self.fill_inner = self.color:clone(); self.fill_inner.a = 0.12
    self.fill_outer = self.color:clone(); self.fill_outer.a = 0.34
    self.flash_color = fg[0]:clone()

    -- Properties for the charging animation
    self.current_color = self.color:clone()
    self.circle_thickness = 4
    self.inner_radius = 0 -- Starts as a filled circle
    self.outer_radius = self.attack_sensor.rs

    -- Property for the impact animation
    self.impact_radius = 0

    self.recoveryTime = (self.chargeTime or 1) + 0.25
    local total_time = self.chargeTime or 1

    -- Timing for each phase of the charging animation
    local phase1_end = total_time * 0.2  -- Time to transition from filled to open circle
    local phase2_end = total_time * 0.6  -- Time to transition to white and thick
    local phase3_end = total_time * 1.0  -- Time to transition back to original color

    self.show_inner_circle = true

    -- ===================================================================
    -- REVISED Animation Sequence using Tweens
    -- ===================================================================

    -- Constants for the ring thickness
    local NORMAL_THICKNESS = 2
    local THICKENED_THICKNESS = 4
    -- Calculate the radius change needed for even thickening
    local THICKNESS_CHANGE_HALF = (THICKENED_THICKNESS - NORMAL_THICKNESS) / 2

    -- 1. Starts as a filled circle. Tween to an open circle with NORMAL_THICKNESS.
    self.t:tween(phase1_end, self, {inner_radius = self.attack_sensor.rs - NORMAL_THICKNESS}, math.linear)

    -- 2. After the first phase, tween to THICKENED_THICKNESS and white color.
    -- To thicken evenly, expand the outer radius and shrink the inner radius.
    self.t:after(phase1_end, function()
        self.t:tween(phase2_end - phase1_end, self, {outer_radius = self.attack_sensor.rs + THICKNESS_CHANGE_HALF, inner_radius = self.attack_sensor.rs - NORMAL_THICKNESS - THICKNESS_CHANGE_HALF}, math.linear)
        -- Also tween the color to white.
        self.t:tween(phase2_end - phase1_end, self.current_color, {r = self.white_color.r, g = self.white_color.g, b = self.white_color.b}, math.linear)
    end)

    -- 3. After the second phase, tween back to NORMAL_THICKNESS and the original color.
    self.t:after(phase2_end, function()
        self.t:tween(phase3_end - phase2_end, self, {outer_radius = self.attack_sensor.rs, inner_radius = self.attack_sensor.rs - NORMAL_THICKNESS}, math.linear)
        self.t:tween(phase3_end - phase2_end, self.current_color, {r = self.color.r, g = self.color.g, b = self.color.b}, math.linear)
    end)

    -- Schedule the main actions
    self.t:after(total_time, function() self:stomp() end)
    self.t:after(self.recoveryTime, function() self:recover() end)
end

function Stomp:update(dt)
    if self.unit and self.unit.dead and self.cancel_on_death then self.dead = true; return end
    self:update_game_object(dt)
    self.attack_sensor:move_to(self.x, self.y)
    self.currentTime = self.currentTime + dt
end

function Stomp:stomp()
    if not self or self.dead then return end
    self.state = "recovering"
    self.visual_phase = "impact"

    self.current_color = self.color:clone()
    self.current_color.a = 0.3

    earth2:play{pitch = self.impact_pitch or random:float(0.95, 1.05), volume = self.sound_volume}
    
    -- 5. On impact, start the expanding yellow circle animation.
    self.t:tween(0.2, self, {impact_radius = self.attack_sensor.rs}, math.linear)

    local targets = {}
    if self.team == 'enemy' then
        targets = main.current.main:get_objects_in_shape(self.attack_sensor, main.current.friendlies)
    else
        targets = main.current.main:get_objects_in_shape(self.attack_sensor, main.current.enemies)
    end

    if #targets > 0 then self.spring:pull(0.05, 200, 10) end
    for _, target in ipairs(targets) do
        if self.knockback then
            local angle = target:angle_to_object(self) + math.pi
            target:push(LAUNCH_PUSH_FORCE_BOSS, angle)
        else
            target:slow(0.3, 1, nil)
        end
        target:hit(self.damage, self.unit, self.damage_type, true, false)
        HitCircle{group = main.current.effects, x = target.x, y = target.y, rs = 6, color = fg[0], duration = 0.1}
        for i = 1, 1 do HitParticle{group = main.current.effects, x = target.x, y = target.y, color = self.color} end
        for i = 1, 1 do HitParticle{group = main.current.effects, x = target.x, y = target.y, color = target.color} end
    end
end

function Stomp:recover()
    if self then self.dead = true end
    if self.parent and self.parent.state == 'frozen' then self.parent.state = 'normal' end
end

-- Ground layer: drawn by the arena's ground-effect pass so the telegraph sits
-- under units.
function Stomp:draw_ground()
    graphics.push(self.x, self.y, self.r + (self.vr or 0), self.spring.x, self.spring.x)

    if self.visual_phase == "charging" then
        local rs = self.attack_sensor.rs
        local pulse = 1 + 0.03*math.sin(8*self.currentTime)
        -- Soft pool over the full impact area.
        graphics.gradient_circle(self.x, self.y, rs*pulse, self.pool_inner, self.pool_outer)

        -- Edge-weighted fill growing with charge progress so the expanding
        -- boundary reads as a countdown.
        local progress = math.min(self.currentTime/(self.chargeTime or 1), 1)
        graphics.gradient_circle(self.x, self.y, rs*progress, self.fill_inner, self.fill_outer)

        -- Rim: soft glow halo around the ring, brightening as the charge
        -- completes. current_color and the radii are driven by the charge tweens.
        local rim_r = (self.outer_radius + self.inner_radius)/2
        local glow_w = 4 + 2*progress
        local glow_edge = self.current_color:clone(); glow_edge.a = 0
        local glow_peak = self.current_color:clone(); glow_peak.a = 0.08 + 0.14*progress
        graphics.gradient_annulus(self.x, self.y, math.max(rim_r - glow_w, 0), rim_r, glow_edge, glow_peak)
        graphics.gradient_annulus(self.x, self.y, rim_r, rim_r + glow_w, glow_peak, glow_edge)

        -- Crisp core ring.
        local thickness = math.max(self.outer_radius - self.inner_radius, 1)
        graphics.circle(self.x, self.y, rim_r, self.current_color, thickness)

        -- Slow rotating dashes for a hint of motion.
        local spin = self.currentTime*(0.8 + 1.0*progress)
        local dash_color = self.white_color:clone()
        dash_color.a = 0.15 + 0.2*progress
        for i = 0, 2 do
          local a0 = spin + i*(2*math.pi/3)
          graphics.arc('open', self.x, self.y, rim_r, a0, a0 + 0.45, dash_color, 2)
        end

    elseif self.visual_phase == "impact" then
        -- Bright ground flash that fades as the impact ring expands.
        local n = 1 - math.min(self.impact_radius/self.attack_sensor.rs, 1)
        local flash_inner = self.flash_color:clone(); flash_inner.a = 0.25 + 0.4*n
        local flash_outer = self.flash_color:clone(); flash_outer.a = 0
        graphics.gradient_circle(self.x, self.y, self.attack_sensor.rs, flash_inner, flash_outer)

        -- White rim burst that fades with the flash.
        local rim_edge = self.flash_color:clone(); rim_edge.a = 0
        local rim_peak = self.flash_color:clone(); rim_peak.a = 0.35*n
        graphics.gradient_annulus(self.x, self.y, self.attack_sensor.rs - 6, self.attack_sensor.rs, rim_edge, rim_peak)
    end

    graphics.pop()
end

function Stomp:draw()
    if self.hidden then return end
    -- Only the knockback shockwave ring draws over units; the telegraph and
    -- impact flash live in draw_ground.
    if self.visual_phase == "impact" and self.knockback then
        graphics.push(self.x, self.y, self.r + (self.vr or 0), self.spring.x, self.spring.x)
        graphics.circle(self.x, self.y, self.impact_radius, self.impact_color, 4)
        graphics.pop()
    end
end



MortarShell = Stomp:extend()
MortarShell.__class_name = 'MortarShell'

-- How a shell looks and sounds, by its shell_style. 'rock' (Stompy's
-- boulder) is drawn by its own branch below and has no entry; a style here
-- gives:
--   size        radius of the round (px); also its shadow's
--   dark, core  how much darker its body and lighter its core are than
--               shell_color (0 to 1)
--   trail       length (px) of the streak behind it along its path
--   spin        radians a second of the notch on its rim
--   ring, sparks  the impact: a ring of this radius in its colour, and
--               this many particles
--   volume, impact_pitch  its sounds: the warning's and landing's volume
--               (Stomp's sound_volume) and the landing thud's pitch
MORTAR_SHELL_STYLES = {
  -- the mortar enemy's round: small, dark, a bright core and a short streak
  -- flight: seconds in the air, in place of the caller's; warn_from: the
  -- share of the flight gone before the landing circle shows (it then fills
  -- over what is left: about a second)
  round = {size = 2.5, dark = 0.55, core = 0.35, trail = 7, spin = 14,
    ring = 9, sparks = 4, volume = 0.25, impact_pitch = 1.6,
    flight = 2.4, warn_from = 0.55},
}

function MortarShell:init(args)
  self.source_x, self.source_y = args.source_x, args.source_y
  self.shell_color = (args.shell_color or (args.shell_style == 'rock' and grey[0]) or orange[0]):clone()
  self.shadow_color = black[0]:clone()
  self.shadow_color.a = 0.3
  local style = MORTAR_SHELL_STYLES[args.shell_style]
  if style then
    self.style = style
    if style.flight then args.chargeTime = style.flight end
    args.sound_volume = args.sound_volume or style.volume
    args.impact_pitch = args.impact_pitch or style.impact_pitch
    self.round_dark = self.shell_color:clone()
    self.round_core = self.shell_color:clone()
    for _, channel in ipairs({'r', 'g', 'b'}) do
      self.round_dark[channel] = self.round_dark[channel] * (1 - style.dark)
      self.round_core[channel] = math.min(1, self.round_core[channel] + style.core)
    end
    self.round_trail = self.shell_color:clone()
    self.round_trail.a = 0.6
  end
  MortarShell.super.init(self, args)
  if self.shell_style == 'rock' then
    self.rock_size = random:float(5, 7)
    self.rock_rotation = random:float(0, 2 * math.pi)
    self.rock_spin = random:float(1.5, 3)
    self.rock_highlight = self.shell_color:clone()
    self.rock_shade = self.shell_color:clone()
    for _, channel in ipairs({'r', 'g', 'b'}) do
      self.rock_highlight[channel] = math.min(1, self.rock_highlight[channel] + 0.16)
      self.rock_shade[channel] = math.max(0, self.rock_shade[channel] - 0.14)
    end
  end
  local dx, dy = self.x - self.source_x, self.y - self.source_y
  self.arc_height = math.min(65, math.max(24, math.sqrt(dx*dx + dy*dy) * 0.3))
  self.z_index = 2
end

function MortarShell:flight_position()
  local progress = math.min(self.currentTime / self.chargeTime, 1)
  local dx, dy = self.x - self.source_x, self.y - self.source_y
  local ground_x = self.source_x + dx * progress
  local ground_y = self.source_y + dy * progress
  local height = 4 * self.arc_height * progress * (1 - progress)
  local angle = math.atan2(dy - 4 * self.arc_height * (1 - 2 * progress), dx)
  return ground_x, ground_y, height, angle
end

function MortarShell:draw_ground()
  local warn_from = self.style and self.style.warn_from
  if warn_from and self.visual_phase == 'charging' then
    -- the landing circle shows only for the last part of the flight, filling
    -- from empty over that part
    local time, charge = self.currentTime, self.chargeTime
    local hidden = charge * warn_from
    if time >= hidden then
      self.currentTime, self.chargeTime = time - hidden, charge - hidden
      MortarShell.super.draw_ground(self)
      self.currentTime, self.chargeTime = time, charge
    end
  else
    MortarShell.super.draw_ground(self)
  end
  if self.visual_phase ~= 'charging' then return end
  local x, y, height = self:flight_position()
  local scale = 1 - 0.35 * height / self.arc_height
  graphics.push(x, y, 0, scale, scale * 0.5)
  graphics.circle(x, y, self.rock_size or (self.style and self.style.size + 1) or 4, self.shadow_color)
  graphics.pop()
end

-- a styled shell's landing: Stomp's hit, then a small ring and a few sparks
-- in its colour
function MortarShell:stomp()
  MortarShell.super.stomp(self)
  local style = self.style
  if not style or self.dead then return end
  HitCircle{group = main.current.effects, x = self.x, y = self.y, rs = style.ring, color = self.shell_color, duration = 0.15}
  for _ = 1, style.sparks do
    HitParticle{group = main.current.effects, x = self.x, y = self.y, color = self.round_core}
  end
end

function MortarShell:draw()
  if self.hidden then return end
  if self.visual_phase ~= 'charging' then
    MortarShell.super.draw(self)
    return
  end
  -- in flight: drawn at window resolution when on (vfx/vfx.lua Full_Res);
  -- the landing circle and the shadow stay on the ground pass
  if Full_Res and Full_Res(self, 'draw', 'full_res_projectiles') then return end
  local x, ground_y, height, angle = self:flight_position()
  local y = ground_y - height
  if self.shell_style == 'rock' then
    local size = self.rock_size
    graphics.push(x, y, self.rock_rotation + self.rock_spin * self.currentTime, size, size)
    graphics.polygon({x-1,y-0.3, x-0.55,y-0.9, x+0.35,y-1,
      x+0.95,y-0.35, x+0.7,y+0.65, x-0.1,y+1, x-0.85,y+0.5}, self.shell_color)
    graphics.polygon({x-1,y-0.3, x-0.55,y-0.9, x+0.35,y-1,
      x+0.15,y-0.15, x-0.5,y+0.2}, self.rock_highlight)
    graphics.polygon({x+0.15,y-0.15, x+0.95,y-0.35, x+0.7,y+0.65,
      x-0.1,y+1}, self.rock_shade)
    graphics.pop()
    return
  end
  local style = self.style
  if style then
    -- the round: a streak back along its path, a dark body, a bright core
    -- and a notch on the rim that spins
    local size = style.size
    local tx, ty = x - math.cos(angle) * style.trail, y - math.sin(angle) * style.trail
    graphics.line(tx, ty, x, y, self.round_trail, size)
    graphics.circle(x, y, size, self.round_dark)
    graphics.circle(x, y, size * 0.45, self.round_core)
    local spin = style.spin * self.currentTime
    graphics.circle(x + math.cos(spin) * size * 0.75, y + math.sin(spin) * size * 0.75, size * 0.3, self.round_core)
    return
  end
  graphics.push(x, y, angle)
  graphics.polygon({x+4,y, x+2,y+2, x-3,y+2, x-3,y-2, x+2,y-2}, self.shell_color)
  graphics.line(x+1, y-1, x+2, y, fg[0], 1)
  graphics.pop()
end

-- One-shot ground impact flash: bright gradient pool + rim burst that fade out
-- over duration, with an optional expanding shockwave ring (impact_ring) drawn
-- over units. For spells whose object dies the moment they deal damage (e.g.
-- Stomp_Spell), so the hit still leaves a visible mark.
GroundFlash = Object:extend()
GroundFlash.__class_name = 'GroundFlash'
GroundFlash:implement(GameObject)
function GroundFlash:init(args)
  self:init_game_object(args)
  self.rs = self.rs or 40
  self.duration = self.duration or 0.3
  self.elapsed = 0
  self.color = (self.color or fg[0]):clone()
  self.ring_color = (self.ring_color or yellow[0]):clone()
end

function GroundFlash:update(dt)
  self:update_game_object(dt)
  self.elapsed = self.elapsed + dt
  if self.elapsed >= self.duration then self.dead = true end
end

function GroundFlash:draw_ground()
  local n = 1 - math.min(self.elapsed/self.duration, 1)
  local inner = self.color:clone(); inner.a = 0.5*n
  local outer = self.color:clone(); outer.a = 0
  graphics.gradient_circle(self.x, self.y, self.rs, inner, outer)
  local rim_peak = self.color:clone(); rim_peak.a = 0.35*n
  graphics.gradient_annulus(self.x, self.y, self.rs - 6, self.rs, outer, rim_peak)
end

function GroundFlash:draw()
  if not self.impact_ring then return end
  local n = 1 - math.min(self.elapsed/self.duration, 1)
  local ring_color = self.ring_color:clone()
  ring_color.a = 0.7*n
  graphics.circle(self.x, self.y, self.rs*(1 - n), ring_color, 3)
end


Mortar = Object:extend()
Mortar.__class_name = 'Mortar'
Mortar:implement(GameObject)
Mortar:implement(Physics)
function Mortar:init(args)
  self:init_game_object(args)

  self.damage = get_dmg_value(self.damage)

  self.state = "charging"

  Helper.Unit:set_state(self.parent, unit_states['frozen'])

  local fire_speed = 0.70
  self.t:after(fire_speed, function() self:fire() end)
  self.t:after(fire_speed * 2, function() self:fire() end)
  self.t:after(fire_speed * 3, function() self:fire() end)
  self.t:after(fire_speed * 3 + 1.1, function() self:recover() end)

end

function Mortar:update(dt)
  self:update_game_object(dt)
  if self.parent and self.parent.dead then self.dead = true end
end

function Mortar:fire()
  cannoneer1:play{pitch = random:float(0.95, 1.05), volume = 0.9}
  Stomp{group = main.current.main, unit = self.unit, team = self.team, x = self.target.x + math.random(-10, 10), y = self.target.y + math.random(-10, 10), rs = self.rs, color = self.color, damage = self.damage, level = self.level, parent = self}
end

function Mortar:recover()
  if self then self.dead = true else return end
  if self.parent then self.parent.state = 'normal' end
end

function Mortar:draw()
end


--might keep if new laser is too tricky
Laser = Object:extend()
Laser.__class_name = 'Laser'
Laser:implement(GameObject)
function Laser:init(args)
  self:init_game_object(args)
  self.damage_troops = args.damage_troops or true
  self.pre_color = args.pre_color or red[0]
  self.color = blue[0]
  self.w = 4
  self.initial_rotation = args.initial_rotation or 0

  self.x = self.parent.x or args.x or 0
  self.y = self.parent.y or args.y or 0

  self.shape = Rectangle(self.x, self.y, self.w, 500, self:get_rotation())

  self.dps = args.dps or 10
  self.tick = args.tick or 0.1

  self.startup_duration = args.startup_duration or 0.1
  self.pre_duration = args.pre_duration or 0.5
  self.duration = args.duration or 1

  self.charge_sound = nil
  self.fire_sound = nil

  self.t:after(self.startup_duration, function() self:startup() end)
  self.t:after(self.startup_duration + self.pre_duration, function() self:fire() end)
  self.t:after(self.startup_duration + self.pre_duration + self.duration, function() self:die() end)
end

function Laser:get_rotation()
  return self.parent.r + self.initial_rotation
end

function Laser:startup()
  self.state = 'pre'
  -- play warmup sound
  self.charge_sound = laser_charging:play{pitch = random:float(0.8, 1.2), volume = 0.5}
end

function Laser:fire()
  self.state = 'firing'
  self:stopSound()
  self.fire_sound = shoot1:play{pitch = random:float(0.8, 1.2), volume = 0.5}
  self.t:every(self.tick, function() self:try_damage() end)
end

function Laser:stopSound()
  if self.charge_sound then self.charge_sound:stop() end
  if self.fire_sound then self.fire_sound:stop() end
end

function Laser:try_damage()
  local target_classes = self.damage_troops and main.current.friendlies or main.current.enemies
  local targets = main.current.main:get_objects_in_shape(self.shape, target_classes)
  for _, target in ipairs(targets) do
    target:hit(self.dps * self.tick, self.parent, self.damage_type, true, true)
  end

end

function Laser:update(dt)
  self:update_game_object(dt)
  if not self.parent or self.parent.dead then self:die(); return end
  --location follows the parent
  self.x = self.parent.x
  self.y = self.parent.y
  self.r = self:get_rotation()
end

function Laser:draw()
  graphics.push(self.x, self.y, self.r, self.spring.x, self.spring.x)
  if self.state == 'pre' then
    graphics.rectangle(0, 0, self.shape.w, self.shape.h, 2, 2, self.pre_color)
  elseif self.state == 'firing' then
    graphics.rectangle(0, 0, 1.5*self.shape.w, self.shape.h, 2, 2, self.color)
  end
  graphics.pop()
end

function Laser:die()
  self:stopSound()
  self.dead = true
  self.t:destroy()
end

Vanish = Object:extend()
Vanish.__class_name = 'Vanish'
Vanish:implement(GameObject)
Vanish:implement(Physics)
function Vanish:init(args)
  self:init_game_object(args)
  self.currentTime = 0

  self.state = "charging"

  Helper.Unit:set_state(self.parent, unit_states['frozen'])

  self.invulnTime = 0.25
  self.vanishTime = 0.5
  illusion1:play{pitch = random:float(0.8, 1.2), volume = 0.5}
  self.t:after(self.invulnTime, function() self.parent.invulnerable = true end)
  self.t:after(self.vanishTime, function() self:teleport() end)

end

function Vanish:update(dt)
  if self.parent and self.parent.dead then self.dead = true; return end
  self:update_game_object(dt)
  self.x = self.parent.x
  self.y = self.parent.y
  self.currentTime = self.currentTime + dt
  self.parent.alpha = 1 - math.max(self.currentTime / self.vanishTime, 1)
end

function Vanish:teleport()
  illusion1:play{pitch = random:float(0.8, 1.2), volume = 0.5}
  self.state = "over"
  Helper.Unit:set_state(self.parent, unit_states['idle'])
  self.parent.invulnerable = false
  self.parent.alpha = 1
  self.parent:set_position(self.target.x - 5, self.target.y)
  self.parent:set_velocity(0, 0)
  
  self.t:after(1.5, function() self.dead = true end)
end

function Vanish:draw()
  if self.state == 'charging' then
    graphics.push(self.x, self.y, self.r + (self.vr or 0), self.spring.x, self.spring.x)
      -- graphics.circle(self.x, self.y, self.shape.rs + random:float(-1, 1), self.color, 2)
      graphics.circle(self.x, self.y, math.min((self.currentTime / self.vanishTime), 1) * (self.parent.shape.w / 2 ), white_transparent)
    graphics.pop()

  elseif self.state == 'over' then
  end
end

TroopDeathAnimation = Object:extend()
TroopDeathAnimation.__class_name = 'TroopDeathAnimation'
TroopDeathAnimation:implement(GameObject)

function TroopDeathAnimation:init(args)
  self:init_game_object(args)
  
  -- Animation properties
  self.duration = 0.5
  self.elapsed = 0
  
  -- Beam properties
  self.max_width = 20  -- Maximum width of the wider beam
  self.inner_width_ratio = 0.4  -- Inner beam is 40% of outer beam width
  self.height = 120  -- Height of the beam
  
  -- Colors (white semi-transparent)
  self.outer_color = white[0]:clone()
  self.outer_color.a = 0.3
  self.inner_color = white[0]:clone()
  self.inner_color.a = 0.6
  
  -- Position (centered on the troop's death location)
  self.x = args.x or 0
  self.y = args.y or 0
end

function TroopDeathAnimation:update(dt)
  self:update_game_object(dt)
  
  self.elapsed = self.elapsed + dt
  
  -- Die when animation is complete
  if self.elapsed >= self.duration then
    self.dead = true
  end
end

function TroopDeathAnimation:draw()
  -- Calculate current width based on elapsed time
  local progress = self.elapsed / self.duration
  local current_width = self.max_width * progress
  local current_inner_width = current_width * self.inner_width_ratio
  
  -- Calculate alpha fade out in the last 0.2 seconds
  local alpha_multiplier = 1.0
  if progress > 0.8 then
    alpha_multiplier = 1.0 - ((progress - 0.8) / 0.2)
  end

  local outer_color = self.outer_color:clone()
  outer_color.a = outer_color.a * alpha_multiplier
  local inner_color = self.inner_color:clone()
  inner_color.a = inner_color.a * alpha_multiplier
  
  -- Draw outer beam (wider, more transparent)
  graphics.rectangle(self.x, self.y - self.height/2, current_width, self.height, nil, nil, outer_color)
  graphics.rectangle(self.x, self.y - self.height/2, current_inner_width, self.height, nil, nil, inner_color)
end

EnemyDeathAnimation = Object:extend()
EnemyDeathAnimation.__class_name = 'EnemyDeathAnimation'
EnemyDeathAnimation:implement(GameObject)

function EnemyDeathAnimation:init(args)
  self:init_game_object(args)
  
  -- Store reference to the enemy unit
  self.enemy = args.enemy

  -- Animation propertie
  self.duration = 1.5
  if self.enemy.class == 'boss' then
    self.duration = 2.5
  elseif self.enemy.class == 'miniboss' then
    self.duration = 2.0
  elseif self.enemy.class == 'special_enemy' then
    self.duration = 1.5
  elseif self.enemy.class == 'normal_enemy' then
    self.duration = 1.0
  else
    self.duration = 1.0
  end

  self.elapsed = 0
  
  
  -- Create a specific death animation instance
  self.death_animation = DrawAnimations.create_normalized_animation(self.enemy, 'death', self.duration)
  self.death_anim_set = self.enemy.spritesheet and self.enemy.spritesheet['death']
  
  -- Calculate and store the base scale (works even if enemy is GCed)
  self.base_scale_x, self.base_scale_y = DrawAnimations.calculate_enemy_scale(self.enemy)
  
  -- Position where the enemy died
  self.x = args.x or 0
  self.y = args.y or 0
  
  -- Death animation specific properties
  self.fade_start_time = 0.8  -- Start fading at 80% of duration
  
  -- Particle effects
  self.particle_timer = 0
  self.particle_interval = 0.1
end

function EnemyDeathAnimation:update(dt)
  self:update_game_object(dt)
  
  self.elapsed = self.elapsed + dt
  
  -- Update the death animation if it exists
  if self.death_animation then
    self.death_animation:update(dt)
  end
  
  -- Spawn particles in the first 30% of the animation
  if self.elapsed <= self.duration * 0.3 then
    self.particle_timer = self.particle_timer + dt
    if self.particle_timer >= self.particle_interval then
      self.particle_timer = 0
      -- Spawn small particles around the animation
      for i = 1, random:int(1, 3) do
        local angle = random:float(0, math.pi * 2)
        local distance = random:float(5, 15)
        local px = self.x + math.cos(angle) * distance
        local py = self.y + math.sin(angle) * distance
        HitParticle{group = main.current.effects, x = px, y = py, color = self.enemy.color or fg[0]}
      end
    end
  end
  
  -- Die when animation is complete
  if self.elapsed >= self.duration then
    self.dead = true
  end
end

function EnemyDeathAnimation:draw()
  -- Calculate alpha fade from 1.0 to 0.3 over the entire duration
  local fade_progress = self.elapsed / self.duration
  local alpha = 1.0 - (fade_progress * 0.7)  -- Goes from 1.0 to 0.3
  
  -- Try to draw the death animation using the helper function
  if self.death_animation and self.death_anim_set then
    -- Create a temporary anim_set with the normalized animation
    local temp_anim_set = {self.death_animation, self.death_anim_set[2]}
    
    local animation_success = DrawAnimations.draw_death_animation(
      self.enemy,
      temp_anim_set,
      self.x, 
      self.y, 
      0,  -- rotation
      1.0, -- scale (no additional scaling)
      alpha
    )
    
    if animation_success then
      return
    end
  end
  
  -- -- Fallback to simple colored circle if no spritesheet available
  -- local color = self.enemy.color or fg[0]
  -- local fallback_color = color:clone()
  -- fallback_color.a = alpha
  
  -- graphics.push(self.x, self.y, 0, 1, 1)
  --   graphics.circle(self.x, self.y, self.enemy.shape.w / 2, fallback_color)
  -- graphics.pop()
end

RallyCircle = Object:extend()
RallyCircle.__class_name = 'RallyCircle'
RallyCircle:implement(GameObject)
function RallyCircle:init(args)
  self:init_game_object(args)
  
  self.rs = 8
  self.speed = 0.5

  
  self.duration = RALLY_DURATION
  self.current_duration = 0
  
  self.time_started = Helper.Time.time
  self.color = self.color or yellow[0]
end

function RallyCircle:update(dt)
  self:update_game_object(dt)
  self.current_duration = Helper.Time.time - self.time_started
  if self.current_duration > self.duration then 
    --only clear unit state if the rally expires naturally
    --if something else kills this object, they will have to clear the state themselves
    if self.team then
      self.team:clear_rally_point()
    else
      self:die() 
    end
  end
  self.current_rs = self.current_duration * self.speed
end

function RallyCircle:draw()
  if not self.hidden then
    graphics.push(self.x, self.y)
    local radii = self:findRadiuses()
    for _, radius in ipairs(radii) do
      graphics.circle(self.x, self.y, radius, self.color, 1)
    end
    
    graphics.pop()
  end
end

--draw 2 circles with sizes based on current_rs, which will move over time
function RallyCircle:findRadiuses()
  local initial_size = self.rs
  local final_size = 1
  local size_diff = initial_size - final_size
  
  local radii = {}
  for i = 1, 2 do
    local starting_size = i * (initial_size / 2)
    local circle_size = starting_size - (self.current_duration * size_diff * self.speed)
    while circle_size < 1 do
      circle_size = circle_size + (initial_size - 1)
    end
    table.insert(radii, circle_size)
  end

  return radii
end

function RallyCircle:die()
  self.dead = true
end

-- ====================================================================
-- CustomCursor Class
-- A custom cursor effect that changes when the left mouse button is held down.
-- ====================================================================

-- ====================================================================
-- CustomCursor Class
-- A custom cursor effect that changes when the left mouse button is held down.
-- Version 2: Uses a pointer/arrow shape instead of a circle.
-- ====================================================================

-- ====================================================================
-- CustomCursor Class
-- A custom cursor effect that changes when the left mouse button is held down.
-- Version 3: Corrected to draw all elements at absolute positions.
-- ====================================================================

CustomCursor = Object:extend()
CustomCursor.__class_name = 'CustomCursor'
CustomCursor:implement(GameObject)

function CustomCursor:init(args)
    args.group = main.cursorGroup
    self:init_game_object(args)
    
    -- Define cursor mode: 'simple' for menus/buy screen, 'animated' for arena
    self.mode = args.mode or 'simple'
    
    -- Define the cursor's appearance and animations
    self.idle_pulse_radius = 3
    self.pull_pulse_radius = 5
    
    self.idle_pulse_speed = 1.5
    self.pull_pulse_speed = 4
    
    self.ring_spin_speed = 3

    self.pointer_scale = 0.5
    
    -- Colors (assuming yellow[0] is your base yellow color)
    self.base_color = yellow[0]:clone()
    self.pulse_color = yellow[0]:clone()
    self.ring_color = yellow[0]:clone()

    self.outline_color = black[0]:clone()
    self.outline_color.a = 0.9

    -- Timers for animations, driven by the game clock for smoothness
    self.pulse_timer = 0
    self.ring_angle = 0
end

function CustomCursor:update(dt)
    self:update_game_object(dt)

    -- Update cursor position to follow the mouse
    local mouse_x, mouse_y = love.mouse.getPosition()
    mouse_x = mouse_x / sx
    mouse_y = mouse_y / sx
    self.x = mouse_x
    self.y = mouse_y
    
    -- Update animation timers
    self.pulse_timer = self.pulse_timer + dt
    self.ring_angle = (self.ring_angle + dt * self.ring_spin_speed) % (2 * math.pi)

    -- The cursor is always active and doesn't die
    self.dead = false
end

function CustomCursor:draw()
    if self.mode == 'simple' then
        self:draw_simple_mode()
    else
        -- Check if the left mouse button is being held down OR space is held
        if input['m1'].down then
            self:draw_pull_state()
        else
            self:draw_idle_state()
        end
    end
end

function CustomCursor:draw_pointer_shape(x, y, scale)
  scale = scale or 1
  local angle = -math.pi / 4 -- -45 degrees for a standard top-left pointing cursor

  -- Define shape dimensions based on scale
  local head_height = 14 * scale
  local head_width = 14 * scale
  local tail_width = 4 * scale
  local tail_height = 10 * scale

  -- Use push/translate/rotate to handle all transformations
  graphics.push(x, y)
      graphics.translate(x, y)
      graphics.rotate(angle)
      
      -- We draw all shapes relative to the new (0,0) origin.

      -- Draw Outline first (slightly larger shapes in black)
      -- Outline for head (triangle)
      local outline_triangle_points = {0, -head_height/2, -head_width/2, head_height/2, head_width/2, head_height/2}
      graphics.polygon(outline_triangle_points, self.outline_color)
      -- Outline for tail (rectangle)
      graphics.rectangle(0, head_height/2 + tail_height/2, tail_width + 2, tail_height + 2, 0, 0,self.outline_color)

      -- Draw Fill on top
      -- Fill for head (triangle)
      local inner_triangle_points = {0, (-head_height/2)+1, (-head_width/2)+1, (head_height/2)-1, (head_width/2)-1, (head_height/2)-1}
      graphics.polygon(inner_triangle_points, self.base_color)
      -- Fill for tail (rectangle)
      graphics.rectangle(0, head_height/2 + tail_height/2, tail_width, tail_height, 0, 0, self.base_color)

  graphics.pop()
end

function CustomCursor:draw_simple_mode()
    -- Simple pointer cursor for menus
    self:draw_pointer_shape(self.x, self.y, self.pointer_scale)
end

function CustomCursor:draw_idle_state()
    -- --- Idle Pulse Effect ---
    --scales between 0 and 0.25
    local pulse_alpha_effect = (math.sin(self.pulse_timer * self.idle_pulse_speed) + 1) / 8
    local pulse_radius_offset = pulse_alpha_effect * 6
    self.pulse_color.a = 0.6 + pulse_alpha_effect
    graphics.circle(self.x, self.y, self.idle_pulse_radius + pulse_radius_offset, self.pulse_color)

    -- --- Main Idle Cursor ---
    --self:draw_pointer_shape(self.x, self.y, self.pointer_scale)
end

function CustomCursor:draw_pull_state()
    -- --- Pulling Pulse Effect ---
    local pulse_alpha = (math.sin(self.pulse_timer * self.pull_pulse_speed) + 1) / 2
    local pulse_radius_offset = pulse_alpha * 4
    self.pulse_color.a = (1 - pulse_alpha) * 0.7
    graphics.circle(self.x, self.y, self.pull_pulse_radius + pulse_radius_offset, self.pulse_color)
    
    -- --- Spinning Vortex Ring ---
    local ring_radius = self.pull_pulse_radius * 1.6
    self.ring_color.a = 0.8
    
    -- Use a standard push/translate/rotate/pop block for the spinning effect
    graphics.push(self.x, self.y)
        -- Move the coordinate system's origin to the cursor's position
        graphics.translate(self.x, self.y)
        -- Rotate the entire coordinate system
        graphics.rotate(self.ring_angle)
        -- Draw the arcs at the new origin (0,0)
        graphics.arc('open', 0, 0, ring_radius, 0, 2.09, self.ring_color, 2)
        graphics.arc('open', 0, 0, ring_radius, math.pi, math.pi + 2.09, self.ring_color, 2)
    graphics.pop()

    -- --- Main Pulling Cursor ---
    -- Draw the pointer shape slightly larger to indicate power
    --self:draw_pointer_shape(self.x, self.y, self.pointer_scale)
end

function CustomCursor:die()
    self.dead = true
end




Corpse = Object:extend()
Corpse.__class_name = 'Corpse'
Corpse:implement(GameObject)
Corpse:implement(Physics)
function Corpse:init(args)
  self:init_game_object(args)
  self:set_as_rectangle(1,1, "static", "ghost")
  self:set_restitution(0.5)
  self.dug_up = false

  self.t:after(30, function() self.dead = true end)
end

function Corpse:kill()
  self.dug_up = true
  self.dead = true
end

function Corpse:update(dt)
  self:update_game_object(dt)
end

function Corpse:draw()
  graphics.push(self.x, self.y, self.r)
    graphics.rectangle(self.x, self.y, 4, 4, nil, nil, black[0])
  graphics.pop()
end

-- Create a debug line object that can be added to effects group
DebugLine = Object:extend()
DebugLine.__class_name = 'DebugLine'
DebugLine:implement(GameObject)

function DebugLine:init(args)
  self:init_game_object(args)
  self.x1 = args.x1 or self.x
  self.y1 = args.y1 or self.y
  self.x2 = args.x2 or self.x
  self.y2 = args.y2 or self.y
  self.color = args.color or yellow[0]
  self.line_width = args.line_width or 2
  self.duration = args.duration or 1 -- How long the line should last
  
  -- Auto-remove after duration
  if self.duration > 0 then
    self.t:after(self.duration, function() self.dead = true end)
  end
end

function DebugLine:update(dt)
  self:update_game_object(dt)
  -- Update line positions if needed
  if self.update_func then
    self:update_func(dt)
  end
end

function DebugLine:draw()
  graphics.push(self.x1, self.y1, 0, 1, 1)
    graphics.line(self.x1, self.y1, self.x2, self.y2, self.color, self.line_width)
  graphics.pop()
end


Critter = Unit:extend()
Critter:implement(GameObject)
Critter:implement(Physics)
function Critter:init(args)
  self.faction = 'friendly'
  self.class = 'enemy_critter'
  
  self:init_game_object(args)
  if tostring(self.x) == tostring(0/0) or tostring(self.y) == tostring(0/0) then self.dead = true; return end
  self:init_unit()
  Helper.Unit:add_custom_variables_to_unit(self)
  Set_Enemy_Shape(self, 'critter')
  self:set_restitution(0.5)

  self.attack_sensor = Circle(self.x, self.y, 25)

  self.color = args.color or white[0]
  self:calculate_stats(true)
  self:set_as_steerable(self.v, 400, math.pi, 1)

  self.dmg_type = args.dmg_type or DAMAGE_TYPE_PHYSICAL

  self.t:cooldown(attack_speeds['fast'], function() return self.target and self:distance_to_object(self.target) < self.attack_sensor.rs end, 
  function() self:attack() end, nil, nil, "attack")

end

function Critter:update(dt)
  Critter.super.update(self, dt)

  if self.being_pushed then
    local v = math.length(self:get_velocity())
    if v < 50 then
      self.being_pushed = false
      self.steering_enabled = true
      self:set_damping(0)
      self:set_angular_damping(0)
    end
  else
    if not self.target then self.target = random:table(self.group:get_objects_by_classes(main.current.enemies)) end
    if self.target and self.target.dead then self.target = random:table(self.group:get_objects_by_classes(main.current.enemies)) end
    if not self.target or self:distance_to_object(self.target) < self.attack_sensor.rs then
      self:set_velocity(0,0)
      self:rotate_towards_velocity(1)
      self:steering_separate(8, {Critter})
    elseif self.target then
      self:seek_point(self.target.x, self.target.y)
      self:rotate_towards_velocity(1)
      self:steering_separate(8, {Critter})
    end
  end
  self.r = self:get_angle()

  self.attack_sensor:move_to(self.x, self.y)
end


function Critter:draw()
  if not self.hfx.hit then return end
  graphics.push(self.x, self.y, self.r, self.hfx.hit.x, self.hfx.hit.x)
    graphics.rectangle(self.x, self.y, self.shape.w, self.shape.h, 2, 2, self.hfx.hit.f and fg[0] or self.color)
  graphics.pop()
end

function Critter:attack()
  if self.target and not self.target.dead then
    swordsman1:play{pitch = random:float(0.9, 1.1), volume = 0.5}
    self.target:hit(self.dmg, self, self.dmg_type, true, false)
  end
end


function Critter:hit(damage, from, damageType, playHitEffects, cannotProcOnHit)
  -- Use the indirect hit function (current behavior)
  Helper.Damage:indirect_hit(self, damage, from, damageType, playHitEffects)
end

function Critter:push(f, r, push_invulnerable, duration)
  -- Apply damage impulse instead of state change
  Helper.Unit:apply_knockback(self, f, r, duration or KNOCKBACK_DURATION_ENEMY, push_invulnerable)
  
  self.push_force = f
  self.being_pushed = true
end


function Critter:die(x, y, r, n)
  Critter.super.die(self)
  if self.parent and self.parent.summons then
    self.parent.summons = self.parent.summons - 1 end
  if self.dead then return end
  x = x or self.x
  y = y or self.y
  n = n or random:int(2, 3)
  for i = 1, n do HitParticle{group = main.current.effects, x = x, y = y, r = random:float(0, 2*math.pi), color = self.color} end
  HitCircle{group = main.current.effects, x = x, y = y}:scale_down()
  self.dead = true
  _G[random:table{'enemy_die1', 'enemy_die2'}]:play{pitch = random:float(0.9, 1.1), volume = 0.25}
  critter2:play{pitch = random:float(0.95, 1.05), volume = 0.2}
end


function Critter:on_collision_enter(other, contact)
  local x, y = contact:getPositions()

  if other:is(Wall) then
    self.hfx:use('hit', 0.15, 200, 10, 0.1)
    self:bounce(contact:getNormal())
  elseif table.any(main.current.enemies, function(v) return other:is(v) end) then
    
    player_hit1:play{pitch = random:float(0.95, 1.05), volume = 1.95}
    
    local push_force_reduction = 0.13
    local duration = KNOCKBACK_DURATION_ENEMY
    local push_force = LAUNCH_PUSH_FORCE_ENEMY * push_force_reduction
    local dmg = 10
    if other.class == 'boss' then
      duration = KNOCKBACK_DURATION_BOSS
      push_force = LAUNCH_PUSH_FORCE_BOSS * push_force_reduction
      dmg = 20
    end
    self:push(push_force, self:angle_to_object(other) + math.pi, nil, duration)
    --delay the damage to avoid box2d lock
    self.t:after(0, function()
      if self and not self.dead then
        self:hit(dmg, other, nil, true, false)
      end
    end)
  end
end


function Critter:on_trigger_enter(other, contact)
  --[[if other:is(Enemy) then
    critter2:play{pitch = random:float(0.65, 0.85), volume = 0.1}
    self:hit(1)
    other:hit(self.dmg, self)
  end]]--
end

-- =================================================================================
-- FriendlyTurret (Garrison set)
-- A stationary friendly unit that shoots the nearest enemy and can be destroyed
-- by enemy attacks/collisions. Spawned and capped by Proc_Turret. Registered in
-- friendly_classes (units.lua) so enemies target/hit it via the standard pipeline.
-- is_troop is left false so it doesn't trigger troop-only hit/death time-slows;
-- its projectiles are flagged is_troop=true explicitly so they hit enemies.
-- =================================================================================
-- Draws its target during the floor pass so the target renders beneath troops
-- and enemies (which live in / on top of the main group). The target keeps its
-- physics + update in main but is flagged hidden there so it isn't drawn twice.
TurretUnderlay = Object:extend()
TurretUnderlay.__class_name = 'TurretUnderlay'
TurretUnderlay:implement(GameObject)
function TurretUnderlay:init(args)
  self:init_game_object(args)
  self.target = args.target
end
function TurretUnderlay:update(dt)
  self:update_game_object(dt)
  if not self.target or self.target.dead then self.dead = true end
end
function TurretUnderlay:draw()
  if self.target and not self.target.dead then self.target:draw() end
end

FriendlyTurret = Unit:extend()
FriendlyTurret:implement(GameObject)
FriendlyTurret:implement(Physics)
function FriendlyTurret:init(args)
  self.faction = 'friendly'
  self.is_troop = false
  self.class = 'friendly_turret'

  self:init_game_object(args)
  if tostring(self.x) == tostring(0/0) or tostring(self.y) == tostring(0/0) then self.dead = true; return end

  self.size = args.size or 12
  self.level = args.level or 1
  self.color = args.color or brown[0]

  -- Combat stats set directly (turrets don't use items/perks/calculate_stats).
  self.max_hp = args.hp or TURRET_HP
  self.hp = self.max_hp
  self.baseline_hp = self.max_hp
  self.dmg = args.damage or TURRET_DAMAGE
  self.attack_range = args.range or TURRET_RANGE
  self.attack_cooldown = args.attack_cooldown or TURRET_ATTACK_COOLDOWN
  self.projectile_speed = args.projectile_speed or TURRET_PROJECTILE_SPEED
  self.dmg_type = DAMAGE_TYPE_PHYSICAL

  -- Minimal unit state needed by the shared damage pipeline / draw.
  self.state = unit_states['idle']
  self.buffs = {}
  self.toggles = {}
  self.shielded = 0
  self.crit_chance = 0
  self.crit_mult = BASE_CRIT_MULT
  self.def = 0
  self.stun_cooldown = 0
  self.hfx:add('hit', 1)

  -- The turret lives in main.current.friendlies, so the engine's per-frame
  -- unit loops (state functions, hitbox points, target flags) run on it. This
  -- sets up state_change/always_run functions, points, death_function, etc.
  -- The default 'idle' always-run is a no-op, so the static turret stays put.
  Helper.Unit:add_custom_variables_to_unit(self)

  -- Empty proc/callback lists so onGotHit/onDeath callbacks don't index nil.
  _set_unit_item_config(self)

  -- Static body: holds position but still collides with enemies.
  self:set_as_rectangle(self.size, self.size, 'static', 'troop')

  self.hp_bar = HPBar{group = main.current.effects, parent = self}

  -- Render beneath troops and enemies: stay in main for physics/update but draw
  -- during the floor pass via a proxy so units stand in front of the turret.
  self.hidden = true
  self.underlay = TurretUnderlay{group = main.current.floor, target = self}

  self.attack_sensor = Circle(self.x, self.y, self.attack_range)
  self.attack_timer = math.random() * self.attack_cooldown

  self.total_damage_dealt = 0
  self.kills = 0
  self.time_alive = 0
end

function FriendlyTurret:update(dt)
  -- Bail before super.update: a replaced turret has self.dead set and its
  -- hp_bar nil'd, and Unit:update calls hide_hp() which would index it.
  if self.dead then return end
  FriendlyTurret.super.update(self, dt)
  self.attack_sensor:move_to(self.x, self.y)

  -- Find the nearest enemy once per frame; use it for both aiming and firing.
  local target = self:get_nearest_enemy()
  if target then
    self.aim_angle = math.atan2(target.y - self.y, target.x - self.x)
  end

  self.attack_timer = self.attack_timer - dt
  if self.attack_timer <= 0 and target then
    self:shoot(target)
    self.attack_timer = self.attack_cooldown
  end
end

function FriendlyTurret:get_nearest_enemy()
  local candidates = main.current.main:get_objects_in_shape(self.attack_sensor, main.current.enemies)
  local best, best_d
  for _, e in ipairs(candidates) do
    if e and not e.dead then
      local d = self:distance_to_object(e)
      if not best_d or d < best_d then best, best_d = e, d end
    end
  end
  return best
end

function FriendlyTurret:shoot(target)
  ArrowProjectile{
    group = main.current.main,
    unit = self,
    target = target,
    damage = self.dmg,
    is_troop = true,
    speed = self.projectile_speed,
    color = self.color,
  }
end

function FriendlyTurret:hit(damage, from, damageType, playHitEffects, cannotProcOnHit)
  Helper.Damage:indirect_hit(self, damage, from, damageType, playHitEffects)
end

-- Turrets are bolted down: ignore all knockback so the static body is never
-- handed a velocity impulse.
function FriendlyTurret:push(f, r, push_invulnerable, duration)
end

-- Take contact damage when an enemy rams the turret (the friendly's own
-- collision handler is what applies enemy contact damage in this engine).
function FriendlyTurret:on_collision_enter(other, contact)
  if table.any(main.current.enemies, function(v) return other:is(v) end) then
    local dmg = REGULAR_PUSH_DAMAGE
    if other:is(Boss) then
      dmg = BOSS_PUSH_DAMAGE
    elseif other.class == 'special_enemy' then
      dmg = SPECIAL_PUSH_DAMAGE
    end
    -- Delay the hit to avoid mutating the box2d world during a contact callback.
    self.t:after(0, function()
      if self and not self.dead then
        self:hit(dmg, other, nil, true, false)
      end
    end)
  end
end

function FriendlyTurret:draw()
  local hit_f = self.hfx.hit and self.hfx.hit.f
  local sx = (self.hfx.hit and self.hfx.hit.x) or 1
  local body = hit_f and fg[0] or self.color
  local a = self.aim_angle or -math.pi / 2
  local s = self.size

  graphics.push(self.x, self.y, 0, sx, sx)
    -- Barrel: rotates around the turret centre to point at the current target.
    graphics.push(self.x, self.y, a)
      graphics.rectangle(self.x + s * 0.46, self.y, s * 0.6, s * 0.3, 1, 1, body)
    graphics.pop()

    -- Round base with a dark rim.
    graphics.circle(self.x, self.y, s * 0.46, body)
    graphics.circle(self.x, self.y, s * 0.46, fg[-4], 1)

    -- Glowing core.
    graphics.circle(self.x, self.y, s * 0.2, hit_f and fg[0] or yellow[5])
  graphics.pop()
end

function FriendlyTurret:die()
  if self.dead then return end
  self.dead = true
  if self.hp_bar then self.hp_bar.dead = true; self.hp_bar = nil end
  for i = 1, random:int(3, 4) do
    HitParticle{group = main.current.effects, x = self.x, y = self.y, color = self.color}
  end
  HitCircle{group = main.current.effects, x = self.x, y = self.y, rs = 12}:scale_down(0.3):change_color(0.5, self.color)
end
