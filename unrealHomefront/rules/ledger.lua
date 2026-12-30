local UH = UnrealHomefront
local S = UH.Settings
local L = S.ledger
local Round, Money, Price, Settlement, Business = UH.Round, UH.Money, UH.Price, UH.Settlement, UH.Business
local Trade, Security, Tavern, Patron = UH.Trade, UH.Security, UH.Tavern, UH.Patron

-- The actions shared between players, and the state every player computes from
-- them (UnrealHomefront-reseau.md).
--
-- ledger.day is a UTC day number. ledger.places[id] holds what the place was at
-- 00:00 that day (settlement, businesses, deals of rules/trade.lua) and every
-- action known since (lines). ledger.hours[hour] gathers the same lines by hour,
-- with the sum of their hashes, and ledger.list the old states (Entities).
-- Two ledgers of the same day with the same content give the same state; merging
-- keeps the union of the lines and the better of two old states, so neither the
-- order nor the repetition of the messages matters.
--
-- world.settlements[id] = { faction, opening = UTC day, zone = potentials of its zone }
-- world.zones[id] = { Gold, Iron, Food, Wood = potential in percent, 100 in total }
-- Both come from data/world.lua; opening is fixed at the release that opens it.
-- world.from = moment of the opening, or nil: the actions before it, made to try the addon,
-- and the old states, which hold nothing else until then, are never taken.
local Ledger = {}
UH.Ledger = Ledger

-- Lines ------------------------------------------------------------------------

-- A line has no number of its own: its whole text is its identity, so a repeated
-- line is always recognised and a forged one never replaces a true one.
local FIELDS = {
  S = { "resource", "quantity", "total" },     -- sale to the settlement, total before tax
  W = { "business", "resource", "quantity", "total" },  -- the same, for its public forge or workshop alone
  R = { "resource", "quantity", "total" },     -- the same, of Tools or Materials that were carried
  O = { "business", "faction" },               -- purchase of a business
  P = { "business" },                          -- one week of upkeep
  T = { "business", "resource", "quantity" },  -- owner takes its production
  D = { "business", "resource", "quantity" },  -- owner deposits in its workshop or forge
  I = { "units" },                             -- refugees brought to the settlement
  Y = { "quantity" },                          -- Food sold to its Tavern, at the only price it has
  U = { "business" },                          -- the owner gives its business up
}
for kind, fields in pairs(Trade.LINES) do FIELDS[kind] = fields end
local NUMBER = { stamp = true, quantity = true, total = true, units = true, price = true, reward = true,
  since = true, score = true, fortune = true }

-- "%d" would cut a number above 2^31 on Windows.
local function digits(value)
  return string.format("%.0f", value)
end

function Ledger.Text(line)
  local parts = { line.kind, line.author, digits(line.stamp), line.place }
  for _, field in ipairs(FIELDS[line.kind]) do
    parts[#parts + 1] = NUMBER[field] and digits(line[field]) or line[field]
  end
  return table.concat(parts, ",")
end

-- Returns the line, or nil when the text is not exactly the one Text writes.
function Ledger.Read(text)
  if type(text) ~= "string" or #text > 200 then return nil end
  local parts = {}
  for part in string.gmatch(text .. ",", "([^,]*),") do parts[#parts + 1] = part end
  local fields = FIELDS[parts[1]]
  if not fields or #parts ~= 4 + #fields then return nil end
  local line = { kind = parts[1], author = parts[2], stamp = parts[3], place = parts[4] }
  for index, field in ipairs(fields) do line[field] = parts[4 + index] end
  for field in pairs(NUMBER) do
    if line[field] then
      if not string.find(line[field], "^%d+$") or #line[field] > 10 then return nil end
      line[field] = tonumber(line[field])
    end
  end
  if line.author == "" or string.find(line.author, "[%c|]") then return nil end
  if line.owner and (line.owner == "" or string.find(line.owner, "[%c|]")) then return nil end
  if Ledger.Text(line) ~= text then return nil end
  return line
end

local function possible(world, line)
  local town, zone = world.settlements[line.place], world.zones[line.place]
  if line.quantity and (line.quantity < 1 or line.quantity > L.maxUnits) then return false end
  if Trade.LINES[line.kind] then return Trade.Possible(world, line) end
  if line.kind == "I" then return town ~= nil and line.units >= 1 and line.units <= S.refugees.carryLimit end
  if line.kind == "Y" then return town ~= nil and Tavern.Total(town, line.quantity) >= 1 end
  if line.kind == "S" or line.kind == "W" or line.kind == "R" then
    if not town or line.kind == "W" and not Settlement.CanReserve(line.business, line.resource) then return false end
    if line.kind == "R" and not Business.MAKER[line.resource] then return false end
    local base
    if line.resource == "Gold" then base = Money.GoldBase() else base = Price.Base(town, line.resource) end
    if not base then return false end
    local value = base * line.quantity / 100
    return line.total >= math.max(1, Round.Whole(value * S.price.limitPercent))
      and line.total <= Round.Whole(value * S.price.emptyPercent)
  end
  if Business.IsLicence(line.business) then
    if not zone or not S.business.licence.perDay[line.business] then return false end
  elseif not town then
    return false
  end
  if line.kind == "O" then
    if line.faction ~= "A" and line.faction ~= "H" then return false end
    return zone ~= nil and Business.IsLicence(line.business) or town ~= nil and line.faction == town.faction
  end
  if line.kind == "T" then
    return Business.IsLicence(line.business) and S.business.licence.perDay[line.business][line.resource] ~= nil
  end
  if line.kind == "D" then
    return not Business.IsLicence(line.business) and Business.USED[line.resource] ~= nil
  end
  return true
end

-- Order-free hash: the hashes of a set are added, so the order never matters.
local PRIME = 2147483647
local function hash(text)
  local value = 7
  for index = 1, #text do value = (value * 65599 + string.byte(text, index)) % PRIME end
  return value
end
Ledger.Hash = hash

-- Numbers in base 36, at most six characters for a hash, nothing for 0.
local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"
function Ledger.Short(value)
  local text = ""
  while value > 0 do
    local digit = value % 36
    text = string.sub(DIGITS, digit + 1, digit + 1) .. text
    value = math.floor(value / 36)
  end
  return text
end

-- The short name of an action its author denies. Two unlike hashes: with one, a
-- false action could be made to share the name of a true one.
function Ledger.Mark(text)
  local value = 7
  for index = 1, #text do value = (value * 48271 + string.byte(text, index)) % 2147483629 end
  return Ledger.Short(hash(text)) .. "." .. Ledger.Short(value)
end

-- Byte order. "<" on texts follows the language of the device, and two players
-- must sort alike.
local function less(a, b)
  for index = 1, math.min(#a, #b) do
    local one, two = string.byte(a, index), string.byte(b, index)
    if one ~= two then return one < two end
  end
  return #a < #b
end
Ledger.Less = less

local function before(a, b)
  if a.stamp ~= b.stamp then return a.stamp < b.stamp end
  return less(a.text, b.text)
end

-- Old states --------------------------------------------------------------------

local STOCKS = { "Food", "Tools", "Materials", "Iron", "Wood", "Supplies", "Gold" }

-- Written with whole numbers only; stocks, housing and population count 1/4096.
local function describe(entity)
  if entity.tag then return Trade.Describe(entity) end
  local parts
  if entity.kind then
    parts = { entity.kind, entity.author, entity.faction, digits(entity.paidUntil) }
  else
    parts = { digits(entity.population * 4096), digits(entity.housing * 4096), digits(entity.treasury) }
  end
  parts[#parts + 1] = digits(entity.count)
  for _, resource in ipairs(STOCKS) do
    if entity.stock[resource] then parts[#parts + 1] = digits(entity.stock[resource] * 4096) end
  end
  if entity.abandoned then parts[#parts + 1] = "1" end
  -- Left out while nothing is set aside and the Tavern has nothing, as in the states written before them.
  if entity.reserved then
    local tavern = Tavern.Write(entity.tavern)
    local own, some = {}, tavern ~= nil
    for _, kind in ipairs(Settlement.PUBLIC) do
      for _, resource in ipairs(Settlement.RAW) do
        local amount = entity.reserved[kind][resource]
        own[#own + 1], some = digits(amount * 4096), some or amount > 0
      end
    end
    if some then parts[#parts + 1] = table.concat(own, ",") end
    for _, value in ipairs(tavern or {}) do parts[#parts + 1] = digits(value) end
  end
  return table.concat(parts, ",")
end
Ledger.Describe = describe

local function units(business)
  local total = 0
  for _, amount in pairs(business.stock) do total = total + amount end
  return total
end

-- Which of two old states of the same thing everyone keeps. A settlement: the one
-- that counted the most actions. A business: the one paid for the longest, then the
-- one that counted the most actions, then one not given up, then the fullest. The fullest first would give
-- back what its owner took to whoever had not heard of it, and so to everyone.
local function better(a, b)
  if not b then return true end
  if a.tag then return Trade.Better(a, b, less) end
  if a.kind then
    if a.paidUntil ~= b.paidUntil then return a.paidUntil > b.paidUntil end
    if a.count ~= b.count then return a.count > b.count end
    if not a.abandoned ~= not b.abandoned then return not a.abandoned end
    local own, other = units(a), units(b)
    if own ~= other then return own > other end
  end
  if a.count ~= b.count then return a.count > b.count end
  return less(describe(b), describe(a))
end

-- The key of a business in its place.
function Ledger.Key(author, kind)
  return author .. "," .. kind
end

-- The most a settlement can have grown to since its opening, with the most refugees each day
-- and one party after the other.
local function largest(town, day)
  local V, days = S.tavern, math.max(0, day - town.opening)
  local start, rate = S.settlement.start.population, (1 + S.settlement.growthPercent / 2400) ^ 24
  local party = (1 + V.growthTimes * S.settlement.growthPercent / 2400) ^ V.partyHours * (1 + V.arrivePercent / 100)
  local parties = days > 0 and math.floor(days * 24 / (V.partyHours + V.restHours)) + 1 or 0
  local grown = rate ^ days
  return math.min(1e9, 1.01 * party ^ parties * (start * grown + S.refugees.townPerDay * rate * (grown - 1) / (rate - 1)))
end

-- The old state of that day written by Describe, for a settlement (key nil) or a
-- business, or nil when nobody can have it. An invented state that stays within
-- these bounds cannot be told from a true one.
function Ledger.ReadState(world, day, id, key, text)
  if world.from and day * 86400 <= world.from then return nil end
  local parts, numbers = {}, {}
  for part in string.gmatch(text .. ",", "([^,]*),") do parts[#parts + 1] = part end
  for index = key and 4 or 1, Trade.IsTag(parts[1]) and 0 or #parts do
    if not string.find(parts[index], "^%-?%d+$") or #parts[index] > 15 then return nil end
    numbers[#numbers + 1] = tonumber(parts[index])
  end
  local entity, stocks, most
  local town = world.settlements[id]
  if key and Trade.IsTag(parts[1]) then
    if not town and not world.zones[id] and id ~= Trade.RANK then return nil end
    entity = Trade.Read(day, parts, town and town.zone or world.zones[id])
    if not entity or key ~= Ledger.Key(entity.author, entity.tag) or describe(entity) ~= text
        or (entity.type == "score") ~= (id == Trade.RANK)
        or entity.type == "guard" and not world.zones[id] or entity.type == "gift" and not town then return nil end
    return entity
  end
  if key then
    local kind, author, faction = parts[1], parts[2], parts[3]
    if #numbers < 2 or key ~= Ledger.Key(author, kind) or author == "" or string.find(author, "[%c|]")
        or not possible(world, { kind = "O", business = kind, faction = faction, place = id }) then return nil end
    entity = Business.New(kind, id, 0)
    entity.author, entity.faction, entity.paidUntil, entity.count = author, faction, numbers[1], numbers[2]
    -- One week can be paid in advance; after the grace the business is lost.
    local ahead = entity.paidUntil - day * 86400
    if ahead <= -S.business.graceDays * 86400 or ahead > 2 * S.business.upkeepDays * 86400 then return nil end
    stocks = 2
  else
    if not town or #numbers < 4 then return nil end
    entity = Settlement.New(0, town.zone)
    entity.population, entity.housing = numbers[1] / 4096, numbers[2] / 4096
    entity.treasury, entity.count = numbers[3], numbers[4]
    most = largest(town, day)
    if entity.population < S.settlement.start.population or entity.population > most
        or entity.housing < S.settlement.start.housing
        or entity.housing > S.settlement.start.housing + most * (100 + S.settlement.freeHousingPercent) / 100 then return nil end
    stocks = 4
  end
  -- A wrong clock may date an action before the opening: nothing moves until then.
  entity.hour = (key and day or math.max(day, town.opening)) * 24
  if entity.count < 1 then return nil end
  local index = stocks
  for _, resource in ipairs(STOCKS) do
    if entity.stock[resource] then
      index = index + 1
      local amount = (numbers[index] or -1) / 4096
      if not key and amount < 0 then return nil end
      if key and amount > Business.Limit(entity.kind, resource, world.zones[id]) + 10 * L.maxUnits then return nil end
      entity.stock[resource] = amount
    end
  end
  if key and numbers[index + 1] then entity.abandoned = true end
  if not key and numbers[index + 1] then
    for _, kind in ipairs(Settlement.PUBLIC) do
      for _, resource in ipairs(Settlement.RAW) do
        index = index + 1
        local amount = (numbers[index] or -1) / 4096
        if amount < 0 then return nil end
        entity.reserved[kind][resource] = amount
      end
    end
    for _, resource in ipairs(Settlement.RAW) do
      if entity.reserved.forge[resource] + entity.reserved.workshop[resource] > entity.stock[resource] then return nil end
    end
    if numbers[index + 1] then
      entity.tavern = Tavern.Read(numbers[index + 1], numbers[index + 2] or -1, numbers[index + 3] or -1, numbers[index + 4] or -1,
        entity.hour, most)
      if not entity.tavern then return nil end
    end
  end
  if describe(entity) ~= text then return nil end
  return entity
end

-- A settlement where nobody did anything. After startDays without anyone nothing moves in it
-- any more, so starting later gives the same state.
local function untouched(world, place, day)
  local town = world.settlements[place]
  if not town then return nil end
  local first = math.max(town.opening, day - L.startDays)
  local settlement = Settlement.New(first * 24, town.zone)
  settlement.count = 0
  return Settlement.Advance(settlement, day * 24)
end

-- Denials -----------------------------------------------------------------------

-- What a player may deny: only what takes something from it (GDD 12). Never a
-- purchase, an upkeep or a deposit.
local TAKES = { T = true, Q = true, F = true, H = true, G = true, U = true }
function Ledger.Takes(line)
  return TAKES[line.kind] or line.kind == "S" and Business.MAKER[line.resource] ~= nil
end

-- ledger.denied[author][mark], set by rules/sync.lua. A denied action stays among
-- the lines, so that those who have not heard of the denial still have an equal
-- ledger and nobody sends it again and again; it only counts for nothing.
function Ledger.Denied(ledger, line)
  local marks = ledger.denied and ledger.denied[line.author]
  if not marks or not Ledger.Takes(line) then return false end
  line.mark = line.mark or Ledger.Mark(line.text)
  return marks[line.mark] ~= nil
end

-- Computing ---------------------------------------------------------------------

-- How many refugees this character may still settle there that UTC day. What it had with it
-- and what it finds in a day is never more, so an honest one is not held.
function Ledger.Welcome(state, author, day)
  local R, settled = S.refugees, state.settled
  return math.max(0, math.min(R.carryLimit + R.perDay - (settled[author .. "/" .. day] or 0), R.townPerDay - (settled[day] or 0)))
end

-- The homes were free for the one who brought them. Two players may have seen the same
-- ones: a few more people than homes are let in, so that nobody loses a refugee.
local function settle(state, line, hour)
  local town, day = state.settlement, Money.Day(line.stamp)
  if town.hour > hour then return end   -- dated before the opening
  local room = Round.Whole(town.housing + S.refugees.carryLimit - town.population)
  local units = math.max(0, math.min(line.units, Ledger.Welcome(state, line.author, day), room))
  local settled, key = state.settled, line.author .. "/" .. day
  town.population = town.population + units
  settled[key], settled[day] = (settled[key] or 0) + units, (settled[day] or 0) + units
end

local function apply(state, line, hour)
  local key = line.business and Ledger.Key(line.author, line.business)
  local business = key and state.businesses[key]
  local town = state.settlement
  -- Any action of the place: a private forge changes the settlement too.
  if town then town.count = town.count + 1 end
  if Trade.LINES[line.kind] then
    Trade.Apply(state, line)
  elseif line.kind == "I" then
    settle(state, line, hour)
  elseif line.kind == "Y" then
    local total = Tavern.Total(town, line.quantity)
    state.taxed, town.treasury = state.taxed + total, town.treasury - total
    Tavern.Receive(town, line.quantity, town.hour <= hour)
  elseif line.kind == "S" or line.kind == "W" or line.kind == "R" then
    state.taxed = state.taxed + line.total
    if line.resource == "Gold" then
      local created = Money.GoldCreated(line.total)
      state.gold = state.gold + created
      local day = Money.Day(line.stamp)
      if town.mintDay ~= day then town.mintDay, town.minted = day, 0 end
      town.minted = town.minted + line.quantity
      town.treasury = town.treasury + created - line.total
      Money.Strike(town, line.quantity, line.stamp, created - line.total)
    else
      town.stock[line.resource] = town.stock[line.resource] + line.quantity
      town.treasury = town.treasury - line.total
      if line.kind == "W" then
        local own = town.reserved[line.business]
        own[line.resource] = own[line.resource] + line.quantity
      end
      -- A product sold by its owner comes out of its workshop or forge; a carried one does not.
      local made = line.kind == "S" and Business.MAKER[line.resource]
      business = made and state.businesses[Ledger.Key(line.author, made)]
      if business then
        business.stock[line.resource] = business.stock[line.resource] - line.quantity
        business.count = business.count + 1
      end
    end
  elseif line.kind == "O" then
    if business and Business.State(business, line.stamp) ~= "lost" then return end
    local owners = 0
    for _, other in pairs(state.businesses) do
      if other.kind == line.business and other.faction == line.faction and Business.State(other, line.stamp) ~= "lost" then
        owners = owners + 1
      end
    end
    state.purchases = state.purchases + Business.PurchasePrice(line.business, owners)
    business = Business.New(line.business, line.place, line.stamp)
    business.hour = hour
    business.author, business.faction, business.count = line.author, line.faction, 1
    -- Bought back where it was given up: the weeks already paid still count, and the old state
    -- of one who heard of neither never wins.
    local gone = state.gone[key]
    if gone then
      business.paidUntil = math.max(business.paidUntil, gone.paidUntil)
      business.count, state.gone[key] = gone.count + 1, nil
    end
    state.businesses[key] = business
    Trade.Reset(state, line.author, line.business, line.stamp)
  elseif business and Business.State(business, line.stamp) ~= "lost" then
    -- Without its business, the line waits for the missing purchase or payment:
    -- everything is computed again when that one arrives.
    if line.kind == "P" then
      if not Business.CanPay(business, line.stamp) then return end
      business = Business.Pay(business)
      state.businesses[key] = business
      state.upkeep[#state.upkeep + 1] = line
    elseif line.kind == "U" then
      -- A carrier on its way keeps the business; it counts the line all the same, as a denied one.
      if not Trade.Carrying(state, line.author, line.business, line.stamp) then
        -- Kept aside, empty, until it would have been lost: else the old state of one who did
        -- not hear of this would bring it back.
        for resource in pairs(business.stock) do business.stock[resource] = 0 end
        business.abandoned = true
        state.businesses[key], state.gone[key] = nil, business
        Trade.Reset(state, line.author, line.business, line.stamp)
      end
    else
      if line.kind == "D" then
        state.taxed = state.taxed + Round.Step(Price.Total(town, line.resource, line.quantity))
      end
      local sign = line.kind == "D" and 1 or -1
      business.stock[line.resource] = business.stock[line.resource] + sign * line.quantity
    end
    business.count = business.count + 1
  end
end

-- A denied action changes nothing, but a business counts it all the same: the old state
-- of those who have not heard of the denial would else have counted one more, and win.
local function refuse(state, line)
  local kind = (line.kind == "T" or line.kind == "U") and line.business
    or line.kind == "S" and Business.MAKER[line.resource]
  local business = kind and state.businesses[Ledger.Key(line.author, kind)]
  if business and (line.kind == "S" or Business.State(business, line.stamp) ~= "lost") then business.count = business.count + 1 end
end

-- First hour, after this one, when a business stops working or is lost.
local function change(state, now, limit)
  for _, business in pairs(state.businesses) do
    local stop = math.ceil(business.paidUntil / 3600)
    local loss = math.ceil((business.paidUntil + S.business.graceDays * 86400) / 3600)
    if stop > now then limit = math.min(limit, stop) end
    if loss > now then limit = math.min(limit, loss) end
  end
  return limit
end

-- How many businesses of each type and faction there are.
local function sharing(businesses)
  local owners = {}
  for _, business in pairs(businesses) do
    local group = business.kind .. business.faction
    owners[group] = (owners[group] or 0) + 1
  end
  return owners
end

-- From one hour to another, with nothing new in between. A licence counts in the
-- sharing of its zone until it is lost, even late; only a paid workshop or
-- forge stops the public one.
local function advance(state, zone, now, hour)
  local active, owners = {}, sharing(state.businesses)
  for _, business in pairs(state.businesses) do
    if now * 3600 < business.paidUntil then active[business.kind] = true end
  end
  if state.settlement then state.settlement = Settlement.Advance(state.settlement, hour, active) end
  local security = {}
  for _, deal in pairs(state.deals) do
    if deal.type == "guard" then
      security[deal.author] = deal.level
      for _ = now + 1, hour do deal.level = Security.Fade(deal.level) end
    end
  end
  for key, business in pairs(state.businesses) do
    business = Business.Advance(business, hour, zone, owners[business.kind .. business.faction], security[business.faction])
    if Business.State(business, hour * 3600) == "lost" then business = nil end
    state.businesses[key] = business
  end
  for key, business in pairs(state.gone) do
    if Business.State(business, hour * 3600) == "lost" then state.gone[key] = nil end
  end
end

local function compute(ledger, world, place, hour, includeHour)
  local entry = ledger.places[place] or { businesses = {}, deals = {}, lines = {} }
  -- taxed, gold, gifts, purchases and upkeep are only for Ledger.Crowns.
  -- settled: the refugees of each UTC day, by character and in all (Ledger.Welcome).
  -- gone: the businesses given up, which nothing else looks at.
  local state = { businesses = {}, gone = {}, deals = {}, taxed = 0, gold = 0, gifts = 0, purchases = 0, upkeep = {}, settled = {} }
  state.settlement = entry.settlement and Settlement.Copy(entry.settlement) or untouched(world, place, ledger.day)
  if state.settlement then state.settlement.injected = 0 end
  for key, business in pairs(entry.businesses) do
    local group = business.abandoned and state.gone or state.businesses
    group[key] = Settlement.Copy(business)
  end
  for key, deal in pairs(entry.deals) do state.deals[key] = Trade.Copy(deal) end
  local lines, last = {}, includeHour and hour or hour - 1
  for _, line in pairs(entry.lines) do
    if line.hour <= last then lines[#lines + 1] = line end
  end
  table.sort(lines, before)
  local now, index = ledger.day * 24, 1
  while true do
    while lines[index] and lines[index].hour <= now do
      if Ledger.Denied(ledger, lines[index]) then refuse(state, lines[index]) else apply(state, lines[index], now) end
      index = index + 1
    end
    if now >= hour then break end
    local reached = change(state, now, lines[index] and math.min(hour, lines[index].hour) or hour)
    advance(state, world.zones[place], now, reached)
    now = reached
  end
  return state
end

-- The place at the given hour, actions of that hour included: { settlement,
-- businesses, deals }. It is a copy, to look at; only Add, Move and Merge change a ledger.
function Ledger.State(ledger, world, place, hour)
  return compute(ledger, world, place, hour, true)
end

-- The businesses of a state of Ledger.State when a share of its hour is gone. To look at only:
-- each player works it out alone, and nothing of it is saved or sent.
function Ledger.During(state, businesses, world, place, share)
  local owners, security, during = sharing(businesses), {}, {}
  for _, deal in pairs(state.deals) do
    if deal.type == "guard" then security[deal.author] = deal.level end
  end
  for key, business in pairs(businesses) do
    local group = business.kind .. business.faction
    during[key] = Business.During(business, share, world.zones[place], owners[group], security[business.faction])
  end
  return during
end

-- Crowns made and destroyed since the old state, in all these places (GDD 9):
-- { gold, injection, tax, purchases, upkeep, gifts }. The bonus of a capture is not there:
-- each player only knows its own. A week of upkeep is counted at its price for the
-- businesses the owner has now, which may differ a little from what it paid.
function Ledger.Crowns(states)
  local sum, taxed, owned = { gold = 0, injection = 0, purchases = 0, upkeep = 0, gifts = 0 }, 0, {}
  for _, state in ipairs(states) do
    sum.gold, sum.purchases, taxed = sum.gold + state.gold, sum.purchases + state.purchases, taxed + state.taxed
    sum.gifts = sum.gifts + state.gifts
    if state.settlement then sum.injection = sum.injection + state.settlement.injected end
    for _, business in pairs(state.businesses) do owned[business.author] = (owned[business.author] or 0) + 1 end
  end
  for _, state in ipairs(states) do
    for _, line in ipairs(state.upkeep) do
      sum.upkeep = sum.upkeep + Business.Upkeep(line.business, owned[line.author] or 1)
    end
  end
  sum.tax = Round.Whole(taxed * S.money.taxPercent / 100)
  return sum
end

-- The places where this character has, or had this week, a business.
function Ledger.PlacesOf(ledger, author)
  local list = {}
  for id, entry in pairs(ledger.places) do
    local found = false
    for _, business in pairs(entry.businesses) do found = found or business.author == author end
    for _, line in pairs(found and {} or entry.lines) do found = found or line.kind == "O" and line.author == author end
    if found then list[#list + 1] = id end
  end
  table.sort(list, less)
  return list
end

-- How many lines of this kind the character made that UTC day, everywhere.
function Ledger.Count(ledger, author, kind, day)
  local count = 0
  for _, entry in pairs(ledger.places) do
    if (entry.counts[author .. "/" .. day] or 0) > 0 then
      for _, line in pairs(entry.lines) do
        if line.kind == kind and line.author == author and Money.Day(line.stamp) == day then count = count + 1 end
      end
    end
  end
  return count
end

-- Changing ----------------------------------------------------------------------

-- Day of the old state to keep at that moment.
function Ledger.FirstDay(now)
  return Money.Day(now) - L.windowDays
end

function Ledger.New(now)
  return { day = Ledger.FirstDay(now), places = {}, hours = {} }
end

local function place(ledger, id)
  local entry = ledger.places[id]
  if not entry then
    entry = { businesses = {}, deals = {}, lines = {}, counts = {} }
    ledger.places[id] = entry
  end
  return entry
end

-- Lines of one character in one place that day.
local function counter(line)
  return line.author .. "/" .. Money.Day(line.stamp)
end

local function keep(ledger, entry, line)
  local name, hour = counter(line), ledger.hours[line.hour]
  if not hour then
    hour = { hash = 0, texts = {} }
    ledger.hours[line.hour] = hour
  end
  entry.lines[line.text], hour.texts[line.text] = line, line.hash
  entry.counts[name] = (entry.counts[name] or 0) + 1
  hour.hash = (hour.hash + line.hash) % PRIME
end

local function drop(ledger, entry, line)
  local name, hour = counter(line), ledger.hours[line.hour]
  entry.lines[line.text], hour.texts[line.text] = nil, nil
  entry.counts[name] = entry.counts[name] - 1
  hour.hash = (hour.hash - line.hash) % PRIME
end

-- Of the lines of a character for the rankings, one that is neither the latest nor the
-- highest says nothing more. They come every quarter of an hour: kept, those of twenty
-- players would fill the ledger in five days (Sync.MAX_LINES).
local function outdone(line, other)
  return before(line, other) and other.score >= line.score
end

-- Whether a line may enter, without adding it: the seller asks before being paid.
-- Returns true, or false and "invalid", "old", "early", "known" or "full"; and
-- the lines to remove: those it outdoes in the rankings, or the last one when the
-- character has too many that day. Keeping the first ones, whatever the order they
-- came in, leaves the same lines everywhere.
function Ledger.Check(ledger, world, line, now)
  if not possible(world, line) then return false, "invalid" end
  local day = Money.Day(line.stamp)
  if day < ledger.day or world.from and line.stamp < world.from then return false, "old" end
  if line.stamp > now + L.earlySeconds then return false, "early" end
  local entry = ledger.places[line.place]
  if not entry then return true end
  local text = Ledger.Text(line)
  if entry.lines[text] then return false, "known" end
  if line.kind == "K" then
    local own, gone = { stamp = line.stamp, score = line.score, text = text }, nil
    for _, other in pairs(entry.lines) do
      if other.kind == "K" and other.author == line.author then
        if outdone(own, other) then return false, "old" end
        if outdone(other, own) then
          gone = gone or {}
          gone[#gone + 1] = other.text
        end
      end
    end
    if gone then return true, nil, gone end
  end
  if (entry.counts[counter(line)] or 0) < L.maxLines then return true end
  local last
  for _, other in pairs(entry.lines) do
    if other.author == line.author and Money.Day(other.stamp) == day and (not last or before(last, other)) then last = other end
  end
  if before(last, { stamp = line.stamp, text = text }) then return false, "full" end
  return true, nil, { last.text }
end

-- Returns true when the line is new, and the texts of those it pushed out, or nil;
-- anything it pays is paid only then.
function Ledger.Add(ledger, world, line, now)
  local accepted, reason, removed = Ledger.Check(ledger, world, line, now)
  if not accepted then return false, reason end
  local entry = place(ledger, line.place)
  for _, text in ipairs(removed or {}) do drop(ledger, entry, entry.lines[text]) end
  line.text = Ledger.Text(line)
  line.hour, line.hash = math.floor(line.stamp / 3600), hash(line.text)
  keep(ledger, entry, line)
  return true, removed
end

-- Forgets an action, as if it had never been made.
function Ledger.Remove(ledger, line)
  local entry = ledger.places[line.place]
  if entry and entry.lines[line.text] then drop(ledger, entry, entry.lines[line.text]) end
end

-- Brings the old state to the day it should have now, and forgets the lines it
-- absorbs. Never goes back when the clock does.
function Ledger.Move(ledger, world, now)
  local day = Ledger.FirstDay(now)
  if day <= ledger.day then return end
  local moved, before = {}, ledger.places
  ledger.hours = {}
  for id, entry in pairs(before) do
    local state = compute(ledger, world, id, day * 24, false)
    for key, business in pairs(state.gone) do state.businesses[key] = business end
    for key, deal in pairs(state.deals) do
      if deal.type == "gift" and Patron.Over(deal, day) then state.deals[key] = nil end
    end
    local kept = { businesses = state.businesses, deals = state.deals, lines = {}, counts = {} }
    if state.settlement and state.settlement.count > 0 then
      kept.settlement = state.settlement
      kept.settlement.mintDay, kept.settlement.minted = 0, 0
      kept.settlement.mintEnd, kept.settlement.mintQueued, kept.settlement.mintCrowns = nil, nil, nil
    end
    for _, line in pairs(entry.lines) do
      if line.hour >= day * 24 then keep(ledger, kept, line) end
    end
    if kept.settlement or next(kept.businesses) or next(kept.deals) or next(kept.lines) then moved[id] = kept end
  end
  ledger.day, ledger.places, ledger.list = day, moved, nil
end

-- Offers an old state received from another player; key is nil for a settlement,
-- else that of a business or of a deal.
-- Returns true when it replaced ours, false and "day" when it is of another day,
-- or false and "worse", "same".
function Ledger.Merge(ledger, day, id, key, entity)
  if day ~= ledger.day then return false, "day" end
  local entry = place(ledger, id)
  local group = key and (entity.tag and entry.deals or entry.businesses)
  local own = entry.settlement
  if key then own = group[key] end
  if own and describe(own) == describe(entity) then return false, "same" end
  if not better(entity, own) then return false, "worse" end
  entity = entity.tag and Trade.Copy(entity) or Settlement.Copy(entity)
  if key then group[key] = entity else entry.settlement = entity end
  ledger.list = nil
  return true
end

-- Saving ------------------------------------------------------------------------

-- Texts only, checked again when they are read back: { day, states = { [name] =
-- text }, lines = { [text] = true } }.
function Ledger.Save(ledger)
  local saved = { day = ledger.day, states = {}, lines = {} }
  for _, item in ipairs(Ledger.Entities(ledger)) do saved.states[item.name] = describe(item.entity) end
  for _, entry in pairs(ledger.places) do
    for text in pairs(entry.lines) do saved.lines[text] = true end
  end
  return saved
end

-- The place and the key in the name of an old state.
function Ledger.Split(name)
  local _, _, id, key = string.find(name, "^([^/]+)/(.*)$")
  return id, key ~= "" and key or nil
end

-- Returns nil when nothing usable was saved.
function Ledger.Load(world, saved)
  if type(saved) ~= "table" or type(saved.day) ~= "number" or saved.day ~= math.floor(saved.day)
      or saved.day < 0 or saved.day > 1000000 then return nil end
  local ledger = { day = saved.day, places = {}, hours = {} }
  for name, text in pairs(type(saved.states) == "table" and saved.states or {}) do
    if type(name) == "string" and type(text) == "string" then
      local id, key = Ledger.Split(name)
      local entity = id and Ledger.ReadState(world, ledger.day, id, key, text)
      if entity then Ledger.Merge(ledger, ledger.day, id, key, entity) end
    end
  end
  for text in pairs(type(saved.lines) == "table" and saved.lines or {}) do
    local line = Ledger.Read(text)
    if line then Ledger.Add(ledger, world, line, line.stamp) end
  end
  return ledger
end

-- Comparing ---------------------------------------------------------------------

-- One old state as Entities gives it, or nil.
function Ledger.Item(ledger, id, key)
  local entry = ledger.places[id]
  local entity = entry and (key and (entry.businesses[key] or entry.deals[key]) or not key and entry.settlement)
  if not entity then return nil end
  local name = id .. "/" .. (key or "")
  return { place = id, key = key, entity = entity, name = name, hash = hash(name .. "," .. describe(entity)) }
end

-- Every old state worth sending: { place, key, entity, name, hash }, in a fixed
-- order. The same list until an old state changes: to look at only.
function Ledger.Entities(ledger)
  if ledger.list then return ledger.list end
  local list = {}
  for id, entry in pairs(ledger.places) do
    list[#list + 1] = Ledger.Item(ledger, id)
    for key in pairs(entry.businesses) do list[#list + 1] = Ledger.Item(ledger, id, key) end
    for key in pairs(entry.deals) do list[#list + 1] = Ledger.Item(ledger, id, key) end
  end
  table.sort(list, function(a, b) return less(a.name, b.name) end)
  ledger.list = list
  return list
end

-- { day, base = hash of the old states, [0] to [windowDays + 1] = hash of the
-- lines of each day since }. Equal digests of the same day mean equal ledgers.
function Ledger.Digest(ledger)
  local digest = { day = ledger.day, base = 0 }
  for offset = 0, L.windowDays + 1 do digest[offset] = 0 end
  for _, item in ipairs(Ledger.Entities(ledger)) do digest.base = (digest.base + item.hash) % PRIME end
  for hour, lines in pairs(ledger.hours) do
    local offset = math.floor(hour / 24) - ledger.day
    if digest[offset] then digest[offset] = (digest[offset] + lines.hash) % PRIME end
  end
  return digest
end

-- Hash of the lines of each hour (0 to 23) of a day.
function Ledger.Hours(ledger, day)
  local hours = {}
  for hour = 0, 23 do
    local lines = ledger.hours[day * 24 + hour]
    hours[hour] = lines and lines.hash or 0
  end
  return hours
end

-- A digest is a sum of hashes, so one or two things that the other lacks explain why
-- ours is not the other's. each(try) calls try(thing, hash) for all we have. Returns
-- them, or nil when more is missing, or on both sides. Two are looked for among few
-- things only: among many, some pair would fit by chance.
local FEW = 200
local function explain(own, other, each)
  local gap, seen, count, one, pair = (own - other) % PRIME, {}, 0, nil, nil
  each(function(thing, value)
    local match = seen[(gap - value) % PRIME]
    if value == gap then one = { thing } elseif match then pair = { match, thing } end
    seen[value], count = thing, count + 1
  end)
  return one or count <= FEW and pair or nil
end

-- The actions of these hours, as texts.
function Ledger.Missing(ledger, first, last, own, other)
  return explain(own, other, function(try)
    for hour = first, last do
      for text, value in pairs(ledger.hours[hour] and ledger.hours[hour].texts or {}) do try(text, value) end
    end
  end)
end

-- The old states, as Entities gives them.
function Ledger.MissingStates(ledger, own, other)
  return explain(own, other, function(try)
    for _, item in ipairs(Ledger.Entities(ledger)) do try(item, item.hash) end
  end)
end

-- Texts of the lines of one hour, in a fixed order.
function Ledger.Texts(ledger, hour)
  local texts = {}
  for text in pairs(ledger.hours[hour] and ledger.hours[hour].texts or {}) do texts[#texts + 1] = text end
  table.sort(texts, less)
  return texts
end
