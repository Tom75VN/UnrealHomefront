local UH = UnrealHomefront
local L, Skin, Window, Online = UH.L, UH.Skin, UH.Window, UH.Online
local Kit = Window.Kit
local Middle = Kit.Middle

-- The players online with the addon, of both factions, as Warfront's page: three names in a line,
-- each framed on its own, with the emblem of its faction once it is known. A button at the top of
-- the window opens it.
local COLUMNS, CELL, GAP = 3, 32, 8
local ROW = CELL + GAP
local TOP, ROOM = -44, nil   -- 8 under the head; ROOM: to 8 above the bottom

local page
local players, opened = {}, true   -- opened: back to the first line

local function MakeRow(index)
  local width = page.scroll.body:GetWidth()
  local row = Kit.View(page.scroll.body, 0, -(index - 1) * ROW, width, CELL)
  row.cells = {}
  local wide = math.floor((width - (COLUMNS - 1) * GAP) / COLUMNS)
  for column = 1, COLUMNS do
    local cell = Kit.View(row, (column - 1) * (wide + GAP), 0, wide, CELL)
    Skin.Box(cell, "RowNormal", Skin.CARD)
    -- The light stays 4 inside the frame, clear of its cut corners. The shield and the name
    -- belong to the same view as the light, which would otherwise be drawn over them.
    local inside = Kit.View(cell, 4, -3, wide - 8, CELL - 7)
    cell.Tint = Kit.Tint(inside, wide - 8, CELL - 7)
    cell.shield = Skin.Icon(inside, nil, 4, 3 - (CELL - 24) / 2, 20, 24)
    cell.name = Middle(inside, 36, 3 - CELL / 2, "LEFT")
    row.cells[column] = cell
  end
  page.rows[index] = row
  return row
end

local function WriteRow(row, index)
  row:Show()
  for column, cell in ipairs(row.cells) do
    local player = players[(index - 1) * COLUMNS + column]
    Kit.Shown(cell, player)
    if player then
      local shield = Kit.SHIELDS[player.faction or ""]
      Kit.Shown(cell.shield, shield)
      if shield then Skin.Apply(cell.shield, shield) end
      cell.name:SetText(player.mine and string.format(L("ONLINE_YOU"), player.name) or player.name)
      -- As in the rankings: purple for the player.
      cell.Tint(player.mine and "RowOwn" or "RowNormal")
      Kit.Color(cell.name, not player.mine and Kit.SIDES[player.faction or ""] or Kit.WHITE)
    end
  end
end

local function Rows() return math.ceil(#players / COLUMNS) end

local function Build(view)
  ROOM = Kit.HEIGHT + TOP - 8
  page = Kit.Panel(view, 0, 0, Kit.WIDTH, Kit.HEIGHT, "Online", L("ONLINE"))
  page.count = Middle(page, Kit.WIDTH - 12, -18, "RIGHT", Kit.IVORY)
  page.rows = {}
  -- 12 on the left, 4 on the right of the bar.
  page.scroll = Kit.Scroll(page, 12, TOP, Kit.WIDTH - 12 - 4)
  page.empty = Middle(page, Kit.WIDTH / 2, -Kit.HEIGHT / 2, "CENTER", Kit.IVORY)
  local first, last = 1, 0
  -- A line is made the first time it is seen, and written only while it is.
  function page.scroll.Seen(from, to, again)
    local top, bottom = math.floor(from / ROW) + 1, math.min(Rows(), math.ceil(to / ROW))
    for index = top, bottom do
      if again or index < first or index > last then WriteRow(page.rows[index] or MakeRow(index), index) end
    end
    first, last = top, bottom
  end
end

local function Refresh()
  local now = GetTime()
  Online.Ask(now, opened)
  local known
  players, known = Online.List(now)
  for index, row in pairs(page.rows) do if index > Rows() then row:Hide() end end
  page.count:SetText(players[1] and string.format(L("PLAYERS_COUNT"), #players) or "")
  page.empty:SetText(players[2] and "" or L(known and "ONLINE_ALONE" or "LOADING"))
  page.scroll.Set(math.max(0, Rows() * ROW - GAP), ROOM)
  if opened then
    page.scroll.Top()
    opened = false
  end
end

Window.Page({
  key = "online",
  aside = true,
  Build = Build,
  Open = function() opened = true end,
  Refresh = Refresh,
})
