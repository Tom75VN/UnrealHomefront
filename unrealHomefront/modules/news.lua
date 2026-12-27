local UH = UnrealHomefront

-- What was heard from the other players and told to them, for the drawer of the window
-- (ui/news.lua). Counted by core/messages.lua; nothing is sent or saved for it, and no
-- rule reads it.
local News = {}
UH.News = News

News.WINDOW = 60          -- seconds kept, one place for each
News.RECENT = 900         -- the longest pause of a player who has something to tell (rules/sync.lua)
local MAX_PLAYERS = 200

local received, sent, stamps = {}, {}, {}
local heard, heardCount, lastAt = {}, 0, nil

-- The place of this second, emptied when it last served an older one.
local function Slot(now)
  local second = math.floor(now)
  local index = second % News.WINDOW + 1
  if stamps[index] ~= second then stamps[index], received[index], sent[index] = second, 0, 0 end
  return index
end

function News.Heard(bytes, sender, now)
  local index = Slot(now)
  received[index] = received[index] + bytes
  lastAt = now
  if not heard[sender] then
    if heardCount >= MAX_PLAYERS then
      local oldest
      for name, at in pairs(heard) do if not oldest or at < heard[oldest] then oldest = name end end
      heard[oldest], heardCount = nil, heardCount - 1
    end
    heardCount = heardCount + 1
  end
  heard[sender] = now
end

function News.Told(bytes, now)
  local index = Slot(now)
  sent[index] = sent[index] + bytes
end

local joinedAt   -- since when the character is with the others
UH.EverySecond(function(now) joinedAt = UH.Connected() and (joinedAt or now) or nil end)

-- From 1, news just came, through 0.5 after RECENT, to 0 after twice that or away from the
-- others; and the age of the last news, nil since the login. Who just joined starts at 0.5.
function News.Health(now)
  local age = lastAt and math.max(0, now - lastAt)
  if not joinedAt then return 0, age end
  local waited = math.min(age or math.huge, now - joinedAt + News.RECENT)
  return math.max(0, math.min(1, 1 - waited / (2 * News.RECENT))), age
end

-- How many players were heard lately; the others are forgotten.
function News.Players(now)
  for name, at in pairs(heard) do
    if now - at > News.RECENT then heard[name], heardCount = nil, heardCount - 1 end
  end
  return heardCount
end

-- Adds to names those heard since that time.
function News.Since(from, names)
  for name, at in pairs(heard) do if at >= from then names[name] = true end end
end

-- Writes the last whole seconds, oldest first, in two lists; returns the busiest one.
function News.Fill(into, out, now)
  local first, peak = math.floor(now) - News.WINDOW, 0
  for place = 1, News.WINDOW do
    local second = first + place - 1
    local index = second % News.WINDOW + 1
    local known = stamps[index] == second
    into[place], out[place] = known and received[index] or 0, known and sent[index] or 0
    peak = math.max(peak, into[place] + out[place])
  end
  return peak
end
