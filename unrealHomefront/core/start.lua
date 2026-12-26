local UH = UnrealHomefront

-- The Core functions this version calls (UnrealCore.api).
UH.coreApi = 15

-- Core when it can be used. Otherwise nil and the text to show, or nil alone
-- while the game is still loading.
function UH.Core()
  local core = UnrealCore
  if type(core) ~= "table" or type(core.api) ~= "number" then return nil, "CORE_MISSING" end
  if core.api < UH.coreApi then return nil, "CORE_OUTDATED" end
  local backend, reason = core.Backend()
  if not backend then return nil, reason == "outdated" and "WARFRONT_OUTDATED" or nil end
  return core
end

UH.On("PLAYER_ENTERING_WORLD", function()
  local _, problem = UH.Core()
  if problem and problem ~= UH.told then
    UH.told = problem
    DEFAULT_CHAT_FRAME:AddMessage("|cffff4040" .. UH.L(problem) .. "|r")
  end
end)
