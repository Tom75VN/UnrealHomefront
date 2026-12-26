local UH = UnrealHomefront
local L, Skin, Window = UH.L, UH.Skin, UH.Window
local Kit = Window.Kit
local Middle = Kit.Middle

-- The pieces shared by the cards of the trade page (ui/haul.lua, ui/contract.lua, ui/deal.lua),
-- so that all of them have the same places.
local Card = {}
Window.Card = Card

-- Two columns of 353 in 746, with 8 + 24 + 8 between them. A column is 12 wider on its left:
-- the margin of the panel, so that its icons and texts stand where those of a panel do.
Card.SIDE = 353
local SIDE = Card.SIDE
-- Down a card: 36 + 12, a picture, 8, its place, 8, a line, 8, three facts of 40 to 336, 8,
-- a box of 24, 16, a sentence of 16, 8, then the actions of 34 and 8: 450.
Card.TOP, Card.HIGH = 48, 88
local STEP, TALL = Card.TOP + Card.HIGH + 8, 56
Card.FACTS = STEP + TALL + 16
local FACT = 40
local INFO, WHY, ACTIONS = -344, -392, -408
local SMALL = "GameFontHighlightSmall"
local STEPS = { -100, -10, 10, 100 }
-- What the four buttons of a number say: units, or hundredths of a Crown.
Card.UNITS = { "-100", "-10", "+10", "+100" }
Card.CENTS = { "-1", "-0.1", "+0.1", "+1" }

function Card.Crowns(value)
  return string.format(L("CROWNS_HELD"), value)
end

-- side: 1 on the left, 2 on the right.
function Card.Column(panel, side)
  return Kit.View(panel, side == 1 and 0 or Kit.WIDTH - 24 - SIDE, 0, 12 + SIDE, Kit.HEIGHT)
end

-- A place: its picture, and under it what it is, its name and a detail.
function Card.Place(column)
  local frame = Kit.View(column, 12, -Card.TOP, SIDE, Card.HIGH)
  local place = Kit.View(column, 12, -STEP, SIDE, TALL)
  local picture = Skin.Icon(frame, nil, 0, 0, SIDE, Card.HIGH)
  Skin.Box(frame, "PictureShade", 1, "OVERLAY")
  local light = Kit.Tint(place, SIDE, TALL)
  local icon = Skin.Icon(place, nil, 4, -(TALL - 24) / 2, 24)
  local label = Middle(place, 40, -12, "LEFT", Kit.IVORY, SMALL)
  local name = Middle(place, 40, -28, "LEFT")
  local detail = Middle(place, 40, -44, "LEFT", nil, SMALL)
  -- shown: { picture, sides, icon, label, name, detail, here }; state: "now" for where to go,
  -- "done" once it is behind, or nil.
  function place.Set(shown, state)
    local here = shown.here and state ~= "done"
    Skin.Cover(picture, shown.picture, shown.sides)
    Skin.Apply(icon, state == "done" and "Check" or shown.icon)
    light(state == "now" and "RowSelected" or "RowNormal")
    label:SetText(shown.label)
    name:SetText(shown.name)
    Kit.Color(name, state == "done" and Kit.GREY or Kit.WHITE)
    detail:SetText(here and L("YOU_HERE") or shown.detail)
    -- On the golden light grey is not read.
    Kit.Color(detail, here and Kit.GOLD or state == "now" and Kit.IVORY or Kit.GREY)
  end
  return place
end

-- One of the three lines of a column. crowns: its value has the crown icon in it; large: it is
-- a key figure.
function Card.Fact(column, index, crowns, large)
  local y, right = -Card.FACTS - (index - 1) * FACT, 12 + SIDE - (crowns and Kit.OVER or 0)
  local value, picture, name = Kit.Fact(column, nil, "", y, FACT, right)
  if large then value = Middle(column, right, y - FACT / 2, "RIGHT", nil, "GameFontNormalLarge") end
  local fact = {}
  -- Without icon: nothing to say there.
  function fact.Set(icon, label, text, color)
    Kit.Shown(picture, icon)
    if icon then Skin.Apply(picture, icon) end
    name:SetText(icon and label or "")
    value:SetText(icon and text or "")
    Kit.Color(value, color or Kit.WHITE)
  end
  return fact
end

-- A number to choose, 80 high: what it is, four buttons and a slider. change(value, slides):
-- slides while the slider moves, when only the card may be written again.
function Card.Number(parent, x, y, width, names, change)
  local number, wide = { text = Middle(parent, x, y - 9, "LEFT") }, (width - 3 * 8) / 4
  for index, step in ipairs(STEPS) do
    Kit.Button(parent, x + (index - 1) * (wide + 8), y - 22, wide, names[index], function()
      change(math.max(number.least, math.min(number.most, number.value + step)))
    end)
  end
  number.slider = Kit.Slider(parent, x, y - 60, width, function(value) change(value, true) end)
  function number.Set(text, value, least, most)
    number.value, number.least, number.most = value, least, most
    number.text:SetText(text)
    number.slider.Set(least, most, value)
  end
  return number
end

function Card.Info(panel)
  return Kit.Info(panel, 12, INFO, Kit.WIDTH - 24, 16, 40)
end

-- The sentence above the actions, then one action in the middle, or two with the one that goes on
-- on the right. A button never moves: SetPoint does not always take on this client.
function Card.Actions(panel)
  local actions = { why = Middle(panel, Kit.WIDTH / 2, WHY) }
  local function Button(x, main)
    local button
    button = Kit.Button(panel, x, ACTIONS, 200, "", function() if button.run then button.run() end end, main, 34)
    return button
  end
  local alone, left, right = Button((Kit.WIDTH - 200) / 2, true), Button(Kit.WIDTH / 2 - 204), Button(Kit.WIDTH / 2 + 4, true)
  local function Show(button, action)
    button.run = action and action.run
    Kit.Shown(button, action)
    if not action then return end
    Kit.Label(button, action.text)
    Kit.Enabled(button, action.run)
  end
  -- { text, run }, run nil when it cannot be done now; other may be nil, in gold with main.
  function actions.Set(action, other)
    Show(alone, not other and action or nil)
    Show(right, other and action or nil)
    Kit.Main(left, other and other.main)
    Show(left, other)
  end
  function actions.Say(text, color)
    actions.why:SetText(text)
    Kit.Color(actions.why, color)
  end
  return actions
end

-- After an action: what was done, or why not.
function Card.Done(done, reason, text)
  if done then Window.Say(text) else Window.note = Kit.Reason(reason) end
  Window.Refresh()
end
