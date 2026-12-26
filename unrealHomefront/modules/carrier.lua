local UH = UnrealHomefront

-- The players who carry a transport, and in which zone, for the icon over their
-- head (ui/carrier.lua).
--
-- One line, "T,<map key>,<A or H>": when a transport is accepted, in each new zone,
-- and every REMIND_SECONDS for those who were not there. "T,-" when it is over. It
-- changes nothing in the ledger: a false line only shows a false icon.
local REMIND_SECONDS = 300
local GAP_SECONDS = 20         -- between two lines, for who walks along a border
local FORGET_SECONDS = 660     -- two reminders, one of them lost
local MAX_CARRIERS = 60

local Carrier = {}
UH.Carrier = Carrier

local others, count = {}, 0    -- [player] = { map, side, at }
local told, toldAt             -- the map of our last line; nil when none is running
local failed                   -- it did not leave after all

local function Tell(now)
  local map
  if UH.Deals.Mission() then
    -- Unknown in a building or an instance: the last one stands.
    map = UH.Core().Position() or told
    if not map then return end
  end
  if map == told and not failed and (not map or now - toldAt < REMIND_SECONDS) then return end
  if toldAt and now - toldAt < GAP_SECONDS or not UH.Connected() then return end
  failed = false
  if UH.Send("T", map and map .. "," .. UH.Core().Faction() or "-", function(left) failed = not left end) then
    told, toldAt = map, now
  end
end

UH.OnMessage("T", function(fields, sender, now)
  local _, _, map, side = string.find(fields, "^(%w+),([AH])$")
  local core = UH.Core()
  if not core or sender == core.Me() or fields ~= "-" and (not map or #map > 40) then return end
  local known = others[sender]
  if map and not known and count >= MAX_CARRIERS then return end
  count = count + (map and 1 or 0) - (known and 1 or 0)
  others[sender] = map and { map = map, side = side, at = now } or nil
end)

-- The carriers in the zone of the character: [player] = true, whether one is of its
-- faction, whether one is of the other. nil when there is none.
local near = {}
function Carrier.Near(now)
  if count == 0 or IsInInstance() then return nil end
  for name, carrier in pairs(others) do
    if now - carrier.at > FORGET_SECONDS then
      others[name], count = nil, count - 1
    end
  end
  local core = UH.Core()
  if not core then return nil end
  -- Unknown while the world map is open or in a building: the last one stands.
  Carrier.map = core.Position() or Carrier.map
  for name in pairs(near) do near[name] = nil end
  local ally, enemy = false, false
  for name, carrier in pairs(others) do
    if carrier.map == Carrier.map then
      near[name] = true
      if carrier.side == core.Faction() then ally = true else enemy = true end
    end
  end
  if not ally and not enemy then return nil end
  return near, ally, enemy
end

UH.EverySecond(function(now)
  if UH.Core() and UH.Character() then Tell(now) end
end)
