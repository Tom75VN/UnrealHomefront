local Core = UnrealCore
local Solo = Core.solo

-- Warfront's small gains of the professions, for a player without it: ores and
-- herbs, fish, dishes. The client does not say where a loot comes from: a place
-- stands for a vein or a plant, and gives once in five minutes.
local Professions = {}
Core.Professions = Professions

-- Items by their 1.12 ids: the item classes tell neither ores nor herbs apart.
local GAINS, ITEMS, COOKING = Core.Rules.gains, Core.Rules.items, Core.Rules.cooking
-- A loot window can open twice for one loot.
local PLACE_SECONDS, WINDOW_SECONDS = 300, 2
local MAX_SEEN, MAX_UNTOLD = 64, 20

local kindOf = {}
for kind, ids in pairs(ITEMS) do
  for _, id in ipairs(ids) do kindOf[id] = kind end
end

local seen = {}
local function First(key, seconds)
  local now, count = Core.Now(), 0
  for other, ends in pairs(seen) do
    if ends <= now then seen[other] = nil else count = count + 1 end
  end
  if seen[key] or count >= MAX_SEEN then return false end
  seen[key] = now + seconds
  return true
end

local untold = {}
local function Gain(kind, count)
  local resource = GAINS[kind].resource
  local added = Solo.Add(resource, GAINS[kind].amount * count)
  if added > 0 and #untold < MAX_UNTOLD then untold[#untold + 1] = { resource, added } end
end

-- The oldest gain not told to the player yet: resource, amount; then forgotten.
function Professions.Next()
  local gain = table.remove(untold, 1)
  if gain then return gain[1], gain[2] end
end

local function Active() return Core.Backend() == Solo end

Core.On("LOOT_OPENED", function()
  if not Active() then return end
  local found = {}
  for slot = 1, GetNumLootItems() or 0 do
    local link = GetLootSlotLink(slot)
    local id = type(link) == "string" and string.match(link, "item:(%d+)")
    if id and kindOf[tonumber(id)] then found[kindOf[tonumber(id)]] = true end
  end
  if IsFishingLoot() then
    if found.fish and First("fish", WINDOW_SECONDS) then Gain("fish", 1) end
    return
  end
  if UnitIsDead("target") then return end   -- a corpse
  local kind = found.ore and "ore" or found.herb and "herb"
  if not kind then return end
  local map, x, y = Solo.Position()
  local place = map and map .. ":" .. math.floor(x * 2 + 0.5) .. ":" .. math.floor(y * 2 + 0.5)
  if First(kind .. (place or ""), place and PLACE_SECONDS or WINDOW_SECONDS) then Gain(kind, 1) end
end)

-- What the client writes for "You create: %s.", in any language.
local function Created(text, format)
  if type(format) ~= "string" then return nil end
  local pattern = string.gsub(format, "([%^%$%(%)%.%[%]%*%+%-%?])", "%%%1")
  pattern = string.gsub(string.gsub(pattern, "%%s", "(.+)"), "%%d", "(%%d+)")
  return string.match(text, "^" .. pattern .. "$")
end

local cooking = false
Core.On("TRADE_SKILL_SHOW", function() cooking = true end)
Core.On("TRADE_SKILL_CLOSE", function() cooking = false end)
Core.On("CHAT_MSG_LOOT", function(text)
  if not cooking or type(text) ~= "string" or not Active() then return end
  local item, count = Created(text, LOOT_ITEM_CREATED_SELF_MULTIPLE)
  if not item then item, count = Created(text, LOOT_ITEM_CREATED_SELF), 1 end
  if item and COOKING[GetTradeSkillLine() or ""] then Gain("dish", tonumber(count) or 1) end
end)
