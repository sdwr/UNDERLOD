local fns = {}
fns['init_enemy'] = function(self)
  --set extra variables from data
  self.data = self.data or {}

  --create shape
  self.color = blue2[5]:clone()
  Set_Enemy_Shape(self, self.size)

  self.class = 'special_enemy'
  self.icon = 'iceslime'


  --set attacks
  self.attack_options = {}

  local arcspread = {
    name = 'arcspread',
    viable = function () return true end,
    oncast = function() end,
    cast_sound = arcspread_full_sound,
    cast_sound_at_start = true,
    -- quiet: it casts every 3 s, and there can be three of them
    cast_volume = 0.22,

    instantspell = true,

    spellclass = Arcspread,
    spelldata = {
      group = main.current.main,
      unit = self,
      target = self.target,
      color = blue2[5],
      damage = function() return self.dmg end,
      pierce = 0,
      thickness = 2,
      numArcs = 4,

      speed = 40,
    }
  }

  table.insert(self.attack_options, arcspread)
end

-- Its own drawn body, in place of the slime sprite: a square core with a
-- dark eye and four emitter blocks, one for each band of arcs it throws,
-- and a pip in each corner. Rectangles only, read from x and y (and the
-- colour given), so the marker it comes up under can draw it rising.
fns['draw_body'] = function(self, color, grow, line_width)
  local x, y, g = self.x, self.y, grow or 0
  if line_width then
    graphics.rectangle(x, y, 20 + 2*g, 20 + 2*g, 0, 0, color, line_width)
    return
  end
  -- the four emitters
  graphics.rectangle(x, y - 8, 6, 4, 0, 0, color)
  graphics.rectangle(x, y + 8, 6, 4, 0, 0, color)
  graphics.rectangle(x - 8, y, 4, 6, 0, 0, color)
  graphics.rectangle(x + 8, y, 4, 6, 0, 0, color)
  -- the corner pips
  graphics.rectangle(x - 7, y - 7, 2, 2, 0, 0, color)
  graphics.rectangle(x + 7, y - 7, 2, 2, 0, 0, color)
  graphics.rectangle(x - 7, y + 7, 2, 2, 0, 0, color)
  graphics.rectangle(x + 7, y + 7, 2, 2, 0, 0, color)
  -- the core and its eye
  graphics.rectangle(x, y, 10, 10, 0, 0, color)
  graphics.rectangle(x, y, 4, 4, 0, 0, bg[0])
end

fns['draw_enemy'] = function(self)
  self:draw_fallback_animation()
end
 
enemy_to_class['arcspread'] = fns