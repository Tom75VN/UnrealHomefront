local UH = UnrealHomefront

-- The monsters the character or its group kills. Measured in game on 2026-12-24
-- (monsterkill.v1): PARTY_KILL comes once for each monster the character kills, once
-- for the one a group member killed after both had hit it, and never for those of
-- strangers. One never hit by the character, and a dungeon, are not measured yet.
local Kills = {}
UH.Kills = Kills

local SAME = 60                  -- seconds during which a monster dies only once: when
                                 -- it comes back later, it may have the same GUID
local MOST_KNOWN = 200
local died, deaths = {}, 0       -- [GUID] = when
local grey, known = {}, 0        -- [GUID], for the monsters seen
local kinds = {}                 -- [creature] = whether the last one seen was grey
local listeners = {}

local function Yes(value) return value == 1 or value == true end

-- The number of its creature when the GUID is a monster's, or nil.
local function Creature(guid)
  if type(guid) ~= "string" or string.sub(guid, 3, 6) ~= "F130" then return nil end
  return tonumber(string.sub(guid, 7, 12), 16)
end

-- Whether a monster is grey can only be asked while it is looked at.
local function See(unit)
  if not UnitExists(unit) then return end
  local guid = UnitGUID(unit)
  local creature = Creature(guid)
  if not creature then return end
  if grey[guid] == nil then
    if known >= MOST_KNOWN then grey, known = {}, 0 end
    known = known + 1
  end
  grey[guid] = Yes(UnitIsTrivial(unit))
  kinds[creature] = grey[guid]
end

-- To call every second where kills count.
local UNITS = { "target", "mouseover", "pettarget", "party1target", "party2target", "party3target", "party4target" }
function Kills.Look()
  for index = 1, #UNITS do See(UNITS[index]) end
end

-- "party" in a dungeon, another word in another instance, nil outside.
function Kills.Instance()
  local inside, kind = IsInInstance()
  return Yes(inside) and (kind or "unknown") or nil
end

-- callback(creature, trivial). A monster never seen is not grey: the player loses
-- nothing to a doubt.
function Kills.On(callback) listeners[#listeners + 1] = callback end

UH.On("COMBAT_LOG_EVENT_UNFILTERED", function(_, event, _, _, _, guid)
  if event ~= "PARTY_KILL" then return end
  local creature, now = Creature(guid), GetTime()
  if not creature or died[guid] and now - died[guid] < SAME then return end
  if deaths >= MOST_KNOWN then died, deaths = {}, 0 end
  died[guid], deaths = now, deaths + 1
  Kills.Look()
  local trivial = grey[guid]
  if trivial == nil then trivial = kinds[creature] or false end
  for _, callback in ipairs(listeners) do UH.Run("kill", callback, creature, trivial) end
end)
UH.On("PLAYER_TARGET_CHANGED", function() See("target") end)
