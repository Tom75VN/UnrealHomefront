local UH = UnrealHomefront
local Window, Hold = UH.Window, UH.Hold

-- The place on the screen of something that comes and goes (ui/entry.lua): an empty frame that is
-- always there and as large as what stands on it. With unrealUI it is one of the anchors of its Edit
-- Mode, which moves it, sizes it and keeps both. Without it, it is dragged on PC and held then
-- dragged on a phone (ui/hud.lua), where it is locked until the player unlocks it in the settings.
-- Until it is moved its place is automatic: under a panel, or at the top of the screen.
local CALLS = { "RegisterMover", "GetPosition", "SavePosition", "ClearPosition", "IsUnlocked", "GetMoverScale",
  "ReapplyMoverPosition" }
local GAP = 8        -- to the panel
local NEAR = 12      -- let go this close to its automatic place, it is automatic again
local GRACE = 0.35   -- a click this soon after a drag is the end of it

function UH.Locked()
  local preferences = UH.Preferences()
  return preferences == nil or preferences.unlocked ~= true
end

function UH.SetLocked(on)
  local preferences = UH.Preferences()
  if preferences then preferences.unlocked = not on or nil end
end

-- The lock is for a phone alone, and unrealUI has its Edit Mode.
function UH.Lockable() return Window.Kit.Mobile() and type(UnrealUI) ~= "table" end

local function Scale(frame) return frame:GetEffectiveScale() / UIParent:GetEffectiveScale() end

-- spec: name of the frame, mover (the saved key of unrealUI: never rename), key (of our own save),
-- label, width, height, top (under the top of the screen), head (what stands out above it), above
-- (what to leave over a panel when it stands there) and Visible() when it is not always offered.
function UH.Anchor(spec)
  local self = { automatic = true }
  local frame = CreateFrame("Frame", spec.name, UIParent)
  frame:SetFrameStrata("LOW")   -- under every window, as the panel of Warfront
  local host, refused, dragging, object, plain
  local panel, over, top = nil, nil, spec.top
  local size = 100                -- in percent, set in unrealUI alone
  local default = { point = "TOP", relativePoint = "TOP", x = 0, y = -spec.top }   -- unrealUI reads it when it needs it
  local relative, point, putX, putY   -- where it was put last
  local settling = 5              -- the first seconds: a place set during login does not always hold
  local ignoreUntil = 0
  self.frame = frame
  frame:SetWidth(spec.width)
  frame:SetHeight(spec.height)

  local function Ask(name, ...)
    local ok, answer = pcall(host[name], ...)
    return ok and answer or nil
  end

  local function Put(to, at, x, y)
    if relative == to and point == at and putX == x and putY == y then return end
    relative, point, putX, putY = to, at, x, y
    frame:ClearAllPoints()
    frame:SetPoint("TOP", to, at, x, y)
  end

  -- Its size on the screen.
  local function Drawn() return frame:GetWidth() * size / 100, frame:GetHeight() * size / 100 end

  -- The middle and the top of its automatic place, in the units of the screen; then whether it is
  -- above the panel, for want of room below, and how far aside to stay on the screen.
  local function Spot(width, height)
    if not panel then return width / 2, height - top end
    local wide, high = Drawn()
    local ratio = Scale(panel)
    local x, y = panel:GetCenter(), panel:GetBottom()
    if not x or not y then return width / 2, height - top end
    x, y = x * ratio, y * ratio - GAP
    local above = y < high and over ~= nil
    if above then y = over:GetTop() * Scale(over) + spec.above + high end
    local inside = Hold.Clamp(x, wide / 2, width - wide / 2)
    return inside, y, above, inside - x
  end

  -- Attached to the panel, so that it follows it at once.
  local function Automatic(width, height)
    local ratio = size / 100
    local x, y, above, aside = Spot(width, height)
    if above then Put(over, "TOP", aside / ratio, spec.above / ratio + frame:GetHeight())
    elseif aside then Put(panel, "BOTTOM", aside / ratio, -GAP / ratio)
    else Put(UIParent, "TOP", 0, -top / ratio) end
    default.x, default.y = (x - width / 2) / ratio, (y - height) / ratio
  end

  -- Without unrealUI: as shares of the screen, its middle and its top.
  local function Own(width, height)
    local preferences = UH.Preferences()
    local x, y = preferences[spec.key .. "X"], preferences[spec.key .. "Y"]
    if type(x) ~= "number" or type(y) ~= "number" then return nil end
    local wide, high = Drawn()
    return Hold.Clamp(x * width, wide / 2, width - wide / 2), Hold.Clamp(y * height, high, height - (spec.head or 0))
  end

  local function Keep(x, y, width, height)
    local preferences = UH.Preferences()
    if not preferences then return end
    local autoX, autoY = Spot(width, height)
    if math.abs(x - autoX) <= NEAR and math.abs(y - autoY) <= NEAR then
      preferences[spec.key .. "X"], preferences[spec.key .. "Y"] = nil, nil
    else
      preferences[spec.key .. "X"], preferences[spec.key .. "Y"] = Hold.Share(x, width), Hold.Share(y, height)
    end
  end

  -- Once, when unrealUI has read its profile. A place chosen without it is given to it.
  local function Join(width, height)
    if host or refused or dragging then return end
    local ui = Hold.Host(CALLS)
    if not ui then return end
    local x, y = Own(width, height)
    relative = nil
    local ok, entry = pcall(ui.RegisterMover, spec.mover, frame, { label = UH.L(spec.label), default = default,
      visible = spec.Visible, inputStrata = "HIGH", scalable = true, resettable = true, resetScale = true })
    if not ok or type(entry) ~= "table" then
      refused = true
      return
    end
    host = ui
    size = Ask("GetMoverScale", spec.mover) or 100
    if x and not Ask("GetPosition", spec.mover) then
      Ask("SavePosition", spec.mover, "TOP", "BOTTOMLEFT", x * 100 / size, y * 100 / size)
      Ask("ReapplyMoverPosition", frame)
    end
    if x and Ask("GetPosition", spec.mover) then
      local preferences = UH.Preferences()
      preferences[spec.key .. "X"], preferences[spec.key .. "Y"] = nil, nil
    end
  end

  -- With a new size unrealUI keeps the place it had: one that was automatic stays so. Not one that
  -- was moved since.
  local function Resized(position, percent)
    local ratio = size / percent
    return position.point == "TOP" and position.relativePoint == "TOP" and math.abs(position.x - default.x * ratio) <= 2
      and math.abs(position.y - default.y * ratio) <= 2
  end

  local function Hosted(width, height)
    local position, percent = Ask("GetPosition", spec.mover), Ask("GetMoverScale", spec.mover) or 100
    if position and self.automatic and percent ~= size and Resized(position, percent) then
      Ask("ClearPosition", spec.mover)
      position = nil
    end
    if percent ~= size or self.automatic ~= (position == nil) then relative = nil end
    size, self.automatic = percent, position == nil
    if not self.automatic then return end
    -- unrealUI may have put it back on its numbers, where it no longer follows the panel. Not while
    -- its Edit Mode may be dragging it.
    if not self.Editing() then relative = nil end
    Automatic(width, height)
  end

  function self.Editing() return host ~= nil and Ask("IsUnlocked") and true or false end
  function self.Ratio() return size / 100 end

  -- under: the panel to stand under, nil for none; above: whose top counts when there is no room
  -- under it; high: how far under the top of the screen without one.
  function self.Refresh(under, above, high)
    local width, height = Hold.Screen()
    if not width or not UH.Preferences() then return end
    panel, over, top = under, above, high or spec.top
    Join(width, height)
    self.Mouse()
    if object and not object:IsShown() then Hold.End(object) end
    if dragging or object and Hold.Moving(object) then return end
    if settling > 0 then settling, relative = settling - 1, nil end
    if host then return Hosted(width, height) end
    local x, y = Own(width, height)
    self.automatic = x == nil
    if x then Put(UIParent, "BOTTOMLEFT", x, y) else Automatic(width, height) end
  end

  function self.Size(width, height)
    if frame:GetWidth() ~= width then frame:SetWidth(width) end
    if frame:GetHeight() ~= height then frame:SetHeight(height) end
  end

  -- What stands on it. After it is shown: SetPoint on a hidden frame does not always take.
  function self.Attach()
    object:ClearAllPoints()
    object:SetPoint("TOP", frame, "TOP", 0, 0)
  end

  -- A button of the game answers to the mouse; a panel does only while it can be moved.
  function self.Mouse()
    if not object then return end
    local on
    if plain then on = not host and (not Window.Kit.Mobile() or not UH.Locked()) else on = not self.Editing() end
    if self.mouse ~= on then
      self.mouse = on
      object:EnableMouse(on)
    end
  end

  -- On PC the move starts after 15 pixels, so that a click stays a click. A first start and stop
  -- give the frame a fresh anchor, and any end can be missed (ui/window.lua).
  local function Drag()
    if dragging or host then return end
    dragging = true
    frame:SetMovable(true)
    frame:StartMoving()
    frame:StopMovingOrSizing()
    frame:StartMoving()
  end
  local function Drop()
    if not dragging then return end
    dragging, relative, ignoreUntil = nil, nil, GetTime() + GRACE
    frame:StopMovingOrSizing()
    local x, y = frame:GetCenter()
    local width, height = Hold.Screen()
    if x and y and width then Keep(x, y + frame:GetHeight() / 2, width, height) end
    self.Refresh(panel, over, top)
  end

  -- button: a Button, the only frame told of a drag. Tap: what a click does, nil for a panel.
  function self.Hold(button, Tap)
    object, plain = button, Tap == nil
    if Window.Kit.Mobile() then
      button.Tap = Tap
      button.Locked = function() return host ~= nil or UH.Locked() end
      button.Glow = function(alpha) button:SetAlpha(alpha) end
      button.Put = function(x, y)
        relative = nil
        frame:ClearAllPoints()
        frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
      end
      button.Save = function(x, y)
        local width, height = Hold.Screen()
        if width then Keep(x * width, y * height + frame:GetHeight() / 2, width, height) end
      end
      Hold.Movable(button)
    else
      button:RegisterForDrag("LeftButton")
      button:SetScript("OnDragStart", Drag)
      button:SetScript("OnDragStop", Drop)
      button:SetScript("OnMouseUp", Drop)
      button:SetScript("OnHide", Drop)
      if Tap then
        button:SetScript("OnClick", function()
          if not dragging and GetTime() >= ignoreUntil then Tap() end
        end)
      end
    end
    self.mouse = nil
    self.Mouse()
  end

  Put(UIParent, "TOP", 0, -spec.top)
  return self
end
