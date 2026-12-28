local UH = UnrealHomefront

-- The Android app is outdated: a small window (ui/companion.lua), once a day at most, and a
-- word in the window until it is updated. Android never updates it alone. That app needs
-- Warfront, which tells the player itself since it has Warfront.CompanionUpdate: then only
-- its answer is read here, so that nobody sees two windows. The companion of a PC updates
-- itself.
--
-- The app writes for the game, in its copy loaded on demand: WarfrontCloud.ack.n, the number
-- of the link it answers, and since 0.4.0 WarfrontApp = { version, update = "0.5.0" or nil }.
-- UnrealHomefrontDB.webSync.app = { due = true, version = "0.5.0" or nil, askedAt }.
local Companion = {}
UH.Companion = Companion

local DAY = 86400
local PATIENCE = 120        -- how long an answer to the login link is waited for

local function Warfronts() return type(Warfront) == "table" and type(Warfront.CompanionUpdate) == "table" and Warfront.CompanionUpdate end

-- The number of the link the app answered last, or nil without the app.
local function Answered()
  local cloud = WarfrontCloud
  if type(cloud) ~= "table" or cloud.schema ~= 1 or cloud.native ~= true then return nil end
  return type(cloud.ack) == "table" and tonumber(cloud.ack.n) or nil
end

local function Phone() return UH.Core() ~= nil and UH.Core().Mobile() and true or false end

local function Saved()
  local save = UH.WebSave()
  if not save then return nil end
  if type(save.app) ~= "table" then save.app = {} end
  return save.app
end

-- True while the app of this phone is outdated, then the version to install when known.
function Companion.Due()
  if not Phone() then return false end
  local theirs = Warfronts()
  if theirs then
    local ok, due, version = pcall(theirs.Due, theirs)
    return ok and due == true, ok and due == true and version or nil
  end
  local saved = Answered() and Saved()
  if not saved or saved.due ~= true then return false end
  return true, UH.Version.Compare(saved.version, saved.version) and saved.version or nil
end

-- For the window.
function Companion.Notice() return Companion.Due() and UH.L("APP_NOTICE") or nil end

local before, waitUntil      -- the last answer when the login link left
local asking = false

-- The login link leaves for the app (modules/web.lua).
function Companion.Wait(now)
  if not Warfronts() and Answered() then before, waitUntil = Answered(), now + PATIENCE end
end

local function Read()
  local saved, app = Saved(), WarfrontApp
  if not saved then return end
  local update = type(app) == "table" and app.update or nil
  local order = update and UH.Version.Compare(update, app.version or "0.0.0")
  saved.due = (type(app) ~= "table" or order ~= nil and order > 0) and true or nil
  saved.version = saved.due and update or nil
  local last, today = tonumber(saved.askedAt), time()
  asking = saved.due == true and not (last and today >= last and today - last < DAY)
end

local function Up(frame)
  local shown = type(frame) == "table" and frame.IsShown and frame:IsShown()
  return shown and shown ~= 0 and true or false
end

local function Busy()
  local fighting = UnitAffectingCombat and UnitAffectingCombat("player")
  return fighting and fighting ~= 0 or not Up(UIParent) or Up(UnrealSettingsUpdate) or Up(UnrealHomefrontLate)
    or UnrealSettings.LikesShown()
end

UH.EverySecond(function(now)
  if waitUntil then
    local answer = Answered()
    if answer and answer ~= before then
      waitUntil = nil
      Read()
    elseif now > waitUntil then
      waitUntil = nil
    end
  end
  if not asking or Busy() then return end
  asking = false
  Saved().askedAt = time()   -- first: a window that fails does not come back at each login
  UH.Window.CompanionUpdate(select(2, Companion.Due()))
end)
