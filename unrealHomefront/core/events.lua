local UH = UnrealHomefront

local MAX_ERRORS = 20
UH.errors = {}

local function Run(scope, callback, ...)
  local ok, err = pcall(callback, ...)
  if ok then return end
  UH.errors[#UH.errors + 1] = scope .. ": " .. tostring(err)
  if #UH.errors > MAX_ERRORS then table.remove(UH.errors, 1) end
end
UH.Run = Run

-- WorldFrame, not UIParent: the full-screen map hides UIParent and would stop
-- the ticks. Homefront has its own frame because Core may be missing.
local listeners, ticks = {}, {}
local frame = CreateFrame("Frame", "UnrealHomefrontEvents", WorldFrame)
frame:SetScript("OnEvent", function(_, event, ...)
  for _, callback in ipairs(listeners[event] or {}) do Run(event, callback, ...) end
end)

-- callback receives the values of the event, without its name.
function UH.On(event, callback)
  if not listeners[event] then
    listeners[event] = {}
    frame:RegisterEvent(event)
  end
  table.insert(listeners[event], callback)
end

-- callback(now) about once a second.
function UH.EverySecond(callback)
  ticks[#ticks + 1] = callback
end

local last
frame:SetScript("OnUpdate", function()
  local now = GetTime()
  if last and now - last < 1 and now >= last then return end
  last = now
  for _, callback in ipairs(ticks) do Run("tick", callback, now) end
end)
