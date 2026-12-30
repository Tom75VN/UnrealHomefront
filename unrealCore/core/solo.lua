local Core = UnrealCore

-- What Core reads by itself when the player does not have Warfront. The same
-- functions as core/warfront.lua, with the same results, so that both kinds of
-- players share one realm, one map and one gathering stock.
local Solo = {}
Core.solo = Solo

local START_SECONDS = 2        -- after the login: Warfront may still be loading
local MIN_LEVEL = Core.Rules.minLevel   -- below it the server refuses the channel
local MAP_ALIASES = Core.Rules.maps
local Store, Channel = Core.Store, Core.Channel

-- After a /reload GetTime() is still 0 in this event: the wait starts at the first
-- frame, in Solo.Ready.
local entered, enteredAt = false, nil
Core.On("PLAYER_ENTERING_WORLD", function() entered = true end)

-- The client answers 1 or nil, sometimes 0.
local function Yes(fn, ...)
  if type(fn) ~= "function" then return false end
  local value = fn(...)
  return value ~= nil and value ~= false and value ~= 0
end

-- Character ----------------------------------------------------------------------------

function Solo.Me()
  local name = UnitName("player")
  if type(name) ~= "string" or name == "" or name == "Unknown" then return nil end
  return name
end

function Solo.Identity(author)
  if type(author) ~= "string" then return nil end
  return string.match(author, "^([^%-]+)")
end

function Solo.Faction()
  local faction = UnitFactionGroup("player")
  return faction == "Alliance" and "A" or faction == "Horde" and "H" or nil
end

-- As Warfront names it: Emberveil is region 1, any other realm has its own.
local realmName, realmKey
function Solo.Realm()
  local name = GetRealmName()
  if type(name) ~= "string" or name == "" then return nil end
  if name ~= realmName then
    local key, hash = string.lower(name), 0
    for index = 1, #key do hash = (hash * 31 + string.byte(key, index)) % 900 end
    realmName, realmKey = name, (key == "emberveil" and 1 or 100 + hash) .. ":NORMAL"
  end
  return realmKey
end

function Solo.Mobile() return Yes(IsAndroidClient) end

local function Character() return Store.Character(Solo.Realm(), Solo.Me()) end

-- Asked many times a frame: only a yes is kept, until the next one.
local readyAt
function Solo.Ready()
  local now = Core.Now()
  if now == readyAt then return true end
  if entered and now > 0 then enteredAt = enteredAt or now end
  if not enteredAt or now - enteredAt < START_SECONDS or not Character() then return false end
  readyAt = now
  return true
end

-- Resources ----------------------------------------------------------------------------

function Solo.Get(resource)
  local character = Store.CAPS[resource] and Character()
  if not character then return nil end
  return character[resource], Store.CAPS[resource]
end

function Solo.Add(resource, amount)
  local owned, cap = Solo.Get(resource)
  if not owned then return 0 end
  local added = math.max(0, math.min(amount, cap - owned))
  Store.Change(Character(), resource, added)
  return added
end

function Solo.Spend(resource, amount)
  local owned = Solo.Get(resource)
  if not owned or owned < amount then return false end
  Store.Change(Character(), resource, -amount)
  return true
end

-- Place --------------------------------------------------------------------------------

local keys = {}
function Solo.MapKey(name)
  if type(name) ~= "string" then return nil end
  keys[name] = keys[name] or string.lower((string.gsub(name, "[^%w]", "")))
  return keys[name] ~= "" and keys[name] or nil
end

function Solo.ZoneName(map)
  local names = Core.ZoneNames
  return (names[GetLocale()] or names.enUS)[map] or names.enUS[map] or map
end

-- Whether the world map is open. Its own events are followed: a slow map can
-- interrupt the updates without closing it.
local watcher
local mapOpen = false
local function MapOpen()
  if not watcher and WorldMapFrame then
    watcher = CreateFrame("Frame", nil, WorldMapFrame)
    watcher:SetScript("OnShow", function() mapOpen = true end)
    watcher:SetScript("OnHide", function() mapOpen = false end)
    watcher:SetScript("OnUpdate", function()
      mapOpen = true
      watcher:SetScript("OnUpdate", nil)
    end)
  end
  return mapOpen
end

-- The client gives the position on its current map only: a closed map is set
-- back to the player's zone after a zone change or after the player browsed.
-- While another zone is shown, the last position stands until the character moves,
-- then for a few seconds.
local BROWSE_SECONDS, SAMPLE_SECONDS = 5, 0.5
local stale, nextSetAt, wasOpen = true, 0, false
local last, sample = nil, nil
local function Stale()
  stale, nextSetAt = true, 0
  if last then last.moved = true end
end

-- IsPlayerMoving only knows the keys and the stick. Without it, nobody stands still.
local function Still()
  return type(IsPlayerMoving) == "function" and not Yes(IsPlayerMoving) and not Yes(IsAutoRunning) and not Yes(UnitOnTaxi, "player")
end
Core.On("ZONE_CHANGED_NEW_AREA", Stale)
Core.On("PLAYER_ENTERING_WORLD", function()
  Stale()
  MapOpen()   -- watched before the player can open it, with Warfront too
end)

local function Inside() return Yes(IsInInstance) end
Solo.Inside = Inside

local function Read(now)
  local open = MapOpen()
  if wasOpen and not open then stale = true end
  wasOpen = open
  if not open and stale and now >= nextSetAt then
    stale, nextSetAt = false, now + 2
    SetMapToCurrentZone()
  end
  local name = GetCurrentMapZone() ~= 0 and GetMapInfo() or nil
  if type(name) == "string" and name ~= "" then
    local x, y = GetPlayerMapPosition("player")
    if type(x) == "number" and type(y) == "number" and (x ~= 0 or y ~= 0) and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
      last = { map = Solo.MapKey(MAP_ALIASES[name] or name), x = x * 100, y = y * 100, at = now }
      return last
    end
  end
  if open then
    if not last then return nil end
    if not last.moved and Still() then last.at = now else last.moved = true end
    return now - last.at <= BROWSE_SECONDS and last or nil
  end
  stale = true
  if Inside() then nextSetAt = math.max(nextSetAt, now + 30) end
  return nil
end

function Solo.Position()
  local now = Core.Now()
  if not sample or now < sample.at or now - sample.at >= SAMPLE_SECONDS then sample = { at = now, place = Read(now) } end
  local place = sample.place
  if not place then return nil end
  return place.map, place.x, place.y
end

-- After a login or a /reload inside a building the client finds no zone map until the
-- player goes out, but it still gives the position on the continent, and 0, 0 on the
-- other one. Zone 0 of the world map answers too: only the continent asked for counts.
local CONTINENT_SECONDS = 2
local continents, ground = { 2, 1 }, nil
local function ReadContinent()
  if MapOpen() or Inside() then return nil end
  for index = 1, 2 do
    local continent = continents[index]
    SetMapZoom(continent)
    local x, y = GetPlayerMapPosition("player")
    if GetCurrentMapContinent() == continent and GetCurrentMapZone() == 0 and type(x) == "number" and type(y) == "number"
      and (x ~= 0 or y ~= 0) and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
      continents[1], continents[2] = continent, 3 - continent
      return { continent = continent, x = x * 100, y = y * 100 }
    end
  end
  return nil
end

function Solo.ContinentPosition()
  local now = Core.Now()
  if not ground or now < ground.at or now - ground.at >= CONTINENT_SECONDS then ground = { at = now, place = ReadContinent() } end
  local place = ground.place
  if not place then return nil end
  return place.continent, place.x, place.y
end

local function Within(outline, x, y)
  local inside, px, py = false, outline[#outline - 1], outline[#outline]
  for index = 1, #outline, 2 do
    local ax, ay = outline[index], outline[index + 1]
    if (ay > y) ~= (py > y) and x < (px - ax) * (y - ay) / (py - ay) + ax then inside = not inside end
    px, py = ax, ay
  end
  return inside
end

function Solo.SiteKind(id)
  local site = Core.Sites[id]
  return site and site.type or nil
end

local byMap
function Solo.Here()
  if not byMap then
    byMap = {}
    for id, site in pairs(Core.Sites) do
      local key = Solo.MapKey(site.map)
      byMap[key] = byMap[key] or {}
      byMap[key][id] = site
    end
  end
  local map, x, y = Solo.Position()
  for id, site in pairs(map and byMap[map] or {}) do
    if Within(site.outline, x, y) then return id, site.type end
  end
  return nil
end

-- Why the character cannot gather: Warfront's rules without the PvP flag, and
-- being away does not count (GDD 5).
function Solo.Refusal()
  local level = UnitLevel("player")
  if type(level) == "number" and level > 0 and level < MIN_LEVEL then return "level" end
  if not Channel.Number() then return "channel" end
  if Yes(UnitIsDeadOrGhost, "player") then return "dead" end
  if Yes(IsMounted) then return "mounted" end
  return nil
end

function Solo.Site()
  local id, kind = Solo.Here()
  if not id then return nil end
  return id, kind, Solo.Refusal() == nil
end

-- Away from the keyboard: the client only says it in the chat.
local away = false
local function Starts(text, format, fallback)
  format = type(format) == "string" and string.match(format, "^[^%%]+") or fallback
  return string.sub(text, 1, #format) == format
end
Core.On("CHAT_MSG_SYSTEM", function(text)
  if type(text) ~= "string" then return end
  if Starts(text, CLEARED_AFK, "You are no longer AFK") then
    away = false
  elseif Starts(text, MARKED_AFK, "You are now AFK") then
    away = true
  end
end)
function Solo.Away() return away end

-- Messages -----------------------------------------------------------------------------

function Solo.CanTalk()
  local level = UnitLevel("player")
  return not (type(level) == "number" and level > 0 and level < MIN_LEVEL)
end
Solo.Channel, Solo.Pending, Solo.Submit = Channel.Number, Channel.Pending, Channel.Submit

function Solo.CapturePanel() return nil end
function Solo.PanelExtension() return nil end
function Solo.Present(id, player) return Core.Gather.Present(id, player) end
