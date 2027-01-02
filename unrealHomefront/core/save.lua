local UH = UnrealHomefront

-- UnrealHomefrontDB = { schema, preferences, updates, webSync, realms = { ["1:NORMAL"] = { characters, mines, factions } } }.
-- Always changed in place, never prepared for the logout: what is written during
-- PLAYER_LOGOUT is lost on a /reload.
local SCHEMA = 1

-- The client may send ADDON_LOADED before or after the login. Nothing is read or
-- created before it: an empty table made too early could replace the real save.
local loaded = false
UH.On("ADDON_LOADED", function(name)
  if type(name) == "string" and string.lower(name) == "unrealhomefront" then loaded = true end
end)

local function Child(parent, key)
  if type(parent[key]) ~= "table" then parent[key] = {} end
  return parent[key]
end

-- The whole save, or nil before it is loaded or when a newer version wrote it, which is
-- then left untouched.
local function Database()
  if not loaded then return nil end
  if type(UnrealHomefrontDB) ~= "table" then UnrealHomefrontDB = {} end
  local db = UnrealHomefrontDB
  if type(db.schema) == "number" and db.schema > SCHEMA then return nil, "newer" end
  db.schema = SCHEMA
  return db
end

-- What the player chose in the settings, the same for every character.
function UH.Preferences()
  local db = Database()
  return db and Child(db, "preferences") or nil
end

-- The latest version players showed (modules/version.lua), the same for every character.
function UH.Updates()
  local db = Database()
  return db and Child(db, "updates") or nil
end

-- What the sync by the web page keeps (modules/web.lua), the same for every character.
function UH.WebSave()
  local db = Database()
  return db and Child(db, "webSync") or nil
end

-- Both tables below are asked many times a frame: once found, each is kept until the
-- next one (GetTime does not move within a frame), as long as Core answers.
local saved, savedAt, character, characterAt

-- The saved table of this realm, or nil when it is not known yet or cannot be read.
function UH.Saved()
  local core, now = loaded and UH.Core(), GetTime()
  if core and now == savedAt then return saved end
  local realm = core and core.Realm()
  if not realm then return nil end
  local db, problem = Database()
  if not db then return nil, problem end
  local found = Child(Child(db, "realms"), realm)
  Child(found, "characters")
  Child(found, "mines")
  saved, savedAt = found, now
  return found
end

-- The settlements, the businesses and the rankings start again at the opening
-- (rules/ledger.lua). What the character holds stays; the Crowns it had put aside come
-- back by themselves (modules/trade.lua).
local function Open(character)
  local opening = UH.Settings.ledger.openingTime
  if (tonumber(character.opened) or 0) >= opening then return end
  character.score, character.carried, character.rank = nil, nil, nil
  character.paid, character.owned, character.mission = nil, nil, nil
  for _, record in pairs(type(character.trade) == "table" and character.trade or {}) do
    if type(record) == "table" then record.paid = 0 end
  end
  character.opened = opening
end

-- The saved table of the character playing; nothing is shared between two.
function UH.Character()
  local realm, now = UH.Saved(), GetTime()
  if realm and now == characterAt then return character end
  local me = realm and UH.Core().Me()
  if not me then return nil end
  character, characterAt = Child(realm.characters, me), now
  Open(character)
  return character
end
