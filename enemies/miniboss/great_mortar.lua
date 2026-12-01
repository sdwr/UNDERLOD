-- The Great Mortar: level 5's last wave. The mortar of level 5, bigger and
-- in red, with a gold outline. Every 5 s it fires two volleys at once, each
-- at its own random troop, of two to four shells a volley (the mortar: one
-- volley of one to three every 6.5 s), each shell 34 px across in place of
-- 25 and scattered up to 45 px round its troop. Its hp and speed are in
-- enemy_type_to_stats (combat_stats.lua).
Miniboss_Variant('mortar', 'great_mortar', {
  name = 'Great Mortar',
  params = {
    volley_cadence = 5,
    volleys = 2,
    volley_shots = {2, 4},
    shot_interval = 0.9,
    shell_rs = 34,
    shell_offset = 45,
  },
  color = function() return red[0] end,
  outline = function() return yellow[0] end,
  body_scale = 1.45,
})
