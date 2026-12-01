CombatLevel = BaseLevel:extend()

function CombatLevel:init(args)
  CombatLevel.super.init(self, args)
end

function CombatLevel:purchase_character()
  CombatLevel.super.purchase_character(self)
  --hide the floor items and text while the character is being purchased
  self:remove_all_floor_items()
end

function CombatLevel:on_character_selected(character)
  CombatLevel.super.on_character_selected(self, character)

  main.current:add_unit(character)
  self:remove_tutorial_text()
  --self:create_floor_items()

  self.t:after(1, function()
    self:open_door()
  end)
end

-- A wave's quota is collected, or its miniboss killed (SpawnManager:update).
-- The blast goes off from
-- the party: a ring that kills every enemy left (they drop nothing), takes
-- every core still on the floor, with a flash, a shake and a sound; the
-- party is healed and the fallen brought back. Once the ring is out the next
-- wave starts in the same arena after a short beat, or, after the level's
-- last wave, the level is cleared.
function CombatLevel:wave_complete()
  if self.died or self.wave_blasting then return end
  self.wave_blasting = true
  -- enemies still on their way are not sent
  self.spawn_epoch = (self.spawn_epoch or 0) + 1
  local award = Prestige.wave_cleared(main.current)
  -- the last wave: the win claims the level now, so a death during the
  -- blast does not count (Arena:die)
  if award.level_done then self.level_cleared = true end

  local troops = Prestige.living_troops(Helper.Unit.teams)
  local x, y = gw/2 + self.offset_x, gh/2 + self.offset_y
  if #troops > 0 then
    x, y = 0, 0
    for _, troop in ipairs(troops) do x, y = x + troop.x, y + troop.y end
    x, y = x/#troops, y/#troops
  end

  WaveBlast{group = self.effects, x = x, y = y, arena = self, on_done = function()
    self.wave_blasting = false
    if self.died or self.dead then return end
    if award.level_done then
      self:level_clear(award)
    else
      main.current:start_next_wave_in_place()
    end
  end}
  HitCircle{group = self.effects, x = x, y = y, rs = 22, duration = 0.3, color = white[0]}:scale_down(0.3)
  for i = 1, 14 do
    HitParticle{group = self.effects, x = x, y = y, color = white[0], v = random:float(120, 220)}
  end
  camera:shake(5, 0.4)
  -- quiet, and pitched up out of the bass
  if explosion_new then explosion_new:play{pitch = random:float(1.5, 1.65), volume = 0.2} end
  if self.progress_bar and self.progress_bar.flash_level_complete then
    self.progress_bar:flash_level_complete()
  end
  main.current:restore_party()

  -- One short line, without stopping play: the wave that comes next.
  if not award.level_done and not award.debug then
    if self.wave_text then self.wave_text.dead = true end
    local text = Text2{group = self.ui, x = gw/2 + self.offset_x, y = gh/2 - 32 + self.offset_y, lines = {
      {text = '[wavy_mid, yellow]wave ' .. (award.wave + 1) .. '/' .. award.waves, font = fat_font, alignment = 'center'},
    }}
    self.wave_text = text
    self.t:after(1.6, function()
      text.dead = true
      if self.wave_text == text then self.wave_text = nil end
    end)
  end
end

-- A miniboss wave's miniboss is coming (SpawnManager:spawn_miniboss): its
-- name, a moment, in the middle of the screen.
function CombatLevel:announce_miniboss(name)
  if self.died then return end
  if self.wave_text then self.wave_text.dead = true end
  local text = Text2{group = self.ui, x = gw/2 + self.offset_x, y = gh/2 - 32 + self.offset_y, lines = {
    {text = '[wavy_mid, red]' .. string.lower(name), font = fat_font, alignment = 'center'},
  }}
  self.wave_text = text
  self.t:after(2, function()
    text.dead = true
    if self.wave_text == text then self.wave_text = nil end
  end)
end

-- The level is cleared: its last wave's blast is out (award is what
-- Prestige.wave_cleared said), or the boss or the debug arena's quota fell
-- (SpawnManager, with no award yet).
function CombatLevel:level_clear(award)
  -- Win/lose exclusivity: if the player died first, the clear is void; once
  -- the clear starts, level_cleared suppresses any later death (see
  -- Arena:die) so a projectile landing during the cascade can't show the
  -- death screen mid-win.
  if self.died then return end
  self.level_cleared = true

  spawn_mark2:play{pitch = 1, volume = 0.8}
  Helper.Unit:update_units_with_combat_data(self)
  if ReplayRecorder then
    ReplayRecorder.finalize(self, 'win')
  end

  -- Win bookkeeping. This used to live in BaseLevel:quit(), which the
  -- level_clear flow never calls (dead door-era path) — so wins were never
  -- telemetered and boss-defeat stats never counted. The final level skips
  -- the 'win' event because on_run_complete logs 'run_complete' for it.
  if CrashLog and CrashLog.log_event then
    CrashLog.log_event('level_end', CrashLog.snapshot_level(self, 'win', {
      boss = Is_Boss_Level and Is_Boss_Level(self.level) or false,
    }))
  end
  if Is_Boss_Level(self.level) then
    local boss = Is_Boss_Level(self.level)
    if boss == 'stompy' then USER_STATS.stompy_defeated = USER_STATS.stompy_defeated + 1
    elseif boss == 'dragon' then USER_STATS.dragon_defeated = USER_STATS.dragon_defeated + 1
    elseif boss == 'heigan' then USER_STATS.heigan_defeated = USER_STATS.heigan_defeated + 1
    elseif boss == 'final_boss' then USER_STATS.final_boss_defeated = USER_STATS.final_boss_defeated + 1
    end
  end
  if Stats_Level_Complete then Stats_Level_Complete() end
  if Stats_Max_Gold then Stats_Max_Gold() end
  system.save_stats()
  if Check_All_Achievements then Check_All_Achievements() end
  -- Flash the progress bar (spring pulse, brighten, particles) so the level
  -- completion reads clearly. (After the last wave's blast it has flashed.)
  if not award and self.progress_bar and self.progress_bar.flash_level_complete then
    self.progress_bar:flash_level_complete()
  end

  -- The run is over: the level is cleared (and saved as such) and the saved
  -- run with it.
  award = award or Prestige.wave_cleared(main.current)
  main.current.run_over = true
  system.save_run()
  PrestigeAudio.play('level')
  -- One short line.
  local line = (not award.debug) and ('level ' .. Prestige.level_number(award.level) .. ' cleared') or nil
  if line then
    self.level_clear_text = Text2{group = self.ui, x = gw/2 + self.offset_x, y = gh/2 - 32 + self.offset_y, lines = {
      {text = '[wavy_mid, yellow]' .. line, font = fat_font, alignment = 'center'},
    }}
  end

  -- Wait until every enemy from the staggered death cascade (scheduled by
  -- SpawnManager — LEVEL_CLEAR_KILL_DELAY + per-enemy offsets) has actually
  -- died before transitioning. Poll every 0.1s, then hold so the line can be
  -- read.
  local transition_delay = PRESTIGE_WAVE_END_DELAY or LEVEL_CLEAR_TRANSITION_DELAY or 0.25
  local poll_id = 'level_clear_wait_for_enemies'
  self.t:every(0.1, function()
    local enemies = self.main:get_objects_by_classes(main.current.enemies) or {}
    if #enemies == 0 then
      self.t:cancel(poll_id)
      self.t:after(transition_delay, function()
        -- Belt and braces: never transition a dead run.
        if self.died then return end
        -- No shop: back to the level list.
        main.current:go_to_next_level()
      end)
    end
  end, nil, nil, poll_id)
end

function CombatLevel:create_floor_items()
  self.floor_items = {}
  
  -- Generate 3 random items using the new V2 system
  if not self.items then
    self.items = create_random_items(self.level or 1)
  end
  
  -- Position items on the floor
  local positions = {
    {x = gw/2 - 100, y = gh/2},
    {x = gw/2, y = gh/2},
    {x = gw/2 + 100, y = gh/2}
  }
  
  if not self.floor_item_text then
    self.floor_item_text = Text2{group = self.floor, x = gw/2 + self.offset_x, y =ARENA_TITLE_TEXT_Y + self.offset_y, lines = {{text = '[wavy_mid, cbyc3]Buy an item:', font = fat_font, alignment = 'center'}}}
  end

  for i, item in ipairs(self.items) do
    if positions[i] then
      self.t:after(ITEM_SPAWN_DELAY_INITAL + i*ITEM_SPAWN_DELAY_OFFSET, function()
        local floor_item = FloorItem{
          group = self.floor,
          main_group = self.main,
          x = positions[i].x + self.offset_x,
          y = positions[i].y + self.offset_y,
          item = item,
          parent = self
        }
        table.insert(self.floor_items, floor_item)
      end)
    end
  end
end

function CombatLevel:create_perk_floor_items()
  self.floor_items = {}
  
  -- Get perk choices
  local perk_choices = Get_Random_Perk_Choices(self.perks or {})
  
  -- Position perks on the floor (same positions as items)
  local positions = {
    {x = gw/2 - 80, y = gh/2},
    {x = gw/2, y = gh/2},
    {x = gw/2 + 80, y = gh/2}
  }
  
  if not self.floor_item_text then
    self.floor_item_text = Text2{group = self.ui, x = gw/2 + self.offset_x, y = ARENA_TITLE_TEXT_Y + self.offset_y, lines = {{text = '[wavy_mid, cbyc3]Choose a perk:', font = fat_font, alignment = 'center'}}}
  end

  for i, perk in ipairs(perk_choices) do
    if positions[i] then
      self.t:after(ITEM_SPAWN_DELAY_INITAL + i*ITEM_SPAWN_DELAY_OFFSET, function()
        local floor_item = FloorItem{
          group = self.floor,
          main_group = self.main,
          x = positions[i].x + self.offset_x,
          y = positions[i].y + self.offset_y,
          perk = perk,
          is_perk_selection = true,
          parent = self
        }
        table.insert(self.floor_items, floor_item)
      end)
    end
  end
end