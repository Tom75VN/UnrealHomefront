local UH = UnrealHomefront

-- The players who carry a transport or have refugees with them, and in which zone, for the
-- icon over their head (ui/carrier.lua).
--
-- One line, "T,<map key>,<A or H>" for a transport, with ",r" for refugees or ",b" for both:
-- once loaded, in each new zone, and every REMIND_SECONDS for those who were not there.
-- "T,-" when nothing is left. It changes nothing in the ledger: a false line only shows a
-- false icon.
local REMIND_SECONDS = 300
local GAP_SECONDS = 20         -- between two lines, for who walks along a border
local FORGET_SECONDS = 660     -- two reminders, one of them lost
local MAX_CARRIERS = 60

local WHAT = { [""] = "transport", [",r"] = "refugees", [",b"] = "both" }

local Carrier = {}
UH.Carrier = Carrier

local others, count = {}, 0    -- [player] = { map, side, what, at }
local told, toldAt             -- our last line; nil when nothing is carried
local lastMap
local failed                   -- it did not leave after all

-- Whether the character has a transport with it: loaded, and neither delivered nor given up.
function Carrier.Loaded()
  local mission = UH.Deals.Mission()
  return mission ~= nil and mission.loaded == true
end

local function Tell(now)
  local text
  local transport, refugees = Carrier.Loaded(), UH.Refugees.Count() > 0
  if transport or refugees then
    -- Unknown in a building or an instance: the last one stands.
    lastMap = UH.Core().Position() or told and lastMap
    if not lastMap then return end
    text = lastMap .. "," .. UH.Core().Faction() .. (not refugees and "" or transport and ",b" or ",r")
  end
  if text == told and not failed and (not text or now - toldAt < REMIND_SECONDS) then return end
  if toldAt and now - toldAt < GAP_SECONDS or not UH.Connected() then return end
  failed = false
  if UH.Send("T", text or "-", function(left) failed = not left end) then
    told, toldAt = text, now
  end
end

UH.OnMessage("T", function(fields, sender, now)
  local _, _, map, side, what = string.find(fields, "^(%w+),([AH])(.*)$")
  if what ~= "" and what ~= ",r" and what ~= ",b" then map = nil end
  local core = UH.Core()
  if not core or sender == core.Me() or fields ~= "-" and (not map or #map > 40) then return end
  local known = others[sender]
  if map and not known and count >= MAX_CARRIERS then return end
  count = count + (map and 1 or 0) - (known and 1 or 0)
  others[sender] = map and { map = map, side = side, what = WHAT[what], at = now } or nil
end)

-- The carriers in the zone of the character: [player] = "transport", "refugees" or "both",
-- whether one is of its faction, whether one is of the other. nil when there is none.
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
      near[name] = carrier.what
      if carrier.side == core.Faction() then ally = true else enemy = true end
    end
  end
  if not ally and not enemy then return nil end
  return near, ally, enemy
end

UH.EverySecond(function(now)
  if UH.Core() and UH.Character() then Tell(now) end
end)
