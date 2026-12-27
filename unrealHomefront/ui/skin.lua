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
-- it on the left, for a picture whose subject is on the right (ui/card.lua). "top": keep the
-- whole top and cut below only, for a picture whose bottom is in the shadow (Kit.Card).
function Skin.Cover(texture, name, sides)
  if shown[texture] == name then return end
  shown[texture] = name
  local piece = UH.Textures[name]
  local cut = math.max(0, piece.h - piece.w * texture:GetHeight() / texture:GetWidth())
  local top = sides == "top" and 0 or cut / 2
  local wide = sides and math.max(0, piece.w - piece.h * texture:GetWidth() / texture:GetHeight()) or 0
  local left = sides == "left" and wide or wide / 2
  Cut(texture, piece, left, piece.w - wide + left, top, piece.h - cut + top)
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

-- The two ends of a strip of this height. most: no wider than this.
function Skin.Ends(face, height, most)
  local piece = UH.Textures[face.name]
  local cap = piece.capX * height / piece.h
  if most and most < cap then cap = most end
  if cap == face.cap then return end
  face.cap = cap
  face[1]:SetWidth(cap)
  face[3]:SetWidth(cap)
end

-- A strip of this height over the whole width of area (owner itself when nil): the
-- two ends keep their proportions.
function Skin.Strip(owner, name, height, layer, area)
  area = area or owner
  local face = Textures(owner, 3, layer)
  face.rows = 1
  local left, middle, right = face[1], face[2], face[3]
  left:SetPoint("TOPLEFT", area, "TOPLEFT", 0, 0)
  left:SetPoint("BOTTOMLEFT", area, "BOTTOMLEFT", 0, 0)
  right:SetPoint("TOPRIGHT", area, "TOPRIGHT", 0, 0)
  right:SetPoint("BOTTOMRIGHT", area, "BOTTOMRIGHT", 0, 0)
  middle:SetPoint("TOPLEFT", left, "TOPRIGHT", 0, 0)
  middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT", 0, 0)
  Skin.Face(face, name)
  Skin.Ends(face, height)
  return face
end

-- A gauge moves as the health bars of unrealUI's Modern WoW theme, with the same numbers
-- (barFX, core/media.lua): it slides to its new amount, what is lost lights up in red and
-- fades, and a light passes over what is left.
local SLIDE, NEAR, FADE = 8, 0.002, 0.3   -- how fast it slides; close enough to land; seconds
local LOST, LIT = { 1, 0.15, 0.15, 0.85 }, { 1, 1, 1, 0.3 }
local LEAST = 0.5   -- units: a stock that drifts lights up once it has moved by this much
local AWAY = 2.5    -- seconds without being written: it was hidden, and lands at once
local moving, driver, last = {}, nil, nil

local function Step()
  local now = GetTime()
  local part = math.min(1, math.max(0, now - last) * SLIDE)
  last = now
  for fill in pairs(moving) do
    if not fill.Step(now, part) then moving[fill] = nil end
  end
  if not next(moving) then driver:SetScript("OnUpdate", nil) end
end

local function Move(fill)
  if not next(moving) then
    -- WorldFrame: the full-screen map hides UIParent.
    driver, last = driver or CreateFrame("Frame", nil, WorldFrame), GetTime()
    driver:SetScript("OnUpdate", function() UH.Run("gauge", Step) end)
  end
  moving[fill] = true
end

-- A light over a part of a gauge, which fades.
local function Flash(owner, layer, right, color, add)
  local flash = { area = Skin.Icon(owner, nil, 0, 0, 1, 1, layer) }
  local face, flat = Skin.Strip(owner, "GaugeLight", 1, layer, flash.area), false
  local from, side, near = right and "TOPRIGHT" or "TOPLEFT", right and -1 or 1, right and 3 or 1
  local function Shown(on)
    for index = 0, 3 do
      local texture = index == 0 and flash.area or face[index]
      if on then texture:Show() else texture:Hide() end
    end
  end
  local function Light(share)
    for index = 1, 3 do face[index]:SetVertexColor(color[1], color[2], color[3], color[4] * share) end
  end
  for index = 1, add and 3 or 0 do face[index]:SetBlendMode("ADD") end
  Shown(false)
  -- low, high: 0 to 1 of span.
  function flash.Start(low, high, edge, span, depth, now)
    flash.till, flash.high = now + FADE, high
    Shown(true)
    flash.area:ClearAllPoints()
    flash.area:SetPoint(from, owner, from, side * (edge + low * span), -depth / 4)
    flash.area:SetWidth((high - low) * span)
    flash.area:SetHeight(depth)
    Skin.Ends(face, depth, (high - low) * span / 3)
    if flat ~= (low > 0) then   -- no round end against what is left
      flat = low > 0
      local piece = UH.Textures.GaugeLight
      local left = flat and piece.capX or right and piece.w - piece.capX or 0
      Cut(face[near], piece, left, left + piece.capX, 0, piece.h)
    end
    Light(1)
  end
  function flash.Stop()
    if flash.till then Shown(false) end
    flash.till = nil
  end
  function flash.Fade(now)
    if not flash.till then return false end
    if now >= flash.till then flash.Stop() return false end
    Light((flash.till - now) / FADE)
    return true
  end
  return flash
end

-- What fills a gauge that covers owner, with round ends, from its left, or from its right.
-- over: the layer of its lights in owner, above layer; nil: in a frame of their own.
-- Size(width, height) of the gauge comes first, then Set(share, of), 0 to 1, at each refresh.
-- of: what is measured; another one is shown at once, as nothing was lost.
-- fill.still: always at once. fill.loops: it starts again from 0, which is no loss, and never lights up.
function Skin.Fill(owner, name, layer, right, over)
  local fill = { area = Skin.Icon(owner, nil, 0, 0, 1, 1, layer) }   -- no picture: the place of the three pieces
  fill.face = Skin.Strip(owner, name, 1, layer, fill.area)
  local edge, span, depth, filled
  -- drawn slides to target. marked: where the last light left it.
  local drawn, target, marked, seen, subject = 0, 0, 0, nil, nil
  local lights
  local function Draw()
    local long = span * drawn
    if long == filled then return end
    if long > 0 then
      fill.area:SetWidth(long)
      Skin.Ends(fill.face, depth, long / 3)   -- a tiny amount keeps a middle
    end
    if not filled or long == 0 or filled == 0 then
      for index = 0, 3 do
        local texture = index == 0 and fill.area or fill.face[index]
        if long > 0 then texture:Show() else texture:Hide() end
      end
    end
    filled = long
  end
  -- Made at the first change: most gauges never move while they are seen.
  local function Lights()
    if not lights then
      local place = owner
      if not over then
        place = CreateFrame("Frame", nil, owner)
        place:SetAllPoints(owner)
      end
      lights = { place = place, lost = Flash(place, over, right, LOST), lit = Flash(place, over, right, LIT, true) }
    end
    -- A child does not follow the level of its parent on this client.
    if not over then lights.place:SetFrameLevel(owner:GetFrameLevel() + 1) end
    return lights.lost, lights.lit
  end
  function fill.Size(width, height)
    local from = right and "TOPRIGHT" or "TOPLEFT"
    edge = height / 9
    span, depth, filled, seen = width - 2 * edge, height * 2 / 3, nil, nil
    fill.area:ClearAllPoints()
    fill.area:SetPoint(from, owner, from, right and -edge or edge, -height / 6)
    fill.area:SetHeight(depth)
  end
  function fill.Set(share, of)
    local now = GetTime()
    share = math.max(0, math.min(1, share))
    local still = fill.still or not seen or of ~= subject or now < seen or now - seen > AWAY or fill.loops and share < target
    seen, subject = now, of
    if still then
      drawn, target, marked = share, share, share
      if lights then
        lights.lost.Stop()
        lights.lit.Stop()
      end
      return Draw()
    end
    if share == target then return end
    target = share
    if not fill.loops and math.abs(share - marked) * span >= LEAST then
      local lost, lit = Lights()
      if share < marked then
        lost.Start(share, lost.till and math.max(lost.high, marked) or marked, edge, span, depth, now)
      end
      if share > 0 then lit.Start(0, share, edge, span, depth, now) else lit.Stop() end
      marked = share
    end
    Move(fill)
  end
  -- True while something still moves.
  function fill.Step(now, part)
    if drawn ~= target then
      drawn = drawn + (target - drawn) * part
      if math.abs(target - drawn) <= NEAR then drawn = target end
      Draw()
    end
    local lost = lights and lights.lost.Fade(now)
    local lit = lights and lights.lit.Fade(now)
    return drawn ~= target or lost or lit
  end
  return fill
end

-- The scale of the border of a panel, the only frame inside the window: 8 for a corner, 2 for its rim.
Skin.PANEL = 0.5
-- The same for the frame of a card, painted three pixels a unit: 7 for a corner, 2 for its rim.
Skin.CARD = 1 / 3
-- The same for the light behind a line of a list, painted two pixels a unit.
Skin.LIGHT = 0.5

-- The front of a merchant's house around a window of this size: posts, a roof and its awning,
-- a stone wall, and a corner for each side of the game. Everything is y down from the top of
-- owner. What stands out of the window is 54 high and 24 wide.
Skin.WALL = 20   -- the height of the stone
function Skin.Front(owner, width, height)
  local function Put(name, x, y, wide, high, layer, mirror)
    local texture, piece = Skin.Icon(owner, nil, x, -y, wide, high, layer or "BORDER"), UH.Textures[name]
    local left, right = 0, piece.w
    if mirror then left, right = right, left end
    Cut(texture, piece, left, right, 0, piece.h)
  end
  local back = Skin.Icon(owner, nil, 4, -4, width - 8, height - 8, "BACKGROUND")
  back:SetTexture("Interface\\Buttons\\WHITE8X8")
  back:SetVertexColor(17 / 255, 19 / 255, 20 / 255)
  local top, foot = 62, height - Skin.WALL
  -- The posts pass under the corners. Three pieces each, a little longer than painted.
  for index = 0, 2 do
    local step = (foot - top) / 3
    Put("Post", 1.5, top + index * step, 15.8, step)
    Put("Post", width - 17.3, top + index * step, 15.8, step, nil, true)
  end
  -- One awning from post to post, seen between the hooks of the sign: 17 stripes, 11, then 17.
  local stripe, hem, cloth = (width - 28) / 45, 10, 16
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
