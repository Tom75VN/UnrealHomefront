local UH = UnrealHomefront
local Kit = UH.Window.Kit

-- Lines written with the gold letters of data/letters.lua. They are capitals: a small
-- letter is drawn as one. A text with any other sign is written in the font of the game.
local FOLDER = "Interface\\AddOns\\unrealHomefront\\media\\Textures\\"
local SPACE = 0.35   -- the width of a space, in heights of a capital

local found = {}
for _, sheet in ipairs(UH.Letters) do
  for sign, glyph in pairs(sheet.glyphs) do found[sign] = { sheet, glyph } end
end

-- The capital of a Russian letter; anything else is left as it is.
local function Capital(first, second)
  local code = string.byte(second)
  if first == "\208" and code >= 176 then return first .. string.char(code - 32) end
  if first == "\209" and code <= 143 then return "\208" .. string.char(code + 32) end
  if first == "\209" and code == 145 then return "\208\129" end
end

-- The signs to draw, or nil when one of them has no gold letter.
local function Signs(text)
  local signs = {}
  for sign in string.gmatch(text, "[%z\1-\127\194-\244][\128-\191]*") do
    sign = string.gsub(string.upper(sign), "^([\208\209])([\128-\191])$", Capital)
    if sign ~= " " and not found[sign] then return nil end
    signs[#signs + 1] = sign
  end
  return signs
end

-- A line in a place of this width, whose capitals are this high and start at y. One that
-- is too long is made smaller, never cut. SetText changes it; text is what it says. font:
-- the one of the game for a text without its letters. shadow: a dark copy under each
-- letter, on a picture.
function Kit.Letters(parent, x, y, width, high, align, font, shadow)
  local line, letters, plain, placed = { shown = 0 }, {}, nil, false
  local shadows = {}
  line.letters = letters

  local function Put(list, index, layer, sheet, glyph, scale, left, foot)
    local texture = list[index]
    if not texture then
      texture = parent:CreateTexture(nil, layer)
      list[index] = texture
    end
    texture:SetTexture(FOLDER .. sheet.page)
    texture:SetTexCoord(glyph[1] / sheet.width, (glyph[1] + glyph[3]) / sheet.width,
      glyph[2] / sheet.height, (glyph[2] + glyph[4]) / sheet.height)
    texture:SetWidth(glyph[3] * scale)
    texture:SetHeight(glyph[4] * scale)
    texture:ClearAllPoints()
    texture:SetPoint("BOTTOMLEFT", parent, "TOPLEFT", left - glyph[5] * scale, foot + glyph[7] * scale)
    texture:Show()
    return texture
  end

  local function Draw(signs)
    local length = 0
    for _, sign in ipairs(signs) do
      local glyph = found[sign] and found[sign][2]
      length = length + (glyph and glyph[6] / glyph[8] or SPACE)
    end
    local size = length * high > width and width / length or high
    local at = x + (align == "CENTER" and (width - length * size) / 2 or 0)
    line.wide = length * size
    local foot, used = y - (high + size) / 2, 0
    for _, sign in ipairs(signs) do
      if sign == " " then at = at + SPACE * size
      else
        used = used + 1
        local sheet, glyph = found[sign][1], found[sign][2]
        local scale = size / glyph[8]
        if shadow then
          Put(shadows, used, "ARTWORK", sheet, glyph, scale, at + 1, foot - 1.5):SetVertexColor(0, 0, 0, 0.75)
        end
        Put(letters, used, "OVERLAY", sheet, glyph, scale, at, foot)
        at = at + glyph[6] * scale
      end
    end
    return used
  end

  function line:SetText(text)
    if line.text == text and placed then return end
    line.text = text
    -- SetPoint on a hidden frame does not always take on this client: done again later.
    placed = parent:IsVisible() and true or false
    local signs = Signs(text)
    line.shown = signs and Draw(signs) or 0   -- wide: the length of what is drawn
    for index = line.shown + 1, #letters do
      letters[index]:Hide()
      if shadow then shadows[index]:Hide() end
    end
    if not signs and not plain then
      local middle = align == "CENTER" and x + width / 2 or x
      plain = Kit.Middle(parent, middle, y - high / 2, align, Kit.HEADING, font or "GameFontNormalLarge")
    end
    if plain then plain:SetText(signs and "" or text) end
    if not signs then line.wide = plain:GetStringWidth() or 0 end
  end

  -- Another width for the line, when something else comes to stand beside it.
  function line:Room(room)
    if room == width then return end
    width, placed = room, false
    if line.text then line:SetText(line.text) end
  end
  return line
end
