-- The Great Pulse Walker: level 15's last wave. The pulse walker of level 15,
-- bigger and in orange, with a white outline. Its pulse reaches 85 px (the
-- walker's 55), comes every 2.4 s (3.2) after a 0.8 s ring (0.6, for the
-- larger circle to be read), and hits as hard as the walker's whole damage
-- (0.9 of it). Its hp, damage and speed are in enemy_type_to_stats
-- (combat_stats.lua).
Miniboss_Variant('pulse_walker', 'great_pulse_walker', {
  name = 'Great Pulse Walker',
  params = {
    pulse_radius = 85,
    pulse_interval = 2.4,
    pulse_telegraph = 0.8,
    pulse_damage = 1,
  },
  color = function() return orange[0] end,
  outline = function() return white[0] end,
})
