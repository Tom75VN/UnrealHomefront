local UH = UnrealHomefront
local L, Skin, Window = UH.L, UH.Skin, UH.Window

-- A visible Warfront Stronghold carries the settlement's tooltip lines instead of
-- a second marker. Any other settlement has its marker and its area at its own
-- place: a Warfront Outpost of the same name may stand well away from it.
-- Without Warfront, the markers are on the continents and on the world too.
-- The mines, farms and forests show what is left, with or without Warfront.
-- The transport under way shows where to load and where to deliver, on every map.
-- A small stall marks the places where the character owns a business.
local Map = {}
UH.Map = Map

local SETTLEMENT_ATLAS = "Interface\\AddOns\\unrealHomefront\\media\\Textures\\UHSettlementHamlet"
local COLORS = { A = { 0.35, 0.6, 1 }, H = { 1, 0.3, 0.25 } }
local FACTIONS = { A = "ALLIANCE", H = "HORDE" }

-- The gauges of the places: those of the window, in small.
local BAR_WIDTH, BAR_HEIGHT = 30, 5  -- of Warfront's bar, before its zoom
local UNDER, IRON_UNDER = 2, 8       -- below the number: its bar, then the Iron one
local KINDS = { GOLD_MINE = "mine", FARM = "farm", FOREST = "forest" }
local ICON = 21                      -- the size of Warfront's place pictures
local GROWTH = { power = 0.3, max = 1.8 } -- of the icons on a zoomed map, as Warfront's
local IRON = "Iron"                  -- a resource name: English has no text for it

-- What unrealMap's seamless map leaves of an icon's size when it shows a lot of ground, 1
-- otherwise, and the zoom it is for: what is drawn at another one shrinks with the map.
local share = { size = 1 }

local holder, shownMap, width, height, places, revision, spread
-- unrealMap's marker layer, or nil: hidden while the map is moved or zoomed, then
-- prepared off the screen before it comes back (Prepare). waiting: until then.
local layer, waiting
local desk                           -- the frame of the potentials, which stay on screen
local pins = {}
local sites = {}                     -- the pictures of the places, without Warfront
local bars = {}                      -- [Warfront's entry] = our Iron bar
local last

-- The shape of each settlement and, without Warfront, of each place, as Warfront
-- draws them and in its colours (ui/contours.lua).
local PROFILE = "Interface\\AddOns\\unrealHomefront\\media\\contour"
local GREY = { 0.72, 0.72, 0.72 }    -- a place nobody owns, or both factions share
local TINTS = { A = { 0.1, 0.42, 1 }, H = { 0.9, 0.12, 0.08 } }
local LATER = 0.35                   -- the opacity of a settlement not open yet
local FADED = {}                     -- [tint] = the same, that faint
for _, tint in ipairs({ GREY, TINTS.A, TINTS.H }) do FADED[tint] = { tint[1], tint[2], tint[3], LATER } end
local SHAPED = { sites, pins }       -- a pin with an id and a tint has a shape
local records = {}                   -- [place, or place/grid] = its strips, built once a session
local strips = {}                    -- the textures, used again for any place
local SHARE = 150                    -- of them placed in one frame while the map waits for them
local ground                         -- under the icons of the map
local stale, laid = true, {}         -- laid: the part of the map they were placed for
local part = { 0, 0, 1, 1 }          -- the part of it on screen, for them
-- On the seamless map, a zone drawn smaller than this (1: as on its own map) shows its
-- icons without their shapes: every strip on screen costs frame time. A zone narrower than
-- AREA_WIDTH yards (Westfall) counts as that wide, or Duskwood would stay bare between
-- Elwynn and Westfall. The same numbers as in modules/map.lua of Warfront.
Map.AREA_SIZE, Map.AREA_WIDTH = 0.9, 3500

-- The potentials of the zone, in the bottom right corner of the map until the mouse
-- moves them. Their place is counted from that corner, in units of the whole map.
local NATURE = { "Wood", "Food", "Iron", "Gold" } -- as in the window of a settlement
local NATURE_WIDTH, NATURE_HEIGHT, NATURE_EDGE, NATURE_ALPHA = 240, 48, 8, 0.55
local nature
local pointed = {}                   -- the zone under the cursor: its map, its name, when it was asked
local told                           -- the map they were written for

-- The transport under way: a cart with a green arrow up where to load, a red one down
-- where to deliver.
local CART, ARROW, OVER = 28, 18, 9  -- OVER: how far the arrow stands out of the cart
local LIFT = (ICON + CART) / 2       -- on the map of a zone, above the picture of the place
local marks, route = {}, {}          -- route: what the marks were placed for

-- The sign of an own business: on the left of the icon of its place, where neither the
-- cart nor its arrow go. The second icon of a place of both factions has it on its right.
local BADGE, ASIDE, RAISED = 14, 10, 4
local badges, held = {}, { key = "", places = {} } -- places: ["EF:mine"] = true
local AGAIN, FORGET = 0.5, 10        -- seconds between the two touches that open a page, on a phone
local touched                        -- the sign touched once: { badge, at }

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

local function Opacity(id)
  return UH.World.later[id] and LATER or 1
end

-- The colour of its area. other: the settlement it shares one grey area with, or nil.
local function Tint(id, other)
  local tint, later = other and GREY or TINTS[Town(id).faction], UH.World.later
  return later[id] and (not other or later[other]) and FADED[tint] or tint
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
    local party = Window.Kit.Party(settlement)
    if party then tooltip:AddLine(party, 1, 0.82, 0) end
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

-- The zone of a map (data/world.lua), or nil.
local function Zone(map)
  local core = UH.Core()
  for id, zone in pairs(core and UH.World.zones or {}) do
    if core.MapKey(zone.map) == map then return id end
  end
end

-- What a click does there (Click, below).
local function Hint(tooltip)
  local core = UH.Core()
  tooltip:AddLine(core and core.Mobile() and L("OPEN_TOUCH") or L("OPEN_CLICK"), 0.8, 0.8, 0.8)
end

-- The own licence of this kind of place in the zone of a map: any place of the kind serves it.
local function TellLicence(tooltip, type, map)
  local zone = Zone(map)
  if zone and UH.MapStock.Tell(tooltip, zone, KINDS[type]) then Hint(tooltip) end
end

local function TellWorks(tooltip, id)
  if not UH.World.settlements[id] then return end
  local workshop, forge = UH.MapStock.Tell(tooltip, id, "workshop"), UH.MapStock.Tell(tooltip, id, "forge")
  if workshop or forge then Hint(tooltip) end
end

-- Warfront's tooltip tells the Gold of a mine only.
local function TellIron(tooltip, id)
  local level, stock = UH.Iron.Left(id)
  if not level then return end
  tooltip:AddGap(5)
  tooltip:AddDoubleLine(L("IRON_STOCK"), level .. " / " .. stock, 0.8, 0.8, 0.8, 1, 1, 1)
end

-- "SETTLEMENT" is Warfront's own word for a Stronghold.
local function Section(tooltip, area)
  UH.MapStock.Begin(tooltip)
  local core = UH.Core()
  if core and area.type == "GOLD_MINE" then TellIron(tooltip, area.id) end
  if core and KINDS[area.type] then TellLicence(tooltip, area.type, core.MapKey(area.map)) end
  if area.type ~= "SETTLEMENT" then return end
  for _, id in ipairs(Sorted()) do
    if Same(Town(id), area) then
      tooltip:AddGap(6)
      Part(tooltip, id)
      TellWorks(tooltip, id)
    end
  end
end

-- Its place in Warfront, or false: it draws nothing for a Stronghold its campaign leaves
-- out (not enabled).
local function OnStronghold(town, warfront)
  for _, area in pairs(warfront and warfront.areas or {}) do
    if area.type == "SETTLEMENT" and area.enabled and Same(town, area) then return area end
  end
  return false
end

-- For the minimap (ui/minimap_areas.lua): whether Warfront draws the Stronghold of a
-- settlement there, read now.
function Map.OnWarfront(id)
  return OnStronghold(Town(id), Places()) ~= false
end

local function Describe(pin)
  local tooltip = Tooltip()
  tooltip:SetOwner(pin, "ANCHOR_RIGHT")
  UH.MapStock.Begin(tooltip)
  tooltip:SetText(Window.Kit.Town(Town(pin.id)), 1, 0.82, 0)
  Part(tooltip, pin.id)
  TellWorks(tooltip, pin.id)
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

-- The frame the map is seen through, which neither the zoom nor a drag moves, and the
-- zoom, or nil without it. On the seamless map of unrealMap the view leaves the zone and
-- the zoom goes below 1: Visible() stops at the edges of the zone.
local function Glass()
  local ui, addon = UnrealUI, unrealMap
  local window = type(addon) == "table" and addon.MapWindow
  local state, view
  if type(ui) == "table" and ui.WorldMapZoomState and ui.WorldMapZoomView then
    state, view = ui.WorldMapZoomState, ui.WorldMapZoomView
  elseif type(window) == "table" and window.ZoomState and window.ZoomView then
    state, view = window.ZoomState, window.ZoomView
  end
  if not state then return nil end
  -- ZoomState never goes below 1, so that every addon keeps its icons inside the view.
  if type(window) == "table" and window.ZoomScale then state = window.ZoomScale end
  local ok, zoom = pcall(state)
  if not ok or type(zoom) ~= "number" or zoom <= 0 then return nil end
  local found, frame = pcall(view)
  if not found or type(frame) ~= "table" or not frame.GetWidth then return nil end
  return frame, zoom
end

-- The seamless map of unrealMap stays on one zone but draws the others around it, up to the
-- whole world. map: as Shown gives it. What is on screen in shares of that zone, so past 0
-- and 1, how large the map is drawn, below 1 too, and its other continent or not (both).
-- nil on any other map.
-- all: the zones on screen, whose places show at any zoom, nil when unrealMap keeps to one
-- zone;
-- [map] = { left, top, width, height, how many times coarser its shapes are, its width in
-- yards }; key: which.
local Around
local reach = {}                     -- the last answer of Reach, and what for
local NONE = {}
local function Reach(seen)
  local window = unrealMap.MapWindow
  if not window.SeamlessMarkers then return end
  local yards = select(7, window.SeamlessMarkers())
  if not yards then return end
  if reach.zone ~= seen.zone or reach.scale ~= seen.scale or reach.left ~= seen.left or reach.top ~= seen.top
    or reach.right ~= seen.right or reach.bottom ~= seen.bottom or reach.both ~= seen.both then
    reach.zone, reach.scale, reach.both = seen.zone, seen.scale, seen.both
    reach.left, reach.top, reach.right, reach.bottom = seen.left, seen.top, seen.right, seen.bottom
    local all, keys = {}, {}
    for zone, map in pairs(UH.Maps) do
      local left, top = Around(seen, zone, 0, 0)
      local right, bottom = Around(seen, zone, 100, 100)
      if left and right and left < seen.right and right > seen.left and top < seen.bottom and bottom > seen.top then
        local size = map[5] / yards
        local coarse = size <= 0.25 and 8 or size <= 0.5 and 4 or size <= 0.75 and 2 or 1
        all[UH.Core().MapKey(zone)] = { left, top, right - left, bottom - top, coarse, map[4] }
        keys[#keys + 1] = zone .. coarse
      end
    end
    table.sort(keys)
    reach.all, reach.key = all, table.concat(keys, " ")
  end
  seen.all, seen.key = reach.all, reach.key
end

local function Seamless(map)
  local addon = unrealMap
  local window = type(addon) == "table" and addon.MapWindow
  if not map or type(window) ~= "table" or not addon.GetSeamlessEnabled or not addon.GetActiveMap
    or not window.AtlasFrame or not window.SeamlessWorld or not window.ZoomToCanvas or not window.ZoomScale then return nil end
  local ok, seen = pcall(function()
    local zone, scale = addon.GetActiveMap(), window.ZoomScale()
    -- At exactly 1 unrealMap shows the zone alone, or with what its map has of the others.
    if not zone or scale == 1 and not (window.SeamlessMarkers and window.SeamlessMarkers()) or not addon.GetSeamlessEnabled() or UH.Core().MapKey(zone) ~= map then return nil end
    local seen = { zone = zone, scale = scale, both = window.SeamlessWorld() and true or false }
    seen.left, seen.top = window.ZoomToCanvas(0, 0)
    seen.right, seen.bottom = window.ZoomToCanvas(1, 1)
    seen.share = window.SeamlessIconScale and window.SeamlessIconScale() or 1
    Reach(seen)
    return seen
  end)
  return ok and seen or nil
end

-- A point of any zone, in percent, in shares of the zone the seamless map stays on.
function Around(seen, zone, x, y)
  local map, host = UH.Maps[zone], UH.Maps[seen.zone]
  if not map or not host or not seen.both and map[1] ~= host[1] then return nil end
  local frame, size = unrealMap.MapWindow.AtlasFrame, unrealMap.MapWindow.zoomState
  -- Of each zone: its corner on the map of the world, then its own units for one of it.
  local ok, left, top, unitX, unitY = pcall(frame, seen.zone)
  local found, west, north, ownX, ownY = pcall(frame, zone)
  if not ok or not found then return nil end
  return (west - left) * unitX / size.width + x / 100 * unitX / ownX,
    (north - top) * unitY / size.height + y / 100 * unitY / ownY
end

-- The size of an icon on the canvas. On screen it grows with the zoom, but less
-- than the map; on a seamless map smaller than its zone, it keeps its size, then gets
-- smaller the more ground that map shows (share).
local function Shrink(zoom)
  local size = zoom == share.zoom and share.size or 1
  if zoom < 1 then return size / zoom end
  return zoom > 1 and size * math.min(GROWTH.max, zoom ^ GROWTH.power) / zoom or 1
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

-- On ARTWORK and OVERLAY, since this client may not draw a BACKGROUND in a child frame.
local function Gauge(parent)
  local bar = CreateFrame("Frame", nil, parent)
  bar:EnableMouse(false)
  bar.track = Skin.Strip(bar, "MapTrack", BAR_HEIGHT, "ARTWORK")
  bar.fill = Skin.Fill(bar, "MapGold", "OVERLAY")
  return bar
end

local function Paint(bar, resource)
  Skin.Face(bar.fill.face, "Map" .. resource)
end

-- under: how far below the number, before the scale. id: the place; another one is shown at once.
local function Set(bar, label, under, id, level, stock, scale)
  bar:Show()   -- before it is placed, as a pin
  if bar.scale ~= scale then
    local width, height = BAR_WIDTH * scale, BAR_HEIGHT * scale
    bar.scale = scale
    bar:SetWidth(width)
    bar:SetHeight(height)
    bar:ClearAllPoints()
    bar:SetPoint("TOP", label, "BOTTOM", 0, -under * scale)
    Skin.Ends(bar.track, height)
    bar.fill.Size(width, height)
  end
  bar.fill.Set(level > 0 and math.max(level / stock, 1 / BAR_WIDTH) or 0, id)   -- a little is seen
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
        Set(bar, entry.stockLabel, IRON_UNDER, id, level, stock, entry.stockBarScale or 1)
      end
    end
  end
end

-- Without Warfront, its mines, farms and forests are drawn here much as it draws
-- them: its shape, a picture, what is left, and a bar in the colour of the resource.
local function Tell(pin)
  local tooltip = Tooltip()
  tooltip:SetOwner(pin, "ANCHOR_RIGHT")
  UH.MapStock.Begin(tooltip)
  tooltip:SetText(pin.name, 1, 0.82, 0)
  if pin.text then tooltip:AddLine(L(pin.resource) .. ": " .. pin.text, 1, 1, 1) end
  if pin.mine and pin.ironText then tooltip:AddLine(L(IRON) .. ": " .. pin.ironText, 1, 1, 1) end
  TellLicence(tooltip, pin.shape.type, UH.Core().MapKey(pin.shape.map))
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
-- coarse: how many times coarser than usual, for a zone drawn small.
local function Records(shape, coarse)
  local vertices, outline = {}, shape.outline or {}
  local circle = shape.radius and { type = "circle", x = shape.x, y = shape.y, radius = shape.radius } or nil
  for index = 1, table.getn(outline) - 1, 2 do
    vertices[#vertices + 1] = { outline[index], outline[index + 1] }
  end
  local Contours, patches, done = UH.Contours, nil, false
  local grid, list = Contours.GRID / (coarse or 1), {}
  local build = Contours.BeginBuild(nil, vertices, circle, nil, grid)
  while not done do done, patches = Contours.StepBuild(build, 1000) end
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

-- Built once a session, for the map and for the minimap (ui/minimap_areas.lua).
function Map.Records(id, shape)
  records[id] = records[id] or Records(shape)
  return records[id]
end

-- box: the zone on the map shown, as in seen.all, or nil for the zone of the map alone.
local function Lie(pin, box)
  pin.box = box
  pin.shaped = box and box[5] > 1 and pin.id .. "/" .. box[5] or pin.id
end

-- The places of a zone without Warfront, in the colours of the map. x, y: of the icon,
-- 0 to 1; beside: how many icons stand before it there; no tint: no shape of its own.
function Map.Areas(map)
  local core, list = UH.Core(), {}
  for _, id in ipairs(Sorted()) do
    local town = Town(id)
    if core.MapKey(town.map) == map then
      local tint, beside = Tint(id), 0
      -- One grey area for a place of both factions, as in Place.
      for _, other in ipairs(list) do
        if math.abs(other.shape.x - town.x) < 1 and math.abs(other.shape.y - town.y) < 1 then
          other.tint, tint, beside = Tint(id, other.id), nil, beside + 1
        end
      end
      list[#list + 1] = { id = id, shape = town, tint = tint, town = true, beside = beside, x = town.x / 100, y = town.y / 100 }
    end
  end
  for id, site in pairs(core.Sites) do
    if core.MapKey(site.map) == map then
      local x, y = Middle(site.outline)
      list[#list + 1] = { id = id, shape = site, tint = GREY, beside = 0, x = x, y = y }
    end
  end
  return list
end

-- The picture of a place of Map.Areas. A texture keeps to settlements or to the others:
-- Skin.Apply remembers what it drew.
function Map.Picture(texture, area)
  if not area.town then return Skin.Apply(texture, Window.Kit.ICONS[KINDS[area.shape.type]]) end
  local left = area.shape.faction == "A" and 0 or 0.5
  texture:SetTexture(SETTLEMENT_ATLAS)
  texture:SetTexCoord(left, left + 0.5, 0, 0.5)
  texture:SetVertexColor(1, 1, 1, Opacity(area.id))
end

local function Strip(index)
  local strip = strips[index]
  if not strip then
    strip = ground:CreateTexture(nil, "ARTWORK")
    strip:SetTexture(PROFILE)
    strips[index] = strip
    strips.count = math.max(strips.count or 0, index) -- a record never on screen has none
  end
  return strip
end

-- Nothing clips a zoomed map: each strip is cut to the part on screen. Each record keeps
-- its texture, and only those cut otherwise than before are written. limit: how many at
-- most; false when some are left for the next call.
local function Lay(left, top, right, bottom, limit)
  local slot, written = 0, 0
  for _, list in ipairs(SHAPED) do
    for _, pin in ipairs(list) do
      local tint, box = pin.tint, pin.box
      for _, record in ipairs(pin.id and tint and not pin.bare and records[pin.shaped] or NONE) do
        slot = slot + 1
        local strip = strips[slot]
        local from, to, above, below = record[1], record[3], record[2], record[4]
        if box then
          from, to = box[1] + from * box[3], box[1] + to * box[3]
          above, below = box[2] + above * box[4], box[2] + below * box[4]
        end
        local x1, x2 = math.max(from, left), math.min(to, right)
        local y1, y2 = math.max(above, top), math.min(below, bottom)
        if x2 <= x1 or y2 <= y1 then
          if strip and strip.record then
            strip.record = nil
            strip:Hide()
          end
        elseif not strip or strip.record ~= record or strip.tint ~= tint or strip.x1 ~= x1 or strip.x2 ~= x2
            or strip.y1 ~= y1 or strip.y2 ~= y2 or strip.wide ~= width or strip.high ~= height then
          if limit and written >= limit then return false end
          written = written + 1
          strip = strip or Strip(slot)
          strip.record, strip.tint, strip.wide, strip.high = record, tint, width, height
          strip.x1, strip.x2, strip.y1, strip.y2 = x1, x2, y1, y2
          local slope = (record[6] - record[5]) / (to - from)
          strip:SetVertexColor(tint[1], tint[2], tint[3], tint[4] or 1)
          strip:SetTexCoord(record[5] + (x1 - from) * slope, record[6] - (to - x2) * slope, 0.25, 0.75)
          strip:ClearAllPoints()
          strip:SetPoint("TOPLEFT", ground, "TOPLEFT", x1 * width, -y1 * height)
          strip:SetWidth(math.max(0.1, (x2 - x1) * width))
          strip:SetHeight(math.max(0.1, (y2 - y1) * height))
          strip:Show()
        end
      end
    end
  end
  for index = slot + 1, strips.count or 0 do
    local strip = strips[index]
    if strip and strip.record then
      strip.record = nil
      strip:Hide()
    end
  end
  return true
end

-- One place at a time, some milliseconds each. True once it has built one.
local function Build()
  for _, list in ipairs(SHAPED) do
    for _, pin in ipairs(list) do
      if pin.id and pin.tint and not pin.bare and not records[pin.shaped] then
        records[pin.shaped] = Records(pin.shape, pin.box and pin.box[5])
        return true
      end
    end
  end
  return false
end

-- Which places show their icon alone (Map.AREA_SIZE). seen: as in Seamless, nil on any
-- other map, where every shape shows.
local function Bare(seen)
  local host = seen and UH.Maps[seen.zone]
  for _, list in ipairs(SHAPED) do
    for _, pin in ipairs(list) do
      local box, bare = pin.box, false
      if seen then
        local yards = box and box[6] or host and host[4] or Map.AREA_WIDTH
        bare = (box and box[3] or 1) * seen.scale * math.max(1, Map.AREA_WIDTH / yards) < Map.AREA_SIZE
      end
      if pin.bare ~= bare then pin.bare, stale = bare, true end
    end
  end
end

-- The strips are placed again only when the places, the size of the map or the
-- part on screen change.
local function Shapes(left, top, right, bottom)
  if Build() then stale = true end
  if not stale and laid[1] == left and laid[2] == top and laid[3] == right and laid[4] == bottom then return end
  stale = not Lay(left, top, right, bottom, waiting and SHARE or nil)
  laid[1], laid[2], laid[3], laid[4] = left, top, right, bottom
end

-- Core gives no stock with Warfront: it shows its own places. all: as in Seamless.
local function PlaceSites(map, all)
  stale = true
  local count = 0
  local core = map and UH.Core()
  if core then
    for id, site in pairs(core.Sites) do
      local level, _, resource
      local key = core.MapKey(site.map)
      local box = all and all[key]
      if box or not all and key == map then level, _, resource = core.SiteStock(id) end
      if level then
        count = count + 1
        local pin = SitePin(count)
        pin.id, pin.name, pin.resource, pin.mine = id, site.name, resource, site.type == "GOLD_MINE"
        pin.shape, pin.tint = site, GREY
        pin.x, pin.y = Middle(site.outline)
        Lie(pin, box)
        if box then pin.x, pin.y = box[1] + pin.x * box[3], box[2] + pin.y * box[4] end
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
      Set(pin.bar, pin.label, UNDER, pin.id, level, stock, 1)
      if pin.mine then
        local iron, full = UH.Iron.Left(pin.id)
        if iron then
          pin.ironText = iron .. "/" .. full
          Set(pin.ironBar, pin.label, IRON_UNDER, pin.id, iron, full, 1)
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
    handle:SetPoint("BOTTOMRIGHT", nature.on, nature.corner, nature.atX, nature.atY)
    handle:SetMovable(true)
    -- A first start and stop give it a fresh anchor on this client.
    handle:StartMoving()
    handle:StopMovingOrSizing()
    handle:StartMoving()
  end)
  -- Any of them can be missed.
  handle:SetScript("OnDragStop", Stop)
  handle:SetScript("OnMouseUp", Stop)
  handle:SetScript("OnHide", function()
    nature.over = nil
    Stop()
  end)
  -- GetMouseFocus cannot tell which frame it is on this client.
  handle:SetScript("OnEnter", function() nature.over = true end)
  handle:SetScript("OnLeave", function() nature.over = nil end)
  nature.handle = handle
end

local function BuildNature()
  nature = CreateFrame("Button", nil, desk)
  nature:SetWidth(NATURE_WIDTH)
  nature:SetHeight(NATURE_HEIGHT)
  nature:SetFrameLevel(desk:GetFrameLevel() + 5) -- above the icons of the map
  nature:EnableMouse(false)
  nature.back = Skin.Box(nature, "Panel", Skin.PANEL, "BORDER")
  for _, piece in ipairs(nature.back) do piece:SetVertexColor(1, 1, 1, NATURE_ALPHA) end
  local Text, small = Window.Hud.Text, "GameFontHighlightSmall"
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
  told = map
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

-- The seamless map of unrealMap names the zone under the cursor in the player's language,
-- with the names it keeps in its save. nil: a name it does not know.
local function Named(name)
  local core, saved = UH.Core(), type(unrealMapDB) == "table" and unrealMapDB.seamlessZones
  if not core or type(saved) ~= "table" or type(saved.names) ~= "table" then return nil end
  for zone, label in pairs(saved.names) do
    if label == name then return core.MapKey(zone) end
  end
end

-- At sea and beside the map the name is empty, and nil over an icon of the client or on
-- a phone: the last zone pointed at stays.
local function Point()
  local addon = unrealMap
  local window = type(addon) == "table" and addon.MapWindow
  local on, name
  if type(window) == "table" and window.SeamlessZoneName and addon.GetSeamlessEnabled then
    local ok, enabled = pcall(addon.GetSeamlessEnabled)
    on = ok and enabled
  end
  if not on then
    pointed.map = nil
    return
  end
  on, name = pcall(window.SeamlessZoneName)
  if not on or type(name) ~= "string" or name == "" then return end
  if name ~= pointed.name or not pointed.map then pointed.name, pointed.map = name, Named(name) end
end

-- The potentials follow the cursor from zone to zone, but not while it is on them: the
-- zone behind may have none, and they could not be dragged.
local function Follow(now)
  if type(shownMap) ~= "string" or nature and (nature.drag or nature.over) then return end
  if pointed.at and now >= pointed.at and now - pointed.at < 0.1 then return end
  pointed.at = now
  Point()
  local map = pointed.map or shownMap
  if map ~= told then PlaceNature(map) end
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
  local on, corner, atX, atY = desk, "TOPLEFT", nil, nil
  local glass, real = Glass()
  if glass then
    on, corner, zoom = glass, "BOTTOMRIGHT", real
    -- On a phone it is wider than the map, with buttons on the sides.
    atX, atY = -x - math.max(0, ((glass:GetWidth() or width) - width) / 2), y
  else
    atX, atY = right * width * zoom - x, y - bottom * height * zoom
  end
  if nature.zoom == zoom and nature.on == on and nature.atX == atX and nature.atY == atY then return end
  if nature.zoom ~= zoom then nature:SetScale(1 / zoom) end
  nature.zoom, nature.on, nature.corner, nature.atX, nature.atY = zoom, on, corner, atX, atY
  nature:ClearAllPoints()
  nature:SetPoint("BOTTOMRIGHT", on, corner, atX, atY)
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

-- view: as View gives it. A settlement is too small for its area on a continent and on
-- the world, where Warfront has marks of its own. seen: as Seamless gives it; wide: Warfront
-- draws that map as a continent, with a number of its campaign on a Stronghold.
local function Place(view, seen, wide)
  local core, count, zone = UH.Core(), 0, type(view) == "string"
  if core and view and (zone or type(Warfront) ~= "table") then
    for _, id in ipairs(Sorted()) do
      local town = Town(id)
      local x, y = Project(view, town.map, town.x, town.y)
      local here, stronghold = zone and x ~= nil, OnStronghold(town, places)
      if not x and seen then x, y = Around(seen, town.map, town.x, town.y) end
      local all = seen and seen.all
      local box = all and all[core.MapKey(town.map)]
      local shaped = box or not all and here
      -- Warfront shows a Stronghold on the map of its zone, or of every zone on screen;
      -- farther out too (far), but for those its campaign has a number on.
      local around = places and places.view
      local zones = around and (around.zones or around.far)
      local number = stronghold and wide and (not zones or not places.OnCampaign or places.OnCampaign(stronghold.id))
      local theirs = stronghold and (here or zones and zones.seen[stronghold.mapKey]) and not number
      if x and not theirs then
        count = count + 1
        local pin = Pin(count)
        pin.id, pin.shape, pin.tint = id, town, shaped and not stronghold and Tint(id) or nil
        Lie(pin, box)
        local left = town.faction == "A" and 0 or 0.5
        pin.icon:SetTexCoord(left, left + 0.5, 0, 0.5)
        pin.icon:SetVertexColor(1, 1, 1, Opacity(id))
        pin.x, pin.y = x, y
        -- Both factions may have one place of the same name: side by side, on one
        -- grey area.
        local beside = number and ICON or 0
        for other = 1, count - 1 do
          local near = Town(pins[other].id)
          if core.MapKey(near.map) == core.MapKey(town.map)
            and math.abs(near.x - town.x) < 1 and math.abs(near.y - town.y) < 1 then
            beside = beside + ICON
            if shaped then pins[other].tint, pin.tint = Tint(id, pins[other].id), nil end
          end
        end
        pin.beside, pin.zoom = beside, nil
      end
    end
    -- The client may not answer for the world yet: asked again.
    if view == 0 and count == 0 then shownMap = nil end
  end
  for index = count + 1, table.getn(pins) do
    pins[index].id = nil
    pins[index]:Hide()
  end
end

local function TellRoute(mark)
  local mission, tooltip = UH.Deals.Mission(), Tooltip()
  if not mission then return end
  local minutes = math.max(0, math.ceil((mission.deadline - UH.Network.Now()) / 60))
  tooltip:SetOwner(mark, "ANCHOR_RIGHT")
  UH.MapStock.Begin(tooltip)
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
-- seen: as Seamless gives it; its map shows them all until it is smaller than the zone.
local function PlaceRoute(view, seen)
  local core, mission = UH.Core(), UH.Deals.Mission()
  view = core and mission and view or nil
  local loaded = mission and mission.loaded
  local every = type(view) == "string" and not (seen and seen.scale < 1)
  if spread == route.spread and every == route.every and view == route.view and mission == route.mission and loaded == route.loaded and width == route.width
    and height == route.height then return end
  route.view, route.mission, route.loaded, route.width, route.height = view, mission, loaded, width, height
  route.spread, route.every = spread, every
  for _, mark in ipairs(marks) do
    if mark.open then Hide(mark) end
    mark.x = nil
    mark:Hide()
  end
  if not view then return end
  -- here: on the zone of the client itself.
  local function Locate(zone, x, y)
    local left, top = Project(view, zone, x, y)
    if left or not seen then return left, top, left ~= nil end
    left, top = Around(seen, zone, x, y)
    return left, top, false
  end
  local town = UH.World.settlements[(UH.Trade.Where(mission.to))]
  local x, y = Locate(town.map, town.x, town.y)
  if x then
    SetMark(1, nil, x, y)
  else
    Mark(1)
    -- The client may not answer for the world yet: asked again.
    if view == 0 then route.view = nil end
  end
  if loaded then return end
  -- Tools and Materials are loaded in the settlement of their workshop or forge.
  local source = UH.World.settlements[mission.place]
  if source then
    local left, top = Locate(source.map, source.x, source.y)
    if left then SetMark(2, source.name, left, top) end
    return
  end
  local zone, kind = core.MapKey(UH.World.zones[mission.place].map), UH.Trade.SOURCE[mission.resource]
  local endWest, endNorth = UH.Market.Yards(UH.Maps[town.map], town.x, town.y)
  local count, nearest, best = 1, nil, nil
  for _, site in pairs(core.Sites) do
    if KINDS[site.type] == kind and core.MapKey(site.map) == zone then
      local siteX, siteY = Middle(site.outline)
      local left, top, here = Locate(site.map, siteX * 100, siteY * 100)
      local west, north = UH.Market.Yards(UH.Maps[site.map], siteX * 100, siteY * 100)
      local far = (west - endWest) ^ 2 + (north - endNorth) ^ 2
      if here and every then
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

-- True when the character owns something new, or no more. Looked at once a second.
local function Owned()
  local now = GetTime()
  if held.at and now >= held.at and now - held.at < 1 then return false end
  held.at = now
  local keys = {}
  for index, own in ipairs(UH.Owner.List()) do keys[index] = own.place .. ":" .. own.kind end
  table.sort(keys)
  local key = table.concat(keys, " ")
  if key == held.key then return false end
  held.key, held.places = key, {}
  for _, one in ipairs(keys) do held.places[one] = true end
  return true
end

local function Works(id)
  return held.places[id .. ":workshop"] or held.places[id .. ":forge"]
end

-- The map covers the whole screen, or most of it: it closes first. Its own button, as
-- unrealMap and unrealQuest do.
local function Leave()
  local close = WorldMapFrameCloseButton
  if close and close.Click and pcall(close.Click, close) then return end
  HideUIPanel(WorldMapFrame)
end

local function Click(badge)
  local core, now, target, pin = UH.Core(), GetTime(), badge.target, badge.pin
  if not target then return end
  if core and core.Mobile() then
    -- No hover there: the first touch shows the tooltip. It may also count as the mouse coming in.
    local since = touched and touched.badge == badge and now - touched.at
    if since and since >= 0 and since < AGAIN then return end
    if not since or since < 0 or since > FORGET then
      touched = { badge = badge, at = now }
      if pin and not pin.open then badge.Describe(pin) end
      return
    end
  end
  touched = nil
  if pin and pin.open then Hide(pin) end
  Leave()
  Window.Open(target.page, target.what)
end

-- What takes the mouse on a sign and on the icon beside it. Its name: Warfront looks for the
-- places under the mouse only over the map and the frames whose name begins so.
local function Hit(index, badge)
  local hit = CreateFrame("Button", "WarfrontMapHomefrontSign" .. index, badge)
  hit:SetFrameLevel(badge:GetFrameLevel())
  hit:SetWidth(BADGE / 2 + ASIDE + ICON / 2)
  hit:SetHeight(ICON)
  hit:RegisterForClicks("LeftButtonUp")
  hit:SetScript("OnEnter", function() if badge.pin then badge.Describe(badge.pin) end end)
  hit:SetScript("OnLeave", function() if badge.pin then Hide(badge.pin) end end)
  hit:SetScript("OnClick", function() UH.Run("map click", Click, badge) end)
  return hit
end

local function Badge(index)
  local badge = badges[index]
  if badge then return badge end
  badge = CreateFrame("Frame", nil, holder)
  badge:SetWidth(BADGE)
  badge:SetHeight(BADGE)
  badge:SetFrameLevel(holder:GetFrameLevel() + 3) -- above the places, under the transport
  badge:EnableMouse(false)
  badge.sign = badge:CreateTexture(nil, "ARTWORK")
  badge.sign:SetAllPoints(badge)
  Skin.Apply(badge.sign, "Businesses")
  badge.hit = Hit(index, badge)
  badges[index] = badge
  return badge
end

-- map: as Shown gives it, nil on a continent, where only settlements have an icon.
-- seen: as Seamless gives it.
local function PlaceBadges(map, seen)
  local count = 0
  -- Warfront's places of every zone on screen.
  local zones = map and places and places.view and (places.view.zones or places.view.far)
  -- page, what: opened by a click. pin, Describe: our own icon and its tooltip; area: a place
  -- whose icon is Warfront's, which has its own.
  local function Add(x, y, beside, page, what, pin, Describe, area)
    if not x or not y then return end
    count = count + 1
    local badge = Badge(count)
    badge.x, badge.y, badge.area, badge.zoom = x, y, area, nil
    badge.aside = beside > 0 and beside + ASIDE or -ASIDE
    badge.target, badge.pin, badge.Describe = { page = page, what = what }, pin, Describe
    badge.around = pin ~= nil and page == "prices" or area and zones or seen and seen.all and true or false
    local side = beside > 0 and "RIGHT" or "LEFT"
    badge.hit:ClearAllPoints()
    badge.hit:SetPoint(side, badge, side, 0, -RAISED)
  end
  if next(held.places) then
    for _, pin in ipairs(pins) do
      if pin.id and Works(pin.id) then Add(pin.x, pin.y, pin.beside, "prices", pin.id, pin, Describe) end
    end
    local core = UH.Core()
    local function Licence(type, on)
      local kind = KINDS[type]
      local zone = kind and Zone(core.MapKey(on))
      return zone and kind and held.places[zone .. ":" .. kind] and { place = zone, kind = kind }
    end
    for _, pin in ipairs(sites) do
      local own = pin.id and Licence(pin.shape.type, pin.shape.map)
      if own then Add(pin.x, pin.y, 0, "businesses", own, pin, Tell) end
    end
    for id, area in pairs(core and map and places and places.IconPosition and places.areas or {}) do
      if area.enabled and (core.MapKey(area.map) == map or zones and zones.seen[area.mapKey]) then
        local page, own = "businesses", Licence(area.type, area.map)
        for place in pairs(area.type == "SETTLEMENT" and UH.World.settlements or {}) do
          if Works(place) and Same(Town(place), area) then page, own = "prices", place end
        end
        if own then
          local x, y = places.IconPosition(area)
          if zones then x, y = places.OnCanvas(area.mapKey, x, y) end
          Add(x, y, 0, page, own, nil, nil, id)
        end
      end
    end
  end
  for index = count + 1, table.getn(badges) do
    badges[index].x = nil
    badges[index]:Hide()
  end
end

local function DrawBadges(seen)
  local west, north, east, south, closer = Visible()
  for _, badge in ipairs(badges) do
    local left, top, right, bottom, zoom = west, north, east, south, closer
    -- With the icon of its place.
    if seen and badge.around then left, top, right, bottom, zoom = seen.left, seen.top, seen.right, seen.bottom, seen.scale end
    local shown = badge.x and badge.x >= left and badge.x <= right and badge.y >= top and badge.y <= bottom
    if shown and badge.area then
      local entry = places and places.groups and places.groups[badge.area]
      shown = entry and entry.active and entry.iconShown
    end
    if shown then
      badge:Show()   -- before it is placed, as in DrawPins
      if badge.zoom ~= zoom then
        local scale = Shrink(zoom)
        badge.zoom = zoom
        badge:SetScale(scale)
        badge:ClearAllPoints()
        badge:SetPoint("CENTER", holder, "TOPLEFT", badge.x * width / scale + badge.aside, -badge.y * height / scale + RAISED)
      end
    else
      badge:Hide()
    end
  end
end

-- What Homefront draws on this map, as one switch in the menu the other Unreal addons
-- have there: Layers of unrealMap or unrealUI on a phone, Filters of unrealQuest on PC.
-- Each takes the same description, once its menu stands.
local joined = false

local function Hidden()
  local preferences = UH.Preferences()
  -- Without a menu to bring it back, it is always shown.
  return joined and preferences ~= nil and preferences.mapHidden == true
end

local LAYER = {
  label = function() return L("MAP_LAYER") end,
  category = "Homefront",
  categoryIcon = "Interface\\AddOns\\unrealHomefront\\media\\logo",
  get = function() return not Hidden() end,
  set = function(shown)
    UH.Run("map layer", function()
      local preferences = UH.Preferences()
      if not preferences then return end
      preferences.mapHidden = not shown or nil
      last = nil -- drawn again at the next frame
    end)
  end,
}

local function Join()
  if joined then return end
  local map, port, quest = unrealMap, UnrealUIMobile, UnrealQuest
  local window = type(map) == "table" and map.MapWindow or type(port) == "table" and port.mapWindow
  if type(window) == "table" and window.MobileHost and window.MobileAddLayer then
    local ok, host = pcall(window.MobileHost)
    if ok and host then
      local called, added = pcall(window.MobileAddLayer, LAYER)
      joined = called and added and true or false
      return
    end
  end
  if type(quest) ~= "table" or not quest.GetModule then return end
  local ok, menu = pcall(quest.GetModule, quest, "MapFilterMenu")
  if not ok or type(menu) ~= "table" or not menu.AddLayer then return end
  local called, added = pcall(menu.AddLayer, menu, LAYER)
  joined = called and added and true or false
end

local function Update()
  Join()
  local canvas = WorldMapButton
  local hidden = Hidden()
  local map = not hidden and Shown() or nil
  local view = not hidden and View(map) or nil
  local wide, high = canvas:GetWidth(), canvas:GetHeight()
  local warfront = Places()
  -- Warfront counts the changes of its places: a new campaign may take some out.
  local count = warfront and warfront.revision
  local changed = Owned()
  local seen = Seamless(map)
  share.zoom, share.size = seen and seen.scale, seen and seen.share or 1
  local far = seen and warfront and warfront.view and warfront.view.wide and true or false
  local zones = seen and warfront and warfront.view and (warfront.view.zones or warfront.view.far)
  -- The numbers of its campaign, which take the place of some Strongholds.
  local numbers = far and warfront.campaignRoutes and warfront.campaignRoutes.nodeCount or 0
  local around = seen and (seen.both and "both" or "one") .. (far and " far" .. numbers or "") .. " " .. (seen.key or "")
    .. (zones and " " .. zones.serial or "") or nil
  if view ~= shownMap or wide ~= width or high ~= height or warfront ~= places or count ~= revision or around ~= spread then
    if view ~= shownMap then pointed.map, pointed.at = nil, nil end
    shownMap, width, height, places, revision, spread = view, wide, high, warfront, count, around
    for _, pin in ipairs(pins) do if pin.open then Hide(pin) end end
    for _, pin in ipairs(sites) do if pin.open then Hide(pin) end end
    Place(view, seen, far)
    PlaceSites(map, seen and seen.all)
    PlaceNature(map and (pointed.map or map))
    changed = true
  end
  if changed then PlaceBadges(map, seen) end
  PlaceRoute(view, seen)
  local left, top, right, bottom, zoom = Visible()
  if seen then
    DrawPins(seen.left, seen.top, seen.right, seen.bottom, seen.scale)
    DrawRoute(seen.left, seen.top, seen.right, seen.bottom, seen.scale)
  else
    DrawPins(left, top, right, bottom, zoom)
    DrawRoute(left, top, right, bottom, zoom)
  end
  DrawBadges(seen)
  if seen and seen.all then left, top, right, bottom, zoom = seen.left, seen.top, seen.right, seen.bottom, seen.scale end
  DrawSites(left, top, right, bottom, zoom)
  part[1], part[2], part[3], part[4] = left, top, right, bottom
  Bare(seen)
  Shapes(left, top, right, bottom)
  Mines(not hidden and places or nil)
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

local function Close()
  for _, list in ipairs({ pins, sites, marks }) do
    for _, pin in ipairs(list) do if pin.open then Hide(pin) end end
  end
end

-- The map rests: everything is put in place off the screen, some of it at each frame.
-- True once it is ready to be seen.
local function Prepare(first)
  waiting, last = true, GetTime()
  if first then Update() else Shapes(unpack(part)) end
  if stale then return false end
  waiting = nil
  return true
end

-- Said once, not at every frame.
local failed = false
local function Guarded(work, ...)
  if failed then return true end
  local ok, result = pcall(work, ...)
  if ok then return result end
  failed, waiting = true, nil
  UH.errors[#UH.errors + 1] = "map: " .. tostring(result)
  return true
end

-- After the other addons: the signs look at the places of Warfront.
local HOOKS = {
  last = true,
  hide = function()
    waiting = true
    Guarded(Close)
  end,
  prepare = function(first) return Guarded(Prepare, first) end,
  closed = function() waiting, last = nil, nil end,
}

local function Layer()
  local window = type(unrealMap) == "table" and unrealMap.MapWindow
  if type(window) ~= "table" or type(window.MarkerLayer) ~= "function" then return nil end
  local ok, frame = pcall(window.MarkerLayer, "unrealHomefront", HOOKS)
  return ok and frame or nil
end

-- A child of the map runs only while the map is on screen.
UH.EverySecond(function()
  Register()
  if holder or not WorldMapButton then return end
  layer = Layer()
  local canvas = layer or WorldMapButton
  local level = WorldMapButton:GetFrameLevel() or 0
  ground = CreateFrame("Frame", nil, canvas)
  ground:SetAllPoints(canvas)
  ground:SetFrameLevel(level + 1)
  holder = CreateFrame("Frame", nil, canvas)
  holder:SetAllPoints(canvas)
  -- Above the icons other addons put on the map.
  holder:SetFrameLevel(level + 130)
  desk = holder
  if layer then
    desk = CreateFrame("Frame", nil, WorldMapButton)
    desk:SetAllPoints(WorldMapButton)
    desk:SetFrameLevel(level + 130)
  end
  local function Work()
    local now = GetTime()
    -- The layer waits: Prepare does it.
    if not waiting and (not last or now - last >= 0.2 or now < last) then
      last = now
      Update()
    end
    Follow(now)
    -- At every frame, or it would shake while the map moves.
    if nature and nature:IsVisible() then DrawNature(Visible()) end
  end
  desk:SetScript("OnUpdate", function() Guarded(Work) end)
  desk:SetScript("OnHide", function() pointed.map, pointed.at = nil, nil end)
end)
