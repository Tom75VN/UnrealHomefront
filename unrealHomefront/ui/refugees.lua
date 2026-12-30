local UH = UnrealHomefront
local L, Skin, Window = UH.L, UH.Skin, UH.Window
local Kit = Window.Kit

-- The notice shown on the screen, the window open or not: refugees who meet the character,
-- settle or find no free home, and a party that starts. The chat keeps the same words.
local SECONDS, FADE = 6, 0.7
local HIGH, ICON = 64, 40
local MOST = 3                   -- waiting their turn; the oldest gives its place

local notice
local waiting = {}               -- { icon, title, detail, color }
local start

local function Next()
  local one = table.remove(waiting, 1)
  if not one then
    start = nil
    notice:Hide()
    return
  end
  start = GetTime()
  notice:SetAlpha(1)
  notice:Show()
  Skin.Apply(notice.icon, one.icon)
  notice.title:SetText(one.title)
  Kit.Color(notice.title, one.color)
  notice.detail:SetText(one.detail)
  -- 12, the picture, 12, the longer text, 16.
  local wide = math.max(notice.title:GetStringWidth() or 0, notice.detail:GetStringWidth() or 0)
  notice:SetWidth(math.ceil(12 + ICON + 12 + wide + 16))
end

local function Follow()
  local age = start and GetTime() - start or SECONDS
  if age >= SECONDS then return Next() end
  notice:SetAlpha(math.min(1, (SECONDS - age) / FADE))
end

local function Build()
  notice = CreateFrame("Frame", "UnrealHomefrontNotice", UIParent)
  notice:SetFrameStrata("DIALOG")
  notice:SetWidth(300)
  notice:SetHeight(HIGH)
  -- Under what is gathered and the button (ui/entry.lua), over the gains (ui/float.lua).
  notice:SetPoint("CENTER", UIParent, "CENTER", 0, 130)
  Skin.Box(notice, "Panel", Skin.PANEL)
  notice.icon = Skin.Icon(notice, "Refugees", 12, -(HIGH - ICON) / 2, ICON)
  notice.title = Window.Hud.Middle(notice, 12 + ICON + 12, -HIGH / 2 + 10, "LEFT", Kit.GOLD, "GameFontNormalLarge")
  notice.detail = Window.Hud.Middle(notice, 12 + ICON + 12, -HIGH / 2 - 12, "LEFT", Kit.IVORY)
  notice:SetScript("OnUpdate", Follow)
end

local function Tell(icon, title, detail, color)
  Window.Say(title .. ". " .. detail)
  if not notice then Build() end
  if #waiting >= MOST then table.remove(waiting, 1) end
  waiting[#waiting + 1] = { icon = icon, title = title, detail = detail, color = color }
  if not start then Next() end
end

function UH.RefugeesMet(count)
  local place = UH.Market.Nearest()
  UH.Sound.Play("refugees")
  Tell("Refugees", string.format(L("REFUGEES_MET"), count), place and string.format(L("REFUGEES_TAKE"), (Kit.Place(place)))
    or L("REFUGEES_TAKE_ANY"), Kit.GOLD)
end

function UH.RefugeesSettled(place, count)
  local town = UH.Market.State(place)
  UH.Sound.Play("success")
  Tell("Refugees", string.format(L("REFUGEES_SETTLED"), count, (Kit.Place(place))),
    string.format(L("POPULATION"), Kit.Whole(town.population), Kit.Whole(town.housing)), Kit.GREEN)
end

function UH.RefugeesWaiting(place)
  UH.Sound.Play("refuse")
  Tell("Refugees", string.format(L("REFUGEES_FULL"), (Kit.Place(place))), L("REFUGEES_WAIT"), Kit.ORANGE)
end

function UH.PartyStarted(place)
  local V = UH.Settings.tavern
  UH.Sound.Play("banquet")
  Tell(Kit.ICONS.tavern, string.format(L("PARTY_STARTED"), (Kit.Place(place))),
    string.format(L("PARTY_GIVES"), V.arrivePercent, V.growthTimes, V.partyHours), Kit.GOLD)
end

-- "Refugees: 3 / 10" with their picture, or nil without any.
function Window.Refugees()
  local count = UH.Refugees.Count()
  if count < 1 then return nil end
  return Skin.TextIcon("Refugees") .. " " .. string.format(L("REFUGEES_HELD"), count, UH.Settings.refugees.carryLimit)
end
