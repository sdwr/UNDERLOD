MainMenu = Object:extend()
MainMenu.__class_name = 'MainMenu'
MainMenu:implement(State)
MainMenu:implement(GameObject)
function MainMenu:init(name)
  self:init_state(name)
  self:init_game_object()
end


function MainMenu:on_enter(from)
  slow_amount = 1
  trigger:tween(2, main_song_instance, {volume = 0.5, pitch = 1}, math.linear)

  -- Set cursor to simple mode for main menu
  set_cursor_simple()
  self.run_autobattle = false

  --steam.friends.setRichPresence('steam_display', '#StatusFull')
  --steam.friends.setRichPresence('text', 'Main Menu')

  self.floor = Group()
  self.main = Group():set_as_physics_world(32, 0, 0, {'troop', 'enemy', 'projectile', 'enemy_projectile', 'force_field', 'ghost'})
  self.post_main = Group()
  self.effects = Group()
  self.main_ui = Group():no_camera()
  self.ui = Group()
  self.options_ui = Group():no_camera()
  self.main:disable_collision_between('troop', 'projectile')
  self.main:disable_collision_between('projectile', 'projectile')
  self.main:disable_collision_between('projectile', 'enemy_projectile')
  self.main:disable_collision_between('projectile', 'enemy')
  self.main:disable_collision_between('enemy_projectile', 'enemy')
  self.main:disable_collision_between('enemy_projectile', 'enemy_projectile')
  self.main:disable_collision_between('troop', 'force_field')
  self.main:disable_collision_between('projectile', 'force_field')
  self.main:disable_collision_between('ghost', 'troop')
  self.main:disable_collision_between('ghost', 'projectile')
  self.main:disable_collision_between('ghost', 'enemy')
  self.main:disable_collision_between('ghost', 'enemy_projectile')
  self.main:disable_collision_between('ghost', 'ghost')
  self.main:disable_collision_between('ghost', 'force_field')
  self.main:enable_trigger_between('projectile', 'enemy')
  self.main:enable_trigger_between('troop', 'enemy_projectile')
  self.main:enable_trigger_between('enemy_projectile', 'enemy')
  self.main:enable_trigger_between('troop', 'ghost')
  self.main:enable_trigger_between('enemy', 'troop')

  self.damage_dealt = 0
  self.damage_taken = 0

  self.troops = troop_classes
  self.enemies = enemy_classes
  self.friendlies = friendly_classes
  self.enemies_without_critters = enemy_classes_without_critters
  self.friendlies_without_critters = friendly_classes_without_critters

  self.units = {}

  -- Initialize Helper system for unit functionality
  if not Helper.initialized then
    Helper:init()
  end

  -- Spawn solids and player
  self.x1, self.y1 = gw/2 - 0.8*gw/2, gh/2 - 0.8*gh/2
  self.x2, self.y2 = gw/2 + 0.8*gw/2, gh/2 + 0.8*gh/2
  self.w, self.h = self.x2 - self.x1, self.y2 - self.y1
  Wall{group = self.main, vertices = math.to_rectangle_vertices(-40, -40, self.x1, gh + 40), color = bg[-1]}
  Wall{group = self.main, vertices = math.to_rectangle_vertices(self.x2, -40, gw + 40, gh + 40), color = bg[-1]}
  Wall{group = self.main, vertices = math.to_rectangle_vertices(self.x1, -40, self.x2, self.y1), color = bg[-1]}
  Wall{group = self.main, vertices = math.to_rectangle_vertices(self.x1, self.y2, self.x2, gh + 40), color = bg[-1]}
  WallCover{group = self.post_main, vertices = math.to_rectangle_vertices(-40, -40, self.x1, gh + 40), color = bg[-1]}
  WallCover{group = self.post_main, vertices = math.to_rectangle_vertices(self.x2, -40, gw + 40, gh + 40), color = bg[-1]}
  WallCover{group = self.post_main, vertices = math.to_rectangle_vertices(self.x1, -40, self.x2, self.y1), color = bg[-1]}
  WallCover{group = self.post_main, vertices = math.to_rectangle_vertices(self.x1, self.y2, self.x2, gh + 40), color = bg[-1]}

  self.t:every(0.375, function()
    local p = random:table(star_positions)
    Star{group = star_group, x = p.x, y = p.y}
  end)

  if self.run_autobattle then
    self.autobattle = MainMenuAutoBattle{group = self.main}
  end

  self.title_text = Text({{text = '[wavy_mid, fg]UNDERLOD', font = fat_font, alignment = 'center'}}, global_text_tags)
  local run = system.load_run()
  system.load_stats()

  --continue game
  if(run and not not next(run)) then
    self.arena_continue_button = Button{group = self.main_ui, x = 52, y = gh/2 + 12, force_update = true, button_text = 'continue',  fg_color = 'bg10', bg_color = 'bg', action = function(b)
      ui_transition2:play{pitch = random:float(0.95, 1.05), volume = 0.5}
      ui_switch2:play{pitch = random:float(0.95, 1.05), volume = 0.5}
      ui_switch1:play{pitch = random:float(0.95, 1.05), volume = 0.5}
      TransitionEffect{group = main.transitions, x = gw/2, y = gh/2, color = state.dark_transitions and bg[-2] or fg[0], transition_action = function()
        self.transitioning = true
        slow_amount = 1
        run_passive_pool = run.run_passive_pool or {
          'centipede', 'ouroboros_technique_r', 'ouroboros_technique_l', 'amplify', 'resonance', 'ballista', 'call_of_the_void', 'crucio', 'speed_3', 'damage_4', 'shoot_5', 'death_6', 'lasting_7',
          'defensive_stance', 'offensive_stance', 'kinetic_bomb', 'porcupine_technique', 'last_stand', 'seeping', 'deceleration', 'annihilation', 'malediction', 'hextouch', 'whispers_of_doom',
          'tremor', 'heavy_impact', 'fracture', 'meat_shield', 'hive', 'baneling_burst', 'blunt_arrow', 'explosive_arrow', 'divine_machine_arrow', 'chronomancy', 'awakening', 'divine_punishment',
          'assassination', 'flying_daggers', 'ultimatum', 'magnify', 'echo_barrage', 'unleash', 'reinforce', 'payback', 'enchanted', 'freezing_field', 'burning_field', 'gravity_field', 'magnetism',
          'insurance', 'dividends', 'berserking', 'unwavering_stance', 'unrelenting_stance', 'blessing', 'haste', 'divine_barrage', 'orbitism', 'psyker_orbs', 'psychosink', 'rearm', 'taunt', 'construct_instability',
          'intimidation', 'vulnerability', 'temporal_chains', 'ceremonial_dagger', 'homing_barrage', 'critical_strike', 'noxious_strike', 'infesting_strike', 'burning_strike', 'lucky_strike', 'healing_strike', 'stunning_strike',
          'silencing_strike', 'culling_strike', 'lightning_strike', 'psycholeak', 'divine_blessing', 'hardening', 'kinetic_strike',
        }
        current_new_game_plus = run.current_new_game_plus or current_new_game_plus or 0
        Helper.Unit.team_saves = run.team_saves or {{}, {}, {}, {}}
        system.save_state()
        run_time = run.time or 0
        locked_state = run.locked_state

        --need to increment loop for NG+ ?
        -- A saved run resumes where it was: a level started is played
        -- again from its first wave with the same tree; one not started yet
        -- is back on the level list, selected, with its tree.
        local pr = type(run.prestige_run) == 'table' and run.prestige_run or nil
        -- a run saved under the ten-level layout names a level that is now
        -- another one: it is dropped, and the level list opens
        if pr and not Prestige.run_current(pr) then pr = nil end
        -- Taken up first: a run saved under an older tree loses the nodes
        -- that are gone, gets their points back and is no longer started,
        -- so it opens on the level list to spend them.
        if pr and pr.level then Prestige.resume(pr) end
        if run.level and run.units and #run.units > 0 and pr and pr.started then
          main:add(WorldManager'world_manager')
          main:go_to('world_manager', run)
        else
          Go_To_Level_List()
        end
      end, text = Text({{text = '[wavy, ' .. tostring(state.dark_transitions and 'fg' or 'bg') .. ']starting...', font = pixul_font, alignment = 'center'}}, global_text_tags)}
    end}
  end
  --start new game
  self.new_game_label = Text({{text = '[wavy_mid, bg10]new run:', font = pixul_font, alignment = 'left'}}, global_text_tags)

  self.arena_run_button_normal = Button{group = self.main_ui, x = 110, y = gh/2 - 10, force_update = true, button_text = 'normal', fg_color = 'bg10', bg_color = 'bg', action = function(b)
    state.difficulty = 'normal'
    ui_transition2:play{pitch = random:float(0.95, 1.05), volume = 0.5}
    ui_switch2:play{pitch = random:float(0.95, 1.05), volume = 0.5}
    ui_switch1:play{pitch = random:float(0.95, 1.05), volume = 0.5}
    TransitionEffect{group = main.transitions, x = gw/2, y = gh/2, color = state.dark_transitions and bg[-2] or fg[0], transition_action = function()
      self.transitioning = true
      -- The game starts on the level list: pick a level there and begin.
      Go_To_Level_List()
    end}
  end}

  -- NG+ selector (replaces the old 'hard' button). Plays at the currently
  -- selected NG+ level when the normal button is pressed. Each level adds
  -- +10% enemy hp and dmg; the next level unlocks automatically by winning.
  local NG_PLUS_MAX = 7

  local function refresh_ng_label()
    if self.ng_plus_label and self.ng_plus_label.text then
      self.ng_plus_label.text:set_text({{text = '[bg10]NG+' .. tostring(current_new_game_plus or 0), font = pixul_font, alignment = 'center'}})
    end
  end

  local function ng_locked_toast()
    if not self.ng_plus_locked_info then
      self.ng_plus_locked_info = InfoText{group = self.ui}
    end
    self.ng_plus_locked_info:activate({
      {text = '[fg]beat NG+' .. tostring(new_game_plus or 0) .. ' to unlock', font = pixul_font, alignment = 'center'},
    }, nil, nil, nil, nil, 16, 4, nil, 2)
    self.ng_plus_locked_info.x, self.ng_plus_locked_info.y = gw/2, gh/2 + 10
    self.t:after(2, function()
      if self.ng_plus_locked_info then
        self.ng_plus_locked_info:deactivate()
        self.ng_plus_locked_info.dead = true
        self.ng_plus_locked_info = nil
      end
    end, 'ng_plus_locked_info')
    error1:play{pitch = random:float(0.95, 1.05), volume = 0.5}
  end

  self.ng_plus_down_button = Button{group = self.main_ui, x = 152, y = gh/2 - 10, w = 18, force_update = true, button_text = '-', fg_color = 'fg', bg_color = 'bg', action = function(b)
    if (current_new_game_plus or 0) <= 0 then return end
    ui_switch1:play{pitch = random:float(0.95, 1.05), volume = 0.5}
    b.spring:pull(0.2, 200, 10)
    b.selected = true
    current_new_game_plus = math.clamp((current_new_game_plus or 0) - 1, 0, NG_PLUS_MAX)
    state.current_new_game_plus = current_new_game_plus
    refresh_ng_label()
  end}

  self.ng_plus_label = Text2{group = self.main_ui, x = 183, y = gh/2 - 10, force_update = true,
    lines = {{text = '[bg10]NG+' .. tostring(current_new_game_plus or 0), font = pixul_font, alignment = 'center'}}}

  self.ng_plus_up_button = Button{group = self.main_ui, x = 215, y = gh/2 - 10, w = 18, force_update = true, button_text = '+', fg_color = 'fg', bg_color = 'bg', action = function(b)
    local target = (current_new_game_plus or 0) + 1
    if target > NG_PLUS_MAX then return end
    ui_switch1:play{pitch = random:float(0.95, 1.05), volume = 0.5}
    b.spring:pull(0.2, 200, 10)
    b.selected = true
    if target > (new_game_plus or 0) then
      ng_locked_toast()
      return
    end
    current_new_game_plus = target
    state.current_new_game_plus = current_new_game_plus
    refresh_ng_label()
  end}

  self.achievements_panel = AchievementsPanel{group = self.ui}
  self.options_button = Button{group = self.main_ui, x = 47, y = gh/2 + 56, force_update = true, button_text = 'options', fg_color = 'bg10', bg_color = 'bg', action = function(b)
    if not self.paused then
      open_options(self)
    else
      close_options(self)
    end
  end}
  self.quit_button = Button{group = self.main_ui, x = 37, y = gh/2 + 78, force_update = true, button_text = 'quit', fg_color = 'bg10', bg_color = 'bg', action = function(b)
    cleanup_global_cursor()
    system.save_state()
    --steam.shutdown()
    love.event.quit()
  end}

  -- Debug entry point: starts a fresh run on the debug-arena level and
  -- routes through the buy screen so the player can still pick units and
  -- items before launching. Sits just below the quit button in the main
  -- button column.
  self.debug_button = Button{group = self.main_ui, x = 43, y = gh/2 + 100, force_update = true, button_text = 'debug', fg_color = 'bg10', bg_color = 'bg', action = function(b)
    ui_transition2:play{pitch = random:float(0.95, 1.05), volume = 0.5}
    ui_switch1:play{pitch = random:float(0.95, 1.05), volume = 0.5}
    TransitionEffect{group = main.transitions, x = gw/2, y = gh/2, color = state.dark_transitions and bg[-2] or fg[0], transition_action = function()
      self.transitioning = true
      Start_Debug_Run_And_Go_To_Buy_Screen()
    end, text = Text({{text = '[wavy, ' .. tostring(state.dark_transitions and 'fg' or 'bg') .. ']debug arena...', font = pixul_font, alignment = 'center'}}, global_text_tags)}
  end}

  -- Replay capture toggle: when on, every combat level writes a stats replay
  -- JSON to <save_dir>/replays (see replay_recorder.lua). Persisted on
  -- state.save_replays. Sits to the right of the debug button.
  local replay_label = function() return 'replay: ' .. (state.save_replays and 'on' or 'off') end
  self.replay_button = Button{group = self.main_ui, x = 113, y = gh/2 + 100, w = 70, force_update = true, button_text = replay_label(), fg_color = 'bg10', bg_color = 'bg', action = function(b)
    state.save_replays = not state.save_replays
    system.save_state()
    ui_switch1:play{pitch = random:float(0.95, 1.05), volume = 0.5}
    b:set_text(replay_label())
  end}

  -- hide for now (achievement test button)
  -- Wipes progress: the levels cleared and any run in progress. Held, not
  -- clicked, so it cannot be done by accident. Settings, stats and
  -- achievements stay.
  self.reset_save_button = Button{group = self.main_ui, x = 198, y = gh/2 + 100, force_update = true, button_text = 'reset save (hold)', fg_color = 'bg10', bg_color = 'bg', hold_button = 1, action = function(b)
    Prestige.reset()
    system.save_run()
    if self.arena_continue_button then
      self.arena_continue_button.dead = true
      self.arena_continue_button = nil
    end
    error1:play{pitch = random:float(0.95, 1.05), volume = 0.5}
    if not self.reset_save_info then
      self.reset_save_info = InfoText{group = self.ui}
    end
    self.reset_save_info:activate({
      {text = '[fg]save reset', font = pixul_font, alignment = 'center'},
    }, nil, nil, nil, nil, 16, 4, nil, 2)
    self.reset_save_info.x, self.reset_save_info.y = gw/2, gh/2 + 10
    self.t:after(2, function()
      if self.reset_save_info then
        self.reset_save_info:deactivate()
        self.reset_save_info.dead = true
        self.reset_save_info = nil
      end
    end, 'reset_save_info')
  end}

  -- self.unlock_button = Button{group = self.main_ui, x = 40, y = gh/2  + 100, force_update = true, button_text ='unlock', fg_color = 'bg10', bg_color='bg', action = function(b)
    
  --   Unlock_Achievement('heatingup')
  -- end}
  --[[self.t:every(2, function() self.soundtrack_button.spring:pull(0.025, 200, 10) end)
  self.soundtrack_button = Button{group = self.main_ui, x = gw - 72, y = gh - 40, force_update = true, button_text = 'buy the soundtrack!', fg_color = 'bg10', bg_color = 'bg', action = function(b)
    ui_switch2:play{pitch = random:float(0.95, 1.05), volume = 0.5}
    b.spring:pull(0.2, 200, 10)
    b.selected = true
    ui_switch1:play{pitch = random:float(0.95, 1.05), volume = 0.5}
    system.open_url('https://kubbimusic.com/album/ember')
  end}
  self.discord_button = Button{group = self.main_ui, x = gw - 92, y = gh - 17, force_update = true, button_text = 'join the community discord!', fg_color = 'bg10', bg_color = 'bg', action = function(b)
    ui_switch2:play{pitch = random:float(0.95, 1.05), volume = 0.5}
    b.spring:pull(0.2, 200, 10)
    b.selected = true
    ui_switch1:play{pitch = random:float(0.95, 1.05), volume = 0.5}
    system.open_url('https://discord.gg/Yjk2Q5gDqA')
  end}]]--

  -- First-launch consent prompt for crash log uploads.
  if CrashLog and not CrashLog.has_prompted() then
    open_crash_consent(self)
  end
end


function MainMenu:on_exit()
  self.floor:destroy()
  self.main:destroy()
  self.post_main:destroy()
  self.effects:destroy()
  self.ui:destroy()
  self.main_ui:destroy()
  self.t:destroy()
  self.floor = nil
  self.main = nil
  self.post_main = nil
  self.effects = nil
  self.ui = nil
  self.options_ui = nil
  self.units = nil
  self.player = nil
  self.t = nil
  self.springs = nil
  self.flashes = nil
  self.hfx = nil
  self.title_text = nil
  self.new_game_label = nil
  self.arena_run_button_normal = nil
  self.arena_run_button_hard = nil
end


-- Greys out the - / + NG+ buttons when they have nothing to do.
-- - is dead at 0; + is dead at the hard cap or when the next level is locked.
function MainMenu:refresh_ng_button_states()
  local NG_PLUS_MAX = 7
  local cur = current_new_game_plus or 0
  local maxu = new_game_plus or 0

  local function apply(button, glyph, disabled)
    if not button or not button.text then return end
    button.ng_disabled = disabled
    local color
    if disabled then
      color = 'fgm7'
    elseif button.selected then
      color = 'fgm5'
    else
      color = 'fg'
    end
    button.text:set_text({{text = '[' .. color .. ']' .. glyph, font = pixul_font, alignment = 'center'}})
  end

  apply(self.ng_plus_down_button, '-', cur <= 0)
  apply(self.ng_plus_up_button, '+', cur >= NG_PLUS_MAX or cur >= maxu)
end


function MainMenu:update(dt)
  if main_song_instance:isStopped() then
    main_song_instance = title_music:play{volume = 1}
  end

  if input.escape.pressed and not self.crash_consent_active then
    if not self.paused then
      open_options(self)
    else
      close_options(self)
    end
  end

  self:update_game_object(dt*slow_amount)

  if not self.paused and not self.transitioning then
    star_group:update(dt*slow_amount)
    self.floor:update(dt*slow_amount)
    self.main:update(dt*slow_amount)
    self.post_main:update(dt*slow_amount)
    self.options_ui:update(dt*slow_amount)
    self.effects:update(dt*slow_amount)
    self.main_ui:update(dt*slow_amount)
    self:refresh_ng_button_states()
    if self.title_text then self.title_text:update(dt) end
    if self.new_game_label then self.new_game_label:update(dt) end
    self.ui:update(dt*slow_amount)
    
    -- Update Helper system for unit functionality
    Helper:update(dt*slow_amount)
  else
    self.options_ui:update(dt*slow_amount)
  end
end


function MainMenu:draw()
  self.floor:draw()
  self.main:draw_ground_effects()
  self.main:draw()
  self.post_main:draw()
  self.effects:draw()
  
  -- Draw Helper system elements (unit effects, etc.)
  Helper:draw()
  
  graphics.draw_with_mask(function()
    star_canvas:draw(0, 0, 0, 1, 1)
  end, function()
    camera:attach()
    graphics.rectangle(gw/2, gh/2, self.w, self.h, nil, nil, fg[0])
    camera:detach()
  end, true)
  graphics.rectangle(gw/2, gh/2, 2*gw, 2*gh, nil, nil, modal_transparent)

  self.main_ui:draw()
  self.title_text:draw(70, gh/2 - 40)
  if self.new_game_label then self.new_game_label:draw(49, gh/2 - 10) end
  self.ui:draw()
  if self.paused then graphics.rectangle(gw/2, gh/2, 2*gw, 2*gh, nil, nil, modal_transparent) end
  self.options_ui:draw()
end
