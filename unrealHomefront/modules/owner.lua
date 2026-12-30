local UH = UnrealHomefront
local Business, Round = UH.Business, UH.Round

-- The businesses of the character, in game. Every action is recorded in the
-- ledger first and paid only then: a refusal takes nothing.
local Owner = {}
UH.Owner = Owner

local SITES = { GOLD_MINE = "mine", FARM = "farm", FOREST = "forest" }

-- What can be bought or managed where the character stands: { place, kind } for
-- the workshop and the forge of a settlement, and for the mine, farm or forest
-- of the zone. Any place of the same type in the zone will do (GDD 6).
function Owner.Here()
  local list = {}
  local core = UH.Core()
  if not core then return list end
  local town = UH.Market.Here()
  if town then
    list[1], list[2] = { place = town, kind = "workshop" }, { place = town, kind = "forge" }
  end
  local _, site = core.Site()
  local map = core.Position()
  if site and SITES[site] and map then
    for id, zone in pairs(UH.World.zones) do
      if core.MapKey(zone.map) == map then list[#list + 1] = { place = id, kind = SITES[site] } end
    end
  end
  return list
end

function Owner.IsHere(place, kind)
  for _, here in ipairs(Owner.Here()) do
    if here.place == place and here.kind == kind then return true end
  end
  return false
end

-- One business of the character: { place, kind, business, state = "active" or
-- "late" }, or nil when it has none there or lost it.
function Owner.Get(place, kind)
  local state, me = UH.Network.State(place), UH.Core() and UH.Core().Me()
  local business = state and me and state.businesses[UH.Ledger.Key(me, kind)]
  local status = business and Business.State(business, UH.Network.Now())
  if not business or status == "lost" then return nil end
  return { place = place, kind = kind, business = business, state = status }
end

-- All of them, the first to pay first.
function Owner.List()
  local list = {}
  for _, place in ipairs(UH.Network.Places()) do
    for _, kind in ipairs({ "workshop", "forge", "mine", "farm", "forest" }) do
      list[#list + 1] = Owner.Get(place, kind)
    end
  end
  table.sort(list, function(a, b)
    if a.business.paidUntil ~= b.business.paidUntil then return a.business.paidUntil < b.business.paidUntil end
    if a.place ~= b.place then return a.place < b.place end
    return a.kind < b.kind
  end)
  return list
end

-- What it makes and has no room left for.
function Owner.Full(own)
  local licence, zone, list = Business.IsLicence(own.kind), UH.Network.Zone(own.place), {}
  for _, resource in ipairs({ "Gold", "Iron", "Food", "Wood", "Tools", "Materials" }) do
    local made = Business.PRODUCT[own.kind] == resource
    if licence then made = UH.Settings.business.licence.perDay[own.kind][resource] ~= nil end
    if made then
      local limit = Business.Limit(own.kind, resource, zone)
      if limit >= 1 and limit - own.business.stock[resource] < 1 then list[#list + 1] = resource end
    end
  end
  return list
end

-- What a workshop or a forge lacks to make anything.
function Owner.Missing(own)
  local list = {}
  if Business.IsLicence(own.kind) then return list end
  for _, resource in ipairs({ "Iron", "Wood" }) do
    if own.business.stock[resource] < 1 then list[#list + 1] = resource end
  end
  return list
end

-- In one word: "late", "full", "empty" (nothing to work with) or "active".
function Owner.Status(own)
  if own.state == "late" then return "late" end
  if Owner.Full(own)[1] then return "full" end
  return Owner.Missing(own)[1] and "empty" or "active"
end

-- When a workshop or a forge at work has more to show: { units, left in seconds, share of the
-- wait that is gone }. Its stock grows once a minute (UH.Network.State), so the wait ends with
-- the minute that completes a unit.
function Owner.Next(own)
  local stock, pace = own.business.stock[Business.PRODUCT[own.kind]], Business.Pace(own.business) / 60
  local whole, now = math.floor(stock), UH.Network.Now()
  -- Bought during this very minute, it began after it.
  local late = math.max(0, (own.business.since or 0) - (now - now % 60)) / 60
  local minutes = math.max(1, math.ceil((whole + 1 - stock) / pace + late - 1e-6))
  local left = minutes * 60 - now % 60
  return { units = math.max(1, math.floor(stock + (minutes - late) * pace + 1e-6) - whole), left = left,
    share = math.max(0, 1 - left / math.max(60, 60 / pace)) }
end

-- Licences of the character's faction and of this type in a zone.
local function Owners(state, kind, faction)
  local count, now = 0, UH.Network.Now()
  for _, business in pairs(state.businesses) do
    if business.kind == kind and business.faction == faction and Business.State(business, now) ~= "lost" then count = count + 1 end
  end
  return count
end

-- The security of a zone for the character's faction (rules/security.lua).
function Owner.Security(zone)
  local state = UH.Network.State(zone)
  local guard = state and UH.Trade.Deal(state, UH.Core().Faction(), "guard")
  return guard and guard.level or 0
end

-- How many share the production, and the most made per day: { Iron = 840, ... }. With
-- extra, before buying, the security of the zone is left out: it does not last.
function Owner.Output(place, kind, extra)
  local state = UH.Network.State(place)
  if not Business.IsLicence(kind) then return nil, { [Business.PRODUCT[kind]] = UH.Settings.production.privateMaxPerDay } end
  local owners = Owners(state, kind, UH.Core().Faction())
  return owners, Business.DailyOutput(kind, UH.Network.Zone(place), math.max(1, owners + (extra or 0)),
    not extra and Owner.Security(place) or 0)
end

-- Buying ----------------------------------------------------------------------------

-- The settlement itself for a workshop or a forge; for a licence, any settlement
-- of the character's faction in the zone. Checked here only, never on the lines
-- of the others: a player whose list of settlements is older must still count them.
local function Settled(place, kind)
  local faction, zone = UH.Core().Faction(), UH.World.zones[place]
  if not Business.IsLicence(kind) then
    local town = UH.World.settlements[place]
    return town ~= nil and town.faction == faction
  end
  for _, town in pairs(UH.World.settlements) do
    if zone and town.map == zone.map and town.faction == faction then return true end
  end
  return false
end

-- What the player reads before buying: { price, owners, output, upkeep, total },
-- upkeep being the weekly price of this one and total that of all its businesses,
-- this one included: each makes the others dearer. The second value is why it
-- cannot buy now: "loading", "owned", "faction", "unsettled" (its faction has no
-- settlement in the zone), "barren" (a licence that would never make anything),
-- "away" or "crowns".
function Owner.Offer(place, kind)
  local crowns = UH.Purse.Get("Crowns")
  if not UH.Network.State(place) or not crowns then return nil, "loading" end
  local list = Owner.List()
  local owners, output = Owner.Output(place, kind, 1)
  local offer = { price = Business.PurchasePrice(kind, owners or 0), owners = owners, output = output,
    upkeep = Business.Upkeep(kind, #list + 1) }
  offer.total = offer.upkeep
  for _, own in ipairs(list) do offer.total = offer.total + Business.Upkeep(own.kind, #list + 1) end
  local allowed, reason = Business.CanBuy(list, kind, place, Settled(place, kind))
  if not allowed then return offer, reason end
  local made = 0
  for _, amount in pairs(output) do made = made + amount end
  if made <= 0 then return offer, "barren" end
  if not Owner.IsHere(place, kind) then return offer, "away" end
  if crowns < offer.price then return offer, "crowns" end
  return offer
end

-- Buys at the price shown. true, or nil and why; nothing is paid then.
function Owner.Buy(place, kind, shown)
  local offer, reason = Owner.Offer(place, kind)
  if not offer or reason then return nil, reason end
  if offer.price ~= shown.price then return nil, "changed" end
  local recorded, why = UH.Network.Act({ kind = "O", place = place, business = kind, faction = UH.Core().Faction() })
  if not recorded then return nil, why end
  UH.Purse.Spend("Crowns", offer.price)
  UH.Score.Bought(place, kind, offer.price)
  UH.Sound.Play("business")
  return true
end

-- Upkeep, from anywhere --------------------------------------------------------------

-- One week of every business of the character.
function Owner.TotalUpkeep()
  local list, total = Owner.List(), 0
  for _, own in ipairs(list) do total = total + Business.Upkeep(own.kind, #list) end
  return total
end

-- The price of one week, or nil and why: "gone" or "paid" (one week in advance at
-- most).
function Owner.Upkeep(place, kind)
  local own = Owner.Get(place, kind)
  if not own then return nil, "gone" end
  if not Business.CanPay(own.business, UH.Network.Now()) then return nil, "paid" end
  return Business.Upkeep(kind, #Owner.List())
end

function Owner.Pay(place, kind, shown)
  local price, reason = Owner.Upkeep(place, kind)
  if not price then return nil, reason end
  if price ~= shown then return nil, "changed" end
  if (UH.Purse.Get("Crowns") or 0) < price then return nil, "crowns" end
  local recorded, why = UH.Network.Act({ kind = "P", place = place, business = kind })
  if not recorded then return nil, why end
  UH.Purse.Spend("Crowns", price)
  UH.Sound.Play("coins")
  return true
end

-- Giving up, from anywhere -----------------------------------------------------------

-- Why it cannot be given up now, or nil: "gone" or "hauled" (a carrier is on its way).
function Owner.Held(place, kind)
  local own, state = Owner.Get(place, kind), UH.Network.State(place)
  if not own or not state then return "gone" end
  if UH.Trade.Carrying(state, own.business.author, kind, UH.Network.Now()) then return "hauled" end
  return nil
end

-- Whether the character gave this one up: it was not lost.
function Owner.GaveUp(place, kind)
  local state, me = UH.Network.State(place), UH.Core() and UH.Core().Me()
  return state ~= nil and me ~= nil and state.gone[UH.Ledger.Key(me, kind)] ~= nil
end

-- What all the others cost a week: now, then without this one.
function Owner.UpkeepWithout(place, kind)
  local list, now, after = Owner.List(), 0, 0
  for _, own in ipairs(list) do
    if own.place ~= place or own.kind ~= kind then
      now, after = now + Business.Upkeep(own.kind, #list), after + Business.Upkeep(own.kind, #list - 1)
    end
  end
  return now, after
end

-- For good: its stock is lost and no Crowns are paid back. true, or nil and why.
function Owner.Abandon(place, kind)
  local reason = Owner.Held(place, kind)
  if reason then return nil, reason end
  local recorded, why = UH.Network.Act({ kind = "U", place = place, business = kind })
  if not recorded then return nil, why end
  return true
end

-- Goods, on the spot -----------------------------------------------------------------

-- What the character can take out of its mine, farm or forest: { quantity }, or
-- nil and why: "gone", "empty" or "bag" (no room left to carry more).
function Owner.QuoteTake(place, kind, resource, quantity)
  local own = Owner.Get(place, kind)
  if not own then return nil, "gone" end
  -- What is set aside for a transport is not there to be taken.
  local stock = UH.Trade.Free(UH.Network.State(place), own.business.author, resource, own.business.stock[resource])
  if stock < 1 then return nil, "empty" end
  local carried, limit = UH.Purse.Get(resource)
  if not carried then return nil, "loading" end
  local room = limit and limit - carried or stock
  if room < 1 then return nil, "bag" end
  return { quantity = math.min(quantity, stock, room, UH.Settings.ledger.maxUnits) }
end

function Owner.Take(place, kind, resource, shown)
  if not Owner.IsHere(place, kind) then return nil, "away" end
  local quote, reason = Owner.QuoteTake(place, kind, resource, shown.quantity)
  if not quote then return nil, reason end
  if quote.quantity ~= shown.quantity then return nil, "changed" end
  local recorded, why = UH.Network.Act({ kind = "T", place = place, business = kind, resource = resource, quantity = quote.quantity })
  if not recorded then return nil, why end
  UH.Purse.Gain(resource, quote.quantity)
  UH.Score.Moved()
  UH.Score.Taken(resource, quote.quantity)
  UH.Sound.Play("goods")
  return quote
end

-- What the character can put in its workshop or forge: { quantity, tax, carry },
-- or nil and why: "gone", "none", "storage" (it is full) or "crowns" (the tax).
function Owner.QuoteDeposit(place, kind, resource, quantity)
  local own, state = Owner.Get(place, kind), UH.Network.State(place)
  if not own then return nil, "gone" end
  quantity = math.min(quantity, UH.Purse.Get(resource) or 0, UH.Settings.ledger.maxUnits)
  if quantity < 1 then return nil, "none" end
  local fits, tax, carry = Business.QuoteDeposit(own.business, state.settlement, resource, quantity, UH.Purse.TaxOwed())
  if fits < 1 then return nil, "storage" end
  if (UH.Purse.Get("Crowns") or 0) < tax then return nil, "crowns" end
  return { quantity = fits, tax = tax, carry = carry }
end

function Owner.Deposit(place, kind, resource, shown)
  if not Owner.IsHere(place, kind) then return nil, "away" end
  local quote, reason = Owner.QuoteDeposit(place, kind, resource, shown.quantity)
  if not quote then return nil, reason end
  if quote.quantity ~= shown.quantity or quote.tax ~= shown.tax then return nil, "changed" end
  local recorded, why = UH.Network.Act({ kind = "D", place = place, business = kind, resource = resource, quantity = quote.quantity })
  if not recorded then return nil, why end
  UH.Purse.Spend(resource, quote.quantity)
  if quote.tax > 0 then UH.Purse.Spend("Crowns", quote.tax) end
  UH.Purse.OweTax(quote.carry)
  UH.Sound.Play("goods")
  return quote
end
