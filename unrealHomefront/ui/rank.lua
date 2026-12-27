local UH = UnrealHomefront
local L, Window, Skin = UH.L, UH.Window, UH.Skin
local Kit = Window.Kit
local Middle, Whole = Kit.Middle, Kit.Whole

-- The two factions compared, then the score or the fortune ranking of both, in one list that
-- slides; the text beside the title goes to the player's line.
local ROW, TOP, LEFT = 28, -152, 12   -- 36 for the head, 4 + 60 + 4 + 44 + 4 for the two factions
local ROOM   -- down to the edge: 10 whole lines on PC
local KINDS = { { key = "score", label = "BY_SCORE", icon = "Score" },
  { key = "fortune", label = "BY_FORTUNE", icon = "Fortune" } }
-- The first three: their texts, and the light behind them.
local MEDALS = { Kit.GOLD, { 0.8, 0.84, 0.9 }, { 0.95, 0.65, 0.4 } }
local LIGHTS = { "RowGold", "RowSilver", "RowBronze" }
local SHIELDS, SIDES = Kit.SHIELDS, Kit.SIDES
local LIT = { A = "LightAlliance", H = "LightHorde" }   -- the light of each side
local SMALL = "GameFontHighlightSmall"

local page
local shown, board, own, opened = 1, {}, nil, true   -- own: the player's place; opened: back to the first line

local function MakeRow(index)
  local width, middle = page.scroll.body:GetWidth(), -ROW / 2
  local row = Kit.View(page.scroll.body, 0, -(index - 1) * ROW, width, ROW)
  Kit.Stripe(row, index, 0, 0, width, ROW)
  row.Tint = Kit.Tint(row, width, ROW)   -- the first three, and the player
  row.shield = Skin.Icon(row, nil, 6, -2, 20, 24)
  row.place = Middle(row, 68, middle, "RIGHT")
  row.name = Middle(row, 84, middle, "LEFT")
  row.value = Middle(row, width - 4, middle, "RIGHT")
  page.rows[index] = row
  return row
end

local function WriteRow(row, place, entry)
  row:Show()
  local shield = SHIELDS[entry.faction or ""]
  Kit.Shown(row.shield, shield)
  if shield then Skin.Apply(row.shield, shield) end
  row.place:SetText("#" .. place)
  row.name:SetText(entry.name or "")
  local value = Whole(entry.value)
  row.value:SetText(KINDS[shown].key == "fortune" and string.format(L("CROWNS_HELD"), value) or Skin.TextIcon("Score") .. " " .. value)
  -- Always purple for the player, who still has the texts of a medal.
  row.Tint(entry.mine and "RowOwn" or LIGHTS[place] or "RowNormal")
  local medal = MEDALS[place]
  Kit.Color(row.place, medal or Kit.WHITE)
  Kit.Color(row.name, medal or not entry.mine and SIDES[entry.faction or ""] or Kit.WHITE)
  Kit.Color(row.value, medal or Kit.WHITE)
end

-- The two factions against each other, the Alliance on the left: a light and an emblem on each
-- side, their figures around a name, and under it a bar they share, with a spark where they meet.
-- high: 60 for the one that counts most, 44 for the others.
-- Set(for the bar: A, H; to read: A, H; in the bar: A, H).
local function Versus(x, y, width, high)
  local part, large = Kit.View(page, x, y, width, high), high == 60
  local size, edge, thick = large and 40 or 28, large and 12 or 8, large and 20 or 16
  local line, down = large and -17 or -13, large and -30 or -22   -- the middle of the texts, the top of the bar
  local left, tall = 2 * edge + size, size * 76 / 64   -- as painted
  local long = width - 2 * left
  -- The name and its icon, as high as the room over the bar allows, centered together.
  local mark = large and 24 or 16
  part.label = Middle(part, width / 2 + (mark + 4) / 2, line, "CENTER", nil, large and "GameFontNormalLarge" or nil)
  Kit.Color(part.label, Kit.IVORY)
  local icon = Skin.Icon(part, nil, 0, 0, mark)
  icon:ClearAllPoints()
  icon:SetPoint("RIGHT", part.label, "LEFT", -4, 0)
  function part.Name(name, text)
    Skin.Apply(icon, name)
    part.label:SetText(text)
  end
  local bar = Kit.Bar(part, left, down, long, thick)
  local over = Kit.View(bar, 0, 0, long, thick)
  local other = Skin.Fill(bar, "GaugeRed", "BORDER", true, "ARTWORK")
  other.Size(long, thick)
  local spark = Skin.Icon(over, "BarClash", 0, 0, (thick + 8) / 2, thick + 8)
  spark:ClearAllPoints()
  spark:SetPoint("CENTER", bar.fill, "RIGHT", 0, 0)
  local texts, figures = {}, {}
  for side, align in pairs({ A = "LEFT", H = "RIGHT" }) do
    local first = side == "A"
    Skin.Box(part, LIT[side], Skin.LIGHT, "BACKGROUND", Kit.View(part, first and 0 or width / 2, 0, width / 2, high))
    Skin.Icon(part, SHIELDS[side], first and edge or width - edge - size, -(high - tall) / 2, size, tall)
    figures[side] = Middle(part, first and left or width - left, line, align, nil, large and "GameFontNormalLarge" or nil)
    Kit.Color(figures[side], SIDES[side])
    texts[side] = Middle(over, first and 12 or long - 12, -thick / 2, align, nil, SMALL)
  end
  part.bar, part.other, part.spark = bar, other.area, spark   -- for the tests
  function part.Set(a, h, readA, readH, inA, inH)
    a, h = math.max(0, a), math.max(0, h)
    local whole = a + h
    bar.Set(whole > 0 and a / whole or 0, "GaugeBlue")
    other.Set(whole > 0 and h / whole or 0, Kit.turn)
    Kit.Shown(spark, a > 0 and h > 0)
    figures.A:SetText(readA)
    figures.H:SetText(readH)
    -- Between the two, with its icon.
    Kit.Fit(part.label, width - 2 * left - 2 * (mark + 4) - 2 * math.max(figures.A:GetStringWidth() or 0, figures.H:GetStringWidth() or 0))
    texts.A:SetText(inA or "")
    texts.H:SetText(inH or "")
  end
  return part
end

-- The score or the fortune of the ranked players, added up.
local function WriteTotals(kind)
  local sums, players = { A = 0, H = 0 }, { A = 0, H = 0 }
  for _, entry in ipairs(board) do
    local side = entry.faction
    if sums[side] then sums[side], players[side] = sums[side] + entry.value, players[side] + 1 end
  end
  local a, h = Whole(sums.A), Whole(sums.H)
  if kind.key == "fortune" then a, h = string.format(L("CROWNS_HELD"), a), string.format(L("CROWNS_HELD"), h) end
  page.total.Name(kind.icon, L(kind.label))
  page.total.Set(sums.A, sums.H, a, h, string.format(L("PLAYERS_COUNT"), players.A), string.format(L("PLAYERS_COUNT"), players.H))
end

local function Signed(value)
  if value < 0 then return "-" .. Whole(-value) end
  return (value > 0 and "+" or "") .. Whole(value)
end

-- One settlement is counted at each frame until all are right.
local WritePeople
local function Count()
  page.counter:SetScript("OnUpdate", nil)
  UH.Run("race", WritePeople, true)
end
function WritePeople(count)
  local standing, stale = UH.Race.Standing()
  if count and stale then
    UH.Race.Count(stale)
    standing, stale = UH.Race.Standing()
  end
  if standing then
    local a, h = standing.A, standing.H
    page.people.Set(a.people, h.people, Whole(a.people), Whole(h.people))
    page.race.Name("TrendUp", string.format(L("WEEK_RACE"), Kit.Span(standing.left)))
    page.race.Set(a.gained, h.gained, Signed(a.gained), Signed(h.gained))
  else
    page.people.Set(0, 0, "...", "...")
    page.race.Name("TrendUp", L("LOADING"))
    page.race.Set(0, 0, "...", "...")
  end
  if stale then page.counter:SetScript("OnUpdate", Count) end
end

local function Build(view)
  ROOM = Kit.HEIGHT + TOP - 8
  page = Kit.Panel(view, 0, 0, Kit.WIDTH, Kit.HEIGHT, "Rankings", L("RANKINGS"))
  page.buttons = {}
  for index, kind in ipairs(KINDS) do
    page.buttons[index] = Kit.Choice(page, Kit.WIDTH - 12 - 196 - (#KINDS - index) * 204, L(kind.label), function()
      shown, opened = index, true
      Window.Refresh()
    end)
  end
  -- 8 between the two under the first: the last has the longest name. 746: 306 and 432.
  local wide = Kit.WIDTH - 24
  local people = math.floor((wide - 8) * 306 / 738)
  page.total, page.people = Versus(12, -40, wide, 60), Versus(12, -104, people, 44)
  page.race = Versus(20 + people, -104, wide - 8 - people, 44)
  page.people.Name("Population", L("PEOPLE"))
  page.counter = Kit.View(page, 0, 0, 1, 1)
  page.rows = {}
  -- 12 on the left, 4 on the right of the bar.
  page.scroll = Kit.Scroll(page, LEFT, TOP, Kit.WIDTH - LEFT - 4)
  Kit.Line(page, LEFT, TOP + 1, page.scroll.body:GetWidth())
  page.empty = Middle(page, Kit.WIDTH / 2, TOP - ROOM / 2)
  -- 16 after the title, a text without a frame, touched over the whole head: the player's line
  -- in the middle of the list.
  page.own = Kit.Link(page, 0, 0, 164, 34, function()
    if own then page.scroll.Reveal((own - 0.5) * ROW - ROOM / 2, ROOM) end
  end)
  page.own:ClearAllPoints()
  page.own:SetPoint("LEFT", page.title, "RIGHT", 16, 0)
  page.own.label = Middle(page.own, 0, -17, "LEFT", Kit.GOLD)
  page.own.color, page.own.offColor = Kit.GOLD, Kit.GOLD
  page.own:SetScript("OnEnter", function() if not page.own.off then Kit.Color(page.own.label, Kit.WHITE) end end)
  page.own:SetScript("OnLeave", function() Kit.Color(page.own.label, Kit.GOLD) end)

  local first, last = 1, 0
  -- A line is made the first time it is seen, and written only while it is.
  function page.scroll.Seen(from, to, again)
    local top, bottom = math.floor(from / ROW) + 1, math.min(#board, math.ceil(to / ROW))
    for index = top, bottom do
      if again or index < first or index > last then WriteRow(page.rows[index] or MakeRow(index), index, board[index]) end
    end
    first, last = top, bottom
    if own then Kit.Enabled(page.own, (own - 1) * ROW < from or own * ROW > to) end
  end
end

local function Refresh()
  local kind = KINDS[shown]
  Kit.About(kind.key)
  for index, button in ipairs(page.buttons) do Kit.Enabled(button, index ~= shown) end
  board, own = UH.Score.Board(kind.key), nil
  for index, entry in ipairs(board) do
    if entry.mine then own = index end
  end
  for index, row in pairs(page.rows) do if index > #board then row:Hide() end end
  WriteTotals(kind)
  WritePeople()
  page.empty:SetText(board[1] and "" or L("NO_RANK"))
  Kit.Shown(page.own, own)
  if own then Kit.Label(page.own, string.format(L("YOUR_RANK"), own, #board)) end
  page.scroll.Set(#board * ROW, ROOM)
  if opened then
    page.scroll.Top()
    opened = false
  end
end

Window.Page({
  key = "rank",
  label = "RANKINGS",
  icon = "Rankings",
  Build = Build,
  Open = function() opened = true end,
  Refresh = Refresh,
})
