-- The Great Sprayer: level 15's last wave. The sprayer of level 15, bigger,
-- in orange, with a white outline, and two streams: two projectiles every
-- 0.35 s (5.7 a second), each 12 x 6 (the sprayer's 8 x 4: about 11 px of
-- a troop's width to hit, not 9), at the sprayer's 65 px/s and 0.8 of its
-- damage (26 x 0.8 = 21 a hit on level 15, 16.6 through armour). At 100
-- px it hits three spread troops about 0.3 times a second, 5 hp a second;
-- about 13 projectiles in the air, at most 26. Its hp (5600, as the Great
-- Pulse Walker had), damage and speed are in enemy_type_to_stats
-- (combat_stats.lua).
Miniboss_Variant('sprayer', 'great_sprayer', {
  name = 'Great Sprayer',
  params = {
    spray_count = 2,
    spray_w = 12,
    spray_h = 6,
  },
  color = function() return orange[0] end,
  outline = function() return white[0] end,
  body_scale = 1.8,
})
