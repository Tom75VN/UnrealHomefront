local UH = UnrealHomefront
local S = UH.Settings
local Trade = UH.Trade

-- The two rankings, of both factions (GDD 3). Score: one point for each unit gathered
-- by hand (not the Iron, which comes on top of the Gold) and for every five
-- carried to a settlement that buys them; it is never reset. Fortune: the Crowns, those put
-- aside, and what was paid for the businesses still owned.
-- Saved in the character: score, ownGoods (taken from its businesses and not sold
-- yet), carried (units still short of a point), paid (price of each business),
-- rank (what the others were last told).
local Score = {}
UH.Score = Score

local MOST = Trade.MOST
local GATHERED = { GOLD_MINE = "Gold", FARM = "Food", FOREST = "Wood" }

local floor, max, min = math.floor, math.max, math.min

local function Number(value)
  value = tonumber(value)
  return value and value > 0 and value < 1e12 and floor(value) or 0
end

local function Table(character, key)
  if type(character[key]) ~= "table" then character[key] = {} end
  return character[key]
end

function Score.Get()
  local character = UH.Character()
  return character and Number(character.score) or 0
end

-- Shown above the head too; an error of the display must not stop a sale.
local function Give(points)
  local character = UH.Character()
  if not character or points <= 0 then return end
  local before = Score.Get()
  character.score = min(MOST, before + points)
  UH.Run("float", UH.Float, "Score", character.score - before)
end

-- Units gathered by hand.
function Score.Add(units)
  Give(Number(units) * S.score.perUnit)
end

-- Units a settlement bought from the player who carried them. What is short of a
-- point waits for the next load.
function Score.Carried(units)
  local character = UH.Character()
  if not character then return end
  local total = Number(character.carried) + Number(units)
  character.carried = total % S.score.carriedPerPoint
  Give(floor(total / S.score.carriedPerPoint))
end

-- Gathering ---------------------------------------------------------------------

-- What was carried a second ago, in the same place.
local last

-- To call when something else than gathering adds to what is carried.
function Score.Moved()
  last = nil
end

local function Gathering()
  local core = UH.Core()
  local id, kind
  if core and UH.Character() then id, kind = core.Site() end
  local resource = kind and GATHERED[kind]
  local amount
  if resource then amount = UH.Purse.Get(resource) end
  if not amount then
    last = nil
    return
  end
  if last and last.id == id and last.resource == resource then
    local gained = amount - last.amount
    -- A larger step is not gathering: a delivery, or the save of another device.
    if gained > 0 and gained <= S.score.gatherCap then
      Score.Add(gained)
      UH.Refugees.Gathered(id, gained)
    end
  end
  last = { id = id, resource = resource, amount = amount }
end

-- Goods of one's own businesses ---------------------------------------------------

function Score.Taken(resource, units)
  local character = UH.Character()
  if not character then return end
  local goods = Table(character, "ownGoods")
  goods[resource] = Number(goods[resource]) + units
end

-- Goods sold to a settlement: held is what was carried before it. All Supplies were
-- earned by the character itself.
function Score.Sold(resource, units, held)
  if resource == "Supplies" then
    Score.Carried(units)
    return
  end
  local character = UH.Character()
  if not character then return end
  local goods = Table(character, "ownGoods")
  local own = min(Number(goods[resource]), Number(held))
  local carried = min(units, own)
  goods[resource] = own - carried
  Score.Carried(carried)
end

-- Fortune -------------------------------------------------------------------------

function Score.Bought(place, kind, price)
  local character = UH.Character()
  if character then Table(character, "paid")[kind .. ":" .. place] = price end
end

function Score.Fortune()
  local character = UH.Character()
  local total = UH.Purse.Get("Crowns")
  if not character or not total then return nil end
  for _, record in pairs(type(character.trade) == "table" and character.trade or {}) do
    if type(record) == "table" then total = total + Number(record.reserved) end
  end
  local paid = type(character.paid) == "table" and character.paid or {}
  for _, own in ipairs(UH.Owner.List()) do
    total = total + (tonumber(paid[own.kind .. ":" .. own.place]) or UH.Business.PurchasePrice(own.kind, 0))
  end
  return min(MOST, max(0, floor(total)))
end

-- Sharing and ranking ---------------------------------------------------------------

local function Shared()
  local state = UH.Network.State(Trade.RANK)
  return state and state.deals
end

local function Publish()
  local character, now, core = UH.Character(), UH.Network.Now(), UH.Core()
  local me = core and core.Me()
  local deals = Shared()
  if not character or not now or not me or not deals then return end
  -- On another device, the score the others kept is taken back.
  local mine = deals[me .. ",score"]
  if mine and mine.score > Score.Get() then character.score = mine.score end
  -- Too soon to be told again: what it is worth now is not even counted.
  local told = type(character.rank) == "table" and character.rank
  if told then
    local since = now - Number(told.at)
    if since >= 0 and since < S.score.publishSeconds then return end
  end
  local score, fortune, faction = Score.Get(), Score.Fortune(), core.Faction()
  local side = faction and Trade.Side(faction, core.Class())
  if not fortune or not faction or score == 0 and fortune == 0 then return end
  if told and told.score == score and told.fortune == fortune and told.side == side then return end
  if UH.Network.Act({ kind = "K", place = Trade.RANK, faction = side, score = score, fortune = fortune }) then
    character.rank = { score = score, fortune = fortune, side = side, at = now }
  end
end

-- "A" or "H" for a player of the rankings, nil when not known.
function Score.Faction(name)
  local deals = Shared()
  local deal = deals and deals[name .. ",score"]
  return deal and Trade.SIDES[deal.faction].faction
end

-- The characters of both factions, the first first: { name, value, faction, class,
-- mine }, class being nil when not known. by is "score" or "fortune"; the player's own
-- value is the one of now.
function Score.Board(by)
  local core = UH.Core()
  local me = core and core.Me()
  local list = {}
  for _, deal in pairs(Shared() or {}) do
    if deal.type == "score" and deal.author ~= me and deal[by] > 0 then
      local side = Trade.SIDES[deal.faction]
      list[#list + 1] = { name = deal.author, value = deal[by], faction = side.faction, class = side.class }
    end
  end
  local own
  if by == "score" then own = Score.Get() else own = Score.Fortune() end
  if me and own and own > 0 then list[#list + 1] = { name = me, value = own, faction = core.Faction(), class = core.Class(), mine = true } end
  table.sort(list, function(a, b)
    if a.value ~= b.value then return a.value > b.value end
    return a.name < b.name
  end)
  return list
end

UH.EverySecond(function()
  Gathering()
  Publish()
end)
