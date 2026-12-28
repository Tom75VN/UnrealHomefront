local UH = UnrealHomefront
local L, Skin, Window = UH.L, UH.Skin, UH.Window
local Kit = Window.Kit

-- The app of the phone is outdated (modules/companion.lua).
local NAME = "UnrealHomefrontCompanion"
-- Down the box: the head of 36, 12, the version in 18, 8, two lines of 18, 12, the buttons of
-- 34, 12: 168.
local WIDTH, HEIGHT = 480, 168
local INNER = WIDTH - 24
local frame

local function Build()
  local parent = Window.Alone()
  frame = CreateFrame("Frame", NAME, parent)
  frame:SetWidth(WIDTH)
  frame:SetHeight(HEIGHT)
  frame:SetPoint("CENTER", parent, "CENTER", 0, 0)
  frame:SetFrameStrata("DIALOG")
  frame:EnableMouse(true)
  Skin.Box(frame, "Panel", Skin.PANEL)
  local middle, left = Kit.Axes(WIDTH)
  Skin.Icon(frame, "Sync", middle - 12, -6, 24)
  Kit.Middle(frame, left, -18, "LEFT", Kit.HEADING, "GameFontNormalLarge"):SetText(L("APP_TITLE"))
  Kit.Line(frame, 12, -35, INNER)
  frame.what = Kit.Middle(frame, WIDTH / 2, -57, "CENTER", Kit.WHITE)
  for index, key in ipairs({ "APP_HOW", "APP_THEN" }) do
    local line = Kit.Middle(frame, WIDTH / 2, -65 - index * 18, "CENTER", Kit.IVORY)
    line:SetText(L(key))
    Kit.Fit(line, INNER)
  end
  local wide = (INNER - 8) / 2
  frame.later = Kit.Button(frame, 12, -122, wide, L("APP_LATER"), function() frame:Hide() end, false, 34)
  frame.get = Kit.Button(frame, 20 + wide, -122, wide, L("APP_UPDATE"), function()
    frame:Hide()
    UH.Web.GetCompanion()
  end, true, 34)
  -- Escape closes the frames named here.
  if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, NAME) end
end

-- version: the one to install, nil when the app does not say it.
function Window.CompanionUpdate(version)
  if not frame then Build() end
  frame.what:SetText(version and string.format(L("APP_NEW"), version) or L("APP_NEWER"))
  Kit.Fit(frame.what, INNER)
  frame:Show()
end
