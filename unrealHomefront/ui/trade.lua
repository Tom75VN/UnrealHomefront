local UH = UnrealHomefront
local L, Trade, Deals, Skin, Window = UH.L, UH.Trade, UH.Deals, UH.Skin, UH.Window
local Kit = Window.Kit
local Middle, Whole = Kit.Middle, Kit.Whole

-- Trade between players: who buys, who sells, what is to be carried, what the character
-- publishes, and above them the transport it carries. Every entry opens the same card, except
-- the character's own transport orders (ui/haul.lua).
local HEAD, BAND = 36, 44       -- the head of the panel; the transport under way, when there is one
local DEAL, ENTRY = 36, 44      -- a buyer or a seller; a transport, or an entry of the character's own
local WIDE = Kit.WIDTH - 24     -- a list and its bar
local LINE = WIDE - 8 - Kit.SCROLL
local ACT = 96                  -- the button that ends a line
-- Where the columns of a line end: 4 from its edge, then 16 before the button.
local MONEY = LINE - 4 - ACT - 16
local PRICE_END, UNITS_END = MONEY - 130, MONEY - 240
-- Under the head, for buyers and sellers: 6 + 40 for the goods, then 22 to the line of the heads.
local DEALS = 68
-- What is left under the head for a list: to the box of 24 with 8 around it, or to the edge.
local ROOM, OWN_ROOM = Kit.HEIGHT - HEAD - 8 - Kit.INFO - 8, Kit.HEIGHT - HEAD - 8
local SMALL = "GameFontHighlightSmall"
local VIEWS = { "order", "offer", "haul", "own" }
local TABS = { order = "BUYERS", offer = "SELLERS", haul = "TRANSPORTS", own = "OWN_DEALS" }
local GOODS = { order = { "Iron", "Wood", "Supplies" }, offer = { "Gold", "Iron", "Food", "Wood" } }
local NOTHING = { order = "NO_ORDER", offer = "NO_OFFER", haul = "NO_HAUL" }
-- Down a card: 36 + 8 + 3 x 18 + 8 = 106, the line, four fields of 66 to 374, the result and the actions.
local FIELDS, FIELD, STEP = 110, 66, 92
local QUANTITY = { steps = { -100, -10, 10, 100 }, names = { "-100", "-10", "+10", "+100" } }
local PRICE = { steps = { -100, -10, 10, 100 }, names = { "-1", "-0.1", "+0.1", "+1" } }
local CHOICE = { steps = { -1, false, false, 1 }, names = { "<", false, false, ">" } }

local list, card, haul
local mode = "order"
local wanted = {}   -- the goods looked at among the buyers and among the sellers
local rewind        -- another list is asked for: from its first line
local selected   -- the entry shown, or nil for the list
local values = {}

local function Choose(item)
  selected, values = item, {}
  Window.note = nil
  Window.Refresh()
end

local function Money(cents)
  return string.format("%.2f", cents / 100)
end

local function At(business, place)
  return L(business) .. " - " .. (Kit.Place(place))
end

local function Minutes(deadline)
  return math.max(0, math.ceil((deadline - UH.Network.Now()) / 60))
end

local function Tag(item)
  if item.type == "offer" then return "offer" .. item.resource end
  return item.type .. item.business .. item.slot
end

local function Amount(units, resource)
  return Whole(units) .. " " .. L(resource)
end

local function Deal(item)
  local deal, state = Deals.Get(item.place, item.owner, Tag(item))
  return deal, state
end

local function Stock(item, state)
  local business = state.businesses[UH.Ledger.Key(item.owner, item.business)]
  return business and business.stock[item.resource] or 0
end

-- The state of an entry in a few words, and its colour.
local function Status(item)
  if item.type == "mission" then
    local mission = Deals.Mission()
    return string.format(L("MISSION_TIME"), Whole(mission.units), L(mission.resource),
      Kit.Destination(mission.to), Minutes(mission.deadline)), Kit.GOLD
  end
  local deal, state = Deal(item)
  if item.type == "order" then
    if not deal or deal.left < 1 then return L("ORDER_NONE"), Kit.GREY end
    if not Trade.Open(deal, UH.Price.Unit(state.settlement, deal.resource)) then
      return string.format(L("ORDER_WAITS"), Amount(deal.left, deal.resource), Money(deal.price)), Kit.GREY
    end
    return string.format(L("ORDER_AT"), Amount(deal.left, deal.resource), Money(deal.price)), Kit.WHITE
  end
  if item.type == "offer" then
    if not deal or deal.price < 1 then return L("OFFER_NONE"), Kit.GREY end
    return string.format(L("OFFER_AT"), Money(deal.price),
      Whole(Trade.Free(state, item.owner, item.resource, Stock(item, state)))), Kit.WHITE
  end
  local status = Trade.Haul(deal, UH.Network.Now())
  if status == "closed" then return L("HAUL_NONE"), Kit.GREY end
  if status == "carried" then
    return string.format(L("HAUL_CARRIED"), Amount(deal.units, deal.resource), Kit.Destination(deal.to), deal.carrier),
      Kit.GOLD
  end
  return string.format(L("HAUL_AT"), Amount(deal.units, deal.resource), Kit.Destination(deal.to), Whole(deal.reward)),
    Kit.WHITE
end

local function Name(item)
  if item.type == "mission" then return L("ROW_MISSION") end
  -- The character's own slots are numbered: what they hold is in their state.
  if item.number then return string.format(L("SLOT_" .. item.type), item.number) .. " - " .. At(item.business, item.place) end
  return string.format(L("ROW_" .. item.type), L(item.resource)) .. " - " .. At(item.business, item.place)
end

-- Cards ---------------------------------------------------------------------------
--
-- A card: lines of text, up to four values to choose, a result (refused: why not) and two actions
-- { label, run, on }, run returning done, reason and the message to say.

local function Field(card, key, label, kind, low, high, default, show)
  if values[key] == nil then values[key] = default end
  values[key] = math.max(low, math.min(high, values[key]))
  card.fields[#card.fields + 1] = { key = key, kind = kind, low = low, high = high,
    text = string.format(L(label), show and show(values[key]) or Whole(values[key])) }
  return values[key]
end

-- One of a list, turned with "<" and ">".
local function Pick(card, key, label, list, default, show)
  local first = 1
  for index, value in ipairs(list) do
    if value == default then first = index end
  end
  local index = Field(card, key, label, CHOICE, 0, #list + 1, first, function(value)
    return show(list[(value - 1) % #list + 1])
  end)
  index = (index - 1) % #list + 1
  values[key] = index
  return list[index]
end

local function Action(card, label, on, run)
  card.actions[#card.actions + 1] = { label = L(label), on = on, run = run }
end

local function Done(done, reason, text)
  if done then Window.Say(text) else Window.note = Kit.Reason(reason) end
end

local cards = {}

-- One of the character's own orders of Iron, Wood or Supplies.
function cards.ownorder(card, item)
  local own = UH.Owner.Get(item.place, item.business)
  if not own then return false end
  local order, state = Deal(item)
  local open = order and order.left >= 1
  local resource = Pick(card, "resource", "RESOURCE", { "Iron", "Wood", "Supplies" }, open and order.resource or item.resource, L)
  local public = UH.Price.Unit(state.settlement, resource)
  card.lines = { string.format(L("SETTLEMENT_PAYS"), string.format("%.2f", public)), (Status(item)), L("RETURNED") }
  local same = open and order.resource == resource
  local room = Deals.Room(own, item.slot, resource)
  local least = math.floor(public * 100) + 1
  local units, price = 0, 0
  if room >= 1 then
    units = Field(card, "units" .. resource, "QTY", QUANTITY, 1, room, same and order.left or 100)
    price = Field(card, "price" .. resource, "PRICE_EACH", PRICE, least,
      Trade.MaxPrice(UH.Network.Zone(item.place) or state.settlement.zone, resource),
      same and order.price or least + 9, Money)
    card.result = string.format(L("RESERVES"), Whole(Trade.Total(units, price)))
  else
    card.refused, card.result = true, L("WHY_storage")
  end
  Action(card, "PUBLISH", room >= 1, function()
    local done, reason = Deals.Order(item.place, item.business, item.slot, resource, units, price)
    Done(done, reason, L("PUBLISHED"))
  end)
  Action(card, "REMOVE", open, function()
    local done, reason = Deals.Order(item.place, item.business, item.slot, resource, 0, 0)
    Done(done, reason, L("REMOVED"))
  end)
end

-- The character's own price for what its mine, farm or forest holds.
function cards.ownoffer(card, item)
  if not UH.Owner.Get(item.place, item.business) then return false end
  local offer = Deal(item)
  local best, where = Deals.BestPrice(item.resource)
  local others = {}
  for _, price in ipairs(Deals.OtherPrices(item.resource)) do
    if #others < 4 then others[#others + 1] = string.format(L("CROWNS_HELD"), Money(price)) end
  end
  card.lines = {
    where and string.format(L("BEST_PRICE"), string.format("%.2f", best), (Kit.Place(where))) or "",
    string.format(L("OTHER_PRICES"), #others > 0 and table.concat(others, ", ") or "-"),
    (Status(item)),
  }
  local open = offer and offer.price > 0
  local price = Field(card, "price", "PRICE_EACH", PRICE, 1,
    Trade.MaxPrice(UH.Network.Zone(item.place), item.resource),
    open and offer.price or Trade.Advised(best), Money)
  Action(card, "PUBLISH", true, function()
    local done, reason = Deals.Offer(item.place, item.resource, price)
    Done(done, reason, L("PUBLISHED"))
  end)
  Action(card, "REMOVE", open, function()
    local done, reason = Deals.Offer(item.place, item.resource, 0)
    Done(done, reason, L("REMOVED"))
  end)
end

-- Another player's order: deliver to it in its settlement.
function cards.order(card, item)
  local order = Deal(item)
  if not order or order.left < 1 then return false end
  item.resource = order.resource
  local here = UH.Market.Here() == item.place
  card.lines = { (Status(item)), string.format(L("BUYER"), item.owner),
    string.format(L(here and "DELIVER_HERE" or "DELIVER_TO"), (Kit.Place(item.place))) }
  local carried = UH.Purse.Get(item.resource) or 0
  local units = Field(card, "units", "QTY", QUANTITY, 1, order.left, carried)
  local quote, reason = Deals.QuoteDelivery(item.place, item.owner, item.business, item.slot, units)
  card.result = quote and string.format(L("RECEIVE"), Whole(quote.net), Whole(quote.tax)) or Kit.Reason(reason)
  card.refused = not quote
  Action(card, "DELIVER", quote ~= nil and here, function()
    local done, why = Deals.Deliver(item.place, item.owner, item.business, item.slot, quote)
    Done(done, why, done and string.format(L("DELIVERED_ORDER"), Whole(done.quantity), L(done.resource),
      Whole(done.net), Whole(done.tax)))
  end)
end

-- Another player's goods: buy them on the spot.
function cards.offer(card, item)
  local offer, state = Deal(item)
  if not offer or offer.price < 1 then return false end
  local here = UH.Owner.IsHere(item.place, item.business)
  card.lines = { (Status(item)), string.format(L("SELLER"), item.owner),
    string.format(L(here and "BUY_HERE" or "BUY_AT"), At(item.business, item.place)) }
  local free = Trade.Free(state, item.owner, item.resource, Stock(item, state))
  local units = Field(card, "units", "QTY", QUANTITY, 1, math.max(1, free), math.min(free, 100))
  local quote, reason = Deals.QuoteBuy(item.place, item.owner, item.resource, units)
  card.result = quote and string.format(L("YOU_PAY"), Whole(quote.quantity), Whole(quote.total))
    or Kit.Reason(reason)
  card.refused = not quote
  Action(card, "BUY_GOODS", quote ~= nil and here, function()
    local done, why = Deals.Buy(item.place, item.owner, item.resource, quote)
    Done(done, why, done and string.format(L("BOUGHT_GOODS"), Whole(done.quantity), L(item.resource), Whole(done.total)))
  end)
end

-- Another player's transport order.
function cards.haul(card, item)
  local haul = Deal(item)
  local status = Trade.Haul(haul, UH.Network.Now())
  if status == "closed" or status == "carried" then return false end
  item.resource = haul.resource
  card.lines = { (Status(item)), string.format(L("LOAD_AT"), At(item.business, item.place)),
    string.format(L("HAUL_TIME"), UH.Settings.transport.seconds / 60) }
  Action(card, "ACCEPT", Deals.Mission() == nil, function()
    local done, reason = Deals.Accept(item.place, item.owner, item.business, item.slot)
    if done then selected = { type = "mission" } end
    Done(done, reason, L("ACCEPTED"))
  end)
  if Deals.Mission() then card.refused, card.result = true, L("WHY_busy") end
end

-- The transport the character carries.
function cards.mission(card)
  local mission = Deals.Mission()
  if not mission then return false end
  local business = Trade.SOURCE[mission.resource]
  local there = mission.loaded and UH.Market.Here() == Trade.Where(mission.to)
    or not mission.loaded and UH.Owner.IsHere(mission.place, business)
  card.lines = { (Status({ type = "mission" })), string.format(L("REWARD_IS"), Whole(mission.reward)),
    mission.loaded and string.format(L(there and "DELIVER_HERE" or "DELIVER_TO"), Kit.Destination(mission.to))
      or string.format(L("LOAD_AT"), At(business, mission.place)) }
  if mission.loaded then
    Action(card, "DELIVER", there, function()
      local done, reason = Deals.Unload()
      Done(done, reason, done and string.format(L("HAUL_DONE"), Whole(done.net), Whole(done.tax)))
    end)
  else
    Action(card, "LOAD", there, function()
      local done, reason = Deals.Load()
      Done(done, reason, L("LOADED"))
    end)
  end
  Action(card, "GIVE_UP", true, function()
    local done, reason = Deals.GiveUp()
    Done(done, reason, L("GIVEN_UP"))
  end)
end

-- Views ----------------------------------------------------------------------------

local function Crowns(value) return string.format(L("CROWNS_HELD"), value) end

local function Show(view, resource)
  mode = view
  if resource then wanted[view] = resource end
  rewind = true
  Window.note = nil
  Window.Refresh()
end

-- A list that slides: a line is made the first time it is seen, and written only while it is.
-- Fill(row) draws what is empty in a new line, Write(row, item) says what it is about.
local function Lines(parent, y, height, Fill, Write)
  local lines, first, last = { rows = {}, items = {} }, 1, 0
  local scroll = Kit.Scroll(parent, 12, -y, WIDE)
  lines.scroll = scroll
  local function Make(index)
    local top, row = (index - 1) * height, nil
    local function Touched() if not scroll.Slid() then Choose(row.item) end end
    row = Kit.Row(scroll.body, index, 0, -top, LINE, height, Touched)
    row.act = Kit.Button(row, LINE - 4 - ACT, -(height - 26) / 2, ACT, "", Touched, false, 26)
    scroll.Button(row, top, height)
    scroll.Button(row.act, top + (height - 26) / 2, 26)
    Fill(row)
    lines.rows[index] = row
    return row
  end
  function scroll.Seen(from, to, again)
    local top, bottom = math.floor(from / height) + 1, math.min(#lines.items, math.ceil(to / height))
    for index = top, bottom do
      if again or index < first or index > last then
        local row = lines.rows[index] or Make(index)
        row.item = lines.items[index]
        row:Show()
        Write(row, row.item)
      end
    end
    first, last = top, bottom
  end
  function lines.Set(items, room)
    lines.items = items
    for index, row in pairs(lines.rows) do if index > #items then row:Hide() end end
    scroll.Set(#items * height, room)
    if rewind then scroll.Top() end
  end
  return lines
end

-- What the button of a line says: in gold what can be done from here now, else only to look.
local function Act(row, label, now)
  Kit.Label(row.act, L(now and label or "VIEW"))
  Kit.Main(row.act, now)
end

local function FillDeal(row)
  row.icon = Skin.Icon(row, nil, 12, -(DEAL - 24) / 2, 24)
  row.name = Middle(row, 48, -(DEAL / 2 - 7), "LEFT")
  row.owner = Middle(row, 48, -(DEAL / 2 + 8), "LEFT", nil, SMALL)
  row.units = Middle(row, UNITS_END, -DEAL / 2, "RIGHT")
  row.price = Middle(row, PRICE_END - Kit.OVER, -DEAL / 2, "RIGHT")
  row.money = Middle(row, MONEY - Kit.OVER, -DEAL / 2, "RIGHT")
end

-- Somebody who buys, or sells: how much, at which price, and what the character makes of it.
local function WriteDeal(row, item)
  local here, now, money
  if item.type == "order" then
    here = UH.Market.Here() == item.place
    -- For what the character carries, once the tax is paid.
    local quote = Deals.QuoteDelivery(item.place, item.owner, item.business, item.slot, UH.Settings.ledger.maxUnits)
    now, money = here and quote ~= nil, quote and Crowns("+" .. Whole(quote.net))
    Act(row, "SELL", now)
  else
    here = UH.Owner.IsHere(item.place, item.business)
    now = here and Deals.QuoteBuy(item.place, item.owner, item.resource, 1) ~= nil
    -- For one unit sold again to the settlement that pays the most.
    local gain = list.where and list.best * (1 - UH.Settings.money.taxPercent / 100) - item.price / 100 or 0
    money = gain >= 0.005 and Crowns(string.format("+%.2f", gain))
    Act(row, "BUY_GOODS", now)
  end
  Skin.Apply(row.icon, Kit.ICONS[item.business])
  row.name:SetText(At(item.business, item.place))
  row.owner:SetText(item.owner .. (here and " - " .. L("YOU_HERE") or ""))
  Kit.Color(row.owner, here and Kit.GOLD or Kit.GREY)
  row.units:SetText(Whole(item.units))
  row.price:SetText(Crowns(Money(item.price)))
  row.money:SetText(item.waits and L("WAITING") or money or "-")
  for _, text in ipairs({ row.name, row.units, row.price }) do Kit.Color(text, item.waits and Kit.GREY or Kit.WHITE) end
  Kit.Color(row.money, money and not item.waits and Kit.GREEN or Kit.GREY)
  row.Mark(item.waits and "Pending" or here and "Selected" or "Normal")
end

local function FillHaul(row)
  row.icon = Skin.Icon(row, nil, 8, -(ENTRY - 32) / 2, 32)
  row.name = Middle(row, 48, -(ENTRY / 2 - 7), "LEFT")
  row.owner = Middle(row, 48, -(ENTRY / 2 + 8), "LEFT", Kit.GREY, SMALL)
  row.from = Middle(row, 176, -(ENTRY / 2 - 7), "LEFT")
  row.to = Middle(row, 176, -(ENTRY / 2 + 8), "LEFT")
  row.reward = Middle(row, MONEY - Kit.OVER, -ENTRY / 2, "RIGHT", Kit.GREEN)
end

local function WriteHaul(row, item)
  Skin.Apply(row.icon, item.resource)
  row.name:SetText(Amount(item.units, item.resource))
  row.owner:SetText(item.owner)
  row.from:SetText(string.format(L("LOAD_AT"), At(item.business, item.place)))
  row.to:SetText(string.format(L("TO_PLACE"), Kit.Destination(item.to)))
  row.reward:SetText(Crowns("+" .. Whole(item.reward)))
  Act(row)
end

local function FillOwn(row)
  row.icon = Skin.Icon(row, nil, 8, -(ENTRY - 32) / 2, 32)
  row.name = Middle(row, 48, -(ENTRY / 2 - 7), "LEFT")
  row.status = Middle(row, 48, -(ENTRY / 2 + 8), "LEFT")
end

local function WriteOwn(row, item)
  local deal, state = Deal(item)
  local text, color = Status(item)
  local open = item.type == "order" and deal and deal.left >= 1 or item.type == "offer" and deal and deal.price > 0
    or item.type == "haul" and Trade.Haul(deal, UH.Network.Now()) ~= "closed"
  -- Paid less than the settlement pays, the order brings nothing: its owner has something to do.
  local waits = item.type == "order" and open and not Trade.Open(deal, UH.Price.Unit(state.settlement, deal.resource))
  Skin.Apply(row.icon, item.type == "offer" and item.resource or open and deal.resource
    or item.type == "order" and "Orders" or "Transport")
  row.name:SetText(Name(item))
  row.status:SetText(text)
  Kit.Color(row.status, waits and Kit.ORANGE or color)
  local carried = item.type == "haul" and Trade.Haul(deal, UH.Network.Now()) == "carried"
  Kit.Label(row.act, L(carried and "VIEW" or open and "HAUL_CHANGE" or "PUBLISH"))
  row.Mark(open and "Normal" or "Pending")
end

-- The goods to choose from, each with what is carried and its best price, then the heads.
local function BuildDeals(view, kind)
  local goods = GOODS[kind]
  local wide = (WIDE - (#goods - 1) * 8) / #goods
  view.cells = {}
  for index, name in ipairs(goods) do
    local cell = Kit.Choice(view, 12 + (index - 1) * (wide + 8), "", function() Show(kind, name) end, wide, -6, 40)
    Skin.Icon(cell, name, 12, -8, 24)
    Middle(cell, 44, -13, "LEFT"):SetText(L(name))
    cell.best = Middle(cell, wide - 8 - Kit.OVER, -13, "RIGHT")
    cell.below = Middle(cell, 44, -28, "LEFT", Kit.IVORY, SMALL)
    view.cells[name] = cell
  end
  local heads = kind == "order" and { "HEAD_BUYER", "HEAD_UNITS", "HEAD_GET" } or { "HEAD_SELLER", "STOCK", "HEAD_RESALE" }
  Middle(view, 60, 12 - DEALS, "LEFT", Kit.IVORY, SMALL):SetText(L(heads[1]))
  for x, key in pairs({ [UNITS_END] = heads[2], [PRICE_END] = "PRICE", [MONEY] = heads[3] }) do
    Middle(view, 12 + x, 12 - DEALS, "RIGHT", Kit.IVORY, SMALL):SetText(L(key))
  end
  Kit.Line(view, 12, 1 - DEALS, WIDE)
  view.lines = Lines(view, DEALS, DEAL, FillDeal, WriteDeal)
end

-- The transport under way: what it is, where to go now, how long is left.
local function BuildBand()
  local band = Kit.Row(list, 1, 12, -HEAD, WIDE, BAND, function() Choose({ type = "mission" }) end)
  Skin.Icon(band, "Transport", 8, -(BAND - 32) / 2, 32)
  band.name = Middle(band, 48, -(BAND / 2 - 7), "LEFT")
  band.go = Middle(band, 48, -(BAND / 2 + 8), "LEFT", Kit.GOLD)
  band.left = Middle(band, MONEY, -(BAND / 2 - 7), "RIGHT")
  band.reward = Middle(band, MONEY - Kit.OVER, -(BAND / 2 + 8), "RIGHT")
  band.act = Kit.Button(band, LINE - 4 - ACT, -(BAND - 26) / 2, ACT, "", function() Choose({ type = "mission" }) end, false, 26)
  Kit.Line(band, 0, 1 - BAND, WIDE)
  band.Mark("Selected")
  return band
end

local function BuildList(view)
  list = Kit.Panel(view, 0, 0, Kit.WIDTH, Kit.HEIGHT, "Trade", L("TRADE"))
  list.tabs, list.views = {}, {}
  -- Four of 148 with 8 between them: 616, what is left of the title.
  for index, name in ipairs(VIEWS) do
    list.tabs[name] = Kit.Choice(list, Kit.WIDTH - 12 - 616 + (index - 1) * 156, L(TABS[name]), function() Show(name) end, 148)
  end
  list.band = BuildBand()
  -- Goes down to leave its place to the transport: never higher than what is then left.
  list.body = Kit.View(list, 0, -HEAD, Kit.WIDTH, Kit.HEIGHT - HEAD - BAND)
  for _, name in ipairs(VIEWS) do list.views[name] = Kit.View(list.body, 0, 0, Kit.WIDTH, Kit.HEIGHT - HEAD - BAND) end
  BuildDeals(list.views.order, "order")
  BuildDeals(list.views.offer, "offer")
  list.views.haul.lines = Lines(list.views.haul, 0, ENTRY, FillHaul, WriteHaul)
  list.views.own.lines = Lines(list.views.own, 0, ENTRY, FillOwn, WriteOwn)
  list.info = Kit.Info(list, 12, -Kit.HEIGHT + 8 + Kit.INFO, WIDE, 16, 40)
  -- Without any: what will be here, or how to get a business to offer something.
  list.empty = Middle(list, Kit.WIDTH / 2, -220)
  list.more = Middle(list, Kit.WIDTH / 2, -238, "CENTER", Kit.IVORY)
  list.go = Kit.Button(list, (Kit.WIDTH - 240) / 2, -254, 240, L("SEE_SETTLEMENTS"), function() Window.Open("prices") end, true, 34)
end

local RefreshCard

local function BuildCard(view)
  card = Kit.Panel(view, 0, 0, Kit.WIDTH, Kit.HEIGHT)
  Kit.Button(card, 12, -5, 140, L("BACK"), function() Choose(nil) end, false, 26)
  card.lines = {}
  for index = 1, 3 do card.lines[index] = Middle(card, 52, -52 - (index - 1) * 18, "LEFT", Kit.IVORY) end
  Kit.Line(card, 12, -102, Kit.WIDTH - 24)
  card.fields = {}
  local steps = 4 * STEP + 3 * 8
  local left = Kit.WIDTH - 12 - steps
  for index = 1, 4 do
    local y = -FIELDS - (index - 1) * FIELD
    local row = { text = Middle(card, 52, y - 15, "LEFT"), buttons = {} }
    for column = 1, 4 do
      local button
      button = Kit.Button(card, left + (column - 1) * (STEP + 8), y, STEP, "", function()
        if not button.key then return end
        values[button.key] = math.max(button.low, math.min(button.high, values[button.key] + button.step))
        Window.note = nil
        Window.Refresh()
      end)
      row.buttons[column] = button
    end
    -- While it slides, only the card is written again.
    row.slider = Kit.Slider(card, left, y - 38, steps, function(value)
      if not row.key then return end
      values[row.key] = value
      Window.note = nil
      if not RefreshCard() then Window.Refresh() end
    end)
    card.fields[index] = row
  end
  card.result = Middle(card, Kit.WIDTH / 2, -384)
  -- The first action, in gold, stands on the right as the one of a sale does.
  card.actions = {}
  for index = 1, 2 do
    local button
    button = Kit.Button(card, Kit.WIDTH / 2 + (index == 1 and 4 or -204), -400, 200, "", function()
      if not button.run then return end
      button.run()
      Window.Refresh()
    end, index == 1, 34)
    card.actions[index] = button
  end
end

-- What the others offer, by view: the buyers and the sellers by resource, the best price
-- first and what waits last; the transports, the best paid first. And how many of each.
local function Sorted()
  local found, count = { order = {}, offer = {}, haul = {} }, { order = 0, offer = 0, haul = 0 }
  for kind, goods in pairs(GOODS) do for _, name in ipairs(goods) do found[kind][name] = {} end end
  for _, item in ipairs(Deals.Market()) do
    local deal, state = Deal(item)
    local into = found[item.type]
    if item.type == "haul" then
      item.units, item.reward, item.to = deal.units, deal.reward, deal.to
    else
      into = into[item.resource]
      item.price = deal.price
      if item.type == "order" then
        item.units, item.waits = deal.left, not Trade.Open(deal, UH.Price.Unit(state.settlement, item.resource))
      else
        item.units = Trade.Free(state, item.owner, item.resource, Stock(item, state))
      end
    end
    into[#into + 1] = item
    count[item.type] = count[item.type] + 1
  end
  -- Already in a fixed order: the place of each one settles what is equal.
  local function Sort(items, Before)
    for index, item in ipairs(items) do item.rank = index end
    table.sort(items, function(a, b)
      if (a.waits or false) ~= (b.waits or false) then return not a.waits end
      local one, two = Before(a), Before(b)
      if one ~= two then return one < two end
      return a.rank < b.rank
    end)
  end
  for _, items in pairs(found.order) do Sort(items, function(item) return -item.price end) end
  for _, items in pairs(found.offer) do Sort(items, function(item) return item.price end) end
  Sort(found.haul, function(item) return -item.reward end)
  return found, count
end

-- The goods shown first: what brings the most with what is carried, else what has the most offers.
-- Kept once there is something to choose.
local function Advise(kind, lists)
  if wanted[kind] then return wanted[kind] end
  local first, most = GOODS[kind][1], 0
  for _, name in ipairs(GOODS[kind]) do
    local score = #lists[name]
    for _, item in ipairs(kind == "order" and lists[name] or {}) do
      local quote = Deals.QuoteDelivery(item.place, item.owner, item.business, item.slot, UH.Settings.ledger.maxUnits)
      if quote then score = math.max(score, 1e6 + quote.net) end
    end
    if score > most then first, most = name, score end
  end
  if most > 0 then wanted[kind] = first end
  return first
end

local function RefreshBand(mission)
  local band = list.band
  Kit.Shown(band, mission)
  local top = HEAD + (mission and BAND or 0)
  if list.top ~= top then
    list.body:ClearAllPoints()
    list.body:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -top)
    list.top = list.body:IsVisible() and top or nil   -- SetPoint on a hidden frame does not always take
  end
  if not mission then return end
  local business, left = Trade.SOURCE[mission.resource], Minutes(mission.deadline)
  local there
  if mission.loaded then there = UH.Market.Here() == Trade.Where(mission.to)
  else there = UH.Owner.IsHere(mission.place, business) end
  band.name:SetText(L("ROW_MISSION") .. " - " .. Amount(mission.units, mission.resource))
  band.go:SetText(mission.loaded and string.format(L("TO_PLACE"), Kit.Destination(mission.to))
    or string.format(L("LOAD_AT"), At(business, mission.place)))
  band.left:SetText(string.format(L("MINUTES"), left))
  Kit.Color(band.left, left <= 10 and Kit.RED or Kit.WHITE)
  band.reward:SetText(string.format(L("REWARD_IS"), Whole(mission.reward)))
  Act(band, mission.loaded and "DELIVER" or "LOAD", there and true or false)
end

local function RefreshCells(view, kind, lists)
  for name, cell in pairs(view.cells) do
    local best = lists[name][1]
    if best and best.waits then best = nil end
    cell.best:SetText(best and Crowns(Money(best.price)) or "")
    cell.below:SetText(best and L("CARRIED") .. " " .. Whole(UH.Purse.Get(name) or 0)
      or L(kind == "order" and "NO_BUYER" or "NO_SELLER"))
    Kit.Enabled(cell, name ~= wanted[kind])
  end
end

local function RefreshList()
  local core, problem = UH.Core()
  local mission = Deals.Mission()
  local found, count = Sorted()
  RefreshBand(mission)
  for _, name in ipairs(VIEWS) do
    local many = count[name] or 0
    Kit.Label(list.tabs[name], L(TABS[name]) .. (many > 0 and " (" .. many .. ")" or ""))
    Kit.Enabled(list.tabs[name], name ~= mode)
    Kit.Shown(list.views[name], name == mode)
  end

  local view, items, note = list.views[mode], nil, nil
  if mode == "own" then
    items = Deals.Slots()
  elseif mode == "haul" then
    items = found.haul
    note = mission and L("WHY_busy") or string.format(L("HAUL_TIME"), UH.Settings.transport.seconds / 60)
    if #items == 0 then note = nil end
  else
    local resource = Advise(mode, found[mode])
    items = found[mode][resource]
    list.best, list.where = Deals.BestPrice(resource)
    RefreshCells(view, mode, found[mode])
    -- What every price here is compared with. One unit of Gold is paid the same everywhere.
    note = list.where and string.format(L("BEST_PRICE"), string.format("%.2f", list.best),
      resource == "Gold" and L("EVERYWHERE") or (Kit.Place(list.where)))
  end
  local room = (mode == "own" and OWN_ROOM or ROOM) - (mission and BAND or 0) - (GOODS[mode] and DEALS or 0)
  view.lines.Set(items, room)
  rewind = nil
  Kit.Shown(list.info, note)
  list.info:SetText(note or "")

  local none, more = NOTHING[mode], nil
  if mode == "own" then none, more = "NO_BUSINESS", "HOW_TO_BUY"
  elseif count.order + count.offer + count.haul == 0 then none, more = "NO_DEALS", "NO_DEALS_YET" end
  list.empty:SetText(#items == 0 and L(core and none or problem or "LOADING") or "")
  list.more:SetText(#items == 0 and core and more and L(more) or "")
  Kit.Shown(list.go, #items == 0 and core and mode == "own")
end

-- Returns false when the entry is no longer there.
function RefreshCard()
  local item = selected
  if item.type ~= "mission" and not UH.Network.State(item.place) then return false end
  local own = item.type ~= "mission" and item.owner == (UH.Core() and UH.Core().Me())
  local form = own and item.type == "haul"
  Kit.Shown(card, not form)
  Kit.Shown(haul, form)
  if form then return Window.Haul.Refresh(item, values, Name(item)) end
  local spec = { lines = {}, fields = {}, actions = {} }
  if cards[(own and "own" or "") .. item.type](spec, item) == false then return false end
  if selected ~= item then return RefreshCard() end
  card.title:SetText(Name(item))
  for index, text in ipairs(card.lines) do text:SetText(spec.lines[index] or "") end
  for index, row in ipairs(card.fields) do
    local field = spec.fields[index]
    row.text:SetText(field and field.text or "")
    for column, button in ipairs(row.buttons) do
      local step = field and field.kind.steps[column]
      button.key = step and field.key or nil
      if step then
        button.step, button.low, button.high = step, field.low, field.high
        Kit.Label(button, field.kind.names[column])
      end
      Kit.Shown(button, step and true or false)
    end
    -- A number to choose, not one of a list.
    local number = field and field.kind ~= CHOICE
    row.key = number and field.key or nil
    Kit.Shown(row.slider, number)
    if number then row.slider.Set(field.low, field.high, values[field.key]) end
  end
  card.result:SetText(spec.result or "")
  Kit.Color(card.result, spec.refused and Kit.RED or Kit.WHITE)
  for index, button in ipairs(card.actions) do
    local action = spec.actions[index]
    button.run = action and action.run
    if action then
      Kit.Label(button, action.label)
      Kit.Enabled(button, action.on and true or false)
    end
    Kit.Shown(button, action ~= nil)
  end
  return true
end

Window.Page({
  key = "trade",
  label = "TRADE",
  icon = "Trade",
  Build = function(view)
    BuildList(view)
    BuildCard(view)
    haul = Window.Haul.Build(view, function() Choose(nil) end)
  end,
  -- The goods advised follow what is carried when the window opens.
  Reset = function() wanted = {} end,
  -- target: an entry, or { view } for one of the lists.
  Open = function(target)
    if target and target.view then mode, target, rewind = target.view, nil, true end
    selected, values = target, {}
  end,
  Refresh = function()
    if selected and not RefreshCard() then selected = nil end
    Kit.Shown(list, not selected)
    if selected then return end
    card:Hide()
    haul:Hide()
    RefreshList()
  end,
})
