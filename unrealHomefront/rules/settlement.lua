local UH = UnrealHomefront
local S = UH.Settings
local Round, Money, Price, Tavern = UH.Round, UH.Money, UH.Price, UH.Tavern

-- settlement.hour is the last computed hour, counted since the epoch in UTC.
-- settlement.zone, the potentials of its zone, only changes prices and never moves.
local Settlement = {}
UH.Settlement = Settlement

local STOCKS = { "Food", "Tools", "Materials", "Iron", "Wood", "Supplies" }
local CONSUMED = { "Food", "Tools", "Materials" }   -- by the inhabitants, every hour

-- The public installations, and what can be sold to one of them alone. That part
-- stays in the stock of the settlement, so prices and limits do not change:
-- settlement.reserved[kind][resource] tells how much of stock[resource] it is.
local PUBLIC, RAW = { "forge", "workshop" }, { "Iron", "Wood" }
local OTHER = { forge = "workshop", workshop = "forge" }
Settlement.PUBLIC, Settlement.RAW = PUBLIC, RAW
Settlement.PRODUCT = { forge = "Tools", workshop = "Materials" }

function Settlement.CanReserve(kind, resource)
  return Settlement.PRODUCT[kind] ~= nil and (resource == "Iron" or resource == "Wood")
end

function Settlement.New(hour, zone)
  local start = S.settlement.start
  local settlement = {
    hour = hour,
    zone = zone,
    population = start.population,
    housing = start.housing,
    treasury = start.treasury,
    mintDay = 0,
    minted = 0,
    stock = {},
    reserved = {},
    tavern = Tavern.New(),
  }
  for _, kind in ipairs(PUBLIC) do settlement.reserved[kind] = { Iron = 0, Wood = 0 } end
  for _, resource in ipairs(STOCKS) do
    settlement.stock[resource] = Round.Step(Price.Need(settlement, resource) * start.stockDays[resource])
  end
  return settlement
end

function Settlement.Copy(settlement)
  local copy = {}
  for key, value in pairs(settlement) do copy[key] = value end
  copy.stock = {}
  for resource, value in pairs(settlement.stock) do copy.stock[resource] = value end
  if settlement.reserved then   -- a business has none, nor a Tavern
    local tavern = settlement.tavern
    copy.tavern = { food = tavern.food, size = tavern.size, ends = tavern.ends, late = tavern.late }
    copy.reserved = {}
    for kind, own in pairs(settlement.reserved) do copy.reserved[kind] = { Iron = own.Iron, Wood = own.Wood } end
  end
  return copy
end

-- Days of need held in stock.
function Settlement.Days(settlement, resource)
  return settlement.stock[resource] / Price.Need(settlement, resource)
end

-- 0 to 100: the lower of the Food and Tools stocks, never an average.
function Settlement.Happiness(settlement)
  local full = S.settlement.fullHappinessDays
  local days = math.min(Settlement.Days(settlement, "Food"), Settlement.Days(settlement, "Tools"), full)
  return days * 100 / full
end

local function consume(settlement)
  local stock = settlement.stock
  for _, resource in ipairs(CONSUMED) do
    stock[resource] = math.max(0, stock[resource] - Round.Step(Price.Need(settlement, resource) / 24))
  end
end

-- Units the public installation still wants: up to the buying limit, or a few
-- days of need while a private business of the same type is active.
local function missing(settlement, kind, active)
  local product = Settlement.PRODUCT[kind]
  local target = Price.Limit(settlement, product)
  if active[kind] then target = Price.Need(settlement, product) * S.production.publicRelayDays end
  return target - settlement.stock[product]
end

-- What an installation may take: everything but what is set aside for the other.
local function usable(settlement, kind, resource)
  return settlement.stock[resource] - settlement.reserved[OTHER[kind]][resource]
end

-- One hour of one installation. Its own part is used first.
local function make(settlement, kind, active, capacity)
  local P, stock, own = S.production, settlement.stock, settlement.reserved[kind]
  local product = Settlement.PRODUCT[kind]
  local view = { Supplies = stock.Supplies, [product] = stock[product] }
  for _, resource in ipairs(RAW) do view[resource] = usable(settlement, kind, resource) end
  local crafts = UH.Craft(view, product, P.publicOutput, missing(settlement, kind, active), capacity)
  for _, resource in ipairs(RAW) do
    stock[resource] = view[resource] + settlement.reserved[OTHER[kind]][resource]
    own[resource] = math.max(0, own[resource] - crafts * (resource == "Iron" and P.ironPerCraft or P.woodPerCraft))
  end
  settlement.made[product] = settlement.made[product] + view[product] - stock[product]
  stock.Supplies, stock[product] = view.Supplies, view[product]
end

-- Units an installation can make out of the Iron and Wood there, however long it needs.
-- The other one works at the same time: what it still wants is left to it, up to half of
-- the common stock. Only to be shown.
function Settlement.Possible(settlement, kind, active)
  local P, product, other = S.production, Settlement.PRODUCT[kind], OTHER[kind]
  local view = { Supplies = settlement.stock.Supplies, [product] = 0 }
  local crafts = math.max(0, missing(settlement, other, active or {})) / P.publicOutput
  for _, resource in ipairs(RAW) do
    local own, theirs = settlement.reserved[kind][resource], settlement.reserved[other][resource]
    local common = settlement.stock[resource] - own - theirs
    local wanted = math.max(0, crafts * (resource == "Iron" and P.ironPerCraft or P.woodPerCraft) - theirs)
    view[resource] = own + math.max(common / 2, common - wanted)
  end
  local enough = view.Iron + view.Wood
  UH.Craft(view, product, P.publicOutput, enough * P.publicOutput, enough)
  return view[product]
end

-- Hours an installation needs to make units with enough Iron and Wood: at full pace up to
-- the stock it wants, then only what the settlement uses. Only to be shown.
function Settlement.Hours(settlement, kind, active, units)
  local product = Settlement.PRODUCT[kind]
  local room = math.max(0, missing(settlement, kind, active or {}))
  local function pace(stock, hours)
    local trial = Settlement.Copy(settlement)
    trial.stock[product] = stock
    for _, resource in ipairs(RAW) do trial.stock[resource] = trial.stock[resource] + Price.Limit(settlement, resource) end
    return Settlement.Advance(trial, trial.hour + hours, active).made[product]
  end
  -- The second hour also has what the settlement wants more as it grows.
  local full, steady = pace(0, 1), pace(settlement.stock[product] + room, 2)
  if steady <= 0 then return nil end
  if full <= steady then return units / steady end
  local filling = math.min(units / full, room / (full - steady))
  return filling + (units - filling * full) / steady
end

-- The public workshop and forge work at the same time, each at its own pace. Short of
-- common Iron or Wood, the product furthest from its limit is served first.
local function produce(settlement, active)
  local P, stock = S.production, settlement.stock
  local capacity = Price.Need(settlement, "Iron") / P.ironPerCraft * P.publicMaxPercent / 100 / 24
  local first = "forge"
  if stock.Materials / Price.Limit(settlement, "Materials") < stock.Tools / Price.Limit(settlement, "Tools") then first = "workshop" end
  settlement.made = { Tools = 0, Materials = 0 }   -- in this hour, only to be shown
  make(settlement, first, active, capacity)
  make(settlement, OTHER[first], active, capacity)
end

-- Why an installation made nothing in the last hour: "full", "private" (a private
-- business makes enough), or "raw" and the resources it lacks.
function Settlement.Idle(settlement, kind, active)
  local enough = active and active[kind] and "private" or "full"
  if missing(settlement, kind, active or {}) <= 0 then return enough end
  local lacking = {}
  for _, resource in ipairs(RAW) do
    if usable(settlement, kind, resource) < 1 then lacking[#lacking + 1] = resource end
  end
  if lacking[1] then return "raw", lacking end
  return enough   -- it was, until houses were built at the end of the hour
end

-- All the Materials left after the upkeep of the hour become permanent places: a
-- reserve kept here would stop the growth, and a lack of Materials destroys nothing.
local function build(settlement)
  local stock, cost = settlement.stock, S.settlement.materialsPerPlace
  local wanted = settlement.population * (100 + S.settlement.freeHousingPercent) / 100 - settlement.housing
  local places = Round.StepDown(math.max(0, math.min(wanted, stock.Materials / cost)))
  settlement.housing = settlement.housing + places
  stock.Materials = stock.Materials - places * cost
end

-- times: how many times faster it grows.
local function populate(settlement, times)
  local stable = S.settlement.stableHappinessPercent
  local happiness = Settlement.Happiness(settlement)
  local people = settlement.population
  if happiness >= stable then
    local daily = times * S.settlement.growthPercent * (happiness - stable) / (100 - stable)
    people = math.min(people + Round.Step(people * daily / 100 / 24), math.max(settlement.housing, people))
  else
    local daily = S.settlement.declinePercent * (stable - happiness) / stable
    people = math.max(people - Round.Step(people * daily / 100 / 24), S.settlement.start.population)
  end
  settlement.population = people
end

local function step(settlement, active)
  settlement.hour = settlement.hour + 1
  consume(settlement)
  produce(settlement, active)
  build(settlement)
  populate(settlement, Tavern.Grow(settlement))
  Tavern.Close(settlement)
  local added = Money.Injection(settlement.treasury, settlement.population, settlement.hour % 24)
  settlement.treasury = settlement.treasury + added
  settlement.injected = (settlement.injected or 0) + added   -- only read by Ledger.Crowns
end

-- Returns the settlement as it is at the given hour; the one received is not
-- changed. active.forge and active.workshop tell whether a private business of
-- that type is active, and hold for the whole span: a caller cuts the span where
-- a sale or an activity change happens.
function Settlement.Advance(settlement, hour, active)
  local result = Settlement.Copy(settlement)
  active = active or {}
  while result.hour < hour do step(result, active) end
  return result
end
