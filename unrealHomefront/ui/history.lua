local UH = UnrealHomefront
local L, Skin, Window = UH.L, UH.Skin, UH.Window
local Kit = Window.Kit
local Middle, Whole = Kit.Middle, Kit.Whole

-- Under a business of the character, a panel of its own, darker: what it earned and paid in the
-- last days (Journal.Earned), the latest first. The same under its offers (ui/trade.lua), for what
-- it dealt with other players in all its businesses (Journal.Dealt).
local HEAD, ROW, LEFT = 36, 28, 16
local SMALL = "GameFontHighlightSmall"
local AGE = 52   -- the room of the longest age, then the amounts end
local ICONS = { P = "Maintenance", E = "Transport" }

local function Goods(line) return Whole(line.quantity or line.units) .. " " .. L(line.resource) end

-- Who, in white, then what it did; then the same shorter, for a line too narrow for it: without the
-- place, which is that of the business, or without the resource, which the icon tells.
-- everywhere: the lines of several businesses, each with its own.
local function Words(line, everywhere)
  if line.kind == "S" then return L("EARNED_S"), string.format(L("EARNED_TO"), Goods(line), (Kit.Place(line.place))), Goods(line) end
  if line.kind == "P" then return L("EARNED_P"), "", "" end
  -- To a workshop or a forge of the owner nothing is sold; and a full settlement may buy nothing.
  local text = L(line.kind == "E" and line.total == 0 and "EARNED_B" or "EARNED_" .. line.kind)
  local what = string.format(text, Goods(line))
  if everywhere then
    return line.author, what .. " - " .. L(line.business or UH.Trade.SOURCE[line.resource]) .. " - " .. (Kit.Place(line.place)), what
  end
  return line.author, what, string.format(text, Whole(line.units))
end

local function Amount(value)
  return string.format(L("CROWNS_HELD"), (value > 0 and "+" or "") .. Whole(value))
end

-- kept: the room left at the right of its head, for a button of the page.
function Window.History(parent, width, kept)
  local panel = Kit.Panel(parent, 0, 0, width, 100)
  local shade = panel:CreateTexture(nil, "BORDER")
  shade:SetTexture("Interface\\Buttons\\WHITE8X8")
  shade:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -4)
  shade:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -4, 4)
  shade:SetVertexColor(0, 0, 0, 0.45)
  Middle(panel, LEFT, -HEAD / 2, "LEFT", Kit.HEADING, "GameFontNormalLarge"):SetText(L("HISTORY"))
  panel.total = Middle(panel, width - 16 - (kept or 0) - Kit.OVER, -HEAD / 2, "RIGHT")
  panel.days = Middle(panel, 0, 0, "RIGHT", Kit.IVORY, SMALL)
  panel.days:ClearAllPoints()
  panel.days:SetPoint("RIGHT", panel.total, "LEFT", -8, 0)
  panel.empty = Middle(panel, LEFT, -HEAD - 20, "LEFT", Kit.IVORY)

  local rows, list, subject, room = {}, {}, nil, 0
  -- 12 on the left, 4 on the right of the bar.
  local scroll = Kit.Scroll(panel, 12, -HEAD, width - 16)
  panel.scroll = scroll
  local wide = scroll.body:GetWidth()
  local first, last = 1, 0   -- the lines seen
  local function Make(index)
    local row = Kit.View(scroll.body, 0, -(index - 1) * ROW, wide, ROW)
    Kit.Stripe(row, index, 0, 0, wide, ROW)
    row.icon = Skin.Icon(row, nil, LEFT - 12, -(ROW - 24) / 2, 24)
    row.name = Middle(row, 40, -ROW / 2, "LEFT")
    row.what = Middle(row, 40, -ROW / 2, "LEFT", Kit.IVORY)
    row.what:ClearAllPoints()
    row.what:SetPoint("LEFT", row.name, "RIGHT", 8, 0)
    row.amount = Middle(row, wide - 4 - AGE - Kit.OVER, -ROW / 2, "RIGHT")
    row.age = Middle(row, wide - 4, -ROW / 2, "RIGHT", Kit.GREY, SMALL)
    rows[index] = row
    return row
  end
  local function Write(row, one, now)
    local line = one.line
    local name, what, short = Words(line, subject == "")
    row:Show()
    Skin.Apply(row.icon, ICONS[line.kind] or line.resource)
    row.name:SetText(name)
    row.amount:SetText(Amount(one.amount))
    Kit.Color(row.amount, one.amount > 0 and Kit.GREEN or Kit.WHITE)
    row.age:SetText(Window.News.Age(now - line.stamp))
    Kit.Fit(row.age, AGE - 4)
    local free = wide - 4 - AGE - (row.amount:GetStringWidth() or 0) - 8 - 40 - 8 - (row.name:GetStringWidth() or 0)
    row.what:SetText(what)
    Kit.Fit(row.what, free)
    -- Shorter rather than written smaller than the small letters.
    if short ~= what and ((row.what.drawn or 12) < 12 or (row.what:GetStringWidth() or 0) > free) then
      row.what:SetText(short)
      Kit.Fit(row.what, free)
      Skin.Apply(row.icon, line.resource)
    end
  end
  -- A line is made the first time it is seen, and written only while it is.
  function scroll.Seen(from, to, again)
    local top, bottom = math.floor(from / ROW) + 1, math.min(#list, math.ceil(to / ROW))
    local now = UH.Network.Now()
    for index = top, bottom do
      if again or index < first or index > last then Write(rows[index] or Make(index), list[index], now) end
    end
    first, last = top, bottom
  end

  -- From y down to the bottom of the page.
  function panel.Place(y)
    if panel.y == y then return end
    panel.y = y
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -y)
    panel:SetHeight(Kit.HEIGHT - y)
    room = math.max(0, Kit.HEIGHT - y - HEAD - 8)
  end
  -- Of one business, or without any, of all the offers of the character.
  function panel.Refresh(place, kind)
    local key, found = place and place .. kind or "", nil
    if place then found = UH.Journal.Earned(place, kind) else found = UH.Journal.Dealt() end
    local fresh = subject ~= key
    subject = key
    -- What comes in above does not move the lines being read.
    local read = not fresh and list[first] and list[first].line
    local before = first
    list = found or {}
    for index, one in ipairs(read and list or {}) do
      if one.line == read then
        if index ~= before then scroll.Shift((index - before) * ROW) end
        break
      end
    end
    for index, row in pairs(rows) do if index > #list then row:Hide() end end
    scroll.Set(#list * ROW, room)
    if fresh then scroll.Top() end
    panel.empty:SetText(list[1] and "" or L(found and "EARNED_NONE" or "LOADING"))
    Kit.Fit(panel.empty, width - 2 * LEFT)
    panel.total:SetText(list[1] and Amount(found.total) or "")
    Kit.Color(panel.total, list[1] and found.total > 0 and Kit.GREEN or Kit.WHITE)
    panel.days:SetText(string.format(L("JOURNAL_DAYS"), UH.Settings.ledger.windowDays))
  end
  return panel
end
