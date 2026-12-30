local UH = UnrealHomefront
local Window = UH.Window

-- The logo on the screen of a phone, as Warfront's HUD button: a tap opens or closes the
-- window; holding it still starts a move, the finger drags it and a tap anywhere else ends
-- it. A moving touch sends no mouse event to any frame, so the move is read from the cursor,
-- relative to where the finger first is: a touch that lands elsewhere moves nothing. A held
-- touch sends OnMouseDown and OnMouseUp together and no OnClick, so the hold is read from
-- the time, never from the release. Its place is kept as shares of the screen.
local NAME = "UnrealHomefrontHudButton"
local QUICK_MENU = "QuickActionsButton" -- the client's: ours is not on a screen without it
local DEFAULT_SIZE = 57                 -- as Warfront's: the icon of the Quick Menu (68 wide)
local ICON_SHARE = 57 / 68
local BELOW = 2.4                       -- Quick Menu widths under it: Warfront's takes 1.2
local FALLBACK_X, FALLBACK_Y = -60, -320 -- from the top right, without a Quick Menu
local HOLD = 0.5      -- seconds held still that start a move
local SLOP = 12       -- finger travel that cancels a hold
local GRACE = 0.35    -- a click this soon after a move starts or moves is not a tap
local TOUCH_GAP = 0.2 -- a cursor move after this pause is a new touch
local MAX_JUMP = 120  -- and so is a longer jump

-- Hold.Movable(frame) gives this move to another frame outside the window (ui/held.lua). The
-- frame has Put(x, y), its new middle in the units of the screen, Save(x, y), the same as shares
-- of the screen, Glow(alpha), Tap() when a tap does something, and Locked() when it may be held in
-- place (ui/anchor.lua).
local Hold = {}
UH.Hold = Hold

local button, catcher
local press, move          -- the finger held still; the move under way, each with its frame
local ignoreUntil = 0
local placedX, placedY
local settling = 5         -- the first seconds: a place set during login does not always hold

-- On unless the player hid it.
function UH.HudButton()
  local preferences = UH.Preferences()
  return preferences ~= nil and preferences.hudButton ~= false
end

local function ScaleOf(frame)
  local scale = frame:GetEffectiveScale()
  return type(scale) == "number" and scale > 0 and scale or 1
end

-- From the edges: with UI scaling on, UIParent's width and height are smaller than its span.
local function Screen()
  local left, right, bottom, top = UIParent:GetLeft(), UIParent:GetRight(), UIParent:GetBottom(), UIParent:GetTop()
  local width, height = left and right and right - left, bottom and top and top - bottom
  if not width or width <= 0 then width = (UIParent:GetWidth() or 0) / ScaleOf(UIParent) end
  if not height or height <= 0 then height = (UIParent:GetHeight() or 0) / ScaleOf(UIParent) end
  if width <= 0 or height <= 0 then return nil end
  return width, height
end
Hold.Screen = Screen

local function Cursor()
  local x, y = GetCursorPosition()
  if type(x) ~= "number" or type(y) ~= "number" then return nil end
  local scale = ScaleOf(UIParent)
  return x / scale, y / scale
end

-- The centre and width of the Quick Menu button, nil when the client shows none.
local function QuickMenu()
  local menu = getglobal(QUICK_MENU)
  if not menu or not menu:IsVisible() then return nil end
  local x, y = menu:GetCenter()
  local width = menu:GetWidth()
  if not x or not y or not width or width <= 0 then return nil end
  local ratio = ScaleOf(menu) / ScaleOf(UIParent)
  return x * ratio, y * ratio, width * ratio
end

-- The client hides its HUD for a cinematic or the map of a phone: ours goes with it.
function Hold.Hidden()
  local menu = getglobal(QUICK_MENU)
  return Window.Kit.Mobile() and menu ~= nil and not menu:IsVisible()
end

-- unrealUI, once its profile is read and when it has all these functions.
function Hold.Host(calls)
  local ui = UnrealUI
  if type(ui) ~= "table" or type(ui.db) ~= "table" then return nil end
  for _, name in ipairs(calls) do if type(ui[name]) ~= "function" then return nil end end
  return ui
end

local function Clamp(value, low, high)
  if high < low then return (low + high) / 2 end
  return math.max(low, math.min(high, value))
end
Hold.Clamp = Clamp

-- A centre that keeps the whole frame on the screen.
local function Keep(frame, x, y, width, height)
  local ratio = ScaleOf(frame) / ScaleOf(UIParent)
  local wide, high = frame:GetWidth() * ratio / 2, frame:GetHeight() * ratio / 2
  return Clamp(x, wide, width - wide), Clamp(y, high, height - high)
end

local function SetCentre(x, y)
  button:ClearAllPoints()
  button:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
  placedX, placedY = x, y
end

-- Where the player put it, else under the Quick Menu, else near the top right corner.
local function Spot(width, height)
  local preferences = UH.Preferences()
  local x, y = preferences.hudX, preferences.hudY
  if type(x) == "number" and type(y) == "number" then return x * width, y * height end
  local menuX, menuY, side = QuickMenu()
  if not menuX then return width + FALLBACK_X, height + FALLBACK_Y end
  y = menuY - side * BELOW
  if y - side / 2 < 0 then y = menuY + side * BELOW end
  return menuX, y
end

local function Place()
  local width, height = Screen()
  if not width then return end
  local x, y = Spot(width, height)
  x, y = Keep(button, x, y, width, height)
  if x ~= placedX or y ~= placedY then SetCentre(x, y) end
end

function Hold.Share(value, whole) return math.floor(value / whole * 10000 + 0.5) / 10000 end

-- Written during the move: what is written at logout is lost on a /reload.
local function Save()
  local width, height = Screen()
  if width then move.frame.Save(Hold.Share(move.x, width), Hold.Share(move.y, height)) end
end

local function EndMove()
  local held = move or press
  press = nil
  if not held then return end
  held.frame:SetScript("OnUpdate", nil)
  held.frame.Glow(1)
  if not move then return end
  Save()
  move = nil
  ignoreUntil = GetTime() + GRACE
  catcher:Hide()
end

-- For a frame that is hidden: its own move only.
function Hold.End(frame)
  local held = move or press
  if held and held.frame == frame then EndMove() end
end
function Hold.Moving(frame) return move ~= nil and move.frame == frame end

-- A tap anywhere ends the move. The release of the hold itself may arrive first: it ends
-- nothing, nor does a click right after the move began or moved.
local function Tap()
  if not move then return end
  if move.held then
    move.held = false
    return
  end
  local now = GetTime()
  if now - move.startedAt < GRACE or move.movedAt and now - move.movedAt < GRACE then return end
  EndMove()
end

local function BeginMove(frame, x, y, now)
  local centreX, centreY = frame:GetCenter()
  local width, height = Screen()
  if not centreX or not centreY or not width then return end
  local ratio = ScaleOf(frame) / ScaleOf(UIParent)
  centreX, centreY = Keep(frame, centreX * ratio, centreY * ratio, width, height)
  if not catcher then
    catcher = CreateFrame("Button", NAME .. "Catcher", UIParent)
    catcher:SetFrameStrata("FULLSCREEN")
    catcher:SetAllPoints(UIParent)
    catcher:EnableMouse(true)
    catcher:SetScript("OnClick", Tap)
  end
  move = { frame = frame, x = centreX, y = centreY, baseX = centreX, baseY = centreY, fromX = x, fromY = y,
    cursorX = x, cursorY = y, cursorAt = now, startedAt = now, held = true }
  catcher:Show()
end

-- Only while the frame is pressed or moving.
local function Follow(frame)
  local x, y = Cursor()
  if not x then return end
  local now = GetTime()
  if move then
    move.frame.Glow(0.65 + 0.35 * math.sin(now * 6))
    if x == move.cursorX and y == move.cursorY then return end
    local dx, dy = x - move.cursorX, y - move.cursorY
    local fresh = now - move.cursorAt >= TOUCH_GAP or dx * dx + dy * dy > MAX_JUMP * MAX_JUMP
    move.cursorX, move.cursorY, move.cursorAt = x, y, now
    if fresh then
      -- A new touch, such as the tap that ends the move: the frame stays.
      move.fromX, move.fromY, move.baseX, move.baseY = x, y, move.x, move.y
      return
    end
    local width, height = Screen()
    if not width then return end
    move.x, move.y = Keep(move.frame, move.baseX + x - move.fromX, move.baseY + y - move.fromY, width, height)
    move.movedAt, move.held = now, false
    move.frame.Put(move.x, move.y)
    Save()
    return
  end
  if not press then return end
  local dx, dy = x - press.x, y - press.y
  if dx * dx + dy * dy > SLOP * SLOP then
    press = nil
    frame:SetScript("OnUpdate", nil)
  elseif now - press.at >= HOLD then
    press = nil
    BeginMove(frame, x, y, now)
  end
end

-- unrealUI's "Lock HUD buttons" holds this one too.
local function Locked()
  if type(UnrealUI) ~= "table" or type(UnrealUI.IsMobileHudLocked) ~= "function" then return false end
  local ok, locked = pcall(UnrealUI.IsMobileHudLocked)
  return ok and locked and true or false
end

local function Down(frame)
  if move or Locked() or frame.Locked and frame.Locked() then return end
  local x, y = Cursor()
  if not x then return end
  press = { frame = frame, x = x, y = y, at = GetTime() }
  frame:SetScript("OnUpdate", Follow)
end

local function Click(frame)
  press = nil
  if move then return end
  frame:SetScript("OnUpdate", nil)
  if frame.Tap and GetTime() >= ignoreUntil then frame.Tap() end
end

function Hold.Movable(frame)
  frame:EnableMouse(true)
  frame:RegisterForClicks("LeftButtonUp")
  frame:SetScript("OnMouseDown", Down)
  frame:SetScript("OnClick", Click)
end

local function Build()
  button = CreateFrame("Button", NAME, UIParent)
  button:SetFrameStrata("MEDIUM") -- under our window
  button.logo = button:CreateTexture(nil, "ARTWORK")
  button.logo:SetTexture("Interface\\AddOns\\unrealHomefront\\media\\logo")
  button.logo:SetAllPoints(button)
  button.Put, button.Tap = SetCentre, Window.Toggle
  button.Glow = function(alpha) button.logo:SetVertexColor(1, 1, 1, alpha) end
  button.Save = function(x, y)
    local preferences = UH.Preferences()
    if preferences then preferences.hudX, preferences.hudY = x, y end
  end
  Hold.Movable(button)
  button:Hide()
end

local function Refresh()
  local core = UH.Core()
  if not core or not core.Mobile() or not UH.Preferences() then return end
  if not UH.HudButton() or Hold.Hidden() then
    if button then
      Hold.End(button)
      button:Hide()
    end
    return
  end
  if not button then Build() end
  local _, _, side = QuickMenu()
  local size = side and side * ICON_SHARE or DEFAULT_SIZE
  if button:GetWidth() ~= size then
    button:SetWidth(size)
    button:SetHeight(size)
  end
  -- SetPoint on a hidden frame does not always take on this client: shown, then placed.
  if not button:IsShown() then
    button:Show()
    placedX, placedY = nil, nil
  end
  if Hold.Moving(button) then return end
  if settling > 0 then settling, placedX, placedY = settling - 1, nil, nil end
  Place()
end

function UH.SetHudButton(on)
  local preferences = UH.Preferences()
  if not preferences then return end
  preferences.hudButton = on and true or false
  UH.Run("hud", Refresh)
end

UH.EverySecond(Refresh)
