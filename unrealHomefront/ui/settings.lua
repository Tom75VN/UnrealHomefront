local UH = UnrealHomefront
local L, Window = UH.L, UH.Window
local Kit = Window.Kit

-- The settings. With unrealUI they are in its settings window, a page on PC and a category
-- on a phone, made of its own controls: of our pictures, only the logo and the flags. Without
-- it they are in the window the Unreal addons share (libs/UnrealSettings), on PC and on a
-- phone. If neither takes them, they are a page of the Homefront window, opened by its gear.
local MEDIA = "Interface\\AddOns\\unrealHomefront\\media\\"
local ID, PAGE, ICON, FLAGS = "homefront", "homefront.language", MEDIA .. "logo", MEDIA .. "Flags\\"
local ROW, WIDE, TOP = 44, 460, 88

-- Our own page; returns what shows its choices again.
local function Build(parent)
  local width = Kit.WIDTH
  local panel = Kit.Panel(parent, 0, 0, width, Kit.HEIGHT, nil, L("SETTINGS"))
  Kit.Middle(panel, width / 2, -52, "CENTER", Kit.HEADING):SetText(L("LANGUAGE"))
  Kit.Middle(panel, width / 2, -70, "CENTER", Kit.IVORY):SetText(L("LANGUAGE_HINT"))
  local rows, reload, state, icon = {}, nil, nil, nil
  local sizable, slider, amount, less, more = Window.Sizable()
  local core = UH.Core()
  local phone = core and core.Mobile()
  -- On PC the window size needs the room, on a phone the icon on the screen.
  local line = sizable and 32 or phone and 36 or ROW
  Kit.Line(panel, (width - WIDE) / 2, 1 - TOP, WIDE)
  local function Refresh()
    local chosen = UH.ChosenLanguage()
    for language, row in pairs(rows) do row.Mark(language == chosen and "Selected" or "Normal") end
    Kit.Shown(reload, chosen ~= UH.Language())
    -- Not while it is held: it would go back to the size before.
    if slider and not slider.grip.Held() then
      local sizes, size = Window.SIZES, Window.Size()
      slider.Set(sizes.least / sizes.step, sizes.most / sizes.step, size / sizes.step)
      amount:SetText(size .. "%")
      Kit.Enabled(less, size > sizes.least)
      Kit.Enabled(more, size < sizes.most)
    end
    if icon then
      local on = UH.HudButton()
      icon:SetText(L(on and "SYNC_ON" or "SYNC_OFF"))
      Kit.Color(icon, on and Kit.GREEN or Kit.GREY)
    end
    if state then
      local on = UH.Web.AtLogin()
      state:SetText(L(on and "SYNC_ON" or "SYNC_OFF"))
      Kit.Color(state, on and Kit.GREEN or Kit.GREY)
    end
  end
  for index, language in ipairs(UH.LANGUAGES) do
    local row = Kit.Row(panel, index, (width - WIDE) / 2, -TOP - (index - 1) * line, WIDE, line, function()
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
      Kit.Middle(row, WIDE - 12, -line / 2, "RIGHT", Kit.GREY, "GameFontHighlightSmall"):SetText(L("LANGUAGE_GAME"))
    end
    rows[language] = row
  end
  reload = Kit.Button(panel, (width - 220) / 2, -TOP - #UH.LANGUAGES * line - 8, 220, L("RELOAD"), function() ReloadUI() end, true, 34)
  -- Under the reload button: 8, 34 and 8.
  local top = -TOP - #UH.LANGUAGES * line - 50
  if sizable then
    local left = (width - WIDE) / 2
    Kit.Line(panel, left, top, WIDE)
    Kit.Middle(panel, left + 12, top - ROW / 2, "LEFT"):SetText(L("WINDOW_SIZE"))
    local step, y = Window.SIZES.step, top - (ROW - 26) / 2
    local function Apply(size)
      Window.SetSize(size)
      Refresh()
    end
    -- From 180: the button, 8, the bar of 150, 8, the button; then the size, at the edge.
    less = Kit.Button(panel, left + 180, y, 30, "-", function() Apply(Window.Size() - step) end, false, 26)
    -- The size is applied on release: the window, and this bar with it, would move under the mouse.
    slider = Kit.Slider(panel, left + 218, top - (ROW - Kit.SLIDER) / 2, 150,
      function(value) amount:SetText(value * step .. "%") end,
      function(value) Apply(value * step) end)
    more = Kit.Button(panel, left + 376, y, 30, "+", function() Apply(Window.Size() + step) end, false, 26)
    amount = Kit.Middle(panel, left + WIDE - 12, top - ROW / 2, "RIGHT")
    top = top - ROW
  else
    top = top - 8
  end
  if phone then
    Kit.Line(panel, (width - WIDE) / 2, top, WIDE)
    local row = Kit.Row(panel, 1, (width - WIDE) / 2, top, WIDE, ROW, function()
      UH.SetHudButton(not UH.HudButton())
      Refresh()
    end)
    Kit.Middle(row, 12, -(ROW / 2 - 7), "LEFT"):SetText(L("HUD_ICON"))
    Kit.Middle(row, 12, -(ROW / 2 + 8), "LEFT", Kit.GREY, "GameFontHighlightSmall"):SetText(L("HUD_ICON_HINT"))
    icon = Kit.Middle(row, WIDE - 12, -ROW / 2, "RIGHT")
    top = top - ROW
  end
  -- Without Warfront, whose own choice counts for both.
  if UH.Web.Ours() then
    if not phone then Kit.Line(panel, (width - WIDE) / 2, top, WIDE) end
    local sync = Kit.Row(panel, phone and 2 or 1, (width - WIDE) / 2, top, WIDE, ROW, function()
      UH.Web.SetAtLogin(not UH.Web.AtLogin())
      Refresh()
    end)
    Kit.Middle(sync, 12, -ROW / 2, "LEFT"):SetText(L("SYNC_LOGIN"))
    state = Kit.Middle(sync, WIDE - 12, -ROW / 2, "RIGHT")
    Kit.Middle(panel, width / 2, top - ROW - 14, "CENTER", Kit.IVORY):SetText(L("SYNC_LOGIN_HINT"))
    -- Never on a phone, whose app needs Warfront. Down to 12 from the edge: 386 + 26 + 26 = 438.
    if not phone and UH.Web.CompanionState() == "missing" then
      Kit.Button(panel, (width - 240) / 2, top - ROW - 26, 240, L("COMPANION_GET"), function()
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
  return controls, function()
    choice.SetValue(UH.ChosenLanguage())
    if sync then sync.SetValue(UH.Web.AtLogin()) end
    if size then size.SetValue(Window.Size()) end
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
    local core = UH.Core()
    if core and core.Mobile() then
      table.insert(items, { key = "homefront.hud", kind = "toggle", title = L("HUD_ICON"), desc = L("HUD_ICON_HINT"),
        get = UH.HudButton, set = UH.SetHudButton })
    end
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
