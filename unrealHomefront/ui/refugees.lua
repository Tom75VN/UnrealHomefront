local UH = UnrealHomefront
local L, Skin, Window = UH.L, UH.Skin, UH.Window
local Kit = Window.Kit

-- The notice shown on the screen, the window open or not: refugees who meet the character,
-- settle or find no free home, a party that starts, and what other players did for the character
-- (ui/told.lua). The chat keeps the same words.
local SECONDS, FADE = 6, 0.7
local HIGH, ICON = 64, 40
local MOST = 3                   -- waiting their turn; the oldest gives its place

local notice
local waiting = {}               -- { icon, title, detail, color, outside, sound }
local start

-- The first that may be shown here: those marked outside wait until an instance is left.
local function Take()
  local inside = UH.Kills.Instance()
  for index, one in ipairs(waiting) do
    if not (inside and one.outside) then return table.remove(waiting, index) end
  end
end

local function Next()
  local one = Take()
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
  if one.sound then UH.Sound.Play(one.sound) end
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

local function Queue(one)
  if not notice then Build() end
  if #waiting >= MOST then table.remove(waiting, 1) end
  waiting[#waiting + 1] = one
  if not start then Next() end
end

local function Tell(icon, title, detail, color)
  Window.Say(title .. ". " .. detail)
  Queue({ icon = icon, title = title, detail = detail, color = color })
end

-- What another player did, at any moment: in the chat at once, on the screen and heard only
-- outside of an instance. It never replaces what the window says of the player's own action.
function Window.Notice(icon, title, detail, color, sound)
  Window.Chat(title .. ". " .. detail)
  Queue({ icon = icon, title = title, detail = detail, color = color, outside = true, sound = sound })
end

-- Those that waited for the end of an instance: a hidden notice has no OnUpdate.
UH.EverySecond(function()
  if notice and not start and waiting[1] then Next() end
end)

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
