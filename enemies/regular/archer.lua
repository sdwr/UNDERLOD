local fns = {}

fns['init_enemy'] = function(self)
  --set extra variables from data
  self.data = self.data or {}

  --create shape
  self.color = red[0]:clone()
  Set_Enemy_Shape(self, self.size)

  self.class = 'special_enemy'
  self.icon = 'archer'  -- Using goblin2 icon for now


  --set stats and cooldowns - fast attack speed for short action timer
  -- Attack speed and cast time now handled by base class

  self.baseActionTimer = 2  -- Short action timer

  self.move_option_weight = 0

  -- Set attack range and sensor
  -- (base_attack_range: calculate_stats sets attack_range from it; see
  -- small_archer.lua)
  self.base_attack_range = attack_ranges['big-archer']
  self.attack_range = self.base_attack_range
  self.attack_sensor = Circle(self.x, self.y, self.attack_range)

  --set attacks
  self.attack_options = {}

  local shoot = {
    name = 'shoot',
    viable = function() local target = Helper.Target:get_closest_troop(self, self.attack_range); return target end,
    oncast = function() 
      self.target = Helper.Target:get_closest_troop(self, self.attack_range)
    end,

    cancel_on_range = false,
    instantspell = true,
    cast_sound = scout1,
    spellclass = SingleProjectile,
    spelldata = {
      group = main.current.main,
      color = red[0],
      width = 20,
      height = 4,
      damage = function() return self.dmg end,
      v = 80,  -- Speed for physics-based movement
      unit = self,
      source = 'archer',
    },
  }

  table.insert(self.attack_options, shoot)
end

fns['draw_enemy'] = function(self)
  local animation_success = self:draw_animation()
  
  if not animation_success then
    self:draw_fallback_animation()
  end
end
 
enemy_to_class['archer'] = fns 