local UH = UnrealHomefront
local L, Skin, Window = UH.L, UH.Skin, UH.Window
local Kit = Window.Kit

-- The window on a phone, as Warfront's: it fills the screen, with what the character holds at the
-- top, the menu down the left and the page on its right. Its pictures come from Warfront
-- (media/Textures/UHMobile). The pages are the same as on PC; here they learn their size.
local Phone = {}
Window.Phone = Phone

-- Across: 8, the menu, 6, the page, 8. Down: the head, 6, the page, then a line for what was just done.
local LEFT, MENU, RIGHT = 8, 168, 8
local HEAD, TOP, FOOT = 50, 56, 24
local PAGE = LEFT + MENU + 6
local WIDE, HIGH = 770, 450   -- the least a page needs; a longer or a higher screen gives it more
local GAP, TALLEST = 4, 46    -- of the menu
local CLOSE = 42

local frame, items
local stacked   -- which parts of the menu are placed

-- The size of the screen in the units anchors use: what lies between its edges.
local function Screen()
  local left, right, top, bottom = UIParent:GetLeft(), UIParent:GetRight(), UIParent:GetTop(), UIParent:GetBottom()
  return left and right and right - left or UIParent:GetWidth(), top and bottom and top - bottom or UIParent:GetHeight()
end

-- built: the window, or nil before it is made. Once made it keeps its size and is only scaled.
function Phone.Scale(built)
  local wide, high = Screen()
  if built then return math.min(wide / built:GetWidth(), high / built:GetHeight()) end
  return math.min(wide / (PAGE + WIDE + RIGHT), high / (TOP + HIGH + FOOT))
end

-- Where a small window that stands alone is made, and half of the height it finds there. On a phone
-- it is as large as the main one: the scale is on a parent that draws nothing, as for that one.
local host
function Window.Alone()
  if not Kit.Mobile() then return UIParent, UIParent:GetHeight() / 2 end
  if not host then
    host = CreateFrame("Frame", "UnrealHomefrontAlone", UIParent)
    host:SetWidth(1)
    host:SetHeight(1)
    host:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  end
  local scale, _, high = Phone.Scale(), Screen()
  host:SetScale(scale)
  return host, high / scale / 2
end

-- A finger that slides over the window must not take hold of a button of the game under it:
-- unrealUI moves one after a long touch. Warfront does the same for its own window.
local held
function Phone.HoldScreen()
  local actions = type(UnrealUIMobile) == "table" and UnrealUIMobile.quickActions
  local mover = type(actions) == "table" and actions.mover
  if type(mover) ~= "table" or type(mover.Begin) ~= "function" or type(mover.Finish) ~= "function" then return end
  if held ~= mover then
    local Begin = mover.Begin
    mover.Begin = function(...)
      if not frame:IsVisible() then return Begin(...) end
    end
    held = mover
  end
  mover.press = nil
  pcall(mover.Finish)
end

-- One line of the menu, gold while its page is open (Kit.Enabled).
local FACE = { Normal = "MobileTab", Pressed = "MobileTabOpen", Disabled = "MobileTabOpen" }
local function Item(icon, label, click)
  local high = items.high
  local item = Kit.Plain(frame, LEFT, -TOP, MENU, high)
  local face = Skin.Strip(item, FACE.Normal, high)
  Kit.Touch(item, function(name) Skin.Face(face, name) end, FACE, click)
  item:SetHitRectInsets(-LEFT, -4, -GAP / 2, -GAP / 2)   -- from the edge of the screen, without a hole
  if icon then Skin.Icon(item, icon, 9, -(high - 26) / 2, 26) end
  item.color, item.offColor = Kit.IVORY, Kit.HEADING
  item.label = Kit.Middle(item, 41, -high / 2, "LEFT", Kit.IVORY)
  item.room = MENU - 41 - 6
  Kit.Label(item, L(label))
  items[#items + 1] = item
  return item
end

local ASIDE = { { "journal", "Journal", "JOURNAL" }, { "online", "Online", "ONLINE" }, { "manual", "Help", "MANUAL" },
  { "settings", "Settings", "SETTINGS" } }
local function BuildMenu()
  items = {}
  local steps   -- the place of the first steps
  local count = #ASIDE + 1
  for _, page in ipairs(Window.pages) do if not page.aside then count = count + 1 end end
  items.high = math.min(TALLEST, math.floor((Kit.HEIGHT + GAP) / count) - GAP)
  for _, page in ipairs(Window.pages) do
    if not page.aside then
      page.tab = Item(page.icon, page.label, function() Window.Open(page.key) end)
      if page.Alert then
        page.tab.alert = Skin.Icon(page.tab, "Alert", MENU - 27, -(items.high - 18) / 2, 18, 18, "OVERLAY")
        page.tab.alert:Hide()
        page.tab.room = MENU - 41 - 29
        Kit.Label(page.tab, L(page.label))
      end
      if page.Hidden then steps = #items end
    end
  end
  for _, one in ipairs(ASIDE) do
    local key = one[1]
    Window.pages[key].tab = Item(one[2], one[3], key == "settings" and function() UH.OpenSettings() end or function() Window.Open(key) end)
  end
  -- The state of the network: the color of its cloud, and the drawer it opens.
  local item = Item(nil, "NEWS", function() Window.Drawer.Toggle() end)
  Window.Drawer.Cloud(item, 9, -(items.high - 26) / 2, 26):EnableMouse(false)
  Window.Drawer.Handle(frame, item)
  -- The first steps end the menu, as on a PC, until they are done.
  if steps then table.insert(items, table.remove(items, steps)) end
end

-- One under the other, without a hole for the page that has gone. From Window.Refresh.
function Phone.Stack()
  local seen = ""
  for _, item in ipairs(items) do seen = seen .. (item:IsShown() and "1" or "0") end
  if seen == stacked then return end
  local y = -TOP
  for _, item in ipairs(items) do
    if item:IsShown() then
      item:ClearAllPoints()
      item:SetPoint("TOPLEFT", frame, "TOPLEFT", LEFT, y)
      y = y - items.high - GAP
    end
  end
  stacked = frame:IsVisible() and seen or nil   -- SetPoint on a hidden frame does not always take
end

local function BuildHead(wide)
  Skin.Icon(frame, "MobileBand", 0, 0, wide, HEAD, "BORDER")
  -- The logo in its ring, whose hole is centered 74.3, 55 of 141 x 112 and 92 wide.
  local ring = HEAD / 112
  Skin.Icon(frame, "MobileRing", 0, 0, 141 * ring, HEAD)
  Skin.Icon(frame, "Emblem", 74.3 * ring - 20, 20 - 55 * ring, 40, 40, "OVERLAY")
  local name, high = UH.Textures.Wordmark, 21
  local long = high * name.w / name.h
  Skin.Icon(frame, "Wordmark", 65, -8, long, high)
  frame.version = Kit.Middle(frame, 65 + long / 2, -39, "CENTER", Kit.GREY, "GameFontHighlightSmall")
  frame.version:SetText("v" .. UH.version)
  frame.headVersion = frame.version

  local close = Kit.Plain(frame, wide - RIGHT - CLOSE, -(HEAD - CLOSE) / 2, CLOSE, CLOSE)
  local cross = Skin.Icon(close, "CloseNormal", 0, 0, CLOSE)
  Kit.Touch(close, function(piece) Skin.Apply(cross, piece) end, { Normal = "CloseNormal", Pressed = "ClosePressed" },
    function() frame:Hide() end)
  close:SetHitRectInsets(-8, -RIGHT, -4, -4)   -- to the corner of the screen
  frame.close = close
  -- From 4 after the name to 8 before the cross.
  local from, to = PAGE + 4, wide - RIGHT - CLOSE - 8
  frame.held = Window.Held(Kit.View(frame, from, 0, to - from, HEAD), to - from, HEAD, 158, 32, 24, 8)
end

-- scale: that of the window, to fill the screen.
function Phone.Build(window, scale)
  frame = window
  local wide, high = Screen()
  wide, high = wide / scale, high / scale
  frame:SetWidth(wide)
  frame:SetHeight(high)
  frame:SetPoint("CENTER", frame:GetParent(), "CENTER", 0, 0)
  Kit.WIDTH, Kit.HEIGHT = math.floor(wide - PAGE - RIGHT + 0.001), math.floor(high - TOP - FOOT + 0.001)
  frame.pageX, frame.pageY = PAGE, -TOP
  Skin.Icon(frame, "MobileBack", 0, 0, wide, high, "BACKGROUND")
  BuildHead(wide)
  BuildMenu()
  local line = -TOP - Kit.HEIGHT - FOOT / 2
  frame.message = Kit.Middle(frame, PAGE + Kit.WIDTH / 2, line, "CENTER", Kit.GOLD)
  frame.refugees = Kit.Middle(frame, LEFT + MENU / 2, line, "CENTER", Kit.IVORY)
end
