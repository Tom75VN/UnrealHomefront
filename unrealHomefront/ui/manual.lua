local UH = UnrealHomefront
local L, Skin, Window = UH.L, UH.Skin, UH.Window
local Business, Money, Kit = UH.Business, UH.Money, Window.Kit
local Text, Whole = Kit.Text, Kit.Whole

-- The full guide of the addon, opened by the question mark of the window: the subjects on
-- the left, one page on the right. The first steps are another page (ui/start.lua).
--
-- The texts are in locales/manual_*.lua: for each page its title, then its lines.
--   "# Title", "- point", "" for a gap, anything else is a paragraph;
--   "@Text" is a point written once for each settlement of the player's faction;
--   {page} or {page:text} opens another page;
--   [name] is one of the Values below, or the text of a key of locales/*.lua.
-- A text never holds a number of the game: Values reads them all when a page opens, so
-- that the guide follows every new balance (tools/test_game_manual.lua).
local GROUPS = {
  { icon = "Check", "welcome", "window", "crowns", "mint", "patron" },
  { icon = "Mine", "gathering", "resources", "dungeons", "refugees" },
  { icon = "Settlements", "settlements", "population", "tavern", "prices", "production" },
  { icon = "Forest", "potential", "hunting", "security" },
  { icon = "Businesses", "businesses", "upkeep", "licences", "workshops" },
  { icon = "Trade", "orders", "offers", "transport" },
  { icon = "Info", "rankings", "journal", "warfront", "updates", "words" },
}
local ICONS = { welcome = "Home", window = "Settings", crowns = "Crowns", patron = "Score", gathering = "Gold", resources = "Wood",
  dungeons = "Supplies", refugees = "Refugees", settlements = "Treasury", population = "Population", tavern = Kit.ICONS.tavern, prices = "Coins", mint = "Mint",
  production = "Forge", potential = "Food", hunting = "Hunting", security = "Security", businesses = "Fortune",
  upkeep = "Maintenance", licences = "Farm", workshops = "Workshop", orders = "Orders", offers = "Coins",
  transport = "Transport", rankings = "Rankings", journal = "Journal", warfront = "Emblem", updates = "Sync", words = "Help" }
local GROUP = {}   -- the group of each page
for index, pages in ipairs(GROUPS) do
  for _, key in ipairs(pages) do GROUP[key] = index end
end

-- The list: heights of a group and of a page, pages of a group at most. Down it, at most:
-- 36 + 8 + 7 x (32 + 4) + 4 + 5 x 28 = 440. On a phone they are higher and slide.
local LEFT, GAP, FOLD, ROW, ROWS = 252, 8, 32, 28, 5
local RIGHT, SIDE = LEFT + GAP, nil
local MARGIN, TOP, LINE, LINES = 12, -44, 18, nil    -- the page: its lines before a next one is needed
local FOLD_WIDTH = LEFT - 24
-- Read when the page is made: a phone has its own size (ui/window_mobile.lua).
local function Size()
  SIDE, LINES = Kit.WIDTH - RIGHT, math.floor((Kit.HEIGHT - 90) / LINE)
  if Kit.Mobile() then FOLD, ROW, FOLD_WIDTH = 40, 40, LEFT - 24 - 8 - Kit.SCROLL end
end
local BULLET, ICON, SIGN = 16, 15, 12                -- widths: a point, an icon, at least that of a Chinese sign
local KEPT = 30                                      -- pages Back goes through

local list, reader, ruler
local current, screen, screens = "welcome", 1, nil   -- screens: the page as drawn, nil when to be made again
local unfolded = 1   -- the group whose pages are listed, 0 for none
local history = {}
local pools = {}

local function Texts()
  return UH.Manual[UH.Language()] or UH.Manual.enUS
end

-- Values ----------------------------------------------------------------------------

local function Number(value)
  return value < 1000 and string.format("%.4g", value) or Whole(value)
end

local function Crowns(value)
  return UH.Crown .. " " .. Number(value) .. " CR"
end

local function Minutes(seconds) return Number(math.ceil(seconds / 60)) end

local function Values()
  local S, core = UH.Settings, UH.Core()
  local M, P, B, T, H = S.money, S.production, S.business, S.settlement, S.hunt
  local R = S.refugees
  local perGold, player = M.crownsPerGold, Money.GoldBase()
  local crafts = P.privateMaxPerDay / P.privateOutput
  local values = {
    tax = Number(M.taxPercent), capture = Crowns(M.captureBonus), least = Crowns(1),
    outpostSupplies = Number(S.supplies.outpost), strongholdSupplies = Number(S.supplies.stronghold),
    perGold = Crowns(perGold), goldPlayer = Crowns(player), goldTreasury = Crowns(perGold - player),
    mintLeast = Crowns(M.mintCapMinimum), mintPer = Crowns(M.mintCapPerInhabitant),
    mintSeconds = Number(M.mintSecondsPerGold),
    injection = Crowns(M.injectionPerInhabitant), injectionBelow = Crowns(M.injectionThreshold),
    whenEmpty = Number(S.price.emptyPercent), whenFull = Number(S.price.limitPercent),
    absent = Number(S.price.zone.absentPercent), rich = Number(S.price.zone.richPercent),
    richPotential = Number(S.price.zone.richPotential),
    people = "100", minPeople = Number(T.start.population), limitDays = Number(T.limitDays.Food),
    happyDays = Number(T.fullHappinessDays), stable = Number(T.stableHappinessPercent),
    growth = Number(T.growthPercent), decline = Number(T.declinePercent),
    freeHomes = Number(T.freeHousingPercent), placeCost = Number(T.materialsPerPlace),
    ironCraft = Number(P.ironPerCraft), woodCraft = Number(P.woodPerCraft),
    publicOutput = Number(P.publicOutput), privateOutput = Number(P.privateOutput),
    publicDay = Number(T.needPer100.Iron / P.ironPerCraft * P.publicMaxPercent / 100 * P.publicOutput),
    relayDays = Number(P.publicRelayDays), privateDay = Number(P.privateMaxPerDay),
    privateDayMost = Number(P.privateMaxPerDay * (100 + P.supplyBonusPercent) / 100),
    craftsPerSupply = Number(P.craftsPerSupply), supplyBonus = Number(P.supplyBonusPercent),
    privateDays = Number(P.privateStockDays), stockIron = Number(crafts * P.ironPerCraft * P.privateStockDays),
    stockWood = Number(crafts * P.woodPerCraft * P.privateStockDays), stockMade = Number(P.privateMaxPerDay * P.privateStockDays),
    stockSupplies = Number(crafts / P.craftsPerSupply * P.privateSupplyDays),
    ironAmount = Number(S.ironGathering.amount), ironSeconds = Number(S.ironGathering.seconds),
    ironStock = Number(S.ironGathering.stock), ironLimit = Number(S.ironGathering.carryLimit),
    ironRefill = Minutes(S.ironGathering.stock / S.ironGathering.refillPerMinute * 60),
    poorPlace = Number(S.placeStock.poorPercent), richPlace = Number(S.placeStock.richPercent),
    richPlacePotential = Number(S.placeStock.richPotential),
    trash = Number(S.supplies.trash), boss = Number(S.supplies.boss), finish = Number(S.supplies.finish),
    suppliesLimit = Number(S.supplies.carryLimit), productLimit = Number(S.products.carryLimit),
    buyMine = Crowns(B.price.mine), buyForge = Crowns(B.price.forge), buyWorkshop = Crowns(B.price.workshop),
    buyFarm = Crowns(B.price.farm), buyForest = Crowns(B.price.forest), ownerPercent = Number(B.pricePercentPerOwner),
    upkeepDays = Number(B.upkeepDays), graceDays = Number(B.graceDays), upkeepMore = Number(B.upkeepPercentPerOther),
    upkeepOne = Crowns(Business.Upkeep("mine", 1)), upkeepTwo = Crowns(Business.Upkeep("mine", 2)),
    upkeepThree = Crowns(Business.Upkeep("mine", 3)), upkeepForge = Crowns(Business.Upkeep("forge", 1)),
    upkeepWorkshop = Crowns(Business.Upkeep("workshop", 1)), upkeepFarm = Crowns(Business.Upkeep("farm", 1)),
    upkeepForest = Crowns(Business.Upkeep("forest", 1)),
    balanced = Number(B.licence.potentialPercent), double = Number(2 * B.licence.potentialPercent),
    mineGold = Number(B.licence.perDay.mine.Gold), mineIron = Number(B.licence.perDay.mine.Iron),
    farmFood = Number(B.licence.perDay.farm.Food), forestWood = Number(B.licence.perDay.forest.Wood),
    stockDays = Number(B.licence.stockDays), zoneCap = Number(B.licence.zoneCap),
    advised = Number(S.market.advisedPercent), maxPrice = Number(S.market.maxPriceTimes), orderAbove = Number(S.market.orderAbovePercent),
    perBusiness = Number(S.market.perBusiness), changeMinutes = Minutes(S.market.priceChangeSeconds),
    previousMinutes = Minutes(S.market.previousSeconds),
    haulMinutes = Minutes(S.transport.seconds), haulReward = Crowns(S.transport.maxReward),
    haulPercent = Number(S.transport.valuePercent),
    huntKills = Number(H.monsters), huntCrowns = Crowns(H.crowns + H.created), huntMost = Crowns(H.monsters * (H.crowns + H.created)),
    huntShare = Crowns(H.monsters * H.crowns), huntsPerDay = Number(H.perDay),
    securityStep = Number(S.security.perMission), securityBonus = Number(S.security.bonusPercent),
    securityLoss = Number(math.floor(100.5 - 100 * (S.security.keptPerHour / 1000000) ^ 24)),
    refugeeUnits = Number(R.gatherUnits), refugeeGather = Number(R.gatherPercent), refugeeHours = Number(R.gatherHours),
    refugeeQuest = Number(R.questPercent), refugeeKill = Number(R.killPercent), refugeeHunt = Number(R.perHunt),
    refugeeDungeon = Number(R.perDungeon), refugeesPerDay = Number(R.perDay), refugeesLimit = Number(R.carryLimit),
    tavernFood = Number(S.tavern.gaugePer100), tavernPeople = Number(S.tavern.arrivePercent), tavernTimes = Number(S.tavern.growthTimes),
    tavernHours = Number(S.tavern.partyHours), tavernRest = Number(S.tavern.restHours),
    giftLeast = Crowns(S.patron.minimum),
    perUnit = Number(S.score.perUnit), carried = Number(S.score.carriedPerPoint),
    towns = Number(#UH.Market.List()), newsDays = Number(S.ledger.windowDays),
  }
  for resource, price in pairs(S.price.base) do values["price" .. resource] = Crowns(price) end
  for resource, need in pairs(T.needPer100) do values["need" .. resource] = Number(need) end
  local rules = core and core.Rules
  if rules then
    values.level, values.gatherSeconds, values.gatherAmount = Number(rules.minLevel), Number(rules.seconds), Number(rules.amount)
    -- The limits of the Warfront installed, which may be older than Core.
    for resource, limit in pairs(rules.caps) do values["limit" .. resource] = Number(select(2, core.Get(resource)) or limit) end
    for kind, gain in pairs(rules.gains) do values[kind] = Number(gain.amount) end
    for _, place in pairs(rules.kinds) do
      values["stock" .. place.resource .. "Place"] = Number(place.stock)
      values["refill" .. place.resource] = Minutes(place.stock / place.refill * 60)
    end
  end
  return values
end

-- Lines -------------------------------------------------------------------------------

local HARD = "\1"                      -- a space that never ends a line
local CLOSING = "，。：；！？）、"        -- never at the start of a line

-- The width of one line. The ruler is never shown nor given a width; an icon is measured
-- wrongly by the client, and a Chinese sign may be missing from its font.
local function Measure(text)
  ruler:SetText(text)
  local width = ruler:GetStringWidth()
  if type(width) == "number" and width > 0 then return width end
  return select(2, string.gsub(text, "[^\128-\191]", "")) * 6   -- not drawn yet
end
local function Width(text)
  local icons, signs
  text, icons = string.gsub(text, "|T[^|]*|t", "")
  text, signs = string.gsub(text, "[\227-\239][\128-\191][\128-\191]", "")
  return icons * ICON + (signs > 0 and signs * math.max(SIGN, Measure("中")) or 0) + (text ~= "" and Measure(text) or 0)
end

-- Adds the words of a text to a list: { text, link, space = one stands before it, glue = it
-- stays on the line of the word before }. Chinese has no spaces: any sign may start a line.
local function Split(words, text, link, spaced)
  for gap, chunk in string.gmatch(text, "( *)([^ ]+)") do
    local run, space, free = "", spaced or gap ~= "", false
    local function Flush()
      if run == "" then return end
      words[#words + 1] = { text = string.gsub(run, HARD, " "), link = link, space = space, glue = not space and not free }
      run, space = "", false
    end
    for sign in string.gmatch(chunk, "[%z\1-\127\194-\244][\128-\191]*") do
      local wide = #sign == 3 and string.byte(sign) >= 227 and not string.find(CLOSING, sign, 1, true)
      if wide and string.sub(run, -3) ~= "（" then Flush() end
      if run == "" then free = wide end
      run = run .. sign
    end
    Flush()
    spaced = false
  end
  return string.sub(text, -1) == " " or text == "" and spaced
end

local function Words(text, values)
  text = string.gsub(text, "%[([%w_]+)%]", function(name) return (string.gsub(values[name] or L(name), " ", HARD)) end)
  text = string.gsub(text, " ([:;!?])", HARD .. "%1")
  local words, from, spaced = {}, 1, false
  while true do
    local start, finish, key, label = string.find(text, "{(%w+):?([^}]*)}", from)
    spaced = Split(words, string.sub(text, from, (start or 0) - 1), nil, spaced)
    if not start then return words end
    if label == "" then label = Texts()[key][1] end
    spaced = Split(words, label, key, spaced)
    from = finish + 1
  end
end

-- A text cut in lines of this width, none ever cut by the client. A line is a list of
-- { text, link, x, width }: what follows itself and opens the same page is one part.
local function Wrap(lines, text, values, left, look)
  local words, room = Words(text, values), SIDE - 2 * MARGIN - left
  local blank = math.max(3, Measure("a a") - Measure("aa"))
  local line, x
  for index, word in ipairs(words) do
    local width = Width(word.text)
    local whole, after = width, index + 1
    while words[after] and words[after].glue do
      whole = whole + Width(words[after].text)
      after = after + 1
    end
    local space = word.space and blank or 0
    if not line or not word.glue and x + space + whole > room then
      line, x, space = { left = left, look = look, bullet = look == "bullet" and not line }, 0, 0
      lines[#lines + 1] = line
    end
    local last = line[#line]
    if last and last.link == word.link then
      last.text = last.text .. (space > 0 and " " or "") .. word.text
      last.width = Width(last.text)
    else
      last = { text = word.text, link = word.link, x = x + space, width = width }
      line[#line + 1] = last
    end
    x = last.x + last.width
  end
end

local function Zone(place)
  local zone = UH.World.zones[UH.Hunt.Zone(place) or ""] or {}
  local name, where = Kit.Place(place)
  return { town = name, zone = where, zoneWood = Number(zone.Wood or 0), zoneFood = Number(zone.Food or 0),
    zoneIron = Number(zone.Iron or 0), zoneGold = Number(zone.Gold or 0) }
end

-- The page, in parts that fit: a title never ends one, a gap never starts one.
local function Compose(key)
  local lines, values = {}, Values()
  for index, text in ipairs(Texts()[key]) do
    local mark = string.sub(text, 1, 1)
    if index == 1 then -- its title, in the head of the panel
    elseif text == "" then lines[#lines + 1] = {}
    elseif mark == "#" then
      lines[#lines + 1] = {}
      Wrap(lines, string.sub(text, 3), values, 0, "title")
    elseif mark == "-" then Wrap(lines, string.sub(text, 3), values, BULLET, "bullet")
    elseif mark == "@" then
      for _, place in ipairs(UH.Market.List()) do
        Wrap(lines, string.sub(text, 2), setmetatable(Zone(place), { __index = values }), BULLET, "bullet")
      end
    else Wrap(lines, text, values, 0) end
  end
  local parts = { {} }
  for _, line in ipairs(lines) do
    local part = parts[#parts]
    if #part + (line.look == "title" and 2 or 1) > LINES then
      part = {}
      parts[#parts + 1] = part
    end
    if line[1] or part[1] then part[#part + 1] = line end
  end
  return parts
end

-- Drawing -------------------------------------------------------------------------------

local function Go(key, back)
  if not GROUP[key] then return end
  if not back and key ~= current then
    history[#history + 1] = current
    if #history > KEPT then table.remove(history, 1) end
  end
  current, screen, screens, unfolded = key, 1, nil, GROUP[key]
  Window.Refresh()
end

local MAKE = {
  text = function() return Text(reader, 0, 0, SIDE) end,
  dot = function()
    local dot = Skin.Icon(reader, nil, 0, 0, 4)
    dot:SetTexture("Interface\\Buttons\\WHITE8X8")
    dot:SetVertexColor(Kit.GOLD[1], Kit.GOLD[2], Kit.GOLD[3])
    return dot
  end,
  link = function()
    local link = Kit.Link(reader, 0, 0, 1, LINE, function(self) Go(self.key) end)
    if Kit.Mobile() then link:SetHitRectInsets(-6, -6, -4, -4) end   -- easier to touch
    link.name = Text(link, 0, 0, 1, "LEFT", Kit.ORANGE)
    link:SetScript("OnEnter", function() Kit.Color(link.name, Kit.WHITE) end)
    link:SetScript("OnLeave", function() Kit.Color(link.name, Kit.ORANGE) end)
    link:SetScript("OnHide", function() Kit.Color(link.name, Kit.ORANGE) end)
    return link
  end,
}

-- One more piece of this kind, used again from page to page. Shown, then placed: a hidden
-- one does not always take its place.
local function Take(kind, x, y)
  local pool = pools[kind]
  pool.used = pool.used + 1
  local piece = pool[pool.used] or MAKE[kind]()
  pool[pool.used] = piece
  piece:Show()
  piece:ClearAllPoints()
  piece:SetPoint("TOPLEFT", reader, "TOPLEFT", x, y)
  return piece
end

local function Draw()
  for kind in pairs(MAKE) do
    pools[kind] = pools[kind] or {}
    pools[kind].used = 0
  end
  for index, line in ipairs(screens[screen]) do
    local y = TOP - (index - 1) * LINE
    if line.bullet then Take("dot", MARGIN + 2, y - 6) end
    for _, part in ipairs(line) do
      local x, piece = MARGIN + line.left + part.x, nil
      if part.link then
        piece = Take("link", x, y)
        piece.key = part.link
        piece:SetWidth(part.width)
        piece.name:SetText(part.text)
      else
        piece = Take("text", x, y)
        piece:SetText(part.text)
        Kit.Color(piece, line.look == "title" and Kit.HEADING or Kit.WHITE)
      end
    end
  end
  for _, pool in pairs(pools) do
    for index = pool.used + 1, #pool do pool[index]:Hide() end
  end
end

-- Every group, and under the one unfolded its pages. Shown, then placed, as Take does.
local function ShowList()
  local scroll = list.scroll   -- on a phone
  local texts, y = Texts(), scroll and 0 or -44
  local function Put(piece, height)
    piece:ClearAllPoints()
    piece:SetPoint("TOPLEFT", scroll and scroll.body or list, "TOPLEFT", scroll and 0 or 12, y)
    if scroll then piece.cut.y = -y end
    y = y - height
  end
  local pages = GROUPS[unfolded] or {}
  for index, row in ipairs(list.rows) do
    local key = pages[index]
    row.key = key
    Kit.Shown(row, key)
    if key then
      Skin.Apply(row.icon, ICONS[key])
      row.name:SetText(texts[key][1])
      Kit.Fit(row.name, FOLD_WIDTH - 46)
      row.Mark(key == current and "Selected" or "Normal")
    end
  end
  for index, fold in ipairs(list.folds) do
    fold.Unfold(index == unfolded)
    Put(fold, FOLD + 4)
    if index == unfolded then
      for place = 1, #pages do Put(list.rows[place], ROW) end
      y = y - 4
    end
  end
  if scroll then scroll.Set(-y, Kit.HEIGHT - 36 - 8 - 8) end
end

Window.Page({
  key = "manual",
  aside = true,
  Build = function(view)
    Size()
    list = Kit.Panel(view, 0, 0, LEFT, Kit.HEIGHT, "Help", L("MANUAL"))
    list.folds, list.rows = {}, {}
    local holder, scroll = list, nil
    if Kit.Mobile() then
      scroll = Kit.Scroll(list, 12, -44, LEFT - 24)
      holder, list.scroll = scroll.body, scroll
    end
    local function Slid() return scroll and scroll.Slid() end
    for index, pages in ipairs(GROUPS) do
      list.folds[index] = Kit.Fold(holder, 0, 0, FOLD_WIDTH, FOLD, pages.icon, Texts().groups[index], function()
        if Slid() then return end
        unfolded = unfolded ~= index and index or 0
        ShowList()
      end)
      if scroll then list.folds[index].cut = scroll.Button(list.folds[index], 0, FOLD) end
    end
    for index = 1, ROWS do
      local row = Kit.Row(holder, index, 0, 0, FOLD_WIDTH, ROW, function(self) if not Slid() then Go(self.key) end end)
      -- Under the picture and the word of its group.
      row.icon = Skin.Icon(row, nil, 12, -(ROW - 16) / 2, 16, 16, "OVERLAY")
      row.name = Kit.Middle(row, 40, -ROW / 2, "LEFT")
      if scroll then row.cut = scroll.Button(row, 0, ROW) end
      list.rows[index] = row
    end
    reader = Kit.Panel(view, RIGHT, 0, SIDE, Kit.HEIGHT, nil, "")
    local back = Kit.Mobile() and 100 or 140
    reader.back = Kit.Button(reader, 12, -5, back, L("BACK"), function() Go(table.remove(history), true) end, false, 26)
    -- In the middle of what the button leaves: 12, the button and 8 on its left, 12 on its right.
    reader.title:ClearAllPoints()
    reader.title:SetPoint("CENTER", reader, "TOPLEFT", (back + 20 + SIDE - 12) / 2, -18)
    reader.room = SIDE - back - 32
    reader.pages = Kit.Pages(reader, 38 - Kit.HEIGHT, function(step)
      screen = screen + step
      Draw()
    end)
    local hidden = Kit.View(view, 0, 0, 1, 1)
    hidden:Hide()
    ruler = Text(hidden, 0, 0, 1)
  end,
  -- target: a page, or nil for the last one read. Its numbers are read again.
  Open = function(target)
    if GROUP[target or ""] then current = target end
    screen, screens, unfolded = 1, nil, GROUP[current]
  end,
  Refresh = function()
    if not screens then
      screens = Compose(current)
      reader.title:SetText(Texts()[current][1])
      Kit.Fit(reader.title, reader.room)
      ShowList()
      Draw()
    end
    reader.pages.Set(screen, #screens)
    Kit.Enabled(reader.back, history[1] ~= nil)
  end,
})
