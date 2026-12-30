local UH = UnrealHomefront

-- UH.World.settlements keeps the open ones (data/settings.lua). The others wait in
-- UH.World.later: the map alone shows them, nothing is computed, sold or sent there.
local world, open = UH.World, UH.Settings.openSettlements
world.later = {}
for id, town in pairs(world.settlements) do
  if not open[id] then world.later[id] = town end
end
for id in pairs(world.later) do world.settlements[id] = nil end

-- The UTC day this settlement opens: nothing moves there before.
function UH.OpeningDay(id)
  return type(open[id]) == "number" and open[id] or UH.Settings.ledger.openingDay
end
