-- Sprayer: a large body that stays where it comes up and never stops
-- shooting. One small
-- projectile every SPRAYER_INTERVAL seconds at a uniformly random angle,
-- flying straight at SPRAYER_SPEED until it hits a troop, a wall, or has
-- flown SPRAYER_RANGE. Not aimed, no windup: the danger is the density of
-- the stream round it, read by watching it. It does not move (as the
-- laser does not) and needs to face or reach nothing.
--
-- The numbers (level 15: damage 26, so a projectile is 26 x 0.8 = 21, 16.6
-- through a troop's armour 25; hp 280, the special base by the level, as
-- the pulse walker had; 17 px/s):
--   rate: 1 / 0.35 = 2.9 projectiles a second.
--   hits: a troop is hit when a projectile's line passes within about half
--     a troop body plus half a projectile of its middle: about 9 px across
--     (collider 5 + projectile 4). At a distance d a share 9 / (2 pi d) of
--     the angles hit it: at 60 px 2.4%, 0.068 hits a second a troop; at 100
--     px 0.041; at 150 px 0.027. On three troops spread apart, 0.2, 0.12
--     and 0.08 hits a second: 3.4, 2.0 and 1.4 hp a second from one sprayer
--     against a party of 3 x 125 hp (a troop alone about a third of that:
--     at 100 px a troop loses its 125 hp in about three minutes). A steady
--     tax, not a burst; it adds up with two or three of them and something
--     else to dodge, and standing beside one is what costs.
--   in the air: a projectile lives until a wall or SPRAYER_RANGE (300 px,
--     4.6 s): from the middle of the 480 x 270 arena about 2.3 s on average,
--     so about 7 in the air from a sprayer, never more than 14. The busiest
--     level, 19 (three sprayers on wave 3), has about 20, at most 40 small
--     bodies.

SPRAYER_INTERVAL = 0.35
SPRAYER_SPEED = 65
SPRAYER_RANGE = 300
SPRAYER_SHOT_W, SPRAYER_SHOT_H = 8, 4
SPRAYER_DAMAGE = 0.8   -- a projectile's damage, as a share of the sprayer's
SPRAYER_SPIN = 0.8     -- radians a second its body turns

-- A variant (the Great Sprayer, enemies/miniboss/great_sprayer.lua) sets
-- these on itself before init_enemy: spray_interval, spray_count (shots a
-- tick), spray_w, spray_h, spray_speed, spray_damage. Unset, the sprayer's.

local fns = {}

fns['init_enemy'] = function(self)
  self.data = self.data or {}
  self.icon = 'tank'
  self.color = yellow[3]:clone()
  Set_Enemy_Shape(self, self.size)
  self.class = 'special_enemy'

  -- Stationary, as the laser is: nothing moves or pushes it, and it is
  -- never sent after the party (Unit:pick_action's holds_position).
  self.knockback_immune = true
  self.holds_position = true
  self.stopChasingInRange = true
  self.movement_options = {MOVEMENT_TYPE_NONE}
  self.baseIdleTimer = 0
  if self.body then self.body:setType('static') end
  -- nothing to choose: it has no attacks and nowhere to go
  self.custom_action_selector = function(self, viable_attacks)
    return 'retry', nil
  end

  -- no spell attacks: the stream is its own timer
  self.attack_options = {}
  -- one that came up on the stage holds its fire EMERGE_SETTLE first
  local now = (Helper and Helper.Time and Helper.Time.time) or 0
  self.spray_ready_at = self.emerged and (now + (EMERGE_SETTLE or 1)) or now
  self.t:every(self.spray_interval or SPRAYER_INTERVAL, function() self:spray() end, nil, nil, 'sprayer_stream')
end

-- whether it may shoot now: alive, not stunned, frozen or silenced, and
-- settled after coming up
fns['can_spray'] = function(self)
  if self.dead then return false end
  if unit_states and (self.state == unit_states['stunned'] or self.state == unit_states['frozen']) then return false end
  if self.silenced then return false end
  return ((Helper and Helper.Time and Helper.Time.time) or 0) >= (self.spray_ready_at or 0)
end

-- one tick of the stream: spray_count projectiles, each at its own random
-- angle
fns['spray'] = function(self)
  if not self:can_spray() then return end
  for _ = 1, self.spray_count or 1 do
    EnemyProjectile{
      group = main.current.main,
      x = self.x, y = self.y,
      r = random:float(0, 2*math.pi),
      v = self.spray_speed or SPRAYER_SPEED,
      width = self.spray_w or SPRAYER_SHOT_W,
      height = self.spray_h or SPRAYER_SHOT_H,
      damage = self.dmg * (self.spray_damage or SPRAYER_DAMAGE),
      color = self.shot_color or yellow[0],
      unit = self,
      source = 'sprayer',
      max_distance = SPRAYER_RANGE,
    }
  end
end

-- A round body crossed by four short nozzles. Reads only x and y (and the
-- colour given), and draws with circles and rectangles only, so the marker
-- it comes up under can draw it rising.
fns['draw_body'] = function(self, color, grow, line_width)
  local g = grow or 0
  local x, y, r = self.x, self.y, 11 + g
  local n = 2 * (r + 4)
  -- it turns as it sprays: SPRAYER_SPIN radians a second, by the game's
  -- clock (so a paused game holds it still)
  local now = (Helper and Helper.Time and Helper.Time.time) or 0
  graphics.push(x, y, (now * SPRAYER_SPIN) % (2 * math.pi))
  graphics.rectangle(x, y, n, 4 + g, 0, 0, color, line_width)
  graphics.rectangle(x, y, 4 + g, n, 0, 0, color, line_width)
  graphics.circle(x, y, r, color, line_width)
  graphics.pop()
end

-- always its own drawn body (draw_body, which turns), never a sprite
fns['draw_enemy'] = function(self)
  self:draw_fallback_animation()
end

enemy_to_class['sprayer'] = fns
