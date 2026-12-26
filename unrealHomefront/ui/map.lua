local UH = UnrealHomefront
local L, Skin, Window = UH.L, UH.Skin, UH.Window

-- A visible Warfront Stronghold carries the settlement's tooltip lines instead of
-- a second marker. Any other settlement has its marker and its area at its own
-- place: a Warfront Outpost of the same name may stand well away from it.
-- The mines, farms and forests show what is left, with or without Warfront.
-- The transport under way shows where to load and where to deliver, on every map.
local Map = {}
UH.Map = Map

local SETTLEMENT_ATLAS = "Interface\\AddOns\\unrealHomefront\\media\\Textures\\UHSettlementHamlet"
local COLORS = { A = { 0.35, 0.6, 1 }, H = { 1, 0.3, 0.25 } }
local FACTIONS = { A = "ALLIANCE", H = "HORDE" }

-- The bars of the places: the matte colours of the window, without its frame, too heavy at this size.
local BAR_WIDTH, BAR_HEIGHT = 30, 5  -- of Warfront's bar, before its zoom
local UNDER, IRON_UNDER = 2, 8       -- below the number: its bar, then the Iron one
local KINDS = { GOLD_MINE = "mine", FARM = "farm", FOREST = "forest" }
local ICON = 21                      -- the size of Warfront's place pictures
local GROWTH = { power = 0.3, max = 1.8 } -- of the icons on a zoomed map, as Warfront's
local IRON = "Iron"                  -- a resource name: English has no text for it

local holder, shownMap, width, height, places, revision
local pins = {}
local sites = {}                     -- the pictures of the places, without Warfront
local bars = {}                      -- [Warfront's entry] = our Iron bar
local last

-- The shape of each settlement and, without Warfront, of each place, as Warfront
-- draws them and in its colours (ui/contours.lua).
local PROFILE = "Interface\\AddOns\\unrealHomefront\\media\\contour"
local GREY = { 0.72, 0.72, 0.72 }    -- a place nobody owns, or both factions share
local TINTS = { A = { 0.1, 0.42, 1 }, H = { 0.9, 0.12, 0.08 } }
local SHAPED = { sites, pins }       -- a pin with an id and a tint has a shape
local records = {}                   -- [place] = its strips, built once a session
local strips = {}                    -- the textures, used again for any place
local ground                         -- under the icons of the map
local stale, laid = true, {}         -- laid: the part of the map they were placed for

-- The potentials of the zone, in the bottom right corner of the map until the mouse
-- moves them. Their place is counted from that corner, in units of the whole map.
local NATURE = { "Wood", "Food", "Iron", "Gold" } -- as in the window of a settlement
local NATURE_WIDTH, NATURE_HEIGHT, NATURE_EDGE, NATURE_ALPHA = 240, 48, 8, 0.55
local nature

-- The transport under way: a cart with a green arrow up where to load, a red one down
-- where to deliver.
local CART, ARROW, OVER = 28, 18, 9  -- OVER: how far the arrow stands out of the cart
local LIFT = (ICON + CART) / 2       -- on the map of a zone, above the picture of the place
local marks, route = {}, {}          -- route: what the marks were placed for

-- The map file shown, or nil for a continent or the world.
local function Shown()
  if GetCurrentMapZone() == 0 then return nil end
  local name = GetMapInfo()
  if type(name) ~= "string" or name == "" then return nil end
  local core = UH.Core()
  local aliases = core and core.Rules and core.Rules.maps
  return core and core.MapKey(aliases and aliases[name] or name)
end

local function Tooltip()
  return WorldMapTooltip or GameTooltip
end

-- Open or not yet.
local function Town(id)
  return UH.World.settlements[id] or UH.World.later[id]
end

-- The settlement's own lines, in either tooltip.
local function Part(tooltip, id)
  local town = Town(id)
  local color = COLORS[town.faction]
  tooltip:AddLine(string.format(L("SETTLEMENT_PART"), L(FACTIONS[town.faction])), color[1], color[2], color[3])
  if UH.World.later[id] then
    tooltip:AddLine(L("OPENS_LATER"), 1, 1, 1)
    return
  end
  -- What another faction's settlement holds is not shown.
  local core = UH.Core()
  local settlement = core and core.Faction() == town.faction and UH.Market.State(id)
  if settlement then
    local whole = Window.Kit.Whole
    tooltip:AddLine(string.format(L("POPULATION"), whole(settlement.population), whole(settlement.housing)), 1, 1, 1)
    tooltip:AddLine(Window.Kit.Security(UH.Hunt.Zone(id)), 1, 1, 1)
    local hunt = UH.Hunt.Current()
    if hunt and hunt.place == id then
      tooltip:AddLine(string.format(L("HUNT_PROGRESS"), hunt.kills, UH.Settings.hunt.monsters), 1, 0.82, 0)
    end
  end
end

local function Sorted()
  local ids = {}
  for id in pairs(UH.World.settlements) do ids[#ids + 1] = id end
  for id in pairs(UH.World.later) do ids[#ids + 1] = id end
  table.sort(ids)
  return ids
end

local function Same(town, area)
  local core = UH.Core()
  return core ~= nil and area.label == town.name and core.MapKey(area.map) == core.MapKey(town.map)
end

-- Warfront's map when its places are on screen.
local function Places()
  local map = type(Warfront) == "table" and Warfront.Map
  if not map or not map.areas then return nil end
  if not map.enabled or map:Hidden() then return nil end
  return map
end

-- "SETTLEMENT" is Warfront's own word for a Stronghold.
local function Section(tooltip, area)
  if area.type ~= "SETTLEMENT" then return end
  for _, id in ipairs(Sorted()) do
    if Same(Town(id), area) then
      tooltip:AddGap(6)
      Part(tooltip, id)
    end
  end
end

-- Warfront draws nothing for a Stronghold its campaign leaves out (not enabled).
local function OnStronghold(town)
  for _, area in pairs(places and places.areas or {}) do
    if area.type == "SETTLEMENT" and area.enabled and Same(town, area) then return true end
  end
  return false
end

local function Describe(pin)
  local tooltip = Tooltip()
  tooltip:SetOwner(pin, "ANCHOR_RIGHT")
  tooltip:SetText(Town(pin.id).name, 1, 0.82, 0)
  Part(tooltip, pin.id)
  tooltip:Show()
  pin.open = true
end

local function Hide(pin)
  pin.open = false
  Tooltip():Hide()
end

local function Pointer(pin, describe)
  pin:SetScript("OnEnter", function(self) describe(self) end)
  pin:SetScript("OnLeave", function(self) Hide(self) end)
  -- A phone has no hover: a touch shows it, the next one hides it.
  pin:SetScript("OnClick", function(self)
    local core = UH.Core()
    if not core or not core.Mobile() then return end
    if self.open then Hide(self) else describe(self) end
  end)
end

local function Pin(index)
  local pin = pins[index]
  if pin then return pin end
  pin = CreateFrame("Button", nil, holder)
  pin:SetWidth(ICON)
  pin:SetHeight(ICON)
  pin.icon = pin:CreateTexture(nil, "OVERLAY")
  pin.icon:SetAllPoints(pin)
  pin.icon:SetTexture(SETTLEMENT_ATLAS)
  Pointer(pin, Describe)
  pins[index] = pin
  return pin
end

-- The part of the canvas on screen, as shares of it, and the zoom. unrealUI and
-- unrealMap zoom the map by scaling its canvas, and nothing clips what lies outside.
local function Visible()
  local ui, addon = UnrealUI, unrealMap
  local window = type(addon) == "table" and addon.MapWindow
  local state, part
  if type(ui) == "table" and ui.WorldMapZoomState and ui.WorldMapZoomWindow then
    state, part = ui.WorldMapZoomState, ui.WorldMapZoomWindow
  elseif type(window) == "table" and window.ZoomState and window.ZoomWindow then
    state, part = window.ZoomState, window.ZoomWindow
  end
  if not state then return 0, 0, 1, 1, 1 end
  local ok, zoom = pcall(state)
  if not ok or type(zoom) ~= "number" or zoom <= 1 then return 0, 0, 1, 1, 1 end
  local found, left, top, right, bottom = pcall(part)
  if not found or type(left) ~= "number" or type(top) ~= "number" or type(right) ~= "number"
      or type(bottom) ~= "number" then return 0, 0, 1, 1, zoom end
  return left, top, right, bottom, zoom
end

-- The size of an icon on the canvas. On screen it grows with the zoom, but less
-- than the map.
local function Shrink(zoom)
  return zoom > 1 and math.min(GROWTH.max, zoom ^ GROWTH.power) / zoom or 1
end

local function Place(map)
  local count = 0
  if map then
    local core = UH.Core()
    for _, id in ipairs(Sorted()) do
      local town = Town(id)
      if core.MapKey(town.map) == map and not OnStronghold(town) then
        count = count + 1
        local pin = Pin(count)
        pin.id, pin.shape, pin.tint = id, town, TINTS[town.faction]
        local left = town.faction == "A" and 0 or 0.5
        pin.icon:SetTexCoord(left, left + 0.5, 0, 0.5)
        pin.x, pin.y = town.x / 100, town.y / 100
        -- Both factions may have one place of the same name: side by side, on one
        -- grey area.
        local beside = 0
        for other = 1, count - 1 do
          local near = Town(pins[other].id)
          if math.abs(near.x - town.x) < 1 and math.abs(near.y - town.y) < 1 then
            beside = beside + ICON
            pins[other].tint, pin.tint = GREY, nil
          end
        end
        pin.beside, pin.zoom = beside, nil
      end
    end
  end
  for index = count + 1, table.getn(pins) do
    pins[index].id = nil
    pins[index]:Hide()
  end
end

local function DrawPins(left, top, right, bottom, zoom)
  for _, pin in ipairs(pins) do
    if pin.id then
      if pin.x >= left and pin.x <= right and pin.y >= top and pin.y <= bottom then
        -- Shown before it is placed: SetPoint on a hidden frame does not always take on this client.
        pin:Show()
        if pin.zoom ~= zoom then
          local scale = Shrink(zoom)
          pin.zoom = zoom
          pin:SetWidth(ICON * scale)
          pin:SetHeight(ICON * scale)
          pin:ClearAllPoints()
          pin:SetPoint("CENTER", holder, "TOPLEFT", pin.x * width + pin.beside * scale, -pin.y * height)
        end
      else
        pin:Hide()
      end
    end
  end
end

-- A fill and a dark rest, side by side on OVERLAY, since this client may not draw a
-- BACKGROUND under them in a child frame.
local function Gauge(parent)
  local bar = CreateFrame("Frame", nil, parent)
  bar:SetAllPoints(parent)
  bar:EnableMouse(false)
  bar.back = bar:CreateTexture(nil, "OVERLAY")
  bar.back:SetTexture("Interface\\Buttons\\WHITE8X8")
  bar.back:SetVertexColor(11 / 255, 12 / 255, 13 / 255)
  bar.fill = bar:CreateTexture(nil, "OVERLAY")
  return bar
end

local function Paint(bar, resource)
  Skin.Apply(bar.fill, "Map" .. resource)
end

-- under: how far below the number, before the scale.
local function Set(bar, label, under, level, stock, scale)
  bar:Show()   -- before it is placed, as a pin
  if bar.level ~= level or bar.stock ~= stock or bar.scale ~= scale then
    local width, height = BAR_WIDTH * scale, BAR_HEIGHT * scale
    local filled = width * level / stock
    if level > 0 and filled < scale then filled = scale end
    if bar.scale ~= scale then
      -- Both shown before they are placed; which of them stays is said below.
      bar.fill:Show()
      bar.back:Show()
      bar.fill:SetHeight(height)
      bar.fill:ClearAllPoints()
      bar.fill:SetPoint("TOPLEFT", label, "BOTTOM", -width / 2, -under * scale)
      bar.back:SetHeight(height)
      bar.back:ClearAllPoints()
      bar.back:SetPoint("TOPRIGHT", label, "BOTTOM", width / 2, -under * scale)
    end
    bar.level, bar.stock, bar.scale = level, stock, scale
    if filled > 0 then
      bar.fill:SetWidth(filled)
      bar.fill:Show()
    else
      bar.fill:Hide()
    end
    if width - filled > 0.01 then
      bar.back:SetWidth(width - filled)
      bar.back:Show()
    else
      bar.back:Hide()
    end
  end
end

-- With Warfront: the Iron left in each Gold Mine, under its Gold bar.
local function Bar(entry)
  local bar = bars[entry]
  if bar then return bar end
  bar = Gauge(entry.labelFrame)
  Paint(bar, "Iron")
  bars[entry] = bar
  return bar
end

-- Warfront shows at least one piece of its bar whenever it shows the bar.
local function Stocked(entry)
  local back, fill = entry.stockBarBack, entry.stockBarFill
  return back and fill and entry.stockLabel and entry.labelFrame and (back:IsShown() or fill:IsShown())
end

local function Mines(map)
  -- Warfront hides the pieces of its bar, not the frame ours hangs on.
  for entry, bar in pairs(bars) do
    if not map or not Stocked(entry) then bar:Hide() end
  end
  for id, entry in pairs(map and map.groups or {}) do
    local area = map.areas[id]
    if area and area.type == "GOLD_MINE" and Stocked(entry) then
      local level, stock = UH.Iron.Left(id)
      if level then
        local bar = Bar(entry)
        -- Warfront moves its labels up and down the levels; a child does not follow.
        local above = entry.labelFrame:GetFrameLevel()
        if bar:GetFrameLevel() ~= above then bar:SetFrameLevel(above) end
        Set(bar, entry.stockLabel, IRON_UNDER, level, stock, entry.stockBarScale or 1)
      end
    end
  end
end

-- Without Warfront, its mines, farms and forests are drawn here much as it draws
-- them: its shape, a picture, what is left, and a bar in the colour of the resource.
local function Tell(pin)
  local tooltip = Tooltip()
  tooltip:SetOwner(pin, "ANCHOR_RIGHT")
  tooltip:SetText(pin.name, 1, 0.82, 0)
  if pin.text then tooltip:AddLine(L(pin.resource) .. ": " .. pin.text, 1, 1, 1) end
  if pin.mine and pin.ironText then tooltip:AddLine(L(IRON) .. ": " .. pin.ironText, 1, 1, 1) end
  tooltip:Show()
  pin.open = true
end

local function SitePin(index)
  local pin = sites[index]
  if pin then return pin end
  pin = CreateFrame("Button", nil, holder)
  pin:SetWidth(ICON)
  pin:SetHeight(ICON)
  pin.icon = pin:CreateTexture(nil, "ARTWORK")
  pin.icon:SetAllPoints(pin)
  pin.label = pin:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  pin.label:SetPoint("TOP", pin.icon, "BOTTOM", 0, 3)
  pin.bar, pin.ironBar = Gauge(pin), Gauge(pin)
  Paint(pin.ironBar, "Iron")
  Pointer(pin, Tell)
  sites[index] = pin
  return pin
end

-- The middle of the box around the outline, as Warfront places its pictures.
local function Middle(outline)
  local left, right, top, bottom = outline[1], outline[1], outline[2], outline[2]
  for index = 3, table.getn(outline) - 1, 2 do
    local x, y = outline[index], outline[index + 1]
    left, right = math.min(left, x), math.max(right, x)
    top, bottom = math.min(top, y), math.max(bottom, y)
  end
  return (left + right) / 200, (top + bottom) / 200
end

-- shape: a circle or an outline, as described in data/world.lua.
local function Records(shape)
  local vertices, outline = {}, shape.outline or {}
  local circle = shape.radius and { type = "circle", x = shape.x, y = shape.y, radius = shape.radius } or nil
  for index = 1, table.getn(outline) - 1, 2 do
    vertices[#vertices + 1] = { outline[index], outline[index + 1] }
  end
  local Contours, patches, done = UH.Contours, nil, false
  local build = Contours.BeginBuild(nil, vertices, circle)
  while not done do done, patches = Contours.StepBuild(build, 1000) end
  local grid, list = Contours.GRID, {}
  for _, patch in ipairs(patches) do
    local left, top = math.max(0, patch[1]), math.max(0, patch[2])
    local right, bottom = math.min(grid, patch[3]), math.min(grid, patch[4])
    if right > left and bottom > top then
      list[#list + 1] = { left / grid, top / grid, right / grid, bottom / grid,
        Contours.ProfileU(patch[5]), Contours.ProfileU(patch[6]) }
    end
  end
  return list
end

local function Strip(index)
  local strip = strips[index]
  if not strip then
    strip = ground:CreateTexture(nil, "ARTWORK")
    strip:SetTexture(PROFILE)
    strips[index] = strip
  end
  return strip
end

-- Nothing clips a zoomed map: each strip is cut to the part on screen.
local function Lay(left, top, right, bottom)
  local count = 0
  for _, list in ipairs(SHAPED) do
    for _, pin in ipairs(list) do
      local tint = pin.tint
      for _, record in ipairs(pin.id and tint and records[pin.id] or {}) do
        local x1, x2 = math.max(record[1], left), math.min(record[3], right)
        local y1, y2 = math.max(record[2], top), math.min(record[4], bottom)
        if x2 > x1 and y2 > y1 then
          local slope = (record[6] - record[5]) / (record[3] - record[1])
          count = count + 1
          local strip = Strip(count)
          strip:SetVertexColor(tint[1], tint[2], tint[3], 1)
          strip:SetTexCoord(record[5] + (x1 - record[1]) * slope, record[6] - (record[3] - x2) * slope, 0.25, 0.75)
          strip:ClearAllPoints()
          strip:SetPoint("TOPLEFT", ground, "TOPLEFT", x1 * width, -y1 * height)
          strip:SetWidth(math.max(0.1, (x2 - x1) * width))
          strip:SetHeight(math.max(0.1, (y2 - y1) * height))
          strip:Show()
        end
      end
    end
  end
  for index = count + 1, table.getn(strips) do strips[index]:Hide() end
end

-- One place at a time, some milliseconds each. True once it has built one.
local function Build()
  for _, list in ipairs(SHAPED) do
    for _, pin in ipairs(list) do
      if pin.id and pin.tint and not records[pin.id] then
        records[pin.id] = Records(pin.shape)
        return true
      end
    end
  end
  return false
end

-- The strips are placed again only when the places, the size of the map or the
-- part on screen change.
local function Shapes(left, top, right, bottom)
  if Build() then stale = true end
  if not stale and laid[1] == left and laid[2] == top and laid[3] == right and laid[4] == bottom then return end
  stale = false
  laid[1], laid[2], laid[3], laid[4] = left, top, right, bottom
  Lay(left, top, right, bottom)
end

-- Core gives no stock with Warfront: it shows its own places.
local function PlaceSites(map)
  stale = true
  local count = 0
  local core = map and UH.Core()
  if core then
    for id, site in pairs(core.Sites) do
      local level, _, resource
      if core.MapKey(site.map) == map then level, _, resource = core.SiteStock(id) end
      if level then
        count = count + 1
        local pin = SitePin(count)
        pin.id, pin.name, pin.resource, pin.mine = id, site.name, resource, site.type == "GOLD_MINE"
        pin.shape, pin.tint = site, GREY
        pin.x, pin.y = Middle(site.outline)
        pin.zoom, pin.text, pin.ironText = nil, nil, nil
        Skin.Apply(pin.icon, Window.Kit.ICONS[KINDS[site.type]])
        Paint(pin.bar, resource)
        if not pin.mine then pin.ironBar:Hide() end
      end
    end
  end
  for index = count + 1, table.getn(sites) do
    sites[index].id = nil
    sites[index]:Hide()
  end
end

local function DrawSites(left, top, right, bottom, zoom)
  local core = UH.Core()
  for _, pin in ipairs(sites) do
    local level, stock
    if pin.id and core then level, stock = core.SiteStock(pin.id) end
    if level and pin.x >= left and pin.x <= right and pin.y >= top and pin.y <= bottom then
      pin:Show()   -- before it is placed, as in DrawPins
      if pin.zoom ~= zoom then
        local scale = Shrink(zoom)
        pin.zoom = zoom
        pin:SetScale(scale)
        pin:ClearAllPoints()
        pin:SetPoint("CENTER", holder, "TOPLEFT", pin.x * width / scale, -pin.y * height / scale)
      end
      local text = level .. "/" .. stock
      if pin.text ~= text then
        pin.text = text
        pin.label:SetText(text)
      end
      Set(pin.bar, pin.label, UNDER, level, stock, 1)
      if pin.mine then
        local iron, full = UH.Iron.Left(pin.id)
        if iron then
          pin.ironText = iron .. "/" .. full
          Set(pin.ironBar, pin.label, IRON_UNDER, iron, full, 1)
        end
      end
    else
      pin:Hide()
    end
  end
end

-- The potentials of the zone of this map when it has an open settlement, or nil.
local function Potentials(map)
  local core, lived = UH.Core(), false
  if not map or not core then return nil end
  for _, town in pairs(UH.World.settlements) do lived = lived or core.MapKey(town.map) == map end
  for _, zone in pairs(lived and UH.World.zones or {}) do
    if core.MapKey(zone.map) == map then return zone end
  end
end

-- How far the corner of the potentials is from the one of the map, always inside it.
local function Spot(x, y)
  if type(x) ~= "number" or type(y) ~= "number" then x, y = NATURE_EDGE, NATURE_EDGE end
  return math.max(0, math.min(x, width - NATURE_WIDTH)), math.max(0, math.min(y, height - NATURE_HEIGHT))
end

local function Cursor()
  local x, y = GetCursorPosition()
  local scale = nature:GetEffectiveScale()
  if not x or not y or not scale or scale <= 0 then return nil end
  return x / scale, y / scale
end

-- The mouse holds a handle with no picture, which the client moves alone: a frame put
-- somewhere else while the client moves it loses the mouse and its release. The place
-- comes from the way of the cursor, as the edges of a scaled frame cannot be trusted.
local function BuildHandle()
  local handle = CreateFrame("Button", nil, nature)
  handle:SetFrameLevel(nature:GetFrameLevel() + 1)
  handle:SetAllPoints(nature)
  handle:RegisterForDrag("LeftButton")
  local function Stop()
    local drag = nature.drag
    if not drag then return end
    nature.drag = nil
    handle:StopMovingOrSizing()
    nature.loose = true -- it goes back on the potentials once they are on screen
    nature.x, nature.y = drag.x, drag.y
    if nature.owner then nature.owner.potential = { x = drag.x, y = drag.y } end
  end
  handle:SetScript("OnDragStart", function()
    Stop()
    local cursorX, cursorY = Cursor()
    if not cursorX then return end
    local x, y = Spot(nature.x, nature.y)
    nature.drag = { cursorX = cursorX, cursorY = cursorY, fromX = x, fromY = y, x = x, y = y }
    handle:ClearAllPoints()
    handle:SetWidth(NATURE_WIDTH)
    handle:SetHeight(NATURE_HEIGHT)
    handle:SetPoint("BOTTOMRIGHT", holder, "TOPLEFT", nature.atX, nature.atY)
    handle:SetMovable(true)
    -- A first start and stop give it a fresh anchor on this client.
    handle:StartMoving()
    handle:StopMovingOrSizing()
    handle:StartMoving()
  end)
  -- Any of them can be missed.
  handle:SetScript("OnDragStop", Stop)
  handle:SetScript("OnMouseUp", Stop)
  handle:SetScript("OnHide", Stop)
  nature.handle = handle
end

local function BuildNature()
  nature = CreateFrame("Button", nil, holder)
  nature:SetWidth(NATURE_WIDTH)
  nature:SetHeight(NATURE_HEIGHT)
  nature:SetFrameLevel(holder:GetFrameLevel() + 5) -- above the icons of the map
  nature:EnableMouse(false)
  nature.back = Skin.Box(nature, "Panel", Skin.PANEL, "BORDER")
  for _, piece in ipairs(nature.back) do piece:SetVertexColor(1, 1, 1, NATURE_ALPHA) end
  local Text, small = Window.Kit.Text, "GameFontHighlightSmall"
  Text(nature, 0, -6, NATURE_WIDTH, "CENTER", Window.Kit.HEADING, small):SetText(L("ZONE"))
  nature.shares = {}
  for index, resource in ipairs(NATURE) do
    local x = 12 + (index - 1) * 55
    Skin.Icon(nature, resource, x, -21, 22)
    nature.shares[resource] = Text(nature, x + 23, -24, 32, "LEFT", nil, small)
  end
  -- A moving finger is not told to a frame: on a phone it stays in its corner.
  if not UH.Core().Mobile() then BuildHandle() end
end

-- The save is known late.
local function OwnNature()
  if not nature or nature.owner then return end
  nature.owner = UH.Character()
  local saved = nature.owner and nature.owner.potential
  if type(saved) ~= "table" or nature.x then return end
  nature.x, nature.y, nature.zoom = saved.x, saved.y, nil
end

local function PlaceNature(map)
  local zone = Potentials(map)
  if not zone then
    if nature then nature:Hide() end
    return
  end
  if not nature then BuildNature() end
  for _, resource in ipairs(NATURE) do
    nature.shares[resource]:SetText(string.format(L("PERCENT"), zone[resource]))
  end
  nature.zoom = nil
  nature:Show()
end

-- They keep their size and their place on screen while the map is zoomed and moved.
local function DrawNature(_, _, right, bottom, zoom)
  local drag = nature.drag
  if drag then
    local cursorX, cursorY = Cursor()
    if cursorX then
      drag.x, drag.y = Spot(drag.fromX - cursorX + drag.cursorX, drag.fromY + cursorY - drag.cursorY)
    end
  elseif nature.loose then
    nature.loose = nil
    nature.handle:ClearAllPoints()
    nature.handle:SetAllPoints(nature)
  end
  local x, y = Spot(drag and drag.x or nature.x, drag and drag.y or nature.y)
  local atX, atY = right * width * zoom - x, y - bottom * height * zoom
  if nature.zoom == zoom and nature.atX == atX and nature.atY == atY then return end
  if nature.zoom ~= zoom then nature:SetScale(1 / zoom) end
  nature.zoom, nature.atX, nature.atY = zoom, atX, atY
  nature:ClearAllPoints()
  nature:SetPoint("BOTTOMRIGHT", holder, "TOPLEFT", atX, atY)
end

-- The map on screen: a zone, a continent by its number or 0 for the world. In an
-- instance the map of the world is where unrealMap draws the one of the dungeon.
local function View(map)
  if map or GetCurrentMapZone() ~= 0 then return map end
  local continent = GetCurrentMapContinent()
  if UH.Continents[continent] or continent == 0 and not IsInInstance() then return continent end
end

-- A point in yards on the map of the world, 0 to 1. The client does not say which of the
-- two axes it wants first: the right order draws the north above the south on both
-- continents, and Kalimdor on the left (seen in game with UnrealQuest, 2026-12-07).
local swapped
local function OnWorld(continent, west, north)
  if type(GetWorldLocMapPosition) ~= "function" then return nil end
  local function ask(which, x, y, turned)
    if turned then x, y = y, x end
    local ok, u, v = pcall(GetWorldLocMapPosition, which == 1 and 1 or 0, y, x)
    if ok and type(u) == "number" and type(v) == "number" and u > 0 and u < 1 and v > 0 and v < 1 then return u, v end
  end
  local function upright(top, low, turned)
    local one, two = UH.Maps[top], UH.Maps[low]
    local x, y = UH.Market.Yards(one, 50, 50)
    local u, v = ask(one[1], x, y, turned)
    x, y = UH.Market.Yards(two, 50, 50)
    local lowU, lowV = ask(two[1], x, y, turned)
    return u and lowU and lowV - v > math.abs(lowU - u) and u or nil
  end
  if swapped == nil then
    for _, turned in ipairs({ false, true }) do
      local kalimdor, kingdoms = upright("Teldrassil", "Tanaris", turned), upright("Tirisfal", "Stranglethorn", turned)
      if swapped == nil and kalimdor and kingdoms and kalimdor < kingdoms then swapped = turned end
    end
    if swapped == nil then return nil end
  end
  return ask(continent, west, north, swapped)
end

-- A point of a zone, in percent, on the map on screen, 0 to 1; nil when it is not on it.
local function Project(view, zone, x, y)
  if type(view) == "string" then
    if UH.Core().MapKey(zone) == view then return x / 100, y / 100 end
    return nil
  end
  local map = UH.Maps[zone]
  if not map then return nil end
  local west, north = UH.Market.Yards(map, x, y)
  if view == 0 then return OnWorld(map[1], west, north) end
  local ground = UH.Continents[view]
  if map[1] ~= view then return nil end
  return (ground[2] - west) / ground[4], (ground[3] - north) / ground[5]
end

local function TellRoute(mark)
  local mission, tooltip = UH.Deals.Mission(), Tooltip()
  if not mission then return end
  local minutes = math.max(0, math.ceil((mission.deadline - UH.Network.Now()) / 60))
  tooltip:SetOwner(mark, "ANCHOR_RIGHT")
  tooltip:SetText(L("TRANSPORT"), 1, 0.82, 0)
  tooltip:AddLine(string.format(L(mark.load and "LOAD_AT" or "TO_PLACE"), mark.load or Window.Kit.Destination(mission.to)), 1, 1, 1)
  tooltip:AddLine(Skin.TextIcon(mission.resource) .. " " .. Window.Kit.Whole(mission.units) .. " - "
    .. string.format(L("MINUTES"), minutes), 1, 1, 1)
  tooltip:Show()
  mark.open = true
end

local function Mark(index)
  local mark = marks[index]
  if mark then return mark end
  mark = CreateFrame("Button", nil, holder)
  mark:SetWidth(CART)
  mark:SetHeight(CART)
  mark:SetFrameLevel(holder:GetFrameLevel() + 4) -- above the places, under the potentials
  mark.cart = mark:CreateTexture(nil, "ARTWORK")
  mark.cart:SetAllPoints(mark)
  Skin.Apply(mark.cart, "Transport")
  mark.arrow = mark:CreateTexture(nil, "OVERLAY")
  mark.arrow:SetWidth(ARROW)
  mark.arrow:SetHeight(ARROW)
  Pointer(mark, TellRoute)
  marks[index] = mark
  return mark
end

-- load: the name of a place to load at, nil where to deliver.
local function SetMark(index, load, x, y)
  local mark = Mark(index)
  local corner = load and "TOPRIGHT" or "BOTTOMRIGHT"
  mark.load, mark.x, mark.y, mark.zoom = load, x, y, nil
  Skin.Apply(mark.arrow, load and "TrendUp" or "TrendDown")
  mark.arrow:ClearAllPoints()
  mark.arrow:SetPoint(corner, mark, corner, OVER, load and OVER or -OVER)
end

-- Any place of the kind in the zone will do: the map of the zone shows them all, the
-- others only the nearest to the end, or they would hide each other. Once loaded, only
-- where to deliver is left. The first mark is always the end, shown or not.
local function PlaceRoute(map)
  local core, mission = UH.Core(), UH.Deals.Mission()
  local view = core and mission and View(map) or nil
  local loaded = mission and mission.loaded
  if view == route.view and mission == route.mission and loaded == route.loaded and width == route.width
    and height == route.height then return end
  route.view, route.mission, route.loaded, route.width, route.height = view, mission, loaded, width, height
  for _, mark in ipairs(marks) do
    if mark.open then Hide(mark) end
    mark.x = nil
    mark:Hide()
  end
  if not view then return end
  local town = UH.World.settlements[(UH.Trade.Where(mission.to))]
  local x, y = Project(view, town.map, town.x, town.y)
  if x then
    SetMark(1, nil, x, y)
  else
    Mark(1)
    -- The client may not answer for the world yet: asked again.
    if view == 0 then route.view = nil end
  end
  if loaded then return end
  local zone, kind = core.MapKey(UH.World.zones[mission.place].map), UH.Trade.SOURCE[mission.resource]
  local endWest, endNorth = UH.Market.Yards(UH.Maps[town.map], town.x, town.y)
  local count, nearest, best = 1, nil, nil
  for _, site in pairs(core.Sites) do
    if KINDS[site.type] == kind and core.MapKey(site.map) == zone then
      local siteX, siteY = Middle(site.outline)
      local left, top = Project(view, site.map, siteX * 100, siteY * 100)
      local west, north = UH.Market.Yards(UH.Maps[site.map], siteX * 100, siteY * 100)
      local far = (west - endWest) ^ 2 + (north - endNorth) ^ 2
      if left and type(view) == "string" then
        count = count + 1
        SetMark(count, site.name, left, top)
      elseif left and (not best or far < best) then
        nearest, best = { site.name, left, top }, far
      end
    end
  end
  if nearest then SetMark(2, nearest[1], nearest[2], nearest[3]) end
end

local function DrawRoute(left, top, right, bottom, zoom)
  local goal = marks[1]
  for index, mark in ipairs(marks) do
    if mark.x and mark.x >= left and mark.x <= right and mark.y >= top and mark.y <= bottom then
      mark:Show()   -- before it is placed, as in DrawPins
      if mark.zoom ~= zoom then
        local scale, aside = Shrink(zoom), 0
        -- Too close to the end, as on the map of the world: beside it, on its own side.
        if index > 1 and goal.x then
          local wide, dx = (CART + OVER) * scale, (mark.x - goal.x) * width
          if math.abs(dx) < wide and math.abs(mark.y - goal.y) * height < wide then
            aside = (dx > 0 and wide or -wide) - dx
          end
        end
        mark.zoom = zoom
        mark:SetScale(scale)
        mark:ClearAllPoints()
        mark:SetPoint("CENTER", holder, "TOPLEFT", (mark.x * width + aside) / scale,
          -mark.y * height / scale + (type(route.view) == "string" and LIFT or 0))
      end
    else
      mark:Hide()
    end
  end
end

local function Update()
  local canvas = holder:GetParent()
  local map = Shown()
  local wide, high = canvas:GetWidth(), canvas:GetHeight()
  local warfront = Places()
  -- Warfront counts the changes of its places: a new campaign may take some out.
  local count = warfront and warfront.revision
  if map ~= shownMap or wide ~= width or high ~= height or warfront ~= places or count ~= revision then
    shownMap, width, height, places, revision = map, wide, high, warfront, count
    for _, pin in ipairs(pins) do if pin.open then Hide(pin) end end
    for _, pin in ipairs(sites) do if pin.open then Hide(pin) end end
    Place(map)
    PlaceSites(map)
    PlaceNature(map)
  end
  PlaceRoute(map)
  local left, top, right, bottom, zoom = Visible()
  DrawPins(left, top, right, bottom, zoom)
  DrawSites(left, top, right, bottom, zoom)
  DrawRoute(left, top, right, bottom, zoom)
  Shapes(left, top, right, bottom)
  Mines(places)
  OwnNature()
end

-- Warfront may load after this addon.
local registered = false
local function Register()
  local map = type(Warfront) == "table" and Warfront.Map
  if registered or not map or not map.AddTooltipSection then return end
  registered = true
  map:AddTooltipSection("UnrealHomefront", Section)
end

-- A child of the map runs only while the map is on screen.
UH.EverySecond(function()
  Register()
  if holder or not WorldMapButton then return end
  ground = CreateFrame("Frame", nil, WorldMapButton)
  ground:SetAllPoints(WorldMapButton)
  ground:SetFrameLevel((WorldMapButton:GetFrameLevel() or 0) + 1)
  holder = CreateFrame("Frame", nil, WorldMapButton)
  holder:SetAllPoints(WorldMapButton)
  -- Above the icons other addons put on the map.
  holder:SetFrameLevel((WorldMapButton:GetFrameLevel() or 0) + 130)
  local failed = false
  local function Work()
    local now = GetTime()
    if not last or now - last >= 0.2 or now < last then
      last = now
      Update()
    end
    -- At every frame, or it would shake while the map moves.
    if nature and nature:IsVisible() then DrawNature(Visible()) end
  end
  holder:SetScript("OnUpdate", function()
    if failed then return end
    local ok, err = pcall(Work)
    -- Said once, not at every frame.
    if not ok then
      failed = true
      UH.errors[#UH.errors + 1] = "map: " .. tostring(err)
    end
  end)
end)
