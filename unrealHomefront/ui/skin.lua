local UH = UnrealHomefront

-- Draws the pieces of data/textures.lua. A sliced piece keeps its corners and
-- stretches the rest, so that one picture fits every size.
local Skin = {}
UH.Skin = Skin

local FOLDER, PAGE = "Interface\\AddOns\\unrealHomefront\\media\\Textures\\", 512

-- The sheet and the piece each texture shows: a refresh changes nothing for nothing.
local sheets, shown = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })

-- Labels and tooltips support inline textures. Edit boxes do not.
function Skin.TextIcon(name)
  local piece = UH.Textures[name]
  return string.format("|T%s%s:14:14:0:0:%d:%d:%d:%d:%d:%d|t", FOLDER, piece.page, PAGE, piece.tall or PAGE,
    piece.x, piece.x + piece.w, piece.y, piece.y + piece.h)
end
UH.Crown = Skin.TextIcon("Crowns")

-- The front of the house and its signs, drawn once for each faction: the Horde's sheets have
-- the same pieces at the same places, and "Horde" after their name.
local SIDED = { UHBorders = true, UHBordersWide = true, UHBrand = true, UHTabs = true, UHTabs2 = true }
local side = "A"
local cuts = setmetatable({}, { __mode = "k" })   -- what each texture shows of them

local function Load(texture, page)
  texture:SetTexture(FOLDER .. page .. (side == "H" and SIDED[page] and "Horde" or ""))
end

local function Cut(texture, piece, left, right, top, bottom)
  if sheets[texture] ~= piece.page then
    sheets[texture] = piece.page
    Load(texture, piece.page)
  end
  local wide, tall = piece.wide or PAGE, piece.tall or PAGE
  left, right = (piece.x + left) / wide, (piece.x + right) / wide
  top, bottom = (piece.y + top) / tall, (piece.y + bottom) / tall
  texture:SetTexCoord(left, right, top, bottom)
  if SIDED[piece.page] then
    local cut = cuts[texture] or {}
    cuts[texture] = cut
    cut[1], cut[2], cut[3], cut[4] = left, right, top, bottom
  end
end

-- "A", "H", or nil while the game is loading: nothing changes then. What is already drawn follows.
function Skin.Side(faction)
  if not faction or faction == side then return end
  side = faction
  for texture, cut in pairs(cuts) do
    if SIDED[sheets[texture]] then
      Load(texture, sheets[texture])
      texture:SetTexCoord(cut[1], cut[2], cut[3], cut[4])
    end
  end
end

function Skin.Apply(texture, name)
  if shown[texture] == name then return end
  shown[texture] = name
  local piece = UH.Textures[name]
  Cut(texture, piece, 0, piece.w, 0, piece.h)
end

-- The same for a picture that fills the texture, whose size is set: what is too high
-- is cut above and below, so that it is never stretched. sides: cut what is too wide
-- on the left and the right too, for a place much higher than the picture; "left": all of
-- it on the left, for a picture whose subject is on the right (ui/card.lua).
function Skin.Cover(texture, name, sides)
  if shown[texture] == name then return end
  shown[texture] = name
  local piece = UH.Textures[name]
  local cut = math.max(0, piece.h - piece.w * texture:GetHeight() / texture:GetWidth()) / 2
  local wide = sides and math.max(0, piece.w - piece.h * texture:GetWidth() / texture:GetHeight()) or 0
  local left = sides == "left" and wide or wide / 2
  Cut(texture, piece, left, piece.w - wide + left, cut, piece.h - cut)
end

function Skin.Icon(parent, name, x, y, width, height, layer)
  local texture = parent:CreateTexture(nil, layer or "ARTWORK")
  texture:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
  texture:SetWidth(width)
  texture:SetHeight(height or width)
  if name then Skin.Apply(texture, name) end
  return texture
end

-- Another piece of the same size on a sliced one: its state changed.
function Skin.Face(face, name)
  if face.name == name then return end
  face.name = name
  local piece = UH.Textures[name]
  local xs = { 0, piece.capX, piece.w - piece.capX, piece.w }
  local ys = face.rows == 1 and { 0, piece.h } or { 0, piece.capY, piece.h - piece.capY, piece.h }
  for index, texture in ipairs(face) do
    local column, row = (index - 1) % 3 + 1, math.floor((index - 1) / 3) + 1
    Cut(texture, piece, xs[column], xs[column + 1], ys[row], ys[row + 1])
  end
end

local function Textures(owner, count, layer)
  local face = {}
  for index = 1, count do face[index] = owner:CreateTexture(nil, layer or "BACKGROUND") end
  return face
end

-- A strip of this height over the whole width of area (owner itself when nil): the
-- two ends keep their proportions.
function Skin.Strip(owner, name, height, layer, area)
  area = area or owner
  local piece = UH.Textures[name]
  local face, cap = Textures(owner, 3, layer), piece.capX * height / piece.h
  face.rows = 1
  local left, middle, right = face[1], face[2], face[3]
  left:SetPoint("TOPLEFT", area, "TOPLEFT", 0, 0)
  left:SetPoint("BOTTOMRIGHT", area, "BOTTOMLEFT", cap, 0)
  middle:SetPoint("TOPLEFT", area, "TOPLEFT", cap, 0)
  middle:SetPoint("BOTTOMRIGHT", area, "BOTTOMRIGHT", -cap, 0)
  right:SetPoint("TOPLEFT", area, "TOPRIGHT", -cap, 0)
  right:SetPoint("BOTTOMRIGHT", area, "BOTTOMRIGHT", 0, 0)
  Skin.Face(face, name)
  return face
end

-- The frame of a gauge, clear inside, drawn over its fill, which then follows the cut corners.
-- In pixels of the piece: the corners are 4, the sides 2.
function Skin.Rim(owner, height)
  local piece = UH.Textures.BarRim
  local scale, w, h = height / piece.h, piece.w, piece.h
  local c, t = 4 * scale, 2 * scale
  -- { cut left, right, top, bottom, from, x, y, to, x, y }
  local parts = {
    { 0, 4, 0, 4, "TOPLEFT", 0, 0, "TOPLEFT", c, -c },
    { 4, w - 4, 0, 2, "TOPLEFT", c, 0, "TOPRIGHT", -c, -t },
    { w - 4, w, 0, 4, "TOPRIGHT", -c, 0, "TOPRIGHT", 0, -c },
    { 0, 2, 4, h - 4, "TOPLEFT", 0, -c, "BOTTOMLEFT", t, c },
    { w - 2, w, 4, h - 4, "TOPRIGHT", -t, -c, "BOTTOMRIGHT", 0, c },
    { 0, 4, h - 4, h, "BOTTOMLEFT", 0, c, "BOTTOMLEFT", c, 0 },
    { 4, w - 4, h - 2, h, "BOTTOMLEFT", c, t, "BOTTOMRIGHT", -c, 0 },
    { w - 4, w, h - 4, h, "BOTTOMRIGHT", -c, c, "BOTTOMRIGHT", 0, 0 },
  }
  for _, part in ipairs(parts) do
    local texture = owner:CreateTexture(nil, "OVERLAY")
    texture:SetPoint("TOPLEFT", owner, part[5], part[6], part[7])
    texture:SetPoint("BOTTOMRIGHT", owner, part[8], part[9], part[10])
    Cut(texture, piece, part[1], part[2], part[3], part[4])
  end
end

-- The scale of the border of a panel, the only frame inside the window: 8 for a corner, 2 for its rim.
Skin.PANEL = 0.5
-- The same for the frame of a card, painted three pixels a unit: 7 for a corner, 2 for its rim.
Skin.CARD = 1 / 3
-- The same for the light behind a line of a list, painted two pixels a unit.
Skin.LIGHT = 0.5

-- The front of a merchant's house around a window of this size: posts, a roof and its awning,
-- a stone wall, and a corner for each side of the game. Everything is y down from the top of
-- owner. What stands out of the window is 54 high and 24 wide; low: nothing above it, for a
-- phone, whose screen the window fills.
Skin.WALL = 20   -- the height of the stone
function Skin.Front(owner, width, height, low)
  local function Put(name, x, y, wide, high, layer, mirror)
    local texture, piece = Skin.Icon(owner, nil, x, -y, wide, high, layer or "BORDER"), UH.Textures[name]
    local left, right = 0, piece.w
    if mirror then left, right = right, left end
    Cut(texture, piece, left, right, 0, piece.h)
  end
  local back = Skin.Icon(owner, nil, 4, -4, width - 8, height - 8, "BACKGROUND")
  back:SetTexture("Interface\\Buttons\\WHITE8X8")
  back:SetVertexColor(17 / 255, 19 / 255, 20 / 255)
  local top, foot = low and 26 or 62, height - Skin.WALL
  -- The posts pass under the corners. Three pieces each, a little longer than painted.
  for index = 0, 2 do
    local step = (foot - top) / 3
    Put("Post", 1.5, top + index * step, 15.8, step)
    Put("Post", width - 17.3, top + index * step, 15.8, step, nil, true)
  end
  -- One awning from post to post, seen between the hooks of the sign: 17 stripes, 11, then 17.
  local stripe, hem, cloth = (width - 28) / 45, low and 8 or 10, low and 14 or 16
  Put("Awning", 14, hem, 17 * stripe, cloth)
  Put("AwningMiddle", 14 + 17 * stripe, hem, 11 * stripe, cloth)
  Put("Awning", 14 + 28 * stripe, hem, 17 * stripe, cloth, nil, true)
  -- From the goods to the chest: whole pieces, painted 206 long, so that no stone is cut.
  local long = width - 260
  local count = math.max(1, math.floor(long / 206 + 0.5))
  for index = 0, count - 1 do
    Put("Wall", 94 + index * long / count, foot, long / count, Skin.WALL)
  end
  Put("CornerGoods", -24, height - 72, 120, 72, "ARTWORK")
  Put("CornerWealth", width - 168, foot, 172, Skin.WALL, "ARTWORK")
  if low then
    Put("Beam", 26, -1.5, 220, 9.5)
    Put("Beam", 246, -1.5, width - 492, 9.5)   -- behind the gable
    Put("Beam", width - 246, -1.5, 220, 9.5, nil, true)
    Put("CornerPlate", -2, -3, 34, 31, "ARTWORK")
    Put("CornerPlate", width - 32, -3, 34, 31, "ARTWORK", true)
  else
    -- One low roof from the house to the forge, under their eaves and behind the gable: whole
    -- pieces, painted 87 long, so that no tile is cut.
    long = width - 98
    count = math.max(1, math.floor(long / 87 + 0.5))
    for index = 0, count - 1 do
      Put("Roof", 48 + index * long / count, -22, long / count, 33)
    end
    Put("CornerHouse", -6.8, -53, 71, 125, "ARTWORK")
    Put("CornerForge", width - 63.2, -54, 70, 126, "ARTWORK")
  end
end

-- A box over the whole of area (owner itself when nil). scale: the size of its border and
-- corners, 1 when nil; smaller is thinner.
function Skin.Box(owner, name, scale, layer, area)
  scale, area = scale or 1, area or owner
  local piece = UH.Textures[name]
  local face, w, h = Textures(owner, 9, layer), piece.capX * scale, piece.capY * scale
  face.rows = 3
  -- Each part between two points of area: { from, x, y, to, x, y }.
  local places = {
    { "TOPLEFT", 0, 0, "TOPLEFT", w, -h }, { "TOPLEFT", w, 0, "TOPRIGHT", -w, -h }, { "TOPRIGHT", -w, 0, "TOPRIGHT", 0, -h },
    { "TOPLEFT", 0, -h, "BOTTOMLEFT", w, h }, { "TOPLEFT", w, -h, "BOTTOMRIGHT", -w, h }, { "TOPRIGHT", -w, -h, "BOTTOMRIGHT", 0, h },
    { "BOTTOMLEFT", 0, h, "BOTTOMLEFT", w, 0 }, { "BOTTOMLEFT", w, h, "BOTTOMRIGHT", -w, 0 }, { "BOTTOMRIGHT", -w, h, "BOTTOMRIGHT", 0, 0 },
  }
  for index, place in ipairs(places) do
    face[index]:SetPoint("TOPLEFT", area, place[1], place[2], place[3])
    face[index]:SetPoint("BOTTOMRIGHT", area, place[4], place[5], place[6])
  end
  Skin.Face(face, name)
  return face
end
