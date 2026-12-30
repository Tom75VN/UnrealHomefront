local Core = UnrealCore

-- UnrealCoreDB = { schema, realms = { ["1:NORMAL"] = { characters, sites } } }.
-- A character is { Gold, Wood, Food, net, ... }: what it has, and "net", all it
-- ever gained or spent without Warfront. Always changed in place, never prepared
-- for the logout.
local Store = {}
Core.Store = Store

local SCHEMA = 1
local RESOURCES = { "Gold", "Wood", "Food" }
Store.CAPS = Core.Rules.caps

-- Nothing is read or created before the client gave the save: an empty table
-- made too early could replace it.
local loaded = false
Core.On("ADDON_LOADED", function(name)
  if type(name) == "string" and string.lower(name) == "unrealcore" then loaded = true end
end)

local function Child(parent, key)
  if type(parent[key]) ~= "table" then parent[key] = {} end
  return parent[key]
end

local function Amount(value)
  value = tonumber(value)
  if not value or value ~= value or value <= 0 or value >= 1000000 then return 0 end
  return math.floor(value)
end

local function Signed(value)
  value = tonumber(value)
  if not value or value ~= value or math.abs(value) >= 1e12 then return 0 end
  return math.floor(value)
end

-- The saved table of a realm; nil while loading or when a newer version wrote it.
function Store.Realm(realm)
  if not loaded or not realm then return nil end
  if type(UnrealCoreDB) ~= "table" then UnrealCoreDB = {} end
  local db = UnrealCoreDB
  if type(db.schema) == "number" and db.schema > SCHEMA then return nil end
  db.schema = SCHEMA
  local saved = Child(Child(db, "realms"), realm)
  Child(saved, "characters")
  Child(saved, "sites")
  return saved
end

function Store.Character(realm, name)
  local saved = name and Store.Realm(realm)
  if not saved then return nil end
  local character = Child(saved.characters, name)
  if type(character.id) ~= "string" then
    -- Never the one of a deleted save: the clock, and where this table is in memory.
    character.id = string.format("%X-%s", Core.Epoch(), string.gsub(tostring(character), "^table: ", ""))
  end
  character.turn = Amount(character.turn)
  character.moves = math.max(0, Signed(character.moves))
  Child(character, "net")
  Child(character, "given")
  for _, resource in ipairs(RESOURCES) do
    character[resource] = Amount(character[resource])
    character.net[resource] = Signed(character.net[resource])
    character.given[resource] = Signed(character.given[resource])
  end
  return character
end

-- A gain or an expense without Warfront.
function Store.Change(character, resource, amount)
  character[resource] = character[resource] + amount
  character.net[resource] = character.net[resource] + amount
  character.moves = character.moves + 1
end

-- Between the devices of a player ---------------------------------------------------------
--
-- A record is { id, n, Gold, Wood, Food, linked, claims, at, total, own }: the
-- "net" of one device, n counting its changes, whether it has Warfront now, in
-- claims what it gave to Warfront for other devices, in total what its Warfront
-- purse held at the time "at", and in own the part of its "net" that total holds.
-- character.others keeps the newest record of every other device. All in this
-- file, with the amounts: both are written, or neither is. "net" never holds what
-- others gained.
--
-- With Warfront, a device gives it what the devices without it gained or spent
-- (Adopt, character.claims), and a device that gets Warfront gives its own less
-- what was given for it (Target). Without Warfront, a device shows the latest
-- total of a Warfront device, if there is one, plus what no total holds yet
-- (Settle): there is then one purse. While no device ever had Warfront,
-- character.had is what of the purse is beyond its own net.
local MAX_DEVICES = 16

local function Sorted(source)
  local list = {}
  for key in pairs(source) do
    if type(key) == "string" then list[#list + 1] = key end
  end
  table.sort(list)
  return list
end

local function Amounts(source)
  local amounts = {}
  for _, resource in ipairs(RESOURCES) do amounts[resource] = Signed(source[resource]) end
  return amounts
end

local function Record(id, n, source, linked, claims, at, total, own)
  local record = Amounts(source)
  record.id, record.n, record.linked, record.claims = id, n, linked and true or nil, {}
  if type(total) == "table" then
    record.total, record.at = Amounts(total), Signed(at)
    record.own = Amounts(type(own) == "table" and own or {})
  end
  if type(claims) == "table" then
    local count = 0
    for _, origin in ipairs(Sorted(claims)) do
      if type(claims[origin]) == "table" and count < MAX_DEVICES then
        record.claims[origin], count = Amounts(claims[origin]), count + 1
      end
    end
  end
  return record
end

-- The claims another device made of this origin, or nil.
local function Claim(other, origin)
  local claims = type(other) == "table" and other.claims
  return type(claims) == "table" and type(claims[origin]) == "table" and claims[origin] or nil
end

-- Every record this device knows, its own first. The others are told again, so
-- that a lost save does not take them away from a new device.
function Store.Records(character)
  local list = {}
  local claims = Child(character, "claims")
  if character.moves > 0 or character.turn > 0 or character.net.Gold ~= 0 or character.net.Wood ~= 0
    or character.net.Food ~= 0 or next(claims) then
    -- turn too: meeting Warfront is news, and neither ever goes down.
    list[1] = Record(character.id, character.moves + character.turn, character.net, character.linked, claims,
      character.at, character.total, character.own)
  end
  local others = Child(character, "others")
  for _, id in ipairs(Sorted(others)) do
    local other = others[id]
    if type(other) == "table" then
      list[#list + 1] = Record(id, other.n, other, other.linked, other.claims, other.at, other.total, other.own)
    end
  end
  return list
end

-- Keeps what is newer than what was known.
function Store.Hear(character, records)
  local others = Child(character, "others")
  local count = #Sorted(others)
  for _, record in ipairs(records) do
    local id, n = type(record) == "table" and record.id, type(record) == "table" and tonumber(record.n)
    if type(id) == "string" and id ~= character.id and n and n >= 0 and n < 1e12 then
      local known = type(others[id]) == "table" and others[id]
      if (not known and count < MAX_DEVICES) or (known and n > (tonumber(known.n) or 0)) then
        if not known then count = count + 1 end
        others[id] = Record(id, math.floor(n), record, record.linked, record.claims, record.at, record.total,
          record.own)
        others[id].id = nil
      end
    end
  end
end

-- What a Warfront device was given of an origin: the claim of the lowest id.
local function Claimed(others, origin)
  local first, found
  for id, other in pairs(others) do
    local claim = id ~= origin and Claim(other, origin)
    if claim and (not first or id < first) then first, found = id, claim end
  end
  return found
end

-- The record with the most recent Warfront total, or nil.
local function Latest(others)
  local latest, from
  for id, other in pairs(others) do
    if type(other) == "table" and type(other.total) == "table" then
      local newer = not latest or Signed(other.at) > Signed(latest.at)
      if newer or (Signed(other.at) == Signed(latest.at) and id < from) then latest, from = other, id end
    end
  end
  return latest
end

-- What a device without Warfront has that no Warfront total holds: its net, less
-- its own part of one, less what another gave for it.
local function Outside(others, id, record, resource)
  local own = type(record.own) == "table" and Signed(record.own[resource]) or 0
  local claim = Claimed(others, id)
  return Signed(record.net and record.net[resource] or record[resource]) - own - (claim and Signed(claim[resource]) or 0)
end

-- Without Warfront: shows what the character has on all its devices. What does
-- not fit, or was spent by two devices, waits for the next time.
function Store.Settle(character)
  if character.linked then character.linked, character.moves = nil, character.moves + 1 end
  local others, had, changed = Child(character, "others"), Child(character, "had"), false
  local every = { [character.id] = { total = character.total, at = character.at } }
  for id, other in pairs(others) do every[id] = other end
  local latest = Latest(every)
  -- A save from before totals were kept: its purse is left as it is.
  if not latest and character.turn > 0 then return false end
  for _, resource in ipairs(RESOURCES) do
    local wanted
    if latest then
      wanted = Signed(latest.total[resource]) + Outside(others, character.id, character, resource)
      for id, other in pairs(others) do
        if type(other) == "table" and not other.linked then wanted = wanted + Outside(others, id, other, resource) end
      end
    else
      local total = 0
      for _, other in pairs(others) do
        if type(other) == "table" then total = total + Signed(other[resource]) end
      end
      wanted = character[resource] + total - Signed(had[resource])
    end
    local amount = math.max(0, math.min(Store.CAPS[resource], wanted))
    if amount ~= character[resource] then
      if not latest then had[resource] = Signed(had[resource]) + amount - character[resource] end
      character[resource], changed = amount, true
    end
  end
  return changed
end

-- With Warfront: takes charge of what the devices without it gained, so that it
-- stays here. One device does it for each: when two did, the one with the lowest
-- id goes on. While the origin has Warfront too, the claim does not change.
-- True when a claim changed.
function Store.Adopt(character)
  local others, claims, changed = Child(character, "others"), Child(character, "claims"), false
  for _, origin in ipairs(Sorted(others)) do
    local record, taken, first = others[origin], false, false
    for id, other in pairs(others) do
      if Claim(other, origin) then
        taken, first = true, first or id < character.id
      end
    end
    local mine = type(claims[origin]) == "table" and claims[origin]
    if mine and first then
      claims[origin], changed = nil, true
    elseif (mine or not taken) and type(record) == "table" and not record.linked then
      local amounts, differs = Amounts(record), false
      for _, resource in ipairs(RESOURCES) do
        if type(record.own) == "table" then amounts[resource] = amounts[resource] - Signed(record.own[resource]) end
      end
      for _, resource in ipairs(RESOURCES) do
        differs = differs or amounts[resource] ~= (mine and Signed(mine[resource]) or 0)
      end
      if differs then claims[origin], changed = amounts, true end
    end
  end
  if changed then character.moves = character.moves + 1 end
  return changed
end

-- What Warfront is to have had from this device: its own "net", and what it
-- claimed, less what others claimed of it. A gain they gave is left to them only
-- when Warfront's own sync works here (synced), or it would not come; a spending
-- they paid is never paid again.
local function Target(character, resource, synced)
  local total = character.net[resource]
  for _, claim in pairs(Child(character, "claims")) do
    if type(claim) == "table" then total = total + Signed(claim[resource]) end
  end
  local claim = Claimed(Child(character, "others"), character.id)
  local given = claim and Signed(claim[resource]) or 0
  return total - (synced and given or math.min(given, 0))
end

-- Joining with Warfront ------------------------------------------------------------------
--
-- Warfront's save is the real one: this one gives it "net", once, and becomes a
-- copy. The client writes the two files apart, and may write only one. So what
-- was given is noted beside the amounts themselves, in Warfront's file, as
-- wallet.core = { id, turn, Gold, Wood, Food }: both are written, or neither is.
-- The next session gives net less that note, whichever file was lost. A limit
-- reached, or more spent than owned, leaves a difference that waits.
--
-- Warfront can also take back an older share from its cloud, note not included.
-- "turn" counts the sessions with Warfront: ours being ahead tells that its file
-- was lost, and "given" and "after" what its cloud holds since.
local session   -- { character, before = the note at the start, lost, number }

-- cloud: { number, row, synced }, the number of Warfront's last share, the one of
-- the share its cloud gave back, when it has one, and whether it gave the share
-- of another device. caps: the limits of the Warfront installed, by its own names.
-- It cuts what is above them, so they count here, not those of our data: the
-- two addons may not be of the same day. What does not fit waits.
function Store.Follow(character, wallet, cloud, caps)
  local number, row = cloud and cloud.number or 0, cloud and cloud.row or 0
  local synced = cloud and cloud.synced
  local note = type(wallet.core) == "table" and wallet.core.id == character.id and wallet.core or nil
  if not session or session.character ~= character or not note then
    session = { character = character, before = {}, number = 0 }
    -- Warfront's save was deleted after having our note: its cloud may give all
    -- back, so only what came since is given, and no expense is claimed.
    local deleted = not note and character.noted
    if character.turn > (note and Amount(note.turn) or 0) and not deleted then
      session.lost = { after = Amount(character.after), given = {} }
      for _, resource in ipairs(RESOURCES) do session.lost.given[resource] = character.given[resource] end
    end
    for _, resource in ipairs(RESOURCES) do
      session.before[resource] = note and Signed(note[resource])
        or deleted and math.min(character.given[resource], Target(character, resource, synced)) or 0
    end
    character.noted = note ~= nil or nil
    character.turn = character.turn + 1
    note = { id = character.id }
    wallet.core = note
    for _, resource in ipairs(RESOURCES) do note[resource] = session.before[resource] end
  end
  note.turn = character.turn
  -- A share just came back: does it hold what the lost file did?
  if row > session.number and number >= row then
    local held = session.lost and row > session.lost.after and session.lost.given or session.before
    for _, resource in ipairs(RESOURCES) do note[resource] = held[resource] end
  end
  session.number = number
  for _, resource in ipairs(RESOURCES) do
    local key = string.lower(resource)
    local amount = math.max(0, math.min(caps and caps[key] or Store.CAPS[resource],
      wallet[key] + Target(character, resource, synced) - note[resource]))
    if amount ~= wallet[key] then
      note[resource] = note[resource] + amount - wallet[key]
      wallet[key] = amount
      character.after = number
    end
    character[resource], character.given[resource] = amount, note[resource]
  end
  -- What the devices without Warfront are to show, what waits included, and the
  -- part of this device's net it holds.
  local total, own, changed = Child(character, "total"), Child(character, "own"), not character.linked
  character.linked = true
  local claim = Claimed(Child(character, "others"), character.id)
  for _, resource in ipairs(RESOURCES) do
    local value = wallet[string.lower(resource)] + Target(character, resource, synced) - note[resource]
    local given = claim and Signed(claim[resource]) or 0
    local part = character.net[resource] - (synced and given or math.min(given, 0))
    if total[resource] ~= value or own[resource] ~= part then
      total[resource], own[resource], changed = value, part, true
    end
  end
  if changed then
    -- Later than every total heard, whatever the clocks of the devices say.
    local at = math.max(Core.Epoch(), Signed(character.at) + 1)
    for _, other in pairs(Child(character, "others")) do
      if type(other) == "table" and other.at then at = math.max(at, Signed(other.at) + 1) end
    end
    character.at, character.moves = at, character.moves + 1
  end
end
