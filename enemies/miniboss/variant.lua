-- A miniboss made from a regular enemy: the base type's functions, with its
-- tuning fields (the ones the base reads, e.g. the mortar's volleys) set on
-- the unit before the base's init_enemy runs, then the miniboss class, a
-- name (the wave's HUD shows it), its own colour and an outline round the
-- body. Size, stats and round power are the new type's own entries
-- (enemy_type_to_size, enemy_type_to_stats, enemy_to_round_power).
--   def.name       the name shown on the HUD
--   def.params     fields set on the unit before the base's init_enemy
--   def.color      a function giving its body colour
--   def.outline    a function giving its outline colour
--   def.body_scale how much bigger a base draw_body is drawn
function Miniboss_Variant(base_type, new_type, def)
  local base = enemy_to_class[base_type]
  local fns = {}
  for k, v in pairs(base) do fns[k] = v end

  fns.init_enemy = function(self)
    for k, v in pairs(def.params or {}) do self[k] = v end
    base.init_enemy(self)
    self.class = 'miniboss'
    self.miniboss_name = def.name
    self.knockback_immune = true
    if def.color then self.color = def.color():clone() end
    self.outline_color = def.outline and def.outline() or nil
  end

  if base.draw_body and def.body_scale then
    fns.draw_body = function(self, color, grow, line_width)
      graphics.push(self.x, self.y, 0, def.body_scale, def.body_scale)
      base.draw_body(self, color, grow, line_width)
      graphics.pop()
    end
  end

  fns.draw_enemy = function(self)
    base.draw_enemy(self)
    if self.outline_color then
      graphics.rectangle(self.x, self.y, self.shape.w + 8, self.shape.h + 8, 5, 5, self.outline_color, 2)
    end
  end

  MINIBOSS_NAMES[new_type] = def.name
  enemy_to_class[new_type] = fns
  return fns
end

-- a miniboss type's name, by type
MINIBOSS_NAMES = MINIBOSS_NAMES or {}
