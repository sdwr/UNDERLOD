function Start_New_Run()
  --create a new run
  local data = Create_Blank_Save_Data()

  --clean up stats from last run
  Clear_User_Stats()
  run_time = 0

  -- new telemetry run id; lets events from this run be stitched together
  if CrashLog and CrashLog.new_run_id then CrashLog.new_run_id() end

  -- Initialize state with all expected fields
  for _, field in ipairs(EXPECTED_SAVE_FIELDS) do
    state[field] = data[field]
  end

  -- Set difficulty from state if present
  data.difficulty = state.difficulty or 'normal'
  state.difficulty = data.difficulty

  return data
end

function Save_Run_From_Current()
  local run_data = Collect_Save_Data_From_State(main.current)
  Save_Run(run_data)
end

function Save_Run(run_data)
  if not run_data then 
    print('no run data to save')
    return
  end
  
  system.save_run(run_data)
  system.save_state()
end

-- The buy screen is gone: the game starts on the level list
-- (prestige/level_list_screen.lua), where a level is picked and its tree
-- bought. This one keeps its old name for "restart run", which goes back
-- there with the same level selected and a fresh tree.
function Start_New_Run_And_Go_To_Buy_Screen()
  Prestige_Start_Run()
end

-- Debug-only entry point: starts a fresh run with the debug arena as the
-- current level, then routes through the normal buy screen so the player
-- can pick units/items before launching. Reuses Start_New_Run() so all the
-- per-run init (Clear_User_Stats, run_time reset, telemetry new-run-id)
-- runs the same way as a normal new game — then patches level to the
-- debug entry. Triggered by the "debug" main-menu button.
function Start_Debug_Run_And_Go_To_Buy_Screen()
  local new_run = Start_New_Run()
  new_run.level = DEBUG_LEVEL_NUMBER
  state.level = DEBUG_LEVEL_NUMBER
  new_run.prestige_run = Prestige.new_run(DEBUG_LEVEL_NUMBER)
  new_run.units = Prestige.build_units()
  new_run.gold = 0
  Save_Run(new_run)
  main:add(WorldManager'world_manager')
  main:go_to('world_manager', new_run)
end

function Go_To_Buy_Screen()
  Go_To_Level_List()
end



function Get_Basic_Unit(character)
  character = character or 'chooseunit'
  local color = character_colors[character]
  return {character = character, level = 1, xp = 0, reserve = {0, 0}, items = {nil, nil, nil, nil, nil, nil}, color = color}
end

function Validate_Save_Data(data)
  local valid = true
  --nil clears the run, otherwise check for missing fields
  if data == nil then 
    print("Data is nil, expected table")
    return false
  end
  if #data == 0 then return true end
  for _, field in ipairs(EXPECTED_SAVE_FIELDS) do
    if data[field] == nil then
      print("Missing field in run: " .. field)
      valid = false
    end
  end
  return valid
end

function Collect_Save_Data_From_State(state)
  local data = {}
  for i, v in ipairs(EXPECTED_SAVE_FIELDS) do
    data[v] = state[v]
  end
  data.locked_state = locked_state
  data.gold = gold

  Validate_Save_Data(data)
  return data
end

function Load_Save_Data_Into_State(state, data)
  if not data then return end
  for i, v in ipairs(EXPECTED_SAVE_FIELDS) do
    if data[v] then
      state[v] = data[v]
    end
  end

  locked_state = data.locked_state
  gold = data.gold

end

function Create_Blank_Save_Data()
  local data = {}
  data.level = 1
  data.loop = 0
  data.gold = STARTING_GOLD
  data.units = {}
  data.max_units = MAX_UNITS
  data.passives = {}
  data.shop_item_data = {}
  data.locked_state = false
  data.reroll_shop = true
  data.times_rerolled = 0
  data.difficulty =  'normal'
  data.perks = {}
  -- the run's level, wave, points, tree and whether it has started (Prestige.new_run)
  data.prestige_run = {}
  return data
end


--helper functions to update stats
--stats should really be object?
function Create_Blank_Game_Stats()
  local stats = {}

  stats.achievements = {}
  
  --total stats
  stats.levels_complete = 0 --done

  stats.stompy_defeated = 0
  stats.dragon_defeated = 0
  stats.heigan_defeated = 0
  stats.final_boss_defeated = 0

  stats.stompy_defeated_hard = 0
  stats.dragon_defeated_hard = 0
  stats.heigan_defeated_hard = 0
  stats.final_boss_defeated_hard = 0

  stats.max_gold = 0 --done (in arena and sell item)
  stats.total_rerolls = 0 --done
  stats.total_items_sold = 0 --done
  stats.total_items_consumed = 0 --done, need to have a consume function though
  stats.max_potion_effects = 0

  --boss achievements
  stats.stompy_perfect = 0
  stats.dragon_no_eggs = 0
  stats.heigan_no_floor = 0
  stats.final_boss_perfect = 0
  
  --current run stats
  stats.current_run_rerolls = 0 --done
  stats.current_run_troop_deaths = 0 --done

  stats.current_run_over10cost_items_purchased = 0 --done
  stats.current_run_max_lowest_cost_on_unit = 0

  stats.current_run_num_same_unit = 0 --done

  stats.current_run_least_troops_alive = 9999
  stats.current_run_level_times_attacked = 9999


  --combat stats
  stats.max_fire_stacks = 0 --done but need to tweak mechanics
  stats.max_aspd = 0 --done
  stats.max_dmg_without_hp = 0 --done

  --item stats
  stats.max_dota_items_on_unit = 0
  stats.max_wow_items_on_unit = 0
  stats.max_20cost_items_on_unit = 0

  -- Meta-color totals (highest concurrent count ever held by the team for
  -- each item color). Drives the meta_<color>_<n> achievements.
  stats.max_meta_red = 0
  stats.max_meta_yellow = 0
  stats.max_meta_blue = 0
  stats.max_meta_brown = 0
  stats.max_meta_purple = 0

  -- Highest NG+ tier ever beaten. -1 = no run completed yet.
  stats.max_ng_plus_completed = -1

  return stats
end

--in between runs
function Clear_User_Stats()
  if not USER_STATS or USER_STATS == {} then
    USER_STATS = Create_Blank_Game_Stats()
  end

  USER_STATS.current_run_rerolls = 0
  USER_STATS.current_run_troop_deaths = 0
  USER_STATS.current_run_over10cost_items_purchased = 0

  USER_STATS.current_run_num_same_unit = 0

  system.save_stats()
end

--full reset, clears all stats
function Reset_User_Stats()
  USER_STATS = Create_Blank_Game_Stats()
  system.save_stats()
end

function Update_User_Stats()
  --check for achievements here, and trigger steam achievements

  system.save_stats()
end

--total stats



function Stats_Level_Complete()

  USER_STATS.levels_complete = USER_STATS.levels_complete + 1
  Update_User_Stats()
  --check achieves for these in the next buy screen
  --to be able to see the toast
end

function Stats_Max_Gold()
  if gold > USER_STATS.max_gold then
    USER_STATS.max_gold = gold
  end
  Update_User_Stats()
  --check achieves for these in the next buy screen
  --to be able to see the toast
end


function Stats_Total_Rerolls()
  USER_STATS.total_rerolls = USER_STATS.total_rerolls + 1
  Update_User_Stats()

  Check_Achievements('reroll100')
end

function Stats_Sell_Item()
  USER_STATS.total_items_sold = USER_STATS.total_items_sold + 1
  Update_User_Stats()

  Check_Achievements('sell100items')
end

function Stats_Consume_Item()
  USER_STATS.total_items_consumed = USER_STATS.total_items_consumed + 1
  Update_User_Stats()

  Check_Achievements('consume100potions')
end

function Stats_Max_Potion_Effects(num)
  if num > USER_STATS.max_potion_effects then
    USER_STATS.max_potion_effects = num
  end
  Update_User_Stats()

  Check_Achievements('4potioneffects')
end

--current run stats
function Stats_Current_Run_Rerolls()
  USER_STATS.current_run_rerolls = USER_STATS.current_run_rerolls + 1
  Update_User_Stats()
end

function Stats_Current_Run_Troop_Deaths()

  USER_STATS.current_run_troop_deaths = USER_STATS.current_run_troop_deaths + 1
  Update_User_Stats()
end

function Stats_Current_Run_Over10Cost_Items_Purchased()

  USER_STATS.current_run_over10cost_items_purchased = USER_STATS.current_run_over10cost_items_purchased + 1
  Update_User_Stats()
end

function Stats_Current_Run_Num_Same_Unit(num)

  if num > USER_STATS.current_run_num_same_unit then
    USER_STATS.current_run_num_same_unit = num
  end
  Update_User_Stats()
end


function Stats_Lightning_Killer()

  --todo
end

--called from 2 places, buy screen and in combat
function Stats_Max_Aspd(num)

  if num > USER_STATS.max_aspd then
    USER_STATS.max_aspd = num
  end
  Update_User_Stats()

  Check_Achievements('aspdcap')
end

function Stats_Max_Dmg_Without_Hp(num)

  if num > USER_STATS.max_dmg_without_hp then
    USER_STATS.max_dmg_without_hp = num
  end
  Update_User_Stats()

  Check_Achievements('glasscannon')
end

