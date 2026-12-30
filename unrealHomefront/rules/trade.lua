local UH = UnrealHomefront
local S = UH.Settings
local Business, Security, Patron = UH.Business, UH.Security, UH.Patron

-- Trade between players (GDD 10): purchase orders of workshops and forges, sale
-- offers and transport orders of every business. The ledger keeps them as "deals" of
-- the owner, one per tag. A business publishes a few orders or transports at
-- once, in the slots "A", "B", "C":
--   order<business><slot>  { resource, price, left, at, last, lastPrice, changed }
--   offer<Resource>        { price, at, lastPrice, changed }
--   haul<business><slot>   { resource, units, reward, done, at, deadline, to, carrier, barred }
--                          to: a settlement, or a workshop or forge of the owner (Trade.To)
--                          barred: the hash of the last late carrier
--   account                    { paid, spent }
--   score                      { score, fortune, faction, at }: a character in the
--                              rankings (GDD 3), all in the place "RANK"; its
--                              faction is a side (Trade.Side)
--   guard                      { level }: the security of a zone (GDD 4); its owner is
--                              the faction, "A" or "H"
--   gift                       { given, at, before, beforeAt }: the Crowns given to a
--                              settlement in two weeks (rules/patron.lua)
-- price is in hundredths of a Crown and at is the date of the owner's last
-- publication. A closed deal is kept, so that an older copy never brings it back.
-- lastPrice, for the resource last in an order, is the price published before this
-- one, until the date changed; it still counts for a while after it.
-- account.paid counts the Crowns others owe the owner, account.spent those taken
-- from what the owner put aside. Both only grow: the Crowns themselves stay in
-- the purse of each character.
local Trade = {}
UH.Trade = Trade

-- Where every character's ranking entry is kept, and its highest numbers.
local RANK, MOST = "RANK", 999999999
Trade.RANK, Trade.MOST = RANK, MOST
local FACTION = { A = true, H = true }

-- A side: the faction, then a letter for the class, left out while it is not known.
local CLASSES = { WARRIOR = "w", PALADIN = "p", HUNTER = "h", ROGUE = "r", PRIEST = "t", SHAMAN = "s",
  MAGE = "m", WARLOCK = "l", DRUID = "d" }
local SIDES = {}
for faction in pairs(FACTION) do
  SIDES[faction] = { faction = faction }
  for class, letter in pairs(CLASSES) do SIDES[faction .. letter] = { faction = faction, class = class } end
end
Trade.SIDES = SIDES
function Trade.Side(faction, class)
  return faction .. (CLASSES[class or ""] or "")
end

-- The business whose goods are sold and carried.
local SOURCE = { Gold = "mine", Iron = "mine", Food = "farm", Wood = "forest", Tools = "forge", Materials = "workshop" }
Trade.SOURCE = SOURCE

local FIELDS = {
  account = { "paid", "spent" },
  order = { "resource", "price", "left", "at", "last", "lastPrice", "changed" },
  offer = { "price", "at", "lastPrice", "changed" },
  haul = { "resource", "units", "reward", "done", "at", "deadline", "to", "carrier", "barred" },
  score = { "score", "fortune", "faction", "at" },
  guard = { "level" },
  gift = { "given", "at", "before", "beforeAt" },
}
-- A third name would not fit in one message: barred is only a hash.
local TEXT = { resource = true, last = true, to = true, carrier = true, faction = true }

local ORDERED = Business.USED

-- Where a transport goes: a settlement, "EFEC01", or a workshop or a forge of the owner
-- there, "EFEC01w" or "EFEC01f". One letter, or the longest names would not fit in a message.
local MARKS, MARKED = { workshop = "w", forge = "f" }, { w = "workshop", f = "forge" }
function Trade.To(town, business)
  return town .. (MARKS[business] or "")
end

-- The settlement, and the workshop or forge there or nil.
function Trade.Where(to)
  local business = MARKED[string.sub(to, -1)]
  if business then return string.sub(to, 1, -2), business end
  return to, nil
end

local SLOTS, SLOT = {}, {}
for index = 1, S.market.perBusiness do
  SLOTS[index] = string.char(64 + index)
  SLOT[SLOTS[index]] = true
end
Trade.SLOTS = SLOTS

local TAGS = { account = { type = "account" }, score = { type = "score" }, guard = { type = "guard" },
  gift = { type = "gift" } }
for _, slot in ipairs(SLOTS) do
  for _, business in ipairs({ "workshop", "forge" }) do
    TAGS["order" .. business .. slot] = { type = "order", business = business, slot = slot }
  end
  for _, business in ipairs({ "mine", "farm", "forest", "workshop", "forge" }) do
    TAGS["haul" .. business .. slot] = { type = "haul", business = business, slot = slot }
  end
end
for resource, business in pairs(SOURCE) do
  TAGS["offer" .. resource] = { type = "offer", business = business, resource = resource }
end

-- Amounts ------------------------------------------------------------------------

-- The highest price of one unit in a place, in hundredths of a Crown: a few times
-- what the resource is worth there, by the potentials of its zone.
function Trade.MaxPrice(zone, resource)
  local base
  if resource == "Gold" then
    base = UH.Money.GoldBase()
  else
    base = UH.Price.Base({ zone = zone }, resource)
  end
  return math.floor(base * S.market.maxPriceTimes * 100)
end

-- The lowest price to publish an order at, in hundredths of a Crown: well above what the settlement
-- pays for one unit now (public, in Crowns). Only its owner checks it: public then moves.
function Trade.MinPrice(public)
  return math.ceil(public * (100 + S.market.orderAbovePercent) - 0.000001)
end

-- What a quantity is paid, rounded down like every sale.
function Trade.Total(units, price)
  return math.floor(units * price / 100)
end

-- The price suggested to a seller: a little under the best settlement.
function Trade.Advised(best)
  return math.max(1, math.floor(best * S.market.advisedPercent))
end

-- An order takes deliveries while it pays more than the settlement (public is
-- the settlement's price for one unit, in Crowns).
function Trade.Open(order, public)
  return order ~= nil and order.left >= 1 and order.price > public * 100
end

-- "closed", "open", "carried", or "late": open again, except for its carrier.
function Trade.Haul(haul, now)
  if not haul or haul.units < 1 or haul.done == 1 then return "closed" end
  if haul.carrier == "" then return "open" end
  return now < haul.deadline and "carried" or "late"
end

-- Whether this player was already late, or gave up, on this transport.
function Trade.Barred(haul, player)
  return player == haul.carrier or UH.Ledger.Hash(player) == haul.barred
end

function Trade.Deal(state, owner, tag)
  return state.deals[owner .. "," .. tag]
end

-- Whether a carrier is on its way for this business: it cannot be given up then.
function Trade.Carrying(state, owner, business, now)
  for _, slot in ipairs(SLOTS) do
    if Trade.Haul(Trade.Deal(state, owner, "haul" .. business .. slot), now) == "carried" then return true end
  end
  return false
end

-- Whole units of a licence that are not set aside for a transport.
function Trade.Free(state, owner, resource, stock)
  for _, slot in ipairs(SLOTS) do
    local haul = Trade.Deal(state, owner, "haul" .. SOURCE[resource] .. slot)
    if haul and haul.resource == resource and haul.units > 0 and haul.done == 0 then stock = stock - haul.units end
  end
  return math.max(0, math.floor(stock))
end

local function alive(state, owner, kind, now)
  local business = state.businesses[owner .. "," .. kind]
  if business and Business.State(business, now) ~= "lost" then return business end
  return nil
end
Trade.Alive = alive

-- Crowns the owner must have put aside in this place for what is still open.
-- A lost business closes its deals, except a transport already on its way.
function Trade.Committed(state, owner, now)
  local total = 0
  for _, deal in pairs(state.deals) do
    if deal.author == owner then
      if deal.type == "order" and deal.left > 0 and alive(state, owner, deal.business, now) then
        total = total + Trade.Total(deal.left, deal.price)
      elseif deal.type == "haul" then
        local status = Trade.Haul(deal, now)
        if status == "carried" or status ~= "closed" and alive(state, owner, deal.business, now) then
          total = total + deal.reward
        end
      end
    end
  end
  return total
end

-- Deals in the ledger -----------------------------------------------------------

function Trade.New(tag, author)
  local kind = TAGS[tag]
  local deal = { tag = tag, type = kind.type, business = kind.business, resource = kind.resource,
    slot = kind.slot, author = author, count = 0 }
  for _, field in ipairs(FIELDS[kind.type]) do deal[field] = TEXT[field] and "" or 0 end
  return deal
end

function Trade.Copy(deal)
  local copy = {}
  for key, value in pairs(deal) do copy[key] = value end
  return copy
end

function Trade.IsTag(tag)
  return TAGS[tag] ~= nil
end

function Trade.Describe(deal)
  local parts = { deal.tag, deal.author }
  for _, field in ipairs(FIELDS[deal.type]) do
    parts[#parts + 1] = TEXT[field] and deal[field] or string.format("%.0f", deal[field])
  end
  parts[#parts + 1] = string.format("%.0f", deal.count)
  return table.concat(parts, ",")
end

local function name(text)
  return #text <= 60 and not string.find(text, "[%c|,]")
end

-- The deal written by Describe, split in parts, or nil when nobody can have it.
-- zone: the potentials of its place.
function Trade.Read(day, parts, zone)
  local tag, author = parts[1], parts[2]
  if not TAGS[tag] or not author or author == "" or not name(author) then return nil end
  local deal = Trade.New(tag, author)
  local fields = FIELDS[deal.type]
  if #parts ~= 3 + #fields then return nil end
  for index, field in ipairs(fields) do
    local text = parts[2 + index]
    if TEXT[field] then
      if not name(text) then return nil end
      deal[field] = text
    else
      if not string.find(text, "^%-?%d+$") or #text > 12 then return nil end
      local value = tonumber(text)
      if value < 0 and field ~= "left" then return nil end
      deal[field] = value
    end
  end
  if deal.type == "order" and not ORDERED[deal.resource]
      or deal.type == "haul" and SOURCE[deal.resource] ~= deal.business
      or deal.type == "score" and (not SIDES[deal.faction] or deal.score > MOST or deal.fortune > MOST)
      or deal.type == "guard" and (not FACTION[author] or deal.level > Security.FULL)
      or deal.type == "gift" and not Patron.Possible(deal, day) then return nil end
  if not string.find(parts[#parts], "^%d+$") or #parts[#parts] > 9 then return nil end
  deal.count = tonumber(parts[#parts])
  local latest = (day + 1) * 86400
  local priced = deal.price and (SOURCE[deal.resource] or ORDERED[deal.resource])
  if deal.count < 1 or deal.at and deal.at > latest
      or priced and deal.price > Trade.MaxPrice(zone, deal.resource)
      or deal.units and deal.units > S.transport.maxUnits or deal.reward and deal.reward > S.transport.maxReward
      or deal.done and deal.done > 1 or deal.deadline and deal.deadline > latest + S.transport.seconds then
    return nil
  end
  if deal.lastPrice then
    local last = deal.last or deal.resource
    if deal.lastPrice == 0 then
      if deal.changed ~= 0 or deal.last and last ~= "" then return nil end
    elseif deal.changed > deal.at or deal.last and not ORDERED[last]
        or deal.lastPrice > Trade.MaxPrice(zone, last) then
      return nil
    end
  end
  return deal
end

-- Which of two copies everyone keeps: the owner's latest publication, then the
-- one that counted the most actions.
function Trade.Better(a, b, less)
  -- A score only grows: a new device never writes over it.
  if a.score and a.score ~= b.score then return a.score > b.score end
  if (a.at or 0) ~= (b.at or 0) then return (a.at or 0) > (b.at or 0) end
  if a.count ~= b.count then return a.count > b.count end
  return less(Trade.Describe(b), Trade.Describe(a))
end

-- Lines --------------------------------------------------------------------------

Trade.LINES = {
  Q = { "business", "slot", "resource", "units", "price" },           -- order published, changed or removed (0)
  V = { "owner", "business", "slot", "resource", "units", "total" },  -- delivery to an order
  F = { "resource", "price" },                                -- sale offer published or withdrawn (0)
  M = { "owner", "resource", "units", "total" },              -- purchase by a merchant
  H = { "slot", "resource", "units", "reward", "to" },                -- transport published or removed (0)
  A = { "owner", "slot", "resource", "since" },                       -- transport accepted
  L = { "owner", "slot", "resource", "since" },                       -- its goods loaded: only news, changes nothing
  G = { "owner", "slot", "resource", "since" },                       -- transport given up
  E = { "owner", "slot", "resource", "since", "units", "total" },     -- goods dropped: units sold, for total
  B = { "owner", "business", "resource", "units" },           -- the same goods, brought to a business of the owner
  K = { "faction", "score", "fortune" },                      -- a character in the rankings
  -- A finished hunting mission is two lines, since each place is computed alone:
  Z = { "faction" },                                          -- one more in this zone
  N = { "units" },                                            -- what the settlement pays: monsters not grey
  C = { "total" },                                            -- Crowns given to the settlement, destroyed
}

-- Whether goods can be carried there: a workshop or a forge only takes what it works with.
function Trade.Reaches(world, to, resource)
  local town, business = Trade.Where(to)
  return world.settlements[town] ~= nil and (not business or ORDERED[resource] ~= nil)
end

function Trade.Possible(world, line)
  local kind, town = line.kind, world.settlements[line.place]
  if line.owner and line.owner == line.author then return false end
  if kind == "K" then
    return line.place == RANK and SIDES[line.faction] ~= nil and line.score <= MOST and line.fortune <= MOST
  end
  if kind == "Z" then return world.zones[line.place] ~= nil and FACTION[line.faction] ~= nil end
  if kind == "N" then return town ~= nil and line.units >= 1 and line.units <= S.hunt.monsters end
  if kind == "C" then return town ~= nil and line.total >= S.patron.minimum and line.total <= MOST end
  local zone = town and town.zone or world.zones[line.place]
  if kind == "Q" or kind == "V" then
    if not town or line.business ~= "workshop" and line.business ~= "forge" or not SLOT[line.slot]
        or not ORDERED[line.resource] then return false end
    if kind == "Q" then
      return line.units <= S.ledger.maxUnits
        and (line.units == 0 or line.price >= 1 and line.price <= Trade.MaxPrice(zone, line.resource))
    end
    return line.units >= 1 and line.units <= S.ledger.maxUnits and line.total >= 1
      and line.total <= Trade.Total(line.units, Trade.MaxPrice(zone, line.resource))
  end
  if kind == "B" then
    return town ~= nil and MARKS[line.business] ~= nil and ORDERED[line.resource] ~= nil and SOURCE[line.resource] ~= nil
      and line.units >= 1 and line.units <= S.transport.maxUnits
  end
  -- A licence is in a zone, a workshop or a forge in a settlement.
  local made = SOURCE[line.resource]
  if not made or not (Business.IsLicence(made) and world.zones or world.settlements)[line.place] then return false end
  if kind ~= "F" and kind ~= "M" and not SLOT[line.slot] then return false end
  if kind == "F" then return line.price <= Trade.MaxPrice(zone, line.resource) end
  if kind == "M" then
    return line.units >= 1 and line.units <= S.ledger.maxUnits and line.total >= 1
      and line.total <= Trade.Total(line.units, Trade.MaxPrice(zone, line.resource))
  end
  if kind == "H" then
    if line.units == 0 then return line.reward == 0 and line.to == "" end
    return line.units <= S.transport.maxUnits and line.reward >= 1 and line.reward <= S.transport.maxReward
      and Trade.Reaches(world, line.to, line.resource)
  end
  if kind == "E" then
    return line.units <= S.transport.maxUnits and line.total <= line.units * 100
  end
  return true
end

local function deal(state, owner, tag)
  local key = owner .. "," .. tag
  local found = state.deals[key]
  if not found then
    found = Trade.New(tag, owner)
    state.deals[key] = found
  end
  found.count = found.count + 1
  return found
end

local function move(business, resource, units)
  if business and business.stock[resource] then
    business.stock[resource] = business.stock[resource] + units
    business.count = business.count + 1
  end
end

local function account(state, owner, paid, spent)
  local own = deal(state, owner, "account")
  own.paid, own.spent = own.paid + paid, own.spent + spent
end

-- A payment to a player, before tax: only read by Ledger.Crowns.
local function taxed(state, amount)
  state.taxed = (state.taxed or 0) + amount
end

-- An order or an offer at another price, 0 when it is withdrawn. A withdrawal is
-- not a price: publishing again keeps the one from before it.
local function publish(deal, resource, price, stamp)
  if deal.price > 0 and (deal.price ~= price or deal.resource ~= resource) then
    if deal.type == "order" then deal.last = deal.resource end
    deal.lastPrice, deal.changed = deal.price, stamp
  end
  deal.resource, deal.price, deal.at = resource, price, stamp
end

-- Whether a purchase or a delivery is at a price its owner published: the one of
-- that moment, or the one before while others may not have heard of the change.
-- Without it, anyone could take the goods of another for nothing (GDD 10).
local function agreed(deal, line)
  if not deal then return false end
  if deal.price > 0 and deal.resource == line.resource and line.total == Trade.Total(line.units, deal.price) then return true end
  return deal.lastPrice > 0 and (deal.last or deal.resource) == line.resource
    and line.stamp <= deal.changed + S.market.previousSeconds and line.total == Trade.Total(line.units, deal.lastPrice)
end

-- A purchase or a delivery agreed counts even when the business is gone: the other
-- player has already paid, or has already been paid. One that is not has no effect
-- on the owner; it counts as soon as a missing publication arrives.
local apply = {}

function apply.Q(state, line)
  local order = deal(state, line.author, "order" .. line.business .. line.slot)
  publish(order, line.resource, line.price, line.stamp)
  order.left = line.units
end

function apply.V(state, line)
  local tag = "order" .. line.business .. line.slot
  local published = Trade.Deal(state, line.owner, tag)
  if not agreed(published, line) then return end
  line.counted = true
  account(state, line.owner, 0, line.total)
  taxed(state, line.total)
  -- A slot given to another resource since is not touched.
  if published.resource == line.resource then
    local order = deal(state, line.owner, tag)
    order.left = order.left - line.units
  end
  move(alive(state, line.owner, line.business, line.stamp), line.resource, line.units)
end

function apply.F(state, line)
  publish(deal(state, line.author, "offer" .. line.resource), line.resource, line.price, line.stamp)
end

function apply.M(state, line)
  if not agreed(Trade.Deal(state, line.owner, "offer" .. line.resource), line) then return end
  line.counted = true
  account(state, line.owner, line.total, 0)
  taxed(state, line.total)
  move(alive(state, line.owner, SOURCE[line.resource], line.stamp), line.resource, -line.units)
end

function apply.H(state, line)
  local tag = "haul" .. SOURCE[line.resource] .. line.slot
  if Trade.Haul(Trade.Deal(state, line.author, tag), line.stamp) == "carried" then return end
  local haul = deal(state, line.author, tag)
  haul.resource = line.resource
  haul.units, haul.reward, haul.to, haul.at = line.units, line.reward, line.to, line.stamp
  haul.done, haul.deadline, haul.carrier, haul.barred = 0, 0, "", 0
end

-- The transport a carrier's line is about, when it is still the same publication.
local function about(state, line)
  local tag = "haul" .. SOURCE[line.resource] .. line.slot
  local haul = Trade.Deal(state, line.owner, tag)
  if not haul or haul.at ~= line.since or haul.resource ~= line.resource then return nil end
  return haul, tag
end

-- The first to accept keeps it: the lines are read in the same order by all.
function apply.A(state, line)
  local haul, tag = about(state, line)
  local status = Trade.Haul(haul, line.stamp)
  if status ~= "open" and status ~= "late" then return end
  if Trade.Barred(haul, line.author) then return end
  line.counted = true
  haul = deal(state, line.owner, tag)
  if haul.carrier ~= "" then haul.barred = UH.Ledger.Hash(haul.carrier) end
  haul.carrier, haul.deadline = line.author, line.stamp + S.transport.seconds
end

function apply.L() end

function apply.G(state, line)
  local haul, tag = about(state, line)
  if Trade.Haul(haul, line.stamp) ~= "carried" or haul.carrier ~= line.author then return end
  deal(state, line.owner, tag).deadline = line.stamp
end

-- Two carriers who could not know of each other are both paid (GDD 10).
function apply.E(state, line)
  local haul, tag = about(state, line)
  if not haul or haul.units < 1 or line.units > haul.units then return end
  line.counted = true
  haul = deal(state, line.owner, tag)
  haul.done = 1
  account(state, line.owner, line.total, haul.reward)
  taxed(state, haul.reward)   -- the goods themselves are a sale of the carrier
  move(alive(state, line.owner, haul.business, line.stamp), line.resource, -line.units)
end

-- The goods of a transport, in the workshop or forge of its owner: nothing is sold,
-- so nobody pays there and there is no tax.
function apply.B(state, line)
  move(alive(state, line.owner, line.business, line.stamp), line.resource, line.units)
end

function apply.K(state, line)
  local own = deal(state, line.author, "score")
  own.score = math.max(own.score, line.score)
  own.fortune, own.faction, own.at = line.fortune, line.faction, line.stamp
end

-- No more missions of one character count in a place than it can finish in a day:
-- the first ones, the same for everyone.
local function daily(state, line)
  local key = line.kind .. line.author .. "/" .. UH.Money.Day(line.stamp)
  state.missions = state.missions or {}
  state.missions[key] = (state.missions[key] or 0) + 1
  return state.missions[key] <= S.hunt.perDay
end

function apply.Z(state, line)
  if not daily(state, line) then return end
  local guard = deal(state, line.faction, "guard")
  guard.level = Security.Raise(guard.level)
end

function apply.N(state, line)
  if not daily(state, line) then return end
  state.settlement.treasury = state.settlement.treasury - line.units * S.hunt.crowns
end

function apply.C(state, line)
  Patron.Give(deal(state, line.author, "gift"), line.total, line.stamp)
  state.gifts = state.gifts + line.total
end

-- line.counted: whether a V, M, A or E had its effect the last time its place was computed. Only
-- the notices read it (ui/told.lua): no result, message or save depends on it.
function Trade.Apply(state, line)
  line.counted = nil
  apply[line.kind](state, line)
end

-- A business bought again starts with nothing published.
function Trade.Reset(state, owner, business, stamp)
  for _, found in pairs(state.deals) do
    if found.author == owner and found.business == business then
      if found.left then found.left = 0 end
      if found.units then found.units = 0 end
      if found.price then publish(found, found.resource, 0, stamp) end
      found.at, found.count = stamp, found.count + 1
    end
  end
end
