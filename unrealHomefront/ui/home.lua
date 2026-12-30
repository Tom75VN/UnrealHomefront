local UH = UnrealHomefront
local L, Deals, Skin, Window = UH.L, UH.Deals, UH.Skin, UH.Window
local Kit = Window.Kit
local Middle, Whole = Kit.Middle, Kit.Whole

-- The first screen follows the character from its first day to its last business: where
-- it stands, what it owns, one settlement and its state, and what the players just did. Nothing
-- is decided here: each part opens the page where it is done.
local COLORS = { active = Kit.GREEN, full = Kit.ORANGE, empty = Kit.ORANGE, late = Kit.RED }
local URGENT = { late = 1, full = 2, empty = 3, active = 4 }   -- the order of the businesses
-- What each kind of business holds for its owner.
local GOODS = { mine = { "Gold", "Iron" }, farm = { "Food" }, forest = { "Wood" },
  workshop = { "Materials" }, forge = { "Tools" } }
-- Down the left: 58 + 8 + (36 + 4 x 36 + 8) + 8 + (36 + 4 x 36 + 8) = 450, and as much on the right.
local GAP = 8
local TOP = 58                                           -- the line of figures of the character
local LEFT, RIGHT, SIDE                                  -- the left column, where the right one starts, and its width
-- The widths of the figures of the character: equal but the last one on a PC; on a phone, whose
-- letters are larger, as their words need. In Russian the last two name long settlements.
local FIGURES
local HEAD = 36                                          -- the head of a panel
local LINES, LINE = 4, 36                                -- the businesses, and the news seen at once
local NEWS = 12                                          -- the news to scroll through
local PANEL, SPARE, ROW                                  -- the height of the lists, what is left under them, the width of a line
local LARGE, SMALL = "GameFontNormalLarge", "GameFontHighlightSmall"

-- Read when the page is made: a phone has its own size (ui/window_mobile.lua). Its lines share the
-- height left by 58 + 8 + 44 + 8 + 44 = 162: more of them on a high screen.
local function Measure()
  LEFT = math.floor(404 * Kit.WIDTH / 770)
  FIGURES = {}
  local equal = UH.Language() == "ruRU" and { 134, 150, 134, 170 } or { 150, 150, 150, 150 }
  for index, width in ipairs(Kit.Mobile() and { 146, 140, 168, 150 } or equal) do
    FIGURES[index] = math.floor(width * Kit.WIDTH / 770)
  end
  RIGHT, SIDE = LEFT + GAP, Kit.WIDTH - LEFT - GAP
  LINES = math.max(4, math.floor((Kit.HEIGHT - 162) / 72))
  LINE = math.floor((Kit.HEIGHT - 162) / (2 * LINES))
  PANEL, ROW = HEAD + LINES * LINE + 8, LEFT - 24
  SPARE = Kit.HEIGHT - TOP - 2 * GAP - 2 * PANEL   -- goes to the last panel, so that both sides end with the page
end

local parts, problem
local figures, town, owned, news
local place   -- the settlement shown

local function Manage(own)
  Window.Open("businesses", own and { place = own.place, kind = own.kind })
end

local function Name(own)
  return L(own.kind) .. " - " .. (Kit.Place(own.place))
end

-- No light under the mouse on this page: its lines are still touched.
local function Line(...)
  local row = Kit.Row(...)
  row:SetScript("OnEnter", nil)
  return row
end

-- What follows the character all along, each a part to touch: its picture, what it is, its
-- value and one word more.
local function BuildFigures(view)
  figures = Kit.View(view, 0, 0, Kit.WIDTH, TOP)
  Skin.Box(figures, "Panel", Skin.PANEL)
  local x = 0
  local mobile = Kit.Mobile()
  local function Figure(key, icon, label, width, click)
    local part = Line(figures, 1, x, 0, width, TOP, click)
    if x > 0 then Skin.Icon(part, "ResourceDivider", 0, -12, 1, TOP - 24) end
    -- On a phone the first one is on the axes of the panel under it: 28 and 52.
    local edge = mobile and (x > 0 and 8 or 16) or 12
    Skin.Icon(part, icon, edge, -(TOP - 24) / 2, 24)
    -- Three lines, 16 apart.
    local from = edge + 24 + (mobile and (x > 0 and 5 or 12) or 8)
    part.from, part.room = from, width - from - (x + width >= Kit.WIDTH and 12 or 4)
    local name = Middle(part, from, -TOP / 2 + 16, "LEFT", Kit.IVORY, SMALL)
    name:SetText(L(label))
    Kit.Fit(name, part.room)
    part.value = Middle(part, from, -TOP / 2, "LEFT")
    part.more = Middle(part, from, -TOP / 2 - 16, "LEFT", Kit.GREY, SMALL)
    figures[key] = part
    x = x + width
  end
  -- The last one: what is carried, then for how long.
  Figure("score", "Score", "BY_SCORE", FIGURES[1], function() Window.Open("rank") end)
  Figure("fortune", "Fortune", "BY_FORTUNE", FIGURES[2], function() Window.Open("rank") end)
  Figure("upkeep", "Maintenance", "UPKEEP_ALL", FIGURES[3], function() Manage() end)
  Figure("hunt", "Hunting", "HUNT", FIGURES[4], function()
    local hunt = UH.Hunt.Current()
    Window.Open("prices", hunt and hunt.place or place)
  end)
  -- A mission under way: its gauge takes the place of the value, above its settlement.
  local part = figures.hunt
  part.bar = Kit.Gauge(part, part.from, -(TOP - 16) / 2, part.room)
  part.bar.gauge.loops = true   -- the next mission starts from 0
  part.bar.text = Middle(part.bar, part.room / 2, -8, "CENTER", nil, SMALL)
  Figure("transport", "Transport", "TRANSPORT", Kit.WIDTH - x, function()
    Window.Open("trade", Deals.Mission() and { type = "mission" } or { view = "haul" })
  end)
end

local function BuildTown(view, page)
  local high = 2 * PANEL + GAP + SPARE
  town = Kit.View(view, RIGHT, -TOP - GAP, SIDE, high)
  Skin.Box(town, "Panel", Skin.PANEL)
  town.choice = Kit.Dropdown(page, town, 12, -5, SIDE - 124, UH.Market.List, Kit.Place, function(id)
    place = id
    Window.Refresh()
  end)
  page.choice = town.choice
  local function Open() if place then Window.Open("prices", place) end end
  Kit.Button(town, SIDE - 104, -5, 92, L("VIEW"), Open, false, 26)
  local picture, link = Kit.Picture(town, 12, -39, SIDE - 24, 84, Open)
  town.picture = picture
  -- Its patron, at the lower right: 6 from the edges of the picture.
  local over = Kit.View(link, 0, 0, SIDE - 24, 84)
  town.patron, town.Plate = Middle(over, SIDE - 24 - 10 - Kit.OVER, -69, "RIGHT", Kit.GOLD, SMALL), Kit.Plate(over, SIDE - 24 - 6, -60, 18)
  local function Id() return place end

  -- Two figures drawn alike, each with its icon, its name and its number.
  local function Figure(x, icon, label)
    local picture = Skin.Icon(town, icon, x + 12, -133, 32)
    local name = Middle(town, x + 52, -138, "LEFT", Kit.IVORY, SMALL)
    name:SetText(L(label))
    return Middle(town, x + 52, Kit.Mobile() and -157 or -155, "LEFT", Kit.IVORY, LARGE), name, picture
  end
  local name
  town.population, name = Figure(0, "Population", "PEOPLE")
  town.trendIcon = Kit.PopulationArrow(town, town.population)
  town.help = Kit.PopulationHelp(town, name, Id)
  town.populationBar = Kit.PopulationBar(town, 52, -167, 150, Id)
  Skin.Icon(town, "ResourceDivider", 214, -131, 1, 52)
  town.happiness, name, town.mask = Figure(214, "HappinessNeutral", "HAPPINESS")
  town.happinessHelp = Kit.HappinessHelp(town, name, Id)

  -- 131 + 52 for the figures, 8 above the line; then four lines of 28. On a phone they take the
  -- height left by 192, 61 for the words under them and 8.
  local FACT, BAR = 28, 174
  if Kit.Mobile() then FACT = math.max(28, math.min(44, math.floor((high - 261) / 4))) end
  Kit.Line(town, 12, -191, SIDE - 24)
  local facts = Line(town, 1, 0, -192, SIDE, high - 194, Open)
  town.treasury = Kit.Fact(facts, "Treasury", L("TREASURY"), 0, FACT, SIDE - 12 - Kit.OVER)
  local security, _, safe = Kit.Fact(facts, "Security", L("SECURITY_LEVEL"), -FACT, FACT, SIDE - 12)
  town.security, town.securityHelp = security, Kit.SecurityHelp(facts, safe, Id)
  town.reserves = {}
  for index, resource in ipairs({ "Food", "Tools" }) do
    local y = -(index + 1) * FACT
    Kit.Fact(facts, resource, L(resource), y, FACT, SIDE - 12)
    local bar = Kit.Gauge(facts, SIDE - 12 - BAR, y - (FACT - 16) / 2, BAR)
    bar.text = Middle(bar, BAR / 2, -8, "CENTER", nil, SMALL)
    town.reserves[resource] = bar
  end
  Kit.Line(facts, 12, -4 * FACT - 4, SIDE - 24)
  town.why = Middle(facts, 52, -4 * FACT - 18, "LEFT", Kit.IVORY)
  -- Two on a line, the third under them.
  town.needs = { Middle(facts, 52, -4 * FACT - 36, "LEFT"), Middle(facts, 52, -4 * FACT - 54, "LEFT") }
end

local function BuildOwned(view)
  owned = Kit.Panel(view, 0, -TOP - GAP, LEFT, PANEL, "Businesses", "")
  Kit.Button(owned, LEFT - 140, -5, 128, L("MANAGE"), function() Manage() end, false, 26)
  owned.rows = {}
  for index = 1, LINES do
    local row = Line(owned, index, 12, -HEAD - (index - 1) * LINE, ROW, LINE, function(self) Manage(self.own) end)
    local first, second = -(LINE / 2 - 7), -(LINE / 2 + 8)
    row.icon = Skin.Icon(row, nil, 4, -(LINE - 24) / 2, 24)
    row.name = Middle(row, 40, first, "LEFT")
    row.detail = Middle(row, 40, second, "LEFT", Kit.IVORY, SMALL)
    row.whole = Middle(row, 40, second, "LEFT", Kit.GREY, SMALL)   -- in its place, on all the line
    row.state = Middle(row, ROW - 4, first, "RIGHT", Kit.IVORY)
    row.output = Middle(row, ROW - 4 - Kit.OVER, second, "RIGHT", Kit.IVORY, SMALL)
    owned.rows[index] = row
  end
  -- Without any: what the first one costs, and how close it is. 152 high with the space around, in
  -- the middle of the panel.
  owned.first = Kit.View(owned, 0, -HEAD - math.floor((PANEL - HEAD - 152) / 2), LEFT, 152)
  for index, icon in ipairs({ "Mine", "Farm", "Forest", "Workshop", "Forge" }) do
    Skin.Icon(owned.first, icon, LEFT / 2 + (index - 3) * 52 - 18, -20, 36)
  end
  Middle(owned.first, LEFT / 2, -72, "CENTER", Kit.IVORY, LARGE):SetText(string.format(L("FROM_PRICE"),
    Whole(UH.Business.Cheapest())))
  owned.saved = Kit.Gauge(owned.first, 72, -88, LEFT - 144)
  owned.saved.text = Kit.Middle(owned.saved, (LEFT - 144) / 2, -8, "CENTER", nil, SMALL)
  Kit.Sentence(owned.first, LEFT / 2, -120, LEFT - 24, "CENTER", Kit.IVORY):SetText(L("HOW_TO_BUY"))
end

-- The latest actions of the players; each opens the journal on its subject.
local function BuildNews(view)
  news = Kit.Panel(view, 0, -TOP - 2 * GAP - PANEL, LEFT, PANEL + SPARE, "Journal", L("LATEST_NEWS"))
  Kit.Button(news, LEFT - 140, -5, 128, L("JOURNAL"), function() Window.Open("journal", "all") end, false, 26)
  news.list = Kit.Scroll(news, 12, -HEAD, ROW)
  local body = news.list.body
  local wide = body:GetWidth()
  news.rows = {}
  for index = 1, NEWS do
    local row = Line(body, index, 0, -(index - 1) * LINE, wide, LINE, function(self)
      if news.list.Slid() then return end
      Window.Open("journal", UH.Journal.Category(self.line))
    end)
    Window.News.Make(row, wide, LINE)
    news.list.Button(row, (index - 1) * LINE, LINE)
    news.rows[index] = row
  end
  news.empty = Kit.Sentence(news, LEFT / 2, -HEAD - LINES * LINE / 2, LEFT - 24, "CENTER", Kit.IVORY)
end

local function Set(part, value, color, more, moreColor)
  part.value:SetText(value)
  Kit.Color(part.value, color or Kit.WHITE)
  -- A warning is never in small letters.
  Kit.Font(part.more, moreColor == Kit.RED and "GameFontHighlight" or SMALL)
  part.more:SetText(more or "")
  Kit.Fit(part.value, part.room)
  Kit.Fit(part.more, part.room)
  Kit.Color(part.more, moreColor or Kit.GREY)
end

local function Crowns(amount)
  return string.format(L("CROWNS_HELD"), amount)
end

local function Rank(part, by, show)
  local list = UH.Score.Board(by)
  for index, entry in ipairs(list) do
    if entry.mine then
      return Set(part, show(Whole(entry.value)), Kit.WHITE, string.format(L("RANK_PLACE"), index, #list), index == 1 and Kit.GOLD)
    end
  end
  Set(part, show("0"), Kit.GREY)
end

-- What all the businesses cost, and when the first one must be paid, or is lost.
local function RefreshUpkeep(first)
  if not first then return Set(figures.upkeep, Crowns("0"), Kit.GREY) end
  local total, left = UH.Owner.TotalUpkeep(), first.business.paidUntil - UH.Network.Now()
  local late = first.state == "late"
  if late then left = left + UH.Settings.business.graceDays * 86400 end
  Set(figures.upkeep, Crowns(Whole(total)), UH.Purse.Get("Crowns") < total and Kit.ORANGE or Kit.WHITE,
    string.format(L(late and "LOST_IN" or "DUE_IN"), math.max(0, left) / 86400), late and Kit.RED)
end

local function RefreshHunt()
  local hunt, H = UH.Hunt.Current(), UH.Settings.hunt
  local bar = figures.hunt.bar
  Kit.Shown(bar, hunt)
  if hunt then
    bar.Set(hunt.kills / H.monsters, "BarNormal")
    bar.text:SetText(hunt.kills .. " / " .. H.monsters)
    return Set(figures.hunt, "", nil, (Kit.Place(hunt.place)), Kit.WHITE)
  end
  local left = math.max(0, H.perDay - (UH.Hunt.Today() or 0))
  Set(figures.hunt, Crowns("+" .. Whole(UH.Hunt.MOST)), left > 0 and Kit.GREEN or Kit.GREY, string.format(L("HUNTS_LEFT"), left))
end

-- The one under way, else those to take and what the best one pays.
local function RefreshTransport()
  local mission = Deals.Mission()
  if mission then
    local goods = Skin.TextIcon(mission.resource) .. " " .. Whole(mission.units)
    if not mission.loaded then
      return Set(figures.transport, L("LOAD") .. " " .. goods, Kit.ORANGE, (Kit.Place(mission.place)))
    end
    local minutes = math.max(0, math.ceil((mission.deadline - UH.Network.Now()) / 60))
    local to, part = Kit.Place((UH.Trade.Where(mission.to))), figures.transport
    Set(part, goods .. " - " .. string.format(L("MINUTES"), minutes), minutes <= 10 and Kit.RED or Kit.GOLD,
      string.format(L("TO_PLACE"), to))
    -- A long name keeps its line to itself.
    if (part.more:GetStringWidth() or 0) > part.room then
      part.more:SetText(to)
      Kit.Fit(part.more, part.room)
    end
    return
  end
  local count, best = 0, 0
  for _, item in ipairs(Deals.Market()) do
    if item.type == "haul" then
      count = count + 1
      best = math.max(best, Deals.Get(item.place, item.owner, "haul" .. item.business .. item.slot).reward)
    end
  end
  if count == 0 then return Set(figures.transport, "-", Kit.GREY, L("HAUL_NONE")) end
  Set(figures.transport, Crowns("+" .. Whole(best)), Kit.GREEN, string.format(L("TO_TAKE"), count))
end

-- What it must be sold to grow, or why nothing is missing.
local function RefreshNeeds(state)
  local growth, lacks = state and UH.Market.Growth(state), {}
  for index, lack in ipairs(state and UH.Market.Lacking(state) or {}) do
    lacks[index] = Skin.TextIcon(lack.resource) .. " " .. Whole(lack.amount) .. " " .. L(lack.resource)
  end
  local party = Kit.Party(state)
  if lacks[1] then
    town.why:SetText((party and party .. " - " or "") .. L("TO_GROW"))
  else
    town.why:SetText(party or growth and L(growth.homes and "GROWTH_BUILDING" or "GROWS") or "")
  end
  Kit.Fit(town.why, SIDE - 64)
  Kit.Color(town.why, party and Kit.GOLD or Kit.IVORY)
  town.needs[1]:SetText(table.concat(lacks, "  ", 1, math.min(2, #lacks)))
  town.needs[2]:SetText(lacks[3] or "")
  for _, text in ipairs(town.needs) do Kit.Fit(text, SIDE - 64) end
end

-- Puts something right after a value, whatever its length.
local function After(object, value, gap)
  object:ClearAllPoints()
  object:SetPoint("LEFT", value, "LEFT", (value:GetStringWidth() or 0) + gap, 0)
end

local function RefreshTown()
  Kit.About(place)
  local state = place and UH.Market.State(place)
  local trend = state and UH.Market.Trend(state)
  town.choice.Refresh(place)
  local patron = Window.Patron.Name(place)
  town.patron:SetText(patron)
  town.Plate(patron ~= "" and (town.patron:GetStringWidth() or 0) + 8 + Kit.OVER or 0)
  Skin.Cover(town.picture, UH.Textures[place] and place or Kit.FACTIONS[UH.Core().Faction()] or Kit.FACTIONS.A)
  town.population:SetText(state and Whole(state.population) .. " / " .. Whole(state.housing) or "-")
  Kit.SetPopulationTrend(town.trendIcon, trend)
  After(town.trendIcon, town.population, 4)
  Kit.SetPopulationHelp(town.help, state)
  Kit.SetPopulationBar(town.populationBar, state, trend)
  local happiness = state and UH.Settlement.Happiness(state)
  town.happiness:SetText(happiness and string.format(L("PERCENT"), math.floor(happiness)) or "-")
  if happiness then Kit.HappinessColor(town.happiness, happiness) else Kit.Color(town.happiness, Kit.IVORY) end
  Kit.HappinessIcon(town.mask, happiness)
  Kit.SetHappinessHelp(town.happinessHelp, state)
  town.treasury:SetText(state and Crowns(Whole(state.treasury)) or "-")
  local zone = state and UH.Hunt.Zone(place)
  local security = state and UH.Security.Percent(zone and UH.Owner.Security(zone) or 0)
  town.security:SetText(security and string.format(L("PERCENT"), security) or "-")
  if security then Kit.HappinessColor(town.security, security) else Kit.Color(town.security, Kit.WHITE) end
  Kit.Shown(town.securityHelp, state)
  for resource, bar in pairs(town.reserves) do
    local days = state and UH.Settlement.Days(state, resource)
    Kit.Level(bar, days and days / UH.Settings.settlement.limitDays[resource] or 0)
    bar.text:SetText(days and string.format(L("RESERVE_DAYS"), days) or "-")
  end
  RefreshNeeds(state)
end

-- What waits for its owner first.
local function Sorted(list)
  local rows = {}
  for index, own in ipairs(list) do rows[index] = { own = own, state = UH.Owner.Status(own), index = index } end
  table.sort(rows, function(a, b)
    if a.state ~= b.state then return URGENT[a.state] < URGENT[b.state] end
    return a.index < b.index
  end)
  return rows
end

-- "Gold 1 260  Iron 2 520", with their pictures.
local function Goods(kind, amounts, sign)
  local list = {}
  for index, resource in ipairs(GOODS[kind]) do
    list[index] = Skin.TextIcon(resource) .. " " .. sign .. Whole(amounts[resource] or 0)
  end
  return table.concat(list, "  ")
end

local function ShowBusiness(row, own, state)
  local _, output = UH.Owner.Output(own.place, own.kind)
  Skin.Apply(row.icon, Kit.ICONS[own.kind])
  row.name:SetText(L(own.kind) .. " - " .. (Kit.Place(own.place)))
  row.detail:SetText(string.format(L("READY"), Goods(own.kind, own.business.stock, "")))
  row.whole:SetText("")
  row.state:SetText(state == "active" and string.format(L("PAID"), (own.business.paidUntil - UH.Network.Now()) / 86400)
    or L("STATE_" .. state))
  if state == "active" then
    Kit.PaidColor(row.state, (own.business.paidUntil - UH.Network.Now()) / 86400, COLORS[state])
  else
    Kit.Color(row.state, COLORS[state])
  end
  row.output:SetText(string.format(L("OUTPUT_DAY"), Goods(own.kind, output, "+")))
  Kit.Beside(row.name, row.state, ROW - 44)
  Kit.Beside(row.output, row.detail, ROW - 46)
  Kit.Color(row.output, state == "active" and Kit.IVORY or Kit.GREY)
end

-- After the last one: what one more costs, and what all of them would then cost a week.
local function ShowNext(row, list)
  local price, count = UH.Business.Cheapest(), #list + 1
  local upkeep = UH.Business.Upkeep("farm", count)
  for _, own in ipairs(list) do upkeep = upkeep + UH.Business.Upkeep(own.kind, count) end
  Skin.Apply(row.icon, "Businesses")
  row.name:SetText(L("NEXT_BUSINESS"))
  row.detail:SetText("")
  row.whole:SetText(string.format(L("NEXT_UPKEEP"), Whole(upkeep)))
  row.state:SetText(string.format(L("FROM_PRICE"), Whole(price)))
  Kit.Color(row.state, UH.Purse.Get("Crowns") >= price and Kit.GREEN or Kit.IVORY)
  row.output:SetText("")
end

local function RefreshOwned(list)
  owned.title:SetText(list[1] and string.format(L("MY_BUSINESSES"), #list) or L("FIRST_BUSINESS"))
  Kit.Fit(owned.title, LEFT - 140 - 52 - 8)
  local sorted = Sorted(list)
  for index, row in ipairs(owned.rows) do
    local entry = sorted[index]
    row.own = entry and entry.own
    Kit.Shown(row, list[1] and index <= #list + 1)
    if entry then ShowBusiness(row, entry.own, entry.state)
    elseif list[1] and index == #list + 1 then ShowNext(row, list) end
  end
  Kit.Shown(owned.first, not list[1])
  if not list[1] then
    local crowns = UH.Purse.Get("Crowns")
    owned.saved.Set(crowns / UH.Business.Cheapest(), "BarNormal")
    owned.saved.text:SetText(Crowns(Whole(crowns)))
  end
end

local function RefreshNews()
  local lists, now = UH.Journal.Lists(), UH.Network.Now()
  local all = lists and lists.all or {}
  local count, read = math.min(NEWS, #all), news.rows[1].line
  -- News that come in above do not move the lines being read.
  for index = 2, count do
    if all[index] == read then news.list.Shift((index - 1) * LINE) break end
  end
  for index, row in ipairs(news.rows) do
    local line = all[index]
    Kit.Shown(row, line)
    if line then Window.News.Write(row, line, now) end
  end
  news.empty:SetText(all[1] and "" or L(lists and "JOURNAL_NONE" or "LOADING"))
  news.list.Set(count * LINE, LINES * LINE)
end

Window.Page({
  key = "home",
  label = "HOME",
  icon = "Home",
  Build = function(view)
    Measure()
    parts = Kit.View(view, 0, 0, Kit.WIDTH, Kit.HEIGHT)
    problem = Middle(view, Kit.WIDTH / 2, -Kit.HEIGHT / 2)
    BuildFigures(parts)
    BuildTown(parts, view)
    BuildOwned(parts)
    BuildNews(parts)
  end,
  -- On the settlement of the zone, else the nearest, or the last one looked at when the
  -- player's place is unknown. What the player then chooses stays until the window closes.
  Reset = function() place = UH.Market.Nearest() or place end,
  Open = function()
    town.choice.Close()
    news.list.Top()
  end,
  Refresh = function()
    local core, why = UH.Core()
    local ready = core and UH.Character() and UH.Purse.Get("Crowns") and UH.Network.Now()
    Kit.Shown(parts, ready and true or false)
    problem:SetText(ready and "" or L(why or "LOADING"))
    if not ready then return end
    place = place or UH.Market.Nearest() or UH.Market.List()[1]
    local list = UH.Owner.List()
    Rank(figures.score, "score", function(value) return value end)
    Rank(figures.fortune, "fortune", Crowns)
    RefreshUpkeep(list[1])
    RefreshHunt()
    RefreshTransport()
    RefreshTown()
    RefreshOwned(list)
    RefreshNews()
  end,
})
