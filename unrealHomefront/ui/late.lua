local UH = UnrealHomefront
local L, Skin, Window = UH.L, UH.Skin, UH.Window
local Kit = Window.Kit

-- On screen when the character's transport ran out of time (modules/trade.lua): the chat
-- alone is missed. It stays until the player closes it or goes to the other transports.
local NAME = "UnrealHomefrontLate"
-- Down the box: the head of 36, 12, the settlement in 88, 8, the goods in 44, 8, the reward lost
-- in 56, 12, a sentence of 16, 12, the buttons of 34, 12: 338.
local WIDTH, HEIGHT = 520, 338
local SIDE, HIGH, ROW = WIDTH - 24, 88, 44
local BUTTON = 200
local frame

local function Build()
  local parent, room = Window.Alone()
  frame = CreateFrame("Frame", NAME, parent)
  frame:SetWidth(WIDTH)
  frame:SetHeight(HEIGHT)
  -- Above the character, which stays in sight; on a phone as far as the screen allows.
  frame:SetPoint("CENTER", parent, "CENTER", 0, Kit.Mobile() and math.min(HEIGHT / 2, room - HEIGHT / 2 - 8) or HEIGHT / 2)
  frame:SetFrameStrata("DIALOG")
  frame:EnableMouse(true)
  Skin.Box(frame, "Panel", Skin.PANEL)
  local middle, left = Kit.Axes(WIDTH)
  Skin.Icon(frame, "Alert", middle - 12, -6, 24)
  Kit.Middle(frame, left, -18, "LEFT", Kit.HEADING, "GameFontNormalLarge"):SetText(L("LATE_TITLE"))
  Kit.Line(frame, 12, -35, SIDE)

  local place = Kit.View(frame, 12, -48, SIDE, HIGH)
  frame.picture = Skin.Icon(place, nil, 0, 0, SIDE, HIGH)
  Skin.Box(place, "PictureShade", 1, "OVERLAY")

  local row = Kit.View(frame, 12, -144, SIDE, ROW)
  Kit.Tint(row, SIDE, ROW)("RowAlert")
  frame.icon = Skin.Icon(row, nil, 8, -(ROW - 32) / 2, 32)
  frame.goods = Kit.Middle(row, 48, -(ROW / 2 - 7), "LEFT", Kit.WHITE)
  Kit.Middle(row, 48, -(ROW / 2 + 8), "LEFT", Kit.RED):SetText(L("TOO_LATE"))

  frame.lost = Kit.Total(frame, 12, -196, SIDE, true)
  local rule = Kit.Middle(frame, WIDTH / 2, -272, "CENTER", Kit.IVORY)
  rule:SetText(L("LATE_RULE"))
  Kit.Fit(rule, WIDTH - 24)
  Kit.Button(frame, WIDTH / 2 - 4 - BUTTON, -292, BUTTON, L("CLOSE"), function() frame:Hide() end, false, 34)
  Kit.Button(frame, WIDTH / 2 + 4, -292, BUTTON, L("SEE_TRANSPORTS"), function()
    frame:Hide()
    Window.Open("trade", { view = "haul" })
  end, true, 34)
  -- Escape closes the frames named here.
  if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, NAME) end
end

-- mission: the one that just ended.
function Window.Late(mission)
  if not frame then Build() end
  frame:Show()   -- first: the gold letters do not always take their place in a hidden frame
  local town = UH.Trade.Where(mission.to)
  local settlement = UH.World.settlements[town]
  Skin.Cover(frame.picture, UH.Textures[town] and town or Kit.FACTIONS[settlement and settlement.faction or "A"])
  Skin.Apply(frame.icon, mission.resource)
  frame.goods:SetText(string.format(L("LATE_GOODS"), Kit.Whole(mission.units) .. " " .. L(mission.resource),
    Kit.Destination(mission.to)))
  Kit.Fit(frame.goods, SIDE - 56)   -- from 48 to 8 before the end of its line
  frame.lost.Set(L("LATE_LOST"), Kit.Whole(mission.reward), true)
end
