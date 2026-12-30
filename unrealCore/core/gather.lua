local Core = UnrealCore
local Solo, Store = Core.solo, Core.Store

-- Gold, Wood and Food gathered by hand without Warfront, with its amounts
-- (GDD 5). With Warfront, it does this itself and nothing here runs.
--
-- Every player shares the stock of a place:
-- - with the others without Warfront, by the line "UC1:G,<place>,<left>,<1|0>",
--   when one starts or stops, every 30 seconds, and to correct a wrong stock;
-- - with those who have Warfront, by its own lines. Core says it is gathering
--   (P), follows the stock Warfront announces (X), and tells a newcomer what is
--   left (X with an age, a hint Warfront never prefers to its own count).
--
-- What a place holds depends on its zone (Core.Sites). Both kinds of lines carry its
-- stock on one scale, that of an average zone, which every version reads: 0 to 320 for
-- a mine that holds 500 (Warfront's decision UW-0047).
local Gather = {}
Core.Gather = Gather

local AMOUNT, SECONDS, KINDS = Core.Rules.amount, Core.Rules.seconds, Core.Rules.kinds

local PREFIX, WARFRONT = "UC1", "WF" .. Core.Rules.level
Gather.WARFRONT = WARFRONT
local LINE_SECONDS, FORGET_SECONDS = 30, 75
local WARFRONT_SECONDS = 600     -- a Warfront player heard this recently is still there
local COUNTED_SECONDS = 90       -- a stock counted by Warfront is right this long
local MARGIN = 3 * AMOUNT
local MAX_CREW, MAX_PLAYERS = 40, 200

local crews = {}                 -- [place][player] = when last heard gathering
local cores = {}                 -- [player without Warfront] = when last heard
local heard = {}                 -- [player with Warfront] = { tag, version, at }
local counted, epochs = {}, {}   -- [place] = when Warfront last counted it, and its epoch
local due, answer, reply = {}, {}, {}
local told = {}                  -- [place] = our last line said "gathering"
local here                       -- { id, nextAt } while the character gathers
local waiting                    -- away with nothing left: stays out until back
local refusal
local gained, untold             -- the last gain not shown yet: resource, amount
local session, sequence = nil, 0

-- resource, stock when full, refill a minute, and scale: the full stock in the lines.
local infos = {}
local function Info(id)
  local kind = KINDS[Solo.SiteKind(id)]
  if kind and not infos[id] then
    local stock = Core.Sites[id].stock
    infos[id] = { resource = kind.resource, stock = stock, refill = kind.refill * stock / kind.stock, scale = kind.stock }
  end
  return kind and infos[id]
end

-- Rounded up on the way out: what is not empty never reads 0.
local function ToLine(level, info)
  return math.ceil(math.floor(level) * info.scale / info.stock)
end

local function FromLine(units, info)
  return math.floor(units * info.stock / info.scale)
end

local function Crew(id)
  local count = 0
  for _ in pairs(crews[id] or {}) do count = count + 1 end
  return count
end

-- The place brought to now. Our own ticks are taken one by one; a stock refills
-- only when nobody gathers, and a clock set back never refills it.
local function Current(id)
  local saved, info = Store.Realm(Solo.Realm()), Info(id)
  if not saved or not info then return nil end
  local now = Core.Epoch()
  local site = saved.sites[id]
  if type(site) ~= "table" or type(site.level) ~= "number" or type(site.at) ~= "number" or site.level ~= site.level then
    site = { level = info.stock, at = now }
    saved.sites[id] = site
  end
  local elapsed, others = math.max(0, now - site.at), Crew(id)
  site.at = now
  site.level = math.min(info.stock, site.level)  -- a save from before the zone counted
  if others > 0 then
    site.level = math.max(0, site.level - others * AMOUNT * elapsed / SECONDS)
  elseif not (here and here.id == id) then
    site.level = math.min(info.stock, site.level + info.refill * elapsed / 60)
  end
  return site, info
end

-- Warfront's lines -----------------------------------------------------------------------

-- What our own lines must carry: the campaign of most Warfront players heard, and
-- the version most of them show. A version of our own would be wrong after an
-- update of Warfront, which counts a stock by the version of the line. nil when
-- none was heard: then nobody with Warfront shares a stock with us.
local function Most(field, tag)
  local votes, best = {}, nil
  for _, line in pairs(heard) do
    local value = line[field]
    if not tag or line.tag == tag then
      votes[value] = (votes[value] or 0) + 1
      if not best or votes[value] > votes[best] or votes[value] == votes[best] and value < best then best = value end
    end
  end
  return best
end

local function Tag(now)
  for name, line in pairs(heard) do
    if now - line.at > WARFRONT_SECONDS then heard[name] = nil end
  end
  local tag = Most("tag")
  return tag, tag and Most("version", tag)
end

local DIGITS = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"
local function Base36(value)
  local text = ""
  repeat
    local digit = value % 36
    text = string.sub(DIGITS, digit + 1, digit + 1) .. text
    value = (value - digit) / 36
  until value == 0
  return text
end

local function SendWarfront(kind, body, now)
  local tag, version = Tag(now)
  if not tag then return end
  session = session or string.format("%08X", (Core.Epoch() * 16 + math.random(0, 15)) % 4294967296)
  sequence = sequence + 1
  return Core.SendLine(table.concat({ WARFRONT, version, kind, session, Base36(sequence), tag, body }, ":"))
end

local function SendPresence(id, status, now)
  return SendWarfront("P", id .. "," .. (Solo.Faction() or "H") .. "," .. status .. ",R", now)
end

-- Our lines ------------------------------------------------------------------------------

local function SendState(id, now)
  local site, info = Current(id)
  local gathering = here ~= nil and here.id == id
  if not site or not Core.Send(PREFIX, "G," .. id .. "," .. ToLine(site.level, info) .. "," .. (gathering and 1 or 0)) then return end
  if gathering or told[id] then SendPresence(id, gathering and "I" or "O", now) end
  told[id] = gathering or nil
  answer[id] = nil
  due[id] = gathering and now + LINE_SECONDS or nil
end

local function SendLines(now)
  for id, at in pairs(due) do
    if now >= at then return SendState(id, now) end
  end
  for id, at in pairs(answer) do
    if now >= at then
      answer[id] = nil
      return SendState(id, now)
    end
  end
  for id, at in pairs(reply) do
    if now >= at then
      reply[id] = nil
      local site, info = Current(id)
      local gathering = here ~= nil and here.id == id
      if gathering then SendPresence(id, "I", now) end
      if site then
        SendWarfront("X", table.concat({ id, epochs[id] or 0, 0, ToLine(site.level, info), Crew(id) + (gathering and 1 or 0), 1,
          Solo.Faction() or "H", gathering and "I" or "O" }, ","), now)
      end
      return
    end
  end
end

-- Gathering ------------------------------------------------------------------------------

local function Stop(now)
  if not here then return end
  local id = here.id
  Current(id)
  here = nil
  due[id] = told[id] and now or nil
end

local function Follow(now)
  for name, at in pairs(cores) do
    if now - at > FORGET_SECONDS then cores[name] = nil end
  end
  local saved = Store.Realm(Solo.Realm())
  for id in pairs(saved.sites) do
    local site, info = Current(id)
    for name, at in pairs(crews[id] or {}) do
      if now - at > FORGET_SECONDS then crews[id][name] = nil end
    end
    -- A full place nobody gathers leaves the save; so does an unknown one.
    if not site or site.level >= info.stock and Crew(id) == 0 and not (here and here.id == id) then saved.sites[id] = nil end
  end
end

function Gather.Tick(now)
  Follow(now)
  local id, kind, allowed = Solo.Site()
  local info = KINDS[kind]
  refusal = nil
  if info then
    local owned, limit = Solo.Get(info.resource)
    -- GDD 5: away, the character stops once nothing is left, so that the stock
    -- can refill, and starts again only when the player is back.
    if not Solo.Away() then waiting = nil elseif Current(id).level < 1 then waiting = true end
    refusal = not allowed and Solo.Refusal() or owned >= limit and "full" or waiting and "away" or nil
  end
  local gathering = info ~= nil and refusal == nil
  if here and (not gathering or here.id ~= id) then Stop(now) end
  if gathering and not here then
    Current(id)                  -- its refill ends now
    here = { id = id, nextAt = now + SECONDS }
    due[id] = now
    SendWarfront("Q", id, now)
  end
  if here and now >= here.nextAt then
    here.nextAt = math.max(here.nextAt + SECONDS, now)
    local site = Current(id)
    local added = Solo.Add(info.resource, math.min(AMOUNT, math.floor(site.level)))
    site.level = site.level - added
    if added > 0 then gained, untold = info.resource, added end
  end
  SendLines(now)
end

-- The last gain, once.
function Gather.Next()
  local resource, amount = gained, untold
  gained, untold = nil, nil
  return resource, amount
end

function Gather.Present(id, player)
  local at = crews[id] and crews[id][player]
  return at ~= nil and Core.Now() - at <= FORGET_SECONDS
end

-- For a map: what a place has left, what it holds when full and its resource.
-- An untouched one is full and stays out of the save.
function Gather.Stock(id)
  local saved, info = Store.Realm(Solo.Realm()), Info(id)
  if not saved or not info then return nil end
  if saved.sites[id] == nil then return info.stock, info.stock, info.resource end
  local site = Current(id)
  return math.floor(site.level), info.stock, info.resource
end

-- For the windows: nil outside a gathering place.
function Gather.View()
  local id = Solo.Here()
  local site, info = nil, nil
  if id then site, info = Current(id) end
  if not site then return nil end
  local owned, limit = Solo.Get(info.resource)
  return { name = Core.Sites[id].name, resource = info.resource, owned = owned, limit = limit, left = math.floor(site.level), stock = info.stock,
    count = Crew(id) + (here and here.id == id and 1 or 0), refusal = refusal }
end

-- Reception ------------------------------------------------------------------------------

-- A player gathers in one place at a time.
local function Note(id, player, gathering, now)
  for other, crew in pairs(crews) do
    if crew[player] and (other ~= id or not gathering) then
      Current(other)             -- counted until now
      crew[player] = nil
    end
  end
  if not gathering then return end
  Current(id)
  crews[id] = crews[id] or {}
  if crews[id][player] or Crew(id) < MAX_CREW then crews[id][player] = now end
end

local function Counted(id, now)
  return counted[id] ~= nil and now - counted[id] <= COUNTED_SECONDS
end

Core.Listen(PREFIX, function(body, sender, now)
  if Core.Backend() ~= Solo then return end
  local _, _, id, level, gathering = string.find(body, "^G,([^,]+),(%d%d?%d?),([01])$")
  local info = id and Info(id)
  level = tonumber(level)
  if not info or level > info.scale then return end
  level = FromLine(level, info)
  cores[sender], heard[sender] = now, nil
  Note(id, sender, gathering == "1", now)
  local site = Current(id)
  answer[id] = nil
  if not site or Counted(id, now) then return end
  -- The lower stock is right: a player who just arrived believes the place full.
  if level < site.level - MARGIN then
    site.level = level
  elseif level > site.level + MARGIN then
    answer[id] = now + 0.5 + math.random() * 2.5
  end
end)

local players = 0
local function Hear(sender, tag, version, now)
  if not heard[sender] then
    players = 0
    for _ in pairs(heard) do players = players + 1 end
    if players >= MAX_PLAYERS then return end
  end
  heard[sender] = { tag = tag, version = version, at = now }
end

-- Players on a later level of Warfront: their mines are no longer shared with us.
-- Two of them are needed, one could lie.
local newer
function Gather.OnNewer(body, sender)
  if Gather.outdated or not string.find(body, "^%d+%.%d+%.%d+:") then return end
  if newer and newer ~= sender then Gather.outdated = true end
  newer = newer or sender
end

local LINE = "^(%d[%w%.%-]*):([A-Z][A-Z0-9]*):[0-9A-F]+:[0-9A-Z]+:([0-9A-Z]+%.[0-9A-Z]+%.[0-9A-Z%.%-]+):(.*)$"
function Gather.OnWarfront(body, sender, now)
  -- Already followed by its own lines; later, the player may have Warfront.
  if cores[sender] and now - cores[sender] <= FORGET_SECONDS then return end
  local _, _, version, kind, tag, fields = string.find(body, LINE)
  if not kind or #version > 12 or #tag > 20 then return end
  -- A question or a hint may come from a player without Warfront.
  if kind == "P" then
    Hear(sender, tag, version, now)
    local _, _, id, status = string.find(fields, "^([^,]+),[AH],([INO]),R$")
    if not id or not Info(id) then return end
    local known = crews[id] and crews[id][sender]
    Note(id, sender, status == "I", now)
    -- A Warfront player who starts beside us must know we are here.
    if status == "I" and not known and here and here.id == id then due[id] = math.min(due[id] or now + 2, now + 2) end
  elseif kind == "Q" then
    -- Its own players answer first when one of them counts this place.
    if Info(fields) and not Counted(fields, now) and Store.Realm(Solo.Realm()).sites[fields] then
      reply[fields] = reply[fields] or now + 0.5 + math.random() * 2.5
    end
  elseif kind == "X" then
    local _, _, id, epoch, stock, crew, age, status = string.find(fields, "^([^,]+),(%d+),%d+,(%d+),(%d+),(%d+),[AH],([INO])$")
    local info = id and Info(id)
    stock, epoch, age = tonumber(stock), tonumber(epoch), tonumber(age)
    if not info or #tostring(stock) > 3 or stock > info.scale or epoch > 999999 then return end
    stock = FromLine(stock, info)
    reply[id], epochs[id] = nil, epoch
    if age == 0 then
      Hear(sender, tag, version, now)
      Note(id, sender, status == "I", now)
      Current(id).level = stock
      counted[id] = status ~= "O" and now or nil
    elseif not Counted(id, now) then
      local site = Current(id)
      -- An older count: it has refilled since, unless someone was gathering.
      if tonumber(crew) == 0 then stock = math.min(info.stock, stock + info.refill * age / 60) end
      if stock < site.level - MARGIN then site.level = stock end
    end
  end
end
