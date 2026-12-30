local UH = UnrealHomefront
local Sale, Settlement, Money, Tavern, Skin, Window = UH.Sale, UH.Settlement, UH.Money, UH.Tavern, UH.Skin, UH.Window
local Kit = Window.Kit
local L = UH.L
local Middle, Whole, Short = Kit.Middle, Kit.Whole, Kit.Short
local SMALL = "GameFontHighlightSmall"

-- Every settlement of the faction, as cards or with its prices, then one of them with
-- its state and, on the spot, the sale.
local ROWS = 8
-- The list of prices: a line of words and the heads, 24 each, then 8 x 44: 400 of 414. When there
-- are more, 7 x 44, 8 and the buttons of the pages, 30 high: 394.
local COLUMN, PRICES, PRICED, SEVEN = nil, 48, 44, 7
-- Leave 80 per price (72 for a crown and 0.00 CR, plus 8) at the narrowest page width.
local PLACE = 770 - 2 * 16 - 7 * 80 - 8
local HEADS = -36   -- the middle of the heads
-- The settlement itself on the left, what it buys on the right, and the width inside its margins.
local SIDE, GAP = 236, 8
local RIGHT, BOX, INNER = SIDE + GAP, nil, nil
local HEAD = 36   -- the head of a panel
-- Down the right: 36 + 24 + 7 x 32 = 284, 8, then the sale, 146 high, ends 12 above the edge. In its
-- place, two lines of words from HINT.
local ROW, SALE, HINT = 32, 292, 312
local SHOWN = { "Food", "Wood", "Iron", "Gold", "Supplies", "Tools", "Materials" }
local function Crowns(text) return string.format(L("CROWNS_HELD"), text) end
local NATURE = { "Wood", "Food", "Iron", "Gold" }
-- The height of a card, from one to the next, and the middle of its line of figures:
-- 36 + 8 + 4 x 93 + 3 x 8 = 440.
local CARD, STEP, FIGURES = 93, 101, -73
-- Cards on a page when all of them do not hold on one: the buttons take the last line.
local FEWER = 6

local list, town, chooser
local mode, page = "cards", 1
local selected   -- the settlement shown, or nil for the list
local part = "stock"   -- of the settlement shown: its stocks and prices, "production", "private", "tavern" or "patron"
-- Who buys one resource: the businesses scroll, then the settlement itself, always seen. Above
-- them three choices and the heads: 36 + 8 + 40 + 24 = 108. What is left for the businesses:
-- 108 + 168 + 32 = 308, 8, a box of 24, 8, and the mission board at 348. While a sale is
-- being chosen: 108 + 144 + 32 = 284, 8 above it.
local BUYER, BUYER_WIDTH, BUYER_TOP, BUYER_ROOM, BUYER_LESS = 32, nil, 108, 168, 144
local BOARD = 348
-- A public installation; what is on its left ends at GAUGE_END, what can be sold is after it.
local PUBLIC, GAUGE_END = 80, nil

-- Read when the page is made: a phone has its own size (ui/window_mobile.lua). There the lines are
-- higher, for the finger, and a sale is chosen over the page: 36 + 24 + 7 x 35 = 305, 8, two lines
-- of words 16 apart, 29 high, 8, then the mission board, of 92 and 8.
local function Measure()
  COLUMN = math.floor((Kit.WIDTH - 2 * 16 - PLACE - 8) / #SHOWN)
  BOX = Kit.WIDTH - RIGHT
  INNER = BOX - 24
  if Kit.Mobile() then
    BOARD = Kit.HEIGHT - 100
    ROW = math.min(48, math.floor((BOARD - 105) / 7))
    HINT = 75 + 7 * ROW   -- the middle of the first one
    PUBLIC = math.floor((HINT - 15 - HEAD) / 3)
    BUYER = 36
    BUYER_ROOM = BOARD - BUYER_TOP - BUYER - 40
    BUYER_LESS = BUYER_ROOM
  end
  BUYER_WIDTH, GAUGE_END = INNER - 8 - Kit.SCROLL, INNER - 114
end
-- A place across the right panel, given for a width of 502.
local function Across(x) return math.floor(x * INNER / 502 + 0.5) end
local TRADED = { "Iron", "Wood", "Supplies" }   -- what a private business buys
local SOLD_PUBLIC = { "Iron", "Wood", "Gold" }   -- what the public businesses buy
local wanted = "Iron"

local function Choose(id)
  UH.Sound.Page()
  selected, part = id, "stock"
  chooser.Stop()
  Window.note = nil
  Window.Refresh()
end

-- The picture of a settlement, or the one of its faction.
local function PictureOf(id)
  return UH.Textures[id] and id or Kit.FACTIONS[UH.World.settlements[id].faction]
end

local function OnPicture(text)
  text:SetShadowOffset(1, -1)
  text:SetShadowColor(0, 0, 0, 1)
  return text
end

local function Figure(card, icon, x, color)
  local picture = Skin.Icon(card, icon, x, FIGURES + 12, 24, 24, "OVERLAY")
  return OnPicture(Middle(card, x + 32, FIGURES, "LEFT", color)), picture
end

local function BuildCard(view, index)
  local width = (Kit.WIDTH - 32) / 2
  local card = Kit.Card(view, 12 + (index - 1) % 2 * (width + 8), -8 - math.floor((index - 1) / 2) * STEP, width, CARD,
    function(self) Choose(self.id) end)
  card.name = Kit.Letters(card, 12, -13, width - 24, 11, "LEFT", nil, true)
  card.zone = Middle(card, 12, -36, "LEFT", Kit.IVORY, SMALL)
  -- Top right, on the line of the name: 6 from the edges of the picture.
  card.party, card.Plate = Middle(card, width - 12 - Kit.OVER, -19, "RIGHT", Kit.GOLD, SMALL), Kit.Plate(card, width - 8 - Kit.OVER, -10, 18)
  -- A thread of gold above the figures, lost on the right.
  local thread = Skin.Icon(card, nil, 12, -56, width - 24, 1, "OVERLAY")
  thread:SetTexture("Interface\\Buttons\\WHITE8X8")
  thread:SetGradientAlpha("HORIZONTAL", 1, 0.8, 0.35, 0.75, 1, 0.8, 0.35, 0)
  -- The people first, then their happiness and the treasury.
  card.homes = Figure(card, "Population", 12, Kit.WHITE)
  card.trend = Kit.PopulationArrow(card, card.homes, "OVERLAY")
  card.happiness, card.mask = Figure(card, "HappinessNeutral", 172, Kit.WHITE)
  card.treasury = Figure(card, "Treasury", 254, Kit.WHITE)
  return card
end

-- Where a column of prices ends: the last one 16 from the edge.
local function ColumnEnd(column) return Kit.WIDTH - 16 - (#SHOWN - column) * COLUMN end

local function BuildRow(view, index)
  local row = Kit.Row(view, index, 12, -PRICES - (index - 1) * PRICED, Kit.WIDTH - 24, PRICED, function(self) Choose(self.id) end)
  local center, middle = 4 + PLACE / 2, -PRICED / 2
  row.scene = Skin.Icon(row, nil, center - PRICED / 2, 0, PRICED)
  row.scene:SetVertexColor(0.36, 0.36, 0.36)
  row.name = OnPicture(Middle(row, center, middle + 7, "CENTER", Kit.HEADING))
  row.zone = OnPicture(Middle(row, center, middle - 8, "CENTER", Kit.IVORY, SMALL))
  row.prices = {}
  for column in ipairs(SHOWN) do row.prices[column] = Middle(row, ColumnEnd(column) - 12 - Kit.OVER, middle, "RIGHT") end
  return row
end

local function BuildList(view)
  list = Kit.Panel(view, 0, 0, Kit.WIDTH, Kit.HEIGHT, "Settlements", L("TITLE"))
  list.views, list.choices, list.pages = {}, {}, {}
  for index, name in ipairs({ "cards", "prices" }) do
    local view = Kit.View(list, 0, -HEAD, Kit.WIDTH, Kit.HEIGHT - HEAD)
    -- Under the last card of a page, or the last line of prices.
    list.views[name], list.pages[name] = view, Kit.Pages(view, name == "cards" and -8 - FEWER / 2 * STEP or -PRICES - SEVEN * PRICED - 8,
      function(step) page = page + step end)
    list.choices[name] = Kit.Choice(list, Kit.WIDTH - 12 - 196 - (2 - index) * 204, L(name == "cards" and "TITLE" or "PRICE_LIST"), function()
      mode = name
      Window.Refresh()
    end)
  end
  local prices = list.views.prices
  Middle(prices, 52, -12, "LEFT", Kit.IVORY, SMALL):SetText(L("PRICES"))
  list.heads = {}
  for index, name in ipairs(SHOWN) do
    -- Over the middle of a price, about 68 wide, until RefreshPrices knows the widest one.
    local head = Middle(prices, ColumnEnd(index) - 34, HEADS, "CENTER", Kit.IVORY, SMALL)
    head:SetText(Skin.TextIcon(name) .. " " .. L(name))
    Kit.Fit(head, COLUMN - 8)
    list.heads[index] = head
  end
  Kit.Line(prices, 12, 1 - PRICES, Kit.WIDTH - 24)
  list.cards, list.rows = {}, {}
  for index = 1, ROWS do
    list.cards[index] = BuildCard(list.views.cards, index)
    list.rows[index] = BuildRow(prices, index)
  end
  list.empty = Middle(list, Kit.WIDTH / 2, -HEAD - (Kit.HEIGHT - HEAD) / 2)
end

-- What a quantity of Iron or Wood sold to the public forge or workshop will make, and
-- the other one it takes.
local function Outcome(kind, name, quantity)
  local P = UH.Settings.production
  local own, other = P.ironPerCraft, P.woodPerCraft
  if name == "Wood" then own, other = other, own end
  local crafts = quantity / own
  return Whole(crafts * P.publicOutput), L(Settlement.PRODUCT[kind]), Whole(crafts * other), L(name == "Wood" and "Iron" or "Wood")
end

-- kind: the public installation it is for alone, or nil.
local function Sell(name, kind)
  local id = selected
  chooser.Start({
    action = "SELL",
    Quote = function(quantity) return UH.Market.Quote(id, name, quantity) end,
    Title = function(quantity, quote)
      if kind then return string.format(L("SELLING_TO"), L(kind), quantity, L(name), Outcome(kind, name, quote and quote.quantity or 0)) end
      return string.format(L("SELLING"), quantity, L(name))
    end,
    sale = true,
    Confirm = function(quote) return UH.Market.Sell(id, name, quote, kind) end,
    Done = function(quote)
      local text = string.format(L("SOLD"), Whole(quote.quantity), L(name), Whole(quote.net), Whole(quote.tax))
      return kind and L(kind) .. " - " .. text or text
    end,
  })
end

-- The first business the character can sell to, or nil.
local function Best(list)
  for _, buyer in ipairs(list) do if not buyer.own then return buyer end end
end
local function Offer(buyer, quantity)
  return UH.Deals.QuoteDelivery(buyer.place, buyer.owner, buyer.business, buyer.slot, quantity or UH.Settings.ledger.maxUnits)
end
local function NameOf(buyer) return L(buyer.business) .. " (" .. buyer.owner .. ")" end

local function SellTo(buyer)
  local name = buyer.resource
  chooser.Start({
    action = "SELL",
    Quote = function(quantity) return Offer(buyer, quantity) end,
    sale = true,
    Title = function(quantity, quote)
      local text = string.format(L("SELLING_PRIVATE"), quantity, L(name), NameOf(buyer))
      if not quote then return text end
      -- Only for the same quantity: the settlement may not buy all of it.
      local public = UH.Market.Quote(buyer.place, name, quote.quantity)
      if not public or public.quantity ~= quote.quantity or public.net >= quote.net then return text end
      return text .. string.format(L("MORE_THAN"), Whole(quote.net - public.net))
    end,
    Confirm = function(quote) return UH.Deals.Deliver(buyer.place, buyer.owner, buyer.business, buyer.slot, quote) end,
    Done = function(quote)
      return string.format(L("DELIVERED_ORDER"), Whole(quote.quantity), L(name), Whole(quote.net), Whole(quote.tax))
    end,
  })
end

local function Show(name)
  part = name
  town.parts.private.list.Top()
  town.parts.patron.list.Top()
  chooser.Stop()
  Window.note = nil
end

-- What it takes to start the party is said while the player chooses.
local function SellToTavern()
  local id = selected
  chooser.Start({
    action = "SELL",
    Quote = function(quantity) return UH.Party.Quote(id, quantity) end,
    Title = function(quantity, quote)
      local text, tavern = string.format(L("SELLING_TAVERN"), quantity, L("Food")), UH.Party.State(id)
      if not quote or not tavern or tavern.food + quote.quantity < tavern.size or tavern.left then return text end
      return text .. " - " .. L("STARTS_PARTY")
    end,
    sale = true,
    Confirm = function(quote) return UH.Party.Sell(id, quote) end,
    Done = function(quote)
      return L("TAVERN") .. " - " .. string.format(L("SOLD"), Whole(quote.quantity), L("Food"), Whole(quote.net), Whole(quote.tax))
    end,
  })
end

-- From the stocks: straight to the settlement, unless a business pays more. The player then
-- chooses among all the buyers. The Tavern takes the Food the settlement has enough of.
local function SellBest(name)
  if name == "Food" and not UH.Market.Buys(selected, name) then
    Show("tavern")
    return SellToTavern()
  end
  local list = UH.Deals.Buyers(selected)[name]
  local best = list and Best(list)
  if not best or not Offer(best) then return Sell(name) end
  Show("private")
  wanted = name
  Window.Refresh()
end

-- What the character carries first, then where the gain is the highest.
local function Advise()
  local lists, most = UH.Deals.Buyers(selected), 0
  wanted = "Iron"
  for _, name in ipairs(TRADED) do
    local best = Best(lists[name])
    local score = best and best.gain + ((UH.Purse.Get(name) or 0) >= 1 and 1e6 or 0) or 0
    if score > most then wanted, most = name, score end
  end
end

-- "320 / 5.6k" on its gauge, in the middle unless left says where it starts.
local function StockBar(parent, x, y, width, left)
  local bar = Kit.Gauge(parent, x, y, width)
  bar.text = Kit.Middle(bar, left or width / 2, -8, left and "LEFT" or "CENTER", nil, "GameFontHighlightSmall")
  return bar
end
-- Sales made before hearing of the others are all kept, so a stock may pass its limit
-- until it is used: it then reads as full.
local function SetStock(bar, stock, limit)
  stock = math.min(stock, limit)
  bar.text:SetText(Short(stock) .. " / " .. Short(limit))
  Kit.Level(bar, stock / limit)
end

-- Work under way, not a stock with its colors: always grey, with the time left at its end.
local function Work(bar, right)
  bar.Set(nil, "BarWork")
  bar.gauge.loops = true
  bar.wait = Kit.Middle(bar, right, -8, "RIGHT", nil, "GameFontHighlightSmall")
end

-- One public installation: its picture and name, a gauge that says what it measures, a
-- line under it, and on the right what can be sold to it. The product it makes, if any,
-- stands before its gauge.
local function BuildInstallation(view, index, icon, name, resources, kind)
  local product = Settlement.PRODUCT[kind]
  local card = Kit.View(view, 12, -(index - 1) * PUBLIC, INNER, PUBLIC)
  Kit.Stripe(card, index, 0, 0, INNER, PUBLIC)
  Skin.Icon(card, icon, 8, -8, 32)
  card.name = Middle(card, 48, -16, "LEFT")
  card.name:SetText(L(name))
  local x = product and 68 or 48
  card.bar = StockBar(card, x, -32, GAUGE_END - x, product and 8)
  if product then Skin.Icon(card.bar, product, -20, 0, 16) end
  -- On a phone the line before it may be two, and so may this one.
  card.below = (kind and Middle or Kit.Sentence)(card, 48, Kit.Mobile() and (kind and -70 or -60) or -62, unpack(kind and { "LEFT", Kit.IVORY, SMALL }
    or { INNER - 114 - 48, "LEFT", Kit.IVORY, SMALL }))
  card.sell = {}
  local step = Kit.Mobile() and 40 or 34   -- a button of 32 or 26, and 8
  for row, resource in ipairs(resources) do
    -- One in the middle of the line, or two with 8 between them.
    local y = -(PUBLIC - 26 - (#resources - 1) * step) / 2 - (row - 1) * step
    Skin.Icon(card, resource, INNER - 106, y - 1, 24)
    card.sell[resource] = Kit.Button(card, INNER - 74, y, 70, L("SELL"), function() Sell(resource, kind) end, true, 26)
  end
  return card
end

local function BuildProduction(sale)
  local view = Kit.View(sale, 0, -HEAD, BOX, 3 * PUBLIC)
  view.cards = {}
  for index, kind in ipairs(Settlement.PUBLIC) do
    local card = BuildInstallation(view, index, Kit.ICONS[kind], kind, Settlement.RAW, kind)
    local stock = Middle(card, 252, -16, "RIGHT", Kit.IVORY, SMALL)
    stock:SetText(string.format(L("PRODUCT_STOCK"), L(Settlement.PRODUCT[kind])))
    Kit.Beside(stock, card.name, 252 - 48)
    Skin.Icon(card, Settlement.PRODUCT[kind], 256, -8, 16)
    card.stock = StockBar(card, 276, -8, GAUGE_END - 276)
    Work(card.bar, GAUGE_END - 68 - 8)
    card.idle = Kit.Sentence(card, 48, Kit.Mobile() and -34 or -40, GAUGE_END - 48, "LEFT", Kit.ORANGE)   -- in the place of the gauge
    -- Right after the words, whatever their length: a picture and a number each.
    card.below:SetText(L("SET_ASIDE_" .. kind))
    card.aside = {}
    local last = card.below
    for _, resource in ipairs(Settlement.RAW) do
      local icon = Skin.Icon(card, resource, 0, 0, 16)
      icon:ClearAllPoints()
      icon:SetPoint("LEFT", last, "RIGHT", 8, 0)
      last = Kit.Write(card, SMALL)
      last:SetPoint("LEFT", icon, "RIGHT", 4, 0)
      card.aside[resource] = last
    end
    view.cards[kind] = card
  end
  view.mint = BuildInstallation(view, 3, "Mint", "MINT", { "Gold" })
  view.mint.today = Middle(view.mint, GAUGE_END, -16, "RIGHT", Kit.IVORY, SMALL)
  -- In the place of the Gold bought today while the Mint strikes.
  view.mint.strike = StockBar(view.mint, 48, -32, GAUGE_END - 48, 8)
  Work(view.mint.strike, GAUGE_END - 48 - 8)
  return view
end

-- A line of the list; without index, the one of the settlement.
local function BuildBuyer(parent, x, y, index, click)
  local row, middle = Kit.View(parent, x, y, BUYER_WIDTH, BUYER), -BUYER / 2
  if index then Kit.Stripe(row, index, 0, 0, BUYER_WIDTH, BUYER) else row.line = Kit.Line(row, 0, 0, BUYER_WIDTH) end
  row.icon = Skin.Icon(row, nil, 4, -(BUYER - 24) / 2, 24)
  row.name = Middle(row, 40, middle, "LEFT")
  row.units = Middle(row, Across(248), middle, "RIGHT")
  row.price = Middle(row, Across(340) - Kit.OVER, middle, "RIGHT")
  row.gain = Middle(row, Across(396), middle, "RIGHT", Kit.GREEN)
  row.sell = Kit.Button(row, BUYER_WIDTH - 74, -(BUYER - 26) / 2, 70, L("SELL"), click, false, 26)
  return row
end
-- The line of the business at this place, made once.
local function BuyerRow(view, index)
  local row, top = view.rows[index], (index - 1) * BUYER
  if row then return row end
  row = BuildBuyer(view.list.body, 0, -top, index, function()
    SellTo(view.rows[index].buyer)
    view.list.Reveal(top, BUYER)   -- the sale leaves less room
  end)
  -- In its place on the player's own order: the page of that business.
  row.view = Kit.Button(row, BUYER_WIDTH - 74, -(BUYER - 26) / 2, 70, L("VIEW"), function()
    local buyer = view.rows[index].buyer
    Window.Open("businesses", { place = buyer.place, kind = buyer.business })
  end, false, 26)
  view.list.Button(row.sell, top + (BUYER - 26) / 2, 26)
  view.list.Button(row.view, top + (BUYER - 26) / 2, 26)
  view.rows[index] = row
  return row
end

-- One resource at a time, who buys it: the businesses from the best price down, then the
-- settlement, so that the prices are compared where the player sells.
local function BuildPrivate(sale)
  local view = Kit.View(sale, 0, 0, BOX, BOARD)
  local wide = (INNER - 16) / 3
  view.cells, view.rows = {}, {}
  for index, name in ipairs(TRADED) do
    local cell = Kit.Choice(view, 12 + (index - 1) * (wide + 8), "", function()
      Show("private")
      wanted = name
      Window.Refresh()
    end, wide, -HEAD - 8, 40)
    local text = Kit.Mobile() and 36 or 44
    Skin.Icon(cell, name, text - 32, -8, 24)
    cell.name = Middle(cell, text, -13, "LEFT")
    cell.name:SetText(L(name))
    cell.gain = Middle(cell, wide - 8, -13, "RIGHT", Kit.GREEN)
    cell.below = Middle(cell, text, -28, "LEFT", Kit.IVORY, SMALL)
    cell.left = wide - text - 6
    view.cells[name] = cell
  end
  local heads = 12 - BUYER_TOP
  Middle(view, 52, heads, "LEFT", Kit.IVORY, SMALL):SetText(L("HEAD_BUYER"))
  Middle(view, 12 + Across(248), heads, "RIGHT", Kit.IVORY, SMALL):SetText(L("HEAD_UNITS"))
  Middle(view, 12 + Across(340), heads, "RIGHT", Kit.IVORY, SMALL):SetText(L("PRICE"))
  Kit.Line(view, 12, 1 - BUYER_TOP, BUYER_WIDTH)
  view.list = Kit.Scroll(view, 12, -BUYER_TOP, INNER)
  view.settlement = BuildBuyer(view, 12, -BUYER_TOP, nil, function() Sell(wanted) end)
  view.hint = Kit.Info(view, 12, -BUYER_TOP - BUYER_ROOM - BUYER - 8, INNER, 16, 40)   -- as the lines above
  return view
end

-- The Tavern, in blocks apart from each other: its state, the two sales side by side, an arrow
-- between them, then all that the party gives. The frame tells the step: gold for the one that
-- matters now, grey for a closed one.
-- Down: 52 + 92 + 8 + 92 = 244, and 36 + 244 = 280. Across: 2 x 243 + 16 = 502.
local BLOCK, BLOCK_TOP = 92, -52
local BLOCK_FACE = { now = "RowSelected", normal = "RowNormal", closed = "RowPending" }
local function Block(view, x, y, width, icon, title)
  local block = Kit.View(view, x, y, width, BLOCK)
  local face = Skin.Box(block, "RowNormal", Skin.CARD)
  Skin.Icon(block, icon, 12, -8, 24)
  block.title = Middle(block, 44, -20, "LEFT")
  block.title:SetText(L(title))
  function block.Mark(state)
    Skin.Face(face, BLOCK_FACE[state])
    Kit.Color(block.title, state == "now" and Kit.HEADING or state == "closed" and Kit.GREY or Kit.WHITE)
  end
  return block
end
-- A figure of the party, a word under it. font: small when the word is only its name.
local function Gain(block, x, icon, font)
  Skin.Icon(block, icon, x + 12, -50, 24)
  local value, word = Middle(block, x + 44, -54, "LEFT"), Middle(block, x + 44, -71, "LEFT", Kit.IVORY, font)
  return value, word
end
local function BuildTavern(panel)
  local SALE_WIDTH = (INNER - 16) / 2
  local view = Kit.View(panel, 0, -HEAD, BOX, 244)
  Skin.Icon(view, Kit.ICONS.tavern, 12, -8, 32)
  view.title = Middle(view, 56, -16, "LEFT", Kit.WHITE, "GameFontNormalLarge")
  view.what = Middle(view, 56, -35, "LEFT", Kit.IVORY)
  local function Sold(x, icon, title, click)
    local block = Block(view, x, BLOCK_TOP, SALE_WIDTH, icon, title)
    block.done = Skin.Icon(block, "Check", SALE_WIDTH - 12 - 16, -12, 16)
    Kit.Fit(block.title, SALE_WIDTH - 44 - 28 - 4)   -- up to the check
    block.what = Middle(block, 12, -44, "LEFT", Kit.IVORY)
    block.bar = StockBar(block, 12, -61, SALE_WIDTH - 24 - 70 - 8)
    block.sell = Kit.Button(block, SALE_WIDTH - 12 - 70, -56, 70, L("SELL"), click, false, 26)
    return block
  end
  view.stock = Sold(12, "Food", "TAVERN_STOCK", function() Sell("Food") end)
  view.gauge = Sold(12 + SALE_WIDTH + 16, Kit.ICONS.tavern, "TAVERN_GAUGE", SellToTavern)
  Skin.Icon(view, "Next", 12 + SALE_WIDTH, BLOCK_TOP - (BLOCK - 16) / 2, 16)
  -- 150 + 152 + 200 = 502: the homes say what to sell, in longer words.
  local party = Block(view, 12, BLOCK_TOP - BLOCK - 8, INNER, Kit.ICONS.tavern, "TAVERN_PARTY")
  Kit.Line(party, 12, -36, INNER - 24)
  party.people, party.peopleWord = Gain(party, 0, "Population", SMALL)
  party.growth, party.growthWord = Gain(party, Across(150), "TrendUp", SMALL)
  party.homes, party.homesWord = Gain(party, Across(302), "Housing")
  for _, x in ipairs({ 150, 302 }) do Skin.Icon(party, "ResourceDivider", Across(x), -47, 1, 30) end
  view.party = party
  return view
end

-- The mission board, under what the settlement buys.
local function BuildBoard(sale)
  local board = Kit.View(sale, 0, -BOARD, BOX, Kit.HEIGHT - BOARD - 8)
  Kit.Line(board, 12, 0, INNER)
  Skin.Icon(board, "Hunting", 16, -4, 24)
  Middle(board, 52, -16, "LEFT", Kit.HEADING):SetText(L("HUNT"))
  local mobile = Kit.Mobile()
  board.security = Middle(board, BOX - 12, -16, "RIGHT", Kit.IVORY, SMALL)
  local H = UH.Settings.hunt
  board.about = string.format(L("HUNT_RULE"), H.monsters, UH.Hunt.EACH, UH.Settings.security.perMission)
  board.rule = Kit.Sentence(board, 52, -34, BOX - 64, "LEFT", Kit.IVORY)
  board.status = Middle(board, 52, mobile and -74 or -63, "LEFT")
  board.button = Kit.Button(board, BOX - 12 - 150, mobile and -59 or -48, 150, "", function()
    if UH.Hunt.Current() then
      if UH.Hunt.GiveUp() then Window.Say(L("HUNT_LEFT")) end
    else
      local done, reason = UH.Hunt.Accept(selected)
      if done then Window.Say(L("HUNT_ACCEPTED")) else Window.note = Kit.Reason(reason) UH.Sound.Play("refuse") end
    end
    Window.Refresh()
  end)   -- not in gold: the main action of the page is to sell
  return board
end

-- The picture of the settlement at the head of its panel, its name across the middle
-- in a soft shade. The foot melts into the panel, closed by a thread of gold.
local function BuildBanner(side)
  local wide = SIDE - 24
  local picture, link = Kit.Picture(side, 12, -8, wide, 76)
  local banner = Kit.View(link, 0, 0, wide, 76)
  -- From the colour and alpha at the top to the ones at the foot, as this client draws it.
  local function Wash(y, height, r, g, b, top, foot)
    local wash = Skin.Icon(banner, nil, 0, y, wide, height, "BACKGROUND")
    wash:SetTexture("Interface\\Buttons\\WHITE8X8")
    wash:SetGradientAlpha("VERTICAL", r, g, b, top, r, g, b, foot)
  end
  Wash(-12, 26, 0, 0, 0, 0, 0.75)
  Wash(-38, 26, 0, 0, 0, 0.75, 0)
  Wash(-54, 22, 0.106, 0.11, 0.118, 0, 1)   -- the colour of the panel
  -- Lost at both ends.
  for index = 1, 2 do
    local thread = Skin.Icon(banner, nil, wide / 2 + (index - 2) * 80, -73, 80, 1)
    thread:SetTexture("Interface\\Buttons\\WHITE8X8")
    thread:SetGradientAlpha("HORIZONTAL", 1, 0.8, 0.35, index == 1 and 0 or 0.9, 1, 0.8, 0.35, index == 1 and 0.9 or 0)
  end
  local patron = Middle(banner, wide / 2, -61, "CENTER", Kit.GOLD, SMALL)
  patron:SetShadowOffset(1, -1)
  patron:SetShadowColor(0, 0, 0, 1)
  patron.room = wide - 16
  return picture, Kit.Letters(banner, 8, -30, wide - 16, 17, "CENTER", nil, true), patron
end

-- On the left the settlement itself, on the right what it buys.
local function BuildTown(view)
  town = Kit.View(view, 0, 0, Kit.WIDTH, Kit.HEIGHT)
  local side, LINE, CELL = Kit.Panel(town, 0, 0, SIDE, Kit.HEIGHT), 36, 26
  local mobile = Kit.Mobile()
  -- On a phone the zone takes two lines, for larger numbers: 320, 24, 2 x 26 = 396, 8, then the
  -- button, 46 high with the edge. What a higher screen gives goes to the seven lines.
  if mobile then
    local more = math.floor((Kit.HEIGHT - 450) / 7)
    LINE, CELL = math.min(44, LINE + more), math.min(44, CELL + more)
  end
  town.picture, town.title, town.patron = BuildBanner(side)
  local function Id() return selected end
  -- From its number down to the treasury, each on a line. All end 12 from the edge.
  local function Fact(icon, label, y, over) return Kit.Fact(side, icon, L(label), y, LINE, SIDE - 12 - (over or 0)) end
  local population, _, people = Fact("Population", "PEOPLE", -92)
  town.population, town.help = population, Kit.PopulationHelp(side, people, Id)
  town.trendIcon = Kit.PopulationArrow(side, population)
  town.populationBar = Kit.PopulationBar(side, 44, -92 - LINE, SIDE - 56, Id)
  town.trend = Middle(side, 44, -120 - LINE, "LEFT")   -- keeps its place when there is nothing to say
  local top = -132 - LINE
  town.homes = Fact("Housing", "HOMES", top)
  local happiness, mask, happy = Fact("HappinessNeutral", "HAPPINESS", top - LINE)
  town.happiness, town.mask, town.happinessHelp = happiness, mask, Kit.HappinessHelp(side, happy, Id)
  local security, _, safe = Fact("Security", "SECURITY_LEVEL", top - 2 * LINE)
  town.security, town.securityHelp = security, Kit.SecurityHelp(side, safe, Id)
  town.treasury = Fact("Treasury", "TREASURY", top - 3 * LINE, Kit.OVER)
  top = top - 4 * LINE - 8
  Kit.Line(side, 12, top, SIDE - 24)
  Middle(side, SIDE / 2, top - 14, "CENTER", Kit.IVORY, SMALL):SetText(L("ZONE"))
  town.nature = {}
  local columns = mobile and 2 or #NATURE
  local wide = (SIDE - 24) / columns
  for index, resource in ipairs(NATURE) do
    local x = 12 + (index - 1) % columns * wide
    local y = mobile and top - 24 - CELL * (math.floor((index - 1) / columns) + 0.5) or top - 40
    Skin.Icon(side, resource, x, y + 12, 24)
    town.nature[resource] = Middle(side, x + (mobile and 32 or 28), y, "LEFT", nil, not mobile and SMALL or nil)
    town.nature[resource].room = wide - 32
  end
  local half = (SIDE - 24 - 8) / 2
  Kit.Button(side, 12, -Kit.HEIGHT + 42, half, L("BACK"), function() Choose(nil) end)

  local panel = Kit.Panel(town, RIGHT, 0, BOX, Kit.HEIGHT)
  -- The four views of the head of the panel, and the one of the patron, about the settlement itself.
  town.choices = { patron = Kit.Choice(side, 20 + half, L("PATRON"), function()
    Show("patron")
    Window.Refresh()
  end, half, -Kit.HEIGHT + 42, 30) }
  -- As wide as their words need, 8 apart: 84 + 2 x 150 + 94 + 3 x 8 = 502.
  local x, share, wide = 12, (INNER - 24) / 478, { 84, 150, 150, 94 }
  if Kit.Mobile() then wide = { 72, 162, 164, 80 } end
  for index, one in ipairs({ { "stock", "STOCK" }, { "production", "PRODUCTION" }, { "private", "PRIVATE" }, { "tavern", "TAVERN" } }) do
    one[3] = wide[index]
    town.choices[one[1]] = Kit.Choice(panel, x, L(one[2]), function()
      Show(one[1])
      if part == "private" then Advise() end
      Window.Refresh()
    end, one[3] * share)
    x = x + one[3] * share + 8
  end
  local sale = Kit.View(panel, 0, 0, BOX, SALE)
  town.parts = { stock = sale, production = BuildProduction(panel), private = BuildPrivate(panel), tavern = BuildTavern(panel),
    patron = Window.Patron.Build(panel, HEAD, BOX, mobile and BOARD - 8 - Window.Patron.FOOT or SALE, function()
      chooser.Start(Window.Patron.Job(selected))
    end) }
  -- Tight: the texts start as in a narrow panel. Where each column of numbers ends.
  local NAME, BAR, STOCK = 44, Across(126), Across(86)
  local USED, RESERVE, PRICE, CARRIED = Across(248), Across(300), Across(380), Across(432)
  local heads = { PER_DAY = USED, RESERVE = RESERVE, PRICE = PRICE, CARRIED = CARRIED }
  -- On a phone the letters are larger: what is carried goes under the name, and what is used a day
  -- under the days left, each with its words. The names start as the sentences under them.
  if mobile then
    NAME, BAR, STOCK, RESERVE, PRICE = 52, Across(150), Across(94), Across(336), Across(432)
    heads = { RESERVE = RESERVE, PRICE = PRICE }
  end
  local named, bought = BAR - NAME - (mobile and 8 or 4), RESERVE - BAR - STOCK - 8   -- the room of a name, and of Gold's words
  local first, second = mobile and 8 or 0, mobile and -8 or 0   -- the two lines, from the middle
  Middle(sale, BAR + STOCK / 2, -HEAD - 12, "CENTER", Kit.IVORY, SMALL):SetText(L("STOCK"))
  for key, x in pairs(heads) do
    Middle(sale, x, -HEAD - 12, "RIGHT", Kit.IVORY, SMALL):SetText(L(key))
  end
  Kit.Line(sale, 12, -HEAD - 23, INNER)
  town.rows = {}
  for index, name in ipairs(SHOWN) do
    local top = -HEAD - 24 - (index - 1) * ROW
    local y = top - ROW / 2   -- its middle
    Kit.Stripe(sale, index, 12, top, INNER, ROW)
    Skin.Icon(sale, name, 16, y + 12, 24)
    local label = Middle(sale, NAME, y + first, "LEFT")
    label:SetText(L(name))
    Kit.Fit(label, named)
    local row = { price = Middle(sale, PRICE - Kit.OVER, y, "RIGHT"),
      carried = mobile and Middle(sale, NAME, y + second, "LEFT", Kit.IVORY, SMALL) or Middle(sale, CARRIED, y, "RIGHT"),
      sell = Kit.Button(sale, BOX - 16 - 70, y + 13, 70, L("SELL"), function() SellBest(name) end, true, 26) }
    row.carried.room = named
    row.bar = StockBar(sale, BAR, y + 8, STOCK)
    if name ~= "Gold" then
      row.used = Middle(sale, mobile and RESERVE or USED, y + second, "RIGHT", nil, SMALL)
      row.reserve = Middle(sale, RESERVE, y + first, "RIGHT", nil, not mobile and SMALL or nil)
      -- Grey: only used when the settlement makes something.
      if UH.Business.USED[name] then Kit.Color(row.used, Kit.GREY) end
    else   -- not kept in stock: its gauge is what was bought today
      row.reserve = Middle(sale, RESERVE, y, "RIGHT", nil, SMALL)
      row.reserve.room = bought
    end
    town.rows[index] = row
  end
  chooser = Kit.Chooser(panel, -SALE)
  if not Kit.Mobile() then Kit.Line(chooser.panel, 12, 8, INNER) end   -- between what is above and the sale: 284 at most, then 8
  -- In the place of the sale while none is being chosen: where to sell, or why a button is grey.
  town.hint = Middle(panel, 52, -HINT, "LEFT")
  town.rule = Middle(panel, 52, -HINT - (mobile and 16 or 18), "LEFT", nil, mobile and SMALL or nil)
  town.wide = BOX - 52 - 12
  town.loading = Middle(panel, BOX / 2, -HEAD - (Kit.HEIGHT - HEAD) / 2)
  town.board = BuildBoard(panel)
end

local function RefreshCard(card)
  local state = UH.Market.State(card.id)
  local happiness = state and Settlement.Happiness(state)
  Skin.Cover(card.picture, PictureOf(card.id), "top")
  card.homes:SetText(state and Whole(state.population) .. " / " .. Whole(state.housing) or "...")
  Kit.SetPopulationTrend(card.trend, state and UH.Market.Trend(state))
  -- Right after the numbers, whatever their length.
  card.trend:ClearAllPoints()
  card.trend:SetPoint("LEFT", card.homes, "LEFT", (card.homes:GetStringWidth() or 0) + 4, 0)
  local party = Kit.Party(state)
  card.party:SetText(party or "")
  local plate = party and card.party:GetStringWidth() + 8 or 0
  card.Plate(plate)
  -- The name stops 8 before the plate, and takes the whole line without one.
  card.name:Room(card:GetWidth() - 24 - (party and plate + 6 or 0))
  card.Shade(12 + math.max(card.name.wide, card.zone:GetStringWidth() or 0))
  card.happiness:SetText(happiness and string.format(L("PERCENT"), math.floor(happiness)) or "...")
  if happiness then Kit.HappinessColor(card.happiness, happiness) else Kit.Color(card.happiness, Kit.WHITE) end
  Kit.HappinessIcon(card.mask, happiness)
  -- No Crowns icon on a card: the chest already stands beside the number.
  card.treasury:SetText(state and string.format(UH.L("CROWNS_HELD", true), Whole(state.treasury)) or "...")
end

-- What one unit sells for, as it is written: equal texts are equal prices.
local function Price(id, resource)
  local state = UH.Market.State(id)
  return state and string.format("%.2f", Sale.Unit(state, resource, Money.Day(UH.Network.Now())))
end

-- The prices end together, so that their digits line up: the head is centered on the longest one.
local function PlaceHead(column, index)
  local head = list.heads[column]
  if head.index == index then return end
  head:ClearAllPoints()
  head:SetPoint("CENTER", list.rows[index].prices[column], "CENTER", 0, PRICES + (index - 1) * PRICED + PRICED / 2 + HEADS)
  head.index = head:IsVisible() and index or nil   -- SetPoint on a hidden frame does not always take
end

-- The best price of each resource in green, the worst in red, over every page. The same
-- price everywhere stays white.
local function RefreshPrices(places)
  for column, resource in ipairs(SHOWN) do
    local least, most
    local long, longest = 0, nil
    for _, id in ipairs(places) do
      local price = tonumber(Price(id, resource) or "")
      if price then least, most = math.min(least or price, price), math.max(most or price, price) end
    end
    for index, row in ipairs(list.rows) do
      local text = row.id and Price(row.id, resource)
      if text and string.len(text) > long then long, longest = string.len(text), index end
      local price = text and least < most and tonumber(text)
      row.prices[column]:SetText(text and Crowns(text) or "...")
      if text then Kit.Fit(row.prices[column], COLUMN - 8) end
      Kit.Color(row.prices[column], price and (price == most and Kit.GREEN or price == least and Kit.RED) or Kit.WHITE)
    end
    if longest then PlaceHead(column, longest) end
  end
end

local function RefreshList()
  local places = UH.Market.List()
  local count = #places > ROWS and (mode == "cards" and FEWER or SEVEN) or ROWS
  local pages = math.max(1, math.ceil(#places / count))
  page = math.max(1, math.min(page, pages))
  local here = UH.Market.Here()
  for name, view in pairs(list.views) do
    Kit.Shown(view, mode == name)
    Kit.Enabled(list.choices[name], mode ~= name)
  end
  for index, entry in ipairs(mode == "cards" and list.cards or list.rows) do
    local id = index <= count and places[(page - 1) * count + index] or nil
    entry.id = id
    Kit.Shown(entry, id ~= nil)
    if id then
      local name, zone = Kit.Place(id)
      entry.name:SetText(name)
      entry.zone:SetText(zone)
      entry.Mark(here == id and "Selected" or "Normal")
      if mode == "cards" then RefreshCard(entry)
      else
        local scene = "Round" .. id
        Skin.Apply(entry.scene, UH.Textures[scene] and scene or "Round" .. Kit.FACTIONS[UH.World.settlements[id].faction])
        if entry.name.size then
          Kit.Fit(entry.name, PLACE)
          Kit.Fit(entry.zone, PLACE)
        else
          Kit.Font(entry.name, "GameFontHighlight")
          if (entry.name:GetStringWidth() or 0) > PLACE then Kit.Font(entry.name, SMALL) end
          Kit.Color(entry.name, Kit.HEADING)
        end
      end
    end
  end
  if mode == "prices" then RefreshPrices(places) end
  local core, problem = UH.Core()
  list.empty:SetText(#places == 0 and L(core and "NO_SETTLEMENT" or problem or "LOADING") or "")
  list.pages[mode].Set(page, pages)
end

-- The mission of the character may be one of another settlement.
local function RefreshBoard()
  local board, hunt, H = town.board, UH.Hunt.Current(), UH.Settings.hunt
  board.security:SetText(Kit.Security(UH.Hunt.Zone(selected)))
  local reason = UH.Hunt.Refusal(selected)
  local text, color = nil, Kit.WHITE
  if hunt then
    text = string.format(L("HUNT_PROGRESS"), hunt.kills, H.monsters)
    if hunt.place ~= selected then text = (Kit.Place(hunt.place)) .. " - " .. text
    else text = text .. ", " .. Crowns(Whole(hunt.paid * UH.Hunt.EACH)) end
  elseif reason and reason ~= "away" then
    text, color = Kit.Reason(reason), Kit.ORANGE
  else
    text = string.format(L("HUNT_TODAY"), UH.Hunt.Today(), H.perDay)
  end
  board.status:SetText(text)
  Kit.Fit(board.status, BOX - 52 - 12 - 150 - 10)
  Kit.Color(board.status, color)
  board.rule:SetText(hunt and hunt.kills < H.monsters and L("GIVE_UP_COST") or board.about)
  Kit.Label(board.button, L(hunt and "GIVE_UP" or "ACCEPT"))
  if hunt then Kit.Enabled(board.button, hunt.kills < H.monsters) else Kit.Enabled(board.button, not reason) end
end

-- Its gauge fills once per unit, and the stock grows by that unit when it is full. Only
-- a very large settlement counts by 10 or more: one unit would take less than 10 seconds.
local function SetNext(bar, one)
  local step = 1
  while one.amount / step > 360 do step = step * 10 end
  local part = one.stock / step - math.floor(one.stock / step)
  bar.Set(part)
  bar.text:SetText(string.format(L("BATCH"), Whole(step), Kit.Clock((1 - part) * step / one.amount * 3600)))
  bar.wait:SetText(one.wait and string.format(L("TIME_FOR_ALL"), Kit.Span(one.wait)) or "")
end

-- What the public forge and workshop are doing, the Gold bought today by the mint and
-- what it is still striking.
local function RefreshProduction(state, here)
  local view, now = town.parts.production, UH.Network.Now()
  local made = UH.Market.Production(selected)
  for _, kind in ipairs(Settlement.PUBLIC) do
    local card, one, product = view.cards[kind], made[kind], Settlement.PRODUCT[kind]
    SetStock(card.stock, one.stock, UH.Price.Limit(state, product))
    local text
    if one.why == "raw" then
      local names = {}
      for index, resource in ipairs(one.lacking) do names[index] = L(resource) end
      text = string.format(L("IDLE_raw"), table.concat(names, ", "))
    elseif one.why then
      text = L("IDLE_" .. one.why)
    end
    -- A gauge only while something is being made: an empty one would say nothing.
    local working = one.amount > 0
    Kit.Shown(card.bar, working)
    Kit.Shown(card.idle, not working)
    if working then SetNext(card.bar, one) else card.idle:SetText(text) end
    for resource, amount in pairs(card.aside) do amount:SetText(Whole(state.reserved[kind][resource])) end
    for resource, button in pairs(card.sell) do Kit.Enabled(button, here and UH.Market.Buys(selected, resource)) end
  end
  local mint, day = view.mint, Money.Day(now)
  local cap = Money.MintGold(state.population)
  mint.bar.text:SetText(string.format(L("MINT_TODAY"), Whole(cap - Money.MintRemaining(state, day)), Whole(cap)))
  mint.bar.Set(1 - Money.MintRemaining(state, day) / cap, "BarNormal")
  local striking = Money.Striking(state, now)
  Kit.Shown(mint.bar, striking == 0)
  Kit.Shown(mint.strike, striking > 0)
  if striking > 0 then
    mint.strike.Set(1 - striking / state.mintQueued)
    mint.strike.text:SetText(string.format(L("MINT_STRIKING"), Whole(striking)))
    mint.strike.wait:SetText(string.format(L("TIME_FOR_ALL"), Kit.Clock(striking * UH.Settings.money.mintSecondsPerGold)))
  end
  -- What it still buys, or that the limit of the day stops it and until when.
  local more, left = Money.MintRemaining(state, day), math.ceil((86400 - now % 86400) / 60)
  mint.today:SetText(more > 0 and string.format(L("MINT_MORE"), Whole(more))
    or string.format(L("MINT_FULL"), math.floor(left / 60), left % 60))
  Kit.Beside(mint.today, mint.name, GAUGE_END - 48)
  -- At the price of the next Gold.
  local yours = Money.GoldValue(state, day, 1)
  local share = UH.Settings.money.goldShare
  local all = yours * (share.player + share.treasury) / share.player
  mint.below:SetText(string.format(L("MINT_SPLIT"), string.format("%.2f", all), string.format("%.2f", yours),
    string.format("%.2f", all - yours)))
  Kit.Enabled(mint.sell.Gold, here and UH.Market.Buys(selected, "Gold"))
end

-- lists: those of Deals.Buyers.
local function RefreshPrivate(state, here, lists)
  local view = town.parts.private
  for _, name in ipairs(TRADED) do
    local cell, best = view.cells[name], Best(lists[name])
    cell.gain:SetText(best and "+" .. string.format(L("PERCENT"), best.gain) or "")
    Kit.Fit(cell.name, cell.left - 6 - (cell.gain:GetStringWidth() or 0))
    cell.below:SetText(best and L("CARRIED") .. " " .. Whole(UH.Purse.Get(name) or 0) or L("NO_BUYER"))
    Kit.Fit(cell.below, cell.left)
    Kit.Enabled(cell, name ~= wanted)
  end
  local list = lists[wanted]
  local best, free = Best(list), not chooser.panel:IsShown()
  for index = 1, math.max(#list, #view.rows) do
    local row, buyer = BuyerRow(view, index), list[index]
    row.buyer = buyer
    Kit.Shown(row, buyer)
    if buyer then
      Skin.Apply(row.icon, Kit.ICONS[buyer.business])
      row.name:SetText(NameOf(buyer))
      row.units:SetText(Whole(buyer.units))
      row.price:SetText(Crowns(string.format("%.2f", buyer.price / 100)))
      row.gain:SetText("+" .. string.format(L("PERCENT"), buyer.gain))
      Kit.Shown(row.view, buyer.own)
      Kit.Shown(row.sell, not buyer.own)
      -- In gold for the best price only, and until a sale begins.
      Kit.Main(row.sell, buyer == best and free)
      Kit.Enabled(row.sell, here and Offer(buyer) ~= nil)
    end
  end
  local shown = view.list.Set(#list * BUYER, free and BUYER_ROOM or BUYER_LESS)
  -- Right after the businesses.
  local own = view.settlement
  if own.top ~= shown then
    own:ClearAllPoints()
    own:SetPoint("TOPLEFT", view, "TOPLEFT", 12, -BUYER_TOP - shown)
    own.top = own:IsVisible() and shown or nil   -- SetPoint on a hidden frame does not always take
  end
  Kit.Shown(own.line, shown > 0)   -- else the line of the heads is there
  Skin.Apply(own.icon, "Settlements")
  own.name:SetText(L("SETTLEMENT_ITSELF"))
  own.units:SetText(Whole(math.max(0, UH.Price.Limit(state, wanted) - state.stock[wanted])))
  own.price:SetText(Crowns(string.format("%.2f", Sale.Unit(state, wanted))))
  Kit.Enabled(own.sell, here and UH.Market.Buys(selected, wanted))
  local _, why = UH.Market.Quote(selected, wanted, UH.Settings.ledger.maxUnits)
  Kit.Shown(view.hint, free)
  view.hint:SetText(not here and L("GO") or (UH.Purse.Get(wanted) or 0) < 1 and L("WHY_none")
    or best and L("PAY_MORE") or why and Kit.Reason(why) or L("NO_BUYERS"))
end

-- Its state, the step that matters now, and what the player can do about it.
local TITLES = { hungry = { "TAVERN_CLOSED", Kit.IVORY }, open = { "TAVERN_OPEN", Kit.GREEN }, full = { "TAVERN_FULL", Kit.GOLD },
  party = { "TAVERN_ON", Kit.GOLD }, rest = { "TAVERN_REST", Kit.IVORY } }
local function RefreshTavern(settlement, here)
  local view, tavern = town.parts.tavern, UH.Party.State(selected)
  local V, phase = UH.Settings.tavern, tavern.phase
  local stock, gauge, party, on = view.stock, view.gauge, view.party, phase == "party"
  local span = tavern.left and Kit.Span(tavern.left)
  local title = TITLES[span and (phase == "hungry" or phase == "open") and "rest" or phase]
  view.title:SetText(L(title[1]))
  Kit.Color(view.title, title[2])
  view.what:SetText(on and string.format(L("TAVERN_LEFT"), V.growthTimes, span)
    or phase == "full" and string.format(L("TAVERN_WAITS"), span or "-")
    or span and string.format(L("TAVERN_RESTS"), span)
    or phase == "hungry" and string.format(L("TAVERN_OPENS"), Whole(tavern.stock))
    or string.format(L("TAVERN_NEEDS"), Whole(tavern.size - tavern.food)))
  Kit.Fit(view.what, BOX - 56 - 12)

  -- What a block pays for each Food, or why nothing can be sold there, beside its grey button.
  local none = here and (UH.Purse.Get("Food") or 0) < 1
  local function Pays(block, unit, refusal)
    local poor = refusal == "poor"
    block.what:SetText(poor and L("TAVERN_POOR") or none and L("WHY_none")
      or string.format(L("TAVERN_PAYS"), Crowns(string.format("%.2f", unit))))
    Kit.Fit(block.what, block:GetWidth() - 24)
    Kit.Color(block.what, (poor or none) and Kit.ORANGE or Kit.IVORY)
  end
  local filled = tavern.stock < 1
  stock.Mark(phase == "hungry" and "now" or "normal")
  Kit.Shown(stock.done, filled)
  if filled then
    stock.what:SetText(L("TAVERN_STOCKED"))
    Kit.Color(stock.what, Kit.IVORY)
  else
    Pays(stock, Sale.Unit(settlement, "Food"), Sale.Refusal(settlement, "Food"))
  end
  SetStock(stock.bar, settlement.stock.Food, UH.Price.Limit(settlement, "Food"))
  -- A full stock asks for nothing: its check says so, and one Sell is left, that of the Tavern.
  Kit.Shown(stock.sell, not filled)
  Kit.Enabled(stock.sell, here and UH.Market.Buys(selected, "Food"))

  gauge.Mark(phase == "open" and "now" or phase == "full" and "normal" or "closed")
  Kit.Shown(gauge.done, phase == "full")
  if phase == "open" then
    Pays(gauge, tavern.unit, Tavern.Refusal(settlement))
  else
    gauge.what:SetText(L(on and "TAVERN_GAUGE_OFF" or phase == "hungry" and "TAVERN_GAUGE_CLOSED" or "TAVERN_FULL"))
    Kit.Color(gauge.what, phase == "full" and Kit.IVORY or Kit.GREY)
  end
  gauge.bar.text:SetText(on and "-" or Short(tavern.food) .. " / " .. Short(tavern.size))
  gauge.bar.Set(on and 0 or tavern.food / tavern.size, "BarNormal")
  Kit.Enabled(gauge.sell, here and UH.Party.Buys(selected))

  party.Mark((on or phase == "full") and "now" or "normal")
  party.people:SetText("+" .. (on and string.format(L("PERCENT"), V.arrivePercent) or Whole(Tavern.Coming(settlement))))
  party.peopleWord:SetText(L(on and "TAVERN_CAME" or "TAVERN_COME"))
  party.growth:SetText("x" .. V.growthTimes)
  party.growthWord:SetText(on and L("TAVERN_GROWTH_ON") or string.format(L("TAVERN_GROWTH"), V.partyHours))
  -- Homes for all of them, or how many Materials would build the others.
  local missing = tavern.people - tavern.homes
  if missing > 0 then
    party.homes:SetText(string.format(L("TAVERN_HOMELESS"), Whole(missing)))
    party.homesWord:SetText(tavern.materials > 0 and string.format(L("TAVERN_SELL_MATERIALS"), Whole(tavern.materials)) or L("TAVERN_BUILDING"))
  else
    party.homes:SetText(string.format(L("TAVERN_FREE"), Whole(tavern.homes)))
    party.homesWord:SetText(L(on and tavern.people == 0 and "TAVERN_HOUSED" or "TAVERN_ENOUGH"))
  end
  Kit.Fit(party.homesWord, INNER - Across(302) - 44 - 6)
  Kit.Color(party.homes, missing > 0 and Kit.ORANGE or Kit.WHITE)
  Kit.Fit(gauge.what, gauge:GetWidth() - 24)
  Kit.Fit(party.peopleWord, Across(150) - 44 - 6)
  Kit.Fit(party.growthWord, Across(302) - Across(150) - 44 - 6)
  Kit.Fit(party.homes, INNER - Across(302) - 44 - 6)
  -- One button in gold: the one of the step that matters.
  local free = not chooser.panel:IsShown()
  Kit.Main(stock.sell, free and phase == "hungry")
  Kit.Main(gauge.sell, free and phase == "open")
end

-- Why what the character carries cannot be sold here, or nil: a grey button says nothing.
local function Refused(list)
  local names, first = {}, nil
  for _, one in ipairs(list) do
    local _, why = UH.Market.Quote(selected, one, UH.Settings.ledger.maxUnits)
    if why and (UH.Market.Held(selected, one) or 0) >= 1 then
      first = first or why
      if why == "stocked" then names[#names + 1] = L(one) end
    end
  end
  if not first then return nil end
  return names[1] and table.concat(names, ", ") .. " - " .. Kit.Reason("stocked") or Kit.Reason(first)
end

local function RefreshTown()
  Kit.About(selected)
  for name, view in pairs(town.parts) do
    Kit.Shown(view, part == name)
    Kit.Enabled(town.choices[name], part ~= name)
  end
  town.title:SetText((Kit.Place(selected)))
  Skin.Cover(town.picture, PictureOf(selected), true)
  town.patron:SetText(Window.Patron.Name(selected))
  Kit.Fit(town.patron)
  local state = UH.Market.State(selected)
  local here = UH.Market.Here() == selected
  Kit.SetPopulationHelp(town.help, state)
  Kit.SetHappinessHelp(town.happinessHelp, state)
  Kit.Shown(town.securityHelp, state)
  town.loading:SetText(state and "" or L("LOADING"))
  if not state then
    for _, text in ipairs({ town.population, town.homes, town.treasury }) do text:SetText("...") end
    for _, text in pairs(town.nature) do text:SetText("...") end
    Kit.SetPopulationTrend(town.trendIcon)
    Kit.SetPopulationBar(town.populationBar)
    town.happiness:SetText("...")
    Kit.Color(town.happiness, Kit.WHITE)
    Kit.HappinessIcon(town.mask)
    town.security:SetText("...")
    Kit.Color(town.security, Kit.WHITE)
    town.trend:SetText("")
    chooser.Refresh(false)
    town.hint:Hide()
    town.rule:Hide()
    town.board:Hide()
    for _, view in pairs(town.parts) do view:Hide() end
    return
  end
  local trend = UH.Market.Trend(state)
  town.population:SetText(Whole(state.population))
  Kit.SetPopulationTrend(town.trendIcon, trend)
  Kit.SetPopulationBar(town.populationBar, state, trend)
  -- Before the number, which ends with those under it.
  town.trendIcon:ClearAllPoints()
  town.trendIcon:SetPoint("RIGHT", town.population, "RIGHT", -(town.population:GetStringWidth() or 0) - 4, 0)
  local party = Kit.Party(state)   -- "full" is in the gauge
  town.trend:SetText(party or (trend == "up" or trend == "down") and L("TREND_" .. trend) or "")
  Kit.Fit(town.trend, SIDE - 44 - 8)
  Kit.Color(town.trend, party and Kit.GOLD or trend == "up" and Kit.GREEN or Kit.RED)
  town.homes:SetText(Whole(state.population) .. " / " .. Whole(state.housing))
  Kit.Fit(town.homes)
  town.happiness:SetText(string.format(L("PERCENT"), math.floor(Settlement.Happiness(state))))
  Kit.HappinessColor(town.happiness, Settlement.Happiness(state))
  Kit.HappinessIcon(town.mask, Settlement.Happiness(state))
  town.treasury:SetText(Crowns(Whole(state.treasury)))
  Kit.Fit(town.treasury)
  local zone = UH.Hunt.Zone(selected)
  local security = UH.Security.Percent(zone and UH.Owner.Security(zone) or 0)
  town.security:SetText(string.format(L("PERCENT"), security))
  Kit.HappinessColor(town.security, security)   -- the same colors
  for _, resource in ipairs(NATURE) do
    town.nature[resource]:SetText(state.zone and string.format(L("PERCENT"), state.zone[resource] or 0) or "-")
    Kit.Fit(town.nature[resource])
  end
  local made, lists = UH.Market.Production(selected), UH.Deals.Buyers(selected)
  local grey = {}   -- what no one buys now
  for index, resource in ipairs(SHOWN) do
    local row = town.rows[index]
    local held = UH.Market.Held(selected, resource) or UH.Purse.Get(resource)   -- "-" only while it is not known
    if resource == "Gold" then
      -- The gauge is empty in the morning and full when no more is bought that day.
      local cap = Money.MintGold(state.population)
      local gone = cap - Money.MintRemaining(state, Money.Day(UH.Network.Now()))
      row.bar.text:SetText(Short(gone) .. " / " .. Short(cap))
      row.bar.Set(gone / cap, "BarNormal")
      row.reserve:SetText(L("TODAY"))
      Kit.Fit(row.reserve)
    else
      -- The gauge is full when the settlement stops buying.
      -- What is made there reads the same here and under Production.
      local maker = made[UH.Business.MAKER[resource]]
      SetStock(row.bar, maker and maker.stock or state.stock[resource], UH.Price.Limit(state, resource))
      local used = "-" .. Whole(UH.Price.Need(state, resource))
      row.used:SetText(Kit.Mobile() and string.format(L("OUTPUT_DAY"), used) or used)
      local days = Settlement.Days(state, resource)
      row.reserve:SetText(string.format(L("RESERVE_DAYS"), days))
      -- Red: too little Food or Tools to keep the population.
      local low = (resource == "Food" or resource == "Tools")
        and days < UH.Settings.settlement.fullHappinessDays * UH.Settings.settlement.stableHappinessPercent / 100
      Kit.Color(row.reserve, low and Kit.RED or Kit.WHITE)
    end
    row.price:SetText(Crowns(string.format("%.2f", Sale.Unit(state, resource, Money.Day(UH.Network.Now())))))
    row.carried:SetText((Kit.Mobile() and L("CARRIED") .. " " or "") .. (held and Whole(held) or "-"))
    Kit.Fit(row.carried)
    -- A business may still buy what the settlement has enough of.
    local best = lists[resource] and Best(lists[resource])
    local sold = UH.Market.Buys(selected, resource) or best and Offer(best) ~= nil or resource == "Food" and UH.Party.Buys(selected)
    if not sold then grey[#grey + 1] = resource end
    Kit.Enabled(row.sell, here and sold)
  end
  town.hint:SetText(here and "" or L("GO"))
  chooser.Refresh(here)
  -- One action in gold: the one of the sale, once it begins.
  local free = not chooser.panel:IsShown()
  for _, row in ipairs(town.rows) do Kit.Main(row.sell, free) end
  for _, card in pairs(town.parts.production.cards) do
    for _, button in pairs(card.sell) do Kit.Main(button, free) end
  end
  Kit.Main(town.parts.production.mint.sell.Gold, free)
  if part == "production" then RefreshProduction(state, here) end
  if part == "private" then RefreshPrivate(state, here, lists) end
  if part == "patron" then Window.Patron.Refresh(town.parts.patron, selected, here, free) end
  local refused
  if part == "tavern" then
    RefreshTavern(state, here)
    -- A party does nothing for the growth of an unhappy settlement: the first thing to know then.
    local stable = UH.Settings.settlement.stableHappinessPercent
    if Settlement.Happiness(state) <= stable then refused = string.format(L("TAVERN_RULE"), stable)
    end
  elseif here then
    refused = Refused(part == "production" and SOLD_PUBLIC or grey)
  end
  town.rule:SetText(refused or "")
  Kit.Fit(town.rule, town.wide)
  Kit.Color(town.rule, Kit.ORANGE)
  local spoken = part == "private" or part == "patron"   -- they say it themselves
  Kit.Shown(town.hint, free and not spoken)
  Kit.Shown(town.rule, free and not spoken)
  RefreshBoard()
  Kit.Shown(town.board, free)
end

Window.Page({
  key = "prices",
  label = "TITLE",
  icon = "Settlements",
  Build = function(view)
    Measure()
    BuildList(view)
    BuildTown(view)
  end,
  -- target: a settlement, "prices" for all prices, or nil: the settlement the player
  -- stands in, otherwise the list.
  Open = function(target)
    chooser.Stop()
    if target == "prices" then mode, target = "prices", nil else target = target or UH.Market.Here() end
    selected, part = target, "stock"
  end,
  Refresh = function()
    Kit.Shown(list, not selected)
    Kit.Shown(town, selected ~= nil)
    if selected then RefreshTown() else RefreshList() end
  end,
})
