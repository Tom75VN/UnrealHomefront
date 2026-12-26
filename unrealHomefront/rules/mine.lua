local UH = UnrealHomefront
local S = UH.Settings.ironGathering

-- The Iron of one mine, apart from its Gold: { level = Iron left, at = epoch }.
-- Every player follows it alone; the lines of the gatherers correct the gaps.
local Mine = {}
UH.Mine = Mine

local floor, min, max = math.floor, math.min, math.max

-- Two players never count exactly alike: one tick each and one on its way.
Mine.MARGIN = 3 * S.amount

function Mine.New(now)
  return { level = S.stock, at = now }
end

-- To call before the number of gatherers changes. others: the gatherers without
-- the local player, whose own ticks go through Take. As in Warfront, a mine
-- refills only once nobody gathers. A clock set back never refills.
function Mine.Advance(mine, now, others, gathering)
  local elapsed = max(0, now - mine.at)
  mine.at = now
  if others > 0 then
    mine.level = max(0, mine.level - others * S.amount * elapsed / S.seconds)
  elseif not gathering then
    mine.level = min(S.stock, mine.level + S.refillPerMinute * elapsed / 60)
  end
end

-- One tick of the local player, who has room for that much Iron.
function Mine.Take(mine, room)
  local amount = max(0, min(S.amount, floor(mine.level), room))
  mine.level = mine.level - amount
  return amount
end

-- A level announced by another player. The lower one is right: a player who
-- just arrived believes the mine full. Returns true when that player is the one
-- to correct.
function Mine.Compare(mine, level)
  if level < mine.level - Mine.MARGIN then mine.level = level end
  return level > mine.level + Mine.MARGIN
end
