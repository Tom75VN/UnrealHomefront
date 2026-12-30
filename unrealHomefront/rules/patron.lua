local UH = UnrealHomefront
local S, Money = UH.Settings.patron, UH.Money

-- The Crowns given to a settlement, which are destroyed, and its patron: the one who gave the
-- most there the week before (GDD 9). Each character has one deal of rules/trade.lua in each
-- settlement it gave to, "gift":
--   given, at        = its total of the week of its last gift, and when it reached it
--   before, beforeAt = the same for the week right before that one, else 0
-- The old state of the ledger is at most eight days old, so these two weeks are all it takes to
-- know the patron. A week begins on Monday at 00:00 UTC.
local Patron = {}
UH.Patron = Patron

local WEEK = 7

-- The lines come in the order of their dates.
function Patron.Give(gift, total, stamp)
  local week, last = Money.Monday(stamp), Money.Monday(gift.at)
  if week ~= last then
    if week == last + WEEK then
      gift.before, gift.beforeAt = gift.given, gift.at
    else
      -- As if it had been forgotten: some have already (Patron.Over).
      gift.before, gift.beforeAt, gift.count = 0, 0, 1
    end
    gift.given = 0
  end
  gift.given, gift.at = math.min(UH.Trade.MOST, gift.given + total), stamp
end

-- Whether an old state of that day has no use for it any more: no week to come will read it.
function Patron.Over(gift, day)
  return Money.Monday(gift.at) < Money.Monday(day * 86400) - WEEK
end

-- Whether an old state of that day may hold it.
function Patron.Possible(gift, day)
  local most = UH.Trade.MOST
  if gift.given < S.minimum or gift.given > most or gift.at >= day * 86400 or Patron.Over(gift, day) then return false end
  if gift.before == 0 then return gift.beforeAt == 0 end
  return gift.before >= S.minimum and gift.before <= most and Money.Monday(gift.beforeAt) == Money.Monday(gift.at) - WEEK
end

-- The most generous first; of two equal totals, the first one reached.
local function first(a, b)
  if a.given ~= b.given then return a.given > b.given end
  if a.at ~= b.at then return a.at < b.at end
  return UH.Ledger.Less(a.name, b.name)
end

-- The donors of the week of now, { { name, given, at }, ... }, the most generous first, then the
-- patron: the first one of the week before, or nil. deals: those of a settlement.
function Patron.List(deals, now)
  local week, list, patron = Money.Monday(now), {}, nil
  for _, gift in pairs(deals) do
    if gift.type == "gift" then
      local last, earlier = Money.Monday(gift.at), nil
      if last == week then
        list[#list + 1] = { name = gift.author, given = gift.given, at = gift.at }
        if gift.before > 0 then earlier = { name = gift.author, given = gift.before, at = gift.beforeAt } end
      elseif last == week - WEEK then
        earlier = { name = gift.author, given = gift.given, at = gift.at }
      end
      if earlier and (not patron or first(earlier, patron)) then patron = earlier end
    end
  end
  table.sort(list, first)
  return list, patron
end
