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

local button, catcher
local press, move          -- the finger held still; the move under way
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

local function Clamp(value, low, high)
  if high < low then return (low + high) / 2 end
  return math.max(low, math.min(high, value))
end

-- A centre that keeps the whole button on the screen.
local function Keep(x, y, width, height)
  local half = button:GetWidth() / 2
  return Clamp(x, half, width - half), Clamp(y, half, height - half)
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
  x, y = Keep(x, y, width, height)
  if x ~= placedX or y ~= placedY then SetCentre(x, y) end
end

-- Written during the move: what is written at logout is lost on a /reload.
local function Save()
  local preferences, width, height = UH.Preferences(), Screen()
  if not preferences or not width then return end
  preferences.hudX = math.floor(move.x / width * 10000 + 0.5) / 10000
  preferences.hudY = math.floor(move.y / height * 10000 + 0.5) / 10000
end

local function EndMove()
  press = nil
  if button then
    button:SetScript("OnUpdate", nil)
    button.logo:SetVertexColor(1, 1, 1, 1)
  end
  if not move then return end
  Save()
  move = nil
  ignoreUntil = GetTime() + GRACE
  catcher:Hide()
end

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

local function BeginMove(x, y, now)
  local centreX, centreY = button:GetCenter()
  local width, height = Screen()
  if not centreX or not centreY or not width then return end
  local ratio = ScaleOf(button) / ScaleOf(UIParent)
  centreX, centreY = Keep(centreX * ratio, centreY * ratio, width, height)
  if not catcher then
    catcher = CreateFrame("Button", NAME .. "Catcher", UIParent)
    catcher:SetFrameStrata("FULLSCREEN")
    catcher:SetAllPoints(UIParent)
    catcher:EnableMouse(true)
    catcher:SetScript("OnClick", Tap)
  end
  move = { x = centreX, y = centreY, baseX = centreX, baseY = centreY, fromX = x, fromY = y,
    cursorX = x, cursorY = y, cursorAt = now, startedAt = now, held = true }
  catcher:Show()
end

-- Only while the button is pressed or moving.
local function Follow()
  local x, y = Cursor()
  if not x then return end
  local now = GetTime()
  if move then
    button.logo:SetVertexColor(1, 1, 1, 0.65 + 0.35 * math.sin(now * 6))
    if x == move.cursorX and y == move.cursorY then return end
    local dx, dy = x - move.cursorX, y - move.cursorY
    local fresh = now - move.cursorAt >= TOUCH_GAP or dx * dx + dy * dy > MAX_JUMP * MAX_JUMP
    move.cursorX, move.cursorY, move.cursorAt = x, y, now
    if fresh then
      -- A new touch, such as the tap that ends the move: the button stays.
      move.fromX, move.fromY, move.baseX, move.baseY = x, y, move.x, move.y
      return
    end
    local width, height = Screen()
    if not width then return end
    move.x, move.y = Keep(move.baseX + x - move.fromX, move.baseY + y - move.fromY, width, height)
    move.movedAt, move.held = now, false
    SetCentre(move.x, move.y)
    Save()
    return
  end
  if not press then return end
  local dx, dy = x - press.x, y - press.y
  if dx * dx + dy * dy > SLOP * SLOP then
    press = nil
    button:SetScript("OnUpdate", nil)
  elseif now - press.at >= HOLD then
    press = nil
    BeginMove(x, y, now)
  end
end

-- unrealUI's "Lock HUD buttons" holds this one too.
local function Locked()
  if type(UnrealUI) ~= "table" or type(UnrealUI.IsMobileHudLocked) ~= "function" then return false end
  local ok, locked = pcall(UnrealUI.IsMobileHudLocked)
  return ok and locked and true or false
end

local function Down()
  if move or Locked() then return end
  local x, y = Cursor()
  if not x then return end
  press = { x = x, y = y, at = GetTime() }
  button:SetScript("OnUpdate", Follow)
end

local function Click()
  press = nil
  if move then return end
  button:SetScript("OnUpdate", nil)
  if GetTime() >= ignoreUntil then Window.Toggle() end
end

local function Build()
  button = CreateFrame("Button", NAME, UIParent)
  button:SetFrameStrata("MEDIUM") -- under our window
  button:EnableMouse(true)
  button:RegisterForClicks("LeftButtonUp")
  button.logo = button:CreateTexture(nil, "ARTWORK")
  button.logo:SetTexture("Interface\\AddOns\\unrealHomefront\\media\\logo")
  button.logo:SetAllPoints(button)
  button:SetScript("OnMouseDown", Down)
  button:SetScript("OnClick", Click)
  button:Hide()
end

local function Refresh()
  local core = UH.Core()
  if not core or not core.Mobile() or not UH.Preferences() then return end
  -- The client hides its HUD for a cinematic or the map: ours goes with it.
  local menu = getglobal(QUICK_MENU)
  if not UH.HudButton() or menu and not menu:IsVisible() then
    if button then
      EndMove()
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
  if move then return end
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
