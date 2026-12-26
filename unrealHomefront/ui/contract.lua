local UH = UnrealHomefront
local L, Trade, Deals, Skin, Window = UH.L, UH.Trade, UH.Deals, UH.Skin, UH.Window
local Kit, Card = Window.Kit, Window.Card
local Whole, Crowns = Kit.Whole, Card.Crowns

-- A transport to carry for another player, a card of the trade page, the same before it is
-- accepted and on its way: where to load and where to deliver, what it pays and how long it
-- takes, then what can be done now or why not.
local Contract = {}
Window.Contract = Contract

local card, load, deliver, actions
local money, facts = {}, {}

-- back: returns to the list; open(item): shows another entry.
function Contract.Build(view, back, open)
  card = Kit.Panel(view, 0, 0, Kit.WIDTH, Kit.HEIGHT)
  Kit.Button(card, 12, -5, 140, L("BACK"), back, false, 26)
  card.open = open
  local left, right = Card.Column(card, 1), Card.Column(card, 2)
  load, deliver = Card.Place(left), Card.Place(right)
  Skin.Icon(card, "TrendStable", (Kit.WIDTH - 24) / 2, -Card.TOP - (Card.HIGH - 24) / 2, 24)
  Kit.Line(card, 12, 8 - Card.FACTS, Kit.WIDTH - 24)
  for index = 1, 3 do
    money[index], facts[index] = Card.Fact(left, index, true, index == 3), Card.Fact(right, index, false, index == 3)
  end
  Card.Info(card):SetText(L("HAUL_RULE"))
  actions = Card.Actions(card)
  return card
end

-- What is the same before and after. mission: haul is the transport under way, else an order.
-- Returns whether the character is where to load, and where to deliver.
local function Describe(haul, place, author, minutes, mission)
  local business = Trade.SOURCE[haul.resource]
  local town, into = Trade.Where(haul.to)
  local atLoad, atEnd = UH.Owner.IsHere(place, business), UH.Market.Here() == town
  local settlement = UH.World.settlements[town]   -- nil when it is not in this version
  local side = Kit.FACTIONS[settlement and settlement.faction or "A"]
  load.Set({ picture = side .. Kit.ICONS[business], sides = "left", icon = Kit.ICONS[business], label = L("HAUL_LOAD"),
    name = L(business) .. " - " .. (Kit.Place(place)), detail = L(mission and haul.loaded and "LOADED" or "HAUL_ANY"),
    here = atLoad }, mission and (haul.loaded and "done" or "now"))
  deliver.Set({ picture = UH.Textures[town] and town or side, icon = into and Kit.ICONS[into] or "Settlements",
    label = L("HAUL_DELIVER"), name = Kit.Destination(haul.to), detail = settlement and select(2, Kit.Place(town)) or "",
    here = atEnd }, mission and haul.loaded and "now")

  local tax = UH.Money.Tax(haul.reward, UH.Purse.TaxOwed())
  money[1].Set("Coins", L("HAUL_REWARD"), Crowns(Whole(haul.reward)))
  money[2].Set("Maintenance", string.format(L("HAUL_TAX"), UH.Settings.money.taxPercent), Crowns(Whole(0 - tax)))
  money[3].Set("Crowns", L("HEAD_GET"), Crowns("+" .. Whole(haul.reward - tax)), Kit.GREEN)
  facts[1].Set(haul.resource, L("HAUL_GOODS"), Whole(haul.units) .. " " .. L(haul.resource))
  facts[2].Set("Orders", L("HAUL_OWNER"), author)
  facts[3].Set("Transport", L(mission and "HAUL_REMAINS" or "HAUL_LIMIT"), string.format(L("MINUTES"), minutes),
    mission and minutes <= 10 and Kit.RED)
  return atLoad, atEnd
end

local function Offered(item)
  local haul = Deals.Get(item.place, item.owner, "haul" .. item.business .. item.slot)
  local status = Trade.Haul(haul, UH.Network.Now())
  if status == "closed" or status == "carried" then return false end
  card.title:SetText(string.format(L("ROW_haul"), L(haul.resource)))
  Describe(haul, item.place, item.owner, UH.Settings.transport.seconds / 60, false)

  local refusal = Deals.Refusal(item.place, item.owner, item.business, item.slot)
  if refusal then actions.Say(Kit.Reason(refusal), refusal == "loading" and Kit.IVORY or Kit.RED)
  else actions.Say(L("HAUL_ANYWHERE"), Kit.IVORY) end
  actions.Set({ text = L("ACCEPT"), run = not refusal and function()
    local done, reason = Deals.Accept(item.place, item.owner, item.business, item.slot)
    if done then card.open({ type = "mission" }) end
    Card.Done(done, reason, L("ACCEPTED"))
  end or nil },
  -- What can be done instead: see the one that keeps from accepting.
  refusal == "busy" and { text = L("SEE_TRANSPORT"), main = true, run = function() card.open({ type = "mission" }) end } or nil)
end

local function Carried()
  local mission = Deals.Mission()
  if not mission then return false end
  card.title:SetText(L("ROW_MISSION"))
  local minutes = math.max(0, math.ceil((mission.deadline - UH.Network.Now()) / 60))
  local atLoad, atEnd = Describe(mission, mission.place, mission.owner, minutes, true)
  local loaded = mission.loaded
  local there = loaded and atEnd or not loaded and atLoad
  if loaded then
    actions.Say(string.format(L(there and "DELIVER_HERE" or "DELIVER_TO"), Kit.Destination(mission.to)), there and Kit.GOLD or Kit.IVORY)
  else
    local place = L(Trade.SOURCE[mission.resource]) .. " - " .. (Kit.Place(mission.place))
    actions.Say(string.format(L(there and "BUY_HERE" or "LOAD_AT"), place), there and Kit.GOLD or Kit.IVORY)
  end

  actions.Set({ text = L(loaded and "DELIVER" or "LOAD"), run = there and function()
    local done, reason
    if loaded then done, reason = Deals.Unload() else done, reason = Deals.Load() end
    Card.Done(done, reason, done and (loaded and string.format(L("HAUL_DONE"), Whole(done.net), Whole(done.tax)) or L("LOADED")))
  end or nil }, { text = L("GIVE_UP"), run = function()
    local done, reason = Deals.GiveUp()
    Card.Done(done, reason, L("GIVEN_UP"))
  end })
end

-- Returns false when it is no longer there.
function Contract.Refresh(item)
  if item.type == "mission" then return Carried() ~= false end
  return Offered(item) ~= false
end
