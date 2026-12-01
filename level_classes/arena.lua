Arena = Object:extend()
Arena.__class_name = 'Arena'
Arena:implement(GameObject)
function Arena:init(args)
  self:init_game_object(args)

  
  -- Arena properties
  self.level = args.level or 1
  self.offset_x = args.offset_x or 0
  self.offset_y = args.offset_y or 0
  self.level_list = args.level_list
  
  -- Create arena-specific groups
  self.main = Group()
  self.floor = Group()
  self.effects = Group()
  self.ui = Group()
  
  -- Arena state
  self.enemies = {}
  self.troops = {}
  self.walls = {}
  self.main_slow_amount = 1
  self.transition_complete = false
  self.enemies_spawned = false

  self.color = self.color or fg[0]

  self.last_spawn_enemy_time = love.timer.getTime()

  -- Moved on by each wave's blast: enemies still on their way are not sent.
  self.spawn_epoch = 0
  -- cores picked up on the wave being fought
  self.wave_cores = 0
  
  -- Initialize arena components
  self:init_physics()
  self:init_spawn_manager()
  
  self:create_gold_counter()
  self:create_progress_bar()
  -- self:create_walls()

  -- self:create_hotbar()

  self.plusgold_text_offset_x = 0
  self.plusgold_text_offset_y = 0


  --self:create_tutorial_popup()

  self.start_time = 3
  self.last_spawn_enemy_time = love.timer.getTime()
  
  -- Start the level
end

function Arena:delete_walls() 
  for i = 1, #self.walls do
    self.walls[i].dead = true
  end
  self.walls = {}
end

function Arena:create_walls()
  self:delete_walls()
  -- Spawn solids
  self.mid_x = gw/2 + self.offset_x
  self.mid_y = gh/2 + self.offset_y
  self.x1, self.y1 = LEFT_BOUND + self.offset_x, TOP_BOUND + self.offset_y
  self.x2, self.y2 = RIGHT_BOUND + self.offset_x, BOTTOM_BOUND + self.offset_y
  self.w, self.h = self.x2 - self.x1, self.y2 - self.y1
  self.walls[1] = Wall{group = self.main, vertices = math.to_rectangle_vertices(self.offset_x - 40, self.offset_y - 40, self.x1, self.offset_y + gh + 40), color = bg[-1]}
  self.walls[2] = Wall{group = self.main, vertices = math.to_rectangle_vertices(self.x2, self.offset_y - 40, self.offset_x + gw + 40, self.offset_y + gh + 40), color = bg[-1]}
  self.walls[3] = Wall{group = self.main, vertices = math.to_rectangle_vertices(self.x1, self.offset_y - 40, self.x2, self.y1), color = bg[-1]}
  self.walls[4] = Wall{group = self.main, vertices = math.to_rectangle_vertices(self.x1, self.y2, self.x2, self.offset_y + gh + 40), color = bg[-1]}
  self.walls[5] = WallCover{group = self.post_main, vertices = math.to_rectangle_vertices(self.offset_x - 40, self.offset_y - 40, self.x1, self.offset_y + gh + 40), color = bg[-1]}
  self.walls[6] = WallCover{group = self.post_main, vertices = math.to_rectangle_vertices(self.x2, self.offset_y - 40, self.offset_x + gw + 40, self.offset_y + gh + 40), color = bg[-1]}
  self.walls[7] = WallCover{group = self.post_main, vertices = math.to_rectangle_vertices(self.x1, self.offset_y - 40, self.x2, self.y1), color = bg[-1]}
  self.walls[8] = WallCover{group = self.post_main, vertices = math.to_rectangle_vertices(self.x1, self.y2, self.x2, self.offset_y + gh + 40), color = bg[-1]}
end

function Arena:create_gold_counter()
  -- the run's level and wave: a line of its own under the core bar,
  -- centred (a Text2's x is its middle)
  self.gold_counter = GoldCounter{group = self.ui, parent = self, x = gw/2, y = LEVEL_MAP_Y_POSITION + 12, offset_x = self.offset_x, offset_y = self.offset_y}
end

function Arena:create_progress_bar()
  if Is_Boss_Level(self.level) then
    return -- No progress bar for boss levels
  end

  -- Waves: the bar fills with the wave's cores collected (see
  -- ProgressBar:update_cores), or on a miniboss wave shows the miniboss's
  -- hp. The same bar serves every wave: it reads the arena's spawn manager
  -- as it is replaced.
  if self.spawn_manager and self.spawn_manager.wave_mode then
    self.progress_bar = ProgressBar{
      -- narrow enough to leave room at its left end for the count
      group = self.ui, parent = self, w = 240, h = 5,
      x = gw/2, y = LEVEL_MAP_Y_POSITION, offset_x = self.offset_x, offset_y = self.offset_y,
      progress = 0,
      waves_power = {1},
      cores = true,
      fade_in = true,
      fade_in_duration = 2,
    }
    return
  end

  local level_data = self.level_list and self.level_list[self.level]
  if level_data and level_data.kill_quota then
    -- Single-segment bar matching the level's continuous kill_quota. The bar
    -- fills as wave_kill_power accumulates and snaps full on level_clear.
    self.progress_bar = ProgressBar{
      group = self.ui, parent = self, w = 300, h = 5,
      x = gw/2, y = LEVEL_MAP_Y_POSITION, offset_x = self.offset_x, offset_y = self.offset_y,
      progress = 0,
      waves_power = {level_data.kill_quota},
      fade_in = true,
      fade_in_duration = 2,
    }
  end
end

function Arena:select_character_by_index(i)
  --self.hotbar:select_by_index(i)
end

function Arena:create_hotbar()
    --need to group units by character
  -- HotbarGlobals:clear_hotbar()

  -- Helper.Unit.team_button_width = 47
  -- local total_width = (#self.units + 1) * Helper.Unit.team_button_width + #self.units * 5  -- Total width including spacing (+1 for space button)
  -- local start_x = gw/2 - total_width/2  -- Center the entire hotbar
  
  -- -- Add space button at the beginning
  -- local space_button = HotbarButton{group = self.ui, x = start_x + Helper.Unit.team_button_width/2, 
  --                   y = gh - 15, force_update = true, button_text = 'SPACE', w = Helper.Unit.team_button_width, fg_color = 'white', bg_color = 'bg',
  --                   color_marks = {}, character = 'space',
  --                   action = function() 
  --                     -- Space button action - this will be handled by input system
  --                   end
  --                 }
  -- -- self.hotbar:add_button(0, space_button)  -- Use index 0 for space button
  
  -- for i = 1, #self.units do
  --   local character = self.units[i].character
  --   local type = character_types[character]
  --   local number = i
  --   local b = HotbarButton{group = self.ui, x = start_x + Helper.Unit.team_button_width/2 + (Helper.Unit.team_button_width + 5) * i, 
  --                         y = gh - 15, force_update = true, button_text = tostring(i), w = Helper.Unit.team_button_width, fg_color = 'white', bg_color = 'bg',
  --                         color_marks = {[1] = character_colors[character]}, character = character,
  --                         action = function() 
  --                           Helper.Unit.selected_team_index = number
  --                           Helper.Unit:select_team(number)
  --                         end
  --                       }
  --   -- self.hotbar:add_button(i, b)
  -- end
end

function Arena:spawn_critters(spawn_point, amount)
  Spawn_Critters(self, spawn_point, amount)
end

function Arena:init_physics()
  self.floor = Group()
  local tags = {'troop', 'enemy', 'projectile', 'enemy_projectile', 'force_field', 'ghost', 'effect', 'door'}
  -- troops' round bodies (TROOP_COLLISION): they collide with each other only
  if TROOP_COLLISION then table.insert(tags, 'troop_body') end
  self.main = Group():set_as_physics_world(32, 0, 0, tags)
  self.post_main = Group()
  self.effects = Group()
  self.effects:set_custom_draw_list(main_after_characters)
  self.ui = Group()
  self.ui:set_custom_draw_list(main_after_characters)
  self.tutorial = Group()
  self.tutorial:set_custom_draw_list(full_res_draws)
  self.options_ui = Group()
  self.options_ui:set_custom_draw_list(main_after_characters)
  self.credits = Group()
  self.credits:set_custom_draw_list(main_after_characters)

  self.main:disable_collision_between('troop', 'projectile')
  self.main:disable_collision_between('troop', 'troop')
  self.main:disable_collision_between('projectile', 'projectile')
  self.main:disable_collision_between('projectile', 'enemy_projectile')
  -- self.main:disable_collision_between('projectile', 'enemy')
  self.main:disable_collision_between('enemy', 'enemy')
  self.main:disable_collision_between('enemy_projectile', 'enemy')
  self.main:disable_collision_between('enemy_projectile', 'enemy_projectile')
  self.main:disable_collision_between('projectile', 'force_field')

  self.main:disable_collision_between('ghost', 'troop')
  self.main:disable_collision_between('ghost', 'projectile')
  self.main:disable_collision_between('ghost', 'enemy')

  self.main:disable_collision_between('effect', 'effect')
  self.main:disable_collision_between('effect', 'troop')
  self.main:disable_collision_between('effect', 'projectile')
  self.main:disable_collision_between('effect', 'enemy')
  self.main:disable_collision_between('effect', 'enemy_projectile')
  self.main:disable_collision_between('effect', 'solid')
  self.main:disable_collision_between('effect', 'ghost')
  self.main:disable_collision_between('effect', 'force_field')

  --self.main:disable_collision_between('ghost', 'enemy_projectile')
  self.main:disable_collision_between('ghost', 'ghost')
  self.main:disable_collision_between('ghost', 'force_field')

  self.main:disable_collision_between('door', 'troop')
  self.main:disable_collision_between('door', 'enemy')
  self.main:disable_collision_between('door', 'enemy_projectile')
  self.main:disable_collision_between('door', 'projectile')
  self.main:disable_collision_between('door', 'ghost')
  self.main:disable_collision_between('door', 'effect')
  self.main:disable_collision_between('door', 'force_field')


  if TROOP_COLLISION then
    for _, tag in ipairs(self.main.tags) do
      if tag ~= 'troop_body' then self.main:disable_collision_between('troop_body', tag) end
    end
  end

  self.main:enable_trigger_between('projectile', 'enemy')
  self.main:enable_trigger_between('troop', 'enemy_projectile')
  self.main:enable_trigger_between('enemy_projectile', 'enemy')
  self.main:enable_trigger_between('ghost', 'troop')
  self.main:enable_trigger_between('enemy', 'troop')
  self.main:enable_trigger_between('door', 'troop')

end



function Arena:init_spawn_manager()
  -- Initialize the proper SpawnManager class
  self.spawn_manager = SpawnManager(self)
end

function Arena:destroy()
  -- Clean up arena resources
  
  self.floor:destroy()
  self.main:destroy()
  self.post_main:destroy()
  self.effects:destroy()
  self.ui:destroy()
  self.credits:destroy()
  self.t:destroy()
  self.floor = nil
  self.main = nil
  self.post_main = nil
  self.effects = nil
  self.ui = nil
  self.tutorial = nil
  self.options_ui = nil
  self.credits = nil
  self.units = nil
  self.passives = nil
  self.player = nil
  self.t = nil
  self.springs = nil
  self.flashes = nil
  self.hfx = nil
  
  -- Mark arena as dead
  self.dead = true
end

function Arena:update(dt)
  if self.dead then return end
  
  self:update_game_object(dt)

  if self.spawn_manager.state ~= 'arena_start' and Helper.Unit:all_troops_are_dead() and self.level ~= 0 then
    self:die()
  end
  
  if not self.paused then
    -- Update arena groups
    star_group:update(dt)
    self.floor:update(dt)
    
    self.main:update(dt)
    
    self.post_main:update(dt)
    self.effects:update(dt)

    self.ui:update(dt)
    
    -- Update spawn manager
    if self.spawn_manager then
      self.spawn_manager:update(dt)

      -- Debug arena: spawn the next queued enemy on each key press.
      if self.spawn_manager.debug_spawn_queue
        and input[DEBUG_SPAWN_KEY] and input[DEBUG_SPAWN_KEY].pressed then
        self.spawn_manager:debug_spawn_next()
      end
    end

    if ReplayRecorder then ReplayRecorder.update(self, dt) end
  end
end





function Arena:restore_passives_to_pool(j)
  for i = 1, 4 do
    if i ~= j then
      if self.cards[i] then
        table.insert(run_passive_pool, self.cards[i].passive)
      end
    end
  end
end

function Arena:draw_spawn_markers()
  for i = 1, #SpawnGlobals.spawn_markers do
    local location = SpawnGlobals.spawn_markers[i]
    graphics.push(location.x, location.y)
    graphics.circle(location.x, location.y, 4, yellow[0], 1)
    graphics.pop()
  end

end

function Arena:create_tutorial_popup()
  local combat_tutorial_lines = {
    {text = '[fg]Combat Tutorial', font = fat_font, alignment = 'center'},
    {text = '', height_multiplier = 0.1}, -- Spacer
    {text = '[yellow]Left Click(hold):[fg] move troop', font = pixul_font, height_multiplier = 1.5},
    {text = '[yellow]Right Click:[fg] Target enemy or rally to location', font = pixul_font, height_multiplier = 1.5},
    {text = '[yellow]Space(hold):[fg] move all troops', font = pixul_font, height_multiplier = 1.5},
    {text = '[yellow]Numbers 1-3:[fg] select troop', font = pixul_font, height_multiplier = 1.5},
    {text = '[yellow]Esc:[fg] open options', font = pixul_font, height_multiplier = 1.5},
  }

  self.tutorial_popup = TutorialPopup{
    group = self.tutorial, 
    parent = self,
    lines = combat_tutorial_lines,
    display_show_hints_checkbox = true,
    draw_bg = false,
  }
end

function Arena:quit_tutorial()
  self.in_tutorial = false
  self.paused = false
end

function Arena:display_text()
  if self.start_time and self.start_time > 0 and not self.choosing_passives then
    graphics.push(gw/2, gh/2 - 48, 0, self.hfx.condition1.x, self.hfx.condition1.x)
      graphics.print_centered(tostring(self.start_time), fat_font, gw/2, gh/2 - 48, 0, 1, 1, nil, nil, self.hfx.condition1.f and fg[0] or red[0])
    graphics.pop()
  end

  if self.boss_level then
    if self.start_time <= 0 then
      graphics.push(self.x2 - 106, self.y1 - 10, 0, self.hfx.condition2.x, self.hfx.condition2.x)
        graphics.print_centered('kill the elite', fat_font, self.x2 - 106, self.y1 - 10, 0, 0.6, 0.6, nil, nil, fg[0])
      graphics.pop()
    end
  else
    if self.win_condition then
      if self.win_condition == 'wave' then
        if self.start_time <= 0 then
          graphics.push(self.x2 - 50, self.y1 - 10, 0, self.hfx.condition2.x, self.hfx.condition2.x)
            graphics.print_centered('wave:', fat_font, self.x2 - 50, self.y1 - 10, 0, 0.6, 0.6, nil, nil, fg[0])
          graphics.pop()
          local wave = self.wave
          if wave > self.max_waves then wave = self.max_waves end
          graphics.push(self.x2 - 25 + fat_font:get_text_width(wave .. '/' .. self.max_waves)/2, self.y1 - 8, 0, self.hfx.condition1.x, self.hfx.condition1.x)
            graphics.print(wave .. '/' .. self.max_waves, fat_font, self.x2 - 25, self.y1 - 8, 0, 0.75, 0.75, nil, fat_font.h/2, self.hfx.condition1.f and fg[0] or yellow[0])
          graphics.pop()
        end
      end
    end
  end

end


function Arena:draw()
  self:draw_game_object()

  -- Draw arena groups
  self.floor:draw()
  self.effects:draw_floor_effects()
  self.main:draw_ground_effects()
  self.main:draw()
  self.post_main:draw()
  self.effects:draw()
  self.ui:draw()

  self:draw_debug_spawn_text()
end

-- Debug arena only: prompt telling the player which key to press and which
-- enemy it will spawn next. Silent (returns early) on every normal level.
function Arena:draw_debug_spawn_text()
  local sm = self.spawn_manager
  if not sm or not sm.debug_spawn_queue then return end

  local key = string.upper(DEBUG_SPAWN_KEY)
  local nxt = sm:debug_next_spawn()
  local line
  if nxt then
    local label = nxt.type
    if nxt.count and nxt.count > 1 then label = label .. ' x' .. nxt.count end
    line = 'press [' .. key .. '] to spawn: ' .. label
  else
    line = 'all enemies spawned'
  end

  -- Arena bound fields (self.y1/self.mid_x) are only set by create_walls, which
  -- is currently disabled, so derive the position from the global bounds. Sit a
  -- third of the way down the arena, clear of the progress bar up top.
  local x = gw/2 + self.offset_x
  local y = TOP_BOUND + self.offset_y + (BOTTOM_BOUND - TOP_BOUND) / 3
  graphics.print_centered(line, pixul_font, x, y, 0, 1, 1, nil, nil, fg[0])
end

-- The party fell: the run is over.
function Arena:die()
  -- level_cleared: the quota completed first (combat_level:level_clear), so
  -- the win claimed the level — deaths during the clear cascade are ignored.
  if not self.died_text and not self.won and not self.arena_clear_text and not self.level_cleared then
    -- input:set_mouse_visible(true)
    self.t:cancel('divine_punishment')
    self.died = true
    locked_state = false
    -- The run ends here, and its tree with it.
    local run = main.current
    local r = Prestige.run
    local run_level = (r and r.level) or (run and run.level) or 1
    local run_wave = (r and r.wave) or 1
    local run_debug = Prestige.is_debug(run_level)
    local run_waves = Prestige.level_waves(run_level)
    local run_boss = Prestige.level_boss(run_level)
    local where = run_boss and ('boss: ' .. run_boss) or ('wave ' .. run_wave .. '/' .. run_waves)
    Prestige.run_lost(run)
    system.save_run()
    PrestigeAudio.play('death')

    if CrashLog and CrashLog.log_event then
      CrashLog.log_event('level_end', CrashLog.snapshot_level(self, 'loss'))
    end
    if ReplayRecorder then ReplayRecorder.finalize(self, 'loss') end
    self.t:tween(2, self, {main_slow_amount = 0}, math.linear, function() self.main_slow_amount = 0 end)
    self.t:tween(2, _G, {music_slow_amount = 0}, math.linear, function() music_slow_amount = 0 end)
    self.died_text = Text2{group = self.ui, x = gw/2 + self.offset_x, y = gh/2 - 32 + self.offset_y, lines = {
      {text = '[wavy_mid, cbyc]you died...', font = fat_font, alignment = 'center', height_multiplier = 1.25},
    }}
    -- trigger:tween(2, camera, {x = gw/2 + self.offset_x, y = gh/2 + self.offset_y, r = 0}, math.linear, function() camera.x, camera.y, camera.r = gw/2 + self.offset_x, gh/2 + self.offset_y, 0 end)
    self.t:after(2, function()
      self.death_info_text = Text2{group = self.ui, x = gw/2 + self.offset_x, y = gh/2 + self.offset_y, sx = 0.7, sy = 0.7, lines = {
        {text = run_debug and '[wavy_mid, fg]debug arena' or ('[wavy_mid, fg]level ' .. Prestige.level_number(run_level) .. ': [wavy_mid, yellow]' .. where), font = fat_font, alignment = 'center'},
      }}
      -- Defeat leads to the level list: by the button, or by itself a few
      -- seconds later.
      local go_to_levels = function()
        if self.going_to_levels then return end
        if not (main.current and main.current.current_arena == self) then return end
        self.going_to_levels = true
        self.transitioning = true
        ui_transition2:play{pitch = random:float(0.95, 1.05), volume = 0.5}
        ui_switch2:play{pitch = random:float(0.95, 1.05), volume = 0.5}
        ui_switch1:play{pitch = random:float(0.95, 1.05), volume = 0.5}
        TransitionEffect{group = main.transitions, x = gw/2 + self.offset_x, y = gh/2 + self.offset_y, color = state.dark_transitions and bg[-2] or fg[0], transition_action = function()
          Go_To_Level_List()
        end, text = Text({{text = '[wavy, ' .. tostring(state.dark_transitions and 'fg' or 'bg') .. ']levels', font = pixul_font, alignment = 'center'}}, global_text_tags)}
      end
      self.restart_button = Button{group = self.ui, x = gw/2 + self.offset_x, y = gh/2 + 24 + self.offset_y, force_update = true, button_text = 'levels', fg_color = 'bg10', bg_color = 'bg', action = function(b)
        go_to_levels()
      end}
      trigger:after(4, go_to_levels)
    end)
    return true
  end
end


function Arena:endless()
  if self.clicked_loop then return end
  self.clicked_loop = true
  if current_new_game_plus >= 7 then current_new_game_plus = 7
  else current_new_game_plus = current_new_game_plus - 1 end
  if current_new_game_plus < 0 then current_new_game_plus = 0 end
  self.loop = self.loop + 1
  self:transition()
end


function Arena:create_credits()
  local open_url = function(b, url)
    ui_switch2:play{pitch = random:float(0.95, 1.05), volume = 0.5}
    b.spring:pull(0.2, 200, 10)
    b.selected = true
    ui_switch1:play{pitch = random:float(0.95, 1.05), volume = 0.5}
    system.open_url(url)
  end

  self.close_button = Button{group = self.credits, x = gw - 20, y = 20, button_text = 'x', bg_color = 'bg', fg_color = 'bg10', credits_button = true, action = function()
    trigger:after(0.01, function()
      self.in_credits = false
      if self.credits_button then self.credits_button:on_mouse_exit() end
      for _, object in ipairs(self.credits.objects) do
        object.dead = true
      end
      self.credits:update(0)
    end)
  end}

  self.in_credits = true
  Text2{group = self.credits, x = 60, y = 20, lines = {{text = '[bg10]main dev: ', font = pixul_font}}}
  Button{group = self.credits, x = 117, y = 20, button_text = 'a327ex', fg_color = 'bg10', bg_color = 'bg', credits_button = true, action = function(b) open_url(b, 'https://store.steampowered.com/dev/a327ex/') end}
  Text2{group = self.credits, x = 60, y = 50, lines = {{text = '[bg10]mobile: ', font = pixul_font}}}
  Button{group = self.credits, x = 144, y = 50, button_text = 'David Khachaturov', fg_color = 'bg10', bg_color = 'bg', credits_button = true, action = function(b) open_url(b, 'https://davidobot.net/') end}
  Text2{group = self.credits, x = 60, y = 80, lines = {{text = '[blue]libraries: ', font = pixul_font}}}
  Button{group = self.credits, x = 113, y = 80, button_text = 'love2d', fg_color = 'bluem5', bg_color = 'blue', credits_button = true, action = function(b) open_url(b, 'https://love2d.org') end}
  Button{group = self.credits, x = 170, y = 80, button_text = 'bakpakin', fg_color = 'bluem5', bg_color = 'blue', credits_button = true, action = function(b) open_url(b, 'https://github.com/bakpakin/binser') end}
  Button{group = self.credits, x = 237, y = 80, button_text = 'davisdude', fg_color = 'bluem5', bg_color = 'blue', credits_button = true, action = function(b) open_url(b, 'https://github.com/davisdude/mlib') end}
  Button{group = self.credits, x = 306, y = 80, button_text = 'tesselode', fg_color = 'bluem5', bg_color = 'blue', credits_button = true, action = function(b) open_url(b, 'https://github.com/tesselode/ripple') end}
  Text2{group = self.credits, x = 60, y = 110, lines = {{text = '[green]music: ', font = pixul_font}}}
  Button{group = self.credits, x = 100, y = 110, button_text = 'kubbi', fg_color = 'greenm5', bg_color = 'green', credits_button = true, action = function(b) open_url(b, 'https://kubbimusic.com/album/ember') end}
  Text2{group = self.credits, x = 60, y = 140, lines = {{text = '[yellow]sounds: ', font = pixul_font}}}
  Button{group = self.credits, x = 135, y = 140, button_text = 'sidearm studios', fg_color = 'yellowm5', bg_color = 'yellow', credits_button = true, action = function(b)
    open_url(b, 'https://sidearm-studios.itch.io/ultimate-sound-fx-bundle') end}
  Button{group = self.credits, x = 217, y = 140, button_text = 'justinbw', fg_color = 'yellowm5', bg_color = 'yellow', credits_button = true, action = function(b)
    open_url(b, 'https://freesound.org/people/JustinBW/sounds/80921/') end}
  Button{group = self.credits, x = 279, y = 140, button_text = 'jcallison', fg_color = 'yellowm5', bg_color = 'yellow', credits_button = true, action = function(b)
    open_url(b, 'https://freesound.org/people/jcallison/sounds/258269/') end}
  Button{group = self.credits, x = 342, y = 140, button_text = 'hybrid_v', fg_color = 'yellowm5', bg_color = 'yellow', credits_button = true, action = function(b)
    open_url(b, 'https://freesound.org/people/Hybrid_V/sounds/321215/') end}
  Button{group = self.credits, x = 427, y = 140, button_text = 'womb_affliction', fg_color = 'yellowm5', bg_color = 'yellow', credits_button = true, action = function(b)
    open_url(b, 'https://freesound.org/people/womb_affliction/sounds/376532/') end}
  Button{group = self.credits, x = 106, y = 160, button_text = 'bajko', fg_color = 'yellowm5', bg_color = 'yellow', credits_button = true, action = function(b)
    open_url(b, 'https://freesound.org/people/bajko/sounds/399656/') end}
  Button{group = self.credits, x = 157, y = 160, button_text = 'benzix2', fg_color = 'yellowm5', bg_color = 'yellow', credits_button = true, action = function(b)
    open_url(b, 'https://freesound.org/people/benzix2/sounds/467951/') end}
  Button{group = self.credits, x = 204, y = 160, button_text = 'lord', fg_color = 'yellowm5', bg_color = 'yellow', credits_button = true, action = function(b)
    open_url(b, 'https://store.steampowered.com/developer/T_TGames') end}
  Button{group = self.credits, x = 262, y = 160, button_text = 'InspectorJ', fg_color = 'yellowm5', bg_color = 'yellow', credits_button = true, action = function(b)
    open_url(b, 'https://freesound.org/people/InspectorJ/sounds/458586/') end}
  Text2{group = self.credits, x = 70, y = 190, lines = {{text = '[red]playtesters: ', font = pixul_font}}}
  Button{group = self.credits, x = 130, y = 190, button_text = 'Jofer', fg_color = 'redm5', bg_color = 'red', credits_button = true, action = function(b) 
    open_url(b, 'https://twitter.com/JofersGames') end}
  Button{group = self.credits, x = 172, y = 190, button_text = 'ekun', fg_color = 'redm5', bg_color = 'red', credits_button = true, action = function(b) 
    open_url(b, 'https://twitter.com/ekunenuke') end}
  Button{group = self.credits, x = 224, y = 190, button_text = 'cvisy_GN', fg_color = 'redm5', bg_color = 'red', credits_button = true, action = function(b) 
    open_url(b, 'https://twitter.com/cvisy_GN') end}
  Button{group = self.credits, x = 292, y = 190, button_text = 'Blue Fairy', fg_color = 'redm5', bg_color = 'red', credits_button = true, action = function(b) 
    open_url(b, 'https://twitter.com/blue9fairy') end}
  Button{group = self.credits, x = 362, y = 190, button_text = 'Phil Blank', fg_color = 'redm5', bg_color = 'red', credits_button = true, action = function(b) 
    open_url(b, 'https://twitter.com/PhilBlankGames') end}
  Button{group = self.credits, x = 440, y = 190, button_text = 'DefineDoddy', fg_color = 'redm5', bg_color = 'red', credits_button = true, action = function(b) 
    open_url(b, 'https://twitter.com/DefineDoddy') end}
  Button{group = self.credits, x = 140, y = 210, button_text = 'Ge0force', fg_color = 'redm5', bg_color = 'red', credits_button = true, action = function(b) 
    open_url(b, 'https://twitter.com/Ge0forceBE') end}
  Button{group = self.credits, x = 193, y = 210, button_text = 'Vlad', fg_color = 'redm5', bg_color = 'red', credits_button = true, action = function(b) 
    open_url(b, 'https://twitter.com/thecryru') end}
  Button{group = self.credits, x = 258, y = 210, button_text = 'Yongmin Park', fg_color = 'redm5', bg_color = 'red', credits_button = true, action = function(b) 
    open_url(b, 'https://twitter.com/yongminparks') end}
end


--gold is the global gold variable
--need to sum the gold gained, then display it visually in 2 seconds
--so create a list of +gold events, then display them one by one

--not satisfying, numbers aren't understandable
--maybe just have the total gold # on screen, then add the gold gained to it
--and have a popup with the place the gold is from ('interest', 'heart of gold')
--should have round end gold here too
function Arena:gain_gold(duration)
  -- Pay out once per level, whichever end-of-level path fires first.
  if self.gold_granted then return end
  self.gold_granted = true

  self.gold_events = {}
  self.bonus_gold = 0
  self.stacks_of_interest = 0
  self.total_interest = 0
  self.gold_gained = self.gold_gained or 0
  self.gold_picked_up = self.gold_picked_up or 0

  -- In the WorldManager flow the team roster and floor-gold pickups live on
  -- main.current (the WorldManager), not on the level itself.
  local starting_units = self.starting_units
    or (main.current and main.current.starting_units) or {}
  if main.current and main.current ~= self and (main.current.gold_picked_up or 0) > 0 then
    self.gold_picked_up = self.gold_picked_up + main.current.gold_picked_up
    main.current.gold_picked_up = 0
  end

  local event = nil

  --empty event first 
  event = {type = 'start', amount = 0}
  table.insert(self.gold_events, event)

  --base gold gain
  local amount = GOLD_PER_ROUND(self.level)
  local boss_round_index = table.find(BOSS_ROUNDS, self.level)
  if boss_round_index then
    amount = GOLD_FOR_BOSS_ROUND[boss_round_index]
  end

  event = {type = 'gained', amount = amount}
  table.insert(self.gold_events, event)

  self.has_treasury = false
  for _, unit in ipairs(starting_units) do
    for _, item in pairs(unit.items) do
      if item.name == 'heartofgold' then
        event = {type = 'bonus gold', amount = item.stats.gold}
        table.insert(self.gold_events, event)
      end
      if item.name == 'stockmarket' then
        event = {type = 'interest', amount = 1}
        table.insert(self.gold_events, event)
      end
      -- Treasury set grants flat bonus gold each round (no interest changes).
      if item.sets then
        for _, s in ipairs(item.sets) do
          if s == ITEM_SET.TREASURY then self.has_treasury = true end
        end
      end
    end
  end
  if self.has_treasury then
    table.insert(self.gold_events, {type = 'treasury', amount = TREASURY_GOLD_PER_ROUND})
  end

  if self.gold_picked_up > 0 then
    event = {type = 'picked up', amount = self.gold_picked_up}
    table.insert(self.gold_events, event)
    self.gold_picked_up = 0
  end

  if self.gold_gained > 0 then
    event = {type = 'gained', amount = self.gold_gained}
    table.insert(self.gold_events, event)
    self.gold_gained = 0
  end

  if #self.gold_events == 0 then
    return
  end

  local final_event = {type = 'final', amount = 0}
  table.insert(self.gold_events, final_event)

  -- Grant all gold NOW; the timed events below are display-only. Boss levels
  -- have no death cascade, so they transition to the buy screen within
  -- ~0.35s — before the staggered events used to fire — which silently ate
  -- the whole payout. Resolved in order so interest sees the running total.
  for _, ev in ipairs(self.gold_events) do
    ev.resolved = self:resolve_gold_event(ev)
    gold = gold + ev.resolved
  end
  Stats_Max_Gold()

  --create a trigger to show each gold event over time
  --have to cancel when the table is empty
  local timePerEvent = duration / #self.gold_events
  trigger:every(timePerEvent, function()
    self:process_gold_event()
  end, #self.gold_events)

end

-- Gold value of a single event against the current global gold total.
function Arena:resolve_gold_event(event)
  if event.type == 'interest' then
    return event.amount * math.min(MAX_INTEREST, math.floor(gold * INTEREST_AMOUNT))
  elseif event.type == 'start' or event.type == 'final' then
    return 0
  end
  return event.amount or 0
end


function Arena:process_gold_event()
  self:clear_gold()
  if #self.gold_events == 0 then
    print('no more gold events')
    return
  end
  local event = table.remove(self.gold_events, 1)

  -- Display only: the gold itself was granted upfront in gain_gold.
  local plusgold = event.resolved or 0
  local plusgoldtext = nil
  if event.type ~= 'start' and event.type ~= 'final' then
    plusgoldtext = '[wavy_mid, yellow[0]]' .. tostring(plusgold) .. ' ' .. event.type
  end

  self:draw_gold(plusgold, plusgoldtext)
  self:randomize_plusgold_text_offset()

  -- Only events that actually granted gold make noise; the start/final
  -- bookkeeping events were playing the same sound for nothing.
  if plusgold > 0 then
    gold2:play{pitch = random:float(0.95, 1.05), volume = 1}
  end
end

--we want to show the gained gold, and the total gold
--and the total gold includes all the previous gold gains
-- the final event will add in the last gold gain to the total gold
--and everything will add up
function Arena:draw_gold(plusgold, plusgoldtext)
  local text_content = '[wavy_mid, yellow[0]' .. tostring(math.floor(gold)) .. ' gold '
  self.gold_text = Text({{text = text_content, font = fat_font, alignment = 'center'}}, global_text_tags)

  if plusgold == 0 then return end
  if plusgoldtext == nil then return end

  self.plusgold_text = Text({{text = plusgoldtext, font = pixul_font, alignment = 'center'}}, global_text_tags)
  
end

function Arena:randomize_plusgold_text_offset()
  local sign_x = random:float(0, 1)
  if sign_x < 0.5 then sign_x = -1 else sign_x = 1 end
  local sign_y = random:float(0, 1)
  if sign_y < 0.5 then sign_y = -1 else sign_y = 1 end

  self.plusgold_text_offset_x = random:float(0, 20) * sign_x
  self.plusgold_text_offset_y = random:float(20, 30) * sign_y
end

function Arena:clear_gold()
  self.gold_text = nil
  self.plusgold_text = nil
end

function Arena:set_timer_text()
  self.timer_text = Text({{text = '[wavy_mid, yellow[0] ' .. tostring(math.floor(self.time_elapsed)) .. 's', font = pixul_font, alignment = 'center'}}, global_text_tags)
end

function Arena:update_units_with_combat_data()
  Helper.Unit:update_units_with_combat_data(self)
end




function Arena:demo_end()
  self.won = true

  trigger:after(2.5, function()
    self.win_text = Text2{group = self.ui, x = gw/2 + 40 + self.offset_x, y = gh/2 - 69 + self.offset_y, force_update = true, lines = {{text = '[wavy_mid, cbyc2]congratulations!', font = fat_font, alignment = 'center'}}}
    self.win_text2 = Text2{group = self.ui, x = gw/2 + 40 + self.offset_x, y = gh/2 + 20 + self.offset_y, force_update = true, lines = {
      {text = "[fg]end of the demo", font = pixul_font, alignment = 'center', height_multiplier = 1.24},
      {text = "[fg]thanks for playing!", font = pixul_font, alignment = 'center', height_multiplier = 1.24},
    }}

    -- self.build_text = Text2{group = self.ui, x = 40, y = 20, force_update = true, lines = {{text = "[wavy_mid, fg]your build", font = pixul_font, alignment = 'center'}}}

    -- for i, unit in ipairs(self.units) do
    --   CharacterCard{group = self.main, x = x + (i-1)*(CHARACTER_CARD_WIDTH+CHARACTER_CARD_SPACING), y = y, unit = unit, character = unit.character, i = i, parent = self}
    -- end
  end)
end

-- End-of-run screen shown when the player beats the final boss currently in
-- the game (NUMBER_OF_ROUNDS = 11). All-yellow, wavy animated text. Bumps
-- current_new_game_plus, unlocks the next NG+ tier if applicable, and offers
-- a Restart button that starts a fresh run at the new NG+.
function Arena:on_run_complete()
  if self.run_complete then return end
  self.run_complete = true
  self.won = true
  locked_state = false

  if CrashLog and CrashLog.log_event then
    CrashLog.log_event('level_end', CrashLog.snapshot_level(self, 'run_complete'))
  end

  -- Record the NG+ tier just completed before we bump current_new_game_plus
  -- for the next run. Drives the ng_plus_<n> achievements.
  if USER_STATS then
    local completed = current_new_game_plus or 0
    if (USER_STATS.max_ng_plus_completed or -1) < completed then
      USER_STATS.max_ng_plus_completed = completed
    end
  end

  -- Track whether this win unlocks a new NG+ tier (player reached the cap).
  local newly_unlocked = (current_new_game_plus == new_game_plus)
  if newly_unlocked then
    new_game_plus = new_game_plus + 1
    state.new_game_plus = new_game_plus
  end
  current_new_game_plus = current_new_game_plus + 1
  state.current_new_game_plus = current_new_game_plus
  max_units = MAX_UNITS

  if Check_All_Achievements then Check_All_Achievements() end

  system.save_run()
  system.save_state()

  -- Slow time and music to settle the moment, matching on_win().
  trigger:tween(1, _G, {slow_amount = 0}, math.linear, function() slow_amount = 0 end, 'slow_amount')
  trigger:tween(1, _G, {music_slow_amount = 0}, math.linear, function() music_slow_amount = 0 end, 'music_slow_amount')

  -- Headline: yellow, wavy, big font.
  self.win_text = Text2{group = self.ui,
    x = gw/2 + self.offset_x, y = gh/2 - 30 + self.offset_y,
    force_update = true,
    lines = {
      {text = '[wavy_mid, yellow]you win!', font = fat_font, alignment = 'center'},
    },
  }

  -- NG+ status appears a beat later so the headline has room to land.
  trigger:after(1.2, function()
    local ng_line
    if newly_unlocked then
      ng_line = '[wavy_mid, yellow]NG+' .. tostring(current_new_game_plus) .. ' unlocked!'
    else
      ng_line = '[wavy_mid, yellow]NG+' .. tostring(current_new_game_plus) .. ' continues...'
    end

    self.win_text2 = Text2{group = self.ui,
      x = gw/2 + self.offset_x, y = gh/2 + 15 + self.offset_y,
      force_update = true,
      lines = {
        {text = ng_line, font = pixul_font, alignment = 'center', height_multiplier = 1.5},
        {text = '[wavy_mid, yellow]thanks for playing!', font = pixul_font, alignment = 'center', height_multiplier = 2.0},
      },
    }

    -- Winning the final boss kicks back to the main menu rather than
    -- auto-starting a fresh run. The next run begins from the menu.
    Button{group = self.ui,
      x = gw/2 + self.offset_x, y = gh - 30 + self.offset_y,
      force_update = true,
      button_text = 'main menu',
      fg_color = 'yellowm5',
      bg_color = 'yellow',
      action = function()
        ui_transition2:play{pitch = random:float(0.95, 1.05), volume = 0.5}
        TransitionEffect{group = main.transitions, x = gw/2, y = gh/2,
          color = state.dark_transitions and bg[-2] or fg[0],
          transition_action = function()
            main:add(MainMenu 'main_menu')
            main:go_to('main_menu')
          end,
        }
      end,
    }
  end)
end

--on game win (beat final boss)
function Arena:on_win()
  self:gain_gold(ARENA_TRANSITION_TIME)

  if not self.win_text and not self.win_text2 then
    -- input:set_mouse_visible(true)
    self.won = true
    locked_state = false

    if CrashLog and CrashLog.log_event then
      CrashLog.log_event('level_end', CrashLog.snapshot_level(self, 'run_complete'))
    end

    if current_new_game_plus == new_game_plus then
      new_game_plus = new_game_plus + 1
      state.new_game_plus = new_game_plus
    end
    current_new_game_plus = current_new_game_plus + 1
    state.current_new_game_plus = current_new_game_plus
    max_units = MAX_UNITS

    system.save_run()
    trigger:tween(1, _G, {slow_amount = 0}, math.linear, function() slow_amount = 0 end, 'slow_amount')
    trigger:tween(1, _G, {music_slow_amount = 0}, math.linear, function() music_slow_amount = 0 end, 'music_slow_amount')
    -- trigger:tween(4, camera, {x = gw/2 + self.offset_x, y = gh/2 + self.offset_y, r = 0}, math.linear, function() camera.x, camera.y, camera.r = gw/2 + self.offset_x, gh/2 + self.offset_y, 0 end)
    self.win_text = Text2{group = self.ui, x = gw/2 + 40 + self.offset_x, y = gh/2 - 69 + self.offset_y, force_update = true, lines = {{text = '[wavy_mid, cbyc2]congratulations!', font = fat_font, alignment = 'center'}}}
    trigger:after(2.5, function()
      local open_url = function(b, url)
        ui_switch2:play{pitch = random:float(0.95, 1.05), volume = 0.5}
        b.spring:pull(0.2, 200, 10)
        b.selected = true
        ui_switch1:play{pitch = random:float(0.95, 1.05), volume = 0.5}
        system.open_url(url)
      end

      self.build_text = Text2{group = self.ui, x = 40, y = 20, force_update = true, lines = {{text = "[wavy_mid, fg]your build", font = pixul_font, alignment = 'center'}}}
      for i, unit in ipairs(self.units) do
        CharacterPart{group = self.ui, x = 20, y = 40 + (i-1)*19, unit = unit, character = unit.character, level = unit.level, force_update = true, cant_click = true, parent = self}
        Text2{group = self.ui, x = 20 + 14 + pixul_font:get_text_width(unit.character)/2, y = 40 + (i-1)*19, force_update = true, lines = {
          {text = '[' .. character_color_strings[unit.character] .. ']' .. unit.character, font = pixul_font, alignment = 'left'}
        }}
      end
      for i, passive in ipairs(self.passives) do
        ItemCard{group = self.ui, x = 120 + (i-1)*30, y = 20, w = ITEM_CARD_WIDTH, h = ITEM_CARD_HEIGHT, sx = 0.75, sy = 0.75, force_update = true, passive = passive.passive , level = passive.level, xp = passive.xp, parent = self}
      end

      if current_new_game_plus == 8 then
        if current_new_game_plus == new_game_plus then
          new_game_plus = 7
          state.new_game_plus = new_game_plus
        end
        current_new_game_plus = 7
        state.current_new_game_plus = current_new_game_plus
        max_units = MAX_UNITS

        self.win_text2 = Text2{group = self.ui, x = gw/2 + 40 + self.offset_x, y = gh/2 + 20 + self.offset_y, force_update = true, lines = {
          {text = "[fg]now you've really beaten the game!", font = pixul_font, alignment = 'center', height_multiplier = 1.24},
          {text = "[fg]thanks a lot for playing it and completing it entirely!", font = pixul_font, alignment = 'center', height_multiplier = 1.24},
          {text = "[fg]this game was inspired by:", font = pixul_font, alignment = 'center', height_multiplier = 3.5},
          {text = "[fg]so check them out! and to get more games like this:", font = pixul_font, alignment = 'center', height_multiplier = 3.5},
          {text = "[wavy_mid, yellow]thanks for playing!", font = pixul_font, alignment = 'center'},
        }}
        SteamFollowButton{group = self.ui, x = gw/2 + 40 + self.offset_x, y = gh/2 + 58 + self.offset_y, force_update = true}
        Button{group = self.ui, x = gw - 40, y = gh - 44, force_update = true, button_text = 'credits', fg_color = 'bg10', bg_color = 'bg', action = function() self:create_credits() end}
        Button{group = self.ui, x = gw - 39, y = gh - 20, force_update = true, button_text = '  loop  ', fg_color = 'bg10', bg_color = 'bg', action = function() self:endless() end}
        self.try_loop_text = Text2{group = self.ui, x = gw - 144, y = gh - 20, force_update = true, lines = {
          {text = '[bg10]continue run (+difficulty):', font = pixul_font},
        }}
        Button{group = self.ui, x = gw/2 - 50 + 40, y = gh/2 + 12, force_update = true, button_text = 'nimble quest', fg_color = 'bluem5', bg_color = 'blue', action = function(b) open_url(b, 'https://store.steampowered.com/app/259780/Nimble_Quest/') end}
        Button{group = self.ui, x = gw/2 + 50 + 40, y = gh/2 + 12, force_update = true, button_text = 'dota underlords', fg_color = 'bluem5', bg_color = 'blue', action = function(b) open_url(b, 'https://store.steampowered.com/app/1046930/Dota_Underlords/') end}

      else
        self.win_text2 = Text2{group = self.ui, x = gw/2 + 40 + self.offset_x, y = gh/2 + 5 + self.offset_y, force_update = true, lines = {
          {text = "[fg]you've beaten the game!", font = pixul_font, alignment = 'center', height_multiplier = 1.24},
          {text = "[fg]if you liked it:", font = pixul_font, alignment = 'center', height_multiplier = 3.5},
          {text = "[fg]and if you liked the music:", font = pixul_font, alignment = 'center', height_multiplier = 3.5},
          {text = "[wavy_mid, yellow]thanks for playing!", font = pixul_font, alignment = 'center'},
        }}
        --[[
        self.win_text2 = Text2{group = self.ui, x = gw/2 + 40, y = gh/2 + 20, force_update = true, lines = {
          {text = "[fg]you've beaten the game!", font = pixul_font, alignment = 'center', height_multiplier = 1.24},
          {text = "[fg]i made this game in 3 months as a dev challenge", font = pixul_font, alignment = 'center', height_multiplier = 1.24},
          {text = "[fg]and i'm happy with how it turned out!", font = pixul_font, alignment = 'center', height_multiplier = 1.24},
          {text = "[fg]if you liked it too and want to play more games like this:", font = pixul_font, alignment = 'center', height_multiplier = 4},
          {text = "[fg]i will release more games this year, so stay tuned!", font = pixul_font, alignment = 'center', height_multiplier = 1.4},
          {text = "[wavy_mid, yellow]thanks for playing!", font = pixul_font, alignment = 'center'},
        }}
        ]]--
        SteamFollowButton{group = self.ui, x = gw/2 + 40 + self.offset_x, y = gh/2 - 10 + self.offset_y, force_update = true}
        Button{group = self.ui, x = gw/2 + 40 + self.offset_x, y = gh/2 + 33 + self.offset_y, force_update = true, button_text = 'buy the soundtrack!', fg_color = 'greenm5', bg_color = 'green', action = function(b) open_url(b, 'https://kubbimusic.com/album/ember') end}
        Button{group = self.ui, x = gw - 40, y = gh - 44, force_update = true, button_text = '  loop  ', fg_color = 'bg10', bg_color = 'bg', action = function() self:endless() end}
        RestartButton{group = self.ui, x = gw - 40, y = gh - 20, force_update = true}
        self.try_loop_text = Text2{group = self.ui, x = gw - 200, y = gh - 44, force_update = true, lines = {
          {text = '[bg10]continue run (+difficulty, +1 max snake size):', font = pixul_font},
        }}
        self.try_ng_text = Text2{group = self.ui, x = gw - 187, y = gh - 20, force_update = true, lines = {
          {text = '[bg10]new run (+difficulty, +1 max snake size):', font = pixul_font},
        }}
        self.credits_button = Button{group = self.ui, x = gw - 40, y = gh - 68, force_update = true, button_text = 'credits', fg_color = 'bg10', bg_color = 'bg', action = function() self:create_credits() end}
      end
    end)

    if current_new_game_plus == 2 then
      state.achievement_new_game_1 = true
      system.save_state()
    end

    if current_new_game_plus == 8 then
      state.achievement_new_game_5 = true
      system.save_state()
    end
  end

end

function Arena:spawn_n_critters(p, j, n, pass, parent)
  self.spawning_enemies = true
  if self.died then return end
  if self.arena_clear_text then return end
  if self.quitting then return end
  if self.won then return end
  if self.choosing_passives then return end
  if n and n <= 0 then return end

  j = j or 1
  n = n or 4
  self.last_spawn_enemy_time = love.timer.getTime()
  local check_circle = Circle(0, 0, 2)
  self.t:every(0.1, function()
    local o = self.spawn_offsets[(self.t:get_every_iteration('spawn_enemies_' .. j) % 5) + 1]
    SpawnEffect{group = self.effects, x = p.x + o.x, y = p.y + o.y, action = function(x, y)
      if not pass then
        check_circle:move_to(x, y)
        local objects = self.main:get_objects_in_shape(check_circle, {Enemy, EnemyCritter, Critter, Player})
        if #objects > 0 then self.enemy_spawns_prevented = self.enemy_spawns_prevented + 1; return end
      end
      critter3:play{pitch = random:float(0.8, 1.2), volume = 0.8}
      parent.summons = parent.summons + 1
      EnemyCritter{group = self.main, x = x, y = y, color = grey[0], r = random:float(0, 2*math.pi), v = 10, parent = parent}

    end}
  end, n, function() self.spawning_enemies = false end, 'spawn_enemies_' .. j)
end



function Arena:activate_enemies()
  if self.transition_complete and self.enemies_spawned then
    -- Activate all enemies in the arena
    local enemies = self.main:get_objects_by_classes(main.current.enemies)
    for _, enemy in ipairs(enemies) do
      if enemy and not enemy.dead then
        enemy.t:after(0.5, function()
          enemy.transition_active = true
          enemy.idleTimer = INITIAL_ENEMY_IDLE_TIME
        end)
      end
    end
  end
end

function Arena:set_transition_complete()
  self.transition_complete = true
  self:activate_enemies()
end