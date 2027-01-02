local UH = UnrealHomefront

-- Tells a player whose addon is outdated, as Warfront does. Each one says its version on
-- joining the others; those who have a later one answer an older one. A version is only
-- what someone claims: it needs two players, and only ever shows a warning.
-- The line also tells the faction, for the players online (modules/online.lua), and comes back
-- every REMIND seconds: a player with nothing new to tell would otherwise stay silent.
local Version = {}
UH.Version = Version

local KEEP_SECONDS = 30 * 86400          -- a version or a player nobody hears again is forgotten
local REPEAT_SECONDS = 3600              -- the warning in the chat
local GAP = 60                           -- between two lines of one player
local REPLY_DELAY, REPLY_SPREAD = 1, 8   -- an answer waits for those of the others:
local REPLIES = 2                        -- two are enough, being the proof needed
local MAX_SENDERS = 32
local REMIND, REMIND_SPREAD = 1500, 600  -- from our last line, so 30 minutes on average

-- [player] = { version, level, at }: those with a later version, kept in the save, since
-- the two needed are seldom met in one session.
local senders, senderCount = {}, 0
local restored, confirmed, warnedAt = false, false, nil
local connected, toTell, toldAt = false, false, nil
local replyAt, repliedAt, replies = nil, nil, 0
local remindAt

local function Parts(text)
  local _, _, a, b, c = string.find(type(text) == "string" and text or "", "^(%d%d?%d?)%.(%d%d?%d?)%.(%d%d?%d?)$")
  return tonumber(a), tonumber(b), tonumber(c)
end

-- Above 0 when a is later than b, 0 when equal; nil when one is not a version.
function Version.Compare(a, b)
  local a1, a2, a3 = Parts(a)
  local b1, b2, b3 = Parts(b)
  if not a1 or not b1 then return nil end
  return a1 ~= b1 and a1 - b1 or a2 ~= b2 and a2 - b2 or a3 - b3
end

-- Chat ------------------------------------------------------------------------------

-- Version.newest, Version.newestLevel: the latest known, nil when ours is.
local function Warn(now)
  local key = Version.newestLevel > UH.level and "UPDATE_ALONE" or "UPDATE_READY"
  UH.Window.Chat("|cffff4040" .. string.format(UH.L(key), UH.version, Version.newest) .. "|r")
  warnedAt = now
  UnrealSettings.AnnounceUpdate("homefront", Version.newest)
end

-- The window the Unreal addons share (libs/UnrealSettings/Update.lua), once for each version.
UnrealSettings.WatchUpdates("homefront", {
  version = function() return UH.version end,
  language = function() return UH.Language() end,
  noticed = function()
    local saved = UH.Updates()
    return saved and saved.shown
  end,
  remember = function(version)
    local saved = UH.Updates()
    if saved then saved.shown = version end
  end,
})

-- For the window.
function Version.Notice()
  return Version.newest and string.format(UH.L("UPDATE_SHORT"), Version.newest) or nil
end

-- Known versions ----------------------------------------------------------------------

-- The latest version two players have or exceed, with the lowest level among them.
local function Supported()
  local best, bestLevel
  for _, a in pairs(senders) do
    if not best or Version.Compare(a.version, best) > 0 then
      local count, low = 0, nil
      for _, b in pairs(senders) do
        if Version.Compare(b.version, a.version) >= 0 then
          count, low = count + 1, math.min(low or b.level, b.level)
        end
      end
      if count >= 2 then best, bestLevel = a.version, low end
    end
  end
  return best, bestLevel
end

local function Note(version, level, sender, now)
  local seen = senders[sender]
  if not seen then
    if senderCount >= MAX_SENDERS then
      local oldest
      for name, entry in pairs(senders) do if not oldest or entry.at < senders[oldest].at then oldest = name end end
      senders[oldest], senderCount = nil, senderCount - 1
    end
    seen, senderCount = { version = version, level = level }, senderCount + 1
    senders[sender] = seen
  elseif Version.Compare(version, seen.version) > 0 then
    seen.version, seen.level = version, level
  end
  seen.at = time()
  local best, bestLevel = Supported()
  local order = best and (not Version.newest and 1 or Version.Compare(best, Version.newest))
  local saved = UH.Updates()
  if not order or order < 0 or order == 0 and confirmed then return end
  confirmed = true
  if order > 0 then Version.newest, Version.newestLevel = best, bestLevel end
  if saved then saved.version, saved.level, saved.at = Version.newest, Version.newestLevel, time() end
  if order > 0 then Warn(now) end
end

local function Usable(entry)
  if type(entry) ~= "table" or type(entry.level) ~= "number" or type(entry.at) ~= "number" then return false end
  local newer, age = Version.Compare(entry.version, UH.version), time() - entry.at
  return newer and newer > 0 and age >= 0 and age <= KEEP_SECONDS
end

-- What was known before this login: forgotten once installed, or after KEEP_SECONDS.
local function Restore()
  local saved = UH.Updates()
  if not saved then return end
  restored = true
  if type(saved.senders) ~= "table" then saved.senders = {} end
  senders, senderCount = saved.senders, 0
  for name, entry in pairs(senders) do
    if type(name) == "string" and senderCount < MAX_SENDERS and Usable(entry) then
      senderCount = senderCount + 1
    else
      senders[name] = nil
    end
  end
  if Usable(saved) then
    Version.newest, Version.newestLevel = saved.version, saved.level
  else
    saved.version, saved.level, saved.at = nil, nil, nil
  end
end

-- Messages ----------------------------------------------------------------------------

-- flag: "A" asks for the later versions, "R" asks nothing.
local function Tell(flag, now, done)
  local side = UH.Core() and UH.Core().Faction()
  local before = remindAt
  -- Set first: done may be called at once.
  remindAt = now + REMIND + math.random() * REMIND_SPREAD
  if UH.SendVersion(UH.version .. "," .. UH.level .. "," .. flag .. (side and "," .. side or ""), done) then return true end
  remindAt = before
  return false
end

function Version.Hear(body, sender, now)
  if not restored then return end
  local _, _, version, level, flag, rest = string.find(body, "^([%d%.]+),(%d%d?),([AR])(.*)$")
  local order = version and Version.Compare(version, UH.version)
  if not order or rest ~= "" and string.sub(rest, 1, 1) ~= "," then return end
  local side = string.match(rest .. ",", "^,([AH]),")
  if side then UH.Online.Told(sender, side) end
  if order > 0 then Note(version, tonumber(level), sender, now) end
  if order >= 0 then
    replies = replies + 1
    if replies >= REPLIES then replyAt = nil end
  elseif flag == "A" and not replyAt and not (repliedAt and now - repliedAt < GAP) then
    replyAt, replies = now + REPLY_DELAY + math.random() * REPLY_SPREAD, 0
  end
end

UH.EverySecond(function(now)
  if not restored then Restore() end
  if not restored then return end
  if Version.newest and not (warnedAt and now - warnedAt < REPEAT_SECONDS) then Warn(now) end
  local before = connected
  connected = UH.Connected()
  if not connected then return end
  toTell = toTell or not before
  if toTell and not (toldAt and now - toldAt < GAP) then
    if Tell("A", now, function(left) if not left then toTell = true end end) then toTell, toldAt = false, now end
  end
  if replyAt and now >= replyAt and Tell("R", now) then replyAt, repliedAt = nil, now end
  if remindAt and now >= remindAt then Tell("R", now, function(left) if not left then remindAt = now + GAP end end) end
end)
