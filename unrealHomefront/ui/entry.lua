local UH = UnrealHomefront
local L, Skin, Window = UH.L, UH.Skin, UH.Window

-- How the window opens without typing /uh: a button while the player stands in a
-- settlement, a mine, a farm or a forest, while an upkeep is late, during a
-- hunting mission outside dungeons, and while refugees are with the character. A phone also has the logo
-- on its screen (ui/hud.lua).
local button

-- Until the player moves it, under the window of what is gathered, or Warfront's capture panel,
-- while one is shown: their height changes, and on a phone they start lower. Else at the top of the
-- screen, as high as the picture of that panel: unrealUI has its experience bar above on a phone.
local TOP, GAP = 24, 8

-- The places of the button and of our window, each moved alone (ui/anchor.lua). With Warfront the
-- panel is its own, and so is its place.
local entry, gathered
local function Alone()
  local core = UH.Core()
  return core ~= nil and core.Warfront() == nil
end
local function BuildPlaces(mobile)
  entry = UH.Anchor({ name = "UnrealHomefrontEnterAnchor", mover = "homefront.button", key = "enter", label = "ANCHOR_BUTTON",
    width = mobile and 168 or 130, height = mobile and 36 or 28, top = TOP,
    above = mobile and 60 or 28 })   -- the medallion stands out by 51 or 19 above the panel
end
local function BuildGathered(mobile)
  gathered = UH.Anchor({ name = "UnrealHomefrontGatheredAnchor", mover = "homefront.gathering", key = "gathered",
    label = "ANCHOR_GATHERED", width = mobile and 286 or 270, height = 100, top = mobile and 78 or 40,
    head = mobile and 51 or 19, Visible = Alone })
end

local function Late()
  local late, first = 0, nil
  for _, own in ipairs(UH.Owner.List()) do
    if own.state == "late" then late, first = late + 1, first or own end
  end
  return late, first
end

-- The text of the button and what it opens; nil for no button.
local function Subject()
  local core = UH.Core()
  if not core or not UH.Character() then return nil end
  local town = UH.Market.Here()
  if town then return (Window.Kit.Place(town)), "prices", town end
  if Late() > 0 then return L("UPKEEP_LATE"), "businesses" end
  local here = UH.Owner.Here()[1]
  if here then return L(here.kind), "businesses", here end
  local hunt = UH.Hunt.Shown()
  if hunt then return string.format(L("HUNT_PROGRESS"), hunt.kills, UH.Settings.hunt.monsters), "prices", hunt.place end
  return nil
end

-- The same with the refugees of the character, who alone are enough for a button.
local function Offered()
  local text, page, target = Subject()
  local count = UH.Refugees.Count()
  if count < 1 then return text, page, target end
  if not text then return Window.Refugees(), "prices", UH.Market.Nearest() end
  return text .. "   " .. Skin.TextIcon("Refugees") .. " " .. count, page, target
end

-- Once after each loading: production has stopped, and what remains to be done.
local reminded = false
local function Remind()
  if reminded or not UH.Network.Now() then return end
  reminded = true
  local late, first = Late()
  if late == 0 then return end
  local days = (first.business.paidUntil - UH.Network.Now()) / 86400 + UH.Settings.business.graceDays
  Window.Say(string.format(L("REMINDER"), late, days))
  UH.Sound.Play("refuse")
end

-- Once for a new character: where the first steps are written.
local function Welcome()
  local character = UH.Character()
  if not character or character.welcomed then return end
  if UH.Guide.Step() == 1 then
    character.welcomed = true
    Window.Say(L("GUIDE_HELLO"))
  end
end

-- What the character owned is remembered, so that a business lost while it was
-- away is said, once. owned["mine:EF"] = paid until.
local function Losses()
  local character, now = UH.Character(), UH.Network.Now()
  if not character or not now then return end
  if type(character.owned) ~= "table" then character.owned = {} end
  local owned, held = character.owned, {}
  for _, own in ipairs(UH.Owner.List()) do
    local key = own.kind .. ":" .. own.place
    owned[key], held[key] = own.business.paidUntil, true
  end
  local grace = UH.Settings.business.graceDays * 86400
  for key, paidUntil in pairs(owned) do
    local _, _, kind, place = string.find(key, "^(%a+):(.+)$")
    -- Given up, here or on another device: nothing to say.
    if not held[key] and kind and UH.Owner.GaveUp(place, kind) then
      owned[key] = nil
    elseif not held[key] and (type(paidUntil) ~= "number" or now >= paidUntil + grace) then
      owned[key] = nil
      if kind then Window.Say(string.format(L("LOST"), L(kind) .. " - " .. (Window.Kit.Place(place)))) end
      UH.Sound.Play("failed")
    end
  end
end

-- What the character gathers: what is carried, what the place still has, and why
-- nothing is gathered. With Warfront its panel already has the Gold, and grows at the
-- bottom for the Iron; without it, one window of ours for both, in the same place.
local IRON = "Iron"
local FILLS = { Gold = "GaugeGold", Iron = "GaugeIron", Wood = "GaugeWood", Food = "GaugeRed" }
local KINDS = { GOLD_MINE = "mine", FARM = "farm", FOREST = "forest" }
local updateTold = false

-- A resource in one of the two. extension: Warfront's panel, or nil for ours.
local function Gauge(parent, mobile, extension)
  local Kit = Window.Kit
  local gauge = { long = mobile and 211 or 176, size = mobile and 22 or 16, high = extension and 12 or 14,
    gap = mobile and 9 or 7, plain = extension ~= nil, told = false }
  local width = parent:GetWidth() - 16
  gauge.icon = Skin.Icon(parent, nil, 0, 0, gauge.size, gauge.size, "OVERLAY")
  -- No height on these texts: the client draws them at the top of it.
  gauge.carried = Window.Hud.Middle(parent, 0, 0, "LEFT", Kit.WHITE, "GameFontHighlightSmall")
  gauge.carried:ClearAllPoints()
  gauge.carried:SetPoint("LEFT", gauge.icon, "RIGHT", 4, 0)
  gauge.bar = Kit.Bar(parent, 0, 0, gauge.long, gauge.high, 0.8)   -- as Kit.Gauge, under a white text
  -- Half a unit up, as Warfront's number in its Gold bar.
  gauge.left = Window.Hud.Middle(gauge.bar, gauge.long / 2, 0.5 - gauge.high / 2, "CENTER", Kit.WHITE, "GameFontHighlightSmall")
  local font, size = gauge.left:GetFont()
  if font and type(size) == "number" and size > 2 then gauge.left:SetFont(font, size - 2, "OUTLINE") end
  -- On one line: this client does not wrap a text reliably.
  gauge.reason = Window.Hud.Text(parent, 0, 0, width, "CENTER", Kit.RED, "GameFontHighlightSmall")
  return gauge
end

-- reason: the end of a GATHER_ text, or nil.
local function Fill(gauge, resource, owned, limit, level, stock, reason)
  local Kit = Window.Kit
  local whole = gauge.plain and tostring or Kit.Whole     -- Warfront writes 2000, we write 2 000
  if resource ~= gauge.resource then
    gauge.resource, gauge.owned, gauge.level, gauge.told = resource, nil, nil, false
    Skin.Apply(gauge.icon, resource)
  end
  if owned ~= gauge.owned or limit ~= gauge.limit then
    gauge.owned, gauge.limit = owned, limit
    gauge.carried:SetText(whole(owned) .. " / " .. whole(limit))
    gauge.wide = gauge.size + 4 + (gauge.carried:GetStringWidth() or 0)
  end
  -- Another place may have as much left out of another stock.
  if level ~= gauge.level or stock ~= gauge.stock then
    gauge.level, gauge.stock = level, stock
    gauge.left:SetText(whole(level) .. " / " .. whole(stock))
  end
  -- Each time: a gauge not written for a while was hidden, and does not slide (Skin.Fill).
  gauge.bar.Set(level > 0 and level / stock or 0, FILLS[resource])
  if reason ~= gauge.told then
    gauge.told = reason
    if reason then gauge.reason:SetText(string.format(L("GATHER_" .. reason), L(resource))) end
  end
end

-- Puts the gauge at y under the top of its parent and returns where it ends. small:
-- its bar alone. The parent is shown before.
local function Stack(parent, gauge, y, small)
  local Kit = Window.Kit
  local bar = small and y or y + gauge.size + gauge.gap
  local bottom = bar + gauge.high
  if y ~= gauge.y or small ~= gauge.small then
    gauge.y, gauge.small, gauge.placed = y, small, nil
    Kit.Shown(gauge.icon, not small)
    Kit.Shown(gauge.carried, not small)
    gauge.bar:ClearAllPoints()
    gauge.bar:SetPoint("TOP", parent, "TOP", 0, -bar)
    gauge.reason:ClearAllPoints()
    gauge.reason:SetPoint("TOP", parent, "TOP", 0, -(bottom + gauge.gap))
  end
  if gauge.wide ~= gauge.placed then     -- the picture and its number, in the middle together
    gauge.placed = gauge.wide
    gauge.icon:ClearAllPoints()
    gauge.icon:SetPoint("TOP", parent, "TOP", math.floor((gauge.size - gauge.wide) / 2), -y)
  end
  local told = gauge.told and not small and true or false
  if told ~= gauge.telling then
    gauge.telling = told
    Kit.Shown(gauge.reason, told)
  end
  return told and bottom + gauge.gap + 16 or bottom
end

local function Tall(frame, height)
  if frame.tall ~= height then
    frame.tall = height
    frame:SetHeight(height)
  end
end

-- Our window: the picture of the place in a medallion above its name, as Warfront.
local window
local function BuildWindow(mobile)
  local Kit = Window.Kit
  window = CreateFrame("Button", "UnrealHomefrontGathered", gathered.frame)
  window:SetWidth(mobile and 286 or 270)
  window:SetHeight(100)
  gathered.Hold(window)
  Skin.Box(window, "Panel", Skin.PANEL)
  local medal, icon = mobile and 68 or 36, mobile and 44 or 23
  window.title = Window.Hud.Text(window, 20, -19, window:GetWidth() - 40, "CENTER", Kit.GOLD, "GameFontNormal")
  window.medal = window:CreateTexture(nil, "ARTWORK")
  Skin.Apply(window.medal, "Medallion")
  window.medal:SetWidth(medal)
  window.medal:SetHeight(medal)
  window.medal:SetPoint("BOTTOM", window, "TOP", 0, -17)
  window.icon = Skin.Icon(window, nil, 0, 0, icon, icon, "OVERLAY")
  window.icon:ClearAllPoints()
  window.icon:SetPoint("CENTER", window.medal, "CENTER", 0, 0)
  window.gold, window.iron = Gauge(window, mobile), Gauge(window, mobile)
  window:Hide()
end

local function ShowIronGauge(on)
  if window.ironShown == on then return end
  window.ironShown = on
  local gauge = window.iron
  gauge.y, gauge.telling = nil, nil      -- all placed again when it comes back
  for _, part in ipairs({ gauge.icon, gauge.carried, gauge.bar, gauge.reason }) do Window.Kit.Shown(part, on) end
end

-- The Iron of this mine: carried, limit, left, the full stock and why none is gathered.
local function Mined(core)
  if not core or not UH.Character() then return nil end
  local id, kind, allowed = core.Site()
  if kind ~= "GOLD_MINE" then return nil end
  local level, stock, _, mining = UH.Iron.View(id)
  local owned, limit = UH.Purse.Get(IRON)
  if not level or not owned then return nil end
  return owned, limit, level, stock, allowed and not mining and owned >= limit and "full" or nil
end

-- Shown in the Edit Mode of unrealUI, to be placed and sized.
local SAMPLE = { resource = "Gold", owned = 200, limit = 2000, left = 300, stock = 400 }

-- Returns what the button goes under, nil for nothing, and the panel that is the top of it.
local joined
local function ShowGathered(core)
  local owned, limit, level, stock, reason = Mined(core)
  local extension, small
  if owned then extension, small = core.PanelExtension() end
  if extension then
    joined = extension
    joined:Show()
    -- The space Warfront leaves between two lines, then under the last one.
    joined.iron = joined.iron or Gauge(joined, core.Mobile(), joined)
    Fill(joined.iron, IRON, owned, limit, level, stock, reason)
    Tall(joined, Stack(joined, joined.iron, small and 9 or 7, small) + (small and 8 or 13))
  elseif joined then
    joined:Hide()
  end

  local view = core and core.Gathering()
  if gathered and Alone() and not (view and view.owned) and gathered.Editing() then view = SAMPLE end
  if gathered then gathered.Refresh() end
  if view and view.owned then
    if not window then BuildWindow(core.Mobile()) end
    if not window:IsShown() then
      window:Show()
      gathered.Attach()
    end
    local _, kind = core.Site()
    kind = KINDS[kind] or window.kind or "mine"
    if kind ~= window.kind then
      window.kind = kind
      Skin.Apply(window.icon, Window.Kit.ICONS[kind])
    end
    local name = view.name or L(kind)
    if name ~= window.name then
      window.name = name
      window.title:SetText(name)
    end
    Fill(window.gold, view.resource, view.owned, view.limit, view.left, view.stock, view.refusal)
    local y = Stack(window, window.gold, 42, false)
    ShowIronGauge(owned ~= nil)
    if owned then
      Fill(window.iron, IRON, owned, limit, level, stock, reason)
      y = Stack(window, window.iron, y + window.iron.gap + 3, false)
    end
    Tall(window, y + 13)
    gathered.Size(window:GetWidth(), y + 13)
    return window, window
  end
  if window then window:Hide() end
  local panel = core and core.CapturePanel() or nil
  return extension or panel, panel
end

-- What is gathered and the button, together.
local function Show()
  local core = UH.Core()
  if not entry then
    if not core or not UH.Preferences() then return end
    BuildPlaces(core.Mobile())
  end
  if not gathered and Alone() then BuildGathered(core.Mobile()) end
  local under, panel = ShowGathered(core)
  local text, page, target = Offered()
  local editing = entry.Editing()
  if editing and not text then text = L("HOMEFRONT") end
  local shown = text ~= nil and (editing or not Window.Shown())
  if shown and not button then
    -- Larger under a finger. Width over height as in the picture.
    local width, height = 130, 28
    if core.Mobile() then width, height = 168, 36 end
    button = CreateFrame("Button", "UnrealHomefrontEnter", entry.frame)
    button.least = width
    button:SetWidth(width)
    button:SetHeight(height)
    Skin.Strip(button, "Entry", height)
    -- Given no size: it stays on one line, can be measured and sits in the middle.
    button.label = Window.Hud.Middle(button, 0, 0, "CENTER", Window.Kit.GOLD)
    button.label:ClearAllPoints()
    button.label:SetPoint("CENTER", button, "CENTER", 0, 0)
    entry.Hold(button, function() Window.Open(button.page, button.target) end)
    button:Hide()
  end
  if button then
    button.page, button.target = page, target
    if text and text ~= button.text then
      button.text = text
      Window.Kit.Label(button, text)
      -- A long text stretches the middle only: the two ends keep their shape.
      button:SetWidth(math.max(button.least, math.ceil(button.label:GetStringWidth() or 0) + 24))
      entry.Size(button:GetWidth(), button:GetHeight())
    end
    local appears = shown and not button:IsShown()
    Window.Kit.Shown(button, shown)
    if appears then entry.Attach() end
  end
  local top = nil
  if not under then
    local ratio = entry.Ratio()
    top = UH.HeldBar.Clear(TOP, entry.frame:GetWidth() * ratio, entry.frame:GetHeight() * ratio, GAP)
  end
  entry.Refresh(under, panel, top)
end

-- Warfront shows and hides its panel between two of our ticks: ours go with it, not up
-- to a second later. Looked for ten times a second, then one IsShown a frame.
local panel, panelShown, lookAt = nil, false, 0
CreateFrame("Frame", "UnrealHomefrontPanelWatch", UIParent):SetScript("OnUpdate", function()
  if not panel then
    local now = GetTime()
    if now < lookAt then return end
    lookAt = now + 0.1
    local core = UH.Core()
    panel = core and core.CapturePanel()
    if not panel then return end
  end
  local shown = panel:IsShown() and true or false
  if shown == panelShown then return end
  panelShown = shown
  UH.Run("panel", Show)
end)

UH.EverySecond(function()
  Remind()
  Welcome()
  Losses()
  Show()
  local core = UH.Core()
  -- With Warfront, it tells both itself.
  local resource, amount = nil, nil
  if core then resource, amount = core.Gathered() end
  if resource then UH.Float(resource, amount, true) end
  if core then resource, amount = core.Gained() end
  if resource then
    UH.Float(resource, amount)
    Window.Say("+" .. amount .. " " .. L(resource))
  end
  if core and not updateTold and core.Outdated() then
    updateTold = true
    Window.Say(L("GATHER_OLD"))
  end
  Window.Refresh()
end)
