local UH = UnrealHomefront

-- The inhabitants of the settlements of each faction, and those gained since the week
-- began. Nothing is sent nor saved for it: the ledger covers seven days, so every player
-- finds the same week (Network.People).
local Race = {}
UH.Race = Race

-- The UTC day the week began, a Monday: day 0 was a Thursday.
local function Monday(now)
  local day = UH.Money.Day(now)
  return day - (day + 3) % 7
end

-- { A = { people, gained }, H = the same, left = seconds until the next week }, or nil while a
-- settlement was never counted; then the settlement to count again, or nil.
function Race.Standing()
  local now = UH.Network.Now()
  if not now then return nil end
  local monday, sides, missing, stale = Monday(now), { A = { 0, 0 }, H = { 0, 0 } }, false, nil
  for id, town in pairs(UH.World.settlements) do
    local people, before, fresh = UH.Network.People(id, monday * 24)
    if not fresh then stale = id end
    if people then
      local side = sides[town.faction]
      side[1], side[2] = side[1] + people, side[2] + before
    else
      missing = true
    end
  end
  if missing then return nil, stale end
  local standing = { left = (monday + 7) * 86400 - now }
  for faction, side in pairs(sides) do
    local people = math.floor(side[1])
    standing[faction] = { people = people, gained = people - math.floor(side[2]) }
  end
  return standing, stale
end

-- Counts one settlement again. All of them at once would be felt on a phone.
function Race.Count(id)
  local now = UH.Network.Now()
  if now then UH.Network.People(id, Monday(now) * 24, true) end
end
