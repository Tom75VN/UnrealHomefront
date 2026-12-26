local UH = UnrealHomefront
local S = UH.Settings.played

-- Whether the character was played on another device, or without the addon, since
-- this one last played it: the server keeps its total play time. When the total is
-- the last one known here, nobody played it meanwhile, and an action in its name
-- that this device did not make is false (Denials in rules/sync.lua). In doubt it
-- was played elsewhere: nothing is then put aside.
--
-- character.played = { total }: kept up to date every second, since what is written
-- during PLAYER_LOGOUT is lost on a /reload.
local Played = {}
UH.Played = Played

local REPLY_SECONDS, TRIES = 15, 3
local HIDE_SECONDS, AFTER_SECONDS = 4, 1   -- the chat windows, without and after a reply
local CHAT_WINDOWS = 7

local first              -- GetTime of the first frame; it reads 0 before
local total, totalAt     -- the last reply
local askedAt, waiting, tries = nil, false, 0
local answer, unseen     -- "no", "yes" or "unknown"; seconds played that we did not see
local hidden

-- The game writes the play time in the chat at every request. The windows that
-- listen to it stop for a moment, and only those start again.
local function Hide()
  if hidden then return end
  hidden = {}
  for index = 1, CHAT_WINDOWS do
    local window = getglobal("ChatFrame" .. index)
    if window then
      local known, listening = pcall(window.IsEventRegistered, window, "TIME_PLAYED_MSG")
      if not known then listening = index == 1 end
      if listening and pcall(window.UnregisterEvent, window, "TIME_PLAYED_MSG") then hidden[#hidden + 1] = window end
    end
  end
end

local function Show()
  for _, window in ipairs(hidden or {}) do window:RegisterEvent("TIME_PLAYED_MSG") end
  hidden = nil
end

local function Ask(now)
  askedAt, waiting, tries = now, true, tries + 1
  Hide()
  RequestTimePlayed()
end

local function Keep()
  local character = answer and total and UH.Character()
  if character then character.played = { total = total + GetTime() - totalAt } end
end

-- Compares with what this device knew, once per login.
local function Compare(character)
  local last = type(character.played) == "table" and tonumber(character.played.total)
  local result = "unknown"
  if total and last then
    unseen = total - last - (totalAt - first)
    -- The server counts whole seconds. Less than before is another character.
    result = unseen >= -2 and unseen <= S.marginSeconds and "no" or "yes"
  end
  if UH.Network.Alone(result == "no") then answer = result end
end

UH.On("TIME_PLAYED_MSG", function(value)
  if type(value) ~= "number" or not first then return end
  total, totalAt, waiting, tries = value, GetTime(), false, 0
end)

UH.EverySecond(function(now)
  if now <= 0 then return end
  first = first or now
  if hidden and (not waiting and now - totalAt >= AFTER_SECONDS or now - askedAt >= HIDE_SECONDS) then Show() end
  local character = UH.Character()
  if not character then return end
  local can = type(RequestTimePlayed) == "function"
  if can and waiting and now - askedAt >= REPLY_SECONDS then
    if tries < TRIES then Ask(now) else waiting, tries = false, 0 end
  elseif can and not waiting and (not askedAt or now - askedAt >= S.askSeconds) then
    Ask(now)
  end
  -- What another device told of our actions comes first.
  if not answer and not waiting and not UH.Cloud.Pending() then Compare(character) end
  Keep()
end)
UH.On("PLAYER_LOGOUT", Keep)

-- For /uh status.
function Played.Status()
  if not answer then return "not known yet" end
  return answer .. (unseen and string.format(" (%.0f s unseen)", unseen) or "")
end
