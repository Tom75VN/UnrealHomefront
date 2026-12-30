local UH = UnrealHomefront
local L = UH.L

-- The bonus of a capture in Warfront (GDD 9, 11): Crowns made for each character
-- who took part, once per place and campaign. No tax and no score; no settlement
-- pays, nothing is told to the others. Saved in the character: captures =
-- { campaign, places = { [id] = true } }, which follows it to its other devices
-- (rules/cloud.lua). Loaded after modules/cloud.lua: what they paid is known first.
local Capture = {}
UH.Capture = Capture

local BONUS = UH.Settings.money.captureBonus

local function Paid(character)
  local paid = character.captures
  if type(paid) == "table" and type(paid.campaign) == "number" and type(paid.places) == "table" then return paid end
  return { campaign = 0, places = {} }
end

-- The places paid in the last campaign, and their Crowns.
function Capture.Count()
  local character, count = UH.Character(), 0
  for _ in pairs(character and Paid(character).places or {}) do count = count + 1 end
  return count, count * BONUS
end

-- Pays a capture once; false when it was paid already. An older campaign than the
-- last one is not a new one: Warfront may correct its number.
function Capture.Pay(place, campaign)
  local character = UH.Character()
  if not character then return false end
  local paid = Paid(character)
  if campaign > paid.campaign then paid = { campaign = campaign, places = {} } end
  if paid.places[place] then return false end
  paid.places[place] = true
  character.captures = paid
  UH.Purse.Gain("Crowns", BONUS, L("FROM_CAPTURE"))
  return true
end

UH.EverySecond(function()
  local core = UH.Core()
  if not core or not UH.Character() then return end
  local place, campaign = core.Captured()
  if place and Capture.Pay(place, campaign) then
    UH.Window.Say(string.format(L("CAPTURE_BONUS"), UH.Window.Kit.Whole(BONUS)))
    UH.Sound.Play("coins")
  end
end)
