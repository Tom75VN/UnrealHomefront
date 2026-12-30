local UH = UnrealHomefront
local Tavern, Round = UH.Tavern, UH.Round
local T = UH.Settings.tavern

-- The Tavern of a settlement in game (rules/tavern.lua): what it says, the sale, and the notice
-- to everyone of its faction when a party starts. Saved in the character: parties = { [place]
-- = the hour the last party told ends }.
local Party = {}
UH.Party = Party

-- What the Tavern of a settlement shows, or nil while loading:
--   phase = "hungry" (Food is missing in the stock of the settlement), "open", "full" (waits for
--     the end of the rest) or "party"
--   left = seconds until the end of the party, or of the rest while there is one, else nil
--   food, size = the gauge; stock = the Food missing before it opens; unit = Crowns for one Food
--   people = those a party brings at once, or still waiting for a home during one
--   homes = the free ones; materials = still missing to house all these people
function Party.State(id)
  local settlement = UH.Market.State(id)
  if not settlement then return nil end
  local tavern, now, refusal = settlement.tavern, UH.Network.Now(), Tavern.Refusal(settlement)
  local on, rested = Tavern.Party(settlement), Tavern.Rested(settlement)
  local state = { food = tavern.food, size = Tavern.Size(settlement), unit = Tavern.Unit(settlement), homes = Tavern.Homes(settlement) }
  state.stock = math.max(0, math.floor(UH.Price.Limit(settlement, "Food") - settlement.stock.Food))
  state.phase = on and "party" or state.food >= state.size and "full" or refusal == "hungry" and "hungry" or "open"
  if rested then state.left = math.max(0, (on and tavern.ends or rested) * 3600 - now) end
  state.people = on and tavern.late or Tavern.Coming(settlement)
  local short = math.max(0, state.people - state.homes)
  state.materials = short > 0
    and math.max(0, math.ceil(short * UH.Settings.settlement.materialsPerPlace - settlement.stock.Materials)) or 0
  return state
end

-- Seconds left to the party of this settlement, or nil without one. settlement: as Market.State gives it.
function Party.Left(settlement)
  if not settlement or not Tavern.Party(settlement) then return nil end
  return math.max(0, settlement.tavern.ends * 3600 - UH.Network.Now())
end

-- What the character would receive for up to quantity of its Food, or nil and why.
function Party.Quote(id, quantity)
  local settlement = UH.Market.State(id)
  if not settlement or not UH.Character() then return nil, "loading" end
  return Tavern.Quote(settlement, math.min(quantity, UH.Purse.Get("Food") or 0), UH.Purse.TaxOwed())
end

-- Whether it would buy any of what the character carries.
function Party.Buys(id)
  return Party.Quote(id, UH.Settings.ledger.maxUnits) ~= nil
end

-- Telling ------------------------------------------------------------------------------

local seen, due = {}, {}   -- by place: the version last looked at, and the hour a waiting party starts

local function Look(id)
  local state, character = UH.Network.State(id), UH.Character()
  local settlement = state and state.settlement
  if not settlement or not character then return end
  local rested = Tavern.Rested(settlement)
  due[id] = rested and settlement.tavern.food >= Tavern.Size(settlement) and rested or nil
  if not Tavern.Party(settlement) then return end
  if type(character.parties) ~= "table" then character.parties = {} end
  local ends = settlement.tavern.ends
  if character.parties[id] == ends then return end
  character.parties[id] = ends
  -- One that started long before the character came is no news.
  if settlement.hour - (ends - T.partyHours) <= 1 then UH.Run("party", UH.PartyStarted, id) end
end

-- Sells exactly the quote the player confirmed, as Market.Sell.
function Party.Sell(id, shown)
  if UH.Market.Here() ~= id then return nil, "away" end
  local quote, reason = Party.Quote(id, shown.quantity)
  if not quote then return nil, reason end
  if quote.quantity ~= shown.quantity or quote.net ~= shown.net then return nil, "changed" end
  local held = UH.Purse.Get("Food")
  local recorded
  recorded, reason = UH.Network.Act({ kind = "Y", place = id, quantity = quote.quantity })
  if not recorded then return nil, reason end
  if not UH.Purse.Spend("Food", quote.quantity) then return nil, "changed" end
  UH.Score.Sold("Food", quote.quantity, held)
  UH.Purse.Gain("Crowns", quote.net, UH.L("FROM_SALE"))
  UH.Purse.OweTax(quote.carry)
  UH.Guide.Sold()
  UH.Sound.Play("coins")
  Look(id)
  return quote
end

-- A settlement is only computed when something was sold to its Tavern, or when its party is
-- due: one a second at most.
local function Sold(entry)
  for _, line in pairs(entry and entry.lines or {}) do if line.kind == "Y" then return true end end
  return entry ~= nil and entry.settlement ~= nil and Tavern.Write(entry.settlement.tavern) ~= nil
end
UH.EverySecond(function()
  local _, _, sync = UH.Network.Version()
  if not sync or not UH.Character() then return end
  if seen.sync ~= sync then seen, due = { sync = sync }, {} end
  local hour = Round.Whole(UH.Network.Now() / 3600)
  for _, id in ipairs(UH.Market.List()) do
    local version = sync:Version(id)
    local late = due[id] and hour >= due[id]
    if seen[id] ~= version or late then
      seen[id] = version
      if late or Sold(sync.ledger.places[id]) then return Look(id) end
    end
  end
end)
