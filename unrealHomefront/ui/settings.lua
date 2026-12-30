local UH = UnrealHomefront
local L, Window = UH.L, UH.Window
local Kit = Window.Kit

-- The settings. With unrealUI they are in its settings window, a page on PC and a category
-- on a phone, made of its own controls: of our pictures, only the logo and the flags. Without
-- it they are in the window the Unreal addons share (libs/UnrealSettings), on PC and on a
-- phone. If neither takes them, they are a page of the Homefront window, opened by its gear.
local MEDIA = "Interface\\AddOns\\unrealHomefront\\media\\"
local ID, PAGE, ICON, FLAGS = "homefront", "homefront.language", MEDIA .. "logo", MEDIA .. "Flags\\"
local WIDE, TOP = 460, 88

-- What the lock holds in place: with Warfront the panel is its own, with its own lock.
local function LockHint()
  local core = UH.Core()
  return L(core and core.Warfront() and "LOCK_BUTTON_HINT" or "LOCK_PANEL_HINT")
end

-- Our own page; returns what shows its choices again.
local function Build(parent)
  local width = Kit.WIDTH
  local panel = Kit.Panel(parent, 0, 0, width, Kit.HEIGHT, nil, L("SETTINGS"))
  Kit.Middle(panel, width / 2, -52, "CENTER", Kit.HEADING):SetText(L("LANGUAGE"))
  Kit.Middle(panel, width / 2, -70, "CENTER", Kit.IVORY):SetText(L("LANGUAGE_HINT"))
  local rows, reload, state, icon = {}, nil, nil, nil
  local sizable, sizers, bar, gauge, name, touch, lock, sound = Window.Sizable(), {}, nil, nil, nil, nil, nil, nil
  local core = UH.Core()
  local phone = core and core.Mobile()
  -- A finger needs 35; on PC the languages take less.
  local ROW = phone and 35 or 36
  local line = phone and ROW or 28
  Kit.Line(panel, (width - WIDE) / 2, 1 - TOP, WIDE)
  local function Refresh()
    local chosen = UH.ChosenLanguage()
    for language, row in pairs(rows) do row.Mark(language == chosen and "Selected" or "Normal") end
    Kit.Shown(reload, chosen ~= UH.Language())
    for _, Show in ipairs(sizers) do Show() end
    local function Say(text, on)
      text:SetText(L(on and "SYNC_ON" or "SYNC_OFF"))
      Kit.Color(text, on and Kit.GREEN or Kit.GREY)
    end
    Say(sound, UH.Sound.On())
    if icon then Say(icon, UH.HudButton()) end
    if lock then Say(lock, UH.Locked()) end
    local on = UH.HeldBar.On()
    Say(bar, on)
    Say(gauge, on and UH.HeldBar.Gauge())
    Kit.Color(name, on and Kit.WHITE or Kit.GREY)
    Kit.Enabled(touch, on)   -- nothing to put a gauge on
    if state then Say(state, UH.Web.AtLogin()) end
  end
  -- Two on a line: the other choices need the room.
  local half, lines = WIDE / 2, math.ceil(#UH.LANGUAGES / 2)
  for index, language in ipairs(UH.LANGUAGES) do
    local place, right = math.ceil(index / 2), index % 2 == 0 and half or 0
    local row = Kit.Row(panel, place, (width - WIDE) / 2 + right, -TOP - (place - 1) * line, half, line, function()
      UH.ChooseLanguage(language)
      Refresh()
    end)
    local flag = row:CreateTexture(nil, "OVERLAY")
    flag:SetPoint("LEFT", row, "LEFT", 12, 0)
    flag:SetWidth(32)
    flag:SetHeight(18)
    flag:SetTexture(FLAGS .. language)
    row.name = Kit.Middle(row, 52, -line / 2, "LEFT")
    row.name:SetText(L("LANG_" .. language))
    if language == UH.GameLanguage() then
      Kit.Middle(row, half - 12, -line / 2, "RIGHT", Kit.GREY, "GameFontHighlightSmall"):SetText(L("LANGUAGE_GAME"))
    end
    rows[language] = row
  end
  -- In the header: under the languages every line has its place.
  reload = Kit.Button(panel, width - 12 - 220, -5, 220, L("RELOAD"), function() ReloadUI() end, true, 26)
  -- 8 under the languages, then the lines: 88 + 3 x 28 + 8 + 6 x 36 = 396 on PC, and on a phone
  -- 88 + 3 x 35 + 8 + 7 x 35 = 446.
  local left, top = (width - WIDE) / 2, -TOP - lines * line - 8
  -- A size in percent. It is applied on release: the window, and this bar with it, would move
  -- under the mouse.
  local function Sizer(label, sizes, Size, SetSize)
    Kit.Line(panel, left, top, WIDE)
    Kit.Middle(panel, left + 12, top - ROW / 2, "LEFT"):SetText(label)
    local step, y, amount = sizes.step, top - (ROW - 26) / 2, nil
    local function Apply(size)
      SetSize(size)
      Refresh()
    end
    -- From 180: the button, 8, the bar of 150, 8, the button; then the size, at the edge.
    local less = Kit.Button(panel, left + 180, y, 30, "-", function() Apply(Size() - step) end, false, 26)
    local slider = Kit.Slider(panel, left + 218, top - (ROW - Kit.SLIDER) / 2, 150,
      function(value) amount:SetText(value * step .. "%") end,
      function(value) Apply(value * step) end)
    local more = Kit.Button(panel, left + 376, y, 30, "+", function() Apply(Size() + step) end, false, 26)
    amount = Kit.Middle(panel, left + WIDE - 12, top - ROW / 2, "RIGHT")
    top = top - ROW
    sizers[#sizers + 1] = function()
      -- Not while it is held: it would go back to the size before.
      if slider.grip.Held() then return end
      local size = Size()
      slider.Set(sizes.least / step, sizes.most / step, size / step)
      amount:SetText(size .. "%")
      Kit.Enabled(less, size > sizes.least)
      Kit.Enabled(more, size < sizes.most)
    end
  end
  -- Something shown on the screen or not, and a word about it.
  local function Choice(label, hint, click)
    Kit.Line(panel, left, top, WIDE)
    local row = Kit.Row(panel, 1, left, top, WIDE, ROW, function()
      click()
      Refresh()
    end)
    local title = Kit.Middle(row, 12, -(ROW / 2 - 7), "LEFT")
    title:SetText(label)
    local why = Kit.Middle(row, 12, -(ROW / 2 + 8), "LEFT", Kit.GREY, "GameFontHighlightSmall")
    why:SetText(hint)
    Kit.Fit(why, WIDE - 72)   -- 8 before the word on the right
    top = top - ROW
    return Kit.Middle(row, WIDE - 12, -ROW / 2, "RIGHT"), title, row
  end
  if sizable then Sizer(L("WINDOW_SIZE"), Window.SIZES, Window.Size, Window.SetSize) end
  sound = Choice(L("SOUNDS"), L("SOUNDS_HINT"), function() UH.Sound.Set(not UH.Sound.On()) end)
  if phone then
    icon = Choice(L("HUD_ICON"), L("HUD_ICON_HINT"), function() UH.SetHudButton(not UH.HudButton()) end)
  end
  if UH.Lockable() then
    lock = Choice(L("LOCK_BUTTON"), LockHint(), function() UH.SetLocked(not UH.Locked()) end)
  end
  local held = UH.HeldBar
  bar = Choice(L("HELD_BAR"), L(held.Hint()), function() held.Set(not held.On()) end)
  gauge, name, touch = Choice(L("HELD_GAUGE"), L("HELD_GAUGE_HINT"), function() held.SetGauge(not held.Gauge()) end)
  Sizer(L("HELD_SIZE"), held.SIZES, held.Size, held.SetSize)
  -- Without Warfront, whose own choice counts for both.
  if UH.Web.Ours() then
    state = Choice(L("SYNC_LOGIN"), L("SYNC_LOGIN_HINT"), function() UH.Web.SetAtLogin(not UH.Web.AtLogin()) end)
    -- Never on a phone, whose app needs Warfront. 396 + 8 + 26 = 430.
    if not phone and UH.Web.CompanionState() == "missing" then
      Kit.Button(panel, (width - 240) / 2, top - 8, 240, L("COMPANION_GET"), function()
        UH.Web.GetCompanion()
        Window.Say(L("COMPANION_OPENED"))
        Window.Refresh()
      end, false, 26)
    end
  end
  return Refresh
end

local refresh
Window.Page({
  key = "settings",
  aside = true,
  Build = function(view) refresh = Build(view) end,
  Open = function() end,
  Refresh = function() refresh() end,
})

-- unrealUI -----------------------------------------------------------------------------

-- The page on PC. unrealUI shows, hides and dresses the controls it is given. Its reload
-- button is always there, as on Warfront's page.
local function BuildThere(ui, parent)
  local items = {}
  for index, language in ipairs(UH.LANGUAGES) do
    items[index] = { value = language, text = L("LANG_" .. language), icon = FLAGS .. language }
  end
  local head = ui.CreateSectionHeader(parent, { text = L("LANGUAGE"), width = ui.SETTINGS_PAGE_WIDTH })
  local choice = ui.CreateDropdown(parent, { items = items, value = UH.ChosenLanguage(), width = 220,
    onChange = UH.ChooseLanguage })
  choice.SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -34)
  local hint = ui.CreateSettingsLabel(parent, {})
  hint:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -68)
  hint:SetText(L("LANGUAGE_HINT"))
  local reload = ui.CreateButton(parent, { text = L("RELOAD"), width = 220, height = 24, onClick = function() ReloadUI() end })
  reload:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -112)
  local controls, sync, get = { head, choice, hint, reload }, nil, nil
  if UH.Web.Ours() and type(ui.CreateCheckbox) == "function" then
    sync = ui.CreateCheckbox(parent, { text = L("SYNC_LOGIN"), value = UH.Web.AtLogin(), onChange = UH.Web.SetAtLogin })
    sync.SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -160)
    local why = ui.CreateSettingsLabel(parent, {})
    why:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -184)
    why:SetText(L("SYNC_LOGIN_HINT"))
    controls[5], controls[6] = sync, why
    if UH.Web.CompanionState() == "missing" then
      get = ui.CreateButton(parent, { text = L("COMPANION_GET"), width = 220, height = 24, onClick = function()
        UH.Web.GetCompanion()
        Window.Chat(L("COMPANION_OPENED"))
      end })
      get:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -208)
      controls[7] = get
    end
  end
  local size
  if Window.Sizable() and type(ui.CreateSlider) == "function" then
    local sizes = Window.SIZES
    size = ui.CreateSlider(parent, { text = L("WINDOW_SIZE") .. " (%)", min = sizes.least, max = sizes.most,
      step = sizes.step, value = Window.Size(), onChange = Window.SetSize })
    -- The bar: its name stands above it, and a button on each side in the shared window.
    size.SetPoint("TOPLEFT", parent, "TOPLEFT", 14, get and -272 or sync and -232 or -176)
    table.insert(controls, size)
  end
  -- What the character carries on the screen: 56 under the size of the window, then as above.
  local held, bar, gauge, scale, sound = UH.HeldBar, nil, nil, nil, nil
  local function Usable() if gauge.SetEnabled then gauge.SetEnabled(held.On()) end end
  if size and type(ui.CreateCheckbox) == "function" then
    local y = (get and -272 or sync and -232 or -176) - 56
    bar = ui.CreateCheckbox(parent, { text = L("HELD_BAR"), value = held.On(), onChange = function(on)
      held.Set(on)
      Usable()
    end })
    bar.SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
    local how = ui.CreateSettingsLabel(parent, {})
    how:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y - 24)
    how:SetText(L(held.Hint()))
    gauge = ui.CreateCheckbox(parent, { text = L("HELD_GAUGE"), value = held.Gauge(), onChange = held.SetGauge })
    gauge.SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y - 52)
    Usable()
    scale = ui.CreateSlider(parent, { text = L("HELD_SIZE") .. " (%)", min = held.SIZES.least, max = held.SIZES.most,
      step = held.SIZES.step, value = held.Size(), onChange = held.SetSize })
    scale.SetPoint("TOPLEFT", parent, "TOPLEFT", 14, y - 108)
    sound = ui.CreateCheckbox(parent, { text = L("SOUNDS"), value = UH.Sound.On(), onChange = UH.Sound.Set })
    sound.SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y - 164)
    local what = ui.CreateSettingsLabel(parent, {})
    what:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y - 188)
    what:SetText(L("SOUNDS_HINT"))
    for _, control in ipairs({ bar, how, gauge, scale, sound, what }) do table.insert(controls, control) end
  end
  return controls, function()
    choice.SetValue(UH.ChosenLanguage())
    if sync then sync.SetValue(UH.Web.AtLogin()) end
    if size then size.SetValue(Window.Size()) end
    if bar then
      bar.SetValue(held.On())
      gauge.SetValue(held.Gauge())
      Usable()
      scale.SetValue(held.Size())
      sound.SetValue(UH.Sound.On())
    end
  end
end

local NEEDED = { "RegisterSettingsGroup", "RegisterSettingsTab", "OpenSettingsPage", "CreateSectionHeader", "CreateDropdown",
  "CreateSettingsLabel", "CreateButton" }

-- The window lists this group as a category of its own. It refuses a second one.
local grouped = {}
local function AddPage(ui)
  for _, name in ipairs(NEEDED) do if type(ui[name]) ~= "function" then return false end end
  -- The shared window reads the last two: the language it is drawn in, and the table its
  -- position is saved in.
  grouped[ui] = grouped[ui] or ui.RegisterSettingsGroup(ID, L("HOMEFRONT"), { defaultPage = PAGE, icon = ICON,
    language = function()
      local chosen = UH.ChosenLanguage()
      return chosen ~= UH.GameLanguage() and chosen or nil
    end,
    saved = UH.Preferences })
  return grouped[ui] ~= nil and ui.RegisterSettingsTab(PAGE, L("SETTINGS"),function(parent) return BuildThere(ui, parent) end,
    { parent = ID, after = ID }) ~= nil
end

-- The touch window asks for the reload itself.
local function Category()
  local options = {}
  for index, language in ipairs(UH.LANGUAGES) do
    options[index] = { value = language, text = L("LANG_" .. language), icon = FLAGS .. language }
  end
  return { id = ID, label = L("HOMEFRONT"), icon = ICON, Items = function()
    local items = { { key = PAGE, kind = "choice", style = "segments", columns = 3, reload = true,
      title = L("LANGUAGE"), desc = L("LANGUAGE_HINT"), options = options, get = UH.ChosenLanguage, set = UH.ChooseLanguage } }
    table.insert(items, { key = "homefront.sounds", kind = "toggle", title = L("SOUNDS"), desc = L("SOUNDS_HINT"),
      get = UH.Sound.On, set = UH.Sound.Set })
    local core = UH.Core()
    if core and core.Mobile() then
      table.insert(items, { key = "homefront.hud", kind = "toggle", title = L("HUD_ICON"), desc = L("HUD_ICON_HINT"),
        get = UH.HudButton, set = UH.SetHudButton })
    end
    if UH.Lockable() then
      table.insert(items, { key = "homefront.lock", kind = "toggle", title = L("LOCK_BUTTON"), desc = LockHint(),
        get = UH.Locked, set = UH.SetLocked })
    end
    local held = UH.HeldBar
    table.insert(items, { key = "homefront.held", kind = "toggle", title = L("HELD_BAR"), desc = L(held.Hint()),
      get = held.On, set = held.Set })
    table.insert(items, { key = "homefront.heldGauge", kind = "toggle", needs = "homefront.held", title = L("HELD_GAUGE"),
      desc = L("HELD_GAUGE_HINT"), get = held.Gauge, set = held.SetGauge })
    table.insert(items, { key = "homefront.heldSize", kind = "stepper", min = held.SIZES.least, max = held.SIZES.most,
      step = held.SIZES.step, suffix = "%", needs = "homefront.held", title = L("HELD_SIZE"), get = held.Size, set = held.SetSize })
    if UH.Web.Ours() then
      table.insert(items, { key = "homefront.sync", kind = "toggle", title = L("SYNC_LOGIN"), desc = L("SYNC_LOGIN_HINT"),
        get = UH.Web.AtLogin, set = UH.Web.SetAtLogin })
    end
    return items
  end }
end

-- Its window asks for the list each time it is drawn: ours is added at the end.
local function AddCategory(ui)
  local port = UnrealUIMobile
  local data = type(port) == "table" and port.settingsData
  if type(data) ~= "table" or type(data.Categories) ~= "function" or type(data.PAGE_CATEGORY) ~= "table"
    or type(ui.OpenSettingsPage) ~= "function" then return false end
  local before = data.Categories
  data.Categories = function(...)
    local list = before(...)
    if type(list) ~= "table" then return list end
    for _, category in ipairs(list) do if category.id == ID then return list end end
    UH.Run("settings", function() table.insert(list, Category()) end)
    return list
  end
  data.PAGE_CATEGORY[PAGE] = ID
  return true
end

-- The window the settings are in: unrealUI's, or else the shared one, whose phone version
-- takes the same category. Without unrealUI another addon may put a window under its name
-- some seconds into play, and ours then moves there; the tries run out if that window
-- refuses the page.
local host, tries = nil, 20
UH.EverySecond(function()
  local ui = type(UnrealUI) == "table" and UnrealUI or nil
  if tries == 0 or (host and (not ui or host == ui)) then return end
  local core = UH.Core()
  if not core or not UH.Preferences() then return end
  tries = tries - 1
  if ui then
    if core.Mobile() then
      if AddCategory(ui) then host = ui end
    elseif AddPage(ui) then
      host = ui
    end
  elseif UnrealSettings and AddPage(UnrealSettings) then
    if type(UnrealSettings.RegisterTouchCategory) == "function" then
      UnrealSettings.RegisterTouchCategory(ID, Category)
    end
    host = UnrealSettings
  end
end)

-- In the host when the settings are there, else in our window; from there, back to the
-- first page.
function UH.OpenSettings()
  if host then
    local ok, opened = pcall(host.OpenSettingsPage, PAGE)
    if ok and opened then
      Window.Close()
      return
    end
  end
  if Window.Shown("settings") then Window.Open() else Window.Open("settings") end
end
