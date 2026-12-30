local UH = UnrealHomefront
local Window, Skin, Hold = UH.Window, UH.Skin, UH.Hold
local Kit = Window.Kit

-- What the character carries, on the screen outside dungeons: off until the player asks for it
-- in the settings. With unrealUI it is one of the anchors of its Edit Mode, which moves it and sets its
-- size; without it, it is dragged on PC and held then dragged on a phone (ui/hud.lua).
local Held = { SIZES = { least = 50, most = 200, step = 5 } }   -- in percent, as unrealUI's anchors
UH.HeldBar = Held

local NAME, MOVER = "UnrealHomefrontHeldBar", "homefront.resources"
local CALLS = { "RegisterMover", "GetPosition", "SavePosition", "IsUnlocked", "GetMoverScale", "SetMoverScale" }
local EDGE, GAP, BETWEEN, BELOW = 8, 4, 16, 4   -- around, after a picture, between two, under the top of the screen
local LEAST = 48                                -- a gauge is at least this wide

-- The scale is on the anchor, which draws nothing: on this client the textures and the texts of
-- a scaled frame come out at different sizes.
local anchor, bar
local parts = {}
local gauged                   -- drawn with the gauges: nil to place everything again
local host, refused, foreign   -- unrealUI once it has the anchor; foreign: it keeps the size itself
local dragging
local placed = {}              -- where the anchor was put last
local settling = 5             -- the first seconds: a place set during login does not always hold

function Held.On()
  local preferences = UH.Preferences()
  return preferences ~= nil and preferences.held == true
end

-- Behind each amount that has a limit, a gauge: off too until it is asked for.
function Held.Gauge()
  local preferences = UH.Preferences()
  return preferences ~= nil and preferences.heldGauge == true
end

local function Stepped(size)
  local sizes = Held.SIZES
  return math.max(sizes.least, math.min(sizes.most, math.floor(size / sizes.step + 0.5) * sizes.step))
end

local function Chosen()
  local preferences = UH.Preferences()
  local size = preferences and preferences.heldSize
  return type(size) == "number" and size == size and Stepped(size) or 100
end

local function Choose(size)
  local preferences = UH.Preferences()
  if not preferences or type(size) ~= "number" then return end
  size = Stepped(size)
  preferences.heldSize = size ~= 100 and size or nil
end

function Held.Size()
  if foreign then
    local ok, size = pcall(host.GetMoverScale, MOVER)
    if ok and type(size) == "number" then return Stepped(size) end
  end
  return Chosen()
end

-- Where a frame in the middle of the screen starts, counted from its top: at y, or under the bar
-- when the bar is in the way.
function Held.Clear(y, width, height, gap)
  if not anchor or not anchor:IsVisible() then return y end
  local wide, high = Hold.Screen()
  local x, middle = anchor:GetCenter()
  if not wide or not x or not middle then return y end
  local ratio = Held.Size() / 100
  local across, along = anchor:GetWidth() * ratio / 2, anchor:GetHeight() * ratio / 2
  x, middle = x * ratio, high - middle * ratio
  if math.abs(x - wide / 2) >= across + width / 2 + gap then return y end
  if middle + along + gap <= y or middle - along - gap >= y + height then return y end
  return math.ceil(middle + along + gap)
end

-- How to move it, as a key of the texts.
function Held.Hint()
  return Hold.Host(CALLS) and "HELD_EDIT" or Kit.Mobile() and "HELD_HOLD" or "HELD_DRAG"
end

-- Its middle, in the units of the screen.
local function Put(x, y)
  local ratio = Chosen() / 100
  if placed.x == x and placed.y == y and placed.ratio == ratio then return end
  placed.x, placed.y, placed.ratio = x, y, ratio
  anchor:SetScale(ratio)
  anchor:ClearAllPoints()
  anchor:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / ratio, y / ratio)
end

-- Where the player put it, else at the top of the screen, in the middle; always whole.
local function Place()
  local width, height = Hold.Screen()
  if not width then return end
  local preferences, ratio = UH.Preferences(), Chosen() / 100
  local x, y = preferences.heldX, preferences.heldY
  if type(x) == "number" and type(y) == "number" then
    x, y = x * width, y * height
  else
    x, y = width / 2, height
  end
  local wide, high = anchor:GetWidth() * ratio / 2, anchor:GetHeight() * ratio / 2
  Put(Hold.Clamp(x, wide, width - wide), Hold.Clamp(y, high, height - high - BELOW))
end

-- As shares of the screen.
local function Save(x, y)
  local preferences = UH.Preferences()
  if preferences then preferences.heldX, preferences.heldY = x, y end
end

-- The mouse on PC. A first start and stop give the frame a fresh anchor, and any end can be
-- missed (ui/window.lua).
local function Drag(_, button)
  if dragging or host or button == "RightButton" then return end
  dragging = true
  anchor:SetMovable(true)
  anchor:StartMoving()
  anchor:StopMovingOrSizing()
  anchor:StartMoving()
end
local function Drop()
  if not dragging then return end
  dragging = nil
  anchor:StopMovingOrSizing()
  local x, y = anchor:GetCenter()
  local width, height = Hold.Screen()
  local ratio = Chosen() / 100
  placed.x = nil   -- the client wrote its own anchor
  if x and y and width then Save(Hold.Share(x * ratio, width), Hold.Share(y * ratio, height)) end
  Place()
end

local function Build()
  local mobile = Kit.Mobile()
  local size = mobile and 28 or 20
  anchor = CreateFrame("Frame", NAME .. "Anchor", UIParent)
  anchor:SetWidth(1)
  anchor:SetHeight(1)
  bar = CreateFrame("Button", NAME, anchor)
  bar:SetFrameStrata("LOW")   -- under every window
  bar:SetAllPoints(anchor)
  Skin.Box(bar, "Panel", Skin.PANEL)
  for index, name in ipairs(Window.HELD) do
    parts[index] = { name = name, wide = 0, size = size, icon = Skin.Icon(bar, name, 0, 0, size),
      line = index > 1 and Skin.Icon(bar, "ResourceDivider", 0, 0, 2, 18) or nil,
      text = Window.Hud.Middle(bar, 0, 0, "LEFT", Kit.IVORY) }
  end
  if mobile then
    bar.Put, bar.Save = Put, Save
    bar.Glow = function(alpha) bar:SetAlpha(alpha) end
    Hold.Movable(bar)
  else
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnMouseDown", Drag)
    bar:SetScript("OnDragStart", Drag)
    bar:SetScript("OnMouseUp", Drop)
    bar:SetScript("OnDragStop", Drop)
    bar:SetScript("OnHide", Drop)
  end
  anchor:Hide()
end

-- A gauge with its own small number: a text of bar would be under it. As Kit.Gauge, 16 high, and 22
-- on a phone, whose small letters are 16.
local function Gauge(wide)
  local thick = Kit.Mobile() and 22 or 16
  local gauge = Kit.Bar(bar, 0, 0, wide, thick, 0.8)
  gauge.number = Window.Hud.Middle(gauge, 0, 0, "CENTER", Kit.WHITE, "GameFontHighlightSmall")
  gauge.number:ClearAllPoints()
  gauge.number:SetPoint("CENTER", gauge, "CENTER", 0, 0)
  gauge.thick = thick
  return gauge
end

-- One after the other, all on one line.
local function Arrange()
  local high, x = Kit.Mobile() and 40 or 28, EDGE
  for _, part in ipairs(parts) do
    if part.line then
      part.line:ClearAllPoints()
      part.line:SetPoint("CENTER", bar, "LEFT", x - BETWEEN / 2, 0)
      part.line:SetHeight(high - 10)
    end
    part.icon:ClearAllPoints()
    part.icon:SetPoint("LEFT", bar, "LEFT", x, 0)
    x = x + part.size + GAP
    local own = gauged and part.name ~= "Crowns"   -- the only one without a limit
    local wide = own and math.max(part.wide, LEAST) or part.wide
    part.text:ClearAllPoints()
    part.text:SetPoint("CENTER", bar, "LEFT", x + wide / 2, 0)
    Kit.Shown(part.text, not own)
    if own then
      if not part.gauge then part.gauge = Gauge(wide) end
      part.gauge:SetWidth(wide)
      part.gauge.gauge.Size(wide, part.gauge.thick)
      part.gauge:ClearAllPoints()
      part.gauge:SetPoint("LEFT", bar, "LEFT", x, 0)
    end
    if part.gauge then Kit.Shown(part.gauge, own) end
    x = x + wide + BETWEEN
  end
  anchor:SetWidth(x - BETWEEN + EDGE)
  anchor:SetHeight(high)
end

-- The amounts. A place grows with its number and never shrinks: nothing moves at each sale.
local function Draw()
  local grown = gauged ~= Held.Gauge()
  gauged = Held.Gauge()
  for _, part in ipairs(parts) do
    local amount, limit = UH.Purse.Get(part.name)
    part.share = amount and limit and limit > 0 and amount / limit or 0
    local text = amount and Kit.Whole(amount) or "-"
    if amount and part.name == "Crowns" then text = string.format(UH.L("CROWNS_HELD", true), text) end
    if part.written ~= text then
      part.written = text
      part.text:SetText(text)
      local wide = math.ceil(part.text:GetStringWidth() or 0)
      if wide > part.wide then part.wide, grown = wide, true end
    end
  end
  if grown then Arrange() end
  if not gauged then return end
  for _, part in ipairs(parts) do
    if part.name ~= "Crowns" then
      part.gauge.number:SetText(part.written)
      Kit.Level(part.gauge, part.share)
    end
  end
end

-- Once, when unrealUI has read its profile. The place chosen before it was there is given to it.
local function Join()
  if host or refused or dragging then return end
  local ui = Hold.Host(CALLS)
  local width, height = Hold.Screen()
  if not ui or not width then return end
  local preferences, ratio = UH.Preferences(), Chosen() / 100
  local x, y = preferences.heldX, preferences.heldY
  anchor:SetScale(1)   -- the size it then multiplies
  local ok, entry = pcall(function()
    if type(x) == "number" and type(y) == "number" and not ui.GetPosition(MOVER) then
      ui.SavePosition(MOVER, "CENTER", "BOTTOMLEFT", x * width / ratio, y * height / ratio)
    end
    return ui.RegisterMover(MOVER, anchor, { label = "Homefront", visible = Held.On,
      default = { point = "TOP", relativePoint = "TOP", x = 0, y = -BELOW },
      scalable = true, scaleStore = { get = Chosen, set = Choose }, resettable = true, resetScale = true })
  end)
  placed.x = nil
  if not ok or type(entry) ~= "table" then
    refused = true
    return
  end
  host, foreign = ui, entry.scaleStore == nil
  bar:EnableMouse(false)   -- its Edit Mode has its own handle: a click goes through to the game
end

local function Refresh()
  if not UH.Preferences() or not UH.Core() then return end
  local ok, editing
  if host then ok, editing = pcall(host.IsUnlocked) end
  local away = Hold.Hidden() or UH.Kills.Instance() == "party"   -- not in a dungeon
  if not Held.On() or away and not (ok and editing) then
    if anchor then
      Hold.End(bar)
      anchor:Hide()
    end
    return
  end
  if not anchor then Build() end
  -- SetPoint on a hidden frame does not always take on this client: shown, then placed.
  local shown = anchor:IsShown()
  if not shown then
    anchor:Show()
    placed.x = nil
  end
  Draw()
  Join()
  if host then
    if not shown and type(host.ReapplyMoverPosition) == "function" then pcall(host.ReapplyMoverPosition, anchor) end
  elseif not dragging and not Hold.Moving(bar) then
    if settling > 0 then settling, placed.x = settling - 1, nil end
    Place()
  end
end

function Held.Set(on)
  local preferences = UH.Preferences()
  if not preferences then return end
  preferences.held = on and true or nil
  UH.Run("held", Refresh)
end

function Held.SetGauge(on)
  local preferences = UH.Preferences()
  if not preferences then return end
  preferences.heldGauge = on and true or nil
  UH.Run("held", Refresh)
end

function Held.SetSize(size)
  Choose(size)
  if host then pcall(host.SetMoverScale, MOVER, Stepped(size)) end
  UH.Run("held", Refresh)
end

UH.EverySecond(Refresh)
