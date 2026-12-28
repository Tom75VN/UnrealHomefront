local UH = UnrealHomefront
local L, Trade, Deals, Skin, Window = UH.L, UH.Trade, UH.Deals, UH.Skin, UH.Window
local Kit, Card = Window.Kit, Window.Card
local Whole, Crowns = Kit.Whole, Card.Crowns

-- An order or a price of the trade page, the character's own or another player's: where and for
-- how much on the left, how many and what it comes to on the right, then what can be done.
local Deal = {}
Window.Deal = Deal

local GOODS = { "Iron", "Wood", "Supplies" }

local card, place, info, actions
local facts = {}
local wide, tight = {}, {}          -- the three facts of a card without the box, and of an order with it
local total, reserve                -- what it comes to; for an order of one's own, what is set aside
local one, two                      -- one number in the middle; the goods, the units and the price
local current, chosen, status       -- the entry shown, what the player has chosen, its state in words

local function Money(cents) return string.format("%.2f", cents / 100) end
local function Amount(units, resource) return Whole(units) .. " " .. L(resource) end

local function Change(key, value, slides)
  chosen[key] = value
  Window.note = nil
  if not slides or not Deal.Refresh(current, chosen, status) then Window.Refresh() end
end

-- What is chosen for this, or else default, between two limits.
local function Chosen(key, default, least, most)
  return math.max(least, math.min(most, chosen[key] or default))
end

-- back: returns to the list.
function Deal.Build(view, back)
  local SIDE = Card.SIDE
  card = Kit.Panel(view, 0, 0, Kit.WIDTH, Kit.HEIGHT)
  Kit.Button(card, 12, -5, 140, L("BACK"), back, false, 26)
  local left, right = Card.Column(card, 1), Card.Column(card, 2)
  place = Card.Place(left)
  Kit.Line(left, 12, 8 - Card.FACTS, SIDE)
  for list, high in pairs({ [wide] = Card.FACT, [tight] = false }) do
    list.view = Kit.View(left, 0, 0, 12 + SIDE, Kit.HEIGHT)
    for index = 1, 3 do list[index] = Card.Fact(list.view, index, high or nil) end
  end
  -- In the middle of what is above the line: 48 + (160 - 80) / 2 = 88.
  local middle = -Card.TOP - math.floor((Card.FACTS - 8 - Card.TOP - 80) / 2)
  one = Kit.View(right, 0, 0, 12 + SIDE, Kit.HEIGHT)
  for kind, names in pairs({ units = Card.UNITS, price = Card.CENTS }) do
    local frame = Kit.View(one, 0, 0, 12 + SIDE, Kit.HEIGHT)
    one[kind] = Card.Number(frame, 12, middle, SIDE, names, function(value, slides) Change(kind, value, slides) end)
    one[kind].frame = frame
  end
  Kit.Line(one, 12, 8 - Card.FACTS, SIDE)
  total = Card.Total(one, nil, nil, Card.FACT)
  -- 48, the goods, 16, 80 for the units, 16, 80 for the price: 270; what is set aside from 280.
  two = Kit.View(right, 0, 0, 12 + SIDE, Kit.HEIGHT)
  two.goods = {}
  local third = (SIDE - 2 * 8) / 3
  for index, name in ipairs(GOODS) do
    two.goods[name] = Kit.Choice(two, 12 + (index - 1) * (third + 8), Skin.TextIcon(name) .. " " .. L(name),
      function() Change("resource", name) end, third, -Card.TOP, 30)
  end
  two.units = Card.Number(two, 12, -94, SIDE, Card.UNITS, function(value, slides) Change("units" .. two.resource, value, slides) end)
  two.price = Card.Number(two, 12, -190, SIDE, Card.CENTS, function(value, slides) Change("price" .. two.resource, value, slides) end)
  reserve = Card.Total(two, true)
  info = Card.Info(card)
  info:SetText(L("RETURNED"))
  actions = Card.Actions(card)
  return card
end

-- One number to choose ("units" or "price"), or nil for the three things of an order.
local function Form(kind)
  Kit.Shown(one, kind)
  Kit.Shown(two, not kind)
  Kit.Shown(info, not kind)
  Kit.Shown(wide.view, kind)
  Kit.Shown(tight.view, not kind)
  facts = kind and wide or tight
  for _, name in ipairs({ "units", "price" }) do Kit.Shown(one[name].frame, name == kind) end
end

local function Where(item, here)
  local town, name, where = UH.World.settlements[item.place], Kit.Place(item.place)
  local side = Kit.FACTIONS[town and town.faction or UH.Core() and UH.Core().Faction()] or Kit.FACTIONS.A
  local icon = Kit.ICONS[item.business]
  place.Set({ picture = side .. icon, sides = "left", icon = icon, label = L(item.business), name = name,
    detail = town and where or status and "" or L("HAUL_ANY"), here = here })
end

-- What a settlement pays for one: an icon, a label and a value.
local function Pays(price, where)
  if not where then return "Coins", L("NO_BUYER"), "-" end
  return "Coins", string.format(L("PAYS_ONE"), (Kit.Place(where))), Crowns(string.format("%.2f", price))
end

local cards = {}

-- Publishes, changes or removes. deal: what is published now, or nil; refusal: why it cannot be.
local function Publish(deal, open, changed, refusal, run, remove)
  local now = UH.Network.Now()
  if not refusal and changed and deal and now and now - deal.at < UH.Settings.market.priceChangeSeconds then refusal = "wait" end
  if refusal then actions.Say(Kit.Reason(refusal), refusal == "wait" and Kit.ORANGE or Kit.RED)
  else actions.Say(status.text, status.waits and Kit.ORANGE or Kit.IVORY) end
  actions.Set({ text = L(open and "HAUL_CHANGE" or "PUBLISH"), run = changed and not refusal and function()
    local done, reason = run()
    Card.Done(done, reason, L("PUBLISHED"))
  end or nil }, open and { text = L("REMOVE"), run = function()
    local done, reason = remove()
    Card.Done(done, reason, L("REMOVED"))
  end } or nil)
end

-- One of the character's own orders of Iron, Wood or Supplies.
function cards.ownorder(item)
  local own = UH.Owner.Get(item.place, item.business)
  if not own then return false end
  local order, state = Deals.Get(item.place, item.owner, "order" .. item.business .. item.slot)
  local open = order and order.left >= 1
  local resource = chosen.resource or open and order.resource or item.resource or GOODS[1]
  local public, same = UH.Price.Unit(state.settlement, resource), open and order.resource == resource
  local room = Deals.Room(own, item.slot, resource)
  Form(nil)
  Where(item, UH.Market.Here() == item.place)
  two.resource = resource
  for name, button in pairs(two.goods) do Kit.Enabled(button, name ~= resource) end
  facts[1].Set(Pays(public, item.place))
  facts[2].Set("Businesses", L("ROOM_LEFT"), Amount(room, resource))
  facts[3].Set(resource, L("STOCK"), Amount(own.business.stock[resource] or 0, resource))

  local least, most = math.floor(public * 100) + 1, math.max(1, math.floor(room))
  local highest = math.max(least, Trade.MaxPrice(UH.Network.Zone(item.place) or state.settlement.zone, resource))
  local units = Chosen("units" .. resource, same and order.left or 100, 1, most)
  local price = Chosen("price" .. resource, same and order.price or least + 9, least, highest)
  two.units.Set(string.format(L("QTY"), Amount(units, resource)), units, 1, most)
  two.price.Set(string.format(L("PRICE_EACH"), Money(price)), price, least, highest)
  local cost = Trade.Total(units, price)
  reserve.Set(L("SET_ASIDE"), room >= 1 and Whole(cost))
  local short = cost - (open and Trade.Total(order.left, order.price) or 0) > (UH.Purse.Get("Crowns") or 0)
  Publish(order, open, not same or order.left ~= units or order.price ~= price,
    room < 1 and "storage" or short and "crowns" or nil,
    function() return Deals.Order(item.place, item.business, item.slot, resource, units, price) end,
    function() return Deals.Order(item.place, item.business, item.slot, resource, 0, 0) end)
end

-- The character's own price for what its mine, farm or forest holds.
function cards.ownoffer(item)
  local own = UH.Owner.Get(item.place, item.business)
  if not own then return false end
  local offer, state = Deals.Get(item.place, item.owner, "offer" .. item.resource)
  local open = offer and offer.price > 0
  local best, where = Deals.BestPrice(item.resource)
  local others = Deals.OtherPrices(item.resource)
  Form("price")
  Where(item, UH.Owner.IsHere(item.place, item.business))
  facts[1].Set(Pays(best, where))
  facts[2].Set(item.resource, L("STOCK"),
    Amount(Trade.Free(state, item.owner, item.resource, own.business.stock[item.resource] or 0), item.resource))
  facts[3].Set("Trade", others[1] and string.format(L("OTHERS_FROM"), #others) or L("OTHERS_NONE"),
    others[1] and Crowns(Money(others[1])) or "")

  local most = Trade.MaxPrice(UH.Network.Zone(item.place), item.resource)
  local price = Chosen("price", open and offer.price or Trade.Advised(best), 1, most)
  one.price.Set(string.format(L("PRICE_EACH"), Money(price)), price, 1, most)
  local tax = price / 100 * UH.Settings.money.taxPercent / 100
  total.Set(L("RECEIVE_ONE"), string.format("%.2f", price / 100 - tax))
  total.Explain(1, L("PRICE_ONE"), Crowns(Money(price)))
  total.Explain(2, string.format(L("HAUL_TAX"), UH.Settings.money.taxPercent), Crowns(string.format("-%.2f", tax)))
  Publish(offer, open, not open or offer.price ~= price, nil,
    function() return Deals.Offer(item.place, item.resource, price) end,
    function() return Deals.Offer(item.place, item.resource, 0) end)
end

-- Another player's order: deliver to it in its settlement.
function cards.order(item)
  local order = Deals.Get(item.place, item.owner, "order" .. item.business .. item.slot)
  if not order or order.left < 1 then return false end
  local resource, here = order.resource, UH.Market.Here() == item.place
  item.resource = resource
  Form("units")
  Where(item, here)
  facts[1].Set("Coins", L("PRICE_ONE"), Crowns(Money(order.price)))
  facts[2].Set(resource, L("HEAD_UNITS"), Amount(order.left, resource))
  facts[3].Set("Population", L("HEAD_BUYER"), item.owner)

  -- Never more than what is carried.
  local carried = UH.Purse.Get(resource) or 0
  local most = math.max(1, math.min(order.left, carried, UH.Settings.ledger.maxUnits))
  local units = Chosen("units", most, 1, most)
  one.units.Set(string.format(L("QTY"), Amount(units, resource)), units, 1, most)
  local quote, reason = Deals.QuoteDelivery(item.place, item.owner, item.business, item.slot, units)
  -- Shown even when it cannot be delivered now: the sentence below says why.
  local pays = quote or Deals.Payment(order, units)
  total.Set(L("HEAD_GET"), Whole(pays.net))
  total.Explain(1, L("BEFORE_TAX"), Crowns(Whole(pays.total)))
  total.Explain(2, string.format(L("HAUL_TAX"), UH.Settings.money.taxPercent), Crowns(Whole(0 - pays.tax)))
  if quote then actions.Say(string.format(L(here and "DELIVER_HERE" or "DELIVER_TO"), (Kit.Place(item.place))), here and Kit.GOLD or Kit.IVORY)
  else actions.Say(Kit.Reason(reason), Kit.RED) end
  actions.Set({ text = L("DELIVER") .. (quote and " " .. Whole(quote.quantity) or ""), run = quote and here and function()
    local done, why = Deals.Deliver(item.place, item.owner, item.business, item.slot, quote)
    Card.Done(done, why, done and string.format(L("DELIVERED_ORDER"), Whole(done.quantity), L(done.resource),
      Whole(done.net), Whole(done.tax)))
  end or nil })
end

-- Another player's goods: buy them on the spot.
function cards.offer(item)
  local offer, state = Deals.Get(item.place, item.owner, "offer" .. item.resource)
  if not offer or offer.price < 1 then return false end
  local resource, here = item.resource, UH.Owner.IsHere(item.place, item.business)
  local business = state.businesses[UH.Ledger.Key(item.owner, item.business)]
  local free = Trade.Free(state, item.owner, resource, business and business.stock[resource] or 0)
  Form("units")
  Where(item, here)
  facts[1].Set("Coins", L("PRICE_ONE"), Crowns(Money(offer.price)))
  facts[2].Set(resource, L("STOCK"), Amount(free, resource))
  facts[3].Set("Population", L("HEAD_SELLER"), item.owner)

  -- Never more than what can be paid and carried.
  local all, reason = Deals.QuoteBuy(item.place, item.owner, resource, free)
  local most = all and all.quantity or 1
  local units = Chosen("units", 100, 1, most)
  one.units.Set(string.format(L("QTY"), Amount(units, resource)), units, 1, most)
  local quote = all
  if all then quote, reason = Deals.QuoteBuy(item.place, item.owner, resource, units) end
  -- The same gain as in the list of the sellers.
  local best, where = Deals.BestPrice(resource)
  local gain = best * (1 - UH.Settings.money.taxPercent / 100) - offer.price / 100
  total.Set(L("DEAL_PAY"), quote and Whole(quote.total))
  total.Explain(1, select(2, Pays(best, where)))
  total.Explain(2, L("RESALE_ONE"), where and Crowns(string.format(gain > 0 and "+%.2f" or "%.2f", gain)) or "-",
    where and gain > 0 and Kit.GREEN or nil)
  local spot = L(item.business) .. " - " .. (Kit.Place(item.place))
  if quote then actions.Say(string.format(L(here and "BUY_HERE" or "BUY_AT"), spot), here and Kit.GOLD or Kit.IVORY)
  else actions.Say(Kit.Reason(reason), Kit.RED) end
  actions.Set({ text = quote and string.format(L("BUY_FOR"), Whole(quote.total)) or L("BUY_GOODS"), run = quote and here and function()
    local done, why = Deals.Buy(item.place, item.owner, resource, quote)
    Card.Done(done, why, done and string.format(L("BOUGHT_GOODS"), Whole(done.quantity), L(resource), Whole(done.total)))
  end or nil })
end

-- choices: what the player has chosen for this entry, empty at first. state: { text, waits }, that
-- of an entry of the character's own, or nil. Returns false when it is no longer there.
function Deal.Refresh(item, choices, state)
  current, chosen, status = item, choices, state
  if cards[(state and "own" or "") .. item.type](item) == false then return false end
  card.title:SetText(item.number and string.format(L("SLOT_" .. item.type), item.number)
    or string.format(L("ROW_" .. item.type), L(item.resource)))
  return true
end
