local UH = UnrealHomefront

-- One line: "UH1:<kind>,<fields>", kind being one capital letter. A player at
-- another level is ignored: raise it with every change of a line, a rule, a
-- setting or the world data, since each player computes the economy alone.
local PREFIX = "UH1"
local CHANNEL = "Homefront"    -- joined and hidden by Core
-- "UHV1:<version>,<level>,<A or R>" (modules/version.lua): apart, because every level must
-- understand it. Never change it; a later version may only add fields at the end.
local VERSIONS = "UHV1"
UH.level = tonumber(string.match(PREFIX, "%d+$"))

local handlers = {}
local listening = false

-- handler(fields, sender, now), fields being the text after the kind.
function UH.OnMessage(kind, handler)
  handlers[kind] = handler
end

local function Send(prefix, body, done)
  local core = UH.Core()
  if not core or not listening then return false, "not ready" end
  return core.Send(prefix, body, function(left, reason)
    if left then UH.News.Told(#prefix + 1 + #body, GetTime()) end
    if done then done(left, reason) end
  end)
end

-- True when the line was taken, or false and why. done(false) says later that it
-- did not leave after all.
function UH.Send(kind, fields, done) return Send(PREFIX, kind .. "," .. fields, done) end
function UH.SendVersion(fields, done) return Send(VERSIONS, fields, done) end

-- Whether the character is in the channel, so with the other players.
function UH.Connected()
  local core = listening and UH.Core()
  return core and core.Connected(PREFIX) or false
end

-- Asks for the channel again when the character is not in it.
function UH.Connect()
  local core = listening and UH.Core()
  if core then core.Connect(PREFIX) end
end

-- As soon as Core is loaded, before the character is known: from then on the channel is
-- kept out of the chat. Core may load after this file.
local function Listen()
  local core = UnrealCore
  if listening or type(core) ~= "table" or type(core.api) ~= "number" or core.api < UH.coreApi then return end
  core.Listen(PREFIX, function(body, sender, now)
    local _, _, kind, fields = string.find(body, "^(%u),(.*)$")
    -- An error of ours is kept for /uh status.
    if not kind or not handlers[kind] then return end
    UH.News.Heard(#PREFIX + 1 + #body, sender, now)
    UH.Run("message", handlers[kind], fields, sender, now)
  end, CHANNEL)
  core.Listen(VERSIONS, function(body, sender, now)
    UH.News.Heard(#VERSIONS + 1 + #body, sender, now)
    UH.Run("version", UH.Version.Hear, body, sender, now)
  end, CHANNEL)
  listening = true
end
Listen()
UH.On("ADDON_LOADED", Listen)
UH.EverySecond(Listen)
