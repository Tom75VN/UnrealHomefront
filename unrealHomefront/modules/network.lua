local UH = UnrealHomefront

-- The ledger of this realm, shared with the other players: rules/sync.lua with
-- the time, the save and the channel of the game.
local Network = {}
UH.Network = Network

local sync, savedFor, world

-- The world as the rules read it.
local function World()
  if world then return world end
  world = { settlements = {}, zones = UH.World.zones, from = UH.Settings.ledger.openingTime }
  local byMap = {}
  for _, zone in pairs(world.zones) do byMap[zone.map] = zone end
  for id, town in pairs(UH.World.settlements) do
    world.settlements[id] = { faction = town.faction, opening = UH.OpeningDay(id),
      zone = byMap[town.map] }
  end
  return world
end

-- Two devices could draw the same numbers and answer at the same moment: each
-- character shifts them by its name.
local function Random(me)
  local shift = 0
  for index = 1, #me do shift = shift * 31 % 9973 + string.byte(me, index) end
  return function(limit) return (math.random(0, limit - 1) + shift) % limit end
end

-- The exchange of the realm being played, or nil while the game is loading.
local function Current()
  local saved = UH.Saved()
  if not saved then return nil end
  if savedFor ~= saved then
    local me = UH.Core().Me()
    if not me then return nil end
    if type(saved.network) ~= "table" then saved.network = {} end
    sync, savedFor = UH.Sync.New(World(), saved.network, Random(me)), saved
    sync:Follow(time())
  end
  return sync
end

local connected
UH.EverySecond(function(now)
  local current = Current()
  if not current then return end
  local before = connected
  connected = UH.Connected()
  if connected and before == false then current:Back(now) end
  current:Tick(now, time(), UH.Send)
end)

for _, kind in ipairs({ "L", "D", "H", "R", "C", "B", "X" }) do
  UH.OnMessage(kind, function(text, sender, now)
    local current = Current()
    if current then current:Receive(kind, text, sender, now, time()) end
  end)
end

-- Records an action of the character and tells the others. To call before paying
-- anything: true, or false and why ("loading", "clock", "full", "old", "invalid").
function Network.Act(line)
  local current = Current()
  if not current then return false, "loading" end
  line.author = UH.Core().Me()
  return current:Act(line, time(), GetTime())
end

-- { settlement, businesses } of a place now, to look at only: the same table is
-- given until the next hour or the next action there, because a whole week is
-- computed again. Its businesses alone follow the minutes, from what is known here: no
-- message, no save, and only for a place that is looked at. nil while loading.
local states, owned = {}, {}
function Network.State(place)
  local current = Current()
  if not current then return nil end
  local version, hour = current:Version(place), current:Hour(place, time())
  local entry = states[place]
  if not entry or entry.sync ~= current or entry.version ~= version or entry.hour ~= hour then
    entry = { sync = current, version = version, hour = hour,
      state = UH.Ledger.State(current.ledger, World(), place, hour) }
    entry.whole, entry.minute = entry.state.businesses, 0
    states[place] = entry
  end
  if next(entry.whole) then
    -- The hour may be a little ahead of the clock (Sync:Hour).
    local minute = math.max(0, math.min(59, math.floor((current:Clock(time()) - hour * 3600) / 60)))
    if minute ~= entry.minute then
      entry.minute = minute
      entry.state.businesses = UH.Ledger.During(entry.state, entry.whole, World(), place, minute / 60)
    end
  end
  return entry.state
end

-- The inhabitants of a settlement now and at an earlier hour of the seven days the ledger
-- covers, as they were last counted, then whether that is still right; nil when they never
-- were. count: counts them if needed, a whole week each time.
local people = {}
function Network.People(place, from, count)
  local current = Current()
  if not current or not current.ledger then return nil end
  local version, hour = current:Version(place), current:Hour(place, time())
  local entry = people[place]
  if entry and (entry.sync ~= current or entry.from ~= from) then entry = nil end
  local same = entry and entry.version == version
  if count and not (same and entry.hour == hour) then
    local before = same and entry.before or UH.Ledger.State(current.ledger, World(), place, from).settlement.population
    entry = { sync = current, from = from, version = version, hour = hour, before = before,
      now = Network.State(place).settlement.population }
    people[place], same = entry, true
  end
  if not entry then return nil end
  return entry.now, entry.before, same and entry.hour == hour
end

-- The places where the character has, or had this week, a business.
function Network.Places()
  local current, me = Current(), UH.Core() and UH.Core().Me()
  if not current or not me then return {} end
  if owned.sync ~= current or owned.version ~= current.version or owned.me ~= me then
    owned = { sync = current, version = current.version, me = me, list = UH.Ledger.PlacesOf(current.ledger, me) }
  end
  return owned.list
end

-- "A" or "H" for a player who did something this week or has a business, nil when not known: a
-- player only acts in the settlements of its faction. Only to show it.
local factions = {}
function Network.Faction(name)
  local current = Current()
  if not current or not current.ledger then return nil end
  if factions.sync ~= current or factions.version ~= current.version then
    factions = { sync = current, version = current.version, list = {} }
    for id, entry in pairs(current.ledger.places) do
      local town = World().settlements[id]
      for _, line in pairs(entry.lines) do
        local side = line.faction and string.sub(line.faction, 1, 1) or town and town.faction
        if side then factions.list[line.author] = side end
      end
      for _, business in pairs(entry.businesses) do factions.list[business.author] = business.faction end
    end
  end
  return factions.list[name]
end

-- The character's part of the ledger (rules/cloud.lua): its day and version, then
-- the old states and actions. nil while loading.
function Network.Version()
  local current = Current()
  if not current or not current.ledger then return nil end
  return current.ledger.day, current.version, current
end

function Network.Own()
  local current, me = Current(), UH.Core() and UH.Core().Me()
  if not current or not current.ledger or not me then return nil end
  return UH.CloudRules.Own(current.ledger, me)
end

-- The hunting missions the character finished that UTC day. nil while loading.
local hunted = {}
function Network.Hunted(day)
  local current, me = Current(), UH.Core() and UH.Core().Me()
  if not current or not current.ledger or not me then return nil end
  if hunted.sync ~= current or hunted.version ~= current.version or hunted.day ~= day or hunted.me ~= me then
    hunted = { sync = current, version = current.version, day = day, me = me,
      count = UH.Ledger.Count(current.ledger, me, "Z", day) }
  end
  return hunted.count
end

-- Once after each login: whether the character was played nowhere else since this
-- device last played it. False when that is not known. Returns nil while loading.
function Network.Alone(alone)
  local current, me = Current(), UH.Core() and UH.Core().Me()
  if not current or not current.ledger or not me then return nil end
  current:Alone(me, alone, time())
  return true
end

-- What another device of the character told of the ledger.
function Network.Import(day, states, lines, denied)
  local current, me = Current(), UH.Core() and UH.Core().Me()
  return current ~= nil and me ~= nil and current:Import(me, day, states, lines, time(), denied)
end

-- The potentials of a zone, or nil.
function Network.Zone(place)
  return World().zones[place]
end

-- The common time of the players, or nil while loading.
function Network.Now()
  local current = Current()
  return current and current:Clock(time()) or nil
end

-- For the drawer of the window: whether what others know is still being caught up; nil
-- while none was heard.
function Network.Behind()
  local current = Current()
  if not current or current.known == 0 then return nil end
  return current.left > 0
end

-- For /uh: the Crowns made and destroyed (Ledger.Crowns), and over how many days.
function Network.Crowns()
  local current, list = Current(), {}
  if not current or not current.ledger then return nil end
  for place in pairs(current.ledger.places) do list[#list + 1] = Network.State(place) end
  return UH.Ledger.Crowns(list), current:Clock(time()) / 86400 - current.ledger.day
end

-- For /uh.
function Network.Status()
  local current = Current()
  if not current then return nil end
  return { actions = current.lines, players = current.known, correction = current.correction, back = current.back,
    waiting = #current.queue, sent = current.count.sent, received = current.count.received,
    ignored = current.count.ignored, denied = current.denials, code = current:Fingerprint() }
end
