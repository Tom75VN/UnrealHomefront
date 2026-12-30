local UH = UnrealHomefront
local L = UH.L
local H = UH.Settings.hunt

-- The mission board of a settlement (GDD 10): kill monsters in any zone, one mission at a
-- time; the zone of that settlement becomes safer. Only a finished mission is told to the
-- others. Saved in the character:
-- hunt = { place = settlement, kills, paid = those that were not grey, secured,
-- billed = its two lines recorded }.
local Hunt = {}
UH.Hunt = Hunt

Hunt.EACH = H.crowns + H.created     -- for one that is not grey: from the treasury, then created
Hunt.MOST = H.monsters * Hunt.EACH   -- the highest reward
Hunt.SHARE = H.monsters * H.crowns   -- what the settlement pays of it

local function Whole(value, most)
  return type(value) == "number" and value >= 0 and value <= most and value == math.floor(value)
end

-- The running mission, or nil. A damaged one is dropped.
function Hunt.Current()
  local character = UH.Character()
  local hunt = character and character.hunt
  if hunt == nil then return nil end
  if type(hunt) ~= "table" or not UH.World.settlements[hunt.place or ""]
      or not Whole(hunt.kills, H.monsters) or not Whole(hunt.paid, hunt.kills) then
    character.hunt = nil
    return nil
  end
  return hunt
end

-- The zone of a settlement.
function Hunt.Zone(place)
  local town = UH.World.settlements[place]
  for id, zone in pairs(UH.World.zones) do
    if town and zone.map == town.map then return id end
  end
  return nil
end

-- Missions finished today, everywhere. nil while loading.
function Hunt.Today()
  local now = UH.Network.Now()
  return now and UH.Network.Hunted(UH.Money.Day(now))
end

-- Why no mission can be accepted there now, or nil: "loading", "hunting", "hunted"
-- (enough for today), "away" or "bounty" (the treasury could not pay it).
function Hunt.Refusal(place)
  local town, today = UH.Market.State(place), Hunt.Today()
  if not town or not today or not UH.Character() then return "loading" end
  if Hunt.Current() then return "hunting" end
  if today >= H.perDay then return "hunted" end
  if UH.Market.Here() ~= place then return "away" end
  if town.treasury < Hunt.SHARE then return "bounty" end
  return nil
end

-- Counting ---------------------------------------------------------------------------

UH.Kills.On(function(_, trivial)
  local hunt = Hunt.Current()
  if not hunt or hunt.kills >= H.monsters or UH.Kills.Instance() then return end
  hunt.kills = hunt.kills + 1
  if not trivial then hunt.paid = hunt.paid + 1 end
end)

-- The mission ------------------------------------------------------------------------

-- true, or nil and why.
function Hunt.Accept(place)
  local reason = Hunt.Refusal(place)
  if reason then return nil, reason end
  UH.Character().hunt = { place = place, kills = 0, paid = 0 }
  UH.Sound.Play("contract")
  return true
end

-- A finished mission is about to be paid: it is not given up by mistake.
function Hunt.GiveUp()
  local hunt = Hunt.Current()
  if not hunt or hunt.kills >= H.monsters then return false end
  UH.Character().hunt = nil
  return true
end

-- Records a finished mission, then pays it. What is refused is tried again a second
-- later. A mission accepted in time is paid in full even if the treasury fell since.
local function Finish(hunt)
  if not hunt.secured then
    -- Another device of the character may have finished the last one of the day.
    local today = Hunt.Today()
    if not today or today >= H.perDay then return end
    if not UH.Network.Act({ kind = "Z", place = Hunt.Zone(hunt.place), faction = UH.Core().Faction() }) then return end
    hunt.secured = true
  end
  if hunt.paid > 0 and not hunt.billed then
    if not UH.Network.Act({ kind = "N", place = hunt.place, units = hunt.paid }) then return end
    hunt.billed = true
  end
  local reward = hunt.paid * Hunt.EACH
  UH.Character().hunt = nil
  UH.Guide.Hunted()
  UH.Refugees.Hunted()
  if reward > 0 then UH.Purse.Gain("Crowns", reward, L("FROM_HUNT")) end
  UH.Window.Say(string.format(L("HUNT_DONE"), UH.Window.Kit.Whole(reward), (UH.Window.Kit.Place(hunt.place)),
    UH.Settings.security.perMission))
  UH.Sound.Play("hunt")
end

UH.EverySecond(function()
  local hunt = Hunt.Current()
  if not hunt then return end
  if hunt.kills >= H.monsters then
    Finish(hunt)
  elseif not UH.Kills.Instance() then
    UH.Kills.Look()
  end
end)

-- The mission to show outside the window: where monsters count.
function Hunt.Shown()
  local hunt = Hunt.Current()
  return hunt and not UH.Kills.Instance() and hunt or nil
end
