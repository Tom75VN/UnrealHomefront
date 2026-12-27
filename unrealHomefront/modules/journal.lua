local UH = UnrealHomefront
local Ledger = UH.Ledger

-- What the players did in the last days, for the journal (ui/journal.lua): the actions every
-- addon already keeps in the ledger, the latest first. Nothing is sent or saved for it, and
-- no rule reads it.
local Journal = {}
UH.Journal = Journal

-- By kind of line (rules/ledger.lua, rules/trade.lua). Left out: K, a character in the
-- rankings; N, the second line of a hunt. X is no line of the ledger: see Late.
local CATEGORY = { S = "sales", W = "sales", R = "sales", Y = "sales", O = "businesses", P = "businesses", T = "businesses", D = "businesses",
  Q = "trade", V = "trade", F = "trade", M = "trade", H = "transports", A = "transports", L = "transports", G = "transports",
  E = "transports", B = "transports", X = "transports",
  Z = "hunts", I = "refugees" }

function Journal.Category(line)
  return CATEGORY[line.kind]
end

-- An order, an offer or a transport taken back is no news.
local function Withdrawn(line)
  return (line.kind == "Q" or line.kind == "H") and line.units == 0 or line.kind == "F" and line.price == 0
end

local function Latest(a, b)
  if a.stamp ~= b.stamp then return a.stamp > b.stamp end
  return Ledger.Less(b.text, a.text)   -- the exact reverse of the order the ledger reads them in
end

-- Nobody tells that a transport ran out of time: it is one accepted that its carrier neither
-- delivered nor gave up. The same table each time, so that a line being read keeps its place.
local SECONDS = UH.Settings.transport.seconds
local lates = setmetatable({}, { __mode = "k" })
local function Late(line)
  local late = lates[line]
  if not late then
    late = { kind = "X", author = line.author, place = line.place, owner = line.owner, resource = line.resource,
      stamp = line.stamp + SECONDS, text = "X" .. line.text }
    lates[line] = late
  end
  return late
end

-- Adds the late transports to all, sorted. Returns when the next one will be late if nothing comes.
-- Who carries it follows rules/trade.lua: the first to accept, until it is late or given up.
local function AddLates(all, now)
  local carried, done, found, again = {}, {}, {}, math.huge
  for index = #all, 1, -1 do
    local line = all[index]
    if line.kind == "A" or line.kind == "G" or line.kind == "E" then
      local key = table.concat({ line.place, line.owner, line.slot, line.resource, line.since }, ",")
      local held = carried[key]
      if line.kind == "A" then
        local late = held and line.stamp >= held.stamp + SECONDS
        if late then found[#found + 1] = Late(held) end
        if not done[key] and (late or not held) then carried[key] = line end
      else
        if line.kind == "E" then done[key] = true end
        if held and held.author == line.author then carried[key] = nil end
      end
    end
  end
  for _, line in pairs(carried) do
    local stamp = line.stamp + SECONDS
    if stamp <= now then found[#found + 1] = Late(line) else again = math.min(again, stamp) end
  end
  for _, late in ipairs(found) do all[#all + 1] = late end
  if found[1] then table.sort(all, Latest) end
  return again
end

-- The sales that are the end of a transport: its carrier records both at once (Deals.Unload).
local CLOSE = 60   -- seconds between the two at most
local function Hauled(all)
  local ends, hauled = {}, {}
  local function Key(line, units) return table.concat({ line.author, line.resource, units, line.total }, ",") end
  for _, line in ipairs(all) do
    if line.kind == "E" and line.total > 0 then
      local key = Key(line, line.units)
      ends[key] = ends[key] or {}
      table.insert(ends[key], line.stamp)
    end
  end
  if not next(ends) then return hauled end
  for _, line in ipairs(all) do
    if line.kind == "S" or line.kind == "R" then
      for _, stamp in ipairs(ends[Key(line, line.quantity)] or {}) do
        if math.abs(stamp - line.stamp) <= CLOSE then hauled[line] = true end
      end
    end
  end
  return hauled
end

-- { all, sales, businesses, trade, transports, hunts, refugees }: lists of lines of the ledger, to look at
-- only, the same until something changes there or a transport is late. nil while loading.
local known = {}
function Journal.Lists()
  local _, version, sync = UH.Network.Version()
  if not sync then return nil end
  local now = UH.Network.Now() or 0
  if known.sync == sync and known.version == version and now < known.again then return known.lists end
  local lists = { all = {}, sales = {}, businesses = {}, trade = {}, transports = {}, hunts = {}, refugees = {} }
  local all = lists.all
  for _, entry in pairs(sync.ledger.places) do
    for _, line in pairs(entry.lines) do
      if CATEGORY[line.kind] and not Withdrawn(line) and not Ledger.Denied(sync.ledger, line) then all[#all + 1] = line end
    end
  end
  table.sort(all, Latest)
  local again = AddLates(all, now)
  for _, line in ipairs(all) do
    local list = lists[CATEGORY[line.kind]]
    list[#list + 1] = line
  end
  known = { sync = sync, version = version, lists = lists, again = again, hauled = Hauled(all) }
  return lists
end

-- Whether a sale of these lists was made by the carrier of a transport, for its owner.
function Journal.Hauled(line)
  return known.hauled ~= nil and known.hauled[line] == true
end
