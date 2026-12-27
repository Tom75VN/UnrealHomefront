local UH = UnrealHomefront
local S = UH.Settings
local T = S.tavern
local Round, Price = UH.Round, UH.Price

-- The Tavern of a settlement (GDD 7): once the settlement holds all the Food it buys, the
-- players sell it more, which fills a gauge; a full gauge starts a party.
--
-- settlement.tavern = { food, size, ends, late }, whole numbers:
--   food    in the gauge
--   size    of the gauge, fixed by its first sale so that it never moves away; 0 while empty
--   ends    the hour the party ends, kept until the end of the rest that follows; 0 otherwise
--   late    the newcomers of the party who have no home yet
local Tavern = {}
UH.Tavern = Tavern

function Tavern.New()
  return { food = 0, size = 0, ends = 0, late = 0 }
end

function Tavern.Size(settlement)
  if settlement.tavern.size > 0 then return settlement.tavern.size end
  return math.max(1, Round.Whole(Price.Need(settlement, "Food") * T.gaugeDays))
end

-- Whether a party is on at the hour of this settlement.
function Tavern.Party(settlement)
  return settlement.hour < settlement.tavern.ends
end

-- The hour the rest after a party ends, or nil without one.
function Tavern.Rested(settlement)
  local ends = settlement.tavern.ends
  return ends > 0 and ends + T.restHours or nil
end

-- How many people a party brings at once.
function Tavern.Coming(settlement)
  return Round.Whole(settlement.population * T.arrivePercent / 100)
end

-- Free homes, for whole people.
function Tavern.Homes(settlement)
  return Round.Whole(math.max(0, settlement.housing - settlement.population))
end

-- Crowns before tax: the price of the settlement once its stock is full, whatever it holds.
-- town: anything with the potentials of its zone in zone.
function Tavern.Total(town, quantity)
  return Round.Whole(Tavern.Unit(town) * quantity)
end
function Tavern.Unit(town)
  return Price.Base(town, "Food") * S.price.limitPercent / 100
end

-- Why it buys nothing now: "party", "hungry" (the settlement wants the Food first), "gauge"
-- (full until the end of the rest) or "poor", or nil.
function Tavern.Refusal(settlement)
  if Tavern.Party(settlement) then return "party" end
  if Price.Limit(settlement, "Food") - settlement.stock.Food >= 1 then return "hungry" end
  if settlement.tavern.food >= Tavern.Size(settlement) then return "gauge" end
  if settlement.treasury < math.max(1, Tavern.Unit(settlement)) then return "poor" end
  return nil
end

-- As Sale.Quote.
function Tavern.Quote(settlement, quantity, carry)
  if quantity < 1 then return nil, "none" end
  local refusal = Tavern.Refusal(settlement)
  if refusal then return nil, refusal end
  quantity = math.min(quantity, S.ledger.maxUnits, Tavern.Size(settlement) - settlement.tavern.food,
    math.floor(settlement.treasury / Tavern.Unit(settlement)))
  local total = Tavern.Total(settlement, quantity)
  if total < 1 then return nil, "small" end
  local tax, left = UH.Money.Tax(total, carry)
  return { quantity = quantity, total = total, tax = tax, net = total - tax, carry = left }
end

-- Changing ----------------------------------------------------------------------

-- The newcomers who find a home move in.
local function welcome(settlement)
  local came = math.min(settlement.tavern.late, Tavern.Homes(settlement))
  settlement.population = settlement.population + came
  settlement.tavern.late = settlement.tavern.late - came
end

local function start(settlement)
  settlement.tavern = { food = 0, size = 0, ends = settlement.hour + T.partyHours, late = Tavern.Coming(settlement) }
  welcome(settlement)
end

-- Food sold to it. What the gauge cannot take, as when two players sell at the same moment,
-- was paid too: it goes to the stock of the settlement. open: false before the opening.
function Tavern.Receive(settlement, quantity, open)
  local tavern, taken = settlement.tavern, 0
  if open and not Tavern.Party(settlement) then
    local size = Tavern.Size(settlement)
    taken = math.min(quantity, size - tavern.food)
    if taken > 0 then tavern.size, tavern.food = size, tavern.food + taken end
  end
  settlement.stock.Food = settlement.stock.Food + quantity - taken
  if tavern.ends == 0 and tavern.size > 0 and tavern.food >= tavern.size then start(settlement) end
end

-- Within each hour of rules/settlement.lua: once homes are built, how many times faster the
-- population grows, then the end of the hour.
function Tavern.Grow(settlement)
  if settlement.hour > settlement.tavern.ends then return 1 end
  welcome(settlement)
  return T.growthTimes
end
function Tavern.Close(settlement)
  local tavern = settlement.tavern
  if tavern.ends == 0 then return end
  if settlement.hour >= tavern.ends then tavern.late = 0 end
  if settlement.hour < tavern.ends + T.restHours then return end
  tavern.ends = 0
  if tavern.size > 0 and tavern.food >= tavern.size then start(settlement) end
end

-- Old states ----------------------------------------------------------------------

-- The numbers to write, or nil while there is nothing to tell.
function Tavern.Write(tavern)
  if tavern.size == 0 and tavern.ends == 0 then return nil end
  return { tavern.food, tavern.size, tavern.ends, tavern.late }
end

-- The same read back at that hour, or nil when nobody can have it. most: the largest
-- population there can be.
function Tavern.Read(food, size, ends, late, hour, most)
  local party = ends > hour
  if food < 0 or late < 0 or size < 0 or food > size or size > 0 and food == 0
    or size > most * S.settlement.needPer100.Food / 100 * T.gaugeDays + 1
    or ends ~= 0 and (ends <= hour - T.restHours or ends > hour + T.partyHours)
    or party and size > 0 or not party and late > 0
    or ends == 0 and size > 0 and food == size
    or late > most * T.arrivePercent / 100 then return nil end
  return { food = food, size = size, ends = ends, late = late }
end
