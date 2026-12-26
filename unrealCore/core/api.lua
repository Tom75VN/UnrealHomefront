local Core = UnrealCore

-- The functions the other addons call. Each goes to Warfront when the player has
-- it, or to Core itself: an addon never needs to know which.
local linked, solo = Core.linked, Core.solo

-- The side that answers, or nil and why: "loading", or "outdated" and "blocked"
-- (see Core.Warfront). Warfront present but unusable never starts Core's own
-- save: the player would see two amounts of Gold.
function Core.Backend()
  local WF, reason = Core.Warfront()
  if WF then return linked end
  if reason ~= "missing" then return nil, reason end
  if solo.Ready() then return solo end
  return nil, "loading"
end

-- Me() the character, Faction() "A" or "H", Realm() "1:NORMAL" on Emberveil;
-- Get(resource) amount and limit, nil when unknown, never 0; MapKey(name) one
-- spelling of a map; ZoneName(map) in the player's language; Mobile();
-- Position() map key, x and y in percent; SiteKind(id) "GOLD_MINE", "FARM" or
-- "FOREST"; Site() the place the player stands in, its type, and whether the
-- character may gather there, a full bag apart; Present(id, player) whether that
-- player gathers there now; Away() when being away from the
-- keyboard must stop an empty gathering; CapturePanel() Warfront's, while shown;
-- PanelExtension() more room at its bottom, and whether the player reduced it.
for _, name in ipairs({ "Me", "Faction", "Realm", "Get", "MapKey", "Mobile", "CapturePanel", "PanelExtension", "Position",
  "SiteKind", "Site", "Away" }) do
  Core[name] = function(...)
    local backend = Core.Backend()
    if not backend then return nil end
    return backend[name](...)
  end
end

-- "WARRIOR", the same word in every language; nil while loading.
function Core.Class()
  local _, class = UnitClass("player")
  return class
end

-- Where the character is when Position() does not know: continent (1 Kalimdor, 2 Eastern
-- Kingdoms), x and y in percent of its map. nil in an instance, while the world map is
-- open, and as long as Position() answers.
function Core.ContinentPosition()
  if not Core.Backend() or Core.Position() then return nil end
  return solo.ContinentPosition()
end

function Core.Present(id, player)
  local backend = Core.Backend()
  return backend ~= nil and backend.Present(id, player)
end

-- language: "frFR"... for an addon with a language of its own, whatever Warfront's is.
function Core.ZoneName(map, language)
  local names = language and Core.ZoneNames
  local name = names and (names[language] or names.enUS)[map]
  if name then return name end
  local backend = Core.Backend()
  return backend and backend.ZoneName(map) or map
end

local function Whole(amount)
  return type(amount) == "number" and amount > 0 and amount == math.floor(amount) and amount < 1000000
end

-- Adds up to the limit; returns what was really added.
function Core.Add(resource, amount)
  local backend = Whole(amount) and Core.Backend()
  return backend and backend.Add(resource, amount) or 0
end

-- Takes the whole amount and returns true, or takes nothing and returns false.
function Core.Spend(resource, amount)
  local backend = Whole(amount) and Core.Backend()
  return backend and backend.Spend(resource, amount) or false
end

-- What the character gathers without Warfront, to show it (core/gather.lua).
-- nil with Warfront, which has its own panel, and outside a gathering place.
function Core.Gathering()
  if Core.Backend() ~= solo then return nil end
  return Core.Gather.View()
end

-- What a mine, farm or forest of Core.Sites has left, what it holds when full
-- and its resource, to show it on a map. nil with Warfront, which shows its own.
function Core.SiteStock(id)
  if Core.Backend() ~= solo then return nil end
  return Core.Gather.Stock(id)
end

-- What the character just gathered in a mine, farm or forest, to show it once:
-- resource, amount, or nil. Warfront shows its own.
function Core.Gathered()
  if Core.Backend() ~= solo then return nil end
  return Core.Gather.Next()
end

-- A gain of a profession to tell the player, once: resource, amount, or nil.
-- Warfront tells its own.
function Core.Gained()
  if Core.Backend() ~= solo then return nil end
  return Core.Professions.Next()
end

-- A capture in Warfront the character took part in, once: the id of the place and
-- the number of the campaign, or nil. The same place may come back in a campaign.
function Core.Captured()
  if Core.Backend() ~= linked then return nil end
  return linked.Captured()
end

local function Saved()
  local backend = Core.Backend()
  if not backend then return nil end
  return Core.Store.Character(backend.Realm(), backend.Me()), backend
end

-- What this device tells of Gold, Wood and Food to the other devices of the
-- character (Store.Records); empty when there is nothing to tell.
function Core.Records()
  local character = Saved()
  return character and Core.Store.Records(character) or {}
end

-- Takes the records of the other devices: their gains are added here, or with
-- Warfront given to it for them. True when an amount may have changed.
function Core.Bring(records)
  local character, backend = Saved()
  if not character then return false end
  Core.Store.Hear(character, records)
  if backend == solo then return Core.Store.Settle(character) end
  if not Core.Store.Adopt(character) then return false end
  backend.Follow()
  return true
end

-- Whether players of a later Warfront are there, whose mines this Core cannot share.
function Core.Outdated()
  return Core.Backend() == solo and Core.Gather.outdated == true
end

-- WorldFrame, not UIParent: the full-screen map hides UIParent.
local last
local frame = CreateFrame("Frame", "UnrealCoreTicks", WorldFrame)
frame:SetScript("OnUpdate", function()
  local now = Core.Now()
  Core.Channel.Pump(now)
  if last and now >= last and now - last < 1 then return end
  last = now
  local ok, err = pcall(function()
    local backend = Core.Backend()
    if backend == linked then
      linked.Follow()
      linked.Watch()
      Core.Channel.Follow(now, true)
    elseif backend == solo then
      Core.Channel.Follow(now, false)
      Core.Gather.Tick(now)
    end
  end)
  if not ok then Core.Error("tick", err) end
end)
