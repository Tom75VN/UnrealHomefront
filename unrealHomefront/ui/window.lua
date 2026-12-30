local UH = UnrealHomefront
local L, Skin = UH.L, UH.Skin

-- The window of the addon: one frame, one tab per subject (ui/*.lua add theirs),
-- and the pieces they share. Buttons and sliders only: typing a number is awkward on
-- a touch screen.
local Window = { pages = {} }
UH.Window = Window

local NAME = "UnrealHomefrontWindow"
-- The tabs stand outside the board: wooden signs, whose straps go around its right post. Seven
-- between the corner of the roof, which ends at 72, and the stone at 590: 76 + 6 x 72 + 70 = 578.
local HEIGHT, BOARD, MARGIN, TOP = 610, 818, 24, 124
local TAB_LEFT, TAB_TOP, TAB_WIDTH, TAB_HEIGHT, TAB_STEP = BOARD - 21, 76, 142, 70, 72
local TAB_CENTER = 74   -- of the icon and the name: the wood between the straps and the point
local WIDTH = TAB_LEFT + TAB_WIDTH
local INNER = BOARD - 2 * MARGIN
local GABLE_OVERHANG = 52   -- above the board, like the roofs of its corners
local STEPS = { -100, -10, 10, 100 }
local HELD = { "Crowns", "Gold", "Iron", "Wood", "Food", "Supplies" }
Window.HELD = HELD
local GOLD, WHITE, GREY = { 1, 0.82, 0 }, { 1, 1, 1 }, { 0.6, 0.6, 0.6 }
local RED, GREEN, ORANGE = { 1, 0.35, 0.3 }, { 0.3, 1, 0.3 }, { 1, 0.65, 0.2 }

-- WIDTH and HEIGHT are those of a page: on a phone they are known once the window is built, so a
-- page reads them when it is made, never when its file loads.
local Kit = { WIDTH = INNER, HEIGHT = 450, GOLD = GOLD, WHITE = WHITE, GREY = GREY, RED = RED, GREEN = GREEN, ORANGE = ORANGE }
Window.Kit = Kit
-- The picture of each kind of business and of each faction (data/textures.lua).
Kit.ICONS = { mine = "Mine", farm = "Farm", forest = "Forest", workshop = "Workshop", forge = "Forge", tavern = "Tavern" }
Kit.FACTIONS = { A = "Alliance", H = "Horde" }
-- The emblem of a player, and the color of its name: blue for the Alliance, red for the Horde.
Kit.SHIELDS = { A = "AllianceShield", H = "HordeShield" }
Kit.SIDES = { A = { 0.4, 0.7, 1 }, H = { 1, 0.42, 0.36 } }
local POPULATION_ARROWS = { up = "TrendUp", down = "TrendDown", still = "TrendStable", full = "TrendStable" }

Kit.IVORY = { 1, 0.94, 0.78 }
Kit.HEADING = { 1, 0.86, 0.36 }

local frame, host
local shown = "home"   -- the page

local function Mobile()
  local core = UH.Core()
  return core ~= nil and core.Mobile() and true or false
end

Kit.Mobile = Mobile

-- Pieces ----------------------------------------------------------------------------

-- 12345 -> "12 345", in every language.
function Kit.Whole(value)
  local text = string.format("%.0f", math.floor(value))
  local count
  repeat text, count = string.gsub(text, "^(%-?%d+)(%d%d%d)", "%1 %2") until count == 0
  return text
end

-- 35173 -> "35.2k", for a gauge: two whole numbers would fill it. 942 stays "942", 123456 is "123k".
function Kit.Short(value)
  if value < 1000 then return Kit.Whole(value) end
  return string.format(value < 99950 and "%.1fk" or "%.0fk", value / 1000)
end

-- A phone writes its fonts half larger than a PC (18, 16 and 24 for 12, 10 and 16): in the window
-- they have the sizes of Warfront's, and a stock font, the only one whose size can be set.
local SIZES = { GameFontHighlightSmall = 12, GameFontNormalLarge = 17 }
-- font: the one it was made with, or another later, whose color it then takes.
function Kit.Font(text, font)
  if text.font == font then return text end
  if text.font then
    text:SetFontObject(font == "GameFontHighlightSmall" and GameFontHighlightSmall or font == "GameFontNormalLarge" and GameFontNormalLarge
      or GameFontHighlight)
  end
  text.font = font
  if Mobile() then
    local path = text:GetFont()
    if type(path) ~= "string" or not string.find(string.lower(path), "^fonts[\\/]") then path = "Fonts\\FRIZQT__.TTF" end
    text.path, text.size, text.drawn = path, SIZES[font] or 14, nil
    text:SetFont(path, text.size)
    text:SetShadowOffset(1, -1)
  end
  return text
end
-- On a phone, a text longer than its room is written smaller, as in Warfront's window: some
-- language is always longer. Never cut.
function Kit.Fit(text, room)
  room = room or text.room
  if not text.size then return end
  if text.drawn then text:SetFont(text.path, text.size) end
  text.drawn = nil
  local width = text:GetStringWidth() or 0
  if width <= room then return end
  text.drawn = math.max(10, math.floor(text.size * room / width * 10) / 10)
  text:SetFont(text.path, text.drawn)
end
-- A text of the window, or with the size of the game for what lies on the screen (Window.Hud).
local function Write(parent, font, own)
  font = font or "GameFontHighlight"
  local text = parent:CreateFontString(nil, "OVERLAY", font)
  return own and text or Kit.Font(text, font)
end
Kit.Write = Write

-- The same for a text on the line of another, that both hold in room.
function Kit.Beside(text, other, room)
  if text.size then Kit.Fit(text, room - 6 - (other:GetStringWidth() or 0)) end
end

-- One line, aligned in a place of this width. The text is never given that width: the
-- client would cut a longer one with "...". The anchor holds the alignment.
local ANCHORS = { LEFT = { "TOPLEFT", 0 }, CENTER = { "TOP", 0.5 }, RIGHT = { "TOPRIGHT", 1 } }
function Kit.Text(parent, x, y, width, align, color, font, own)
  local text = Write(parent, font, own)
  local anchor = ANCHORS[align or "LEFT"]
  text:SetPoint(anchor[1], parent, "TOPLEFT", x + anchor[2] * width, y)
  text:SetHeight(font == "GameFontNormalLarge" and 20 or 16)
  text:SetJustifyH(align or "LEFT")
  if color then Kit.Color(text, color) end
  return text
end

-- One line whose middle is at x, y (LEFT: whose left is at x). This client draws a text at
-- the top of the height it is given, so none is given here.
function Kit.Middle(parent, x, y, align, color, font, own)
  local text = Write(parent, font, own)
  text:SetPoint(align or "CENTER", parent, "TOPLEFT", x, y)
  text:SetJustifyH(align or "CENTER")
  if color then Kit.Color(text, color) end
  return text
end

-- For the notices, the button and the map, outside the window.
Window.Hud = {
  Text = function(parent, x, y, width, align, color, font) return Kit.Text(parent, x, y, width, align, color, font, true) end,
  Middle = function(parent, x, y, align, color, font) return Kit.Middle(parent, x, y, align, color, font, true) end,
}

-- A sentence that may need a second line on a phone, under the first; on a PC one line, as
-- Kit.Middle. Cut here: the client cuts inside a word. Chinese has no spaces: any sign may start
-- a line, but not these.
local STEP, CLOSING = 17, "，。：；！？）、"
local ruler
local function Long(text, font)
  if not ruler then
    local hidden = Kit.View(frame, 0, 0, 1, 1)
    hidden:Hide()
    ruler = Kit.Text(hidden, 0, 0, 1)
  end
  Kit.Font(ruler, font or "GameFontHighlight")
  ruler:SetText(text)
  local width = ruler:GetStringWidth()
  if type(width) == "number" and width > 0 then return width end
  return select(2, string.gsub(text, "[^\128-\191]", "")) * 7   -- not drawn yet
end
local function Cut(text, width, font)
  local lines, line = {}, ""
  local function Add(space, word)
    local longer = line .. (line ~= "" and space or "") .. word
    if line ~= "" and Long(longer, font) > width then
      lines[#lines + 1] = line
      longer = word
    end
    line = longer
  end
  if Long(text, font) <= width then return { text } end
  for space, chunk in string.gmatch(text, "( *)([^ ]+)") do
    if string.find(chunk, "|", 1, true) or not string.find(chunk, "[\227-\233]") then
      Add(space, chunk)
    else
      local run = ""
      for sign in string.gmatch(chunk, "[%z\1-\127\194-\244][\128-\191]*") do
        if #sign == 3 and run ~= "" and not string.find(CLOSING, sign, 1, true) then
          Add(space, run)
          space, run = "", ""
        end
        run = run .. sign
      end
      Add(space, run)
    end
  end
  lines[#lines + 1] = line
  return lines
end
-- Two lines, the second one from the start of a sentence: better than its last word alone. nil when
-- one of them is too long.
local function Halves(text, width, font)
  local from = 1
  while true do
    local dot, stop = string.find(text, "%. +", from)
    local sign, last = string.find(text, "。", from, true)
    if sign and (not dot or sign < dot) then dot, stop = last, last end
    if not dot or stop >= #text then return nil end
    local one, two = string.sub(text, 1, dot), string.sub(text, stop + 1)
    if Long(one, font) <= width and Long(two, font) <= width then return { one, two } end
    from = stop + 1
  end
end
function Kit.Sentence(parent, x, y, width, align, color, font)
  if not Mobile() then return Kit.Middle(parent, x, y, align, color, font) end
  local sentence, labels, on = { lines = 0 }, {}, true
  local function Draw()
    for index, label in ipairs(labels) do Kit.Shown(label, on and index <= sentence.lines) end
  end
  function sentence:SetText(text)
    text = text or ""
    if text == sentence.text then return end
    sentence.text = text
    -- Two lines at most: smaller when a language needs more.
    local size, base = 14, 14
    local lines = text == "" and {} or Cut(text, width, font)
    while #lines > 2 and size > 10 do
      size = size - 0.5
      lines = Cut(text, width * base / size, font)
    end
    if #lines == 2 and size == base then lines = Halves(text, width, font) or lines end
    for index, line in ipairs(lines) do
      if not labels[index] then
        labels[index] = Kit.Middle(parent, x, y - (index - 1) * STEP, align, color, font)
      end
      labels[index]:SetText(line)
      Kit.Fit(labels[index], width)
    end
    sentence.lines = #lines
    Draw()
  end
  function sentence:SetTextColor(...)
    color = { ... }
    for _, label in ipairs(labels) do label:SetTextColor(...) end
  end
  function sentence:Show() on = true Draw() end
  function sentence:Hide() on = false Draw() end
  return sentence
end

function Kit.Color(text, color)
  text:SetTextColor(color[1], color[2], color[3])
end

function Kit.Shown(object, on)
  if on then object:Show() else object:Hide() end
end

function Kit.PopulationArrow(parent, value, layer)
  local arrow = parent:CreateTexture(nil, layer or "ARTWORK")
  arrow:SetPoint("LEFT", value, "RIGHT", 4, 0)
  arrow:SetWidth(16)
  arrow:SetHeight(16)
  arrow:Hide()
  return arrow
end

function Kit.SetPopulationTrend(arrow, trend)
  if trend then Skin.Apply(arrow, POPULATION_ARROWS[trend]) end
  Kit.Shown(arrow, trend)
end

-- The gauge under the population: how close the next inhabitant is and the time
-- left, or full and orange when no home is left. Hidden without a settlement.
function Kit.SetPopulationBar(bar, settlement, trend)
  Kit.Shown(bar, settlement)
  if not settlement then return end
  if trend == "full" then bar.Set(1, "BarFull")
  else bar.Set(UH.Market.Next(settlement), trend == "down" and "BarLow" or "BarNormal") end
  local text = trend == "full" and L("TREND_full") or ""
  if trend == "up" then
    local left = UH.Market.Arrival(bar.Id())
    left = left and math.ceil(left)
    text = left and string.format("%d:%02d:%02d", math.floor(left / 3600), math.floor(left / 60) % 60, left % 60) or "-"
  end
  bar.text:SetText(text)
end

-- Paid time left: calm, the colour of the place it is written in, while more than 40 % of a
-- week remains; then from orange to red at none.
function Kit.PaidColor(text, days, calm)
  local share = math.max(0, days / (0.4 * UH.Settings.business.upkeepDays))
  if share > 1 then return Kit.Color(text, calm) end
  text:SetTextColor(1, ORANGE[2] * share + RED[2] * (1 - share), ORANGE[3] * share + RED[3] * (1 - share))
end

-- From red at 0 % to green at 100 %, through yellow.
function Kit.HappinessColor(text, percent)
  local share = math.max(0, math.min(1, percent / 100))
  text:SetTextColor(math.min(1, 1.7 - 1.4 * share), math.min(1, 0.3 + 1.4 * share), 0.3)
end

-- The mask beside it: sad below 33 %, joyful from 67 %, neutral between or unknown.
function Kit.HappinessIcon(icon, percent)
  percent = percent or 50
  Skin.Apply(icon, percent < 33 and "HappinessSad" or percent < 67 and "HappinessNeutral" or "Happiness")
end

-- What a button does, with its sound. The end of a finger that slid the list is no touch (Kit.Scroll).
local function Heard(click)
  return click and function(button, ...)
    if not (button.Slid and button.Slid()) then UH.Sound.Play("click") end
    return click(button, ...)
  end
end

-- The picture of a button follows the mouse. style.Normal, Hover, Pressed and
-- Disabled name the pieces.
local function Touch(button, face, style, click)
  local function Paint()
    local state = "Normal"
    if button.off then state = "Disabled" elseif button.down then state = "Pressed" elseif button.over then state = "Hover" end
    face(style[state] or style.Normal)
  end
  button.Paint = Paint
  button:SetScript("OnEnter", function() button.over = true Paint() end)
  button:SetScript("OnLeave", function() button.over, button.down = nil, nil Paint() end)
  button:SetScript("OnMouseDown", function() button.down = true Paint() end)
  button:SetScript("OnMouseUp", function() button.down = nil Paint() end)
  -- Hidden under the mouse, it is never told that the mouse left.
  button:SetScript("OnHide", function() button.over, button.down = nil, nil Paint() end)
  button:SetScript("OnClick", Heard(click))
end

Kit.Touch = Touch

local function Styles(name)
  return { Normal = name .. "Normal", Hover = name .. "Hover", Pressed = name .. "Pressed", Disabled = name .. "Disabled" }
end
local MAIN, SIDE, CHOICE, CLOSE = Styles("Primary"), Styles("Secondary"), Styles("Secondary"), Styles("Close")
CHOICE.Disabled, CLOSE.Disabled = "QuantitySelected", nil

function Kit.Plain(parent, x, y, width, height)
  local button = CreateFrame("Button", nil, parent)
  button:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
  button:SetWidth(width)
  button:SetHeight(height)
  return button
end

-- On a phone a button is higher around the same middle, and touched up to its neighbours.
local GROWN = { [26] = 32, [30] = 34, [34] = 38 }
local Plain = Kit.Plain
local function Labelled(parent, x, y, width, height, label, click, style, font)
  local more = Mobile() and GROWN[height] and (GROWN[height] - height) / 2 or 0
  height = height + 2 * more
  local button = Plain(parent, x, y + more, width, height)
  button.more = more
  if more > 0 then button:SetHitRectInsets(-4, -4, -2, -2) end
  local face, look = Skin.Strip(button, style.Normal, height), {}
  for state, piece in pairs(style) do look[state] = piece end
  Touch(button, function(name) Skin.Face(face, name) end, look, click)
  button.look, button.main = look, style == MAIN
  button.color = button.main and GOLD or WHITE
  button.label = Kit.Middle(button, width / 2, -height / 2, "CENTER", button.color, font)
  Kit.Label(button, label)
  return button
end

-- main: the action of the screen, in gold.
function Kit.Button(parent, x, y, width, label, click, main, height, font)
  return Labelled(parent, x, y, width, height or 30, label, click, main and MAIN or SIDE, font)
end

-- In gold only while it is the action of the screen: one action at a time.
function Kit.Main(button, on)
  on = on and true or false
  if button.main == on then return end
  button.main, button.color = on, on and GOLD or WHITE
  for state, piece in pairs(on and MAIN or SIDE) do button.look[state] = piece end
  if not button.off then Kit.Color(button.label, button.color) end
  button.Paint()
end

-- One of several views of a page, in the head of its panel: off is the one shown.
function Kit.Choice(parent, x, label, click, width, y, height)
  local button = Labelled(parent, x, y or -5, width or 196, height or 26, label, click, CHOICE)
  button.offColor = GOLD
  return button
end

function Kit.Label(button, text)
  button.label:SetText(text)
  if button.label.size then Kit.Fit(button.label, button.room or button:GetWidth() - 12) end
end

function Kit.Enabled(button, on)
  if on then button:Enable() else button:Disable() end
  local off = not on
  if button.off == off then return end
  button.off = off
  if button.Paint then button.Paint() end
  if button.label then Kit.Color(button.label, off and (button.offColor or GREY) or button.color) end
end

-- A line or a card to touch: face(name) shows its state.
local function Marked(row, face, click)
  local style = { Normal = "RowNormal", Hover = "RowHover" }
  Touch(row, face, style, click)
  -- Normal, Selected, Pending, Alert or Urgent; urgency goes with the last one, 0 to 1.
  function row.Mark(state, urgency)
    local name = "Row" .. state
    if style.Normal == name and row.urgency == urgency then return end
    row.urgency = urgency
    style.Normal, style.Hover = name, state == "Normal" and "RowHover" or name
    row.Paint()
  end
  return row
end

local function Flat(parent, x, y, width, height, layer)
  local flat = Skin.Icon(parent, nil, x, y, width, height, layer)
  flat:SetTexture("Interface\\Buttons\\WHITE8X8")
  return flat
end

-- A dark plate behind a text written on a bright picture. Set(width) from its right edge, 0 hides it.
function Kit.Plate(parent, right, y, height)
  local plate = Flat(parent, right - 1, y, 1, height, "ARTWORK")
  plate:SetVertexColor(0, 0, 0, 0.65)
  plate:Hide()
  return function(width)
    if width <= 0 then plate:Hide() return end
    plate:ClearAllPoints()
    plate:SetPoint("TOPLEFT", parent, "TOPLEFT", right - width, y)
    plate:SetWidth(width)
    plate:Show()
  end
end

-- Something good to know, never a refusal to act: a blue box with its icon, its text on one line.
-- icon and text: where the middle of the first and the start of the second stand. SetText(text).
Kit.INFO = 24   -- its height
function Kit.Info(parent, x, y, width, icon, text)
  local info, high = Kit.View(parent, x, y, width, Kit.INFO), Kit.INFO
  Flat(info, 0, 0, width, high, "BACKGROUND"):SetVertexColor(0.16, 0.42, 0.78, 0.28)
  for _, edge in ipairs({ { 0, 0, width, 1 }, { 0, 1 - high, width, 1 }, { 0, -1, 1, high - 2 }, { width - 1, -1, 1, high - 2 } }) do
    Flat(info, edge[1], edge[2], edge[3], edge[4], "BORDER"):SetVertexColor(0.36, 0.62, 0.95, 0.7)
  end
  Skin.Icon(info, "Info", icon - 8, -(high - 16) / 2, 16)
  info.text = Kit.Middle(info, text, -high / 2, "LEFT")
  function info.SetText(_, written) info.text:SetText(written) end
  return info
end

-- The look of every list: lines without a frame that touch each other, a thin brown line
-- between them and one in two slightly lighter. index is the place of the line in the list.
-- Above the first one is the line of the title, or a Kit.Line of the page.
function Kit.Stripe(parent, index, x, y, width, height)
  if index > 1 then Kit.Line(parent, x, y, width) end
  if index % 2 == 1 then return end
  -- SetAlpha would darken it on this client
  Flat(parent, x, y - 1, width, height - 1, "BORDER"):SetVertexColor(1, 1, 1, 0.06)
end

-- The light behind a line of a list that tells its state; none for RowNormal. It is made the
-- first time it is needed: most lines never have one.
-- RowSelected is the violet of RowOwn, very light; RowUrgent is the orange of RowWarm, turned to
-- red as row.urgency goes from 0 to 1.
local LIGHTS = { RowHover = "LightHover", RowSelected = "LightOwn", RowPending = "LightPending", RowAlert = "LightAlert",
  RowUrgent = "LightSelected", RowWarm = "LightSelected",
  RowGold = "LightGold", RowSilver = "LightSilver", RowBronze = "LightBronze", RowOwn = "LightOwn" }
function Kit.Tint(row, width, height)
  local face, lit
  return function(name)
    local light = LIGHTS[name]
    if light and not face then
      -- Under the brown line of the row, which would hide its upper edge.
      face, lit = Skin.Box(row, light, Skin.LIGHT, "BACKGROUND", Kit.View(row, 0, -1, width, height - 1)), true
    elseif light then
      Skin.Face(face, light)
    end
    if light then
      local near = name == "RowUrgent" and row.urgency or 0
      -- SetAlpha would darken it on this client
      local alpha = name == "RowSelected" and 0.45 or 1
      for _, texture in ipairs(face) do texture:SetVertexColor(1, 1 - 0.8 * near, 1 - 0.5 * near, alpha) end
    end
    if not face or lit == (light ~= nil) then return end
    lit = light ~= nil
    for _, texture in ipairs(face) do Kit.Shown(texture, lit) end
  end
end

-- A line of a list to touch. height: from one line to the next.
function Kit.Row(parent, index, x, y, width, height, click)
  local row = Plain(parent, x, y, width, height)
  Marked(row, Kit.Tint(row, width, height), click)
  Kit.Stripe(row, index, 0, 0, width, height)
  return row
end

-- The framed title of some lines of a list, which it shows or hides: Unfold(on) paints it
-- purple with its arrow up, or grey with its arrow down.
function Kit.Fold(parent, x, y, width, height, icon, label, click)
  local fold = Plain(parent, x, y, width, height)
  local face, style = Skin.Strip(fold, SIDE.Normal, height), { Normal = SIDE.Normal, Hover = SIDE.Hover, Pressed = SIDE.Pressed }
  Touch(fold, function(name) Skin.Face(face, name) end, style, click)
  Skin.Icon(fold, icon, 8, -(height - 24) / 2, 24, 24, "OVERLAY")
  fold.label = Kit.Middle(fold, 40, -height / 2, "LEFT", Kit.HEADING)
  fold.label:SetText(label)
  local arrow = Skin.Icon(fold, "ArrowDown", width - 24, -(height - 16) / 2, 16, 16, "OVERLAY")
  function fold.Unfold(on)
    style.Normal, style.Hover = on and "QuantitySelected" or SIDE.Normal, on and "QuantitySelected" or SIDE.Hover
    Skin.Apply(arrow, on and "ArrowUp" or "ArrowDown")
    fold.Paint()
  end
  return fold
end

-- How much of its light the picture of a card keeps: what is written on it stands out.
local DIM = 0.9

-- A framed picture to touch. CardShade darkens the bottom, for figures. Shade(length)
-- puts a soft shadow at the top left, behind words that end there. What is written or drawn on it belongs to the OVERLAY layer.
function Kit.Card(parent, x, y, width, height, click)
  local card, edge = Plain(parent, x, y, width, height), 4
  local face = Skin.Box(card, "RowNormal", Skin.CARD)
  Marked(card, function(name) Skin.Face(face, name) end, click)
  card.picture = Skin.Icon(card, nil, edge, -edge, width - 2 * edge, height - 2 * edge, "BORDER")
  card.picture:SetVertexColor(DIM, DIM, DIM)
  Skin.Icon(card, "CardShade", edge, -edge, width - 2 * edge, height - 2 * edge)
  local words = Kit.View(card, edge, -edge, 100, 46)
  Skin.Strip(card, "NameShade", 46, "ARTWORK", words)
  function card.Shade(length) words:SetWidth(math.min(width - 2 * edge, length + 34)) end
  return card
end

function Kit.View(parent, x, y, width, height)
  local view = CreateFrame("Frame", nil, parent)
  view:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
  view:SetWidth(width)
  view:SetHeight(height)
  return view
end

function Kit.Line(parent, x, y, width)
  return Skin.Icon(parent, "RowDivider", x, y, width, 1)
end

-- Seen in game: a text with one picture in it is drawn this much wider than the client measures
-- it. A right edge shared with other texts takes it off.
Kit.OVER = 2

-- In a panel of this width: the middle of the icons, and the left of the texts.
function Kit.Axes(width)
  if width < 260 then return 24, 44 end
  return 28, 52
end

-- A box with its title, in a head of 36; without icon the title is in the middle. banner: the
-- height of a higher head, whose picture Kit.Banner draws behind the icon and the title.
function Kit.Panel(parent, x, y, width, height, icon, title, banner)
  local panel = Kit.View(parent, x, y, width, height)
  local middle, left = Kit.Axes(width)
  local head = banner or 36
  Skin.Box(panel, "Panel", Skin.PANEL)
  if icon then panel.icon = Skin.Icon(panel, icon, middle - 16, -(head - 32) / 2, 32, nil, banner and "OVERLAY") end
  panel.title = Kit.Middle(panel, icon and left or width / 2, -head / 2, icon and "LEFT" or "CENTER", Kit.HEADING, "GameFontNormalLarge")
  if title then panel.title:SetText(title) end
  Kit.Line(panel, 12, 1 - head, width - 24)
  return panel
end

-- The picture in the head of a panel made with a banner, inside its rim of 2 and down to its
-- line. Set(name, title, reach) also darkens what is behind the title, as far as it goes, or up to
-- reach, the right of a longer text under it.
function Kit.Banner(panel, head)
  local wide, high = panel:GetWidth() - 4, head - 3
  local picture = Skin.Icon(panel, nil, 2, -2, wide, high, "BORDER")
  local words = Kit.View(panel, 2, -2, wide, high)
  Skin.Strip(panel, "BannerShade", high, "ARTWORK", words)
  local _, left = Kit.Axes(panel:GetWidth())
  return function(name, title, reach)
    Skin.Cover(picture, name)
    panel.title:SetText(title)
    words:SetWidth(math.min(wide, math.max(left + (panel.title:GetStringWidth() or 0), reach or 0) + 80))
  end
end

-- What the page measures: another settlement or business is another turn, and its gauges are
-- shown at once instead of sliding from the amounts of the one before.
Kit.turn = 0
local about
function Kit.About(key)
  if key == about then return end
  about, Kit.turn = key, Kit.turn + 1
end

local GAUGE_FILL = { BarNormal = "GaugeGreen", BarLow = "GaugeRed", BarFull = "GaugeOrange", BarWork = "GaugeGrey" }
-- Every gauge: a recessed track and its fill. tint: darker, under a white text.
function Kit.Bar(parent, x, y, width, height, tint)
  local bar = Kit.View(parent, x, y, width, height)
  Skin.Strip(bar, "GaugeTrack", height)
  -- The fill, its lights and the text share the bar's layers so the text stays above them.
  local fill = Skin.Fill(bar, "GaugeGreen", "BORDER", nil, "ARTWORK")
  fill.Size(width, height)
  bar.gauge, bar.fill = fill, fill.area
  local function Tint()
    for index = 1, tint and 3 or 0 do fill.face[index]:SetVertexColor(tint, tint, tint) end
  end
  Tint()
  -- share: 0 to 1; piece: BarNormal, BarLow, BarFull, BarWork or a fill of data/textures.lua, or
  -- nil to keep the picture it has. share: nil to change the picture only.
  function bar.Set(share, piece)
    piece = GAUGE_FILL[piece or ""] or piece
    if piece and piece ~= fill.face.name then
      Skin.Face(fill.face, piece)
      Tint()   -- another sheet may forget it
    end
    if share then fill.Set(share, Kit.turn) end
  end
  fill.Set(0)
  return bar
end

-- The gauge of a stock against its limit, the same for a player and a settlement: red
-- under a third, orange under two thirds, green above.
function Kit.Level(bar, share)
  bar.Set(share, share < 1 / 3 and "BarLow" or share < 2 / 3 and "BarFull" or "BarNormal")
end

-- What is touched to slide a bar, over all of parent: Follow runs at each frame while it is
-- held, Begin once before and End once after. It has no picture and moves with the mouse:
-- on this client the release is only told to a Button still under it.
local function Grip(parent, width, height, Follow, Begin, End)
  local grip = CreateFrame("Button", nil, parent)
  local held, loose = false, true   -- loose: not at its place
  local function Home()
    grip:ClearAllPoints()
    grip:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
    loose = not grip:IsVisible()
  end
  local function Stop()
    if not held then return end
    held = false
    grip:SetScript("OnUpdate", nil)
    grip:StopMovingOrSizing()
    Home()
    if End then End() end
  end
  -- A first start and stop give it a fresh anchor.
  local function Start()
    if held then return end
    held = true
    grip:SetMovable(true)
    grip:StartMoving()
    grip:StopMovingOrSizing()
    grip:StartMoving()
    grip:SetScript("OnUpdate", Follow)
    if Begin then Begin() end
    Follow()
  end
  grip:SetWidth(width)
  grip:SetHeight(height)
  grip:RegisterForDrag("LeftButton")
  grip:SetScript("OnMouseDown", Start)
  grip:SetScript("OnDragStart", Start)
  -- Any of them can be missed.
  grip:SetScript("OnMouseUp", Stop)
  grip:SetScript("OnDragStop", Stop)
  grip:SetScript("OnHide", Stop)
  Home()
  -- SetPoint on a hidden frame does not always take on this client: done again when shown.
  function grip.Settle() if loose and not held then Home() end end
  function grip.Held() return held end
  return grip
end

-- A whole number chosen by touching or sliding along a bar, beside the buttons of
-- every quantity. Set(low, high, value) shows it; change(value) tells each new one, and
-- done(value), when given, the one it is released on.
-- On a phone it is thicker around the same middle.
Kit.SLIDER = 20   -- its height
function Kit.Slider(parent, x, y, width, change, done)
  local slider, mobile = Kit.View(parent, x, y, width, Kit.SLIDER), Mobile()
  local KNOB, tall, thick = mobile and 24 or 14, mobile and 30 or Kit.SLIDER, mobile and 16 or 12
  local bar, over = Kit.Bar(slider, 0, -(Kit.SLIDER - thick) / 2, width, thick), (tall - thick) / 2
  bar.gauge.still = true   -- under the finger
  local knob = Kit.View(bar, 0, over, KNOB, tall)
  Skin.Strip(knob, "PrimaryNormal", tall)
  local low, high, value, placed = 1, 1, 1, nil

  local function Place()
    local share = high > low and (value - low) / (high - low) or 1
    local at = math.floor(share * (width - KNOB) + 0.5)
    if at == placed then return end
    knob:ClearAllPoints()
    knob:SetPoint("TOPLEFT", bar, "TOPLEFT", at, over)
    bar.Set((at + KNOB / 2) / width, "BarNormal")
    -- SetPoint on a hidden frame does not always take on this client: done again later.
    placed = knob:IsVisible() and at or nil
  end
  local function Follow()
    local cursor, scale, left = GetCursorPosition(), slider:GetEffectiveScale(), slider:GetLeft()
    if not cursor or not left or not scale or scale <= 0 then return end
    local share = math.max(0, math.min(1, (cursor / scale - left - KNOB / 2) / (width - KNOB)))
    local new = math.floor(low + share * (high - low) + 0.5)
    if new == value then return end
    value = new
    Place()
    UH.Sound.Play("tick")
    change(new)
  end
  local grip = Grip(slider, width, Kit.SLIDER, Follow, nil, done and function() done(value) end)
  local reach = mobile and -8 or -3
  grip:SetHitRectInsets(-4, -4, reach, reach)   -- easier to touch
  slider.grip, slider.knob = grip, knob

  function slider.Set(least, most, now)
    low, high, value = least, most, math.max(least, math.min(most, now))
    grip.Settle()
    Place()
  end
  return slider
end

-- The wheel over a ScrollFrame, the only frame told of it on this client: move(-1) up, move(1) down.
local function Wheel(frame, move)
  frame:EnableMouseWheel(true)
  frame:SetScript("OnMouseWheel", function(_, delta)
    -- Only its sign means something on this client.
    delta = tonumber(delta) or 0
    if delta ~= 0 then move(delta > 0 and -1 or 1) end
  end)
end

-- A list longer than its place, which slides without steps under the wheel or its bar, on the
-- right, and under the finger on a phone. Its lines go in list.body, from the top, width - 8 - Kit.SCROLL wide.
--   Set(total, room): their height and the most that can be seen; tells the height shown
--   Button(button, y, height): a button of a line, y under the top of the body; when it moves,
--     change the y of what this returns before Set
--   Reveal(y, height): slides until this part is seen;  Top(): back to the first line
--   Seen(from, to, again): when the page gives one, told which part is seen each time it
--     changes, to make only those lines; again: by Set, they must be written again
--   Shift(height): so much came in above what is seen, before Set tells the new height
--   Slid(): a finger has just moved it, so that a line must not take this for a touch
Kit.SCROLL = 12   -- the width of the bar
local NOTCH, SPEED = 48, 14   -- one notch of the wheel; how fast the lines join their place
local LANDED, TOUCH = 0.2, 6   -- a finger still for so many seconds lands again; less than this is a touch
function Kit.Scroll(parent, x, y, width)
  local list, buttons = {}, {}
  local at, target, most = 0, 0, 0   -- hidden above: now, soon, and at the end
  local height, tall, top, taken = 1, 1, 0, nil   -- of the list and the thumb; taken: where it is held
  local moved, placed, gliding, last
  -- The client limits a scroll offset: the body moves inside its clip instead.
  local clip = CreateFrame("ScrollFrame", nil, parent)
  clip:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
  clip:SetWidth(width)
  local inside = Kit.View(clip, 0, 0, width, 1)
  clip:SetScrollChild(inside)
  local body = Kit.View(inside, 0, 0, width - 8 - Kit.SCROLL, 1)
  local bar = Kit.View(parent, x + width - Kit.SCROLL, y, Kit.SCROLL, 1)
  local track = Flat(bar, 0, 0, Kit.SCROLL, 1, "BACKGROUND")
  track:SetVertexColor(0, 0, 0, 0.45)
  local thumb = Kit.View(bar, 0, 0, Kit.SCROLL, 1)
  Skin.Box(thumb, "PrimaryNormal", 0.25)

  -- What the clip hides of a button must not be touched.
  local function Cut()
    local now = math.floor(at + 0.5)
    for _, one in ipairs(buttons) do
      local above = math.max(0, math.min(one.height, now - one.y))
      local below = math.max(0, math.min(one.height, one.y + one.height - now - height))
      if above ~= one.above or below ~= one.below then
        one.above, one.below = above, below
        one.button:SetHitRectInsets(0, 0, above, below)
        one.button:EnableMouse(above + below < one.height)
      end
    end
  end
  local function Place()
    local now = math.floor(at + 0.5)
    if now ~= moved then
      body:ClearAllPoints()
      body:SetPoint("TOPLEFT", inside, "TOPLEFT", 0, now)
      moved = body:IsVisible() and now or nil   -- as for the slider
      if list.Seen then list.Seen(now, now + height) end
      Cut()
    end
    top = most > 0 and math.floor(at / most * (height - tall) + 0.5) or 0
    if top ~= placed then
      thumb:ClearAllPoints()
      thumb:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, -top)
      placed = thumb:IsVisible() and top or nil
    end
  end
  local function Rest()
    gliding = nil
    bar:SetScript("OnUpdate", nil)
  end
  local function Step()
    local now = GetTime()
    at, last = target + (at - target) * math.exp(-SPEED * math.max(0, now - last)), now
    if math.abs(at - target) < 0.5 then
      at = target
      Rest()
    end
    Place()
  end
  local function Glide(new)
    target = math.max(0, math.min(most, new))
    if gliding or at == target then return end
    gliding, last = true, GetTime()
    bar:SetScript("OnUpdate", Step)
  end

  -- From the top of the bar down to the mouse, or nil.
  local function Mouse()
    local _, cursor = GetCursorPosition()
    local scale, edge = bar:GetEffectiveScale(), bar:GetTop()
    return cursor and edge and scale and scale > 0 and edge - cursor / scale or nil
  end
  -- Held, the thumb stays under the mouse; elsewhere on the bar, its middle slides there.
  local function Follow()
    local mouse = Mouse()
    if not mouse or most <= 0 then return end
    local new = math.max(0, math.min(1, (mouse - (taken or tall / 2)) / (height - tall))) * most
    if not taken then return Glide(new) end
    if gliding then Rest() end
    if new == at then return end
    at, target = new, new
    Place()
  end
  local grip = Grip(bar, Kit.SCROLL, 1, Follow, function()
    local mouse = Mouse()
    taken = mouse and mouse >= top and mouse <= top + tall and mouse - top or nil
  end)
  grip:SetHitRectInsets(-8, -10, 0, 0)   -- easier to touch

  -- On a phone a moving finger may give nothing but the place of the mouse, without a press or
  -- a release. The mouse jumps where the finger lands; the lines follow it until it rests.
  local spot, since, from, start, slid   -- from: hidden above when it landed at start, or nil
  local function Over()
    local cursor, scale, left = GetCursorPosition(), clip:GetEffectiveScale(), clip:GetLeft()
    if not cursor or not left or not scale or scale <= 0 then return false end
    cursor = cursor / scale - left
    return cursor >= 0 and cursor <= width and spot >= 0 and spot <= height
  end
  local function Finger()
    local mouse, now = Mouse(), GetTime()
    if not mouse or mouse == spot then return end
    local landed = not since or now - since > LANDED
    spot, since = mouse, now
    if landed then
      from, start, slid = Over() and at or nil, mouse, nil
    elseif from and not grip.Held() and (slid or math.abs(mouse - start) >= TOUCH) then
      if gliding then Rest() end
      local new = math.max(0, math.min(most, from + start - mouse))
      -- At an end, pulling the other way answers at once.
      from, start, slid = new, mouse, now
      at, target = new, new
      Place()
    end
  end
  function list.Slid() return slid ~= nil and GetTime() - slid <= LANDED end

  Wheel(clip, function(way) Glide(target + way * NOTCH) end)
  list.clip, list.body, list.bar, list.thumb, list.grip = clip, body, bar, thumb, grip

  function list.Set(total, room)
    local shown = math.min(total, room)
    most = total - shown
    Kit.Shown(clip, shown > 0)
    Kit.Shown(bar, most > 0)
    if shown ~= height and shown > 0 then
      height = shown
      for _, part in ipairs({ clip, inside, bar, track, grip }) do part:SetHeight(height) end
    end
    local size = most > 0 and math.max(28, math.floor(height * height / total + 0.5)) or height
    if size ~= tall then
      tall = size
      thumb:SetHeight(size)
    end
    at, target = math.min(at, most), math.min(target, most)
    if most <= 0 then Rest() end
    grip.Settle()
    local core = UH.Core()
    inside:SetScript("OnUpdate", most > 0 and core and core.Mobile() and Finger or nil)
    if list.Seen and shown > 0 then
      local now = math.floor(at + 0.5)
      list.Seen(now, now + height, true)
    end
    Cut()
    Place()
    return shown
  end
  function list.Button(button, from, high)
    local more = button.more or 0
    local one = { button = button, y = from - more, height = high + 2 * more }
    buttons[#buttons + 1] = one
    button.Slid = list.Slid
    return one
  end
  function list.Reveal(from, high) Glide(math.max(from + high - height, math.min(from, target))) end
  function list.Shift(high)
    if at <= 0 then return end
    at, target = at + high, target + high
    from = from and from + high
  end
  function list.Top()
    at, target = 0, 0
    Rest()
    Place()
  end
  return list
end

-- What the licences of a zone make more, in whole percent.
local function SecurityBonus(level)
  return math.floor(UH.Security.Output(100, level) - 100 + 0.5)
end

Kit.SecurityBonus = SecurityBonus

-- "Security of the zone: 50% (licences +25%)", for the character's faction.
function Kit.Security(zone)
  local level = zone and UH.Owner.Security(zone) or 0
  return string.format(L("SECURITY"), UH.Security.Percent(level), SecurityBonus(level))
end

-- A line of a panel, from y down: an icon, what it is, and its value, which ends at right.
-- Returns the value, the icon and the label.
function Kit.Fact(parent, icon, label, y, height, right)
  local middle, left = Kit.Axes(parent:GetWidth())
  local picture = Skin.Icon(parent, icon, middle - 12, y - (height - 24) / 2, 24)
  local name = Kit.Middle(parent, left, y - height / 2, "LEFT")
  name:SetText(label)
  local value = Kit.Middle(parent, right, y - height / 2, "RIGHT")
  value.room = right - left - 6 - (name:GetStringWidth() or 0)   -- for Kit.Fit
  return value, picture, name
end

-- A part of a panel to touch, with no picture of its own.
function Kit.Link(parent, x, y, width, height, click)
  local link = Plain(parent, x, y, width, height)
  link:SetScript("OnClick", Heard(click))
  return link
end

local function TooltipLine(text, color)
  GameTooltip:AddLine(text, color[1], color[2], color[3])
end

local function DescribeShortage(resource, amount)
  local label = Skin.TextIcon(resource) .. " " .. L(resource)
  TooltipLine(string.format(L("HELP_SHORT"), label, Kit.Whole(amount)), RED)
end

-- Only what to sell: its button is hidden when nothing is missing (Kit.PopulationHelp).
local function DescribeGrowth(settlement)
  local lacking = UH.Market.Lacking(settlement)
  if not lacking[1] then return TooltipLine(L("GROWS"), GREEN) end   -- sold since the last refresh
  TooltipLine(L("GROW_TARGET"), WHITE)
  for _, lack in ipairs(lacking) do DescribeShortage(lack.resource, lack.amount) end
end

-- The security around a settlement.
local function LevelAt(id)
  local zone = UH.Hunt.Zone(id)
  return zone and UH.Owner.Security(zone) or 0
end

local function DescribeHappiness(settlement)
  local lacking = UH.Market.LackingForHappiness(settlement)
  if not lacking[1] then return TooltipLine(L("HAPPY_FULL"), GREEN) end   -- sold since the last refresh
  TooltipLine(string.format(L("HAPPY_TARGET"), 100), WHITE)
  for _, lack in ipairs(lacking) do DescribeShortage(lack.resource, lack.amount) end
  -- Only while it keeps the settlement from growing.
  local stable = UH.Settings.settlement.stableHappinessPercent
  if UH.Settlement.Happiness(settlement) <= stable then TooltipLine(string.format(L("HAPPY_GROWS"), stable), WHITE) end
end

-- What the character can do now to raise the security around a settlement.
local function DescribeHunt(settlement, id)
  local H, gain = UH.Settings.hunt, UH.Settings.security.perMission
  local hunt = UH.Hunt.Current()
  if hunt then
    if UH.Hunt.Zone(hunt.place) ~= UH.Hunt.Zone(id) then
      TooltipLine(string.format(L("SECURE_BUSY"), (Kit.Place(hunt.place))), ORANGE)
    elseif hunt.kills < H.monsters then
      TooltipLine(string.format(L("SECURE_LEFT"), H.monsters - hunt.kills, gain), GOLD)
    end
    return
  end
  local reason = UH.Hunt.Refusal(id)
  if reason == "loading" then return end
  if reason == "hunted" then return TooltipLine(L("WHY_hunted"), ORANGE) end
  -- Said from afar too: nobody walks there for nothing.
  if settlement.treasury < UH.Hunt.SHARE then return TooltipLine(L("WHY_bounty"), ORANGE) end
  TooltipLine(reason == "away" and string.format(L("SECURE_GO"), (Kit.Place(id)), gain)
    or string.format(L("SECURE_MISSION"), gain), GOLD)
end

local function DescribeSecurity(settlement, id)
  local level = LevelAt(id)
  local percent = UH.Security.Percent(level)
  TooltipLine(string.format(L("SECURE_EFFECT"), SecurityBonus(level), UH.Settings.security.bonusPercent), WHITE)
  TooltipLine(L("SECURE_WHERE"), GREY)
  if percent >= 100 then TooltipLine(L("SECURE_FULL"), GREEN) else DescribeHunt(settlement, id) end
  if percent > 0 then TooltipLine(L("SECURE_FADE"), GREY) end -- nothing to lose at 0
end

-- The gauge under a figure of a settlement: the same everywhere, with room for a text.
function Kit.Gauge(parent, x, y, width)
  return Kit.Bar(parent, x, y, width, 16, 0.8)   -- keep white text readable
end

local activeHelp, openedAt
-- A button that explains something under the mouse, or once touched. State() returns
-- what Describe writes about, or nil.
local function Explain(help, State, title, Describe)
  local function Open()
    if activeHelp == help then return end
    local state = State()
    if not state then return end
    activeHelp, openedAt = help, GetTime()
    GameTooltip:SetOwner(help, "ANCHOR_RIGHT")
    GameTooltip:SetText(L(title), GOLD[1], GOLD[2], GOLD[3])
    Describe(state)
    GameTooltip:Show()
  end
  local function Close()
    if activeHelp ~= help then return end
    activeHelp = nil
    GameTooltip:Hide()
  end
  help:SetScript("OnEnter", Open)
  help:SetScript("OnLeave", Close)
  help:SetScript("OnHide", Close)
  -- A touch may also count as the mouse coming in: only a later one closes.
  help:SetScript("OnClick", function()
    if activeHelp == help and GetTime() - openedAt > 0.5 then Close() else Open() end
  end)
end

Kit.Explain, Kit.Tip = Explain, TooltipLine

-- Right after label, the name of a figure: its value never moves it. Id() returns the
-- settlement shown, or nil.
local function SettlementHelp(parent, label, Id, title, Describe)
  local help = Plain(parent, 0, 0, 18, 18)
  help:ClearAllPoints()
  help:SetPoint("LEFT", label, "RIGHT", 4, 0)
  Skin.Icon(help, "Help", 0, 0, 18)
  help:SetHitRectInsets(-6, -6, -6, -6)   -- easier to touch
  Explain(help, function() return Id() and UH.Market.State(Id()) end, title, function(settlement) Describe(settlement, Id()) end)
  return help
end

-- Where Supplies come from, and the last dungeons.
local function DescribeSupplies()
  local S = UH.Settings.supplies
  TooltipLine(string.format(L("SUPPLIES_RULE"), S.trash, S.boss, S.finish), WHITE)
  TooltipLine(L("SUPPLIES_GREY"), GREY)
  local visits = UH.Dungeon.Visits()
  if visits[1] then TooltipLine(L("LAST_DUNGEONS"), GOLD) end
  for _, visit in ipairs(visits) do TooltipLine(visit.name .. ": +" .. Kit.Whole(visit.units), WHITE) end
end

-- Id() returns the settlement shown, or nil. Filled by Kit.SetPopulationBar.
function Kit.PopulationBar(parent, x, y, width, Id)
  local bar = Kit.Gauge(parent, x, y, width)
  bar.Id = Id
  bar.gauge.loops = true   -- once per inhabitant
  bar.over = Plain(bar, 0, 0, width, 16)
  bar.text = Kit.Middle(bar.over, width / 2, -8, "CENTER", nil, "GameFontHighlightSmall")
  Explain(bar.over, function() return Id() and UH.Market.State(Id()) end, "NEXT_PERSON", function(settlement)
    if UH.Market.Trend(settlement) == "full" then TooltipLine(L("TREND_full"), ORANGE)
    elseif UH.Market.Arrival(Id()) then TooltipLine(L("NEXT_SOON"), WHITE)
    else TooltipLine(L("NEXT_LACK"), ORANGE) end
  end)
  return bar
end

function Kit.PopulationHelp(parent, label, Id)
  return SettlementHelp(parent, label, Id, "PEOPLE", DescribeGrowth)
end

-- Shown only when the player can do something about the population.
function Kit.SetPopulationHelp(help, settlement)
  Kit.Shown(help, settlement and UH.Market.Lacking(settlement)[1])
end

function Kit.HappinessHelp(parent, label, Id)
  return SettlementHelp(parent, label, Id, "HAPPINESS", DescribeHappiness)
end

-- Shown only when the player can sell something to raise it.
function Kit.SetHappinessHelp(help, settlement)
  Kit.Shown(help, settlement and UH.Market.LackingForHappiness(settlement)[1])
end

function Kit.SecurityHelp(parent, label, Id)
  return SettlementHelp(parent, label, Id, "SECURITY_LEVEL", DescribeSecurity)
end

-- The picture of a settlement, its edges lost in the shadow of the panel: returns the
-- picture, and the part to touch.
function Kit.Picture(parent, x, y, width, height, click)
  local link = Kit.Link(parent, x, y, width, height, click)
  local picture = Skin.Icon(link, nil, 0, 0, width, height)
  Skin.Box(link, "PictureShade", 1, "OVERLAY")
  return picture, link
end

-- Previous, "2 / 5" and next, in the middle of parent: 8 under the last line a page can have.
function Kit.Pages(parent, y, turn)
  local width, between = parent:GetWidth(), 60
  local wide = math.min(140, (width - 24 - between - 16) / 2)
  local left = (width - 2 * wide - between - 16) / 2
  local pages = {
    previous = Kit.Button(parent, left, y, wide, L("PREVIOUS"), function() turn(-1) Window.Refresh() end),
    next = Kit.Button(parent, left + wide + between + 16, y, wide, L("NEXT"), function() turn(1) Window.Refresh() end),
    count = Kit.Middle(parent, width / 2, y - 15, "CENTER", Kit.IVORY),
  }
  function pages.Set(page, count)
    Kit.Shown(pages.previous, count > 1)
    Kit.Shown(pages.next, count > 1)
    Kit.Enabled(pages.previous, page > 1)
    Kit.Enabled(pages.next, page < count)
    pages.count:SetText(count > 1 and page .. " / " .. count or "")
  end
  return pages
end

-- A value on a button and, once touched, the list it is chosen from. The list lies
-- over view, the whole page: a touch beside it closes it. List() returns the ids,
-- Describe(id) a name and a detail, choose(id) takes the one touched.
function Kit.Dropdown(view, parent, x, y, width, List, Describe, choose)
  local LINE, LINES, EDGE = 32, 8, 8
  if Mobile() then LINE, LINES = 40, 7 end
  local drop, page, value = { rows = {} }, 1, nil
  local cover = Plain(view, 0, 0, Kit.WIDTH, Kit.HEIGHT)
  cover:SetFrameStrata("DIALOG")
  cover:SetScript("OnClick", function() drop.Close() end)
  drop.button = Labelled(parent, x, y, width, 26, "", function()
    local ids = List()
    if not ids[1] then return end
    page = 1
    for index, id in ipairs(ids) do if id == value then page = math.ceil(index / LINES) end end
    cover:Show()
    drop.Refresh(value)
  end, SIDE)
  -- The arrow keeps its place on the right, and the name stays in the middle.
  drop.button.label = Kit.Letters(drop.button, 32, (12 - drop.button:GetHeight()) / 2, width - 64, 12, "CENTER")
  local arrow = drop.button:CreateTexture(nil, "ARTWORK")
  drop.arrow = arrow
  arrow:SetPoint("RIGHT", drop.button, "RIGHT", -8, 0)
  arrow:SetWidth(16)
  arrow:SetHeight(16)
  Skin.Apply(arrow, "ArrowDown")

  local wide = parent:GetWidth() - 2 * x
  local menu = CreateFrame("Frame", nil, cover)
  menu:SetPoint("TOPLEFT", drop.button, "BOTTOMLEFT", 0, -4)
  menu:SetWidth(wide)
  menu:SetHeight(1)
  menu:EnableMouse(true)
  Skin.Box(menu, "Panel", Skin.PANEL)
  for index = 1, LINES do
    local row = Kit.Row(menu, index, EDGE, -EDGE - (index - 1) * LINE, wide - 2 * EDGE, LINE, function(self)
      drop.Close()
      choose(self.id)
    end)
    row.label = Kit.Middle(row, 8, -LINE / 2, "LEFT")
    row.detail = Kit.Middle(row, wide - 2 * EDGE - 8, -LINE / 2, "RIGHT", GREY, "GameFontHighlightSmall")
    drop.rows[index] = row
  end
  drop.pages = Kit.Pages(menu, -EDGE - LINES * LINE - 8, function(step) page = page + step end)
  drop.menu = menu
  cover:Hide()

  -- Down when closed, up when open.
  local function Point(open)
    Skin.Apply(arrow, open and "ArrowUp" or "ArrowDown")
  end

  function drop.Close()
    cover:Hide()
    Point(false)
  end
  -- id: the value to show, nil for none.
  function drop.Refresh(id)
    value = id
    Kit.Label(drop.button, id and (Describe(id)) or L("TITLE"))
    Point(cover:IsShown())
    if not cover:IsShown() then return end
    local ids = List()
    local count = math.max(1, math.ceil(#ids / LINES))
    page = math.min(page, count)
    for index, row in ipairs(drop.rows) do
      row.id = ids[(page - 1) * LINES + index]
      Kit.Shown(row, row.id ~= nil)
      if row.id then
        local name, detail = Describe(row.id)
        row.label:SetText(name)
        row.detail:SetText(detail)
        row.Mark(row.id == value and "Selected" or "Normal")
      end
    end
    drop.pages.Set(page, count)
    menu:SetHeight(2 * EDGE + (count > 1 and LINES * LINE + 8 + 30 or #ids * LINE))   -- 30: the buttons
  end
  return drop
end

-- A countdown: 522 -> "8:42".
function Kit.Clock(seconds)
  seconds = math.ceil(seconds)
  local minutes = math.floor(seconds / 60)
  if minutes < 60 then return string.format("%d:%02d", minutes, seconds % 60) end
  return string.format("%d:%02d:%02d", math.floor(minutes / 60), minutes % 60, seconds % 60)
end

-- A time, in its two largest units: "1d 10h", "3h 05min" or "12 min".
function Kit.Span(seconds)
  local minutes = math.ceil(seconds / 60)
  local hours = math.floor(minutes / 60)
  if hours >= 24 then return string.format(L("DAYS_HOURS"), math.floor(hours / 24), hours % 24) end
  if hours > 0 then return string.format(L("HOURS_MINUTES"), hours, minutes % 60) end
  return string.format(L("MINUTES"), minutes)
end

-- "Feast: 18h 20min" with its picture, or nil without a feast. settlement: as Market.State gives it.
function Kit.Party(settlement)
  local left = UH.Party.Left(settlement)
  return left and Skin.TextIcon(Kit.ICONS.tavern) .. " " .. string.format(L("PARTY_LEFT"), Kit.Span(left)) or nil
end

-- The name of a settlement in the player's language (data/town_names.lua), else its own.
function Kit.Town(town)
  local names = UH.TownNames[UH.Language()]
  return names and names[town.name] or town.name
end

-- The place of a settlement or of a zone, in the player's language.
function Kit.Place(id)
  local core = UH.Core()
  local town, zone = UH.World.settlements[id], UH.World.zones[id]
  local map = (town or zone).map
  local where = core and core.ZoneName(map, UH.Language()) or map
  return town and Kit.Town(town) or where, where
end

-- Where a transport goes: the settlement, after the workshop or forge there if it is one.
function Kit.Destination(to)
  local town, business = UH.Trade.Where(to)
  if not UH.World.settlements[town] then return "-" end
  return (business and UH.L(business) .. " - " or "") .. (Kit.Place(town))
end

-- Why something was refused.
function Kit.Reason(reason)
  local key = "WHY_" .. tostring(reason)
  local text = UH.L(key)
  return text ~= key and text or UH.L("WHY_invalid")
end

-- Crowns that stand out, one in a panel at most: in gold letters beside a large crown, on a golden
-- light. 120 high with two lines that explain them, or with short 56 high and a few words on
-- the right of their name.
local LOSS = { 1, 0.45, 0.4 }
-- high: another height than 120, what it says stays in the middle.
function Kit.Total(parent, x, y, width, short, high)
  local down = short and 0 or ((high or 120) - 120) / 2
  local size, tall
  high, size, tall = short and 56 or high or 120, short and 40 or 56, short and 22 or 28
  local total = Kit.View(parent, x, y, width, high)
  local edge = short and 12 or 16
  local left, right = edge + size + edge, width - edge - Kit.OVER
  Kit.Tint(total, width, high)("RowWarm")
  Skin.Icon(total, "Crowns", edge, -(high - size) / 2, size)
  local label = Kit.Middle(total, left, short and -14 or -20 - down, "LEFT", Kit.IVORY)
  total.title = Kit.Letters(total, left, short and -26 or -34 - down, right - left, tall, "LEFT")
  local lines = {}
  for index = 1, short and 1 or 2 do
    local line = short and -14 or -82 - down - (index - 1) * 18
    lines[index] = { name = Kit.Middle(total, left, line, "LEFT", Kit.IVORY), value = Kit.Middle(total, right, line, "RIGHT", short and Kit.IVORY) }
  end
  -- value: a number, without the icon the crown stands for; nil when it is not known. loss: in
  -- red, text says that it is one.
  function total.Set(text, value, loss)
    label:SetText(text)
    total.title:SetText(value and value .. " CR" or "-")
    local color = loss and LOSS or Kit.WHITE
    for _, letter in ipairs(total.title.letters) do letter:SetVertexColor(color[1], color[2], color[3]) end
  end
  function total.Explain(index, text, value, color)
    lines[index].name:SetText(text)
    lines[index].value:SetText(value)
    if color or not short then Kit.Color(lines[index].value, color or Kit.WHITE) end
  end
  return total
end

-- A quantity and its result before confirming, for every sale, deposit or
-- withdrawal, over the whole width of parent. chooser.Start(job) shows it, job being:
--   Quote(quantity) -> quote with its quantity, or nil and why
--   action: the key of what the button does, written with the quantity
--   Title(quantity as a text, quote or nil), Result(quote) -> texts; Result may be nil
--   sale: the quote pays the character, net after its tax: it stands out, instead of Result
--   Confirm(quote) -> quote, or nil and why
--   Done(quote) -> text
--   first, least, most: the quantity it starts with, else the most, and its bounds; times: how
--     many times larger the steps of the buttons are
-- On a phone it is a sheet over the whole window, darkened: its buttons are large, and a touch
-- beside it gives up, as for a list to choose from.
local SHEET, SHEET_HIGH = 600, 282
local function Sheet(parent)
  local cover = Plain(parent, 0, 0, 1, 1)
  cover:ClearAllPoints()
  cover:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
  cover:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
  cover:SetFrameStrata("DIALOG")
  local shade = cover:CreateTexture(nil, "BACKGROUND")
  shade:SetAllPoints(cover)
  shade:SetTexture("Interface\\Buttons\\WHITE8X8")
  shade:SetVertexColor(0, 0, 0, 0.65)
  local box = CreateFrame("Frame", nil, cover)
  box:SetPoint("CENTER", cover, "CENTER", 0, 0)
  box:SetWidth(SHEET)
  box:SetHeight(SHEET_HIGH)
  box:EnableMouse(true)
  Skin.Box(box, "Panel", Skin.PANEL)
  cover.box = box
  return cover
end
function Kit.Chooser(parent, y)
  local mobile = Mobile()
  local width = mobile and SHEET or parent:GetWidth()
  local panel = mobile and Sheet(parent) or Kit.View(parent, 0, y, width, 146)
  local box = mobile and panel.box or panel   -- what all of it is drawn on
  local chooser = { panel = panel }
  local job, quantity, quote
  local least, most, times, steps = 1, UH.Settings.ledger.maxUnits, 1, {}
  local large = mobile and "GameFontNormalLarge" or nil
  panel.title = Kit.Middle(box, width / 2, mobile and -24 or -10, "CENTER", GOLD, large)

  local function Ask(value)
    quantity = value
    Window.note = nil
    Window.Refresh()
  end
  function chooser.Stop() job, quantity, quote = nil, nil, nil end
  local function Leave()
    chooser.Stop()
    Window.Refresh()
  end
  if mobile then panel:SetScript("OnClick", Leave) end
  -- Five buttons in the middle, Max between the minus and the plus.
  local wide, gap, top, high = 84, 8, -24, 30
  if mobile then wide, top, high = (SHEET - 24 - 4 * 8) / 5, -44, 46 end
  local left = (width - 5 * wide - 4 * gap) / 2
  for index, step in ipairs(STEPS) do
    steps[index] = Kit.Button(box, left + (index - (index > 2 and 0 or 1)) * (wide + gap), top, wide, "", function()
      if quote then Ask(math.max(least, quote.quantity + step * times)) end
    end, false, high, large)
  end
  Kit.Button(box, left + 2 * (wide + gap), top, wide, L("MAX"), function() Ask(most) end, false, high, large)
  -- While it slides, only the chooser is written again.
  panel.slider = Kit.Slider(box, left, mobile and -110 or -62, 5 * wide + 4 * gap, function(value)
    quantity = value
    Window.note = nil
    chooser.Refresh(true)
  end)
  local function Confirm()
    if not quote then return end
    local current = job
    local done, reason = current.Confirm(quote)
    if done then
      chooser.Stop()
      Window.Say(current.Done(done))
    else
      Window.note = Kit.Reason(reason)
      UH.Sound.Play("refuse")
    end
    Window.Refresh()
  end
  -- The end of a choice: a sentence and two buttons 8 apart. Each one is made at its place.
  local function End(sentence, first, top, wide, high)
    local view = Kit.View(box, 0, 0, width, box:GetHeight())
    view.result = Kit.Middle(view, width / 2, sentence, "CENTER")
    Kit.Button(view, first, top, wide, L("CANCEL"), Leave, false, high, large)
    view.confirm = Kit.Button(view, first + wide + 8, top, wide, "", Confirm, true, high, large)
    return view
  end
  local plain, sale
  if mobile then
    -- Down the sheet: 44, the buttons of 46, 20, the slider of 20, 20, what it brings in 56 or a
    -- sentence, 16, the two buttons of 48, 12: 282.
    local half = (SHEET - 24 - 8) / 2
    plain, sale = End(-178, 12, -222, half, 48), End(-120, 12, -222, half, 48)
    sale.total = Kit.Total(sale, 12, -150, SHEET - 24, true)
  else
    plain = End(-97, width / 2 - 204, -112, 200, 34)
    -- A sale: 82, 8, what it brings, 56 high, 16, then the buttons in what is left, in its middle:
    -- 90 + (56 - 34) / 2 = 101. A refusal takes the place of the slider.
    local band = width > 500 and 264 or 250   -- leaves 87 for a button beside the list of the businesses
    sale = End(-72, 12 + band + 16, -101, (width - 24 - band - 16 - 8) / 2, 34)
    sale.total = Kit.Total(sale, 12, -90, band, true)
  end

  function chooser.Start(new)
    job = new
    least, most, times = new.least or 1, new.most or UH.Settings.ledger.maxUnits, new.times or 1
    for index, step in ipairs(STEPS) do Kit.Label(steps[index], (step > 0 and "+" or "") .. Kit.Whole(step * times)) end
    Ask(new.first or most)
  end
  function chooser.Refresh(allowed)
    Kit.Shown(panel, job ~= nil and allowed)
    quote = nil
    if not job or not allowed then return end
    local reason
    quote, reason = job.Quote(quantity)
    local amount = quote and Kit.Whole(quote.quantity) or "0"
    panel.title:SetText(job.Title(amount, quote))
    local view = job.sale and sale or plain
    Kit.Shown(plain, view == plain)
    Kit.Shown(sale, view == sale)
    panel.confirm = view.confirm
    Kit.Label(view.confirm, L(job.action) .. " " .. amount)
    Kit.Enabled(view.confirm, quote ~= nil)
    view.result:SetText(not quote and Kit.Reason(reason) or job.Result and job.Result(quote) or "")
    Kit.Color(view.result, quote and WHITE or RED)
    if job.sale then
      sale.total.Set(L("HEAD_GET"), quote and Kit.Whole(quote.net))
      sale.total.Explain(1, "", quote and string.format(L("DEPOSIT_TAX"), Kit.Whole(quote.tax)) or "")
    end
    local largest = job.Quote(most)
    Kit.Shown(panel.slider, largest)
    if largest then panel.slider.Set(least, largest.quantity, quote and quote.quantity or quantity) end
  end
  panel:Hide()
  return chooser
end

-- Window ----------------------------------------------------------------------------

-- page: { key, label, icon, Build(view), Open(target), Refresh() }, in the order of
-- the tabs. Alert() is true when something there needs the player. Hidden() is true while
-- the page has no tab: only the last one, so that no hole is left. aside: never a tab, a
-- button of the window opens it. Reset() runs when
-- the window opens, whatever the tab, before Build the first time.
function Window.Page(page)
  Window.pages[#Window.pages + 1] = page
  Window.pages[page.key] = page
end

-- The size of the window on PC, in percent. A phone always fills its screen.
Window.SIZES = { least = 70, most = 150, step = 5 }
local DEFAULT_SIZE = 130
-- All but what is above the top buttons, at both ends: what must stay on the screen.
local CORE = HEIGHT - 56

local function Stepped(size)
  local sizes = Window.SIZES
  return math.max(sizes.least, math.min(sizes.most, math.floor(size / sizes.step + 0.5) * sizes.step))
end

function Window.Sizable() return not Mobile() end

function Window.Size()
  local preferences = UH.Preferences()
  local chosen = preferences and preferences.windowSize
  if type(chosen) ~= "number" or chosen ~= chosen then return DEFAULT_SIZE end
  return Stepped(chosen)
end

-- The size chosen, as far as the screen holds it: all of the window up to the default
-- size; above it the roof and the foot may leave the screen, never the buttons and the
-- pages. The scale is on a parent that draws nothing: on this client the textures and
-- the texts of a scaled frame come out at different sizes.
local function Fit()
  if not host then return end
  local wide, high = UIParent:GetWidth(), UIParent:GetHeight()
  if not wide or not high or wide <= 0 or high <= 0 then return end
  local scale
  if Mobile() then scale = Window.Phone.Scale(frame)
  else
    local size = Window.Size()
    scale = math.min(wide / WIDTH, high / (size > DEFAULT_SIZE and CORE or HEIGHT + GABLE_OVERHANG)) * 0.98
    scale = math.min(scale, size / 100)
  end
  if host.fit == scale then return end
  host.fit = scale
  host:SetScale(scale)
end

-- Where the player left the window. Its bottom left corner: read from the edges, the
-- anchor the client writes after a move does not matter. Saved in the units of the
-- screen, so that another size keeps the place; the frame's edges are in its own.
local function Keep()
  local character, x, y = UH.Character(), frame:GetLeft(), frame:GetBottom()
  local scale = host.fit or 1
  if character and type(x) == "number" and type(y) == "number" then
    character.window = { x = x * scale, y = y * scale }
  end
end

-- Inside 0 to room; a window larger than the screen stands in its middle.
local function Inside(value, room)
  if room < 0 then return room / 2 end
  return math.max(0, math.min(value, room))
end

-- Back to that place, inside the screen even when it is smaller than before; else in
-- the middle. A phone keeps the place it was built with.
local function Place()
  if frame.mobile then return end
  local right, top = UIParent:GetRight(), UIParent:GetTop()
  if not right or not top then return end
  local character = UH.Character()
  local saved = character and character.window
  local scale = host.fit or 1
  frame:ClearAllPoints()
  if type(saved) ~= "table" or type(saved.x) ~= "number" or type(saved.y) ~= "number" then
    -- Lower by half of the gable when the screen holds it too.
    local whole = (HEIGHT + GABLE_OVERHANG) * scale <= top
    frame:SetPoint("CENTER", host, "CENTER", 0, whole and -GABLE_OVERHANG / 2 or 0)
    return
  end
  frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT",
    Inside(saved.x / scale, right / scale - WIDTH), Inside(saved.y / scale, top / scale - HEIGHT))
end

function Window.SetSize(size)
  local preferences = UH.Preferences()
  if not preferences then return end
  size = Stepped(size)
  preferences.windowSize = size ~= DEFAULT_SIZE and size or nil
  Fit()
  if frame and frame:IsShown() then Place() end
end

-- The whole board and the gable above it move the window: the buttons and the pages are
-- on levels above these handles, which have no picture. On this client only a Button
-- inside the moved frame is told of a drag, and a first start and stop give the frame a
-- fresh anchor. The move starts at the press: a drag is only told after 15 pixels.
local function BuildHandles(signWidth)
  local moving, fromX, fromY = false, nil, nil
  local function Start(_, button)
    if moving or button == "RightButton" then return end
    moving = true
    fromX, fromY = frame:GetLeft(), frame:GetBottom()
    frame:SetMovable(true)
    frame:StartMoving()
    frame:StopMovingOrSizing()
    frame:StartMoving()
  end
  local function Stop()
    if not moving then return end
    moving = false
    frame:StopMovingOrSizing()
    local x, y = frame:GetLeft(), frame:GetBottom()
    -- A click is not a move.
    if fromX and x and math.abs(x - fromX) < 0.5 and math.abs(y - fromY) < 0.5 then return end
    Keep()
  end
  local function Handle(x, y, width, height)
    local handle = Plain(frame, x, y, width, height)
    handle:SetFrameLevel(frame:GetFrameLevel() + 1)
    handle:RegisterForDrag("LeftButton")
    handle:SetScript("OnMouseDown", Start)
    handle:SetScript("OnDragStart", Start)
    -- Any of them can be missed.
    handle:SetScript("OnMouseUp", Stop)
    handle:SetScript("OnDragStop", Stop)
    handle:SetScript("OnHide", Stop)
    return handle
  end
  frame.handle = Handle(0, 0, BOARD, HEIGHT)
  frame.roof = Handle((BOARD - signWidth) / 2, GABLE_OVERHANG, signWidth, GABLE_OVERHANG)
end

-- Two signs in turn: the same wear does not come back on each tab.
local TAB_STYLES = { { Normal = "TabNormal", Hover = "TabHover", Disabled = "TabActive" },
  { Normal = "Tab2Normal", Hover = "Tab2Hover", Disabled = "Tab2Active" } }
-- The wood of the other signs is darker, so that the open page stands out. Not their icons.
local TAB_LIGHT = { Normal = 0.7, Hover = 0.9, Disabled = 1 }

local function BuildTab(index, page)
  local tab = Plain(frame, TAB_LEFT, -TAB_TOP - (index - 1) * TAB_STEP, TAB_WIDTH, TAB_HEIGHT)
  tab:SetFrameLevel(frame:GetFrameLevel() + 2)   -- over the post, which the board draws
  tab:SetHitRectInsets(BOARD - TAB_LEFT, 0, 0, 0)
  local style = TAB_STYLES[(index - 1) % 2 + 1]
  local face = Skin.Icon(tab, style.Normal, 0, 0, TAB_WIDTH, TAB_HEIGHT, "BACKGROUND")
  local function Paint(state)
    local light = TAB_LIGHT[state]
    Skin.Apply(face, style[state])
    face:SetVertexColor(light, light, light)
  end
  Touch(tab, Paint, { Normal = "Normal", Hover = "Hover", Disabled = "Disabled" }, function() Window.Open(page.key) end)
  -- Each on its plank, a little closer to the other than the middle: they read as one.
  Skin.Icon(tab, page.icon, TAB_CENTER - 16, -7, 32)
  tab.color, tab.offColor = Kit.IVORY, Kit.HEADING   -- off: the page is open
  tab.label = Kit.Middle(tab, TAB_CENTER, -51, "CENTER")
  Kit.Label(tab, L(page.label))
  if page.Alert then
    -- A badge on the top right corner of the icon: apart from it, it reads as part of the sign.
    tab.alert = Skin.Icon(tab, "Alert", TAB_CENTER + 8, -3, 18, 18, "OVERLAY")
    tab.alert:Hide()
  end
  page.tab = tab
end

-- What the character holds, in one line: the Crowns, then what has a limit, over its gauge.
-- crowns: the width of the first; large and small: the sizes of their pictures; edge: around them.
function Window.Held(bar, width, high, crowns, large, small, edge)
  local held, x, wide = {}, 0, (width - crowns) / (#HELD - 1)
  local mobile = Mobile()
  local tall = mobile and 30 or 18   -- of the line between two of them
  -- "4 000 / 4 000" is 94 wide on a phone. Where it does not hold beside the picture, it goes over the
  -- picture and the gauge, whose middles are on one line: 6, 14, 1, 24, 5 = 50.
  local above = mobile and wide < 2 * edge + small + 4 + 94
  for index, name in ipairs(HELD) do
    local first = name == "Crowns"
    local slot, size = first and crowns or wide, first and large or small
    if index > 1 then Skin.Icon(bar, "ResourceDivider", x - 1, -(high - tall) / 2, 2, tall) end
    local part = Plain(bar, x, 0, slot, high)
    part:EnableMouse(name == "Supplies")
    if name == "Supplies" then Explain(part, UH.Character, name, DescribeSupplies) end
    local below = above and not first
    Skin.Icon(part, name, edge, below and 4 - high / 2 or -(high - size) / 2, size)
    if below then
      held[name] = { text = Kit.Middle(part, slot / 2, 12 - high / 2, "CENTER", Kit.IVORY),
        bar = Kit.Bar(part, edge + size + 4, -high / 2 - 2, slot - size - 4 - 2 * edge, 12) }
    elseif first then
      held[name] = { text = Kit.Middle(part, 2 * edge + size, -high / 2, "LEFT", Kit.IVORY, "GameFontNormalLarge") }
    else   -- a limit: the amount above its gauge
      local left = edge + size + 4
      local long = slot - left - edge
      held[name] = { text = Kit.Middle(part, left + long / 2, 8 - high / 2, "CENTER", Kit.IVORY),
        bar = Kit.Bar(part, left, -high / 2 - 4, long, 12) }
    end
    held[name].text.room = first and slot - 3 * edge - size or slot - 8   -- for Kit.Fit
    x = x + slot
  end
  return held
end

local BuildHouse
local function Build()
  local mobile = Mobile()
  host = CreateFrame("Frame", NAME .. "Host", UIParent)
  host:SetWidth(1)
  host:SetHeight(1)
  host:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  Fit()
  frame = CreateFrame("Frame", NAME, host)
  frame:SetFrameStrata("HIGH")
  frame:EnableMouse(true)
  -- By its cross, Escape or its logo; not when the client hides everything, which leaves it shown.
  frame:SetScript("OnHide", function() if not frame:IsShown() then UH.Sound.Play("page") end end)
  frame.mobile = mobile
  if mobile then Window.Phone.Build(frame, host.fit or 1) else BuildHouse() end
  -- Escape closes the frames named here.
  if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, NAME) end
end

-- The window on PC. That of a phone is in ui/window_mobile.lua.
function BuildHouse()
  frame:SetWidth(WIDTH)
  frame:SetHeight(HEIGHT)
  -- Lower by half of the gable, which stands above the frame.
  frame:SetPoint("CENTER", host, "CENTER", 0, -GABLE_OVERHANG / 2)
  frame.pageX, frame.pageY = MARGIN, -TOP
  local board = Kit.View(frame, 0, 0, BOARD, HEIGHT)
  Skin.Front(board, BOARD, HEIGHT)
  -- The gable of the house with the logo in its ring, and the sign that hangs from its beam.
  local signWidth = 207
  local head = Kit.View(frame, (BOARD - signWidth) / 2, 0, signWidth, 63)
  head:SetFrameLevel(board:GetFrameLevel() + 1)
  local function Centered(name, middle, height, layer)
    local piece = UH.Textures[name]
    local width = height * piece.w / piece.h
    Skin.Icon(head, name, (signWidth - width) / 2, middle + height / 2, width, height, layer)
  end
  Centered("Gable", GABLE_OVERHANG - 31, 62, "BACKGROUND")
  Centered("Emblem", GABLE_OVERHANG - 41, 34)   -- the ring is centered 41 below the ridge
  Centered("Sign", -32, 62, "BORDER")
  Centered("Wordmark", -39, 28)   -- the middle of the dark inset
  -- The version beside the sign, level with the name.
  frame.headVersion = Kit.Middle(board, (BOARD + signWidth) / 2 + 8, -39, "LEFT", GREY, "GameFontHighlightSmall")
  frame.headVersion:SetText("v" .. UH.version)
  -- The refugees with the character, on the other side.
  frame.refugees = Kit.Middle(board, (BOARD - signWidth) / 2 - 8, -39, "RIGHT", Kit.IVORY)
  local size = 28
  local close = Plain(frame, BOARD - MARGIN - size, -28, size, size)
  local cross = Skin.Icon(close, CLOSE.Normal, 0, 0, size)
  Touch(close, function(name) Skin.Apply(cross, name) end, CLOSE, function() frame:Hide() end)
  close:SetFrameLevel(frame:GetFrameLevel() + 2)   -- over the handle of the board
  frame.close = close
  -- The settings, the guide, the state of the network, the players online and the journal, from
  -- the cross to the left. The picture is brighter under the mouse.
  local small, left = 28, BOARD - MARGIN - size
  local function Corner(icon, click)
    left = left - small - 8
    local button = Plain(frame, left, -42 + small / 2, small, small)
    button:SetHitRectInsets(-4, -4, -4, -4)   -- easier to touch
    local picture = Skin.Icon(button, icon, 0, 0, small)
    local function Light(light) picture:SetVertexColor(light, light, light) end
    Light(0.85)
    Touch(button, Light, { Normal = 0.85, Hover = 1, Pressed = 0.65 }, click)
    button:SetFrameLevel(frame:GetFrameLevel() + 2)
    return button
  end
  frame.gear = Corner("Settings", function() UH.OpenSettings() end)
  frame.manual = Corner("Help", function() if Window.Shown("manual") then Window.Open() else Window.Open("manual") end end)
  left = left - small - 8
  frame.network = Window.Drawer.Cloud(frame, left, -42 + small / 2, small)
  frame.network:SetFrameLevel(frame:GetFrameLevel() + 2)
  frame.online = Corner("Online", function() if Window.Shown("online") then Window.Open() else Window.Open("online") end end)
  frame.journal = Corner("Journal", function() if Window.Shown("journal") then Window.Open() else Window.Open("journal") end end)
  Window.Drawer.Handle(frame)
  BuildHandles(signWidth)

  local bar = Kit.View(frame, MARGIN, -63, INNER, 56)
  Skin.Box(bar, "Panel", Skin.PANEL)
  -- The Crowns: 8, a picture of 44, 8, 1 234 567 CR in 106 and 6. The others share the rest,
  -- less 4: the last one ends 12 from the edge.
  frame.held = Window.Held(bar, INNER - 4, 56, 172, 44, 24, 8)
  Kit.Line(frame, 16, -121, BOARD - 32)

  -- What was just done. On the board, whose background covers the texts of the frame.
  -- Both on the middle line between the foot of the pages and the stone.
  local footer = -(TOP + Kit.HEIGHT + HEIGHT - Skin.WALL) / 2
  frame.message = Kit.Middle(board, BOARD / 2, footer, "CENTER", GOLD)
  -- 4 past the edge of the panels: clear of the brace of the post.
  frame.version = Kit.Middle(board, MARGIN + 4, footer, "LEFT", GREY, "GameFontHighlightSmall")
  frame.version:SetText("v" .. UH.version)
  local tabs = 0
  for _, page in ipairs(Window.pages) do
    if not page.aside then
      tabs = tabs + 1
      BuildTab(tabs, page)
    end
  end
end

-- In the window and in the chat.
function Window.Say(text)
  Window.note = text
  Window.Chat(text)
end

function Window.Chat(text)
  DEFAULT_CHAT_FRAME:AddMessage("|cffffffffUnreal |cfff5ae0aHomefront|r: " .. text)
end

-- key: that page in particular.
function Window.Shown(key)
  return frame ~= nil and frame:IsShown() and (key == nil or key == shown) and true or false
end

function Window.Close()
  if frame then frame:Hide() end
end

-- The house of the player's faction, which may be known only after the window opened.
local function Side()
  local core = UH.Core()
  Skin.Side(core and core.Faction())
end

function Window.Refresh()
  if not Window.Shown() then return end
  Side()
  -- The page open has nothing left to show.
  if Window.pages[shown].Hidden and Window.pages[shown].Hidden() then
    local note = Window.note
    Window.Open("home")
    Window.note = note
  end
  for _, page in ipairs(Window.pages) do
    if page.view then Kit.Shown(page.view, page.key == shown) end
    if page.tab then
      Kit.Enabled(page.tab, page.key ~= shown)
      if page.Hidden then Kit.Shown(page.tab, not page.Hidden()) end
      if page.Alert then Kit.Shown(page.tab.alert, page.Alert()) end
    end
  end
  if frame.mobile then Window.Phone.Stack() end
  Window.pages[shown].Refresh()
  for name, held in pairs(frame.held) do
    local amount, limit = UH.Purse.Get(name)
    local text = amount and Kit.Whole(amount) or "-"
    if name == "Crowns" then
      if amount then text = string.format(UH.L("CROWNS_HELD", true), text) end
    else
      if amount and limit then text = text .. " / " .. Kit.Whole(limit) end
      Kit.Level(held.bar, amount and limit and amount / limit or 0)
    end
    held.text:SetText(text)
    Kit.Fit(held.text)
  end
  frame.refugees:SetText(Window.Refugees() or "")
  Window.Drawer.Refresh()
  frame.message:SetText(Window.note or not UH.Connected() and UH.L("GATHER_channel") or UH.Version.Notice() or UH.Companion.Notice() or "")
  -- A long message takes the whole line.
  local taken = (frame.message:GetStringWidth() or 0) + 2 * (frame.version:GetStringWidth() or 0) + 20
  Kit.Shown(frame.version, frame.mobile or taken <= INNER)
  Kit.Color(frame.version, UH.Version.newest and RED or GREY)
  Kit.Color(frame.headVersion, UH.Version.newest and RED or GREY)
end

-- key: nil for the first page, that of the first steps while none is done. target: what
-- the page must show first; its own choice when nil.
function Window.Open(key, target)
  local opening = not Window.Shown()
  Side()
  if not frame then Build() end
  shown = key or UH.Guide.Step() == 1 and "start" or "home"
  Window.note = nil
  Fit()
  frame:Show()
  if not opening then UH.Sound.Page() end
  if opening then
    UH.Sound.Play("page")
    UH.Connect()
    if frame.mobile then Window.Phone.HoldScreen() end
    Place()   -- once shown: a hidden frame does not always take its place
    Window.Drawer.Lift()
    for _, one in ipairs(Window.pages) do if one.Reset then one.Reset() end end
  end
  local page = Window.pages[shown]
  -- Each page is made the first time it is opened.
  if not page.view then
    page.view = Kit.View(frame, frame.pageX, frame.pageY, Kit.WIDTH, Kit.HEIGHT)
    page.view:SetFrameLevel(frame:GetFrameLevel() + 2)   -- its buttons over the handle
    page.Build(page.view)
  end
  page.Open(target)
  Kit.turn = Kit.turn + 1
  Window.Refresh()
end

function Window.Toggle()
  if Window.Shown() then frame:Hide() else Window.Open() end
end
