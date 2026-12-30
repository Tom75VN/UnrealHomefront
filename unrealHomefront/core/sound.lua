local UH = UnrealHomefront

-- The sounds of the addon. One thing done makes one sound: what is asked for during a frame waits
-- for its end, and only the one that says the most is heard. A sale by a button is coins, not a click.
local Sound = {}
UH.Sound = Sound

local FOLDER = "Interface\\AddOns\\unrealHomefront\\media\\Sounds\\"
-- open and close are for what slides, the drawer of the news: the window shows at once, with "page".
local FILES = { open = "LeftGlueScreenPopUpShort", close = "LeftGlueScreenPopDownShort" }   -- the others: their name
-- From the least to the most important. seconds: how long an event is heard.
local ORDER = { "tick", "click", "page", "close", "open", "refuse", "goods", "contract", "coins", "delivered", "refugees",
  "success", "hunt", "banquet", "business", "failed" }
local SECONDS = { goods = 1.1, contract = 1.9, coins = 1.3, delivered = 2.5, refugees = 2.7, success = 2.7, hunt = 2.9,
  banquet = 3.5, business = 2.8, failed = 2.9 }
-- They often come just after a greater one, the business bought or the hunt, and would cover it.
local FOLLOWS = { refugees = true, success = true, banquet = true }
local TICK = 0.06   -- seconds between two of a slider, which may change at every frame

local rank = {}
for index, name in ipairs(ORDER) do rank[name] = index end

local waiting
local playing, ends = 0, 0   -- the rank of the event heard, and until when
local ticked = 0

local frame = CreateFrame("Frame", "UnrealHomefrontSound", WorldFrame)   -- as core/events.lua

-- On unless the player turned them off, the same for every character.
function Sound.On()
  local preferences = UH.Preferences()
  return not preferences or preferences.sounds ~= false
end

local function Play()
  frame:SetScript("OnUpdate", nil)
  local name, now = waiting, GetTime()
  waiting = nil
  if not name or not Sound.On() then return end
  if FOLLOWS[name] and now < ends and rank[name] < playing then return end
  if SECONDS[name] and (now >= ends or rank[name] >= playing) then playing, ends = rank[name], now + SECONDS[name] end
  PlaySoundFile(FOLDER .. (FILES[name] or name) .. ".wav")
end

function Sound.Play(name)
  if waiting and rank[waiting] >= rank[name] then return end
  if name == "tick" then
    local now = GetTime()
    if now >= ticked and now - ticked < TICK then return end
    ticked = now
  end
  if not waiting then frame:SetScript("OnUpdate", Play) end
  waiting = name
end

-- Another page, only when a button asked for it: a page may also change by itself.
function Sound.Page()
  if waiting == "click" then waiting = "page" end
end

function Sound.Set(on)
  local preferences = UH.Preferences()
  if not preferences then return end
  if on then preferences.sounds = nil else preferences.sounds = false end
  if on then Sound.Play("click") end
end
