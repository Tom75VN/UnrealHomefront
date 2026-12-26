local UH = UnrealHomefront
local Sale, Settlement, Money, Skin, Window = UH.Sale, UH.Settlement, UH.Money, UH.Skin, UH.Window
local Kit = Window.Kit
local L = UH.L
local Middle, Whole = Kit.Middle, Kit.Whole
local SMALL = "GameFontHighlightSmall"

-- Every settlement of the faction, as cards or with its prices, then one of them with
-- its state and, on the spot, the sale.
local ROWS = 8
local COLUMN = 93   -- of the list of prices
-- The settlement itself on the left, what it buys on the right, and the width inside its margins.
local SIDE, GAP = 236, 8
local RIGHT, BOX = SIDE + GAP, Kit.WIDTH - SIDE - GAP
local INNER = BOX - 24
local HEAD = 36   -- the head of a panel
-- Down the right: 36 + 24 + 7 x 32 = 284, 8, then the sale, 146 high, ends 12 above the edge.
local ROW, SALE = 32, 292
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
local part = "stock"   -- of the settlement shown: its stocks and prices, "production" or "private"
-- Who buys one resource: the businesses scroll, then the settlement itself, always seen. Above
-- them three choices and the heads: 36 + 8 + 40 + 24 = 108. What is left for the businesses:
-- 108 + 168 + 32 = 308, 8, a box of 24, 8, and the mission board at 348. While a sale is
-- being chosen: 108 + 144 + 32 = 284, 8 above it.
local BUYER, BUYER_WIDTH, BUYER_TOP, BUYER_ROOM, BUYER_LESS = 32, INNER - 8 - Kit.SCROLL, 108, 168, 144
local BOARD = 348
local TRADED = { "Iron", "Wood", "Supplies" }   -- what a private business buys
local SOLD_PUBLIC = { "Iron", "Wood", "Gold" }   -- what the public businesses buy
local wanted = "Iron"

local function Choose(id)
  selected, part = id, "stock"
  chooser.Stop()
  Window.note = nil
  Window.Refresh()
end

-- The picture of a settlement, or the one of its faction.
local function PictureOf(id)
  return UH.Textures[id] and id or Kit.FACTIONS[UH.World.settlements[id].faction]
end

-- A figure of a card after its icon, with a shadow since it is written on a picture.
local function Figure(card, icon, x, color)
  local picture, text = Skin.Icon(card, icon, x, FIGURES + 12, 24, 24, "OVERLAY"), Middle(card, x + 32, FIGURES, "LEFT", color)
  text:SetShadowOffset(1, -1)
  text:SetShadowColor(0, 0, 0, 1)
  return text, picture
end

local function BuildCard(view, index)
  local width = (Kit.WIDTH - 32) / 2
  local card = Kit.Card(view, 12 + (index - 1) % 2 * (width + 8), -8 - math.floor((index - 1) / 2) * STEP, width, CARD,
    function(self) Choose(self.id) end)
  card.name = Kit.Letters(card, 12, -13, width - 24, 11, "LEFT", nil, true)
  card.zone = Middle(card, 12, -36, "LEFT", Kit.IVORY, SMALL)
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
local function ColumnEnd(column) return Kit.WIDTH - 16 - (#Sale.RESOURCES - column) * COLUMN end

local function BuildRow(view, index)
  -- Under the heads: 24 + 8 x 40.
  local row = Kit.Row(view, index, 12, -24 - (index - 1) * 40, Kit.WIDTH - 24, 40, function(self) Choose(self.id) end)
  row.name = Middle(row, 40, -20, "LEFT")
  row.zone = Middle(row, 148, -20, "LEFT", Kit.GREY, SMALL)
  row.prices = {}
  for column in ipairs(Sale.RESOURCES) do row.prices[column] = Middle(row, ColumnEnd(column) - 12 - Kit.OVER, -20, "RIGHT") end
  return row
end

local function BuildList(view)
  list = Kit.Panel(view, 0, 0, Kit.WIDTH, Kit.HEIGHT, "Settlements", L("TITLE"))
  list.views, list.choices, list.pages = {}, {}, {}
  for index, name in ipairs({ "cards", "prices" }) do
    local view = Kit.View(list, 0, -HEAD, Kit.WIDTH, Kit.HEIGHT - HEAD)
    -- Under the last card of a page, or the last line of prices.
    list.views[name], list.pages[name] = view, Kit.Pages(view, name == "cards" and -8 - FEWER / 2 * STEP or -24 - ROWS * 40 - 8,
      function(step) page = page + step end)
    list.choices[name] = Kit.Choice(list, Kit.WIDTH - 12 - 196 - (2 - index) * 204, L(name == "cards" and "TITLE" or "PRICE_LIST"), function()
      mode = name
      Window.Refresh()
    end)
  end
  local prices = list.views.prices
  Middle(prices, 52, -12, "LEFT", Kit.IVORY, SMALL):SetText(L("PRICES"))
  for index, name in ipairs(Sale.RESOURCES) do
    Middle(prices, ColumnEnd(index) - Kit.OVER, -12, "RIGHT", Kit.IVORY, SMALL):SetText(Skin.TextIcon(name) .. " " .. L(name))
  end
  Kit.Line(prices, 12, -23, Kit.WIDTH - 24)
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
    Result = function(quote) return string.format(L("RECEIVE"), Whole(quote.net), Whole(quote.tax)) end,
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
    Title = function(quantity) return string.format(L("SELLING_PRIVATE"), quantity, L(name), NameOf(buyer)) end,
    Result = function(quote)
      local text = string.format(L("RECEIVE"), Whole(quote.net), Whole(quote.tax))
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
  chooser.Stop()
  Window.note = nil
end

-- From the stocks: straight to the settlement, unless a business pays more. The player then
-- chooses among all the buyers.
local function SellBest(name)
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

-- "320 / 560" on its gauge, in the middle unless left says where it starts.
local function StockBar(parent, x, y, width, left)
  local bar = Kit.Gauge(parent, x, y, width)
  bar.text = Kit.Middle(bar, left or width / 2, -8, left and "LEFT" or "CENTER", nil, "GameFontHighlightSmall")
  return bar
end
local function SetStock(bar, stock, limit)
  bar.text:SetText(Whole(stock) .. " / " .. Whole(limit))
  Kit.Level(bar, stock / limit)
end

-- Work under way, not a stock with its colors: always grey, with the time left at its end.
local function Work(bar, right)
  bar.fill:SetTexture("Interface\\AddOns\\unrealHomefront\\media\\bar")
  bar.fill:SetTexCoord(0, 1, 0, 1)
  bar.wait = Kit.Middle(bar, right, -8, "RIGHT", nil, "GameFontHighlightSmall")
end

-- One public installation: its picture and name, a gauge that says what it measures, a
-- line under it, and on the right what can be sold to it. The product it makes, if any,
-- stands before its gauge. What is on the left ends at 388, what is sold is after it.
local PUBLIC, GAUGE_END = 80, 388
local function BuildInstallation(view, index, icon, name, resources, kind)
  local product = Settlement.PRODUCT[kind]
  local card = Kit.View(view, 12, -(index - 1) * PUBLIC, INNER, PUBLIC)
  Kit.Stripe(card, index, 0, 0, INNER, PUBLIC)
  Skin.Icon(card, icon, 8, -8, 32)
  Middle(card, 48, -16, "LEFT"):SetText(L(name))
  local x = product and 68 or 48
  card.bar = StockBar(card, x, -32, GAUGE_END - x, product and 8)
  if product then Skin.Icon(card.bar, product, -20, 0, 16) end
  card.below = Middle(card, 48, -62, "LEFT", Kit.IVORY, SMALL)
  card.sell = {}
  for row, resource in ipairs(resources) do
    -- One in the middle of the line, or two with 8 between them.
    local y = #resources == 1 and -(PUBLIC - 26) / 2 or -(PUBLIC - 60) / 2 - (row - 1) * 34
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
    Middle(card, 252, -16, "RIGHT", Kit.IVORY, SMALL):SetText(string.format(L("PRODUCT_STOCK"), L(Settlement.PRODUCT[kind])))
    Skin.Icon(card, Settlement.PRODUCT[kind], 256, -8, 16)
    card.stock = StockBar(card, 276, -8, GAUGE_END - 276)
    Work(card.bar, GAUGE_END - 68 - 8)
    card.idle = Middle(card, 48, -40, "LEFT", Kit.ORANGE)   -- in the place of the gauge
    -- Right after the words, whatever their length: a picture and a number each.
    card.below:SetText(L("SET_ASIDE_" .. kind))
    card.aside = {}
    local last = card.below
    for _, resource in ipairs(Settlement.RAW) do
      local icon = Skin.Icon(card, resource, 0, 0, 16)
      icon:ClearAllPoints()
      icon:SetPoint("LEFT", last, "RIGHT", 8, 0)
      last = card:CreateFontString(nil, "OVERLAY", SMALL)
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
  row.icon = Skin.Icon(row, nil, 4, -4, 24)
  row.name = Middle(row, 40, middle, "LEFT")
  row.units = Middle(row, 248, middle, "RIGHT")
  row.price = Middle(row, 340 - Kit.OVER, middle, "RIGHT")
  row.gain = Middle(row, 396, middle, "RIGHT", Kit.GREEN)
  row.yours = Middle(row, BUYER_WIDTH - 4, middle, "RIGHT", Kit.IVORY)
  row.yours:SetText(L("YOURS"))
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
  view.list.Button(row.sell, top + (BUYER - 26) / 2, 26)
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
    Skin.Icon(cell, name, 12, -8, 24)
    Middle(cell, 44, -13, "LEFT"):SetText(L(name))
    cell.gain = Middle(cell, wide - 8, -13, "RIGHT", Kit.GREEN)
    cell.below = Middle(cell, 44, -28, "LEFT", Kit.IVORY, SMALL)
    view.cells[name] = cell
  end
  local heads = 12 - BUYER_TOP
  Middle(view, 52, heads, "LEFT", Kit.IVORY, SMALL):SetText(L("HEAD_BUYER"))
  Middle(view, 260, heads, "RIGHT", Kit.IVORY, SMALL):SetText(L("HEAD_UNITS"))
  Middle(view, 352, heads, "RIGHT", Kit.IVORY, SMALL):SetText(L("PRICE"))
  Kit.Line(view, 12, 1 - BUYER_TOP, BUYER_WIDTH)
  view.list = Kit.Scroll(view, 12, -BUYER_TOP, INNER)
  view.settlement = BuildBuyer(view, 12, -BUYER_TOP, nil, function() Sell(wanted) end)
  view.hint = Kit.Info(view, 12, -BUYER_TOP - BUYER_ROOM - BUYER - 8, INNER, 16, 40)   -- as the lines above
  return view
end

-- The mission board, under what the settlement buys.
local function BuildBoard(sale)
  local board = Kit.View(sale, 0, -BOARD, BOX, Kit.HEIGHT - BOARD - 8)
  Kit.Line(board, 12, 0, INNER)
  Skin.Icon(board, "Tasks", 16, -4, 24)
  Middle(board, 52, -16, "LEFT", Kit.HEADING):SetText(L("HUNT"))
  board.security = Middle(board, BOX - 12, -16, "RIGHT", Kit.IVORY, SMALL)
  local H = UH.Settings.hunt
  board.about = string.format(L("HUNT_RULE"), H.monsters, H.crowns, UH.Settings.security.perMission)
  board.rule = Middle(board, 52, -34, "LEFT", Kit.IVORY)
  board.status = Middle(board, 52, -63, "LEFT")
  board.button = Kit.Button(board, BOX - 12 - 150, -48, 150, "", function()
    if UH.Hunt.Current() then
      if UH.Hunt.GiveUp() then Window.Say(L("HUNT_LEFT")) end
    else
      local done, reason = UH.Hunt.Accept(selected)
      if done then Window.Say(L("HUNT_ACCEPTED")) else Window.note = Kit.Reason(reason) end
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
  return picture, Kit.Letters(banner, 8, -30, wide - 16, 17, "CENTER", nil, true)
end

-- On the left the settlement itself, on the right what it buys.
local function BuildTown(view)
  town = Kit.View(view, 0, 0, Kit.WIDTH, Kit.HEIGHT)
  local side, LINE = Kit.Panel(town, 0, 0, SIDE, Kit.HEIGHT), 36
  town.picture, town.title = BuildBanner(side)
  local function Id() return selected end
  -- From its number down to the treasury, each on a line of 36. All end 12 from the edge.
  local function Fact(icon, label, y, over) return Kit.Fact(side, icon, L(label), y, LINE, SIDE - 12 - (over or 0)) end
  local population, _, people = Fact("Population", "PEOPLE", -92)
  town.population, town.help = population, Kit.PopulationHelp(side, people, Id)
  town.trendIcon = Kit.PopulationArrow(side, population)
  town.populationBar = Kit.PopulationBar(side, 44, -128, SIDE - 56, Id)
  town.trend = Middle(side, 44, -156, "LEFT")   -- keeps its place when there is nothing to say
  local top = -168
  town.homes = Fact("Housing", "HOMES", top)
  local happiness, mask, happy = Fact("HappinessNeutral", "HAPPINESS", top - LINE)
  town.happiness, town.mask, town.happinessHelp = happiness, mask, Kit.HappinessHelp(side, happy, Id)
  local security, _, safe = Fact("Security", "SECURITY_LEVEL", top - 2 * LINE)
  town.security, town.securityHelp = security, Kit.SecurityHelp(side, safe, Id)
  town.treasury = Fact("Treasury", "TREASURY", top - 3 * LINE, Kit.OVER)
  Kit.Line(side, 12, -320, SIDE - 24)
  Middle(side, SIDE / 2, -334, "CENTER", Kit.IVORY, SMALL):SetText(L("ZONE"))
  town.nature = {}
  for index, resource in ipairs(NATURE) do
    local x = 12 + (index - 1) * (SIDE - 24) / #NATURE
    Skin.Icon(side, resource, x, -348, 24)
    town.nature[resource] = Middle(side, x + 28, -360, "LEFT", nil, SMALL)
  end
  Kit.Button(side, 12, -Kit.HEIGHT + 42, SIDE - 24, L("BACK"), function() Choose(nil) end)

  local panel = Kit.Panel(town, RIGHT, 0, BOX, Kit.HEIGHT)
  town.choices = {}
  local wide = (INNER - 16) / 3   -- 8 apart
  for index, one in ipairs({ { "stock", "STOCK" }, { "production", "PRODUCTION" }, { "private", "PRIVATE" } }) do
    town.choices[one[1]] = Kit.Choice(panel, 12 + (index - 1) * (wide + 8), L(one[2]), function()
      Show(one[1])
      if part == "private" then Advise() end
      Window.Refresh()
    end, wide)
  end
  local sale = Kit.View(panel, 0, 0, BOX, SALE)
  town.parts = { stock = sale, production = BuildProduction(panel), private = BuildPrivate(panel) }
  -- Tight: the texts start as in a narrow panel. Where each column of numbers ends.
  local BAR, STOCK = 126, 86
  local USED, RESERVE, PRICE, CARRIED = 248, 300, 380, 432
  Middle(sale, BAR + STOCK / 2, -HEAD - 12, "CENTER", Kit.IVORY, SMALL):SetText(L("STOCK"))
  for key, x in pairs({ PER_DAY = USED, RESERVE = RESERVE, PRICE = PRICE, CARRIED = CARRIED }) do
    Middle(sale, x, -HEAD - 12, "RIGHT", Kit.IVORY, SMALL):SetText(L(key))
  end
  Kit.Line(sale, 12, -HEAD - 23, INNER)
  town.rows = {}
  for index, name in ipairs(SHOWN) do
    local top = -HEAD - 24 - (index - 1) * ROW
    local y = top - ROW / 2   -- its middle
    Kit.Stripe(sale, index, 12, top, INNER, ROW)
    Skin.Icon(sale, name, 16, y + 12, 24)
    Middle(sale, 44, y, "LEFT"):SetText(L(name))
    local row = { price = Middle(sale, PRICE - Kit.OVER, y, "RIGHT"), carried = Middle(sale, CARRIED, y, "RIGHT"),
      sell = Kit.Button(sale, BOX - 16 - 70, y + 13, 70, L("SELL"), function() SellBest(name) end, true, 26) }
    row.bar = StockBar(sale, BAR, y + 8, STOCK)
    if name ~= "Gold" then
      row.used = Middle(sale, USED, y, "RIGHT", nil, SMALL)
      row.reserve = Middle(sale, RESERVE, y, "RIGHT", nil, SMALL)
      -- Grey: only used when the settlement makes something.
      if UH.Business.USED[name] then Kit.Color(row.used, Kit.GREY) end
    else   -- not kept in stock: its gauge is what was bought today
      row.reserve = Middle(sale, RESERVE, y, "RIGHT", nil, SMALL)
    end
    town.rows[index] = row
  end
  chooser = Kit.Chooser(panel, -SALE)
  -- In the place of the sale while none is being chosen: where to sell and what
  -- happiness follows.
  town.hint = Middle(panel, 52, -SALE - 20, "LEFT")
  town.rule = Middle(panel, 52, -SALE - 38, "LEFT")
  town.loading = Middle(panel, BOX / 2, -HEAD - (Kit.HEIGHT - HEAD) / 2)
  town.board = BuildBoard(panel)
end

local function RefreshCard(card)
  local state = UH.Market.State(card.id)
  local happiness = state and Settlement.Happiness(state)
  Skin.Cover(card.picture, PictureOf(card.id))
  card.Shade(12 + math.max(card.name.wide, card.zone:GetStringWidth() or 0))
  card.homes:SetText(state and Whole(state.population) .. " / " .. Whole(state.housing) or "...")
  Kit.SetPopulationTrend(card.trend, state and UH.Market.Trend(state))
  -- Right after the numbers, whatever their length.
  card.trend:ClearAllPoints()
  card.trend:SetPoint("LEFT", card.homes, "LEFT", (card.homes:GetStringWidth() or 0) + 4, 0)
  card.happiness:SetText(happiness and string.format(L("PERCENT"), math.floor(happiness)) or "...")
  if happiness then Kit.HappinessColor(card.happiness, happiness) else Kit.Color(card.happiness, Kit.WHITE) end
  Kit.HappinessIcon(card.mask, happiness)
  -- No Crowns icon on a card: the chest already stands beside the number.
  card.treasury:SetText(state and string.format(UH.L("CROWNS_HELD", true), Whole(state.treasury)) or "...")
end

-- What one unit sells for, as it is written: equal texts are equal prices.
local function Price(id, resource)
  local state = UH.Market.State(id)
  return state and string.format("%.2f", Sale.Unit(state, resource))
end

-- The best price of each resource in green, the worst in red, over every page. The same
-- price everywhere, as for Gold, stays white.
local function RefreshPrices(places)
  for column, resource in ipairs(Sale.RESOURCES) do
    local least, most
    for _, id in ipairs(places) do
      local price = tonumber(Price(id, resource) or "")
      if price then least, most = math.min(least or price, price), math.max(most or price, price) end
    end
    for _, row in ipairs(list.rows) do
      local text = row.id and Price(row.id, resource)
      local price = text and least < most and tonumber(text)
      row.prices[column]:SetText(text and Crowns(text) or "...")
      Kit.Color(row.prices[column], price and (price == most and Kit.GREEN or price == least and Kit.RED) or Kit.WHITE)
    end
  end
end

local function RefreshList()
  local places = UH.Market.List()
  local count = mode == "cards" and #places > ROWS and FEWER or ROWS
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
      else Kit.Color(entry.zone, here == id and Kit.IVORY or Kit.GREY) end   -- grey is not read on the golden light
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
    else text = text .. ", " .. Crowns(Whole(hunt.paid * H.crowns)) end
  elseif reason and reason ~= "away" then
    text, color = Kit.Reason(reason), Kit.ORANGE
  else
    text = string.format(L("HUNT_TODAY"), UH.Hunt.Today(), H.perDay)
  end
  board.status:SetText(text)
  Kit.Color(board.status, color)
  board.rule:SetText(hunt and hunt.kills < H.monsters and L("GIVE_UP_COST") or board.about)
  Kit.Label(board.button, L(hunt and "GIVE_UP" or "ACCEPT"))
  if hunt then Kit.Enabled(board.button, hunt.kills < H.monsters) else Kit.Enabled(board.button, not reason) end
end

-- 522 -> "8:42".
local function Clock(seconds)
  seconds = math.ceil(seconds)
  local minutes = math.floor(seconds / 60)
  if minutes < 60 then return string.format("%d:%02d", minutes, seconds % 60) end
  return string.format("%d:%02d:%02d", math.floor(minutes / 60), minutes % 60, seconds % 60)
end

-- An estimate: "1d 10h", "3h 05min" or "12 min".
local function Span(seconds)
  local minutes = math.ceil(seconds / 60)
  local hours = math.floor(minutes / 60)
  if hours >= 24 then return string.format(L("DAYS_HOURS"), math.floor(hours / 24), hours % 24) end
  if hours > 0 then return string.format(L("HOURS_MINUTES"), hours, minutes % 60) end
  return string.format(L("MINUTES"), minutes)
end

-- Its gauge fills once per unit, and the stock grows by that unit when it is full. Only
-- a very large settlement counts by 10 or more: one unit would take less than 10 seconds.
local function SetNext(bar, one)
  local step = 1
  while one.amount / step > 360 do step = step * 10 end
  local part = one.stock / step - math.floor(one.stock / step)
  bar.Set(part)
  bar.text:SetText(string.format(L("BATCH"), Whole(step), Clock((1 - part) * step / one.amount * 3600)))
  bar.wait:SetText(one.wait and string.format(L("TIME_FOR_ALL"), Span(one.wait)) or "")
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
  local mint, rate = view.mint, UH.Settings.money.crownsPerGold
  local cap = Money.MintCap(state.population)
  mint.bar.text:SetText(string.format(L("MINT_TODAY"), Whole((cap - Money.MintRemaining(state, Money.Day(now))) / rate), Whole(cap / rate)))
  mint.bar.Set(1 - Money.MintRemaining(state, Money.Day(now)) / cap, "BarNormal")
  local striking = Money.Striking(state, now)
  Kit.Shown(mint.bar, striking == 0)
  Kit.Shown(mint.strike, striking > 0)
  if striking > 0 then
    mint.strike.Set(1 - striking / state.mintQueued)
    mint.strike.text:SetText(string.format(L("MINT_STRIKING"), Whole(striking)))
    mint.strike.wait:SetText(string.format(L("TIME_FOR_ALL"), Clock(striking * UH.Settings.money.mintSecondsPerGold)))
  end
  -- What it still buys, or that the limit of the day stops it and until when.
  local more, left = math.floor(Money.MintRemaining(state, Money.Day(now)) / rate), math.ceil((86400 - now % 86400) / 60)
  mint.today:SetText(more > 0 and string.format(L("MINT_MORE"), Whole(more))
    or string.format(L("MINT_FULL"), math.floor(left / 60), left % 60))
  local _, yours = Money.GoldParts(1)
  mint.below:SetText(string.format(L("MINT_SPLIT"), Whole(rate), Whole(yours), Whole(rate - yours)))
  Kit.Enabled(mint.sell.Gold, here and UH.Market.Buys(selected, "Gold"))
end

-- lists: those of Deals.Buyers.
local function RefreshPrivate(state, here, lists)
  local view = town.parts.private
  for _, name in ipairs(TRADED) do
    local cell, best = view.cells[name], Best(lists[name])
    cell.gain:SetText(best and "+" .. string.format(L("PERCENT"), best.gain) or "")
    cell.below:SetText(best and L("CARRIED") .. " " .. Whole(UH.Purse.Get(name) or 0) or L("NO_BUYER"))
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
      Kit.Shown(row.yours, buyer.own)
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
  own.yours:Hide()
  Kit.Enabled(own.sell, here and UH.Market.Buys(selected, wanted))
  local _, why = UH.Market.Quote(selected, wanted, UH.Settings.ledger.maxUnits)
  Kit.Shown(view.hint, free)
  view.hint:SetText(not here and L("GO") or (UH.Purse.Get(wanted) or 0) < 1 and L("WHY_none")
    or best and L("PAY_MORE") or why and Kit.Reason(why) or L("NO_BUYERS"))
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
  for name, view in pairs(town.parts) do
    Kit.Shown(view, part == name)
    Kit.Enabled(town.choices[name], part ~= name)
  end
  town.title:SetText((Kit.Place(selected)))
  Skin.Cover(town.picture, PictureOf(selected), true)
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
  town.trend:SetText((trend == "up" or trend == "down") and L("TREND_" .. trend) or "")   -- "full" is in the gauge
  Kit.Color(town.trend, trend == "up" and Kit.GREEN or Kit.RED)
  town.homes:SetText(Whole(state.population) .. " / " .. Whole(state.housing))
  town.happiness:SetText(string.format(L("PERCENT"), math.floor(Settlement.Happiness(state))))
  Kit.HappinessColor(town.happiness, Settlement.Happiness(state))
  Kit.HappinessIcon(town.mask, Settlement.Happiness(state))
  town.treasury:SetText(Crowns(Whole(state.treasury)))
  local zone = UH.Hunt.Zone(selected)
  local security = UH.Security.Percent(zone and UH.Owner.Security(zone) or 0)
  town.security:SetText(string.format(L("PERCENT"), security))
  Kit.HappinessColor(town.security, security)   -- the same colors
  for _, resource in ipairs(NATURE) do
    town.nature[resource]:SetText(state.zone and string.format(L("PERCENT"), state.zone[resource] or 0) or "-")
  end
  local made, lists = UH.Market.Production(selected), UH.Deals.Buyers(selected)
  local grey = {}   -- what no one buys now
  for index, resource in ipairs(SHOWN) do
    local row = town.rows[index]
    local held = UH.Market.Held(selected, resource)
    if resource == "Gold" then
      -- The gauge is empty in the morning and full when no more is bought that day.
      local cap = Money.MintCap(state.population)
      local gone, rate = cap - Money.MintRemaining(state, Money.Day(UH.Network.Now())), UH.Settings.money.crownsPerGold
      row.bar.text:SetText(Whole(gone / rate) .. " / " .. Whole(cap / rate))
      row.bar.Set(gone / cap, "BarNormal")
      row.reserve:SetText(L("TODAY"))
    else
      -- The gauge is full when the settlement stops buying.
      -- What is made there reads the same here and under Production.
      local maker = made[UH.Business.MAKER[resource]]
      SetStock(row.bar, maker and maker.stock or state.stock[resource], UH.Price.Limit(state, resource))
      row.used:SetText("-" .. Whole(UH.Price.Need(state, resource)))
      local days = Settlement.Days(state, resource)
      row.reserve:SetText(string.format(L("RESERVE_DAYS"), days))
      -- Red: too little Food or Tools to keep the population.
      local low = (resource == "Food" or resource == "Tools")
        and days < UH.Settings.settlement.fullHappinessDays * UH.Settings.settlement.stableHappinessPercent / 100
      Kit.Color(row.reserve, low and Kit.RED or Kit.WHITE)
    end
    row.price:SetText(Crowns(string.format("%.2f", Sale.Unit(state, resource))))
    row.carried:SetText(held and Whole(held) or "-")
    -- A business may still buy what the settlement has enough of.
    local best = lists[resource] and Best(lists[resource])
    local sold = UH.Market.Buys(selected, resource) or best and Offer(best) ~= nil
    if not sold then grey[#grey + 1] = resource end
    Kit.Enabled(row.sell, here and sold)
  end
  town.hint:SetText(L(here and "HERE" or "GO"))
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
  local refused = here and Refused(part == "production" and SOLD_PUBLIC or grey)
  town.rule:SetText(refused or string.format(L("HAPPY_RULE"), UH.Settings.settlement.fullHappinessDays))
  Kit.Color(town.rule, refused and Kit.ORANGE or Kit.GREY)
  Kit.Shown(town.hint, free and part ~= "private")
  Kit.Shown(town.rule, free and part ~= "private")
  RefreshBoard()
  Kit.Shown(town.board, free)
end

Window.Page({
  key = "prices",
  label = "TITLE",
  icon = "Settlements",
  Build = function(view)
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
