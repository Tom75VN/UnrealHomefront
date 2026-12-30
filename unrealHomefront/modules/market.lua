local UH = UnrealHomefront
local Sale, Money = UH.Sale, UH.Money

-- Settlements in game: where the player is, what each one buys, and the sale.
local Market = {}
UH.Market = Market

-- The settlements where the character may trade, by name. GDD 10: its faction's.
function Market.List()
  local core = UH.Core()
  local faction = core and core.Faction()
  local list = {}
  for id, town in pairs(UH.World.settlements) do
    if town.faction == faction then list[#list + 1] = id end
  end
  table.sort(list, function(a, b)
    local one, two = UH.World.settlements[a].name, UH.World.settlements[b].name
    if one ~= two then return one < two end
    return a < b
  end)
  return list
end

-- A point of a map in yards, along both axes of its continent.
local function Yards(map, x, y)
  return map[2] - x / 100 * map[4], map[3] - y / 100 * map[5]
end
Market.Yards = Yards

-- Where the character is when the client does not know its zone (Core.ContinentPosition):
-- the map of its continent, x and y in percent, or nil.
local function Ground(core)
  local continent, x, y = core.ContinentPosition()
  return UH.Continents[continent or 0], x, y
end

-- The settlement of its faction the character stands in, or nil.
function Market.Here()
  local core = UH.Core()
  if not core then return nil end
  local key, x, y = core.Position()
  local ground, west, north
  if not key then
    ground, x, y = Ground(core)
    if not ground then return nil end
    west, north = Yards(ground, x, y)
  end
  local faction = core.Faction()
  for id, town in pairs(UH.World.settlements) do
    if town.faction == faction then
      local map = UH.Maps[town.map]
      if ground and map and map[1] == ground[1] then
        x, y = (map[2] - west) / map[4] * 100, (map[3] - north) / map[5] * 100
        if Sale.Inside(town, x, y) then return id end
      elseif key and Sale.Inside(town, x, y) and core.MapKey(town.map) == key then
        return id
      end
    end
  end
  return nil
end

-- The settlement of its faction in the zone of the character, or else the nearest in a
-- straight line on the same continent. With several in the zone, the nearest of them.
-- nil when its place is unknown, as in an instance.
function Market.Nearest()
  local core = UH.Core()
  local key, x, y
  if core then key, x, y = core.Position() end
  local here
  for name, map in pairs(key and UH.Maps or {}) do
    if core.MapKey(name) == key then here = map end
  end
  if core and not key then here, x, y = Ground(core) end
  if not here then return nil end
  local west, north = Yards(here, x, y)
  local nearest, least, inZone
  for _, id in ipairs(Market.List()) do
    local town = UH.World.settlements[id]
    local map = UH.Maps[town.map]
    if map and map[1] == here[1] then
      local townWest, townNorth = Yards(map, town.x, town.y)
      local distance = (townWest - west) ^ 2 + (townNorth - north) ^ 2
      local same = map == here
      if not least or same and not inZone or same == inZone and distance < least then
        nearest, least, inZone = id, distance, same
      end
    end
  end
  return nearest
end

-- A settlement now, to look at only, or nil while loading. While its Mint strikes, a
-- copy whose treasury holds only what is struck; one copy per state, as some callers
-- keep what they worked out from it.
local striking = {}
function Market.State(id)
  local state = UH.Network.State(id)
  local settlement = state and state.settlement
  if not settlement then return nil end
  local unstruck = Money.Unstruck(settlement, UH.Network.Now())
  if unstruck == 0 then return settlement end
  local view = striking[id]
  if not view or view.of ~= settlement then
    view = { of = settlement, copy = UH.Settlement.Copy(settlement) }
    striking[id] = view
  end
  view.copy.treasury = settlement.treasury - unstruck
  return view.copy
end

-- Where its population is heading (GDD 7): "up", "full" (no home left), "down" or
-- "still".
function Market.Trend(settlement)
  local S = UH.Settings.settlement
  local happiness = UH.Settlement.Happiness(settlement)
  if happiness > S.stableHappinessPercent then return settlement.population < settlement.housing and "up" or "full" end
  if happiness < S.stableHappinessPercent and settlement.population > S.start.population then return "down" end
  return "still"
end

-- The part of its next inhabitant already there, 0 to 1: only whole ones are counted.
function Market.Next(settlement)
  return math.max(0, settlement.population - UH.Round.Whole(settlement.population))
end

-- The kinds of private business that work there during the hour that ends then.
local function Active(id, hour)
  local active = {}
  for _, business in pairs(UH.Network.State(id).businesses) do
    if (hour - 1) * 3600 < business.paidUntil then active[business.kind] = true end
  end
  return active
end

-- What the public forge and workshop are doing: { left = seconds until the next
-- batch, share = the part of the hour gone, forge, workshop = { amount, or 0 with why
-- and lacking (Settlement.Idle), stock and wait } }, if nobody sells anything meanwhile. nil
-- while loading. The settlement is only computed at each full hour: stock is its product
-- shown in between, what is there plus one more at a time. What the inhabitants use and what
-- becomes homes leave it at the full hour only, or a sale would not show; but near its limit
-- there is room for all that is made. wait: about how many seconds until the Iron and Wood there
-- are used, nil when they give nothing more or the stock is full. To be shown only: prices and
-- sales follow Market.State.
local batch = {}
function Market.Production(id)
  local settlement = Market.State(id)
  if not settlement then return nil end
  if batch.settlement ~= settlement then
    batch = { settlement = settlement }
    local hour = settlement.hour + 1
    local active = Active(id, hour)
    local later = UH.Settlement.Advance(settlement, hour, active)
    for _, kind in ipairs(UH.Settlement.PUBLIC) do
      local product = UH.Settlement.PRODUCT[kind]
      local one = { amount = later.made[product], made = later.made[product] }
      one.later = math.min(settlement.stock[product] + one.made, UH.Price.Limit(settlement, product))
      one.last = math.floor(one.later + UH.Settlement.Possible(later, kind, active))
      one.full = UH.Price.Limit(later, product) - later.stock[product] < 1
      if one.amount < 0.05 then
        one.amount = 0
        one.why, one.lacking = UH.Settlement.Idle(later, kind, active)
      elseif not one.full and one.last > one.later then
        one.hours = UH.Settlement.Hours(later, kind, active, one.last - one.later)
      end
      batch[kind] = one
    end
  end
  batch.left = math.max(0, math.min(3600, (settlement.hour + 1) * 3600 - UH.Network.Now()))
  batch.share = 1 - batch.left / 3600
  for _, kind in ipairs(UH.Settlement.PUBLIC) do
    local one = batch[kind]
    one.stock = math.max(0, one.later - one.made * batch.left / 3600)
    one.wait = nil
    if one.hours then one.wait = batch.left + one.hours * 3600
    elseif not one.full and one.amount > 0 and one.last > one.stock then one.wait = (one.last - one.stock) / one.amount * 3600 end
  end
  return batch
end

-- Seconds until its next inhabitant if nobody sells anything meanwhile, or nil when
-- none comes within three days. Looked for once per state of the settlement.
local AHEAD = 72
local arrival = {}
function Market.Arrival(id)
  local settlement = Market.State(id)
  if not settlement or Market.Trend(settlement) ~= "up" then return nil end
  if arrival.settlement ~= settlement then
    arrival.settlement, arrival.hour = settlement, nil
    local people, later = UH.Round.Whole(settlement.population), settlement
    for hour = settlement.hour + 1, settlement.hour + AHEAD do
      later = UH.Settlement.Advance(later, hour, Active(id, hour))
      if UH.Round.Whole(later.population) > people then
        arrival.hour = hour
        break
      end
    end
  end
  return arrival.hour and math.max(0, arrival.hour * 3600 - UH.Network.Now())
end

-- What its population needs to grow (GDD 7). days: the stock of Food and of Tools
-- must be above it. For each, the days held and the whole units still missing, 0 when
-- there is enough. homes: nil while a home is free, otherwise the Materials missing
-- to build the next one, 0 when it is about to be built.
function Market.Growth(settlement)
  local S, Price = UH.Settings.settlement, UH.Price
  local growth = { days = S.fullHappinessDays * S.stableHappinessPercent / 100, stocks = {} }
  for index, resource in ipairs({ "Food", "Tools" }) do
    local short = Price.Need(settlement, resource) * growth.days - settlement.stock[resource]
    growth.stocks[index] = { resource = resource, days = UH.Settlement.Days(settlement, resource),
      missing = short >= 0 and math.floor(short) + 1 or 0 }
  end
  if settlement.population >= settlement.housing then
    growth.homes = math.max(0, math.ceil(S.materialsPerPlace - settlement.stock.Materials))
  end
  return growth
end

-- What a player can sell it so that it grows: { resource, amount }, or an empty list.
function Market.Lacking(settlement)
  local growth, list = Market.Growth(settlement), {}
  local function Add(resource, amount)
    if amount > 0 then list[#list + 1] = { resource = resource, amount = amount } end
  end
  for _, stock in ipairs(growth.stocks) do Add(stock.resource, stock.missing) end
  Add("Materials", growth.homes or 0)
  return list
end

-- What a player can sell it for 100 % happiness, the one that runs out first, first:
-- { resource, amount }, or an empty list.
function Market.LackingForHappiness(settlement)
  local list, Days = {}, UH.Settlement.Days
  local first, second = "Food", "Tools"
  if Days(settlement, first) > Days(settlement, second) then first, second = second, first end
  for _, resource in ipairs({ first, second }) do
    local full = UH.Price.Need(settlement, resource) * UH.Settings.settlement.fullHappinessDays
    local amount = math.floor(full - settlement.stock[resource])
    if amount > 0 then list[#list + 1] = { resource = resource, amount = amount } end
  end
  return list
end

-- What the character can sell there: what it carries, or for Materials and
-- Tools what its own workshop or forge of that settlement holds. nil when it
-- is not known.
function Market.Held(id, resource, stock)
  local maker = UH.Business.MAKER[resource]
  if not maker then return (UH.Purse.Get(resource)) end
  local carried = not stock and UH.Purse.Get(resource) or 0
  if carried >= 1 then return carried end
  local own = UH.Owner.Get(id, maker)
  -- What is set aside for a transport is not there to be sold.
  if own then return UH.Trade.Free(UH.Network.State(id), own.business.author, resource, own.business.stock[resource]), true end
  return nil
end

-- What the character would receive for up to quantity (rules/sale.lua), or nil
-- and why, "loading" included.
function Market.Quote(id, resource, quantity, stock)
  local settlement = Market.State(id)
  if not settlement or not UH.Character() then return nil, "loading" end
  return Sale.Quote(settlement, resource, math.min(quantity, Market.Held(id, resource, stock) or 0),
    Money.Day(UH.Network.Now()), UH.Purse.TaxOwed())
end

-- Whether the settlement would buy any of what the character can sell there now.
function Market.Buys(id, resource, stock)
  return Market.Quote(id, resource, UH.Settings.ledger.maxUnits, stock) ~= nil
end

-- Sells exactly the quote the player confirmed. Returns the quote, or nil and why:
-- a reason of Market.Quote or Network.Act, "away" (not in this settlement) or
-- "changed" (another sale came first). Nothing is taken then. business: "forge" or
-- "workshop" when the Iron or Wood is for that public installation alone, or nil.
function Market.Sell(id, resource, shown, business, stock)
  if Market.Here() ~= id then return nil, "away" end
  local quote, reason = Market.Quote(id, resource, shown.quantity, stock)
  if not quote then return nil, reason end
  if quote.quantity ~= shown.quantity or quote.net ~= shown.net then return nil, "changed" end
  local product = UH.Business.MAKER[resource]
  local made = select(2, Market.Held(id, resource, stock))   -- out of the business, not of what is carried
  local recorded
  recorded, reason = UH.Network.Act({ kind = business and "W" or product and not made and "R" or "S", place = id, business = business, resource = resource,
    quantity = quote.quantity, total = quote.total })
  if not recorded then return nil, reason end
  -- A product of the business leaves its stock with the recorded line itself.
  if not made then
    local held = UH.Purse.Get(resource)
    if not UH.Purse.Spend(resource, quote.quantity) then return nil, "changed" end
    if not product then UH.Score.Sold(resource, quote.quantity, held) end
  end
  UH.Purse.Gain("Crowns", quote.net, UH.L("FROM_SALE"))
  UH.Purse.OweTax(quote.carry)
  UH.Guide.Sold()
  UH.Sound.Play("coins")
  return quote
end
