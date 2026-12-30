local UH = UnrealHomefront
local S = UH.Settings
local Round = UH.Round

-- Public price of everything the settlement buys. Gold, which is not stocked, follows
-- the same curve with what was bought that day (rules/money.lua).
-- settlement.zone holds the potentials of its zone, or nothing for a balanced one.
-- Quantities sold are whole numbers; stocks may hold a fraction.
local Price = {}
UH.Price = Price

function Price.Need(settlement, resource)
  return settlement.population * S.settlement.needPer100[resource] / 100
end

-- Stock at which the settlement stops buying.
function Price.Limit(settlement, resource)
  local limit = Price.Need(settlement, resource) * S.settlement.limitDays[resource]
  if resource == "Materials" then
    local wanted = settlement.population * (100 + S.settlement.freeHousingPercent) / 100
    limit = limit + math.max(0, wanted - settlement.housing) * S.settlement.materialsPerPlace
  end
  return limit
end

-- Base price there: dearer where the zone hardly makes the resource, cheaper where
-- it abounds, by a straight line on each side of the balanced potential. What does
-- not come from a zone keeps the price of the settings.
function Price.Base(settlement, resource)
  local base, Z = S.price.base[resource], S.price.zone
  local potential = settlement.zone and settlement.zone[resource]
  if not base or not potential then return base end
  local balanced = S.business.licence.potentialPercent
  if potential < balanced then
    return base * (100 + (Z.absentPercent - 100) * (balanced - potential) / balanced) / 100
  end
  local above = math.min(potential, Z.richPotential) - balanced
  return base * (100 - (100 - Z.richPercent) * above / (Z.richPotential - balanced)) / 100
end

-- Price of the next unit sold. Decimals are kept.
function Price.Unit(settlement, resource)
  return Price.Total(settlement, resource, 1)
end

-- Exact value of a quantity sold on top of stock, with decimals: each unit is paid at
-- the price left by the previous one, down to the lowest price from the limit onwards.
function Price.Curve(base, stock, limit, quantity)
  local top, low = S.price.emptyPercent, S.price.limitPercent
  local drop = top - low
  local n = math.min(quantity, math.max(0, math.ceil(limit - stock)))
  local sloped = n * (top * limit - drop * stock) - drop * n * (n - 1) / 2
  return base * sloped / (100 * limit) + base * low * (quantity - n) / 100
end

function Price.Total(settlement, resource, quantity)
  return Price.Curve(Price.Base(settlement, resource), settlement.stock[resource], Price.Limit(settlement, resource), quantity)
end

-- What the settlement can buy now out of quantity, and what it pays before tax.
-- Returns 0, 0 when it cannot buy, or when the sale is worth less than 1 Crown.
function Price.Quote(settlement, resource, quantity)
  local treasury = settlement.treasury
  local room = Round.Whole(Price.Limit(settlement, resource) - settlement.stock[resource])
  local high = math.min(quantity, room)
  if treasury <= 0 or high <= 0 then return 0, 0 end
  if Price.Total(settlement, resource, high) > treasury then
    local low = 0
    while high - low > 1 do
      local middle = math.floor((low + high) / 2)
      if Price.Total(settlement, resource, middle) > treasury then
        high = middle
      else
        low = middle
      end
    end
    high = low
  end
  local total = Round.Whole(Price.Total(settlement, resource, high))
  if total <= 0 then return 0, 0 end
  return high, total
end
