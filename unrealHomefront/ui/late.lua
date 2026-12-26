local UH = UnrealHomefront
local L, Skin, Window = UH.L, UH.Skin, UH.Window
local Kit = Window.Kit

-- On screen when the character's transport ran out of time (modules/trade.lua): the chat
-- alone is missed. It stays until the player closes it.
local NAME = "UnrealHomefrontLate"
-- Down the box: the head of 36, 12, the goods in 24, 8, two lines of 18, 12, the button of 34, 12.
local WIDTH, HEIGHT = 520, 174
local BUTTON = 160
local frame

local function Build()
  frame = CreateFrame("Frame", NAME, UIParent)
  frame:SetWidth(WIDTH)
  frame:SetHeight(HEIGHT)
  frame:SetPoint("CENTER", UIParent, "CENTER", 0, 120)   -- the character stays in sight
  frame:SetFrameStrata("DIALOG")
  frame:EnableMouse(true)
  Skin.Box(frame, "Panel", Skin.PANEL)
  Kit.Middle(frame, WIDTH / 2, -18, "CENTER", Kit.HEADING, "GameFontNormalLarge"):SetText(L("LATE_TITLE"))
  Kit.Line(frame, 12, -35, WIDTH - 24)
  local middle, left = Kit.Axes(WIDTH)
  frame.icon = Skin.Icon(frame, nil, middle - 12, -48, 24)
  frame.goods = Kit.Middle(frame, left, -60, "LEFT", Kit.WHITE)
  Kit.Middle(frame, left, -89, "LEFT", Kit.RED):SetText(L("TOO_LATE"))
  Kit.Middle(frame, left, -107, "LEFT", Kit.IVORY):SetText(L("LATE_RULE"))
  frame.close = Kit.Button(frame, (WIDTH - BUTTON) / 2, -128, BUTTON, L("CLOSE"), function() frame:Hide() end, true, 34)
  -- Escape closes the frames named here.
  if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, NAME) end
end

-- mission: the one that just ended.
function Window.Late(mission)
  if not frame then Build() end
  Skin.Apply(frame.icon, mission.resource)
  frame.goods:SetText(string.format(L("HAUL_AT"), Kit.Whole(mission.units) .. " " .. L(mission.resource),
    Kit.Destination(mission.to), Kit.Whole(mission.reward)))
  frame:Show()
end
