local UH = UnrealHomefront
local L, Business, Skin, Window = UH.L, UH.Business, UH.Skin, UH.Window
local Kit = Window.Kit
local Middle, Whole = Kit.Middle, Kit.Whole

-- The businesses of the character on one screen: all of them on the left, what can be done
-- here first, then the most urgent; on the right the one chosen, to manage or to buy.
local LIST = 290
local DETAIL = Kit.WIDTH - LIST - 8
local HEAD, ROW, ROOM = 36, 56, 7 * 56   -- of the list: 36 + 392 = 428
-- Down the one chosen: its banner, 58 high with the rim and the line, for a picture of 468 x 55;
-- its state of 64, its stocks to 274 at most, why it stops, then the sale, 146 high. From afar
-- nothing is sold: a second line, then the facts.
local TOP = 58
local STOCKS, SALE, FACTS, FACT = TOP + 64, 300, 320, 36
local LEFT, TEXT, RIGHT = 16, 52, DETAIL - 16   -- where the icons and the texts start, and the values end
local DAY = 86400
local GOODS = {          -- what each one holds, and what is done with it by hand
  mine = { { "Gold", "TAKE" }, { "Iron", "TAKE" } },
  farm = { { "Food", "TAKE" } },
  forest = { { "Wood", "TAKE" } },
  workshop = { { "Iron", "DEPOSIT" }, { "Wood", "DEPOSIT" }, { "Supplies", "DEPOSIT" }, { "Materials", "SELL" } },
  forge = { { "Iron", "DEPOSIT" }, { "Wood", "DEPOSIT" }, { "Supplies", "DEPOSIT" }, { "Tools", "SELL" } },
}
-- What a trade order does instead, from anywhere.
local AWAY = { TAKE = "TRANSPORT", DEPOSIT = "ORDER_GOODS", SELL = "SELL" }
local RANKS = { late = 2, full = 3, empty = 3, active = 4 }   -- 1: here
local COLORS = { full = Kit.ORANGE, empty = Kit.ORANGE, active = Kit.GREEN }

local none, list, detail, owned, offered, chooser
local entries = {}   -- { place, kind, here }, with business, state and status when owned
local order, around   -- the place of each one, kept while the page is open; what was here then
local selected   -- { place, kind }; asked: opened on it, whether it is in the list or not
local opened = false   -- just now: the list goes to the one chosen

local function Key(place, kind)
  return kind .. ":" .. place
end

local function Name(place, kind)
  return L(kind) .. " - " .. (Kit.Place(place))
end

local function Choose(place, kind)
  selected = { place = place, kind = kind }
  chooser.Stop()
  Window.note = nil
  Window.Refresh()
end

-- "420 Gold, 840 Iron"
local function Amounts(output)
  local parts = {}
  for _, resource in ipairs({ "Gold", "Iron", "Food", "Wood", "Tools", "Materials" }) do
    if output[resource] then parts[#parts + 1] = Whole(output[resource]) .. " " .. L(resource) end
  end
  return table.concat(parts, ", ")
end

-- Days until its upkeep is due or, once late, until it is lost.
local function Days(own)
  local left = own.business.paidUntil - UH.Network.Now()
  if own.state == "late" then left = left + UH.Settings.business.graceDays * DAY end
  return math.max(0, left) / DAY
end

-- What keeps it from making more, or nil: "Stock full: Gold, Iron" or "Nothing is
-- made: deposit Wood."
local function Stopped(own)
  for _, reason in ipairs({ { "FULL", UH.Owner.Full(own) }, { "NEEDS", UH.Owner.Missing(own) } }) do
    local names = {}
    for index, resource in ipairs(reason[2]) do names[index] = L(resource) end
    if names[1] then return string.format(L(reason[1]), table.concat(names, ", ")), reason[2][1] end
  end
  return nil
end

-- "Recipe: 3 Iron + 3 Wood = 2.5 Tools."
local function Recipe(kind)
  local P = UH.Settings.production
  return string.format(L("RECIPE"), tostring(P.ironPerCraft), tostring(P.woodPerCraft), tostring(P.privateOutput),
    L(Business.PRODUCT[kind]))
end

-- How many days of work its Iron and Wood allow.
local function Work(stock)
  local P = UH.Settings.production
  return math.min(stock.Iron / P.ironPerCraft, stock.Wood / P.woodPerCraft) * P.privateOutput / P.privateMaxPerDay
end

local function Finish(done, reason, text)
  if done then Window.Say(text) else Window.note = Kit.Reason(reason) end
  Window.Refresh()
end

-- What is listed: those owned, and those that can be bought here. An order once shown stays
-- until the page is opened again or the character is elsewhere: nothing jumps after a payment.
local function Collect()
  local found, places, ranks = {}, {}, {}
  for _, own in ipairs(UH.Owner.List()) do
    own.status = UH.Owner.Status(own)
    found[Key(own.place, own.kind)] = own
    entries[#entries + 1] = own
  end
  for index, one in ipairs(UH.Owner.Here()) do
    local key = Key(one.place, one.kind)
    places[index] = key
    if not found[key] then
      found[key] = one
      entries[#entries + 1] = one
    end
    found[key].here = true
  end
  local here = table.concat(places, " ")
  if here ~= around then order, around = nil, here end
  for index, one in ipairs(entries) do
    local key = Key(one.place, one.kind)
    ranks[one] = order and (order[key] or 1000 + index) or (one.here and 1 or RANKS[one.status]) * 1000 + index
  end
  table.sort(entries, function(a, b) return ranks[a] < ranks[b] end)
  if not order then order = {} end
  for index, one in ipairs(entries) do order[Key(one.place, one.kind)] = index end
end

-- The one shown when none was asked for: owned and here, else the most urgent, else to buy.
local function Settle()
  for _, one in ipairs(entries) do
    if selected and one.place == selected.place and one.kind == selected.kind then return end
  end
  if selected and selected.asked then return end
  local first = entries[1]
  for index = #entries, 1, -1 do if entries[index].business then first = entries[index] end end
  selected = first and { place = first.place, kind = first.kind } or nil
  chooser.Stop()
end

-- The list --------------------------------------------------------------------------

local function MakeRow(index)
  local scroll = list.scroll
  local top, width = (index - 1) * ROW, scroll.body:GetWidth()
  local row = Kit.Row(scroll.body, index, 0, -top, width, ROW, function(self)
    if not scroll.Slid() then Choose(self.one.place, self.one.kind) end
  end)
  -- 8 from the edge of the line, which is lit when chosen or late, then 8 before the texts.
  row.icon = Skin.Icon(row, nil, 8, -(ROW - 32) / 2, 32)
  row.name = Middle(row, 48, -(ROW / 2 - 7), "LEFT")
  row.where = Middle(row, 48, -(ROW / 2 + 8), "LEFT", nil, "GameFontHighlightSmall")
  row.state = Middle(row, width - 4, -(ROW / 2 - 7), "RIGHT")
  row.detail = Middle(row, width - 4, -(ROW / 2 + 8), "RIGHT", nil, "GameFontHighlightSmall")
  scroll.Button(row, top, ROW)
  list.rows[index] = row
  return row
end

local function WriteRow(row, one)
  row.one = one
  row:Show()
  Skin.Apply(row.icon, Kit.ICONS[one.kind])
  row.name:SetText(L(one.kind))
  row.where:SetText(one.here and L("YOU_HERE") or (Kit.Place(one.place)))
  Kit.Color(row.where, one.here and Kit.GOLD or Kit.IVORY)
  local chosen = selected and one.place == selected.place and one.kind == selected.kind
  row.Mark(chosen and "Selected" or one.state == "late" and "Alert" or "Normal")
  local state, detail, color, below = nil, nil, Kit.WHITE, Kit.IVORY
  if not one.business then
    local offer = UH.Owner.Offer(one.place, one.kind)
    state, detail = offer and string.format(L("CROWNS_HELD"), Whole(offer.price)) or "-", L("TO_BUY")
  elseif one.state == "late" then
    -- White: red letters would not be read on the red line.
    state, detail = string.format(L("LOST_IN"), Days(one)), L("STATE_late")
  else
    local days = Days(one)
    state, color = L("STATE_" .. one.status), COLORS[one.status]
    detail, below = string.format(L("PAID_SHORT"), days), days < 1 and Kit.ORANGE or Kit.IVORY
  end
  row.state:SetText(state)
  Kit.Color(row.state, color)
  row.detail:SetText(detail)
  Kit.Color(row.detail, below)
end

local function BuildList(view)
  list = Kit.Panel(view, 0, 0, LIST, Kit.HEIGHT, "Businesses", L("BUSINESSES"))
  list.total = Middle(list, LIST - 12 - Kit.OVER, -18, "RIGHT", Kit.IVORY)
  list.rows = {}
  -- 12 on the left, 4 on the right of the bar.
  list.scroll = Kit.Scroll(list, 12, -HEAD, LIST - 16)
  local first, last = 1, 0
  -- A line is made the first time it is seen, and written only while it is.
  function list.scroll.Seen(from, to, again)
    local top, bottom = math.floor(from / ROW) + 1, math.min(#entries, math.ceil(to / ROW))
    for index = top, bottom do
      if again or index < first or index > last then WriteRow(list.rows[index] or MakeRow(index), entries[index]) end
    end
    first, last = top, bottom
  end
end

local function RefreshList()
  for index, row in pairs(list.rows) do if index > #entries then row:Hide() end end
  list.scroll.Set(#entries * ROW, ROOM)
  if opened then
    list.scroll.Top()
    for index, one in ipairs(entries) do
      if one.place == selected.place and one.kind == selected.kind then list.scroll.Reveal((index - 1) * ROW, ROW) end
    end
    opened = false
  end
  local total = UH.Owner.TotalUpkeep()
  list.total:SetText(total > 0 and string.format(L("PER_WEEK"), Whole(total)) or "")
end

-- The one chosen --------------------------------------------------------------------

local function Start(resource, action)
  local place, kind = selected.place, selected.kind
  local Owner, name = UH.Owner, L(resource)
  local jobs = {
    TAKE = {
      action = "TAKE",
      Quote = function(quantity) return Owner.QuoteTake(place, kind, resource, quantity) end,
      Title = function(quantity) return string.format(L("TAKING"), quantity, name) end,
      Result = function() return nil end,
      Confirm = function(quote) return Owner.Take(place, kind, resource, quote) end,
      Done = function(quote) return string.format(L("TAKEN"), Whole(quote.quantity), name) end,
    },
    DEPOSIT = {
      action = "DEPOSIT",
      Quote = function(quantity) return Owner.QuoteDeposit(place, kind, resource, quantity) end,
      Title = function(quantity) return string.format(L("DEPOSITING"), quantity, name) end,
      Result = function(quote) return string.format(L("DEPOSIT_TAX"), Whole(quote.tax)) end,
      Confirm = function(quote) return Owner.Deposit(place, kind, resource, quote) end,
      Done = function(quote) return string.format(L("DEPOSITED"), Whole(quote.quantity), name, Whole(quote.tax)) end,
    },
    SELL = {
      action = "SELL",
      Quote = function(quantity) return UH.Market.Quote(place, resource, quantity) end,
      Title = function(quantity) return string.format(L("SELLING"), quantity, name) end,
      Result = function(quote) return string.format(L("RECEIVE"), Whole(quote.net), Whole(quote.tax)) end,
      Confirm = function(quote) return UH.Market.Sell(place, resource, quote) end,
      Done = function(quote) return string.format(L("SOLD"), Whole(quote.quantity), name, Whole(quote.net), Whole(quote.tax)) end,
    },
  }
  chooser.Start(jobs[action])
end

-- The trade order of this business for this resource: the one already open, else a free one.
local function Publish(resource)
  local place, kind = selected.place, selected.kind
  local Trade, me = UH.Trade, UH.Core().Me()
  local type = Business.IsLicence(kind) and "haul" or "order"
  local number
  for index, slot in ipairs(Trade.SLOTS) do
    local deal = UH.Deals.Get(place, me, type .. kind .. slot)
    local open = deal and (type == "order" and deal.left >= 1 or type == "haul" and Trade.Haul(deal, UH.Network.Now()) ~= "closed")
    if open and deal.resource == resource then
      number = index
      break
    end
    if not open and not number then number = index end
  end
  number = number or 1
  Window.Open("trade", { type = type, place = place, owner = me, business = kind, slot = Trade.SLOTS[number], number = number,
    resource = resource })
end

-- The stocks of a kind of business, count lines, and what to know under them. recipe: a line
-- before the last one, where what is brought becomes what is sold.
local function BuildStocks(count, high, recipe)
  local band = recipe and 24 or 0
  local tall = count * high + band
  local view = Kit.View(owned, 0, -STOCKS, DETAIL, tall + 48)
  view.rows = {}
  for index = 1, count do
    local top = (index - 1) * high + (recipe and index == count and band or 0)
    local row = Kit.View(view, 0, -top, DETAIL, high)
    Kit.Stripe(row, index, 12, 0, DETAIL - 24, high)
    if index == 1 then Kit.Line(row, 12, 0, DETAIL - 24) end   -- under the state
    row.icon = Skin.Icon(row, nil, LEFT, -(high - 24) / 2, 24)
    row.name = Middle(row, TEXT, -high / 2, "LEFT")
    row.button = Kit.Button(row, RIGHT - 120, -(high - 26) / 2, 120, "", function()
      if row.here then Start(row.resource, row.action) else Publish(row.resource) end
    end, false, 26)
    row.bar = Kit.Gauge(row, 136, -(high - 16) / 2, RIGHT - 120 - 16 - 136)
    row.stock = Middle(row.bar, row.bar:GetWidth() / 2, -8, "CENTER", nil, "GameFontHighlightSmall")
    view.rows[index] = row
  end
  if recipe then
    local top = (count - 1) * high
    Kit.Line(view, 12, -top, DETAIL - 24)
    view.recipe = Middle(view, DETAIL / 2, -top - band / 2, "CENTER", Kit.HEADING)
  end
  view.why = Middle(view, TEXT, -tall - 14, "LEFT", Kit.ORANGE)
  view.go = Middle(view, TEXT, -tall - 32, "LEFT", Kit.IVORY)
  return view
end

local function BuildOwned()
  owned = Kit.View(detail, 0, 0, DETAIL, Kit.HEIGHT)
  -- Its texts are made in the band: in owned, its red light would be drawn over them.
  local band = Kit.View(owned, 12, -TOP, DETAIL - 24, STOCKS - TOP)
  owned.Tint = Kit.Tint(band, DETAIL - 24, STOCKS - TOP)
  owned.state = Middle(band, TEXT - 12, -23, "LEFT", nil, "GameFontNormalLarge")
  owned.days = Middle(band, TEXT - 12, -48, "LEFT")
  owned.pay = Kit.Button(owned, RIGHT - 180, -TOP - 8, 180, "", function()
    local own, price = owned.own, owned.price
    if not own or not price then return end
    local done, reason = UH.Owner.Pay(own.place, own.kind, price)
    Finish(done, reason, string.format(L("PAID_NOW"), Name(own.place, own.kind), Whole(price)))
  end)
  -- The due date never moves: a late week may pay for a few hours only.
  owned.after = Middle(band, RIGHT - 90 - 12, -48, "CENTER", Kit.IVORY)
  owned.licence, owned.factory = BuildStocks(2, 44), BuildStocks(4, 32, true)
  owned.facts = Kit.View(owned, 0, -FACTS, DETAIL, 3 * FACT + 4)
  Kit.Line(owned.facts, 12, 0, DETAIL - 24)
  for index = 1, 3 do
    local top = -4 - (index - 1) * FACT
    owned.facts[index] = { icon = Skin.Icon(owned.facts, nil, LEFT, top - (FACT - 24) / 2, 24),
      text = Middle(owned.facts, TEXT, top - FACT / 2, "LEFT", Kit.IVORY) }
  end
  chooser = Kit.Chooser(owned, -SALE)
end

local function BuildOffer()
  offered = Kit.View(detail, 0, HEAD - TOP, DETAIL, Kit.HEIGHT)   -- its heights are those under a head of 36
  offered.price = Middle(offered, TEXT, -59, "LEFT", nil, "GameFontNormalLarge")
  offered.lines = {}
  for index = 1, 5 do offered.lines[index] = Middle(offered, TEXT, -92 - (index - 1) * 18, "LEFT", Kit.IVORY) end
  offered.warning = Middle(offered, DETAIL / 2, -196)
  offered.buy = Kit.Button(offered, (DETAIL - 300) / 2, -212, 300, "", function()
    local place, kind, offer = selected.place, selected.kind, offered.offer
    if not offer then return end
    local done, reason = UH.Owner.Buy(place, kind, offer)
    Finish(done, reason, string.format(L("BOUGHT"), Name(place, kind), Whole(offer.price)))
  end, true, 34)
  -- What a business not paid for becomes, read before buying.
  offered.rule = { Middle(offered, TEXT, -262, "LEFT", Kit.IVORY), Middle(offered, TEXT, -280, "LEFT", Kit.IVORY) }
  offered.rule[1]:SetText(string.format(L("UPKEEP_EVERY"), UH.Settings.business.upkeepDays))
  offered.rule[2]:SetText(string.format(L("UPKEEP_LOSS"), UH.Settings.business.graceDays))
end

local function RefreshOffer()
  local offer, reason = UH.Owner.Offer(selected.place, selected.kind)
  offered.offer = not reason and offer or nil
  local lines = {}
  if offer then
    if offer.owners then lines[1] = string.format(L("OWNERS"), Whole(offer.owners)) end
    lines[#lines + 1] = string.format(L(offer.owners and "OUTPUT" or "OUTPUT_MOST"), Amounts(offer.output))
    if not offer.owners then lines[#lines + 1] = Recipe(selected.kind) end
    lines[#lines + 1] = string.format(L("UPKEEP_WEEK"), Whole(offer.upkeep))
    local now = UH.Owner.TotalUpkeep()
    if now > 0 then lines[#lines + 1] = string.format(L("UPKEEP_RISE"), Whole(now), Whole(offer.total)) end
    offered.warning:SetText(reason and Kit.Reason(reason) or L("FINAL"))
    Kit.Color(offered.warning, reason and Kit.RED or Kit.ORANGE)
    Kit.Label(offered.buy, string.format(L("BUY"), Whole(offer.price)))
    Kit.Enabled(offered.buy, reason == nil)
  end
  offered.price:SetText(offer and string.format(L("COST"), Whole(offer.price)) or L("LOADING"))
  Kit.Color(offered.price, Kit.WHITE)
  for index, text in ipairs(offered.lines) do text:SetText(lines[index] or "") end
  for _, part in ipairs({ offered.warning, offered.buy, offered.rule[1], offered.rule[2] }) do Kit.Shown(part, offer) end
end

local function RefreshFacts(own)
  local owners, output = UH.Owner.Output(own.place, own.kind)
  local facts = { { Kit.ICONS[own.kind], string.format(L(owners and "OUTPUT" or "OUTPUT_MOST"), Amounts(output)) } }
  if owners then
    facts[2] = { "Population", string.format(L("OWNERS_WITH_YOU"), Whole(owners)) }
    facts[3] = { "Security", Kit.Security(own.place) }
  else
    facts[2] = { "Iron", string.format(L("WORK_LEFT"), Work(own.business.stock)) }
  end
  for index, line in ipairs(owned.facts) do
    local fact = facts[index]
    Kit.Shown(line.icon, fact)
    line.text:SetText(fact and fact[2] or "")
    if fact then Skin.Apply(line.icon, fact[1]) end
  end
end

local function RefreshOwned(own)
  local here, late, licence = UH.Owner.IsHere(own.place, own.kind), own.state == "late", Business.IsLicence(own.kind)
  local status, days = UH.Owner.Status(own), Days(own)
  owned.Tint(late and "RowAlert" or "RowNormal")
  owned.state:SetText(L("STATE_" .. status))
  Kit.Color(owned.state, COLORS[status] or Kit.WHITE)
  owned.days:SetText(string.format(L(late and "LOST_STOCK" or "PAID"), days))
  local price = UH.Owner.Upkeep(own.place, own.kind)
  owned.own, owned.price = own, price
  Kit.Label(owned.pay, price and string.format(L("PAY"), Whole(price)) or L("PAY_DONE"))
  Kit.Enabled(owned.pay, price ~= nil)
  -- One more week from the date due, which is as many days as it had left when late.
  owned.after:SetText(price and string.format(L("PAY_AFTER"), late and days + UH.Settings.business.upkeepDays - UH.Settings.business.graceDays
    or days + UH.Settings.business.upkeepDays) or "")

  chooser.Refresh(here)
  local choosing = chooser.panel:IsShown()
  local why, blocked = Stopped(own)
  local main = (late or not blocked) and owned.pay or nil   -- one action in gold
  local zone, view = UH.Network.Zone(own.place), licence and owned.licence or owned.factory
  Kit.Shown(owned.licence, licence)
  Kit.Shown(owned.factory, not licence)
  for index, row in ipairs(view.rows) do
    local goods = GOODS[own.kind][index]
    Kit.Shown(row, goods ~= nil)
    if goods then
      row.resource, row.action, row.here = goods[1], goods[2], here
      local stock, limit = own.business.stock[row.resource], Business.Limit(own.kind, row.resource, zone)
      Skin.Apply(row.icon, row.resource)
      row.name:SetText(L(row.resource))
      row.stock:SetText(Whole(stock) .. " / " .. Whole(limit))
      -- A full stock stops what is made; a full reserve to work with is good.
      row.bar.Set(limit > 0 and stock / limit or 0, limit - stock < 1 and row.action ~= "DEPOSIT" and "BarFull" or "BarNormal")
      Kit.Label(row.button, L(here and row.action or AWAY[row.action]))
      local on
      if here then
        local amount = row.action == "DEPOSIT" and (UH.Purse.Get(row.resource) or 0) or stock
        on = amount >= 1 and (row.action ~= "SELL" or UH.Market.Buys(own.place, row.resource))
      else
        on = row.action == "DEPOSIT" or row.action == "TAKE" and stock >= 1
      end
      Kit.Enabled(row.button, on)
      if not main and on and row.resource == blocked then main = row.button end
      Kit.Main(row.button, main == row.button and not choosing)
    end
  end
  Kit.Main(owned.pay, (main or owned.pay) == owned.pay and not choosing)
  if view.recipe then view.recipe:SetText(Recipe(own.kind)) end
  view.why:SetText(why or "")
  view.go:SetText(here and "" or L(licence and "GO_TAKE" or "GO_WORK"))
  Kit.Shown(owned.facts, not choosing)
  if not choosing then RefreshFacts(own) end
end

local function RefreshDetail()
  local own = UH.Owner.Get(selected.place, selected.kind)
  local core, icon = UH.Core(), Kit.ICONS[selected.kind]
  local faction = core and Kit.FACTIONS[core.Faction()] or Kit.FACTIONS.A
  detail.Set(faction .. icon, Name(selected.place, selected.kind))
  Skin.Apply(detail.icon, icon)
  Kit.Shown(owned, own)
  Kit.Shown(offered, not own)
  if own then return RefreshOwned(own) end
  chooser.Refresh(false)
  RefreshOffer()
end

-- Without any: how to get one, and where.
local function BuildNone(view)
  none = Kit.Panel(view, 0, 0, Kit.WIDTH, Kit.HEIGHT, "Businesses", L("BUSINESSES"))
  none.empty = Middle(none, Kit.WIDTH / 2, -180)
  none.more = Middle(none, Kit.WIDTH / 2, -198, "CENTER", Kit.IVORY)
  none.go = Kit.Button(none, (Kit.WIDTH - 240) / 2, -214, 240, L("SEE_SETTLEMENTS"), function() Window.Open("prices") end, true, 34)
end

local function RefreshNone()
  local core, problem = UH.Core()
  none.empty:SetText(L(core and "NO_BUSINESS" or problem or "LOADING"))
  none.more:SetText(core and L("HOW_TO_BUY") or "")
  Kit.Shown(none.go, core)
end

Window.Page({
  key = "businesses",
  label = "BUSINESSES",
  icon = "Businesses",
  Build = function(view)
    BuildNone(view)
    BuildList(view)
    detail = Kit.Panel(view, LIST + 8, 0, DETAIL, Kit.HEIGHT, "Mine", "", TOP)
    detail.Set = Kit.Banner(detail, TOP)
    BuildOwned()
    BuildOffer()
  end,
  Open = function(target)
    chooser.Stop()
    order, opened = nil, true
    selected = target and { place = target.place, kind = target.kind, asked = true } or nil
  end,
  Refresh = function()
    entries = {}
    Collect()
    Settle()
    Kit.Shown(none, not selected)
    Kit.Shown(list, selected)
    Kit.Shown(detail, selected)
    if not selected then return RefreshNone() end
    RefreshList()
    RefreshDetail()
  end,
  Alert = function()
    for _, own in ipairs(UH.Owner.List()) do if own.state == "late" then return true end end
    return false
  end,
})
