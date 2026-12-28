local UH = UnrealHomefront
local S = UH.Settings
local Round, Money, Price = UH.Round, UH.Money, UH.Price
local Copy, Security = UH.Settlement.Copy, UH.Security

-- A licence (mine, farm, forest) belongs to a zone; a workshop or a forge
-- belongs to a settlement. business.place is the id of that zone or settlement.
-- business.hour is the last computed hour, business.paidUntil an epoch. business.since, its
-- purchase, is only for Business.During: an old state does not keep it.
-- owners is the number of licences of the same type and faction in the zone.
local Business = {}
UH.Business = Business

local PRODUCT = { forge = "Tools", workshop = "Materials" }
Business.PRODUCT = PRODUCT
-- Which business makes a product.
Business.MAKER = { Tools = "forge", Materials = "workshop" }
-- What a workshop or a forge works with: its owner may order it or bring its own.
local USED = { Iron = true, Wood = true, Supplies = true }
Business.USED = USED
local WEEK = S.business.upkeepDays * 86400
local GRACE = S.business.graceDays * 86400

function Business.IsLicence(kind)
  return PRODUCT[kind] == nil
end

-- Buying -----------------------------------------------------------------------

-- owners: licences already there, before this purchase.
function Business.PurchasePrice(kind, owners)
  local percent = 100
  if Business.IsLicence(kind) then percent = percent + S.business.pricePercentPerOwner * owners end
  return Round.Whole(S.business.price[kind] * percent / 100)
end

-- The lowest price of a first business, whatever its type.
function Business.Cheapest()
  local lowest
  for kind in pairs(S.business.price) do
    local price = Business.PurchasePrice(kind, 0)
    if not lowest or price < lowest then lowest = price end
  end
  return lowest
end

-- owned lists the businesses of the character. sameFaction tells whether the
-- settlement is of its faction or, for a licence, whether its faction has a
-- settlement in the zone (GDD 6). Returns true, or false and the reason.
function Business.CanBuy(owned, kind, place, sameFaction)
  if not sameFaction then return false, Business.IsLicence(kind) and "unsettled" or "faction" end
  for _, business in ipairs(owned) do
    if business.kind == kind and business.place == place then return false, "owned" end
  end
  return true
end

function Business.New(kind, place, now)
  local business = { kind = kind, place = place, hour = math.floor(now / 3600), since = now, paidUntil = now + WEEK, stock = {} }
  if Business.IsLicence(kind) then
    for resource in pairs(S.business.licence.perDay[kind]) do business.stock[resource] = 0 end
  else
    business.stock = { Iron = 0, Wood = 0, Supplies = 0, [PRODUCT[kind]] = 0 }
  end
  return business
end

-- Upkeep -----------------------------------------------------------------------

-- Price of one week for one business, by its type and by how many the character
-- owns in all, every type together.
function Business.Upkeep(kind, count)
  local B = S.business
  return Round.Whole(B.upkeep * (100 + B.upkeepPercentPerOther * (count - 1)) * B.upkeepPercent[kind] / 10000)
end

-- "active", "late" (kept, but stopped) or "lost" with its stock.
function Business.State(business, now)
  if now < business.paidUntil then return "active" end
  if now < business.paidUntil + GRACE then return "late" end
  return "lost"
end

-- The next week can be paid at any time, never the one after it.
function Business.CanPay(business, now)
  return Business.State(business, now) ~= "lost" and business.paidUntil - now <= WEEK
end

-- The due date never moves: a late week is paid in full and covers what is left
-- of it. Call Advance up to now first, or the late hours would count as worked.
-- Returns the business paid; the one received is not changed.
function Business.Pay(business)
  local result = Copy(business)
  result.paidUntil = result.paidUntil + WEEK
  return result
end

-- Stock and production -----------------------------------------------------------

-- Units a licence makes per day, resource by resource, shared above the cap of
-- the zone. zone holds the potential of each resource in percent, 100 in total
-- (GDD 4): Gold and Iron of a mine each have their own. owners includes this licence.
-- security: the level of the zone for its faction (rules/security.lua), or nil.
function Business.DailyOutput(kind, zone, owners, security)
  local L, output = S.business.licence, {}
  for resource, amount in pairs(L.perDay[kind]) do
    output[resource] = Security.Output(amount * zone[resource] / L.potentialPercent * math.min(1, L.zoneCap / owners), security or 0)
  end
  return output
end

-- Most units of a resource the business may hold. The limit of a licence comes
-- from its full production, so that a new neighbour does not lower it. The security
-- of the zone does not raise it (GDD 4).
function Business.Limit(kind, resource, zone)
  if Business.IsLicence(kind) then
    return Business.DailyOutput(kind, zone, 1)[resource] * S.business.licence.stockDays
  end
  local P = S.production
  local crafts = P.privateMaxPerDay / P.privateOutput
  if resource == "Iron" then return crafts * P.ironPerCraft * P.privateStockDays end
  if resource == "Wood" then return crafts * P.woodPerCraft * P.privateStockDays end
  if resource == "Supplies" then return crafts / P.craftsPerSupply * P.privateSupplyDays end
  return P.privateMaxPerDay * P.privateStockDays
end

-- Whole units that still fit.
function Business.Room(business, resource, zone)
  return math.max(0, Round.Whole(Business.Limit(business.kind, resource, zone) - business.stock[resource]))
end

-- An owner puts its own Iron, Wood or Supplies in its workshop or forge, and pays the tax
-- of a sale at the public price. The exact value is taxed, without rounding it
-- first: Iron put in one by one would otherwise be free of tax.
-- Returns the quantity that fits, the tax and the new tax carry. The caller
-- refuses the deposit when the owner cannot pay the tax.
function Business.QuoteDeposit(business, settlement, resource, quantity, carry)
  if Business.IsLicence(business.kind) or not USED[resource] then
    return 0, 0, carry or 0
  end
  local fits = math.min(quantity, Business.Room(business, resource))
  if fits <= 0 then return 0, 0, carry or 0 end
  local tax, newCarry = Money.Tax(Round.Step(Price.Total(settlement, resource, fits)), carry)
  return fits, tax, newCarry
end

-- share: the part of an hour worked, 1 for the hours that every player counts.
local function extract(business, zone, owners, security, share)
  local stock = business.stock
  for resource, amount in pairs(Business.DailyOutput(business.kind, zone, owners, security)) do
    local limit = Business.Limit(business.kind, resource, zone)
    if stock[resource] < limit then
      stock[resource] = math.min(Round.StepDown(limit), stock[resource] + Round.StepDown(amount / 24 * share))
    end
  end
end

local function transform(business, share)
  local P, product = S.production, PRODUCT[business.kind]
  local room = Business.Limit(business.kind, product) - business.stock[product]
  UH.Craft(business.stock, product, P.privateOutput, room, P.privateMaxPerDay / P.privateOutput / 24 * share)
end

-- Returns the business as it is at the given hour; the one received is not
-- changed. An hour is worked when its beginning is paid for. zone and
-- owners are for licences and hold for the whole span: a caller cuts the span
-- where they change. security is that of the first hour.
function Business.Advance(business, hour, zone, owners, security)
  local result = Copy(business)
  security = security or 0
  while result.hour < hour do
    if result.hour * 3600 < result.paidUntil then
      if Business.IsLicence(result.kind) then
        extract(result, zone, owners, security, 1)
      else
        transform(result, 1)
      end
    end
    result.hour, security = result.hour + 1, Security.Fade(security)
  end
  return result
end

-- Units a workshop or a forge makes per hour at this moment, while it has what it needs: more
-- with Supplies, and in the hour of its purchase, when it catches up (Business.During).
function Business.Pace(business)
  local P = S.production
  local start = math.max(0, (business.since or 0) / 3600 - business.hour)
  local pace = P.privateMaxPerDay / 24 * (business.stock.Supplies > 0 and 1 + P.supplyBonusPercent / 100 or 1)
  return start < 1 and pace / (1 - start) or pace
end

-- The business during its hour, share of which is gone: a copy for its owner and its buyers,
-- never for the ledger, where only whole hours count. It never holds more than the end of
-- the hour will give; what was taken of it meanwhile leaves the ledger short until then.
-- Bought during that hour, it starts empty and catches up by its end.
function Business.During(business, share, zone, owners, security)
  local result = Copy(business)
  local start = math.max(0, result.since / 3600 - result.hour)
  share = start < 1 and math.max(0, share - start) / (1 - start) or 0
  if result.hour * 3600 < result.paidUntil then
    if Business.IsLicence(result.kind) then
      extract(result, zone, owners, security or 0, share)
    else
      transform(result, share)
    end
  end
  for resource, amount in pairs(result.stock) do result.stock[resource] = math.max(0, amount) end
  return result
end
