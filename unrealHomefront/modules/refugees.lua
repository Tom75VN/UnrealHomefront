local UH = UnrealHomefront
local R = UH.Settings.refugees

-- The refugees a character meets while it plays, and brings to a settlement (GDD 7). Found:
-- after gathering in a place, for a quest turned in, a hunting mission or a dungeon finished,
-- and among the monsters of the zone of a settlement. They settle as soon as the character
-- stands in a settlement of its faction with a free home; the others stay with it. Only their
-- arrival is told to the others. Saved in the character: Refugees = those with it, and
-- refugees = { day, found = that UTC day, places = { [gathering place] = when it gave its chance } }.
local Refugees = {}
UH.Refugees = Refugees

local HOUR = 3600
local QUEST_SECONDS = 5          -- between the reward taken and the end of the dialog

function Refugees.Count()
  return (UH.Purse.Get("Refugees")) or 0
end

-- The table of the character, brought to this day; nil while loading.
local function Record()
  local character, now = UH.Character(), UH.Network.Now()
  if not character or not now then return nil end
  local record = character.refugees
  if type(record) ~= "table" then
    record = {}
    character.refugees = record
  end
  if type(record.places) ~= "table" then record.places = {} end
  local day = UH.Money.Day(now)
  if record.day ~= day then record.day, record.found = day, 0 end
  local found = tonumber(record.found) or 0
  record.found = found >= 0 and found < 1e6 and math.floor(found) or 0
  return record, now
end

-- How many more it may meet today.
function Refugees.Left()
  local record = Record()
  return record and math.max(0, R.perDay - record.found) or 0
end

-- count refugees meet the character, with this chance in percent. Returns how many did.
local function Meet(count, percent)
  local record = Record()
  if not record then return 0 end
  count = math.min(count, R.perDay - record.found)
  if count < 1 or percent < 100 and math.random(100) > percent then return 0 end
  count = UH.Purse.Add("Refugees", count)
  if count < 1 then return 0 end
  record.found = record.found + count
  UH.Run("refugees", UH.RefugeesMet, count)   -- an error of the display loses nobody
  return count
end

-- Finding ------------------------------------------------------------------------------

-- Units gathered by hand in a place (modules/score.lua). What is gathered there counts
-- until the place has given its chance, then again some hours later.
local gathered = {}              -- [place] = units
function Refugees.Gathered(id, units)
  local record, now = Record()
  if not record then return end
  local wait = R.gatherHours * HOUR
  for place, at in pairs(record.places) do
    -- A date in the future comes from a clock that was wrong.
    if type(at) ~= "number" or now - at >= wait or at > now + HOUR then record.places[place] = nil end
  end
  if record.places[id] then return end
  gathered[id] = (gathered[id] or 0) + units
  if gathered[id] < R.gatherUnits then return end
  gathered[id], record.places[id] = nil, now
  Meet(1, R.gatherPercent)
end

function Refugees.Hunted() Meet(R.perHunt, 100) end
function Refugees.Cleared() Meet(R.perDungeon, 100) end

-- The reward was taken, then the dialog closed: refused, for a full bag, it stays open. The
-- client may close it before our hook runs.
local taken, closed
local function TurnedIn()
  taken, closed = nil, nil
  Meet(1, R.questPercent)
end
if type(GetQuestReward) == "function" then
  hooksecurefunc("GetQuestReward", function()
    taken = GetTime()
    if closed == taken then TurnedIn() end
  end)
end
UH.On("QUEST_FINISHED", function()
  closed = GetTime()
  if taken and closed - taken <= QUEST_SECONDS then TurnedIn() end
end)

-- Whether the character is in the zone of a settlement of its faction.
local map                        -- the last map known: none is while another one is open
local function InZone()
  local core = UH.Core()
  if not core or UH.Kills.Instance() then return false end
  map = core.Position() or map
  if not map then return false end
  local faction = core.Faction()
  for _, town in pairs(UH.World.settlements) do
    if town.faction == faction and core.MapKey(town.map) == map then return true end
  end
  return false
end

UH.Kills.On(function(_, trivial)
  if not trivial and InZone() then Meet(1, R.killPercent) end
end)

-- Settling -----------------------------------------------------------------------------

local told                       -- the settlement whose full homes were told, until the character leaves

-- How many of them would settle there now; nil while loading and before the settlements open,
-- when those brought would count for nothing (rules/ledger.lua).
function Refugees.Room(place)
  local state, now, core = UH.Network.State(place), UH.Network.Now(), UH.Core()
  local town, me = state and state.settlement, core and core.Me()
  if not town or not now or not me or now < UH.Settings.ledger.openingDay * 86400 then return nil end
  local homes = math.max(0, UH.Round.Whole(town.housing - town.population))
  return math.min(homes, UH.Ledger.Welcome(state, me, UH.Money.Day(now)))
end

local function Settle()
  local count = Refugees.Count()
  local place = count > 0 and UH.Market.Here()
  if not place then
    told = nil
    return
  end
  -- What another device already brought is not known yet.
  if UH.Cloud.Pending() then return end
  local room = Refugees.Room(place)
  if not room then return end
  local units = math.min(count, room)
  if units > 0 then
    if not UH.Network.Act({ kind = "I", place = place, units = units }) then return end
    UH.Purse.Spend("Refugees", units)
    UH.Run("refugees", UH.RefugeesSettled, place, units)
  end
  if units < count and told ~= place then
    told = place
    UH.Run("refugees", UH.RefugeesWaiting, place, count - units)
  end
end

UH.EverySecond(function()
  if not UH.Character() then return end
  if Refugees.Left() > 0 and InZone() then UH.Kills.Look() end
  Settle()
end)
