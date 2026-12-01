local fns = {}

fns['init_enemy'] = function(self)
  --set extra variables from data
  self.data = self.data or {}

  --create shape
  self.color = green[0]:clone()
  Set_Enemy_Shape(self, self.size)

  self.class = 'special_enemy'
  self.icon = 'goblin2'


  --set stats and cooldowns
  -- Attack speed now handled by base class

  self.stopChasingInRange = true

  -- Set attack range and sensor
  -- (base_attack_range: calculate_stats sets attack_range from it; see
  -- small_archer.lua)
  self.base_attack_range = attack_ranges['ranged']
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
      color = blue[0],
      damage = function() return self.dmg end,
      v = 120,  -- Speed for physics-based movement
      unit = self,
      source = 'big_goblin_archer',
    },
  }

  table.insert(self.attack_options, shoot)
end

fns['draw_enemy'] = function(self)
  graphics.push(self.x, self.y, 0, 0, 0)
  graphics.circle(self.x, self.y, self.attack_sensor.rs, self.color, 2)
  graphics.pop()
  local animation_success = self:draw_animation()
  
  if not animation_success then
    self:draw_fallback_animation()
  end
end
 
enemy_to_class['big_goblin_archer'] = fns 