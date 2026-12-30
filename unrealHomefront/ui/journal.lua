local UH = UnrealHomefront
local L, Skin, Window, Journal = UH.L, UH.Skin, UH.Window, UH.Journal
local Kit = Window.Kit
local Middle, Whole = Kit.Middle, Kit.Whole

-- The journal: what the players did lately. The subjects on the left, their news on the right,
-- the latest first. The first tab shows the very latest, drawn alike (Window.News).
local SUBJECTS = { { key = "all", label = "JOURNAL_ALL", icon = "Journal" },
  { key = "sales", label = "TITLE", icon = "Settlements" },
  { key = "businesses", label = "BUSINESSES", icon = "Businesses" },
  { key = "trade", label = "TRADE", icon = "Trade" },
  { key = "transports", label = "TRANSPORTS", icon = "Transport" },
  { key = "hunts", label = "JOURNAL_HUNTS", icon = "Hunting" },
  { key = "refugees", label = "REFUGEES", icon = "Refugees" } }
local SUBJECT = {}
for _, subject in ipairs(SUBJECTS) do SUBJECT[subject.key] = subject end
local SMALL = "GameFontHighlightSmall"

-- One news -----------------------------------------------------------------------------

local function Resource(line) return L(line.resource) end
local function Goods(line) return Whole(line.quantity or line.units) .. " " .. L(line.resource) end
local function With(line) return line.owner, Goods(line) end
local function Business(line) return L(line.business) end
-- What completes the text DID_<kind> of an action. A delivered transport only tells its
-- goods: its line counts those sold.
local ABOUT = { S = Goods, W = Goods, R = Goods, Y = function(line) return Whole(line.quantity) .. " " .. L("Food") end,
  O = Business, P = Business, U = Business, T = Goods, D = Goods, Q = Goods, V = With, F = Resource,
  M = With, H = Goods, A = Resource, L = Resource, G = Resource, E = Resource, B = With, X = Resource, Z = function() end, I = function(line) return Whole(line.units) end,
  C = function(line) return Whole(line.total) end }
local ICONS = { Z = "Hunting", I = "Refugees", Y = Kit.ICONS.tavern, C = "Crowns" }
-- The small sign over the icon says what was done, the same for the same act everywhere: coins for
-- a sale, a purse for a purchase, a roll for what is asked, a tick for what is done, and the arrows
-- of the map (ui/map.lua) for goods taken or put down.
local SIGNS = { S = "Coins", W = "Coins", R = "Coins", Y = "Coins",
  O = "Fortune", P = "Maintenance", U = "Cross", T = "TrendUp", D = "TrendDown",
  Q = "Orders", V = "Check", F = "Trade", M = "Fortune",
  H = "Orders", A = "Next", L = "TrendUp", G = "Cross", E = "Check", B = "TrendDown", X = "Alert",
  Z = "Check", I = "Housing", C = "Check" }

local News = {}
Window.News = News

-- In a line of a list: the player and what it did, then the subject, the place and the age.
function News.Make(row, width, height)
  local first, second = -(height / 2 - 7), -(height / 2 + 8)
  -- 20 wide around the axis of the icons, 16. The sign goes 4 past its lower right corner.
  local top = -(height - 20) / 2
  row.icon = Skin.Icon(row, nil, 6, top, 20)
  row.sign = Skin.Icon(row, nil, 6 + 20 + 4 - 14, top - 20 - 4 + 14, 14, 14, "OVERLAY")
  row.wide = width
  row.name = Middle(row, 40, first, "LEFT")
  row.what = Middle(row, 40, first, "LEFT", Kit.IVORY)
  row.what:ClearAllPoints()
  row.what:SetPoint("LEFT", row.name, "RIGHT", 8, 0)
  row.where = Middle(row, 40, second, "LEFT", Kit.GREY, SMALL)
  row.age = Middle(row, width - 4, second, "RIGHT", Kit.GREY, SMALL)
end

-- "12 min", "5h", "1d 3h" or "2d": minutes no longer matter after an hour.
local function Age(seconds)
  local minutes = math.max(1, math.floor(seconds / 60))
  local hours = math.floor(minutes / 60)
  local days = math.floor(hours / 24)
  if hours == 0 then return string.format(L("MINUTES"), minutes) end
  if days == 0 then return string.format(L("HOURS"), hours) end
  if hours % 24 == 0 then return string.format(L("DAYS"), days) end
  return string.format(L("DAYS_HOURS"), days, hours % 24)
end
News.Age = Age

function News.Write(row, line, now)
  row.age:SetText(string.format(L("AGO"), Age(now - line.stamp)))
  local subject = Journal.Category(line)
  -- A sale at the end of a transport has a small cart instead; its other line may come later.
  local sign = Journal.Hauled(line) and "Transport" or SIGNS[line.kind]
  if row.line == line and row.signed == sign then return end
  row.line, row.signed = line, sign
  Skin.Apply(row.icon, subject == "transports" and "Transport" or ICONS[line.kind] or subject == "businesses" and Kit.ICONS[line.business] or line.resource)
  Skin.Apply(row.sign, sign)
  row.name:SetText(line.author)
  row.what:SetText(string.format(L("DID_" .. line.kind), ABOUT[line.kind](line)))
  Kit.Beside(row.what, row.name, row.wide - 46)
  row.where:SetText(L(SUBJECT[subject].label) .. " - " .. (Kit.Place(line.place)))
  Kit.Beside(row.where, row.age, row.wide - 44)
end

-- The page -----------------------------------------------------------------------------

local LEFT, GAP, STEP, ROW = 260, 8, 44, 36
local RIGHT, SIDE = LEFT + GAP, nil
local TOP, ROOM = -36, nil   -- under the head; ROOM: to 8 above the bottom

local subjects, page
local chosen, news, opened = "all", {}, true   -- opened: back to the first line
local first, last = 1, 0                       -- the lines seen

local function Choose(key)
  chosen, opened = key, true
  Window.Refresh()
end

local function MakeRow(index)
  local width = page.scroll.body:GetWidth()
  local row = Kit.View(page.scroll.body, 0, -(index - 1) * ROW, width, ROW)
  Kit.Stripe(row, index, 0, 0, width, ROW)
  News.Make(row, width, ROW)
  page.rows[index] = row
  return row
end

local function Build(view)
  SIDE, ROOM = Kit.WIDTH - RIGHT, Kit.HEIGHT + TOP - 8
  subjects = Kit.Panel(view, 0, 0, LEFT, Kit.HEIGHT, "Journal", L("JOURNAL"))
  subjects.rows = {}
  for index, subject in ipairs(SUBJECTS) do
    local row = Kit.Row(subjects, index, 12, TOP - (index - 1) * STEP, LEFT - 24, STEP, function() Choose(subject.key) end)
    Skin.Icon(row, subject.icon, 4, -(STEP - 24) / 2, 24)
    row.name = Middle(row, 40, -STEP / 2, "LEFT")
    row.name:SetText(L(subject.label))
    row.count = Middle(row, LEFT - 24 - 4, -STEP / 2, "RIGHT", Kit.IVORY)
    subjects.rows[index] = row
  end
  page = Kit.Panel(view, RIGHT, 0, SIDE, Kit.HEIGHT, "Journal", "")
  Middle(page, SIDE - 12, -18, "RIGHT", Kit.IVORY):SetText(string.format(L("JOURNAL_DAYS"), UH.Settings.ledger.windowDays))
  page.rows = {}
  -- 12 on the left, 4 on the right of the bar.
  page.scroll = Kit.Scroll(page, 12, TOP, SIDE - 12 - 4)
  page.empty = Middle(page, SIDE / 2, -Kit.HEIGHT / 2, "CENTER", Kit.IVORY)
  -- A line is made the first time it is seen, and written only while it is.
  function page.scroll.Seen(from, to, again)
    local top, bottom = math.floor(from / ROW) + 1, math.min(#news, math.ceil(to / ROW))
    local now = UH.Network.Now()
    for index = top, bottom do
      if again or index < first or index > last then
        local row = page.rows[index] or MakeRow(index)
        row:Show()
        News.Write(row, news[index], now)
      end
    end
    first, last = top, bottom
  end
end

-- News that come in above do not move the lines being read.
local function Hold(list)
  local read = news[first]
  if opened or list == news or not read then return end
  for index, line in ipairs(list) do
    if line == read then return page.scroll.Shift((index - first) * ROW) end
  end
end

local function Refresh()
  local lists = UH.Network.Now() and Journal.Lists()
  local subject = SUBJECT[chosen]
  for index, row in ipairs(subjects.rows) do
    local key = SUBJECTS[index].key
    row.count:SetText(lists and Whole(#lists[key]) or "-")
    row.Mark(key == chosen and "Selected" or "Normal")
  end
  Skin.Apply(page.icon, subject.icon)
  page.title:SetText(L(subject.label))
  local list = lists and lists[chosen] or {}
  Hold(list)
  news = list
  for index, row in pairs(page.rows) do if index > #news then row:Hide() end end
  page.empty:SetText(news[1] and "" or L(lists and "JOURNAL_NONE" or "LOADING"))
  page.scroll.Set(#news * ROW, ROOM)
  if opened then
    page.scroll.Top()
    opened = false
  end
end

-- target: a subject, or nil for the last one read.
Window.Page({
  key = "journal",
  aside = true,
  Build = Build,
  Open = function(target) chosen, opened = target or chosen, true end,
  Refresh = Refresh,
})
