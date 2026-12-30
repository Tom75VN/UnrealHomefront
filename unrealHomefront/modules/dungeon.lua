local UH = UnrealHomefront
local L = UH.L
local S = UH.Settings.supplies
local D = UH.Dungeons

-- Supplies are earned in dungeons (GDD 8), for each monster, each boss and the
-- last one; a capture in Warfront gives some too (modules/capture.lua). Every player of the group earns all of them, each addon counting for its
-- own player; a grey monster gives none. Saved in the character: dungeons = the last
-- visits, the latest first, { name, units, at, open = still inside, done = its last
-- boss killed }.
local Dungeon = {}
UH.Dungeon = Dungeon

local KEPT = 5
local BACK = 1800                -- seconds to come back, after a death, to the same visit

local fights = {}                -- [fight] = the creatures of it killed so far
local full                       -- already told that no more can be carried

-- Those of one fight count as one boss, the first to die. The same creature again is
-- a new fight.
local function Worth(creature)
  if D.nothing[creature] then return 0 end
  local fight = D.boss[creature]
  if not fight then return S.trash end
  local killed = fights[fight]
  if killed and not killed[creature] then
    killed[creature] = true
    return 0
  end
  fights[fight] = { [creature] = true }
  if D.last[fight] then return S.boss + S.finish, true end
  return S.boss
end

local function Number(value)
  value = tonumber(value)
  return value and value >= 0 and value < 1e12 and math.floor(value) or 0
end

-- The last visits, the latest first. A damaged one is dropped.
function Dungeon.Visits()
  local character = UH.Character()
  if not character then return {} end
  local list = {}
  for _, visit in ipairs(type(character.dungeons) == "table" and character.dungeons or {}) do
    if #list < KEPT and type(visit) == "table" and type(visit.name) == "string" and Number(visit.units) > 0 then
      list[#list + 1] = visit
    end
  end
  character.dungeons = list
  return list
end

local function Visit()
  local visits, name, now = Dungeon.Visits(), GetRealZoneText() or "", UH.Network.Now() or 0
  local visit = visits[1]
  if visit and visit.name == name and (visit.open or not visit.done and math.abs(now - Number(visit.at)) < BACK) then
    visit.open = true
    return visit
  end
  if visit then visit.open = nil end
  visit = { name = name, units = 0, open = true }
  table.insert(visits, 1, visit)
  visits[KEPT + 1] = nil
  return visit
end

UH.Kills.On(function(creature, trivial)
  if UH.Kills.Instance() ~= "party" or not UH.Character() then return end
  local units, last = 0, nil
  if not trivial then units, last = Worth(creature) end
  Dungeon.latest = string.format("creature %d, %s, %d Supplies", creature, trivial and "grey" or "not grey", units)
  if units < 1 then return end
  if last then UH.Refugees.Cleared() end
  local added = UH.Purse.Gain("Supplies", units)
  if added < units and not full then
    full = true
    UH.Window.Say(string.format(L("GATHER_full"), L("Supplies")))
    UH.Sound.Play("refuse")
  end
  if added < 1 and not last then return end
  local visit = Visit()
  visit.units, visit.at = Number(visit.units) + added, UH.Network.Now() or 0
  visit.done = last or visit.done
end)

UH.EverySecond(function()
  if not UH.Character() then return end
  if UH.Kills.Instance() == "party" then
    UH.Kills.Look()
    return
  end
  full = nil
  local visit = Dungeon.Visits()[1]
  if visit and visit.open then
    visit.open = nil
    UH.Window.Say(string.format(L("DUNGEON_LEFT"), visit.name, UH.Window.Kit.Whole(visit.units)))
  end
end)
