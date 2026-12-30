local UH = UnrealHomefront
local L, Business, Skin, Window = UH.L, UH.Business, UH.Skin, UH.Window
local Kit = Window.Kit
local Middle, Whole = Kit.Middle, Kit.Whole

-- The businesses of the character on one screen: all of them on the left, what can be done
-- here first, then the most urgent; on the right the one chosen, to manage or to buy.
local LIST = 260
local DETAIL
local HEAD, ROW, ROOM = 36, 56, 7 * 56   -- of the list: 36 + 392 = 428; on a phone all of the height
-- Down the one chosen: its banner, 58 high with the rim and the line, for a picture of 498 x 55, with
-- its name, its state and what is to pay.
-- Then a workshop or a forge: how it works, 64 high; what it makes, 76; the head of its resources, 36;
-- the three of them side by side, 108, to 342. The others: a band of 76 for each of their goods, the
-- head of their zone, 36, and what it does in 62: 232, or 308 for a mine.
-- 8 lower, the history to the bottom: two lines under a workshop, three under a mine, six under the others,
-- with a transport or not: it is told in the band of its goods.
-- A choice of a quantity, 146 high, takes the place of what is under the stocks.
local TOP, CRAFT, SALE = 58, 64, 292
local DROP = 176   -- the button that gives a business up, in the head of its history
local PRODUCT, CELL, PLACE = 76, 108, 62
local LEFT, TEXT, RIGHT = 16, 52, nil   -- where the icons and the texts start, and the values end
-- Where the first picture of a recipe starts, before buying and in a business; the middle of the first
-- and of the second line of the banner.
local GAUGE, WAY, FIRST, SECOND = 136, 84, -20, -42

-- Read when the page is made: a phone has its own size (ui/window_mobile.lua), and higher lines.
local function Measure()
  DETAIL = Kit.WIDTH - LIST - 8
  RIGHT = DETAIL - 16
  if Kit.Mobile() then
    ROOM = Kit.HEIGHT - HEAD - 8
    -- Down a forge: 58 + 64 + 88 + 36 + 118 = 364. Down a mine: 58 + 2 x 88 + 36 + 66 = 336.
    PRODUCT, CELL, PLACE = 88, 118, 66
    GAUGE = math.max(136, math.min(160, math.floor(136 * DETAIL / 502)))   -- a longer name on a long phone
  end
end
local DAY = 86400
local GOODS = {          -- what each one holds, and what is done with it by hand
  mine = { { "Gold", "TAKE" }, { "Iron", "TAKE" } },
  farm = { { "Food", "TAKE" } },
  forest = { { "Wood", "TAKE" } },
  workshop = { { "Iron", "DEPOSIT" }, { "Wood", "DEPOSIT" }, { "Materials", "SELL" }, { "Supplies", "DEPOSIT" } },
  forge = { { "Iron", "DEPOSIT" }, { "Wood", "DEPOSIT" }, { "Tools", "SELL" }, { "Supplies", "DEPOSIT" } },
}
local RANKS = { late = 2, full = 3, empty = 3, active = 4 }   -- 1: here
local COLORS = { late = Kit.RED, full = Kit.ORANGE, empty = Kit.ORANGE, active = Kit.GREEN }

local REFUSED = { stocked = "SALE_STOCKED", poor = "SALE_POOR" }   -- why the settlement buys nothing

local none, list, detail, owned, offered, chooser, history, form
local entries = {}   -- { place, kind, here }, with business, state and status when owned
local order, around   -- the place of each one, kept while the page is open; what was here then
local selected   -- { place, kind }; asked: opened on it, whether it is in the list or not
local opened = false   -- just now: the list goes to the one chosen
local ordering   -- the buy order in the place of the one chosen: { item, values, back }, or nil (ui/order.lua)
local leaving    -- the key of the one the character is about to give up: what is lost is shown first

local function Key(place, kind)
  return kind .. ":" .. place
end

local function Name(place, kind)
  return L(kind) .. " - " .. (Kit.Place(place))
end

local function Choose(place, kind)
  UH.Sound.Page()
  selected, ordering, leaving = { place = place, kind = kind }, nil, nil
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

-- How near a late one is to be lost: 0 when it has just become late, 1 at the end.
local function Urgency(own)
  return math.max(0, 1 - Days(own) / UH.Settings.business.graceDays)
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

-- The recipe in pictures, 24 high, its top at y: [Iron] 3 + [Wood] 3 = [Tools] 2.5. Before buying,
-- its name starts with the texts and what Supplies add follows; in a business it starts the
-- panel, and how much it works follows. recipe.Set(kind, short): the color of the amounts of the
-- resources that are short.
local function BuildRecipe(parent, y, bought)
  local P = UH.Settings.production
  local recipe = Kit.View(parent, 0, y, DETAIL, 24)
  local title = Middle(recipe, bought and LEFT or TEXT, -12, "LEFT", Kit.IVORY)
  title:SetText(L("RECIPE"))
  if bought then Kit.Fit(title, WAY - LEFT - 4) end
  local parts, from, step = {}, bought and WAY or GAUGE, bought and 68 or 72
  for index, amount in ipairs({ P.ironPerCraft, P.woodPerCraft, P.privateOutput }) do
    local x = from + (index - 1) * step   -- an icon, 4, its amount, then the sign between it and the next icon
    parts[index] = { icon = Skin.Icon(recipe, nil, x, 0, 24), amount = Middle(recipe, x + 28, -12, "LEFT") }
    parts[index].amount:SetText(tostring(amount))
    if index < 3 then Middle(recipe, x + 52, -12, "CENTER", Kit.HEADING, "GameFontNormalLarge"):SetText(index == 1 and "+" or "=") end
  end
  local made
  if not bought then
    -- In the middle of the buttons, its title over Supplies -> +50% of what is made: 20 of icon, 4,
    -- 12 of arrow, 4, 36 of text, 4, 20 of icon. The rotated arrow of a texture does not draw here.
    local middle = RIGHT - 60
    Middle(recipe, middle, -2, "CENTER", Kit.IVORY, "GameFontHighlightSmall"):SetText(L("BONUS"))
    Skin.Icon(recipe, "Supplies", middle - 50, -10, 20)
    Middle(recipe, middle - 20, -20, "CENTER", Kit.HEADING):SetText("->")
    Middle(recipe, middle - 10, -20, "LEFT", Kit.GREEN):SetText("+" .. P.supplyBonusPercent .. "%")
    made = Skin.Icon(recipe, nil, middle + 30, -10, 20)
  end
  function recipe.Set(kind, short)
    if made then Skin.Apply(made, Business.PRODUCT[kind]) end
    for index, resource in ipairs({ "Iron", "Wood", Business.PRODUCT[kind] }) do
      Skin.Apply(parts[index].icon, resource)
      Kit.Color(parts[index].amount, short and short[resource] or Kit.WHITE)
    end
  end
  return recipe
end

-- How many days of work its Iron and Wood allow.
local function Work(stock)
  local P = UH.Settings.production
  return math.min(stock.Iron / P.ironPerCraft, stock.Wood / P.woodPerCraft) * P.privateOutput / P.privateMaxPerDay
end

local function Finish(done, reason, text)
  if done then Window.Say(text) else Window.note = Kit.Reason(reason) UH.Sound.Play("refuse") end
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
  if chosen then
    row.Mark("Selected")
  elseif one.state == "late" then
    row.Mark("Urgent", Urgency(one))
  else
    row.Mark("Normal")
  end
  local state, detail, color, paid = nil, nil, Kit.WHITE, nil
  if not one.business then
    local offer = UH.Owner.Offer(one.place, one.kind)
    state, detail = offer and string.format(L("CROWNS_HELD"), Whole(offer.price)) or "-", L("TO_BUY")
  elseif one.state == "late" then
    -- White: red letters would not be read on the lit line.
    state, detail = string.format(L("LOST_IN"), Days(one)), L("STATE_late")
  else
    paid = Days(one)
    state, color = L("STATE_" .. one.status), COLORS[one.status]
    detail = string.format(L("PAID_SHORT"), paid)
  end
  row.state:SetText(state)
  Kit.Color(row.state, color)
  row.detail:SetText(detail)
  local room = row:GetWidth() - 52
  -- The longest names of zones: only how many days, under its state.
  if paid and not Kit.Mobile() and (row.where:GetStringWidth() or 0) + (row.detail:GetStringWidth() or 0) + 8 > room then
    row.detail:SetText(string.format(L("PAID_DAYS"), paid))
  end
  Kit.Beside(row.name, row.state, room)
  Kit.Beside(row.where, row.detail, room)
  if paid then Kit.PaidColor(row.detail, paid, Kit.IVORY) else Kit.Color(row.detail, Kit.IVORY) end
end

local function BuildList(view)
  list = Kit.Panel(view, 0, 0, LIST, Kit.HEIGHT, "Businesses", L("BUSINESSES"))
  list.total = Middle(list, LIST - 12 - Kit.OVER, -18, "RIGHT", Kit.IVORY, Kit.Mobile() and "GameFontHighlightSmall" or nil)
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
  -- Beside the title, in small letters where a language is too long for both; on a phone the title
  -- gives way too.
  local room = LIST - 14 - TEXT - 8
  Kit.Fit(list.title, room)
  if not Kit.Mobile() then
    Kit.Font(list.total, "GameFontHighlight")
    if (list.total:GetStringWidth() or 0) + (list.title:GetStringWidth() or 0) > room then Kit.Font(list.total, "GameFontHighlightSmall") end
    Kit.Color(list.total, Kit.IVORY)
  end
  Kit.Fit(list.total, room - (list.title:GetStringWidth() or 0))
  Kit.Fit(list.title, room - (list.total:GetStringWidth() or 0))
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
      Quote = function(quantity) return UH.Market.Quote(place, resource, quantity, true) end,
      Title = function(quantity) return string.format(L("SELLING"), quantity, name) end,
      sale = true,
      Confirm = function(quote) return UH.Market.Sell(place, resource, quote, nil, true) end,
      Done = function(quote) return string.format(L("SOLD"), Whole(quote.quantity), name, Whole(quote.net), Whole(quote.tax)) end,
    },
  }
  chooser.Start(jobs[action])
end

-- Opens a card of the trade page, whose Back returns to this business.
local function OpenCard(item)
  local place, kind = item.place, item.business
  item.back = function() Window.Open("businesses", { place = place, kind = kind }) end
  Window.Open("trade", item)
end

-- A transport or an order of this business for this resource: the one already open, else a
-- free one.
local function Publish(resource, type)
  local place, kind = selected.place, selected.kind
  local Trade, me = UH.Trade, UH.Core().Me()
  type = type or Business.IsLicence(kind) and "haul" or "order"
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
  local item = { type = type, place = place, owner = me, business = kind, slot = Trade.SLOTS[number], number = number,
    resource = resource }
  if type == "haul" then return OpenCard(item) end
  UH.Sound.Page()
  ordering, Window.note = { item = item, values = {} }, nil
  chooser.Stop()
  Window.Refresh()
end

-- From the order to the page of its business, or to the list it was opened from.
local function Leave()
  local back = ordering and ordering.back
  ordering, Window.note = nil, nil
  UH.Sound.Page()
  if back then back() else Window.Refresh() end
end

-- How a workshop or a forge works: the recipe, for how long it can work and the most it makes; then
-- when the next ones are ready, before a thin gauge.
local WORKS = WAY + 3 * 68 + 8   -- after the recipe: its line, 4 before
local function BuildCraft(parent)
  local craft = Kit.View(parent, 0, -TOP, DETAIL, CRAFT)
  craft.recipe = BuildRecipe(craft, -8, true)
  Skin.Icon(craft, "ResourceDivider", WORKS - 12, -10, 1, 20)
  craft.work = Middle(craft, WORKS, -20, "LEFT", Kit.IVORY)
  craft.most = Middle(craft, RIGHT, -20, "RIGHT", Kit.IVORY)
  craft.next = Middle(craft, LEFT, -48, "LEFT")
  craft.bar = Kit.Bar(craft, WAY, -42, RIGHT - WAY, 12)
  craft.bar.Set(nil, "GaugeGold")
  craft.bar.gauge.loops = true
  Kit.Line(craft, 12, 1 - CRAFT, DETAIL - 24)
  -- It starts after the longest text before it: nothing moves while the time goes by.
  local from = WAY
  function craft.After(length)
    if length + 12 <= from then return end
    from = math.ceil(length + 12)
    craft.bar:ClearAllPoints()
    craft.bar:SetPoint("TOPLEFT", craft, "TOPLEFT", from, -42)
    craft.bar:SetWidth(RIGHT - from)
    craft.bar.gauge.Size(RIGHT - from, 12)
  end
  return craft
end

local function OfferTo(resource)
  OpenCard({ type = "offer", place = selected.place, owner = UH.Core().Me(), business = selected.kind, resource = resource })
end

-- One thing it makes, on a warm light, down from y: its picture, its stock, and what to do with it.
local function BuildProduct(view, y)
  local row, middle = Kit.View(view, 0, -y, DETAIL, PRODUCT), -PRODUCT / 2
  Skin.Icon(row, "ProductLight", 2, 0, DETAIL - 4, PRODUCT - 1, "BACKGROUND"):SetVertexColor(1, 1, 1, 0.45)
  Kit.Line(row, 12, 1 - PRODUCT, DETAIL - 24)
  -- A picture of 40 and its name, its gauge, then its buttons, each 8 from the lines between them.
  -- Under the name and the gauge, 8 from both edges, what is to know about the stock (row.about) or,
  -- with a transport, its two lines (row.sent): what is above then moves up, in the same height.
  local side = math.floor(188 * DETAIL / 502)
  local first, last = math.floor(170 * DETAIL / 502), RIGHT - side - 8
  row.icon = Skin.Icon(row, nil, LEFT, middle + 20, 40)
  row.name, row.room = Middle(row, 64, 0, "LEFT", Kit.WHITE, "GameFontNormalLarge"), first - 64 - 4
  local note = Middle(row, 64, middle - 22, "LEFT", Kit.IVORY)
  row.about, note.room = note, last - 8 - 64
  local divider = Skin.Icon(row, "ResourceDivider", first, -12, 1, PRODUCT / 2 - 6)
  Skin.Icon(row, "ResourceDivider", last, -14, 1, PRODUCT - 28)
  local wide = last - first - 16
  row.bar = Kit.Bar(row, first + 8, middle + 6, wide, 12)
  row.stock, row.space = Middle(row, first + 8 + wide / 2, 0, "CENTER", Kit.WHITE, "GameFontNormalLarge"), wide
  -- Down it with a transport: 8, the stock in 16, 3, the gauge of 12, 6, a cart of 24 beside two lines
  -- 14 apart, 7: 76. On a phone 9, 18, 3, 12, 10, 24 for lines 16 apart, 12: 88.
  local mobile = Kit.Mobile()
  local cart = mobile and -52 or -45
  local sent = Kit.View(row, 0, 0, last - 8, PRODUCT)
  row.sent, sent.room = sent, last - 8 - TEXT
  Skin.Icon(sent, "Transport", LEFT, cart, 24)
  local one, two = cart - 12 + (mobile and 8 or 7), cart - 12 - (mobile and 8 or 7)
  sent.where = Middle(sent, TEXT, one, "LEFT", Kit.WHITE)
  sent.reward = Middle(sent, last - 8 - Kit.OVER, one, "RIGHT")
  sent.status = Middle(sent, TEXT, two, "LEFT", Kit.IVORY, "GameFontHighlightSmall")
  sent.left = Middle(sent, last - 8, two, "RIGHT", Kit.IVORY, "GameFontHighlightSmall")
  function row.Place(hauled)
    Kit.Shown(sent, hauled)
    local stock = hauled and (mobile and -18 or -16) or middle + 18
    local size, name = hauled and 36 or 40, hauled and stock - 7 or middle + 10
    local top = hauled and name + 18 or middle + 20
    row.icon:SetPoint("TOPLEFT", row, "TOPLEFT", LEFT, top)
    row.icon:SetWidth(size)
    row.icon:SetHeight(size)
    row.name:SetPoint("LEFT", row, "TOPLEFT", 64, name)
    row.stock:SetPoint("CENTER", row, "TOPLEFT", first + 8 + wide / 2, stock)
    row.bar:SetPoint("TOPLEFT", row, "TOPLEFT", first + 8, hauled and stock - 12 or middle + 6)
    divider:SetPoint("TOPLEFT", row, "TOPLEFT", first, hauled and -8 or -12)
  end
  row.Place(false)
  -- Two lines of buttons, 8 apart, once grown on a phone too.
  local up, down, half = middle + 30, middle - 4, (side - 8) / 2
  -- The two under it are alike, unless a language needs more for the first; the other keeps 80.
  note:SetText(L("SELL_ORDER"))
  half = math.min(side - 88, math.max(half, math.ceil((note:GetStringWidth() or 0) + 16)))
  if Kit.Mobile() then up, down = middle + 33, middle - 7 end
  row.button = Kit.Button(row, RIGHT - side, up, side, "", function() Start(row.resource, row.action) end, false, 26)
  row.offer = Kit.Button(row, RIGHT - side, down, half, L("SELL_ORDER"), function() OfferTo(row.resource) end, false, 26)
  row.haul = Kit.Button(row, RIGHT - side + half + 8, down, side - half - 8, L("TRANSPORT"), function() Publish(row.resource, "haul") end, false, 26)
  return row
end

-- Written on one line of room: the first of these texts that fits, else the last one.
local function WriteFirst(text, room, ...)
  for index = 1, select("#", ...) do
    text:SetText((select(index, ...)))
    Kit.Fit(text, room)
    if (text:GetStringWidth() or 0) <= room then return end
  end
end

-- Under the stock of what it makes: its transports, waiting or on the way, else where it comes from;
-- and why its button is grey. reason: that of a sale refused here.
local function WriteNote(row, own, free, reason)
  local now, haul, count, units, reward = UH.Network.Now(), nil, 0, 0, 0
  for _, slot in ipairs(UH.Trade.SLOTS) do
    local one = UH.Deals.Get(own.place, own.business.author, "haul" .. own.kind .. slot)
    if one and one.resource == row.resource and UH.Trade.Haul(one, now) ~= "closed" then
      haul, count, units, reward = one, count + 1, units + one.units, reward + one.reward
    end
  end
  local refused, sent = REFUSED[reason or ""], row.sent
  row.Place(haul ~= nil)
  row.about:SetText(haul and "" or L(refused or "MADE_HERE"))
  Kit.Color(row.about, refused and Kit.ORANGE or Kit.IVORY)
  Kit.Fit(row.about)
  if not haul then return end
  sent.reward:SetText(string.format(L("CROWNS_HELD"), Whole(reward)))
  local room = sent.room - 6 - (sent.reward:GetStringWidth() or 0)
  local _, business = UH.Trade.Where(haul.to)
  local where = string.format(L("HAUL_TO"), Whole(units), Kit.Destination(haul.to))
  if count > 1 then where = string.format(L("HAUL_MANY"), count) end
  Kit.Font(sent.where, "GameFontHighlight")
  -- Too long: written smaller, then without the settlement of a business of the character.
  WriteFirst(sent.where, room, where)
  if (sent.where:GetStringWidth() or 0) > room then
    Kit.Font(sent.where, "GameFontHighlightSmall")
    WriteFirst(sent.where, room, where, business and count == 1 and string.format(L("HAUL_TO"), Whole(units), L(business)) or where)
  end
  Kit.Color(sent.where, Kit.WHITE)
  -- Nothing can be sold: why, in the place of what is left and of who carries it.
  sent.left:SetText(refused and "" or string.format(L("STOCK_LEFT"), Whole(free)))
  Kit.Color(sent.left, free < 1 and Kit.ORANGE or Kit.IVORY)
  room = sent.room - (refused and 0 or 6 + (sent.left:GetStringWidth() or 0))
  local carried = count == 1 and UH.Trade.Haul(haul, now) == "carried"
  if refused then WriteFirst(sent.status, room, L(refused))
  elseif carried then
    local left = " - " .. string.format(L("MINUTES"), math.max(0, math.ceil((haul.deadline - now) / 60)))
    WriteFirst(sent.status, room, string.format(L("HAUL_BY"), haul.carrier) .. left, haul.carrier .. left)
  else WriteFirst(sent.status, room, count > 1 and string.format(L("HAUL_UNITS"), Whole(units)) or L("HAUL_WAITING")) end
  Kit.Color(sent.status, refused and Kit.ORANGE or carried and Kit.GOLD or Kit.IVORY)
end

-- One of the three resources it works with, wide: its picture beside its name and its stock, then its
-- gauge and its button. extra: the Supplies, which it can do without, with what they add.
local function BuildCell(view, x, wide, extra)
  local cell = Kit.View(view, x, -PRODUCT - HEAD, wide, CELL)
  local mobile = Kit.Mobile()
  -- Down a cell: 8, three lines 14 apart in 42, 4, the gauge of 12, 8, the button of 26, 8: 108.
  -- On a phone the lines take 46 and the button 32, 8 around it: 118.
  local step, tall = mobile and 15 or 14, mobile and 46 or 42
  local middle = -8 - tall / 2
  cell.cell, cell.room, cell.space = true, wide - 40, wide - 40
  cell.icon = Skin.Icon(cell, nil, 0, middle + 16, 32)
  cell.name = Middle(cell, 40, middle + (extra and step or 9), "LEFT")
  cell.stock = Middle(cell, 40, middle - (extra and step or 9), "LEFT")
  if extra then
    cell.note = Middle(cell, 40, middle, "LEFT", Kit.GREY, "GameFontHighlightSmall")
    cell.note:SetText(L("OPTIONAL"))
    cell.bonus = Middle(cell, 40, middle, "LEFT", nil, "GameFontHighlightSmall")
    cell.bonus:ClearAllPoints()
    cell.bonus:SetPoint("LEFT", cell.note, "RIGHT", 4, 0)
    cell.bonus:SetText("+" .. UH.Settings.production.supplyBonusPercent .. "%")
    Kit.Fit(cell.note, cell.room - 4 - (cell.bonus:GetStringWidth() or 0))
  end
  cell.bar = Kit.Bar(cell, 0, -12 - tall, wide, 12)
  cell.button = Kit.Button(cell, 0, -32 - tall - (mobile and 3 or 0), wide, "", function()
    if cell.here then Start(cell.resource, cell.action) else Publish(cell.resource) end
  end, false, 26)
  return cell
end

-- A workshop or a forge under its recipe: what it makes, then what it works with.
local function BuildFactory()
  local view = Kit.View(owned, 0, -TOP - CRAFT, DETAIL, PRODUCT + HEAD + CELL)
  local head = Kit.View(view, 0, -PRODUCT, DETAIL, HEAD)
  local title = Middle(head, LEFT, -HEAD / 2, "LEFT", Kit.HEADING, "GameFontNormalLarge")
  title:SetText(L("RESOURCES"))
  -- Here, an order for any of them; far away each one has its own, and this says what to do.
  view.order = Kit.Button(head, RIGHT - 112, -5, 112, L("NEW_ORDER"), function() Publish(nil, "order") end, false, 26)
  view.far = Middle(head, RIGHT, -HEAD / 2, "RIGHT", Kit.IVORY)
  function view.Far(far)
    Kit.Shown(view.order, not far)
    view.far:SetText(far and L("GO_WORK") or "")
    Kit.Fit(view.far, RIGHT - LEFT - 12 - (title:GetStringWidth() or 0))
  end
  Kit.Line(head, 12, 1 - HEAD, DETAIL - 24)
  -- Three columns, 25 apart with a line in the middle.
  local wide = math.floor((RIGHT - LEFT - 50) / 3)
  local cells = {}
  view.lines = {}
  for index = 1, 3 do
    local x = LEFT + (index - 1) * (wide + 25)
    cells[index] = BuildCell(view, x, wide, index == 3)
    if index > 1 then view.lines[index - 1] = Skin.Icon(view, "ResourceDivider", x - 13, -PRODUCT - HEAD - 8, 1, CELL - 16) end
  end
  view.product = BuildProduct(view, 0)
  view.rows = { cells[1], cells[2], view.product, cells[3] }   -- the order of GOODS
  return view
end

-- A mine, a farm or a forest: one band for each of its goods, then its zone in three columns.
local function BuildLicence()
  local view = Kit.View(owned, 0, -TOP, DETAIL, 2 * PRODUCT + HEAD + PLACE)
  view.rows = { BuildProduct(view, 0), BuildProduct(view, PRODUCT) }
  local zone = Kit.View(view, 0, -PRODUCT, DETAIL, HEAD + PLACE)
  view.zone = zone
  local title = Middle(zone, LEFT, -HEAD / 2, "LEFT", Kit.HEADING, "GameFontNormalLarge")
  title:SetText(L("ZONE_HEAD"))
  zone.say, zone.room = Middle(zone, RIGHT, -HEAD / 2, "RIGHT", Kit.IVORY), RIGHT - LEFT - 12 - (title:GetStringWidth() or 0)
  Kit.Line(zone, 12, 1 - HEAD, DETAIL - 24)
  zone.cells = Kit.View(zone, 0, -HEAD, DETAIL, PLACE)
  -- 25 between two columns, a line in the middle; the second has the longest name, the third the shortest.
  local x, share = LEFT, (RIGHT - LEFT - 50) / 420
  for index, column in ipairs({ { "MADE_DAY", 140 }, { "OWNERS_SHORT", 156 }, { "SECURITY_LEVEL", 124 } }) do
    local wide = math.floor(column[2] * share)
    local cell = { x = x + 40, room = wide - 40, icon = Skin.Icon(zone.cells, nil, x, 16 - PLACE / 2, 32) }
    cell.name = Middle(zone.cells, cell.x, 0, "LEFT", Kit.IVORY, "GameFontHighlightSmall")
    cell.name:SetText(L(column[1]))
    Kit.Fit(cell.name, cell.room)
    cell.value, cell.more = Middle(zone.cells, cell.x, 0, "LEFT"), Middle(zone.cells, cell.x, 0, "LEFT")
    if index > 1 then Skin.Icon(zone.cells, "ResourceDivider", x - 13, -8, 1, PLACE - 16) end
    zone.cells[index] = cell
    x = x + wide + 25
  end
  return view
end

-- Before a business is given up, in the place of all that is under its banner: what is lost,
-- what the others cost then, and the two choices.
local function BuildLeave()
  local view, middle = Kit.View(owned, 0, -TOP, DETAIL, Kit.HEIGHT - TOP), DETAIL / 2
  local function Line(y, color) return Middle(view, middle, y, "CENTER", color) end
  Middle(view, middle, -40, "CENTER", Kit.HEADING, "GameFontNormalLarge"):SetText(L("ABANDON_ASK"))
  view.lost, view.back, view.deals = Line(-72), Line(-90, Kit.IVORY), Line(-108, Kit.IVORY)
  view.upkeep, view.why = Line(-134, Kit.IVORY), Line(-160, Kit.ORANGE)
  view.back:SetText(L("ABANDON_BACK"))
  view.deals:SetText(L("ABANDON_DEALS"))
  Kit.Button(view, middle - 164, -184, 160, L("CANCEL"), function()
    leaving, Window.note = nil, nil
    Window.Refresh()
  end, false, 34)
  view.confirm = Kit.Button(view, middle + 4, -184, 160, L("ABANDON"), function()
    local own = owned.own
    if not own then return end
    local done, reason = UH.Owner.Abandon(own.place, own.kind)
    -- Another one is shown, and the list is put in order again.
    if done then selected, order, leaving, opened = nil, nil, nil, true end
    Finish(done, reason, string.format(L("ABANDONED"), Name(own.place, own.kind)))
  end, true, 34)
  return view
end

local function RefreshLeave(own)
  local view, lost = owned.leave, {}
  chooser.Stop()
  chooser.Refresh(false)
  Kit.Shown(owned.pay, false)
  owned.plate(0)
  owned.after:SetText("")
  Kit.Shown(owned.craft, false)
  Kit.Shown(owned.licence, false)
  Kit.Shown(owned.factory, false)
  history:Hide()
  detail:SetHeight(Kit.HEIGHT)
  for _, goods in ipairs(GOODS[own.kind]) do
    local units = math.floor(own.business.stock[goods[1]] or 0)
    if units >= 1 then lost[#lost + 1] = Whole(units) .. " " .. L(goods[1]) end
  end
  view.lost:SetText(lost[1] and string.format(L("ABANDON_STOCK"), table.concat(lost, ", ")) or L("ABANDON_EMPTY"))
  Kit.Color(view.lost, lost[1] and Kit.ORANGE or Kit.WHITE)
  local now, after = UH.Owner.UpkeepWithout(own.place, own.kind)
  view.upkeep:SetText(now > 0 and string.format(L("ABANDON_UPKEEP"), Whole(now), Whole(after)) or "")
  local held = UH.Owner.Held(own.place, own.kind)
  view.why:SetText(held and Kit.Reason(held) or "")
  Kit.Enabled(view.confirm, not held)
  for _, line in ipairs({ view.lost, view.back, view.deals, view.upkeep, view.why }) do Kit.Fit(line, DETAIL - 24) end
end

local function BuildOwned()
  owned = Kit.View(detail, 0, 0, DETAIL, Kit.HEIGHT)
  -- On the banner, only when a week can be paid; what it gives under it, on a dark plate.
  owned.pay = Kit.Button(owned, RIGHT - 120, -6, 120, "", function()
    local own, price = owned.own, owned.price
    if not own or not price then return end
    local done, reason = UH.Owner.Pay(own.place, own.kind, price)
    Finish(done, reason, string.format(L("PAID_NOW"), Name(own.place, own.kind), Whole(price)))
  end, false, 26)
  -- The due date never moves: a late week may pay for a few hours only.
  owned.plate = Kit.Plate(owned, RIGHT + 4, -37, 16)
  owned.after = Middle(owned, RIGHT, -45, "RIGHT", Kit.IVORY, "GameFontHighlightSmall")
  owned.craft = BuildCraft(owned)
  owned.licence, owned.factory = BuildLicence(), BuildFactory()
  chooser = Kit.Chooser(owned, -SALE)
  owned.leave = BuildLeave()
end

local function BuildOffer()
  offered = Kit.View(detail, 0, HEAD - TOP, DETAIL, Kit.HEIGHT)   -- its heights are those under a head of 36
  offered.price = Middle(offered, TEXT, -59, "LEFT", nil, "GameFontNormalLarge")
  offered.lines = {}
  -- From one line to the next, and the middle of the warning: a phone has room for more space.
  local step, warning = 18, -204
  if Kit.Mobile() then step, warning = 24, -252 end
  for index = 1, 6 do offered.lines[index] = Middle(offered, TEXT, -92 - (index - 1) * step, "LEFT", Kit.IVORY) end
  offered.recipe = BuildRecipe(offered, -80 - 2 * step)   -- in place of the second to fourth lines
  offered.warning = Middle(offered, DETAIL / 2, warning)
  offered.buy = Kit.Button(offered, (DETAIL - 300) / 2, warning - 16, 300, "", function()
    local place, kind, offer = selected.place, selected.kind, offered.offer
    if not offer then return end
    local done, reason = UH.Owner.Buy(place, kind, offer)
    Finish(done, reason, string.format(L("BOUGHT"), Name(place, kind), Whole(offer.price)))
  end, true, 34)
  -- What a business not paid for becomes, read before buying.
  offered.rule = { Middle(offered, TEXT, warning - 66, "LEFT", Kit.IVORY), Middle(offered, TEXT, warning - 84, "LEFT", Kit.IVORY) }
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
    if not offer.owners then
      lines[2], lines[3], lines[4] = "", "", ""
      offered.recipe.Set(selected.kind)
    end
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
  Kit.Shown(offered.recipe, offer and not offer.owners)
end

-- The name of a column of the zone over its value, or over the two of a mine.
local function WriteCell(cell, icon, value, second)
  Skin.Apply(cell.icon, icon)
  local step = second and 15 or 9
  for index, text in ipairs({ cell.name, cell.value, cell.more }) do
    text:ClearAllPoints()
    text:SetPoint("LEFT", owned.licence.zone.cells, "TOPLEFT", cell.x, -PLACE / 2 + step - (index - 1) * (second and 15 or 18))
  end
  cell.value:SetText(value)
  cell.more:SetText(second or "")
  Kit.Fit(cell.value, cell.room)
  Kit.Fit(cell.more, cell.room)
end

-- Mine, farm and forest: what is made in a day, who shares it and what the zone adds. Above, about
-- when a stock will be full, then which one is; from afar, what to do.
local function RefreshZone(own, here, status, why, covered)
  local zone, goods, limits = owned.licence.zone, GOODS[own.kind], UH.Network.Zone(own.place)
  zone:ClearAllPoints()
  zone:SetPoint("TOPLEFT", owned.licence, "TOPLEFT", 0, -#goods * PRODUCT)
  Kit.Shown(zone.cells, not covered)
  local owners, output = UH.Owner.Output(own.place, own.kind)
  local made, left = {}, nil
  for index, one in ipairs(goods) do
    local resource = one[1]
    local each = output[resource] or 0
    made[index] = Whole(each) .. " " .. L(resource)
    if each > 0 and status ~= "late" then
      local days = math.max(0.1, (Business.Limit(own.kind, resource, limits) - own.business.stock[resource]) / each)
      left = math.min(left or days, days)
    end
  end
  zone.say:SetText(not here and L("GO_TAKE") or why or left and string.format(L("FULL_IN"), left) or "")
  Kit.Color(zone.say, here and why and Kit.ORANGE or Kit.IVORY)
  Kit.Fit(zone.say, zone.room)
  WriteCell(zone.cells[1], Kit.ICONS[own.kind], made[1], made[2])
  WriteCell(zone.cells[2], "Population", Whole(owners))
  -- What it adds to the production follows the security.
  local cell, level = zone.cells[3], UH.Owner.Security(own.place)
  local percent = UH.Security.Percent(level)
  WriteCell(cell, "Security", string.format(L("PERCENT"), percent))
  Kit.HappinessColor(cell.value, percent)
  cell.more:ClearAllPoints()
  cell.more:SetPoint("LEFT", cell.value, "RIGHT", 6, 0)
  cell.more:SetText("(+" .. string.format(L("PERCENT"), Kit.SecurityBonus(level)) .. ")")
  Kit.Fit(cell.more, cell.room - 6 - (cell.value:GetStringWidth() or 0))
end

-- Stopped, why takes the place of the next ones and of their gauge.
local function RefreshCraft(own, status, why)
  local craft, P, stock = owned.craft, UH.Settings.production, own.business.stock
  local short = {}
  for _, resource in ipairs(UH.Owner.Full(own)) do short[resource] = Kit.ORANGE end
  for _, resource in ipairs(UH.Owner.Missing(own)) do short[resource] = Kit.RED end
  craft.recipe.Set(own.kind, short)
  craft.most:SetText(string.format(L("MOST"), Whole(P.privateMaxPerDay * (stock.Supplies > 0 and 1 + P.supplyBonusPercent / 100 or 1))))
  Kit.Fit(craft.most, 88)
  local coming = status == "active" and UH.Owner.Next(own)
  Kit.Shown(craft.bar, coming)
  craft.bar.Set(coming and coming.share or 0)
  craft.next:SetText(coming and string.format(L("BATCH"), Whole(coming.units), Kit.Clock(coming.left)) or why or "")
  Kit.Color(craft.next, coming and Kit.WHITE or Kit.GREY)
  Kit.Fit(craft.next, RIGHT - LEFT)
  if coming then craft.After(LEFT + (craft.next:GetStringWidth() or 0)) end
  craft.work:SetText(coming and string.format(L("WORK"), Work(stock)) or "")
  Kit.Fit(craft.work, RIGHT - WORKS - 12 - (craft.most:GetStringWidth() or 0))
end

-- The state of the business and until when it is paid, under its name in the banner. Returns
-- where they end.
local function RefreshState(own, status)
  local days = Days(own)
  detail.state:SetText(L("STATE_" .. status))
  Kit.Color(detail.state, COLORS[status] or Kit.WHITE)
  detail.days:SetText(string.format(L(status == "late" and "LOST_STOCK" or "PAID"), days))
  if status == "late" then Kit.Color(detail.days, Kit.WHITE) else Kit.PaidColor(detail.days, days, Kit.WHITE) end
  local price = UH.Owner.Upkeep(own.place, own.kind)
  owned.own, owned.price = own, price
  Kit.Shown(owned.pay, price)
  if price then Kit.Label(owned.pay, string.format(L("PAY"), Whole(price))) end
  -- One more week from the date due, which is as many days as it had left when late.
  owned.after:SetText(price and string.format(L("PAY_AFTER"), days + UH.Settings.business.upkeepDays
    - (status == "late" and UH.Settings.business.graceDays or 0)) or "")
  local after = price and (owned.after:GetStringWidth() or 0) or 0
  owned.plate(price and after + 8 or 0)
  local from = TEXT + (detail.state:GetStringWidth() or 0) + 8
  Kit.Fit(detail.days, (price and RIGHT - after - 12 or RIGHT) - from)
  return from + (detail.days:GetStringWidth() or 0)
end

local function RefreshOwned(own, status)
  Kit.About(own.place .. own.kind)
  local asked = leaving == Key(own.place, own.kind)
  Kit.Shown(owned.leave, asked)
  if asked then
    return RefreshLeave(own)
  end
  local here, late, licence = UH.Owner.IsHere(own.place, own.kind), own.state == "late", Business.IsLicence(own.kind)
  chooser.Refresh(here)
  local choosing = chooser.panel:IsShown()
  local covered = choosing and not Kit.Mobile()   -- on a phone the choice has a sheet over the page
  local why, blocked = Stopped(own)
  local main = (late or not blocked) and owned.price and owned.pay or nil   -- one action in gold
  local zone, view = UH.Network.Zone(own.place), licence and owned.licence or owned.factory
  local short = {}
  for _, resource in ipairs(UH.Owner.Missing(own)) do short[resource] = true end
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
      Kit.Fit(row.name, row.room)
      row.stock:SetText(Whole(stock) .. " / " .. Whole(limit))
      if row.space then Kit.Fit(row.stock, row.space) end
      Kit.Color(row.stock, short[row.resource] and Kit.RED or Kit.WHITE)
      if row.bonus then Kit.Color(row.bonus, stock > 0 and Kit.GREEN or Kit.GREY) end
      -- A full stock stops what is made; a full reserve to work with is good.
      row.bar.Set(limit > 0 and stock / limit or 0, limit - stock < 1 and row.action ~= "DEPOSIT" and "BarFull" or "BarNormal")
      Kit.Label(row.button, L(row.action == "SELL" and "SELL_TO" or row.action == "DEPOSIT" and not here and "ORDER_GOODS" or row.action))
      if row.cell then   -- the choice of a quantity takes their place
        Kit.Shown(row.bar, not covered)
        Kit.Shown(row.button, not covered)
      end
      local on, quote, reason
      -- What is set aside for a transport is not there to be sold or taken.
      local free = row.about and UH.Trade.Free(UH.Network.State(own.place), own.business.author, row.resource, stock)
      if not here then
        on = row.action == "DEPOSIT"   -- its order
      elseif row.action == "DEPOSIT" then
        on = (UH.Purse.Get(row.resource) or 0) >= 1
      else
        on = free >= 1
        if on and row.action == "SELL" then
          quote, reason = UH.Market.Quote(own.place, row.resource, UH.Settings.ledger.maxUnits, true)
          on = quote ~= nil
        end
      end
      Kit.Enabled(row.button, on)
      if row.about then WriteNote(row, own, free, reason) end
      row.on = on
      -- Full and far away, a player can carry it.
      if not main and row.resource == blocked then main = on and row.button or licence and row.haul or nil end
    end
  end
  -- Nothing urgent: what it makes.
  for _, row in ipairs(view.rows) do
    if not main and row.haul and row:IsShown() and row.on then main = row.button end
  end
  for _, row in ipairs(view.rows) do
    Kit.Main(row.button, main == row.button and not choosing)
    if row.haul then Kit.Main(row.haul, main == row.haul and not choosing) end
  end
  Kit.Main(owned.pay, main == owned.pay and not choosing)
  Kit.Shown(owned.craft, not licence)
  if not licence then
    RefreshCraft(own, status, why)
    view.Far(not here)
    for _, line in ipairs(view.lines) do line:SetHeight(covered and 42 or CELL - 16) end
  end
  if licence then RefreshZone(own, here, status, why, covered) end
  -- The choice of a quantity takes the place of the history.
  local bottom = licence and TOP + #GOODS[own.kind] * PRODUCT + HEAD + PLACE or TOP + CRAFT + PRODUCT + HEAD + CELL
  detail:SetHeight(covered and Kit.HEIGHT or bottom)
  Kit.Shown(history, not covered)
  if not covered then
    history.Place(bottom + 8)
    history.Refresh(own.place, own.kind)
  end
end

local function RefreshDetail()
  local own = UH.Owner.Get(selected.place, selected.kind)
  local core, icon = UH.Core(), Kit.ICONS[selected.kind]
  local faction = core and Kit.FACTIONS[core.Faction()] or Kit.FACTIONS.A
  Skin.Apply(detail.icon, icon)
  Kit.Shown(owned, own)
  Kit.Shown(offered, not own)
  local status, reach = own and UH.Owner.Status(own), nil
  if own then
    reach = RefreshState(own, status)
  else
    detail.state:SetText(L("TO_BUY"))
    Kit.Color(detail.state, Kit.IVORY)
    detail.days:SetText("")
  end
  detail.Set(faction .. icon, Name(selected.place, selected.kind), reach)
  Kit.Fit(detail.title, (own and owned.price and RIGHT - 120 - 8 or RIGHT) - TEXT)
  if own then return RefreshOwned(own, status) end
  detail:SetHeight(Kit.HEIGHT)
  history:Hide()
  chooser.Refresh(false)
  RefreshOffer()
end

-- Without any: how to get one, and where.
local function BuildNone(view)
  none = Kit.Panel(view, 0, 0, Kit.WIDTH, Kit.HEIGHT, "Businesses", L("BUSINESSES"))
  -- On a phone in the middle under the head: 7 above the first line, 70 below.
  local y = Kit.Mobile() and -math.floor((HEAD + Kit.HEIGHT - 63) / 2) or -180
  none.empty = Middle(none, Kit.WIDTH / 2, y)
  none.more = Middle(none, Kit.WIDTH / 2, y - 18, "CENTER", Kit.IVORY)
  none.go = Kit.Button(none, (Kit.WIDTH - 240) / 2, y - 34, 240, L("SEE_SETTLEMENTS"), function() Window.Open("prices") end, true, 34)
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
    Measure()
    BuildNone(view)
    BuildList(view)
    detail = Kit.Panel(view, LIST + 8, 0, DETAIL, Kit.HEIGHT, "Mine", "", TOP)
    detail.Set = Kit.Banner(detail, TOP)
    detail.title:ClearAllPoints()
    detail.title:SetPoint("LEFT", detail, "TOPLEFT", TEXT, FIRST)
    detail.state = Middle(detail, TEXT, SECOND, "LEFT")
    detail.days = Middle(detail, TEXT, SECOND, "LEFT")
    detail.days:ClearAllPoints()
    detail.days:SetPoint("LEFT", detail.state, "RIGHT", 8, 0)
    local under = Kit.View(view, LIST + 8, 0, DETAIL, Kit.HEIGHT)
    history = Window.History(under, DETAIL, DROP + 8)
    history.drop = Kit.Button(history, DETAIL - 12 - DROP, -5, DROP, L("ABANDON_THIS"), function()
      local own = owned.own
      if not own then return end
      leaving, Window.note = Key(own.place, own.kind), nil
      chooser.Stop()
      Window.Refresh()
    end, false, 26)
    BuildOwned()
    BuildOffer()
    form = Window.Order.Build(view, LIST + 8, DETAIL, Leave)
  end,
  -- target: { place, kind }, with order, one of Deals.Slots, and back to show its buy order.
  Open = function(target)
    chooser.Stop()
    ordering = target and target.order and { item = target.order, values = {}, back = target.back } or nil
    order, opened, leaving = nil, true, nil
    selected = target and { place = target.place, kind = target.kind, asked = true } or nil
  end,
  Refresh = function()
    entries = {}
    Collect()
    Settle()
    Kit.Shown(none, not selected)
    Kit.Shown(list, selected)
    if not selected then ordering = nil end
    -- Shown first: a hidden frame does not always take its place.
    Kit.Shown(form, ordering)
    if ordering and not Window.Order.Refresh(ordering.item, ordering.values) then
      ordering = nil
      form:Hide()
    end
    Kit.Shown(detail, selected and not ordering)
    if not selected then
      history:Hide()
      return RefreshNone()
    end
    RefreshList()
    if ordering then return history:Hide() end
    RefreshDetail()
  end,
  Alert = function()
    for _, own in ipairs(UH.Owner.List()) do if own.state == "late" then return true end end
    return false
  end,
})
