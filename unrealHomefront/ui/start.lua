local UH = UnrealHomefront
local L, Deals, Skin, Window, Guide = UH.L, UH.Deals, UH.Skin, UH.Window, UH.Guide
local Kit = Window.Kit
local Middle, Whole = Kit.Middle, Kit.Whole

-- The first steps of a new character (modules/guide.lua): the list, and for one of them
-- how to do it, how far it is and where. The tab goes away once all are done.
local LEFT, GAP = 330, 8
local RIGHT, SIDE = LEFT + GAP, nil   -- SIDE: what is left, once the page is made
-- Down the list: 36 + 8 + 16 + 8 = 68, five lines of 68 = 408, and 42 for the word under them.
local TOP, ROW, WAY = 68, 68, 44
local SMALL = "GameFontHighlightSmall"
local ICONS = { "Mine", "Coins", "Businesses", "Population", "Hunting" }
-- What is drawn above the text: these pictures or, without any, the settlement.
local ART = { { "Mine", "Farm", "Forest" }, nil, { "Mine", "Farm", "Forest", "Workshop", "Forge" } }

local list, card
local picked   -- the step the player looks at, or nil for the next one

local function Build(view)
  SIDE = Kit.WIDTH - RIGHT
  list = Kit.Panel(view, 0, 0, LEFT, Kit.HEIGHT, "Check", L("START_TITLE"))
  list.bar = Kit.Gauge(list, 12, -44, LEFT - 24)
  list.bar.text = Middle(list.bar, (LEFT - 24) / 2, -8, "CENTER", nil, SMALL)
  Kit.Line(list, 12, 1 - TOP, LEFT - 24)
  list.rows = {}
  for index = 1, Guide.STEPS do
    local row = Kit.Row(list, index, 12, -TOP - (index - 1) * ROW, LEFT - 24, ROW, function()
      picked = index
      Window.Refresh()
    end)
    row.icon = Skin.Icon(row, ICONS[index], 8, -(ROW - 32) / 2, 32, 32, "OVERLAY")
    row.name = Middle(row, 48, -(ROW / 2 - 7), "LEFT")
    row.name:SetText(L("START_" .. index))
    row.state = Middle(row, 48, -(ROW / 2 + 8), "LEFT", Kit.GREY, SMALL)
    list.rows[index] = row
  end
  Middle(list, LEFT / 2, -(TOP + 5 * ROW + Kit.HEIGHT) / 2, "CENTER", Kit.GREY, SMALL):SetText(L("START_LEAVES"))

  card = Kit.Panel(view, RIGHT, 0, SIDE, Kit.HEIGHT, "Check", "")
  -- On a phone what to do may take two lines: the picture leaves them the place.
  local high = Kit.Mobile() and 88 or 104
  card.picture, card.town = Kit.Picture(card, 12, -44, SIDE - 24, high)
  card.art = {}
  for step, icons in pairs(ART) do
    local art = Kit.View(card, 0, -44, SIDE, high)
    for index, icon in ipairs(icons) do
      Skin.Icon(art, icon, SIDE / 2 + (index - 1 - #icons / 2) * 72 + 8, (56 - high) / 2, 56)
    end
    card.art[step] = art
  end
  -- What to do and why; then how far it is, what to press, and a faster way.
  card.how = Middle(card, SIDE / 2, -62 - high, "CENTER", Kit.WHITE)
  card.why = Kit.Sentence(card, SIDE / 2, -80 - high, SIDE - 24, "CENTER", Kit.IVORY)
  Kit.Line(card, 12, -200, SIDE - 24)
  card.now = Middle(card, SIDE / 2, -216, "CENTER", Kit.GOLD)
  card.bar = Kit.Gauge(card, 60, -232, SIDE - 120)
  card.bar.text = Middle(card.bar, (SIDE - 120) / 2, -8, "CENTER", nil, SMALL)
  card.button = Kit.Button(card, (SIDE - 220) / 2, -264, 220, "", function() card.open() end, true, 34)
  -- Two ways to earn the Crowns of the first business faster than by gathering alone.
  card.ways = Kit.View(card, 0, -314, SIDE, 24 + 2 * WAY)
  Middle(card.ways, 12, -8, "LEFT", Kit.IVORY):SetText(L("START_HELP"))
  Kit.Line(card.ways, 12, -23, SIDE - 24)
  local function Way(index, icon, label, click)
    local way = Kit.Row(card.ways, index, 12, -24 - (index - 1) * WAY, SIDE - 24, WAY, click)
    Skin.Icon(way, icon, 8, -(WAY - 32) / 2, 32)
    way.name = Middle(way, 48, -(WAY / 2 - 7), "LEFT")
    way.name:SetText(L(label))
    way.value = Middle(way, SIDE - 28, -(WAY / 2 - 7), "RIGHT", Kit.GREEN)
    way.more = Middle(way, 48, -(WAY / 2 + 8), "LEFT", Kit.GREY, SMALL)
    return way
  end
  card.hunt = Way(1, "Hunting", "HUNT", function()
    picked = 5
    Window.Refresh()
  end)
  card.dungeon = Way(2, "Supplies", "START_DUNGEON", function() Window.Open("prices", card.dungeon.where) end)
  local D = UH.Settings.supplies
  card.dungeon.more:SetText(string.format(L("SUPPLIES_RULE"), D.trash, D.boss, D.finish))
end

-- What the place would pay for all that is carried.
local function Worth(place)
  local total = 0
  for _, resource in ipairs(UH.Sale.RESOURCES) do
    local quote = UH.Market.Quote(place, resource, UH.Purse.Get(resource) or 0)
    total = total + (quote and quote.net or 0)
  end
  return total
end

local function Lacks(place)
  local state, lacks = UH.Market.State(place), {}
  if not state then return nil end
  local growth = UH.Market.Growth(state)
  for _, stock in ipairs(growth.stocks) do
    if stock.missing > 0 then lacks[#lacks + 1] = Skin.TextIcon(stock.resource) .. " " .. Whole(stock.missing) end
  end
  if (growth.homes or 0) > 0 then lacks[#lacks + 1] = Skin.TextIcon("Materials") .. " " .. Whole(growth.homes) end
  return lacks[1] and table.concat(lacks, "  ") or nil
end

-- For each step: what to say now, then how far it is and out of how much, when it is
-- counted. place: the settlement where the character is, or the nearest.
local NOW = {
  function() return L("WHY_none") end,
  function(place)
    local worth = place and Worth(place) or 0
    if worth <= 0 then return L("WHY_none") end
    return string.format(L("START_WORTH"), (Kit.Place(place)), Whole(worth))
  end,
  function()
    local price, crowns = UH.Business.Cheapest(), UH.Purse.Get("Crowns") or 0
    return crowns >= price and L("START_ENOUGH") or string.format(L("START_MISSING"), Whole(price - crowns)), crowns, price
  end,
  function(place)
    local lacks = place and Lacks(place)
    return lacks and string.format(L("START_NEEDS"), (Kit.Place(place)), lacks) or L("GROWS")
  end,
  function()
    local hunt = UH.Hunt.Current()
    return hunt and (Kit.Place(hunt.place)) or string.format(L("START_REWARD"), Whole(UH.Hunt.MOST)),
      hunt and hunt.kills or 0, UH.Settings.hunt.monsters
  end,
}

local function RefreshWays()
  local hunt, H = UH.Hunt.Current(), UH.Settings.hunt
  card.hunt.value:SetText(hunt and hunt.kills .. " / " .. H.monsters or string.format(L("CROWNS_HELD"), "+" .. Whole(UH.Hunt.MOST)))
  card.hunt.more:SetText(hunt and (Kit.Place(hunt.place))
    or string.format(L("HUNTS_LEFT"), math.max(0, H.perDay - (UH.Hunt.Today() or 0))))
  local price, where = Deals.BestPrice("Supplies")
  card.dungeon.where = where
  card.dungeon.value:SetText(where and string.format(L("EACH"), string.format("%.2f", price)) or "-")
end

local function RefreshCard(step, current)
  local hunt = step == 5 and UH.Hunt.Current()
  local place = hunt and hunt.place or UH.Market.Here() or UH.Market.Nearest() or UH.Market.List()[1]
  Skin.Apply(card.icon, step < current and "Check" or ICONS[step])
  card.title:SetText(L("START_" .. step))
  for index, art in pairs(card.art) do Kit.Shown(art, index == step) end
  Kit.Shown(card.town, not card.art[step])
  Skin.Cover(card.picture, place and UH.Textures[place] and place or Kit.FACTIONS[UH.Core().Faction()] or Kit.FACTIONS.A)
  card.how:SetText(step == 5 and string.format(L("START_HOW_5"), UH.Settings.hunt.monsters) or L("START_HOW_" .. step))
  Kit.Fit(card.how, SIDE - 24)
  card.why:SetText(L("START_WHY_" .. step))
  local text, amount, most
  if step < current then text = L("START_DONE") else text, amount, most = NOW[step](place) end
  card.now:SetText(text)
  Kit.Color(card.now, step < current and Kit.GREEN or Kit.GOLD)
  Kit.Shown(card.bar, most ~= nil)
  if most then
    card.bar.Set(math.min(1, amount / most), "BarNormal")
    card.bar.text:SetText(Whole(amount) .. " / " .. Whole(most))
  end
  local short = step == 3 and step >= current and amount < most
  Kit.Shown(card.ways, short)
  if short then RefreshWays() end
  -- Gathering is done outside the window.
  local business = step == 3
  Kit.Shown(card.button, step ~= 1 and (business or place) and true or false)
  Kit.Label(card.button, business and L("BUSINESSES") or place and (Kit.Place(place)) or "")
  card.open = function() Window.Open(business and "businesses" or "prices", not business and place or nil) end
end

local function Refresh()
  local current = Guide.Step()
  if not current then return end
  list.bar.Set((current - 1) / Guide.STEPS, "BarNormal")
  list.bar.text:SetText((current - 1) .. " / " .. Guide.STEPS)
  local step = picked or current
  Kit.About(step)
  for index, row in ipairs(list.rows) do
    local done = index < current
    Skin.Apply(row.icon, done and "Check" or ICONS[index])
    Kit.Color(row.name, done and Kit.GREEN or index == current and Kit.GOLD or Kit.GREY)
    row.state:SetText(L(done and "START_DONE" or index == current and "START_NOW" or "START_LATER"))
    row.Mark(index == step and "Selected" or "Normal")
  end
  RefreshCard(step, current)
end

Window.Page({
  key = "start",
  label = "START",
  icon = "Check",
  Build = Build,
  Hidden = function() return Guide.Step() == nil end,
  Reset = function() picked = nil end,
  Open = function() picked = nil end,
  Refresh = Refresh,
})

-- A step done is said in the chat with the one that follows, and the page moves to it.
local told
UH.EverySecond(function()
  if not UH.Character() then return end
  local step = Guide.Step() or Guide.STEPS + 1
  if told and step > told then
    picked = nil
    UH.Sound.Play("success")
    Window.Chat(step > Guide.STEPS and L("START_END") or string.format(L("GUIDE_STEP"), step, Guide.STEPS, L("START_" .. step)))
    Window.Refresh()
  end
  told = step
end)
