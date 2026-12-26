local UH = UnrealHomefront
local L, Window, Skin = UH.L, UH.Window, UH.Skin
local Kit = Window.Kit
local Middle, Whole = Kit.Middle, Kit.Whole

-- The score or the fortune ranking of both factions, in one list that slides; the button
-- under it goes to the player's line.
local ROW, TOP, LEFT = 28, -64, 12   -- 36 for the head, 28 for the hint
local ROOM = Kit.HEIGHT + TOP - 8 - 30 - 8   -- the button of 30 under it, 8 above and below
local KINDS = { { key = "score", label = "BY_SCORE", hint = "SCORE_HINT" },
  { key = "fortune", label = "BY_FORTUNE", hint = "FORTUNE_HINT" } }
local SHIELDS = { A = "AllianceShield", H = "HordeShield" }
local MEDALS = { Kit.GOLD, { 0.8, 0.84, 0.9 }, { 0.85, 0.54, 0.3 } }
-- The usual colors, the dark ones made lighter to be read on this background.
local CLASSES = { WARRIOR = { 0.78, 0.61, 0.43 }, PALADIN = { 0.96, 0.55, 0.73 }, HUNTER = { 0.67, 0.83, 0.45 },
  ROGUE = { 1, 0.96, 0.41 }, PRIEST = { 1, 1, 1 }, SHAMAN = { 0.3, 0.62, 1 }, MAGE = { 0.41, 0.8, 0.94 },
  WARLOCK = { 0.66, 0.58, 0.92 }, DRUID = { 1, 0.52, 0.12 } }

local page
local shown, board, own, opened = 1, {}, nil, true   -- own: the player's place; opened: back to the first line

local function MakeRow(index)
  local width, middle = page.scroll.body:GetWidth(), -ROW / 2
  local row = Kit.View(page.scroll.body, 0, -(index - 1) * ROW, width, ROW)
  Kit.Stripe(row, index, 0, 0, width, ROW)
  row.Tint = Kit.Tint(row, width, ROW)   -- the player's own line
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
  row.place:SetText(tostring(place))
  row.name:SetText(entry.name or "")
  local value = Whole(entry.value)
  row.value:SetText(KINDS[shown].key == "fortune" and string.format(L("CROWNS_HELD"), value) or Skin.TextIcon("Rankings") .. " " .. value)
  row.Tint(entry.mine and "RowSelected" or "RowNormal")
  Kit.Color(row.place, MEDALS[place] or Kit.WHITE)
  Kit.Color(row.name, CLASSES[entry.class or ""] or Kit.WHITE)
  Kit.Color(row.value, entry.mine and Kit.GOLD or Kit.WHITE)
end

local function Build(view)
  page = Kit.Panel(view, 0, 0, Kit.WIDTH, Kit.HEIGHT, "Rankings", L("RANKINGS"))
  page.buttons = {}
  for index, kind in ipairs(KINDS) do
    page.buttons[index] = Kit.Choice(page, Kit.WIDTH - 12 - 196 - (#KINDS - index) * 204, L(kind.label), function()
      shown, opened = index, true
      Window.Refresh()
    end)
  end
  page.hint = Middle(page, Kit.WIDTH / 2, -50, "CENTER", Kit.IVORY)
  page.rows = {}
  -- 12 on the left, 4 on the right of the bar.
  page.scroll = Kit.Scroll(page, LEFT, TOP, Kit.WIDTH - LEFT - 4)
  Kit.Line(page, LEFT, TOP + 1, page.scroll.body:GetWidth())
  page.empty = Middle(page, Kit.WIDTH / 2, -200)
  -- The player's line in the middle of the list.
  page.own = Kit.Button(page, (Kit.WIDTH - 280) / 2, TOP - ROOM - 8, 280, "", function()
    if own then page.scroll.Reveal((own - 0.5) * ROW - ROOM / 2, ROOM) end
  end)
  page.own.color, page.own.offColor = Kit.GOLD, Kit.GOLD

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
  for index, button in ipairs(page.buttons) do Kit.Enabled(button, index ~= shown) end
  page.hint:SetText(L(kind.hint))
  board, own = UH.Score.Board(kind.key), nil
  for index, entry in ipairs(board) do
    if entry.mine then own = index end
  end
  for index, row in pairs(page.rows) do if index > #board then row:Hide() end end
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
