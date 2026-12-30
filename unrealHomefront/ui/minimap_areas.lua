local UH = UnrealHomefront
local Map = UH.Map

-- The shapes and icons of the map of the zone around the player on the minimap, as Warfront's
-- modules/minimap_areas.lua draws them. With Warfront, which draws its own, only the
-- settlements it leaves out.

-- Yards across the minimap by zoom, Warfront's values. Only the first one was measured.
local OUTDOOR = { 466.6667, 400, 333.3333, 266.6667, 200, 133.3333 }
local INDOOR = { 300, 240, 180, 120, 80, 50 }
local PROFILE = "Interface\\AddOns\\unrealHomefront\\media\\contour"
local ALPHA = 0.6          -- lighter than the map: the terrain and the blips stay readable
local INTERVAL = 0.05
local REFRESH = 1          -- between two looks at the shape of the minimap
local GLIDE = 0.5          -- Core reads the position twice a second: moved smoothly between
local MOVE = 0.5           -- pixels
local BAND = 2             -- the height of the bands a strip is cut into along the round edge
local INSET = 1
local MAX_STRIPS = 1500
local ICON = 23            -- the size of Warfront's on the minimap

local frame, last, lookedAt
local settling = 5         -- the first looks: a place set during login does not always hold
local strips, used, shown = {}, 0, 0
local towns, sites = {}, {}            -- the icons, used again in each zone
local zone, ground, areas, mine        -- of the player: map key, size in yards, shapes, how many are ours
local atX, atY, fromX, fromY, goalX, goalY, movedAt
local laidX, laidY, laidYards, laidSize, laidHeight
local square, pending = false, false
local view = {}

local function HideRest(from)
  for index = from, shown do strips[index]:Hide() end
  shown = from - 1
end

local function HideAll()
  HideRest(1)
  for _, icon in ipairs(towns) do icon:Hide() end
  for _, icon in ipairs(sites) do icon:Hide() end
end

local function Clear()
  HideAll()
  atX, laidX = nil, nil
end

-- One rectangle in pixels from the centre of the minimap, y downwards.
local function Draw(left, top, right, bottom, u1, u2, tint)
  if used >= MAX_STRIPS or right <= left or bottom <= top then return end
  used = used + 1
  local strip = strips[used]
  if not strip then
    strip = frame:CreateTexture(nil, "ARTWORK")
    strip:SetTexture(PROFILE)
    strips[used] = strip
  end
  strip:Show()
  if strip.tint ~= tint then
    strip.tint = tint
    strip:SetVertexColor(tint[1], tint[2], tint[3], ALPHA * (tint[4] or 1))
  end
  strip:SetTexCoord(u1, u2, 0.25, 0.75)
  strip:ClearAllPoints()
  strip:SetPoint("TOPLEFT", frame, "CENTER", left, -top)
  strip:SetWidth(right - left)
  strip:SetHeight(bottom - top)
end

-- Nothing clips what lies outside the minimap: each strip is cut to its shape.
local function Cut(record, tint)
  local left, right = (record[1] - view.x) * view.width, (record[3] - view.x) * view.width
  local top, bottom = (record[2] - view.y) * view.height, (record[4] - view.y) * view.height
  local wide, high = view.wide, view.high
  if right <= -wide or left >= wide or bottom <= -high or top >= high then return end
  local u, slope = record[5], (record[6] - record[5]) / (right - left)
  if square then
    local l, r = math.max(left, -wide), math.min(right, wide)
    Draw(l, math.max(top, -high), r, math.min(bottom, high), u + slope * (l - left), u + slope * (r - left), tint)
    return
  end
  local radius = view.radius
  local farX, farY = math.max(math.abs(left), math.abs(right)), math.max(math.abs(top), math.abs(bottom))
  if farX * farX + farY * farY <= radius * radius then
    Draw(left, top, right, bottom, u, record[6], tint)
    return
  end
  local y, stop = math.max(top, -radius), math.min(bottom, radius)
  while y < stop do
    local below = math.min(y + BAND, stop)
    local middle = (y + below) / 2
    local half = math.sqrt(math.max(0, radius * radius - middle * middle))
    local l, r = math.max(left, -half), math.min(right, half)
    if r > l then Draw(l, y, r, below, u + slope * (l - left), u + slope * (r - left), tint) end
    y = below
  end
end

-- The strips of a shape and the box around them.
local function Build(area)
  local records = Map.Records(area.id, area.shape)
  local left, top, right, bottom = 1, 1, 0, 0
  for index = 1, #records do
    local record = records[index]
    left, top = math.min(left, record[1]), math.min(top, record[2])
    right, bottom = math.max(right, record[3]), math.max(bottom, record[4])
  end
  area.records, area.left, area.top, area.right, area.bottom = records, left, top, right, bottom
end

local function Near(area)
  return (area.right - view.x) * view.width > -view.wide and (area.left - view.x) * view.width < view.wide
    and (area.bottom - view.y) * view.height > -view.high and (area.top - view.y) * view.height < view.high
end

-- Whole or not at all: an icon is not cut at the edge.
local function PlaceIcon(area)
  local x = (area.x - view.x) * view.width + area.beside * ICON
  local y = (area.y - view.y) * view.height
  local inside
  if square then
    inside = math.abs(x) <= view.wide - ICON / 2 and math.abs(y) <= view.high - ICON / 2
  else
    local reach = view.radius - ICON / 2
    inside = reach > 0 and x * x + y * y <= reach * reach
  end
  local icon = area.icon
  if not inside then
    icon:Hide()
    return
  end
  icon:Show()
  icon:ClearAllPoints()
  icon:SetPoint("CENTER", frame, "CENTER", x, -y)
end

local function Lay()
  local built = false
  used, pending = 0, false
  for index = 1, #areas do
    local area = areas[index]
    local tint = not area.theirs and area.tint
    if area.theirs then area.icon:Hide() else PlaceIcon(area) end
    -- One at a time, some milliseconds each, once a session.
    if tint and not area.records and not built then
      Build(area)
      built = true
    end
    if tint and not area.records then
      pending = true
    elseif tint and Near(area) then
      for number = 1, #area.records do Cut(area.records[number], tint) end
    end
  end
  local drawn = used
  shown = math.max(shown, drawn)
  HideRest(drawn + 1)
end

-- Marks the places Warfront draws; true when that changed (its campaign, or its places
-- hidden or shown).
local function Claim()
  local warfront, changed = type(Warfront) == "table", false
  mine = 0
  for index = 1, #areas do
    local area = areas[index]
    local theirs = warfront and (not area.town or Map.OnWarfront(area.id))
    if theirs ~= area.theirs then area.theirs, changed = theirs, true end
    if not theirs then mine = mine + 1 end
  end
  return changed
end

local function Enter(core, key)
  zone, ground, areas, atX, laidX = key, nil, Map.Areas(key), nil, nil
  for name, map in pairs(UH.Maps) do
    if core.MapKey(name) == key then ground = map end
  end
  HideAll()
  local town, site = 0, 0
  for _, area in ipairs(areas) do
    local list, index
    if area.town then
      town = town + 1
      list, index = towns, town
    else
      site = site + 1
      list, index = sites, site
    end
    if not list[index] then
      list[index] = frame:CreateTexture(nil, "OVERLAY")
      list[index]:SetWidth(ICON)
      list[index]:SetHeight(ICON)
    end
    area.icon = list[index]
    Map.Picture(area.icon, area)
    area.icon:Hide() -- shown once placed
  end
  Claim()
end

local function Update(now)
  -- With Warfront, most zones have nothing of ours: one look a second, nothing more.
  if mine == 0 and lookedAt and now >= lookedAt and now - lookedAt < REFRESH then return end
  local core = UH.Core()
  local key, x, y
  if core then key, x, y = core.Position() end
  if not key then
    -- Another zone on the map of the world: the last drawing stays.
    if not core or not WorldMapFrame or not WorldMapFrame:IsVisible() then Clear() end
    return
  end
  if key ~= zone then Enter(core, key) end
  if mine == 0 then
    Claim()
    if mine == 0 then
      if atX then Clear() end
      lookedAt = now
      return
    end
    lookedAt = nil
  end
  if not atX then
    atX, atY, fromX, fromY, goalX, goalY, movedAt = x, y, x, y, x, y, now
  elseif x ~= goalX or y ~= goalY then
    fromX, fromY, goalX, goalY, movedAt = atX, atY, x, y, now
  end
  local share = math.max(0, math.min(1, (now - movedAt) / GLIDE))
  atX, atY = fromX + (goalX - fromX) * share, fromY + (goalY - fromY) * share

  -- Indoors the minimap covers fewer yards at the same zoom.
  local indoors = type(IsIndoors) == "function" and IsIndoors()
  local yards = (indoors and INDOOR or OUTDOOR)[(Minimap:GetZoom() or 0) + 1]
  local size, height = Minimap:GetWidth(), Minimap:GetHeight()
  if not ground or not yards or not size or size <= 0 or not height or height <= 0 then
    HideAll()
    laidX = nil
    return
  end
  local width, tall = ground[4] * size / yards, ground[5] * size / yards
  local due = not laidX
  if not lookedAt or now < lookedAt or now - lookedAt >= REFRESH then
    local shape = UH.SquareMinimap()
    local claimed = Claim()
    due = due or claimed or settling > 0 or shape ~= square
    settling, square, lookedAt = math.max(0, settling - 1), shape, now
  end
  if not due and not pending and yards == laidYards and size == laidSize and height == laidHeight
    and math.abs(atX - laidX) / 100 * width < MOVE and math.abs(atY - laidY) / 100 * tall < MOVE then return end
  laidX, laidY, laidYards, laidSize, laidHeight = atX, atY, yards, size, height
  view.x, view.y, view.width, view.height = atX / 100, atY / 100, width, tall
  view.wide, view.high = size / 2 - INSET, height / 2 - INSET
  view.radius = math.min(view.wide, view.high)
  Lay()
end

-- A child of the minimap runs only while the minimap is on screen.
UH.EverySecond(function()
  if frame or not Minimap then return end
  frame = CreateFrame("Frame", "HomefrontMinimapAreas", Minimap)
  frame:SetAllPoints(Minimap)
  frame:EnableMouse(false)
  local failed = false
  frame:SetScript("OnUpdate", function()
    local now = GetTime()
    if failed or last and now >= last and now - last < INTERVAL then return end
    last = now
    local ok, err = pcall(Update, now)
    -- Said once, not at every frame.
    if not ok then
      failed = true
      UH.errors[#UH.errors + 1] = "minimap areas: " .. tostring(err)
    end
  end)
end)
