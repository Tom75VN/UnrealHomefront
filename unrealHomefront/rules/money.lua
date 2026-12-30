local UH = UnrealHomefront
local S = UH.Settings.money
local Round = UH.Round

local Money = {}
UH.Money = Money

local floor = math.floor

-- carry is the tax this character still owes, in hundredths of a Crown (0-99).
-- Returns the tax to take now and the new carry.
function Money.Tax(amount, carry)
  local due = amount * S.taxPercent + (carry or 0)
  local tax = floor(due / 100)
  return tax, due - tax * 100
end

-- The mint day starts at 00:00 UTC for everyone.
function Money.Day(epoch)
  return floor(epoch / 86400)
end

-- The UTC day the week began, a Monday: day 0 was a Thursday.
function Money.Monday(epoch)
  local day = Money.Day(epoch)
  return day - (day + 3) % 7
end

function Money.MintCap(population)
  return math.max(S.mintCapMinimum, Round.Whole(population * S.mintCapPerInhabitant))
end

-- settlement.minted counts the Crowns created during settlement.mintDay.
function Money.MintRemaining(settlement, day)
  local minted = settlement.mintDay == day and settlement.minted or 0
  return math.max(0, Money.MintCap(settlement.population) - minted)
end

-- Crowns created by a quantity of Gold, and the part of the player before tax.
function Money.GoldParts(quantity)
  local created = quantity * S.crownsPerGold
  return created, floor(created * S.goldShare.player / (S.goldShare.player + S.goldShare.treasury))
end

-- The Mint strikes the Gold one piece after another: the treasury's part of a sale is
-- there once its Gold is struck. settlement.mintEnd is when the last one will be and
-- settlement.mintQueued the Gold sold since the Mint last stood still. Both come from
-- the actions only and are never saved: what an old state sold is long struck.
function Money.Strike(settlement, quantity, stamp)
  local last = settlement.mintEnd or 0
  if stamp >= last then last, settlement.mintQueued = stamp, 0 end
  settlement.mintEnd = last + quantity * S.mintSecondsPerGold
  settlement.mintQueued = settlement.mintQueued + quantity
end

-- Gold not struck yet at that moment. A sale dated by a fast clock never counts for
-- more than what was sold.
function Money.Striking(settlement, epoch)
  local left = math.ceil(((settlement.mintEnd or 0) - epoch) / S.mintSecondsPerGold)
  return math.max(0, math.min(left, settlement.mintQueued or 0))
end

-- Crowns already counted in settlement.treasury that may not be spent yet.
function Money.Unstruck(settlement, epoch)
  local created, player = Money.GoldParts(Money.Striking(settlement, epoch))
  return created - player
end

-- Quote only: nothing is changed. The treasury never limits a sale of Gold.
function Money.QuoteGold(settlement, quantity, day, carry)
  local room = floor(Money.MintRemaining(settlement, day) / S.crownsPerGold)
  local gold = math.max(0, math.min(quantity, room))
  local created, gross = Money.GoldParts(gold)
  local tax, newCarry = Money.Tax(gross, carry)
  return {
    quantity = gold,
    created = created,
    treasury = created - gross,
    gross = gross,
    tax = tax,
    net = gross - tax,
    carry = newCarry,
  }
end

-- Crowns added during one hour of the UTC day (0-23). The 24 hours of a day add
-- up to the exact daily amount.
function Money.Injection(treasury, population, hourOfDay)
  if treasury >= population * S.injectionThreshold then return 0 end
  local daily = population * S.injectionPerInhabitant
  return Round.Whole(daily * (hourOfDay + 1) / 24) - Round.Whole(daily * hourOfDay / 24)
end
