local UH = UnrealHomefront
local L, Trade, Sale, Money, Price = UH.L, UH.Trade, UH.Sale, UH.Money, UH.Price

-- Trade between players, in game. Every action is recorded in the ledger first
-- and paid only then: a refusal takes nothing. The character keeps
--   trade[place] = { reserved = Crowns put aside there, paid = sales credited }
--   mission      = the transport it carries
local Deals = {}
UH.Deals = Deals

local function Me()
  local core = UH.Core()
  return core and core.Me()
end

local function Number(value)
  value = tonumber(value)
  return value and value == value and value >= 0 and value < 1e12 and math.floor(value) or 0
end

local function Record(place)
  local character = UH.Character()
  if not character then return nil end
  if type(character.trade) ~= "table" then character.trade = {} end
  if type(character.trade[place]) ~= "table" then character.trade[place] = {} end
  return character.trade[place]
end

local function Crowns()
  return UH.Purse.Get("Crowns") or 0
end

-- What a payment to the character leaves it, and the tax taken.
local function Pay(amount, source)
  if amount <= 0 then return 0, 0 end
  local tax, carry = Money.Tax(amount, UH.Purse.TaxOwed())
  if amount - tax > 0 then UH.Purse.Gain("Crowns", amount - tax, source) end
  UH.Purse.OweTax(carry)
  return amount - tax, tax
end

function Deals.Get(place, owner, tag)
  local state = UH.Network.State(place)
  return state and Trade.Deal(state, owner, tag), state
end

-- The businesses behind the sales now credited: the latest ones of the place, up
-- to that amount.
local function Sellers(place, me, amount)
  local names, named = {}, {}
  local lists = UH.Journal.Lists()
  for _, line in ipairs(lists and lists.all or {}) do
    if amount <= 0 then break end
    if line.place == place and line.owner == me and (line.kind == "M" or line.kind == "E") then
      local kind = Trade.SOURCE[line.resource]
      if not named[kind] then
        named[kind] = true
        names[#names + 1] = L(kind)
      end
      amount = amount - line.total
    end
  end
  if names[1] then return string.format(L("FROM_BUSINESS"), table.concat(names, ", ")) end
  return L("FROM_SALE")   -- sales too old to be listed
end

-- The Crowns of the owner -------------------------------------------------------

-- What is put aside follows what is open plus what was used: the rest comes back,
-- and a delivery too many is taken as soon as there is something to take. Then
-- the sales made by others are credited, once.
function Deals.Settle(say)
  local character, me = UH.Character(), Me()
  if not character or not me or type(character.trade) ~= "table" then return end
  if UH.Cloud and UH.Cloud.Pending() then return end
  for place, record in pairs(character.trade) do
    local state = type(record) == "table" and UH.Network.State(place)
    if state then
      local account = Trade.Deal(state, me, "account")
      local target = (account and account.spent or 0) + Trade.Committed(state, me, UH.Network.Now())
      local reserved = Number(record.reserved)
      if target < reserved then
        UH.Purse.Add("Crowns", reserved - target)
        record.reserved = target
      elseif target > reserved then
        local take = math.min(target - reserved, Crowns())
        if take > 0 and UH.Purse.Spend("Crowns", take) then record.reserved = reserved + take end
      end
      local paid, seen = account and account.paid or 0, Number(record.paid)
      if paid > seen then
        local net, tax = Pay(paid - seen, Sellers(place, me, paid - seen))
        record.paid = paid
        -- Another device may credit the same sale: kept apart (rules/cloud.lua).
        record.got = Number(record.got) + net
        if say then
          say(string.format(L("SALES"), UH.Window.Kit.Whole(net), UH.Window.Kit.Whole(tax)))
          UH.Sound.Play("coins")
        end
      end
    end
  end
end

-- Records what the owner publishes, then puts aside or gives back its Crowns.
local function Publish(line)
  local recorded, why = UH.Network.Act(line)
  if not recorded then return nil, why end
  Record(line.place)
  -- Nothing left of it: taken back, which is only a click.
  if (line.units or line.price) > 0 then UH.Sound.Play("contract") end
  Deals.Settle(UH.Window and UH.Window.Say)   -- a sale credited here is told too
  return true
end

-- Purchase orders of a workshop or forge ----------------------------------------

-- What an order of this slot may still ask for: the room in the business, less
-- what its other orders ask for.
function Deals.Room(own, slot, resource)
  local state = UH.Network.State(own.place)
  local room = UH.Business.Room(own.business, resource)
  for _, other in ipairs(Trade.SLOTS) do
    local order = other ~= slot and Trade.Deal(state, own.business.author, "order" .. own.kind .. other)
    if order and order.resource == resource and order.left > 0 then room = room - order.left end
  end
  return math.max(0, room)
end

-- Publishes, changes or, with units 0, removes the order of one slot. price is
-- in hundredths of a Crown. true, or nil and why.
function Deals.Order(place, business, slot, resource, units, price)
  local own = UH.Owner.Get(place, business)
  if not own then return nil, "gone" end
  local state = UH.Network.State(place)
  local order = Trade.Deal(state, own.business.author, "order" .. business .. slot)
  if order and UH.Network.Now() - order.at < UH.Settings.market.priceChangeSeconds then return nil, "wait" end
  local open = order and order.left > 0 and Trade.Total(order.left, order.price) or 0
  if units > 0 then
    if price < Trade.MinPrice(Price.Unit(state.settlement, resource)) then return nil, "low" end
    if units > Deals.Room(own, slot, resource) then return nil, "storage" end
    if Trade.Total(units, price) - open > Crowns() then return nil, "crowns" end
  elseif not order or order.left < 1 then
    return nil, "closed"
  else
    resource = order.resource
  end
  return Publish({ kind = "Q", place = place, business = business, slot = slot, resource = resource, units = units,
    price = units > 0 and price or 0 })
end

-- What an order pays for a quantity, whether or not it can be delivered now:
-- { resource, quantity, total, tax, net, carry }.
function Deals.Payment(order, quantity)
  local total = Trade.Total(quantity, order.price)
  local tax, carry = Money.Tax(total, UH.Purse.TaxOwed())
  return { resource = order.resource, quantity = quantity, total = total, tax = tax, net = total - tax, carry = carry }
end

-- What delivering now would pay, as Deals.Payment, or nil and why.
function Deals.QuoteDelivery(place, owner, business, slot, quantity)
  local order, state = Deals.Get(place, owner, "order" .. business .. slot)
  if not order or order.left < 1 or not Trade.Alive(state, owner, business, UH.Network.Now()) then
    return nil, "closed"
  end
  if owner == Me() then return nil, "own" end
  local resource = order.resource
  if not Trade.Open(order, Price.Unit(state.settlement, resource)) then return nil, "outbid" end
  quantity = math.min(quantity, order.left, UH.Purse.Get(resource) or 0, UH.Settings.ledger.maxUnits)
  if quantity < 1 then return nil, "none" end
  local payment = Deals.Payment(order, quantity)
  if payment.total < 1 then return nil, "small" end
  return payment
end

function Deals.Deliver(place, owner, business, slot, shown)
  if UH.Market.Here() ~= place then return nil, "elsewhere" end
  local quote, reason = Deals.QuoteDelivery(place, owner, business, slot, shown.quantity)
  if not quote then return nil, reason end
  local resource = quote.resource
  if resource ~= shown.resource or quote.quantity ~= shown.quantity or quote.net ~= shown.net then
    return nil, "changed"
  end
  local recorded, why = UH.Network.Act({ kind = "V", place = place, owner = owner, business = business,
    slot = slot, resource = resource, units = quote.quantity, total = quote.total })
  if not recorded then return nil, why end
  UH.Purse.Spend(resource, quote.quantity)
  if resource == "Supplies" then UH.Score.Carried(quote.quantity) end   -- brought back all the same
  if quote.net > 0 then UH.Purse.Gain("Crowns", quote.net, L("FROM_DELIVERY")) end
  UH.Purse.OweTax(quote.carry)
  UH.Sound.Play("coins")
  return quote
end

-- Sale offers of a mine, farm or forest -----------------------------------------

-- Publishes, changes or, with price 0, withdraws the price of one resource.
function Deals.Offer(place, resource, price)
  local own = UH.Owner.Get(place, Trade.SOURCE[resource])
  if not own then return nil, "gone" end
  local offer = Deals.Get(place, own.business.author, "offer" .. resource)
  if offer and UH.Network.Now() - offer.at < UH.Settings.market.priceChangeSeconds then return nil, "wait" end
  if price < 1 and (not offer or offer.price < 1) then return nil, "closed" end
  return Publish({ kind = "F", place = place, resource = resource, price = math.max(0, price) })
end

-- What buying would cost: { quantity, total }, or nil and why.
function Deals.QuoteBuy(place, owner, resource, quantity)
  local offer, state = Deals.Get(place, owner, "offer" .. resource)
  local business = state and Trade.Alive(state, owner, Trade.SOURCE[resource], UH.Network.Now())
  if not offer or offer.price < 1 or not business then return nil, "closed" end
  if owner == Me() then return nil, "own" end
  if business.faction ~= UH.Core().Faction() then return nil, "closed" end
  local free = Trade.Free(state, owner, resource, business.stock[resource])
  if free < 1 then return nil, "empty" end
  local carried, limit = UH.Purse.Get(resource)
  if not carried then return nil, "loading" end
  local room = limit and limit - carried or free
  if room < 1 then return nil, "bag" end
  quantity = math.min(quantity, free, room, UH.Settings.ledger.maxUnits, math.floor(Crowns() * 100 / offer.price))
  if quantity < 1 then return nil, "crowns" end
  local total = Trade.Total(quantity, offer.price)
  if total < 1 then return nil, "small" end
  return { quantity = quantity, total = total }
end

function Deals.Buy(place, owner, resource, shown)
  if not UH.Owner.IsHere(place, Trade.SOURCE[resource]) then return nil, "elsewhere" end
  local quote, reason = Deals.QuoteBuy(place, owner, resource, shown.quantity)
  if not quote then return nil, reason end
  if quote.quantity ~= shown.quantity or quote.total ~= shown.total then return nil, "changed" end
  local recorded, why = UH.Network.Act({ kind = "M", place = place, owner = owner, resource = resource,
    units = quote.quantity, total = quote.total })
  if not recorded then return nil, why end
  UH.Purse.Spend("Crowns", quote.total)
  UH.Purse.Gain(resource, quote.quantity)
  UH.Score.Moved()
  UH.Sound.Play("goods")
  return quote
end

-- Transport orders --------------------------------------------------------------

-- What the destination would buy now of a load, or nil and why.
function Deals.QuoteSale(to, resource, units)
  local settlement = UH.Market.State(to)
  if not settlement then return nil, "loading" end
  return Sale.Quote(settlement, resource, units, Money.Day(UH.Network.Now()), 0)
end

-- What a load would do at its destination now: { quantity, total }, or nil and why. A
-- workshop or a forge of the owner takes what has room, and pays nothing.
function Deals.QuoteLoad(owner, to, resource, units)
  local town, business = Trade.Where(to)
  if not business then return Deals.QuoteSale(to, resource, units) end
  local state = UH.Network.State(town)
  if not state then return nil, "loading" end
  local own = Trade.Alive(state, owner, business, UH.Network.Now())
  if not own then return nil, "closed" end
  local quantity = math.min(units, UH.Business.Room(own, resource))
  if quantity < 1 then return nil, "storage" end
  return { quantity = quantity, total = 0 }
end

-- Where a load of this licence can go: the workshops and forges of the character that use
-- it, the emptiest first, then the settlements.
function Deals.Destinations(resource)
  local own, list = {}, {}
  for _, other in ipairs(UH.Business.USED[resource] and UH.Owner.List() or {}) do
    if not UH.Business.IsLicence(other.kind) then own[#own + 1] = other end
  end
  table.sort(own, function(a, b)
    local one, two = a.business.stock[resource], b.business.stock[resource]
    if one ~= two then return one < two end
    if a.place ~= b.place then return a.place < b.place end
    return a.kind < b.kind
  end)
  for index, other in ipairs(own) do list[index] = Trade.To(other.place, other.kind) end
  for _, id in ipairs(UH.Market.List()) do list[#list + 1] = id end
  return list, #own
end

-- What the settlement there would count for a quantity, in Crowns, or nil: the price an
-- order would have to beat. nil for Gold, which no order asks for and no business takes.
function Deals.Worth(to, resource, units)
  local settlement = resource ~= "Gold" and UH.Market.State((Trade.Where(to)))
  return settlement and math.floor(Price.Total(settlement, resource, units)) or nil
end

-- The carrier's part of what the goods are worth on arrival: of what the settlement would
-- leave after the tax, or of what a workshop or a forge saves its owner by not buying them.
function Deals.Share(owner, to, resource, units)
  local value
  if select(2, Trade.Where(to)) then
    value = Deals.Worth(to, resource, units)
  else
    local quote = Deals.QuoteLoad(owner, to, resource, units)
    value = quote and quote.total - (UH.Money.Tax(quote.total, UH.Purse.TaxOwed()))
  end
  return math.floor((value or 0) * UH.Settings.transport.valuePercent / 100)
end

-- What a transport pays: that part, then the bonus of the owner.
function Deals.Reward(share, bonus)
  return math.max(1, math.min(UH.Settings.transport.maxReward, share + bonus))
end

-- What the transport of this slot may carry: the stock that the other
-- transports leave. slot: nil when all are used.
function Deals.Stock(own, slot, resource)
  local author = own.business.author
  local haul, state = Deals.Get(own.place, author, "haul" .. own.kind .. (slot or ""))
  local stock = own.business.stock[resource]
  if haul and haul.resource == resource and haul.done == 0 then stock = stock + haul.units end
  return Trade.Free(state, author, resource, stock)
end

-- Publishes or, with units 0, removes the transport order of one slot.
function Deals.Haul(place, slot, resource, units, reward, to)
  local own = UH.Owner.Get(place, Trade.SOURCE[resource])
  if not own then return nil, "gone" end
  local haul = Deals.Get(place, own.business.author, "haul" .. own.kind .. slot)
  local status = Trade.Haul(haul, UH.Network.Now())
  if status == "carried" then return nil, "carried" end
  if units > 0 then
    local id, business = Trade.Where(to)
    local town = UH.World.settlements[id]
    if not town or town.faction ~= UH.Core().Faction() or not Trade.Reaches(UH.World, to, resource) then return nil, "closed" end
    if units > Deals.Stock(own, slot, resource) then return nil, "empty" end
    if business then
      local quote, reason = Deals.QuoteLoad(own.business.author, to, resource, units)
      if not quote then return nil, reason end
      if quote.quantity < units then return nil, "storage" end
    end
    if reward < 1 or reward - (status ~= "closed" and haul.reward or 0) > Crowns() then return nil, "crowns" end
  elseif status == "closed" then
    return nil, "closed"
  else
    resource = haul.resource
  end
  return Publish({ kind = "H", place = place, slot = slot, resource = resource, units = units,
    reward = units > 0 and reward or 0, to = units > 0 and to or "" })
end

function Deals.Mission()
  local character = UH.Character()
  local mission = character and character.mission
  if type(mission) ~= "table" or not Trade.SOURCE[mission.resource] or type(mission.deadline) ~= "number"
      or type(mission.slot) ~= "string"
      or type(mission.to) ~= "string"
      or not (UH.World.zones[mission.place] or UH.World.settlements[mission.place]) or not Trade.Reaches(UH.World, mission.to, mission.resource) then return nil end
  return mission
end

-- Why the character cannot accept this transport now, or nil when it can.
function Deals.Refusal(place, owner, business, slot)
  if Deals.Mission() then return "busy" end
  local haul, state = Deals.Get(place, owner, "haul" .. business .. slot)
  local now, me = UH.Network.Now(), Me()
  if not now or not me then return "loading" end
  local status = Trade.Haul(haul, now)
  if status == "closed" or status == "carried" then return status end
  if owner == me then return "own" end
  if Trade.Barred(haul, me) then return "late" end
  local licence = Trade.Alive(state, owner, business, now)
  if not licence or licence.faction ~= UH.Core().Faction() or not Trade.Reaches(UH.World, haul.to, haul.resource) then
    return "closed"
  end
  local quote, reason = Deals.QuoteLoad(owner, haul.to, haul.resource, haul.units)
  if not quote then return reason end
end

function Deals.Accept(place, owner, business, slot)
  local refusal = Deals.Refusal(place, owner, business, slot)
  if refusal then return nil, refusal end
  local haul, now = Deals.Get(place, owner, "haul" .. business .. slot), UH.Network.Now()
  local resource = haul.resource
  local mission = { place = place, owner = owner, slot = slot, resource = resource, since = haul.at, to = haul.to,
    units = haul.units, reward = haul.reward }
  local recorded, why = UH.Network.Act({ kind = "A", place = place, owner = owner, slot = slot,
    resource = resource, since = mission.since })
  if not recorded then return nil, why end
  mission.deadline = now + UH.Settings.transport.seconds
  UH.Character().mission = mission
  UH.Sound.Play("contract")
  return true
end

function Deals.Load()
  local mission = Deals.Mission()
  if not mission then return nil, "closed" end
  if not UH.Owner.IsHere(mission.place, Trade.SOURCE[mission.resource]) then return nil, "elsewhere" end
  if not mission.loaded then
    mission.loaded = true
    UH.Sound.Play("goods")
    -- Only news for the others (ui/journal.lua): a refusal does not stop the carrier.
    UH.Network.Act({ kind = "L", place = mission.place, owner = mission.owner, slot = mission.slot,
      resource = mission.resource, since = mission.since })
  end
  return true
end

-- Drops the load: the settlement buys what it can for the owner, or the business of the
-- owner takes what it can, and the carrier is paid whatever that was. Returns { net, tax }, or nil and why.
function Deals.Unload()
  local mission = Deals.Mission()
  if not mission then return nil, "closed" end
  if not mission.loaded then return nil, "unloaded" end
  local town, business = Trade.Where(mission.to)
  if UH.Market.Here() ~= town then return nil, "elsewhere" end
  if UH.Network.Now() >= mission.deadline then return nil, "closed" end
  -- The sale first: were the second line refused, nothing would be paid twice.
  if not mission.sold then
    local quote, reason = Deals.QuoteLoad(mission.owner, mission.to, mission.resource, mission.units)
    if not quote and reason == "loading" then return nil, reason end
    if quote then
      local line = { kind = UH.Business.MAKER[mission.resource] and "R" or "S", place = town, resource = mission.resource, quantity = quote.quantity, total = quote.total }
      if business then
        line = { kind = "B", place = town, owner = mission.owner, business = business, resource = mission.resource, units = quote.quantity }
      end
      local recorded, why = UH.Network.Act(line)
      if not recorded then return nil, why end
    end
    mission.sold = { units = quote and quote.quantity or 0, total = quote and quote.total or 0 }
  end
  local recorded, why = UH.Network.Act({ kind = "E", place = mission.place, owner = mission.owner,
    slot = mission.slot, resource = mission.resource, since = mission.since, units = mission.sold.units, total = mission.sold.total })
  if not recorded then return nil, why end
  local net, tax = Pay(mission.reward, L("FROM_HAUL"))
  -- Tools and Materials bring no point.
  if not UH.Business.MAKER[mission.resource] then UH.Score.Carried(mission.sold.units) end
  UH.Character().mission = nil
  UH.Sound.Play("delivered")
  return { net = net, tax = tax }
end

function Deals.GiveUp()
  local mission = Deals.Mission()
  if not mission then return nil, "closed" end
  local recorded, why = UH.Network.Act({ kind = "G", place = mission.place, owner = mission.owner,
    slot = mission.slot, resource = mission.resource, since = mission.since })
  if not recorded then return nil, why end
  UH.Character().mission = nil
  return true
end

-- A transport too late, or accepted first by someone else, ends here.
local function Watch(say)
  local mission = Deals.Mission()
  if not mission then return end
  local now = UH.Network.Now()
  if not now then return end
  if now >= mission.deadline then
    UH.Character().mission = nil
    say(L("TOO_LATE"))
    UH.Sound.Play("failed")
    UH.Window.Late(mission)
    return
  end
  local haul = Deals.Get(mission.place, mission.owner, "haul" .. Trade.SOURCE[mission.resource] .. mission.slot)
  if haul and haul.at == mission.since and haul.carrier ~= "" and haul.carrier ~= Me() and now < haul.deadline then
    UH.Character().mission = nil
    say(L("BEATEN"))
    UH.Sound.Play("failed")
  end
end

UH.EverySecond(function()
  if not UH.Window then return end
  Deals.Settle(UH.Window.Say)
  Watch(UH.Window.Say)
end)

-- Lists -------------------------------------------------------------------------

local ORDER = { order = 1, offer = 2, haul = 3 }

local function Sort(list)
  table.sort(list, function(a, b)
    if ORDER[a.type] ~= ORDER[b.type] then return ORDER[a.type] < ORDER[b.type] end
    if a.resource ~= b.resource then return a.resource < b.resource end
    if a.place ~= b.place then return a.place < b.place end
    if a.owner ~= b.owner then return a.owner < b.owner end
    return (a.slot or "") < (b.slot or "")
  end)
  return list
end

-- What the character publishes now: { type, place, owner, business, holds } with the resource of a
-- price, or the slot and its number for an order or a transport. holds: the resource, for all three.
function Deals.Slots()
  local list, me, now = {}, Me(), UH.Network.Now()
  for _, own in ipairs(now and UH.Owner.List() or {}) do
    local function entry(type, resource, number)
      local slot = number and Trade.SLOTS[number]
      local deal = Deals.Get(own.place, me, type .. (slot and own.kind .. slot or resource))
      local open = deal and (type == "order" and deal.left >= 1 or type == "offer" and deal.price > 0
        or type == "haul" and Trade.Haul(deal, now) ~= "closed")
      if open then
        list[#list + 1] = { type = type, place = own.place, owner = me, business = own.kind, resource = resource,
          slot = slot, number = number, holds = deal.resource or resource }
      end
    end
    local licence = UH.Business.IsLicence(own.kind)
    if licence then
      for _, resource in ipairs({ "Gold", "Iron", "Food", "Wood" }) do
        if Trade.SOURCE[resource] == own.kind then entry("offer", resource) end
      end
    else
      entry("offer", UH.Business.PRODUCT[own.kind])
      for number in ipairs(Trade.SLOTS) do entry("order", nil, number) end
    end
    for number in ipairs(Trade.SLOTS) do entry("haul", nil, number) end
  end
  return list
end

-- What other players of the faction offer now. own: with the orders and the transports of the
-- character too, each with its number, as in Deals.Slots.
function Deals.Market(own)
  local list, me, core, now = {}, Me(), UH.Core(), UH.Network.Now()
  if not core or not me or not now then return list end
  local faction = core.Faction()
  local function look(place, state)
    for _, deal in pairs(state.deals) do
      local mine = deal.author == me
      local business = (not mine or own and (deal.type == "order" or deal.type == "haul")) and ORDER[deal.type]   -- not an account, nor the security of a zone
        and Trade.Alive(state, deal.author, deal.business, now)
      if business and business.faction == faction then
        local open = deal.type == "order" and deal.left >= 1
          or deal.type == "offer" and deal.price > 0 and Trade.Free(state, deal.author, deal.resource,
            business.stock[deal.resource]) >= 1
        if deal.type == "haul" then
          local status = Trade.Haul(deal, now)
          open = status == "open" or status == "late" and deal.carrier ~= me
        end
        if open then
          list[#list + 1] = { type = deal.type, place = place, owner = deal.author, business = deal.business,
            resource = deal.resource, slot = deal.slot, own = mine or nil }
          for number, slot in ipairs(mine and Trade.SLOTS or {}) do
            if slot == deal.slot then list[#list].number = number end
          end
        end
      end
    end
  end
  local function visit(place)
    local state = UH.Network.State(place)
    if state then look(place, state) end
  end
  for _, place in ipairs(UH.Market.List()) do visit(place) end
  for place in pairs(UH.World.zones) do visit(place) end
  return Sort(list)
end

-- The businesses that pay more than the settlement they are in, by resource, the best price
-- first: { place, owner, business, slot, resource, units, price in hundredths, gain in
-- percent over the settlement, own }. An order that waits is not there.
function Deals.Buyers(place)
  local lists, core, now, state = {}, UH.Core(), UH.Network.Now(), UH.Network.State(place)
  for _, resource in ipairs({ "Iron", "Wood", "Supplies" }) do lists[resource] = {} end
  if not core or not now or not state or not state.settlement then return lists end
  for _, deal in pairs(state.deals) do
    local list = deal.type == "order" and lists[deal.resource]
    local business = list and Trade.Alive(state, deal.author, deal.business, now)
    local public = business and business.faction == core.Faction() and Price.Unit(state.settlement, deal.resource)
    if public and Trade.Open(deal, public) then
      list[#list + 1] = { place = place, owner = deal.author, business = deal.business, slot = deal.slot, resource = deal.resource,
        units = deal.left, price = deal.price, gain = math.max(1, math.floor(deal.price / public - 100 + 0.5)), own = deal.author == Me() }
    end
  end
  for _, list in pairs(lists) do
    table.sort(list, function(a, b)
      if a.price ~= b.price then return a.price > b.price end
      if a.units ~= b.units then return a.units > b.units end
      if a.owner ~= b.owner then return a.owner < b.owner end
      if a.business ~= b.business then return a.business < b.business end
      return a.slot < b.slot
    end)
  end
  return lists
end

-- The prices of the other sellers of a resource, the cheapest first.
function Deals.OtherPrices(resource)
  local prices = {}
  for _, item in ipairs(Deals.Market()) do
    if item.type == "offer" and item.resource == resource then
      prices[#prices + 1] = Deals.Get(item.place, item.owner, "offer" .. resource).price
    end
  end
  table.sort(prices)
  return prices
end

-- The best price a settlement of the faction pays for one unit, and which one, among
-- those that buy some now. When none does: the best price all the same, and no place.
function Deals.BestPrice(resource)
  local best, where, closed, now = 0, nil, 0, UH.Network.Now()
  for _, id in ipairs(UH.Market.List()) do
    local settlement = now and UH.Market.State(id)
    local unit = settlement and Sale.Unit(settlement, resource, Money.Day(now)) or 0
    if settlement and Sale.Refusal(settlement, resource, Money.Day(now)) then closed = math.max(closed, unit)
    elseif unit > best then best, where = unit, id end
  end
  return where and best or closed, where
end
