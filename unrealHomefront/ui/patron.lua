local UH = UnrealHomefront
local L, Skin, Window = UH.L, UH.Skin, UH.Window
local Kit = Window.Kit
local Middle, Whole = Kit.Middle, Kit.Whole
local S = UH.Settings.patron

-- The gifts to a settlement, one of the views of its page (ui/settlement.lua): its patron, then
-- those who gave since Monday, the most generous first, and the button to give.
local Patron = {}
Window.Patron = Patron

local SMALL = "GameFontHighlightSmall"
-- Down: 8, the patron in 48, 4, a line of 24, then the donors, 8, and the foot of 48.
local BLOCK, HEADS, BUTTON = 48, 24, 120
local TOP = 8 + BLOCK + 4 + HEADS
Patron.FOOT = 48

local function Crowns(value) return string.format(L("CROWNS_HELD"), Whole(value)) end

-- "Patron: Aldren", or "" while the settlement has none.
function Patron.Name(id)
  local state = id and UH.Gift.State(id)
  return state and state.patron and string.format(L("PATRON_NAME"), state.patron.name) or ""
end

local function MakeRow(view, index)
  local width, row = view.list.body:GetWidth(), nil
  row = Kit.View(view.list.body, 0, -(index - 1) * view.high, width, view.high)
  Kit.Stripe(row, index, 0, 0, width, view.high)
  row.Tint = Kit.Tint(row, width, view.high)
  row.place = Middle(row, 40, -view.high / 2, "RIGHT")
  row.name = Middle(row, 56, -view.high / 2, "LEFT")
  row.value = Middle(row, width - 4 - Kit.OVER, -view.high / 2, "RIGHT")
  view.rows[index] = row
  return row
end

-- The first one, who is the next patron so far, in gold; the character in purple.
local function WriteRow(row, place, donor)
  row:Show()
  row.place:SetText("#" .. place)
  row.name:SetText(donor.name)
  row.value:SetText(Crowns(donor.given))
  row.Tint(donor.mine and "RowOwn" or place == 1 and "RowGold" or "RowNormal")
  for _, text in ipairs({ row.place, row.name, row.value }) do Kit.Color(text, place == 1 and Kit.GOLD or Kit.WHITE) end
end

-- y: the top of the view in panel, width that of the panel, foot: where the button to give begins.
function Patron.Build(panel, y, width, foot, give)
  local inner = width - 24
  local view = Kit.View(panel, 0, -y, width, foot - y + Patron.FOOT)
  view.rows, view.donors, view.high = {}, {}, Kit.Mobile() and 36 or 28
  local block = Kit.View(view, 12, -8, inner, BLOCK)
  block.Tint = Kit.Tint(block, inner, BLOCK)
  Skin.Icon(block, "Crowns", 12, -8, 32)
  Middle(block, 56, -14, "LEFT", Kit.IVORY, SMALL):SetText(L("PATRON_WEEK"))
  block.given = Middle(block, inner - 12 - Kit.OVER, -BLOCK / 2, "RIGHT", Kit.GOLD)
  block.name = Kit.Letters(block, 56, -24, inner - 56 - 150, 14, "LEFT")
  block.none = Middle(block, 56, -32, "LEFT", Kit.GREY)
  view.block = block

  view.week = Middle(view, 12, -TOP + HEADS / 2, "LEFT", Kit.IVORY, SMALL)
  view.own = Middle(view, width - 12 - Kit.OVER, -TOP + HEADS / 2, "RIGHT", Kit.IVORY, SMALL)
  Kit.Line(view, 12, -TOP + 1, inner)
  view.room = foot - y - TOP - 8
  view.list = Kit.Scroll(view, 12, -TOP, inner)
  view.empty = Middle(view, width / 2, -TOP - view.room / 2, "CENTER", Kit.IVORY)
  -- A line is made the first time it is seen, and written only while it is.
  local first, last = 1, 0
  function view.list.Seen(from, to, again)
    local top, bottom = math.floor(from / view.high) + 1, math.min(#view.donors, math.ceil(to / view.high))
    for index = top, bottom do
      if again or index < first or index > last then WriteRow(view.rows[index] or MakeRow(view, index), index, view.donors[index]) end
    end
    first, last = top, bottom
  end

  local part = Kit.View(view, 0, y - foot, width, Patron.FOOT)
  part.room = inner - BUTTON - 12
  part.what = Middle(part, 12, -14, "LEFT")
  part.rule = Middle(part, 12, -34, "LEFT", Kit.IVORY, SMALL)
  part.give = Kit.Button(part, width - 12 - BUTTON, -7, BUTTON, L("GIVE"), give, true, 34)
  view.foot = part
  return view
end

-- free: no gift is being chosen in the place of the foot.
function Patron.Refresh(view, id, here, free)
  local state = UH.Gift.State(id)
  if not state then return end
  local block, patron = view.block, state.patron
  block.Tint(patron and "RowGold" or "RowNormal")
  block.name:SetText(patron and patron.name or "")
  block.given:SetText(patron and Crowns(patron.given) or "")
  block.none:SetText(patron and "" or L("PATRON_NONE"))
  view.week:SetText(string.format(L("GIFTS_WEEK"), Kit.Span(state.left)))
  view.own:SetText(state.own > 0 and string.format(L("GIFTS_OWN"), Whole(state.own)) or "")
  view.donors = state.list
  for index, row in pairs(view.rows) do if index > #state.list then row:Hide() end end
  view.empty:SetText(state.list[1] and "" or L("GIFTS_NONE"))
  view.list.Set(#state.list * view.high, view.room)

  local part = view.foot
  Kit.Shown(part, free)
  local _, why = UH.Gift.Quote(id, S.minimum)
  part.what:SetText(not here and L("GIFT_GO") or why and Kit.Reason(why) or L("GIFT_RULE"))
  Kit.Color(part.what, here and why and Kit.ORANGE or Kit.WHITE)
  -- From afar, why to come rather than what a gift costs.
  part.rule:SetText(here and string.format(L("GIFT_LEAST"), Whole(S.minimum)) or L("GIFT_RULE"))
  Kit.Fit(part.what, part.room)
  Kit.Fit(part.rule, part.room)
  Kit.Enabled(part.give, here and not why)
end

-- What Kit.Chooser needs to give. It starts from the least: these Crowns do not come back.
function Patron.Job(id)
  local place = Kit.Place(id)
  return {
    action = "GIVE", first = S.minimum, least = S.minimum, most = UH.Trade.MOST, times = 10,
    Quote = function(quantity) return UH.Gift.Quote(id, quantity) end,
    Title = function(quantity) return string.format(L("GIVING"), quantity, place) end,
    Result = function() return L("GIFT_FINAL") end,
    Confirm = function(quote) return UH.Gift.Give(id, quote) end,
    Done = function(quote) return string.format(L("GIVEN"), Whole(quote.quantity), place) end,
  }
end
