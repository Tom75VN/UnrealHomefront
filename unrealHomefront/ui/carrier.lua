local UH = UnrealHomefront

-- The icon over the head of the players who carry a transport or have refugees with them,
-- both side by side. The client places nothing over a player except a nameplate, so the icon
-- hangs on it.
--
-- While a carrier is in the zone, the nameplates the player keeps off are switched on
-- and hidden: they only tell where the carrier is. Those the player keeps on are left
-- as they are. Measured on a computer on 2026-12-25 (nameplates.forced_hidden_icon_stock
-- and _unrealui): alpha 0 and a clear fill hide a plate, Hide() alone does not hold.
--
-- Never list the children of WorldFrame or of a plate at each frame: it crashed the
-- client (nameplates.flicker_probe_walk_crash). A plate is read once, when it appears.
local SIZE = 64
local LIFT = 12                -- above a plate the player sees
local LOOK_SECONDS = 0.5       -- the colour of a plate, and what may have come back
local UNREALUI_SECONDS = 1     -- for unrealUI to dress a new plate, when it does
local CLEAR = "Interface\\AddOns\\unrealHomefront\\media\\Textures\\UHClear"

-- What the player wants, whatever we switch on --------------------------------

local SIDES = {
  ally = { show = "ShowFriendNameplates", hide = "HideFriendNameplates", global = "FRIENDNAMEPLATES_ON" },
  enemy = { show = "ShowNameplates", hide = "HideNameplates", global = "NAMEPLATES_ON" },
}
local ours = false             -- while we call the client ourselves

-- Heard from the key of the client, unrealUI and any other addon. Whatever they ask
-- for is what the plates now show, so ours is undone.
for _, side in pairs(SIDES) do
  local function hear(name, wanted)
    hooksecurefunc(name, function()
      if not ours then side.wanted, side.forced = wanted, false end
    end)
  end
  hear(side.show, true)
  hear(side.hide, false)
end

local function Wanted(side)
  if side.wanted ~= nil then return side.wanted end
  return _G[side.global] and true or false   -- the client never changes it for an addon
end

local function Call(name)
  ours = true
  pcall(_G[name])
  ours = false
end

-- A loading screen may switch the plates off.
UH.On("PLAYER_ENTERING_WORLD", function()
  for _, side in pairs(SIDES) do side.again = side.forced end
end)

local function Switch(side, needed)
  if needed and not Wanted(side) then
    if side.forced and not side.again then return end
    side.forced, side.again = true, false
    Call(side.show)
  elseif side.forced then
    side.forced = false
    Call(side.hide)
  end
end

-- The plates --------------------------------------------------------------------

-- { plate, fonts, bar, overlay of unrealUI or parts of the client }. The client never
-- destroys a plate, it gives it to another unit.
local plates = {}
local scanned, children, grewAt = 0, 0, 0
local dressed = { UnrealUINamePlate = 1, UnrealUIMobilePlate = 1 }   -- the next overlay to look for
local unrealUI = false

local function Parts(frame)
  local parts, fonts, bar, border = {}, {}, nil, false
  for _, region in ipairs({ frame:GetRegions() }) do
    local kind = region:GetObjectType()
    if kind == "FontString" then
      fonts[#fonts + 1] = region
    elseif kind == "Texture" and string.find(tostring(region:GetTexture()), "Nameplate%-Border") then
      border = true
    end
    parts[#parts + 1] = { region = region }
  end
  if not border or #fonts == 0 then return nil end
  for _, child in ipairs({ frame:GetChildren() }) do
    local part = { region = child }
    if child:GetObjectType() == "StatusBar" then
      bar = bar or child
      local fill = child:GetStatusBarTexture()
      part.fill = fill and fill:GetTexture()
    end
    parts[#parts + 1] = part
    if part.region == bar then
      for _, region in ipairs({ bar:GetRegions() }) do parts[#parts + 1] = { region = region } end
    end
  end
  return parts, fonts, bar
end

local function Restore(entry)
  if not entry.hidden then return end
  entry.hidden = false
  if entry.mouse then entry.plate:EnableMouse(true) end
  local overlay = entry.overlay
  if overlay then
    overlay:SetAlpha(overlay.cache and overlay.cache.alpha or 1)
    -- unrealUI shows it again itself when the plate comes back.
    if entry.plate:IsVisible() then overlay:Show() end
    return
  end
  for _, part in ipairs(entry.parts) do
    if part.cleared then part.region:SetStatusBarTexture(part.fill) end
    part.region:SetAlpha(part.alpha)
  end
end

local function Hide(entry)
  if not entry.hidden then
    entry.hidden = true
    entry.mouse = entry.plate:IsMouseEnabled()   -- hidden, it would still take the clicks
    if entry.mouse then entry.plate:EnableMouse(false) end
    for _, part in ipairs(entry.parts or {}) do
      part.alpha = part.region:GetAlpha() or 1
      -- Alpha does not hide a fill; without its path it could not be put back.
      part.cleared = type(part.fill) == "string" and part.fill ~= ""
      if part.cleared then part.region:SetStatusBarTexture(CLEAR) end
    end
  end
  if entry.overlay then
    entry.overlay:SetAlpha(0)
    entry.overlay:Hide()
    return
  end
  for _, part in ipairs(entry.parts) do
    if part.region:GetAlpha() > 0 then part.region:SetAlpha(0) end
  end
end

local function MayDress()
  if not UnrealUI then return false end
  return UnrealUI.mobile or not UnrealUI.NameplatesEnabled or UnrealUI.NameplatesEnabled()
end

local function Collect(now)
  local count = WorldFrame:GetNumChildren()
  if count ~= children then children, grewAt = count, now end
  if count == scanned then return end
  for prefix in pairs(dressed) do
    local overlay = _G[prefix .. dressed[prefix]]
    while type(overlay) == "table" do
      if not unrealUI then
        -- Plates taken for those of the client: unrealUI dresses them now.
        unrealUI = true
        for index = #plates, 1, -1 do
          Restore(plates[index])
          if plates[index].icon then plates[index].icon:Hide() end
          plates[index] = nil
        end
      end
      if overlay.plate and overlay.parts then
        plates[#plates + 1] = { plate = overlay.plate, overlay = overlay, fonts = overlay.parts.fontstrings or {},
          bar = overlay.parts.healthbar }
      end
      dressed[prefix] = dressed[prefix] + 1
      overlay = _G[prefix .. dressed[prefix]]
    end
  end
  if now - grewAt < UNREALUI_SECONDS and MayDress() then return end
  if not unrealUI then
    local list = { WorldFrame:GetChildren() }
    for index = scanned + 1, #list do
      local child = list[index]
      -- A named button is never a plate: the rolls for loot look like one.
      if child:GetObjectType() == "Button" and (child:GetName() or "") == "" then
        local parts, fonts, bar = Parts(child)
        if parts then plates[#plates + 1] = { plate = child, parts = parts, fonts = fonts, bar = bar } end
      end
    end
  end
  scanned = count
end

local function Name(entry)
  for _, font in ipairs(entry.fonts) do
    local text = font:GetText()
    if text and text ~= "" and not tonumber(text) then return text end
  end
end

-- Green or blue for an ally, red or yellow for the others; nil when it cannot be read.
local function Side(entry)
  local bar = entry.bar
  if not bar then return nil end
  local r, g, b
  if bar.GetStatusBarColor then r, g, b = bar:GetStatusBarColor() end
  if not r then
    local fill = bar:GetStatusBarTexture()
    if fill then r, g, b = fill:GetVertexColor() end
  end
  if not r or not g or not b then return nil end
  if r < 0.3 and (g > 0.8 or b > 0.8) then return SIDES.ally end
  if r > 0.8 and b < 0.3 then return SIDES.enemy end
end

-- Whether the player did not ask for this plate.
local function Unwanted(entry)
  local side = Side(entry)
  if side then return side.forced end
  return (SIDES.ally.forced or SIDES.enemy.forced) and not Wanted(SIDES.ally) and not Wanted(SIDES.enemy)
end

-- The icons -----------------------------------------------------------------------

local free, made = {}, 0

local function Drop(entry)
  if not entry.icon then return end
  entry.icon:Hide()
  free[#free + 1] = entry.icon
  entry.icon = nil
end

-- A child of UIParent: unrealUI hides whatever else hangs from a plate.
local function Make(name)
  local icon = CreateFrame("Frame", name, UIParent)
  icon:SetFrameStrata("BACKGROUND")
  icon:SetHeight(SIZE)
  icon.transport = UH.Skin.Icon(icon, "Transport", 0, 0, SIZE, SIZE, "OVERLAY")
  icon.refugees = UH.Skin.Icon(icon, "Refugees", 0, 0, SIZE, SIZE, "OVERLAY")
  return icon
end

-- what: "transport", "refugees" or "both".
local function Picture(icon, what)
  if icon.what == what then return end
  icon.what = what
  icon:SetWidth(what == "both" and 2 * SIZE or SIZE)
  UH.Window.Kit.Shown(icon.transport, what ~= "refugees")
  UH.Window.Kit.Shown(icon.refugees, what ~= "transport")
  icon.refugees:ClearAllPoints()
  icon.refugees:SetPoint("TOPLEFT", icon, "TOPLEFT", what == "both" and SIZE or 0, 0)
end

local function Hang(entry, what)
  local icon, lift = entry.icon, entry.hidden and 0 or LIFT
  if not icon then
    icon = table.remove(free)
    if not icon then
      made = made + 1
      icon = Make("UnrealHomefrontCarrier" .. made)
    end
    entry.icon, entry.lift = icon, nil
    icon:Show()
  end
  Picture(icon, what)
  if entry.lift == lift then return end
  entry.lift = lift
  icon:ClearAllPoints()
  icon:SetPoint("BOTTOM", entry.plate, "TOP", 0, lift)
end

-- At each frame while a carrier is in the zone -------------------------------------

local carriers
local broken = false           -- after an error the plates of the player are left alone
local driver = CreateFrame("Frame", "UnrealHomefrontCarriers", WorldFrame)
driver:Hide()

local function Update(now)
  Collect(now)
  for index = 1, #plates do
    local entry = plates[index]
    if not entry.plate:IsVisible() then
      if entry.seen then
        entry.seen = false
        Drop(entry)
      end
    else
      local name = Name(entry)
      if not entry.seen or name ~= entry.name or now >= entry.lookAt then
        entry.seen, entry.name, entry.lookAt = true, name, now + LOOK_SECONDS
        if Unwanted(entry) then Hide(entry) else Restore(entry) end
        if name and carriers[name] then Hang(entry, carriers[name]) else Drop(entry) end
      elseif entry.hidden and entry.overlay and entry.overlay:IsShown() then
        Hide(entry)
      end
    end
  end
  broken = false
end

local restoring = false        -- the plates we hid are off: put them back

local function Stop()
  carriers = nil
  driver:Hide()
  for index = 1, #plates do
    plates[index].seen = false
    Drop(plates[index])
  end
  Switch(SIDES.ally, false)
  Switch(SIDES.enemy, false)
  restoring = true
end

local function PutBack()
  restoring = false
  for index = 1, #plates do Restore(plates[index]) end
end

driver:SetScript("OnUpdate", function()
  if not carriers then return end
  broken = true
  UH.Run("carrier", Update, GetTime())
  if carriers and broken then
    -- Whatever failed, nothing may stay hidden.
    UH.Run("carrier", Stop)
    for index = 1, #plates do UH.Run("carrier", Restore, plates[index]) end
  end
end)

-- Our own transport and refugees -----------------------------------------------------

-- No nameplate is known for the character itself: its icon stands where the gains rise
-- (ui/float.lua), just above the middle of the screen, under every window.
local own
local function ShowOwn()
  local transport, refugees = UH.Carrier.Loaded(), UH.Refugees.Count() > 0
  local carries = (transport or refugees) and not IsInInstance()
  if not own then
    if not carries then return end
    own = Make("UnrealHomefrontOwnCarrier")
    own:SetPoint("BOTTOM", UIParent, "CENTER", 0, LIFT)
  end
  if carries then Picture(own, not refugees and "transport" or transport and "both" or "refugees") end
  UH.Window.Kit.Shown(own, carries)
end

UH.EverySecond(function(now)
  ShowOwn()
  if broken then return end
  local near, ally, enemy = UH.Carrier.Near(now)
  if near then
    carriers = near
    Switch(SIDES.ally, ally)
    Switch(SIDES.enemy, enemy)
    driver:Show()
  elseif carriers then
    Stop()
  elseif restoring then
    -- A second later: the client first takes the plates away.
    PutBack()
  end
end)
