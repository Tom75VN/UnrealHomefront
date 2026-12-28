local UH = UnrealHomefront
local L, Skin, Window, News = UH.L, UH.Skin, UH.Window, UH.News
local Kit = Window.Kit

-- The drawer opened by the handle at the bottom of the window, as Warfront's: whether the
-- news of the other players arrive. It slides out under the window, or on a phone, whose
-- window fills the screen, up over the foot of the page, from a line of the menu
-- (ui/window_mobile.lua). A cloud tells the same by its color alone.
local Drawer = {}
Window.Drawer = Drawer

local MEDIA = "Interface\\AddOns\\unrealHomefront\\media\\"
local OPENING, CLOSING = MEDIA .. "Sounds\\LeftGlueScreenPopUpShort.wav", MEDIA .. "Sounds\\LeftGlueScreenPopDownShort.wav"
local HEIGHT, SPLIT = 100, 400
local SECONDS = 0.6         -- as long as the sounds
local HANDLE_WIDTH, HANDLE_HEIGHT = 54, 20   -- under the message line, above the title of the drawer
local GET = 220             -- the button of the companion
local SMALL = "GameFontHighlightSmall"
local BAR, TALL, FLOOR = 2, 14, 512   -- the chart: width of a second, height, and bytes that fill it at least
local BLUE, YELLOW = { 0.25, 0.55, 1 }, { 1, 0.82, 0 }

local frame, handle, cloud, clip, scroll, panel, mover
local lines = {}
local position, target, from, startedAt, length = 0, 0, 0, 0, 0   -- position: 0 closed, 1 open

-- Two low rebounds, never past the end: a gap would open beside the window.
local REBOUND = 0.3
local FALL = 1 / (1 + 2 * REBOUND + 2 * REBOUND * REBOUND)
local function Ease(share)
  if share >= 1 then return 1 end
  local t = share / FALL
  if t < 1 then return math.sin(t * math.pi / 2) * 0.35 + t * t * 0.65 end
  t = t - 1
  local height = REBOUND * REBOUND
  for _, span in ipairs({ 2 * REBOUND, 2 * REBOUND * REBOUND }) do
    if t < span then return 1 - height * math.sin(t / span * math.pi) end
    t, height = t - span, height * height
  end
  return 1
end

-- The panel moves inside its clip: a scroll offset is limited by the client.
local function Slide()
  Kit.Shown(clip, position > 0 or target > 0)
  panel:ClearAllPoints()
  panel:SetPoint("TOPLEFT", scroll, "TOPLEFT", 0, (frame.mobile and -1 or 1) * HEIGHT * (1 - position))
end

local function Step()
  local share = (GetTime() - startedAt) / length
  position = from + (target - from) * Ease(share)
  if share >= 1 then
    position = target
    mover:SetScript("OnUpdate", nil)
  end
  Slide()
end

-- Pieces ----------------------------------------------------------------------------

-- One line: a dot or a picture, what it is, then its value.
local function Line(x, y, key, icon)
  local line = {}
  if icon then
    line.icon = Skin.Icon(panel, icon, x + 20, y + 8, 16)
  else
    line.icon = Skin.Icon(panel, nil, x + 20, y + 8, 16)
    line.icon:SetTexture(MEDIA .. "dot")
  end
  line.label = Kit.Middle(panel, x + 52, y, "LEFT", Kit.IVORY, SMALL)
  line.label:SetText(L(key))
  line.value = Kit.Write(panel, SMALL)
  line.value:SetPoint("LEFT", line.label, "RIGHT", 4, 0)
  line.value:SetJustifyH("LEFT")
  function line.Set(text, color, dot)
    if line.text ~= text then
      line.text = text
      line.value:SetText(text)
    end
    if line.color ~= color then
      line.color = color
      Kit.Color(line.value, color)
    end
    if dot and line.dot ~= dot then
      line.dot = dot
      line.icon:SetVertexColor(dot[1], dot[2], dot[3])
    end
  end
  return line
end

local function DescribeNews()
  Kit.Tip(L("NEWS_GREEN"), Kit.GREEN)
  Kit.Tip(string.format(L("NEWS_ORANGE"), News.RECENT / 60), Kit.ORANGE)
  Kit.Tip(string.format(L("NEWS_RED"), 2 * News.RECENT / 60), Kit.RED)
end

local chart
-- The mean of the last minute, in thousands of bits a second.
local function Rate(bytes)
  local total = 0
  for place = 1, News.WINDOW do total = total + (bytes[place] or 0) end
  return string.format("%.3f", total * 8 / 1000 / News.WINDOW)
end

local function DescribePlayers()
  Kit.Tip(string.format(L("NEWS_PLAYERS_HINT"), News.RECENT / 60), Kit.WHITE)
  Kit.Tip(string.format(L("NEWS_BLUE"), Rate(chart.received)), { 0.4, 0.65, 1 })
  Kit.Tip(string.format(L("NEWS_YELLOW"), Rate(chart.sent)), YELLOW)
end

local function DescribeCompanion(state)
  Kit.Tip(L("COMPANION_HINT"), Kit.WHITE)
  if state == "missing" then Kit.Tip(L("COMPANION_RESTART"), Kit.IVORY) end
  if state == "installed" and UH.Companion.Due() then Kit.Tip(L("APP_NOTICE"), Kit.ORANGE) end
end

local function Always() return true end

local function BuildChart(x, y)
  chart = Kit.View(panel, x, y, News.WINDOW * BAR, TALL)
  chart.received, chart.sent, chart.heard, chart.told = {}, {}, {}, {}
  local function Bar(color)
    local bar = chart:CreateTexture(nil, "ARTWORK")
    bar:SetTexture("Interface\\Buttons\\WHITE8X8")
    bar:SetVertexColor(color[1], color[2], color[3], 0.9)
    bar:SetWidth(BAR)
    bar:Hide()
    bar.tall, bar.bottom = 0, 0
    return bar
  end
  local back = Skin.Icon(chart, nil, 0, 0, News.WINDOW * BAR, TALL, "BACKGROUND")
  back:SetTexture("Interface\\Buttons\\WHITE8X8")
  back:SetVertexColor(1, 1, 1, 0.06)
  for place = 1, News.WINDOW do chart.heard[place], chart.told[place] = Bar(BLUE), Bar(YELLOW) end
end

-- Redrawn only when it changes.
local function SetBar(bar, place, bottom, tall)
  if bar.tall == tall and (tall == 0 or bar.bottom == bottom) then return end
  bar.tall, bar.bottom = tall, bottom
  Kit.Shown(bar, tall > 0)
  if tall == 0 then return end
  bar:ClearAllPoints()
  bar:SetPoint("BOTTOMLEFT", chart, "BOTTOMLEFT", (place - 1) * BAR, bottom)
  bar:SetHeight(tall)
end

local function Tall(bytes, most)
  return bytes > 0 and math.max(1, math.floor(bytes / most * TALL + 0.5)) or 0
end

local function RefreshChart(now)
  local most = math.max(FLOOR, News.Fill(chart.received, chart.sent, now))
  for place = 1, News.WINDOW do
    local low = Tall(chart.received[place], most)
    SetBar(chart.heard[place], place, 0, low)
    SetBar(chart.told[place], place, low, math.min(TALL - low, Tall(chart.sent[place], most)))
  end
end

local function Build()
  local WIDTH = Kit.WIDTH
  clip = CreateFrame("ScrollFrame", "UnrealHomefrontDrawer", frame)
  clip:SetWidth(WIDTH)
  clip:SetHeight(HEIGHT)
  -- On a phone it covers the page; else it slides from under the window.
  clip:SetFrameLevel((frame:GetFrameLevel() or 0) + (frame.mobile and 50 or 2))
  if frame.mobile then clip:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", frame.pageX, frame.pageY - Kit.HEIGHT)
  else clip:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 24, 0) end
  scroll = CreateFrame("Frame", nil, clip)
  scroll:SetWidth(WIDTH)
  scroll:SetHeight(HEIGHT)
  clip:SetScrollChild(scroll)
  panel = Kit.Panel(scroll, 0, 0, WIDTH, HEIGHT, nil, L("NEWS"))
  panel:EnableMouse(true)
  mover = CreateFrame("Frame", nil, frame)

  lines.news = Line(0, -48, "NEWS_LAST")
  lines.part = Line(0, -66, "NEWS_PART")
  lines.players = Line(0, -84, "NEWS_PLAYERS", "Population")
  lines.players.label:SetText(string.format(L("NEWS_PLAYERS"), News.RECENT / 60))
  BuildChart(SPLIT - 16 - News.WINDOW * BAR, -84 + TALL / 2)
  Skin.Icon(panel, "ResourceDivider", SPLIT, -42, 2, 50)
  lines.towns = Line(SPLIT, -48, "NEWS_TOWNS", "Sync")
  lines.version = Line(SPLIT, -66, "NEWS_VERSION")
  lines.version.check = Skin.Icon(panel, "Check", SPLIT + 20, -58, 16)   -- in place of the dot when up to date
  lines.companion = Line(SPLIT, -84, "COMPANION")
  -- In the head: no line of the panel is high enough for a button.
  lines.companion.get = Kit.Button(panel, WIDTH - 12 - GET, -5, GET, L("COMPANION_GET"), function()
    UH.Web.GetCompanion()
    Window.Say(L(UH.Companion.Due() and "APP_THEN" or "COMPANION_OPENED"))
    Window.Refresh()
  end, false, 26)

  Kit.Explain(Kit.Link(panel, 12, -39, SPLIT - 24, 18), Always, "NEWS", DescribeNews)
  Kit.Explain(Kit.Link(panel, 12, -75, SPLIT - 24, 18), Always, "NEWS_PLAYERS_TITLE", DescribePlayers)
  Kit.Explain(Kit.Link(panel, SPLIT + 12, -75, WIDTH - SPLIT - 24, 18), UH.Web.CompanionState, "COMPANION_TITLE", DescribeCompanion)
end

-- Why the character does not take part, or nil when it does.
local function Refusal()
  if UH.Connected() then return nil end
  local core, level = UH.Core(), UnitLevel("player")
  local least = core and core.Rules.minLevel
  if least and type(level) == "number" and level > 0 and level < least then return string.format(L("NEWS_LEVEL"), least) end
  return L("NEWS_CONNECTING")
end

-- From red through orange to green, in steps: a color is a table that never changes.
local STEPS, SHADES = 30, {}
for step = 0, STEPS do
  local share = step / STEPS
  local low, high = Kit.RED, Kit.ORANGE
  if share > 0.5 then low, high, share = Kit.ORANGE, Kit.GREEN, share - 0.5 end
  local shade = {}
  for part = 1, 3 do shade[part] = low[part] + (high[part] - low[part]) * share * 2 end
  SHADES[step] = shade
end

-- The latest news: its age and its color.
local function Latest(now)
  local health, age = News.Health(now)
  local shade = SHADES[math.floor(health * STEPS + 0.5)]
  if not age then return L("NEWS_NONE"), shade end
  local minutes = math.floor(age / 60)
  return minutes < 1 and L("NEWS_NOW") or string.format(L("NEWS_AGO"), minutes), shade
end

-- What the cloud tells, and its color.
local function Health(now)
  local refusal = Refusal()
  if refusal then return L("NEWS_PART") .. " " .. refusal, SHADES[0] end
  local text, shade = Latest(now)
  return L("NEWS_LAST") .. " " .. text, shade
end

-- A pale copy of the picture Sync takes the color: tinted after SetDesaturated, that one is
-- almost black in the game. From orange down, a dot hides its check.
local function PaintCloud(shade)
  if cloud.shade == shade then return end
  cloud.shade = shade
  cloud.picture:SetVertexColor(shade[1], shade[2], shade[3])
  cloud.dot:SetVertexColor(shade[1], shade[2], shade[3])
  Kit.Shown(cloud.dot, shade[1] == 1)
end

-- With the window. It opens nothing: under the mouse, or touched, it says why its color.
function Drawer.Cloud(window, x, y, size)
  cloud = Kit.Link(window, x, y, size, size)
  cloud:SetHitRectInsets(-4, -4, -4, -4)   -- easier to touch
  cloud.picture = Skin.Icon(cloud, nil, 0, 0, size)
  cloud.picture:SetTexture(MEDIA .. "cloud")
  cloud.dot = Skin.Icon(cloud, nil, size * 0.483, -size * 0.444, size / 2, size / 2, "OVERLAY")   -- on the check of the picture
  cloud.dot:SetTexture(MEDIA .. "dot")
  Kit.Explain(cloud, function() return true end, "NEWS", function() Kit.Tip(Health(GetTime())) end)
  return cloud
end

-- The arrow points where a click moves the drawer.
local function PointArrow()
  if handle then Skin.Apply(handle.arrow, target == 0 and "ArrowDown" or "ArrowUp") end
end

-- With the window. button: what opens the drawer on a phone, a line of the menu.
function Drawer.Handle(window, button)
  frame, window.pull = window, button
  if button then return end
  handle = Kit.Button(frame, 0, 0, HANDLE_WIDTH, "", function() Drawer.Toggle() end, false, HANDLE_HEIGHT)
  handle:ClearAllPoints()
  handle:SetPoint("BOTTOM", frame, "BOTTOMLEFT", 24 + Kit.WIDTH / 2, 0)
  handle:SetFrameLevel((frame:GetFrameLevel() or 0) + 12)   -- above the drawer
  handle:SetHitRectInsets(-3, -3, -3, 0)   -- easier to touch
  handle.arrow = Skin.Icon(handle, nil, (HANDLE_WIDTH - 16) / 2, -2, 16)
  PointArrow()
  frame.pull = handle
  local enter, leave = handle:GetScript("OnEnter"), handle:GetScript("OnLeave")
  handle:SetScript("OnEnter", function()
    enter()
    GameTooltip:SetOwner(handle, "ANCHOR_TOP")
    GameTooltip:SetText(L("NEWS"), Kit.GOLD[1], Kit.GOLD[2], Kit.GOLD[3])
    GameTooltip:Show()
  end)
  local function Leave()
    leave()
    GameTooltip:Hide()
  end
  handle:SetScript("OnLeave", Leave)
  handle:SetScript("OnHide", function() if handle.over then Leave() end end)
end

-- From Window.Refresh, once a second while the window is open.
function Drawer.Refresh()
  local now = GetTime()
  PaintCloud(select(2, Health(now)))
  if not clip or position == 0 and target == 0 then return end
  local refusal, latest, shade = Refusal(), Latest(now)
  lines.news.Set(latest, shade, shade)
  local color = refusal and Kit.RED or Kit.GREEN
  lines.part.Set(refusal or L("NEWS_YES"), color, color)
  local players = News.Players(now)
  lines.players.Set(Kit.Whole(players), players > 0 and Kit.GREEN or Kit.GREY)
  RefreshChart(now)
  local behind = UH.Network.Behind()
  if behind == nil then lines.towns.Set(L("NEWS_ALONE"), Kit.GREY)
  elseif behind then lines.towns.Set(L("NEWS_UPDATING"), Kit.GOLD)
  else lines.towns.Set(L("NEWS_READY"), Kit.GREEN) end
  local newest = UH.Version.newest
  if newest then lines.version.Set(string.format(L("NEWS_OLD"), UH.version, newest), Kit.RED, Kit.RED)
  else lines.version.Set(string.format(L("NEWS_LATEST"), UH.version), Kit.WHITE) end
  Kit.Shown(lines.version.icon, newest ~= nil)
  Kit.Shown(lines.version.check, newest == nil)
  local companion = UH.Web.CompanionState()
  local missing, old = companion == "missing", companion == "installed" and UH.Companion.Due()
  color = old and Kit.ORANGE or missing and Kit.GREY or Kit.GREEN   -- optional: its absence is no alarm
  lines.companion.Set(L(old and "COMPANION_OLD" or missing and "COMPANION_OFF" or "COMPANION_ON"), color, color)
  for _, piece in ipairs({ "icon", "label", "value" }) do Kit.Shown(lines.companion[piece], companion ~= nil) end
  local get = lines.companion.get
  if get.old ~= old then
    get.old = old
    Kit.Label(get, L(old and "COMPANION_UPDATE" or "COMPANION_GET"))
  end
  Kit.Shown(get, missing or old)
end

-- Raises a window too low for the open drawer, never past the top of the screen.
function Drawer.Lift()
  if not clip or target == 0 or frame.mobile then return end
  local left, bottom, top = frame:GetLeft(), frame:GetBottom(), UIParent:GetTop()
  if not left or not bottom or not top then return end
  local least = math.max(0, math.min(HEIGHT, top - frame:GetHeight()))
  if bottom >= least then return end
  frame:ClearAllPoints()
  frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, least)
end

function Drawer.Toggle()
  if not clip then Build() end
  target = target > 0 and 0 or 1
  PointArrow()
  from, startedAt = position, GetTime()
  length = math.max(0.08, SECONDS * math.abs(target - position))
  Slide()
  Drawer.Lift()
  Drawer.Refresh()
  mover:SetScript("OnUpdate", Step)
  PlaySoundFile(target > 0 and OPENING or CLOSING)
end
