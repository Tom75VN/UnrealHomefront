local UH = UnrealHomefront
local L, Window = UH.L, UH.Window

-- The logo at the edge of the minimap: a click opens or closes the window, a right
-- click opens the settings, a drag moves it around. On a phone, only for the Addons tab of
-- unrealUI's Quick Menu, which takes it off the minimap: the button on the screen never leaves
-- (ui/entry.lua). unrealUI writes the name of the frame, without MinimapButton, beside the logo.
local NAME, SIZE = "HomefrontMinimapButton", 26
local ANGLE = 225        -- degrees from the right, counterclockwise; clear of Warfront's 200
local RIM, REACH = 5, 80 -- beyond the edge; the reach when the minimap has no size

local button, dragged    -- dragged: the angle while the mouse holds the logo
local chosen             -- the last angle, kept even when nothing can be saved yet
local placedX, placedY
local settling = 5         -- the first seconds: a place set during login does not always hold

local function Angle()
  local character = UH.Character()
  local saved = character and character.minimap
  if type(saved) == "number" and saved >= 0 and saved < 360 then return saved end
  return chosen or ANGLE
end

-- The client cannot say which shape its minimap has: asked from the addons that set it.
local function Square()
  if type(GetMinimapShape) == "function" then
    local ok, shape = pcall(GetMinimapShape)
    if ok and type(shape) == "string" and string.upper(shape) == "SQUARE" then return true end
  end
  if type(UnrealUI) == "table" and type(UnrealUI.MinimapIsSquare) == "function" then
    local ok, square = pcall(UnrealUI.MinimapIsSquare)
    return ok and square and true or false
  end
  return false
end
UH.SquareMinimap = Square

local function Reach(size)
  return type(size) == "number" and size > 0 and size / 2 + RIM or REACH
end

-- On a square the logo follows the sides, corners included.
local function Along(part, reach, square)
  if not square then return part * reach end
  return math.max(-reach, math.min(reach, part * (math.sqrt(2) * reach - 10)))
end

local function Place()
  local turn, square = math.rad(dragged or Angle()), Square()
  local x = Along(math.cos(turn), Reach(Minimap:GetWidth()), square)
  local y = Along(math.sin(turn), Reach(Minimap:GetHeight()), square)
  if x == placedX and y == placedY then return end
  button:ClearAllPoints()
  button:SetPoint("CENTER", Minimap, "CENTER", x, y)
  -- SetPoint on a hidden frame does not always take on this client: done again later.
  if button:IsVisible() then placedX, placedY = x, y else placedX, placedY = nil, nil end
end

local function Follow()
  local x, y = GetCursorPosition()
  local scale, middle, centre = Minimap:GetEffectiveScale(), Minimap:GetCenter()
  if not x or not y or not middle or not centre or not scale or scale <= 0 then return end
  dragged = math.floor(math.deg(math.atan2(y / scale - centre, x / scale - middle)) + 0.5) % 360
  Place()
end

local function Stop()
  button.logo:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
  if not button.moving then return end
  button.moving = false
  button:SetScript("OnUpdate", nil)
  if not dragged then return end
  local character = UH.Character()
  if character then character.minimap = dragged end
  chosen, dragged = dragged, nil
end

-- unrealUI's list of the icons of the minimap, on a phone.
local function Listed()
  local actions = type(UnrealUIMobile) == "table" and UnrealUIMobile.quickActions
  return type(actions) == "table" and type(actions.mapIcons) == "table"
end

local function Build()
  button = CreateFrame("Button", NAME, Minimap)
  button:SetWidth(SIZE)
  button:SetHeight(SIZE)
  button:SetFrameStrata("MEDIUM")
  button:SetFrameLevel((Minimap:GetFrameLevel() or 0) + 8)
  button.logo = button:CreateTexture(nil, "ARTWORK")
  button.logo:SetWidth(SIZE)
  button.logo:SetHeight(SIZE)
  button.logo:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
  button.logo:SetTexture("Interface\\AddOns\\unrealHomefront\\media\\logo")
  button:RegisterForDrag("LeftButton")
  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  button:SetScript("OnClick", function(_, mouse)
    if mouse == "RightButton" then UH.OpenSettings() else Window.Toggle() end
  end)
  button:SetScript("OnMouseDown", function() button.logo:SetPoint("TOPLEFT", button, "TOPLEFT", 1, -1) end)
  button:SetScript("OnDragStart", function()
    button.moving = true
    GameTooltip:Hide()
    button:SetScript("OnUpdate", Follow)
  end)
  -- OnDragStop can be missed.
  button:SetScript("OnDragStop", Stop)
  button:SetScript("OnMouseUp", Stop)
  button:SetScript("OnHide", Stop)
  button:SetScript("OnEnter", function()
    if button.moving then return end
    GameTooltip:SetOwner(button, "ANCHOR_LEFT")
    GameTooltip:SetText("|cffffffffUnreal |cfff5ae0aHomefront|r")
    GameTooltip:AddLine(L("MINIMAP_CLICK"), 1, 1, 1)
    GameTooltip:AddLine(L("MINIMAP_SETTINGS"), 0.8, 0.8, 0.8)
    GameTooltip:AddLine(L("MINIMAP_DRAG"), 0.8, 0.8, 0.8)
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- The saved angle is known late, and the minimap can change its shape or size.
UH.EverySecond(function()
  if not button then
    local core = UH.Core()
    if not core or not Minimap or core.Mobile() and not Listed() then return end
    Build()
  end
  -- unrealUI can hold the logo in its grouped icons: it places it there.
  local parent = button:GetParent()
  if button.moving or not parent or parent:GetName() ~= "Minimap" then return end
  if settling > 0 then settling, placedX, placedY = settling - 1, nil, nil end
  Place()
end)
