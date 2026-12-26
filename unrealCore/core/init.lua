UnrealCore = UnrealCore or {}
local Core = UnrealCore

Core.version = "0.0.1"
-- Raised when an addon needs a function an older Core lacks. Functions already
-- published keep their meaning: a newer Core always serves an older addon.
Core.api = 15

-- Whether this folder loaded first, shown by /ucore. The order of the client is
-- not measured, so nothing here relies on it.
Core.first = { warfront = Warfront == nil, homefront = UnrealHomefront == nil }

local MAX_ERRORS = 20
Core.errors = {}

function Core.Now()
  return GetTime()
end

function Core.Epoch()
  return time()
end

function Core.Error(scope, message)
  local list = Core.errors
  list[#list + 1] = tostring(scope) .. ": " .. tostring(message)
  if #list > MAX_ERRORS then table.remove(list, 1) end
end

local listeners = {}
local frame = CreateFrame("Frame", "UnrealCoreEvents", UIParent)
frame:SetScript("OnEvent", function(_, event, ...)
  local callbacks = listeners[event]
  for index = 1, callbacks and #callbacks or 0 do
    local ok, err = pcall(callbacks[index], ...)
    if not ok then Core.Error(event, err) end
  end
end)

-- callback receives the values of the event, without its name.
function Core.On(event, callback)
  if not listeners[event] then
    listeners[event] = {}
    frame:RegisterEvent(event)
  end
  local list = listeners[event]
  list[#list + 1] = callback
end
