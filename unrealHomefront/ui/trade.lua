local UH = UnrealHomefront
local L, Trade, Deals, Skin, Window = UH.L, UH.Trade, UH.Deals, UH.Skin, UH.Window
local Kit = Window.Kit
local Middle, Whole = Kit.Middle, Kit.Whole

-- Trade between players: who buys, who sells, what is to be carried, what the character
-- publishes, and above them the transport it carries. An entry opens its card: an order or a price
-- (ui/deal.lua), a transport of the character's own (ui/haul.lua) or one to carry (ui/contract.lua).
-- An order of its own opens on the page of its business (ui/order.lua), which comes back here.
-- Under what the character publishes, a second panel: what the others bought, delivered or carried.
local HEAD, BAND = 36, 44       -- the head of the panel; the transport under way, when there is one
local DEAL, ENTRY = 36, 44      -- a buyer or a seller; a transport, or an entry of the character's own
local ACT = 96                  -- the button that ends a line
local WIDE, LINE                -- a list and its bar; a line
local MONEY, PRICE_END, UNITS_END   -- where the columns of a line end
-- Among the buyers, which have one column more: the gain of the order in percent, its price,
-- what the settlement pays, what it still buys.
local GAIN_END, PAID_END, TOWN_END, BUYS_END
local FROM, TAB = 176, 148          -- where the way of a transport starts; the width of a view
-- Under the head, for buyers and sellers: 8 + 40 for the goods, then 24 for the heads; 48
-- more for a second row of goods, three in each.
local DEALS = 72
-- What is left under the head for a list, to the box of 24 with 8 around it; and for the entries of
-- the character's own, to the second panel, 8 lower: its head, four of its lines of 28, then 8.
local ROOM, OWN_ROOM
local ASK = 176                 -- the button that leads to the prices of the settlements

-- Read when the page is made: a phone has its own size (ui/window_mobile.lua), and higher lines.
local function Measure()
  WIDE = Kit.WIDTH - 24
  LINE = WIDE - 8 - Kit.SCROLL
  MONEY = LINE - 4 - ACT - 16   -- 4 from its edge, then 16 before the button
  PRICE_END, UNITS_END = MONEY - 130, MONEY - 240
  GAIN_END = MONEY - 100
  PAID_END, TOWN_END, BUYS_END = GAIN_END - 58, GAIN_END - 150, GAIN_END - 245
  ROOM = Kit.HEIGHT - HEAD - 8 - Kit.INFO - 8
  OWN_ROOM = Kit.HEIGHT - HEAD - 8 - 8 - (36 + 4 * 28 + 8)
  if Kit.Mobile() then
    DEAL, ENTRY = 44, 48
    -- A longer screen spreads the columns.
    local share = Kit.WIDTH / 770
    PRICE_END, UNITS_END = MONEY - math.floor(130 * share), MONEY - math.floor(240 * share)
    GAIN_END = MONEY - math.floor(100 * share)
    PAID_END, TOWN_END = GAIN_END - math.floor(62 * share), GAIN_END - math.floor(162 * share)
    BUYS_END = GAIN_END - math.floor(257 * share)
    FROM, TAB = math.floor(FROM * share), math.floor(TAB * share)
  end
end
local SMALL = "GameFontHighlightSmall"
local VIEWS = { "order", "offer", "haul", "own" }
local TABS = { order = "BUYERS", offer = "SELLERS", haul = "TRANSPORTS", own = "OWN_DEALS" }
local GOODS = { order = { "Iron", "Wood", "Supplies" }, offer = { "Gold", "Iron", "Food", "Wood", "Tools", "Materials" } }
local NOTHING = { order = "NO_ORDER", offer = "NO_OFFER", haul = "NO_HAUL" }

local list, history, deal, haul, contract
local mode = "order"
local wanted = {}   -- the goods looked at among the buyers and among the sellers
local rewind        -- another list is asked for: from its first line
local selected   -- the entry shown, or nil for the list
local values = {}

local function Choose(item)
  if item and item.type == "order" and item.owner == (UH.Core() and UH.Core().Me()) then
    return Window.Open("businesses", { place = item.place, kind = item.business, order = item,
      back = function() Window.Open("trade", { view = mode, still = true }) end })
  end
  UH.Sound.Page()
  selected, values = item, {}
  Window.note = nil
  Window.Refresh()
end

-- From a card to the list, or to the page it was opened from.
local function Leave()
  local back = selected and selected.back
  if back then back() else Choose(nil) end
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

-- The state of an entry in a few words, its colour, and whether it is an order that waits: paid
-- less than the settlement pays, it brings nothing.
local function Status(item)
  local deal, state = Deal(item)
  if item.type == "order" then return Window.Order.Status(deal, state.settlement) end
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
  -- The character's own slots are numbered: what they hold is in their state.
  if item.number then return string.format(L("SLOT_" .. item.type), item.number) .. " - " .. At(item.business, item.place) end
  return string.format(L("ROW_" .. item.type), L(item.resource)) .. " - " .. At(item.business, item.place)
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
    local shown = scroll.Set(#items * height, room)
    if rewind then scroll.Top() end
    return shown
  end
  return lines
end

-- What the button of a line says: what can be done from here now, else only to look. In gold, but
-- for a transport to load or deliver here (list.due): it comes first, and one action is in gold.
local function Act(row, label, now)
  Kit.Label(row.act, L(now and label or "VIEW"))
  Kit.Main(row.act, now and not list.due)
end

local function FillDeal(row, kind)
  row.icon = Skin.Icon(row, nil, 12, -(DEAL - 24) / 2, 24)
  row.name = Middle(row, 48, -(DEAL / 2 - 7), "LEFT")
  row.owner = Middle(row, 48, -(DEAL / 2 + 8), "LEFT", nil, SMALL)
  row.units = Middle(row, kind == "order" and BUYS_END or UNITS_END, -DEAL / 2, "RIGHT")
  if kind == "order" then
    row.town = Middle(row, TOWN_END - Kit.OVER, -DEAL / 2, "RIGHT")
    row.gain = Middle(row, GAIN_END, -DEAL / 2, "RIGHT")
  end
  row.price = Middle(row, (kind == "order" and PAID_END or PRICE_END) - Kit.OVER, -DEAL / 2, "RIGHT")
  row.money = Middle(row, MONEY - Kit.OVER, -DEAL / 2, "RIGHT")
  row.yours = Middle(row, LINE - 4, -DEAL / 2, "RIGHT", Kit.IVORY)
  row.yours:SetText(L("YOURS"))
end

-- Somebody who buys, or sells: how much, at which price, and what the character makes of it.
-- An order of its own has nothing to sell to: no button, the line opens it.
local function WriteDeal(row, item)
  local here, now, money = item.here, nil, nil
  if item.type == "order" then
    -- For what the character carries, once the tax is paid.
    local quote = Deals.QuoteDelivery(item.place, item.owner, item.business, item.slot, UH.Settings.ledger.maxUnits)
    now, money = here and quote ~= nil, quote and Crowns("+" .. Whole(quote.net))
    Act(row, "SELL", now)
    -- To compare with the order: what the settlement of that business pays for one.
    local town = UH.Market.State(item.place)
    local closed = UH.Sale.Refusal(town, item.resource)
    local unit = UH.Sale.Unit(town, item.resource)
    row.town:SetText(closed and L("NOT_BUYING") or Crowns(string.format("%.2f", unit)))
    -- The price is in hundredths of a Crown: divided by the unit, it is in percent of it.
    local gain = not closed and math.floor(item.price / unit - 100 + 0.5)
    row.gain:SetText(gain and string.format("(%+d%%)", gain) or "")
    Kit.Color(row.gain, gain and gain > 0 and not item.waits and Kit.GREEN or Kit.GREY)
    Kit.Fit(row.town, TOWN_END - BUYS_END - 8)
    Kit.Color(row.town, closed and Kit.GREY or Kit.WHITE)
  else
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
  if item.type == "order" then
    -- A long name leaves out the kind of business, which its icon says already.
    Kit.Fit(row.name, BUYS_END)   -- back to its full size before it is measured
    local room = BUYS_END - 48 - (row.units:GetStringWidth() or 0) - 8
    if (row.name:GetStringWidth() or 0) > room then row.name:SetText((Kit.Place(item.place))) end
    Kit.Fit(row.name, room)
  end
  row.price:SetText(Crowns(Money(item.price)))
  row.money:SetText(item.waits and L("WAITING") or money or item.own and "" or "-")
  for _, text in ipairs({ row.name, row.units, row.price }) do Kit.Color(text, item.waits and Kit.GREY or Kit.WHITE) end
  Kit.Color(row.money, money and not item.waits and Kit.GREEN or Kit.GREY)
  Kit.Shown(row.yours, item.own)
  Kit.Shown(row.act, not item.own)
  row.Mark(item.waits and "Pending" or here and "Selected" or "Normal")
end

local function FillHaul(row)
  row.icon = Skin.Icon(row, nil, 8, -(ENTRY - 32) / 2, 32)
  row.name = Middle(row, 48, -(ENTRY / 2 - 7), "LEFT")
  row.owner = Middle(row, 48, -(ENTRY / 2 + 8), "LEFT", Kit.GREY, SMALL)
  row.from = Middle(row, FROM, -(ENTRY / 2 - 7), "LEFT")
  row.to = Middle(row, FROM, -(ENTRY / 2 + 8), "LEFT")
  row.reward = Middle(row, MONEY - Kit.OVER, -ENTRY / 2, "RIGHT", Kit.GREEN)
  row.yours = Middle(row, LINE - 4, -ENTRY / 2, "RIGHT", Kit.IVORY)
  row.yours:SetText(L("YOURS"))
end

-- A transport of its own has nothing to accept: no button, the line opens it.
local function WriteHaul(row, item)
  Skin.Apply(row.icon, item.resource)
  row.name:SetText(Amount(item.units, item.resource))
  row.owner:SetText(item.owner)
  row.from:SetText(string.format(L("LOAD_AT"), At(item.business, item.place)))
  row.to:SetText(string.format(L("TO_PLACE"), Kit.Destination(item.to)))
  row.reward:SetText(Crowns((item.own and "" or "+") .. Whole(item.reward)))
  Kit.Color(row.reward, item.own and Kit.WHITE or Kit.GREEN)   -- its owner pays it
  Act(row)
  Kit.Shown(row.yours, item.own)
  Kit.Shown(row.act, not item.own)
end

local function FillOwn(row)
  row.icon = Skin.Icon(row, nil, 8, -(ENTRY - 32) / 2, 32)
  row.name = Middle(row, 48, -(ENTRY / 2 - 7), "LEFT")
  row.status = Middle(row, 48, -(ENTRY / 2 + 8), "LEFT")
end

local function WriteOwn(row, item)
  local text, color, waits = Status(item)
  Skin.Apply(row.icon, item.holds)
  row.name:SetText(Name(item))
  row.status:SetText(text)
  Kit.Color(row.status, waits and Kit.ORANGE or color)   -- its owner has something to do
  local carried = item.type == "haul" and Trade.Haul((Deal(item)), UH.Network.Now()) == "carried"
  Kit.Label(row.act, L(carried and "VIEW" or "HAUL_CHANGE"))
end

-- In the place of the first entry when the character publishes nothing: why, and where to go.
local GO = 200
local function BuildNone(view)
  local none = Kit.View(view, 12, 0, WIDE, ENTRY)
  Skin.Icon(none, "Trade", 8, -(ENTRY - 32) / 2, 32)
  none.why = Middle(none, 48, -(ENTRY / 2 - 7), "LEFT")
  none.how = Middle(none, 48, -(ENTRY / 2 + 8), "LEFT", Kit.IVORY)
  none.go = Kit.Button(none, LINE - 4 - GO, -(ENTRY - 26) / 2, GO, "", function() Window.Open(none.page) end, true, 26)
  return none
end

local function RefreshNone(core, problem)
  local none, owner = list.none, core and UH.Owner.List()[1]
  none.page = owner and "businesses" or "prices"
  none.why:SetText(L(core and (owner and "NO_OWN_DEAL" or "NO_BUSINESS") or problem or "LOADING"))
  none.how:SetText(core and L(owner and "HOW_TO_OFFER" or "HOW_TO_BUY") or "")
  for _, text in ipairs({ none.why, none.how }) do Kit.Fit(text, LINE - 4 - GO - 16 - 48) end
  Kit.Label(none.go, L(owner and "SEE_BUSINESSES" or "SEE_SETTLEMENTS"))
  Kit.Shown(none.go, core)
  Kit.Main(none.go, not list.due)
end

-- The goods to choose from, each with what is carried and its best price, then the heads.
local function BuildDeals(view, kind)
  local goods = GOODS[kind]
  local wide = (WIDE - 2 * 8) / 3
  local top = DEALS + (math.ceil(#goods / 3) - 1) * 48
  view.cells, view.top = {}, top
  for index, name in ipairs(goods) do
    local cell = Kit.Choice(view, 12 + (index - 1) % 3 * (wide + 8), "", function() Show(kind, name) end, wide,
      -8 - math.floor((index - 1) / 3) * 48, 40)
    Skin.Icon(cell, name, 12, -8, 24)
    -- 60 from the edge of the panel, as the names of the lines.
    Middle(cell, 48, -13, "LEFT"):SetText(L(name))
    cell.best = Middle(cell, wide - 8 - Kit.OVER, -13, "RIGHT")
    cell.below = Middle(cell, 48, -28, "LEFT", Kit.IVORY, SMALL)
    view.cells[name] = cell
  end
  local heads = kind == "order" and { "HEAD_BUYER", "HEAD_UNITS", "HEAD_GET" } or { "HEAD_SELLER", "STOCK", "HEAD_RESALE" }
  Middle(view, 60, 12 - top, "LEFT", Kit.IVORY, SMALL):SetText(L(heads[1]))
  local columns = { [MONEY] = heads[3] }
  columns[kind == "order" and BUYS_END or UNITS_END] = heads[2]
  columns[kind == "order" and PAID_END or PRICE_END] = "PRICE"
  if kind == "order" then columns[TOWN_END] = "HEAD_SETTLEMENT" end
  for x, key in pairs(columns) do
    local head = Middle(view, 12 + x, 12 - top, "RIGHT", Kit.IVORY, SMALL)
    head:SetText(L(key))
    if x == MONEY then Kit.Fit(head, MONEY - (kind == "order" and GAIN_END or PRICE_END) - 6) end
    if x == TOWN_END then Kit.Fit(head, TOWN_END - BUYS_END - 8) end
  end
  Kit.Line(view, 12, 1 - top, WIDE)
  view.lines = Lines(view, top, DEAL, function(row) FillDeal(row, kind) end, WriteDeal)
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

local function SeePrices() Window.Open("prices", "prices") end

local function BuildList(view)
  list = Kit.Panel(view, 0, 0, Kit.WIDTH, Kit.HEIGHT, "Trade", L("TRADE"))
  local tabs = 4 * TAB + 3 * 8
  Kit.Fit(list.title, Kit.WIDTH - 12 - tabs - 52 - 8)
  list.tabs, list.views = {}, {}
  -- Four of 148 with 8 between them: 616, what is left of the title. As much of a longer screen.
  for index, name in ipairs(VIEWS) do
    list.tabs[name] = Kit.Choice(list, Kit.WIDTH - 12 - tabs + (index - 1) * (TAB + 8), L(TABS[name]), function() Show(name) end, TAB)
  end
  list.band = BuildBand()
  -- Goes down to leave its place to the transport: never higher than what is then left.
  list.body = Kit.View(list, 0, -HEAD, Kit.WIDTH, Kit.HEIGHT - HEAD - BAND)
  for _, name in ipairs(VIEWS) do list.views[name] = Kit.View(list.body, 0, 0, Kit.WIDTH, Kit.HEIGHT - HEAD - BAND) end
  BuildDeals(list.views.order, "order")
  BuildDeals(list.views.offer, "offer")
  list.views.haul.lines = Lines(list.views.haul, 0, ENTRY, FillHaul, WriteHaul)
  list.views.own.lines = Lines(list.views.own, 0, ENTRY, FillOwn, WriteOwn)
  list.none = BuildNone(list.views.own)
  -- Its icon and text as the lines above; beside it, around the same middle, the way to all prices.
  list.info = Kit.Info(list, 12, -Kit.HEIGHT + 8 + Kit.INFO, WIDE - ASK - 8, 24, 48)
  list.ask = Kit.Button(list, Kit.WIDTH - 12 - ASK, -Kit.HEIGHT + 8 + Kit.INFO / 2 + 13, ASK, L("SEE_PRICES"), SeePrices, false, 26)
  -- Without any: what will be here.
  local y = Kit.Mobile() and -math.floor((HEAD + Kit.HEIGHT - 63) / 2) or -220
  list.empty = Middle(list, Kit.WIDTH / 2, y)
  list.more = Middle(list, Kit.WIDTH / 2, y - 18, "CENTER", Kit.IVORY)
end

-- What is offered, by view: the buyers, the character too, and the sellers by resource, those
-- marked "You are here" first, then the best price first and what waits last; the transports, the
-- best paid first. And how many of each.
local function Sorted()
  local found, count = { order = {}, offer = {}, haul = {} }, { order = 0, offer = 0, haul = 0 }
  for kind, goods in pairs(GOODS) do for _, name in ipairs(goods) do found[kind][name] = {} end end
  local town, spots = UH.Market.Here(), {}
  for _, spot in ipairs(UH.Owner.Here()) do spots[spot.place .. " " .. spot.kind] = true end
  for _, item in ipairs(Deals.Market(true)) do
    local deal, state = Deal(item)
    local into = found[item.type]
    if item.type == "haul" then
      item.units, item.reward, item.to = deal.units, deal.reward, deal.to
    else
      into = into[item.resource]
      item.price = deal.price
      if item.type == "order" then
        item.here = town == item.place
        item.units, item.waits = deal.left, not Trade.Open(deal, UH.Price.Unit(state.settlement, item.resource))
      else
        item.here = spots[item.place .. " " .. item.business]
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
      if (a.here or false) ~= (b.here or false) then return a.here == true end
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

-- The goods shown first: what brings the most with what is carried, else what has the most offers
-- of the others, else an order of the character.
-- Kept once there is something to choose.
local function Advise(kind, lists)
  if wanted[kind] then return wanted[kind] end
  local first, most = GOODS[kind][1], 0
  for _, name in ipairs(GOODS[kind]) do
    local score = 0
    for _, item in ipairs(lists[name]) do score = score + (item.own and 0.01 or 1) end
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
  list.due = nil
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
  list.due = there and true or nil
end

local function RefreshCells(view, kind, lists)
  for name, cell in pairs(view.cells) do
    -- The best price, wherever it is in the list: the highest buyer, the lowest seller.
    local best, own
    for _, item in ipairs(lists[name]) do
      if item.own then own = true
      elseif not item.waits and (not best or (kind == "order" and item.price > best.price)
        or (kind == "offer" and item.price < best.price)) then best = item end
    end
    cell.best:SetText(best and Crowns(Money(best.price)) or "")
    cell.below:SetText(best and L("CARRIED") .. " " .. Whole(UH.Purse.Get(name) or 0)
      or L(own and "YOURS" or kind == "order" and "NO_BUYER" or "NO_SELLER"))
    Kit.Enabled(cell, name ~= wanted[kind])
  end
end

-- What the character publishes, as high as its lines, and under it what the others did with it.
local function RefreshOwn(core, problem, mission)
  local items, top = Deals.Slots(), HEAD + (mission and BAND or 0)
  local shown = list.views.own.lines.Set(items, OWN_ROOM - (mission and BAND or 0))
  Kit.Shown(list.none, #items == 0)
  if #items == 0 then
    RefreshNone(core, problem)
    shown = ENTRY
  end
  list:SetHeight(top + shown + 8)
  history.Place(top + shown + 8 + 8)
  history.Refresh()
  if rewind then history.scroll.Top() end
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
  Kit.Shown(history, mode == "own")
  Kit.Shown(list.ask, mode ~= "own")   -- there, the one of the second panel
  if mode == "own" then
    RefreshOwn(core, problem, mission)
    rewind = nil
    Kit.Shown(list.info, false)
    list.empty:SetText("")
    list.more:SetText("")
    return
  end
  list:SetHeight(Kit.HEIGHT)

  local view, items, note = list.views[mode], nil, nil
  if mode == "haul" then
    items = found.haul
    note = mission and L("WHY_busy") or string.format(L("HAUL_TIME"), UH.Settings.transport.seconds / 60)
    if #items == 0 then note = nil end
  else
    local resource = Advise(mode, found[mode])
    items = found[mode][resource]
    list.best, list.where = Deals.BestPrice(resource)
    RefreshCells(view, mode, found[mode])
    -- What every price here is compared with.
    note = list.where and string.format(L("BEST_PRICE"), string.format("%.2f", list.best), (Kit.Place(list.where)))
  end
  view.lines.Set(items, ROOM - (mission and BAND or 0) - (view.top or 0))
  rewind = nil
  Kit.Shown(list.info, note)
  list.info:SetText(note or "")
  Kit.Fit(list.info.text, WIDE - ASK - 8 - 48 - 8)

  local none = count.order + count.offer + count.haul == 0 and "NO_DEALS" or NOTHING[mode]
  list.empty:SetText(#items == 0 and L(core and none or problem or "LOADING") or "")
  list.more:SetText(#items == 0 and core and L("NO_DEALS_YET") or "")
end

-- Returns false when the entry is no longer there.
local function RefreshCard()
  local item = selected
  if item.type ~= "mission" and not UH.Network.State(item.place) then return false end
  local own = item.type ~= "mission" and item.owner == (UH.Core() and UH.Core().Me())
  local move = item.type == "haul" or item.type == "mission"
  Kit.Shown(deal, not move)
  Kit.Shown(haul, move and own)
  Kit.Shown(contract, move and not own)
  if not move then
    local text, color, waits
    if own then text, color, waits = Status(item) end
    return Window.Deal.Refresh(item, values, own and { text = text, waits = waits } or nil)
  end
  if own then
    -- Its transport is the one of the destination chosen: not always the slot opened.
    return Window.Haul.Refresh(item, values, function(number, resource)
      return Name({ type = "haul", place = item.place, business = item.business, number = number, resource = resource })
    end)
  end
  return Window.Contract.Refresh(item)
end

Window.Page({
  key = "trade",
  label = "TRADE",
  icon = "Trade",
  Build = function(view)
    Measure()
    Window.Card.Measure()
    BuildList(view)
    history = Window.History(view, Kit.WIDTH, ASK + 4)   -- 8 before the button
    Kit.Button(history, Kit.WIDTH - 12 - ASK, -5, ASK, L("SEE_PRICES"), SeePrices, false, 26)
    deal = Window.Deal.Build(view, Leave)
    haul = Window.Haul.Build(view, Leave)
    contract = Window.Contract.Build(view, Leave, Choose)
  end,
  -- The goods advised follow what is carried when the window opens.
  Reset = function() wanted = {} end,
  -- target: an entry, with back when it returns to another page, or { view, still } for one of the
  -- lists, from its first line unless still.
  Open = function(target)
    if target and target.view then mode, rewind, target = target.view, not target.still, nil end
    selected, values = target, {}
  end,
  Refresh = function()
    if selected and not RefreshCard() then selected = nil end
    Kit.Shown(list, not selected)
    if selected then return history:Hide() end
    deal:Hide()
    haul:Hide()
    contract:Hide()
    RefreshList()
  end,
})
