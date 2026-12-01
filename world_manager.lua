WorldManager = Object:extend()
WorldManager.__class_name = 'WorldManager'
WorldManager:implement(State)
WorldManager:implement(GameObject)

function WorldManager:init(name)
  self:init_state(name)
  self:init_game_object()
  
  -- Arena management
  self.current_arena = nil
  self.next_arena = nil
  self.transitioning = false
  
  -- Camera control
  self.camera_target_x = 0
  self.camera_target_y = 0
  self.camera_scroll_speed = 200 -- pixels per second
  
  -- Transition state
  self.transition_progress = 0
  self.transition_duration = TRANSITION_DURATION -- seconds
end

function WorldManager:on_enter(from)

  Reset_Global_Proc_List()
  Helper.Unit:enable_unit_controls()


  -- the run's tree, saved with the run. The level is always played from
  -- its first wave, a continued one too.
  self.prestige_run = Prestige.resume(self.prestige_run)
  self.prestige_run.level = self.prestige_run.level or self.level
  Prestige.start_level()

  self:create_class_lists()
  self:arena_on_enter()

  -- Create level list for spawn management
  self.level_list = Build_Level_List(NUMBER_OF_ROUNDS)

  -- Set up the current arena if it doesn't exist
  if not self.current_arena then
    -- Create arena with the current level from save data
    local level = self.level or 1
    self:create_arena(level, 0)
    -- Activate enemies for the first arena
    self.current_arena:set_transition_complete()
    
    -- Pass save data to the arena
    if self.current_arena then
      -- `level` stays what create_arena gave it.
      for _, field in ipairs(EXPECTED_SAVE_FIELDS) do
        if self[field] and field ~= 'level' then
          self.current_arena[field] = self[field]
        end
      end
    end
  end
  -- Set cursor to animated mode for arena
  set_cursor_animated()
  
  -- Initialize music
  main_song_instance:stop()
  trigger:tween(2, main_song_instance, {volume = 0.5, pitch = 1}, math.linear)
end

function WorldManager:arena_on_enter(from)
  self.paused = false
  self.in_tutorial = false
  self.in_options = false
  
  slow_amount = 1
  music_slow_amount = 1

  self.gold_text = nil
  self.timer_text = nil
  self.time_elapsed = 0

  main_song_instance:stop()

  self.starting_units = table.copy(self.units)
  self.targetedEnemy = nil
  
  -- Initialize player perks from save data
  self.perks = self.perks or {}

  --if not state.mouse_control then
    --input:set_mouse_visible(false)
  --end
  --input:set_mouse_visible(true)  -- Commented out to allow custom cursor
  
  -- Set cursor to animated mode for arena
  set_cursor_animated()

  trigger:tween(2, main_song_instance, {volume = 0.5, pitch = 1}, math.linear)

  --steam.friends.setRichPresence('steam_display', '#StatusFull')
  --steam.friends.setRichPresence('text', 'Arena - Level ' .. self.level)

  self.gold_picked_up = 0
  self.damage_dealt = 0
  self.damage_taken = 0
  self.main_slow_amount = .67
end

function WorldManager:create_class_lists()
  self.enemies = enemy_classes
  self.enemies_without_critters = enemy_classes_without_critters
  self.troops = troop_classes
  self.friendlies = friendly_classes
  self.friendlies_without_critters = friendly_classes_without_critters
  self.all_unit_classes = all_unit_classes


end

function WorldManager:create_arena(level, offset_x)
  local arena_class = CombatLevel
  
  -- Enemy scaling reads the level and the run's wave from Prestige.
  local wave = (self.prestige_run and self.prestige_run.wave) or 1
  Prestige.set_position(level, wave, Prestige.is_debug(level))
  self.leaving_level = false
  local arena = arena_class{
    level = level,
    x = offset_x,
    offset_x = offset_x,
    offset_y = 0,
    level_list = self.level_list,
  }
  
  if not self.current_arena then
    self.current_arena = arena
    self.camera_target_x = 0
    self.camera_target_y = 0
    self:assign_physics_groups(arena)
    arena.units = self.units
    self.gold_counter = arena.gold_counter

    -- arena:create_walls()
    arena:create_door()

    -- Only spawn teams and enemies for non-tutorial levels
    Spawn_Teams(arena, true)
    Helper.Unit:update_unit_colors()
    Helper.Unit:all_troops_begin_suction(arena)

    self.t:after(DELAY_BEFORE_SUCTION, function()
      arena.spawn_manager:change_state('suction_to_targets')
    end)

    --cancel suction after 5 seconds
    self.t:after(5, function()
      End_Suction(arena)
    end)

  else
    self.next_arena = arena
    arena.units = self.units
    self.gold_counter = arena.gold_counter
    
    self.camera_target_x = gw -- Scroll to the right
    self.transitioning = true
    self.transition_progress = 0

  end
end

function WorldManager:assign_physics_groups(arena)
  self.floor = arena.floor
  self.main = arena.main
  self.post_main = arena.post_main
  self.effects = arena.effects
  self.arena_ui = arena.ui
  self.world_ui = Group()
  self.tutorial = arena.tutorial
  self.options_ui = arena.options_ui
  self.credits = arena.credits
end

function WorldManager:set_arenas_paused(paused)
  if self.current_arena then
    self.current_arena.paused = paused
  end
  if self.next_arena then
    self.next_arena.paused = paused
  end
end

function WorldManager:gain_gold(amount)
  gold = gold + amount
end

function WorldManager:create_character_cards()
  Kill_All_Cards()
  Character_Cards = {}

  local y = gh/2 - 10
  local x = gw/2

  local number_of_cards = #self.units

  --center single unit, otherwise start on the left
  if number_of_cards == 2 then
    x = gw/2 - CHARACTER_CARD_WIDTH/2 - CHARACTER_CARD_SPACING
  elseif number_of_cards == 3 then
    x = gw/2 - CHARACTER_CARD_WIDTH - CHARACTER_CARD_SPACING - 30
  end

  for i, unit in ipairs(self.units) do
    table.insert(Character_Cards, CharacterCard{group = self.world_ui, x = x + (i-1)*(CHARACTER_CARD_WIDTH+CHARACTER_CARD_SPACING), y = y, unit = unit, character = unit.character, i = i, parent = self})
    unit.spawn_effect = true
  end

  for i, card in ipairs(Character_Cards) do
    card.x = x + (i-1)*(CHARACTER_CARD_WIDTH+CHARACTER_CARD_SPACING)
  end

  -- Create perks panel
  if not self.perks_panel then
    self.perks_panel = PerksPanel{
      group = self.world_ui,
      perks = self.perks or {}
    }
  else
    -- Update existing perks panel
    self.perks_panel:set_perks(self.perks or {})
  end
end

function WorldManager:pause_arena()
  if not self.paused then
    self.paused = true
    self:set_arenas_paused(true)
  end
end

function WorldManager:unpause_arena()
  if self.paused then
    self.paused = false
    self:set_arenas_paused(false)
  end
end

function WorldManager:update(dt)
  if Hitch then Hitch.frame('run') end
  self:update_game_object(dt)

  if input.escape.pressed then
    if not self.paused then
      self:pause_arena()
      open_options(self)
    else
      self:unpause_arena()
      close_options(self, self.in_tutorial)
    end
  end

  -- Handle 'c' key for character cards
  if input.c.pressed then
    if self.paused then return end
    if self.transitioning then return end

    if not self.character_cards_open then
      self.character_cards_open = true
      self:create_character_cards()
    else
      self.character_cards_open = false
      Kill_All_Cards()
      -- Hide perks panel when closing character cards
      if self.perks_panel then
        self.perks_panel:die()
        self.perks_panel = nil
      end
    end
  end

  if input.x.pressed then
    camera.x = camera.x + 100
  end
  if input.z.pressed then
    camera.x = camera.x - 100
  end
  
  if not self.paused then
  -- Update Helper system for input handling and troop movement
    Helper:update(dt*slow_amount)
    
    LevelManager.update(dt)
    
    if self.current_arena then
      self.current_arena:update(dt*slow_amount)
    end
    if self.next_arena then
      self.next_arena:update(dt*slow_amount)
    end
    
    if self.transitioning then
      self:update_transition(dt*slow_amount)
    end
  end

  self.world_ui:update(dt)
  self.tutorial:update(dt)
  self.options_ui:update(dt)
  self.credits:update(dt)
end

function WorldManager:update_transition(dt)
  self.transition_progress = self.transition_progress + dt / self.transition_duration
  
  if self.transition_progress >= 1 then
    self.transitioning = false
    self:complete_transition()
  else
    -- Smooth camera scroll
    local progress = self.transition_progress
    local ease_progress = progress * progress * (3 - 2 * progress) -- Smooth easing
    
    -- Move camera to create transition effect
    camera.x = gw/2 + (ease_progress * gw)
    camera.y = gh/2
  end
end

function WorldManager:complete_transition()
  -- Transfer player units from old arena to new arena
  if self.current_arena and self.next_arena then

    -- restore all units to full at start of level for now
    -- Helper.Unit:save_all_teams_hps()
    Helper.Unit:restore_all_teams_hps()

    local save_data = Collect_Save_Data_From_State(self)
    save_data.reroll_shop = true
    save_data.times_rerolled = 0

    system.save_run(save_data)
    system.save_stats()
    Check_All_Achievements()

    -- Destroy old arena (this will destroy its groups and all non-player objects)
    self.current_arena:destroy()
    
    -- Set new arena as current
    self.current_arena = self.next_arena
    self.current_arena.offset_x = 0
    self.current_arena.offset_y = 0
    self.next_arena = nil
    camera.x = gw/2
    camera.y = gh/2
    
    -- Clear pending troop data
    self.pending_troop_data = nil
    
    -- Update physics group references for the new arena
    self:assign_physics_groups(self.current_arena)
    
    -- Set up teams for the new arena
    Spawn_Teams(self.current_arena)
    Helper.Unit:update_unit_colors()
    
    -- self.current_arena:create_walls()
    self.current_arena:create_door()
    self.current_arena.spawn_manager:spawn_waves_with_timing()
    
    -- Resume enemy updates and activate enemies
    self.current_arena.enemies_paused = false
    self.current_arena:set_transition_complete()
    
  end
  
  self.transitioning = false
  self.transition_progress = 0
end

function WorldManager:move_objects_in_group(group, offset_x, offset_y)
  for _, object in pairs(group.objects) do
    if object.is and object:is(Enemy) then
      print('enemy', object.x, object.y, object.type)
    end
    if object.x and object.y then
      object.x = object.x - offset_x
      object.y = object.y - offset_y
      if object.is and object:is(Enemy) then
        print('enemy after', object.x, object.y, object.type)
      end
    end
  end
end

function WorldManager:replace_first_unit(character)
  -- Add character to units
  local unit = Get_Basic_Unit(character)
  self.units = {unit}
  Replace_Team(self, 1, unit)

  self.level = 1

  local save_data = Collect_Save_Data_From_State(self)
  system.save_run(save_data)

  -- Save the run
  self:save_run()
end

function WorldManager:add_unit(character)
  local unit = Get_Basic_Unit(character)
  table.insert(self.units, unit)
  Spawn_Team(self, #self.units, unit)
  Helper.Unit:update_unit_colors()

  if self.character_cards_open then
    self:create_character_cards()
  end

  local save_data = Collect_Save_Data_From_State(self)
  system.save_run(save_data)

  self:save_run()
end

function WorldManager:on_exit(to)
  
  Kill_Teams()
  Helper:release()
  set_cursor_simple()

  -- The XP earned in the level is the save's: written now, whichever way
  -- the level was left (the pause menu's main menu button too).
  Prestige.save()
  -- A run that ended, in defeat or with its level cleared, is over: it is
  -- not saved to be continued.
  if self.run_over or (self.current_arena and self.current_arena.died) then
    system.save_run()
  else
    self:save_run()
  end

  if self.current_arena then
    self.current_arena:destroy()
  end
  if self.next_arena then
    self.next_arena:destroy()
  end
  
  -- Clean up level map
  if self.level_progress then
    self.level_progress:die()
    self.level_progress = nil
  end
end

function WorldManager:advance_to_next_level()
  if not self.transitioning and self.current_arena then

    self:create_arena(self.level, gw)
    -- Start transition
    self.transitioning = true
    Kill_All_Cards()
    
    
    if self.current_arena then
      self.current_arena:remove_all_floor_items()
      if self.current_arena.gold_counter then
        self.current_arena.gold_counter:hide_display()
      end
    end
    self.transition_progress = 0
    
    -- Pause enemy updates in the new arena during transition
    if self.next_arena then
      self.next_arena.enemies_paused = true
    end
  end
end

function WorldManager:draw()
  if self.current_arena then
    self.current_arena:draw()
  end
  if self.next_arena then
    self.next_arena:draw()
  end

  self.world_ui:draw()

  self.tutorial:draw()
  self.options_ui:draw()
  self.credits:draw()

  -- Draw Helper system (selection UI, etc.)
  Helper:draw()
end

function WorldManager:increase_level()
  self.level = self.level + 1
  self:save_run()
end

function WorldManager:save_run()
  local save_data = Collect_Save_Data_From_State(self)
  system.save_run(save_data)
end


function WorldManager:put_in_first_available_inventory_slot(item)
  local unit, slot_index = self:find_available_inventory_slot(item)
  if unit and slot_index then
    unit.items[slot_index] = item
    return true
  end
  return false
end

function WorldManager:find_available_inventory_slot(item)
  return Helper.Unit:find_available_inventory_slot(self.units, item)
end

-- Perk management functions
function WorldManager:add_perk(perk)
  if self.perks_panel and self.perks_panel:add_perk(perk) then
    self:save_run()
    return true
  end
  return false
end

function WorldManager:remove_perk(index)
  if self.perks_panel and self.perks_panel:remove_perk(index) then
    self:save_run()
    return true
  end
  return false
end

function WorldManager:set_perks(perks)
  self.perks = perks or {}
  if self.perks_panel then
    self.perks_panel:set_perks(self.perks)
  end
  self:save_run()
end

-- The level is cleared (its last wave, a boss, or the debug arena): back to
-- the level list, with a wipe.
function WorldManager:go_to_next_level()
  if self.leaving_level then return end
  self.leaving_level = true
  if self.current_arena then
    self.current_arena.transitioning = true
  end
  TransitionEffect{group = main.transitions, x = gw/2, y = gh/2, color = state.dark_transitions and bg[-2] or fg[0], transition_action = function()
    Go_To_Level_List()
  end}
end

-- The run's next wave begins in the same arena, straight after the blast:
-- no wipe, nothing rebuilt, the party stays where it stands. Only the spawn
-- manager is replaced (with the new wave's quota and scale); the bar reads
-- the new quota by itself.
function WorldManager:start_next_wave_in_place()
  local arena = self.current_arena
  if not arena or arena.dead or arena.died then return end
  local r = Prestige.run_data()
  Prestige.set_position(arena.level, r.wave, Prestige.is_debug(arena.level))
  arena.wave_cores = 0
  arena:init_spawn_manager()
  arena.spawn_manager.timer = PRESTIGE_WAVE_START_DELAY
  arena.spawn_manager:change_state('entry_delay')
end

-- Brings the party back to full: everyone standing is healed, and the
-- fallen stand up again beside their unit (or beside the rest of the party,
-- if their whole unit fell), one after another.
function WorldManager:restore_party()
  local arena = self.current_arena
  local cx, cy, standing = 0, 0, 0
  for _, team in ipairs(Helper.Unit.teams or {}) do
    for _, troop in ipairs(team.troops or {}) do
      if troop and not troop.dead then cx, cy, standing = cx + troop.x, cy + troop.y, standing + 1 end
    end
  end
  if standing == 0 then return end
  cx, cy = cx/standing, cy/standing

  Helper.Unit:heal_all_teams_to_full()

  local order = 0
  for _, team in ipairs(Helper.Unit.teams) do
    local fallen = {}
    for _, troop in ipairs(team.troops or {}) do
      if troop and troop.dead then table.insert(fallen, troop) end
    end
    for _, troop in ipairs(fallen) do
      order = order + 1
      self.t:after(0.12*order, function()
        if self.current_arena ~= arena or arena.dead or arena.died or not troop.dead then return end
        local at = team:get_first_alive_troop() and team:get_center() or {x = cx, y = cy}
        Helper.Unit:resurrect_troop(team, troop, {x = at.x + random:float(-8, 8), y = at.y + random:float(-8, 8)}, 0)
        Helper.Unit:update_unit_colors()
      end)
    end
  end
end

function WorldManager:transition_to_next_level_buy_screen(delay)
  
  if self.current_arena then
    self.current_arena.transitioning = true
  end

  Reset_Global_Proc_List()

  -- Increment level and set reroll_shop in the current state
  self.level = self.level + 1
  self.reroll_shop = true
  self.times_rerolled = 0
  self:save_run()

  if delay == nil then
    delay = 2
  end

  self.t:after(delay, function()
    TransitionEffect{group = main.transitions, x = gw/2, y = gh/2, color = state.dark_transitions and bg[-2] or fg[0], transition_action = function()
      Go_To_Buy_Screen()
    end}
  end)

end