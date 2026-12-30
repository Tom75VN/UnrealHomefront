local UH = UnrealHomefront
local L = UH.L

-- The bonus of a capture in Warfront (GDD 8, 9, 11): Crowns made for each character
-- who took part, once per place and campaign, with Supplies for an Outpost or a
-- Stronghold, up to what the character can carry. No tax and no score; no
-- settlement pays, nothing is told to the others. Saved in the character: captures =
-- { campaign, places = { [id] = true } }, which follows it to its other devices
-- (rules/cloud.lua). Loaded after modules/cloud.lua: what they paid is known first.
local Capture = {}
UH.Capture = Capture

local BONUS = UH.Settings.money.captureBonus
local S = UH.Settings.supplies
local SUPPLIES = { OUTPOST = S.outpost, SETTLEMENT = S.stronghold }   -- Warfront's kinds of place

-- The Supplies of a place; 0 for another kind, or when Warfront does not know it.
local function Supplies(place)
  local areas = type(Warfront) == "table" and type(Warfront.Map) == "table" and Warfront.Map.areas
  local area = type(areas) == "table" and areas[place]
  return type(area) == "table" and SUPPLIES[area.type] or 0
end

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

-- Pays a capture once; false when it was paid already. Then also the Supplies of
-- the place and those really added. An older campaign than the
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
  local units = Supplies(place)
  local added = units > 0 and UH.Purse.Gain("Supplies", units, L("FROM_CAPTURE")) or 0
  return true, units, added
end

UH.EverySecond(function()
  local core = UH.Core()
  if not core or not UH.Character() then return end
  local place, campaign = core.Captured()
  if not place then return end
  local paid, units, added = Capture.Pay(place, campaign)
  if not paid then return end
  UH.Window.Say(string.format(L("CAPTURE_BONUS"), UH.Window.Kit.Whole(BONUS)))
  if added > 0 then UH.Window.Say(string.format(L("CAPTURE_SUPPLIES"), UH.Window.Kit.Whole(added))) end
  if added < units then UH.Window.Say(string.format(L("GATHER_full"), L("Supplies"))) end
  UH.Sound.Play("coins")
end)
