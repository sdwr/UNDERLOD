-- example usage:
--on enemy
-- self.attack_options = {}
-- local fire = {
--   name = 'fire',
--   viable = function() return #main.current.main:get_objects_in_shape(Circle(self.x, self.y, 100), main.current.friendlies, nil) > 0 end,
--   cast_length = 0.5,
--   castcooldown = 0.5,
--   rotation_lock = false,
--   oncaststart = function() turret_hit_wall2:play{volume = 0.9} end,
--   spellclass = BreatheFire,
--   spelldata = {
--     color = Helper.Color.orange,
--     group = main.current.effects,
--     etc,
--   }
-- }

-- cast will be on unit's castObject variable, and the cast timer will be drawn on the unit
-- the cast will be cancelled if the unit dies or is stunned

-- and then when the cast:cast() is called, it will create a new instance of BreatheFire(spelldata)
-- and store it in the unit's .spellObject variable
-- the breathefire class will have its own duration and actions (rotating towards target, etc)
-- has a :die() when the spell finishes normally
-- that calls :finish_cast() to reset the unit's state and remove the spellObject

-- or the unit should be able to cancel the spellObject if it dies or is stunned

Try_Cancel_Cast = function(self)
  if self.cancel_on_death and (not self.unit or self.unit.dead) then
    self:cancel()
  end
  if self.cancel_on_range then
    if
      not (self.unit and self.unit.target)
      or
      Get_Distance_To_Target(self.unit) > self.cancel_range
      then
      self:cancel()
    end
  end
  if self.cancel_no_target and
    (not self.unit or not self.unit:my_target() or self.unit:my_target().dead == true) then
    self:cancel()
  end

  -- Kiting: if this spell put the unit into a channel (spell_duration > 0)
  -- but something has since pulled the unit out of the channeling state
  -- (e.g. Unit:cancel_cast from a move command), end the spell so the active
  -- effect (laser beam, etc.) stops attacking too. Use die() instead of
  -- cancel() because cancel_cast has already run and set the cooldown / state.
  if self.spell_duration and self.spell_duration > 0
    and self.unit and not self.unit.dead
    and self.unit.state ~= unit_states['channeling'] then
    self:die()
  end
end

Deep_Copy_Cast = function(castdata)
  local newcast = {}
  for k, v in pairs(castdata) do
    newcast[k] = v
  end
  newcast.spelldata = {}
  for k, v in pairs(castdata.spelldata) do
    newcast.spelldata[k] = v
  end
  return newcast

end

Cast = Object:extend()
Cast.__class_name = 'Cast'
Cast:implement(GameObject)
function Cast:init(args)
  args.group = args.group or main.current.main

  self:init_game_object(args)

  --unit and target and x and y are set in objects.lua 
  self.unit = self.unit
  self.target = self.target
  self.x = self.x or self.unit.x
  self.y = self.y or self.unit.y

  self.name = self.name or 'cast'
  self.spellclass = self.spellclass
  self.spelldata = self.spelldata
  
  if not self:validate_data() then
    self:die()
    return
  end
  self.spelldata.unit = self.unit

  --vars from data
  self.rotation_lock = self.rotation_lock or false
  self.cast_length = self.cast_length or (self.unit and self.unit.cast_time) or 0.5
  
  self.cancel_on_death = self.cancel_on_death or true
  self.cancel_on_range = self.cancel_on_range or false
  self.cancel_range = self.cancel_range or 300
  self.cancel_no_target = false

  --internal memory
  self.startTime = Helper.Time.time
  self.elapsedTime = 0

  if self.cast_sound and self.cast_sound_at_start then
    self.cast_volume = self.cast_volume or 1
    self.cast_sound:play{volume=self.cast_volume}
  end

  Helper.Unit:set_state(self.unit, unit_states['casting'])
end

function Cast:draw()
  if DEBUG_SPELLS then
    print('draw ', self.unit, self.name)
  end
end

function Cast:update(dt)
  if DEBUG_SPELLS then
    print('update cast', self.unit, dt, self.name)
  end
  if self.dead then return end
  
  if self.cancel_on_death then
    if not self.unit or self.unit.dead then
      self:cancel()
    end
  end
  
  Try_Cancel_Cast(self)


  self.elapsedTime = Helper.Time.time - self.startTime
  if self.elapsedTime > self.cast_length then
    self:cast()
  end
end

function Cast:cast()
  if DEBUG_SPELLS then
    print('cast spell', self.unit, self.name)
  end
  -- a cast whose target is no longer valid when it lands is cancelled, as
  -- one whose target leaves range during the cast is
  if self.valid_on_cast and not self.valid_on_cast(self) then
    self:cancel()
    return
  end
  self.spelldata.x = self.x
  self.spelldata.y = self.y
  self.spelldata.unit = self.unit
  self.spelldata.target = self.target

  if self.cast_sound and not self.cast_sound_at_start then
    self.cast_volume = self.cast_volume or 1
    self.cast_sound:play{volume = self.cast_volume}
  end

  if self.oncastfinish then
    self.oncastfinish(self)
  end

  if self.instantspell then
    self:try_multishot()
    self:try_repeat_attack()
  end
  

  local spell = self.spellclass(self.spelldata)
  
  if self.instantspell then
    if self.spelldata.on_attack_callbacks and self.unit.onAttackCallbacks then
      self.unit:onAttackCallbacks(self.target)
    end
  else 
    Helper.Unit:set_state(self.unit, unit_states['channeling'])
  end
  self.unit:end_cast()
  self:die()
end

function Cast:try_multishot()
  if not self.unit then return end
  if not Has_Static_Proc(self.unit, 'multishot') then return end
  if not self.unit.multishot then return end

  local unit = self.unit
  local target = self.target
  local angle_to_target = math.atan2(target.y - unit.y, target.x - unit.x)

  unit:multishot(angle_to_target, target)
end

-- only repeat instant spells, no channeling spells
-- repeat triggers onattack callbacks, but doesn't end the unit's cast
-- trigger spell after a delay
function Cast:try_repeat_attack()
  if not self.unit then return end
  if not self.unit.repeat_attack_chance then return end

  local repeat_time_delay = random:float(0.1, 0.2)

  if random:float(0, 1) < self.unit.repeat_attack_chance then
    local unit = self.unit
    local target = self.target
    unit.t:after(repeat_time_delay, function()
      unit:instant_attack(target)
    end)
  end
end

Deep_Copy_Spelldata = function(spelldata)
  local new_spelldata = {}
  for k, v in pairs(spelldata) do
    if type(v) ~= 'table' and type(v) ~= 'userdata' then
      new_spelldata[k] = v
    end
  end

  new_spelldata.is_repeat = true

  new_spelldata.unit = spelldata.unit
  new_spelldata.target = spelldata.target
  new_spelldata.group = spelldata.group
  new_spelldata.on_attack_callbacks = spelldata.on_attack_callbacks

  if spelldata.color then
    new_spelldata.color = Color(spelldata.color.r, spelldata.color.g, spelldata.color.b, spelldata.color.a)
  end

  if spelldata.sound then
    new_spelldata.sound = spelldata.sound
  end

  return new_spelldata
end

function Cast:cancel()
  if DEBUG_SPELLS then
    print('cancel cast', self.unit, self.name)
  end
  self:die()
  if self.unit then
    self.unit:cancel_cast()
  end
end

function Cast:die()
  if DEBUG_SPELLS then
    print('destroying cast: ', self.name)
  end
  if self.unit and self.unit.castObject == self then
    self.unit.castObject = nil
  end
  self.dead = true
end

function Cast:validate_data()
  if not self.unit then
    print('error: cast needs unit to init')
    return false
  end
  if not self.spellclass then
    print('error: cast needs spellclass to init')
    return false
  end
  if not self.spelldata then
    print('error: cast needs spelldata to init')
    return false
  end
  return true
end

function Cast:get_cast_percentage()
  return self.elapsedTime / self.cast_length
end

Spell = Object:extend()
Spell.__class_name = 'Spell'
Spell:implement(GameObject)
function Spell:init(args)
  args.group = args.group or main.current.effects
  self.spelldata = args


  if DEBUG_SPELLS then
    print('creating spell: ', self.unit, self.name)
  end

  if self.freeze_rotation or self.rotation_lock then
    if self.unit then
      self.unit.freezerotation = true
    end
  end
  --load the args into the spell object
  self:init_game_object(args)
  self.name = self.name or 'spell'
  
  if not self:validate_data() then
    self:die()
    return
  end


  if self.sound then
    self.sound()
  end
  --set some spell defaults, if they are not set in the data

  --instant casts are 0?
  self.spell_duration = self.spell_duration or 0
  self.die_on_finish = self.die_on_finish
  self.duration = self.duration or 10



  --when to cancel
  self.cancel_on_death = self.cancel_on_death
  self.cancel_on_range = self.cancel_on_range
  self.cancel_range = self.range or 300

  self.cancel_no_target = self.cancel_no_target

  self.startTime = Helper.Time.time
  self.elapsedTime = 0

  if self.spell_duration > 0 then
    Helper.Unit:set_state(self.unit, unit_states['channeling'])
  end

end

function Spell:validate_data()
  -- if not self.unit then
  --   print('error: spell needs unit to init')
  --   return false
  -- end
  return true
end

function Spell:draw()
  if DEBUG_SPELLS then
    print('draw spell', self.unit, self.name)
  end
end

function Spell:update(dt)
  if DEBUG_SPELLS then
    print('update spell', self.unit, dt, self.name)
  end
  self:update_game_object(dt)

  Try_Cancel_Cast(self)
  if self.startTime and self.spell_duration > 0 then
    self.elapsedTime = Helper.Time.time - self.startTime
    if self.elapsedTime > self.spell_duration then
      self:die()
    end
    if self.elapsedTime > self.spell_duration + self.duration then
      self:die()
    end
  end
end

function Spell:cancel()
  if DEBUG_SPELLS then
    print('cancel spell', self.unit, self.name)
  end
  if self.unit then
    self.unit:cancel_cast()
  end
  self:die()
end

function Spell:try_end_cast()
  if self.unit and self.unit.end_cast then
    if self.on_attack_callbacks and self.unit.onAttackCallbacks then
      self.unit:onAttackCallbacks(self.target)
    end

    self.unit:end_cast()
    
    if self.unit_dies_at_end then
      self.unit:die()
    end
  else
    self:die()
  end
end

--think about moving :die to GameObject (but then it still has to call the unit procs)
--when self.dead = true is set on a group object, then:
-- 1. calls onDeath() fn
-- 2. calls destroy() fn
-- 3. removes from group .objects_by_id table
-- 4. deletes from group .objects_by_class table
-- 5. removes from group .objects table
-- which stops the object from being drawn or updated
-- and hopefully it is then garbage collected

function Spell:die()
  if DEBUG_SPELLS then
    print('destroying spell: ', self.name)
  end
  if self.unit and self.unit.state == unit_states['channeling'] and self.unit.end_channel then
    self.unit:end_channel()
  end
  --reset the unit's rotation lock
  if self.freeze_rotation or self.rotation_lock then
    if self.unit and self.unit.freezerotation then
      self.unit.freezerotation = false
    end
  end

  self.dead = true
end