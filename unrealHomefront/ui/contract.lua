local UH = UnrealHomefront
local L, Trade, Deals, Skin, Window = UH.L, UH.Trade, UH.Deals, UH.Skin, UH.Window
local Kit = Window.Kit
local Middle, Whole = Kit.Middle, Kit.Whole

-- A transport to carry for another player, a card of the trade page, the same before it is
-- accepted and on its way: where to load and where to deliver, what it pays and how long it
-- takes, then what can be done now or why not.
local Contract = {}
Window.Contract = Contract

-- Two columns of 353 in 746, with 8 + 24 + 8 between them for the arrow.
local SIDE = 353
local SECOND = Kit.WIDTH - 12 - SIDE - 12   -- a column is 12 wider on its left: the margin of the panel
-- Down the card: 36 + 12, the pictures, 8, the steps, 8, a line, 8, three facts of 40 to 332,
-- 8, the box of 24, then the reason, 8 above the actions.
local PICTURE, HIGH = 48, 88
local STEP, TALL = PICTURE + HIGH + 8, 52
local FACTS, FACT = STEP + TALL + 16, 40
local SMALL = "GameFontHighlightSmall"

local card, load, deliver
local reward, tax, net, goods, owner, time

local function Crowns(value)
  return string.format(L("CROWNS_HELD"), value)
end

-- One end of the route: its picture, and under it what to do there and where.
local function End(x, label)
  local column = Kit.View(card, x, 0, 12 + SIDE, Kit.HEIGHT)
  local frame = Kit.View(column, 12, -PICTURE, SIDE, HIGH)
  local step = Kit.View(column, 12, -STEP, SIDE, TALL)
  step.column = column
  step.picture = Skin.Icon(frame, nil, 0, 0, SIDE, HIGH)
  Skin.Box(frame, "PictureShade", 1, "OVERLAY")
  step.light = Kit.Tint(step, SIDE, TALL)
  step.icon = Skin.Icon(step, nil, 4, -(TALL - 24) / 2, 24)
  step.label = Middle(step, 40, -10, "LEFT", Kit.IVORY, SMALL)
  step.label:SetText(L(label))
  step.name = Middle(step, 40, -26, "LEFT")
  step.detail = Middle(step, 40, -42, "LEFT", nil, SMALL)
  return step
end

-- state: "now" for where to go, "done" once it is behind, or nil.
local function SetEnd(step, state, here, picture, sides, icon, name, detail)
  Skin.Cover(step.picture, picture, sides)
  Skin.Apply(step.icon, state == "done" and "Check" or icon)
  step.light(state == "now" and "RowSelected" or "RowNormal")
  step.name:SetText(name)
  Kit.Color(step.name, state == "done" and Kit.GREY or Kit.WHITE)
  here = here and state ~= "done"
  step.detail:SetText(here and L("YOU_HERE") or detail)
  -- On the golden light grey is not read.
  Kit.Color(step.detail, here and Kit.GOLD or state == "now" and Kit.IVORY or Kit.GREY)
end

-- A line of a column. crowns: its value has the crown icon in it, large: it is a key figure.
local function Fact(column, index, icon, label, crowns, large)
  local y, right = -FACTS - (index - 1) * FACT, 12 + SIDE - (crowns and Kit.OVER or 0)
  local value, picture, name = Kit.Fact(column, icon, label and L(label) or "", y, FACT, right)
  if large then value = Middle(column, right, y - FACT / 2, "RIGHT", nil, "GameFontNormalLarge") end
  return { value = value, icon = picture, name = name }
end

local function Action(x, main)
  local button
  button = Kit.Button(card, x, -408, 200, "", function() if button.run then button.run() end end, main, 34)
  return button
end

-- label nil: no such action now. run nil: it is shown, but cannot be done.
local function SetAction(button, label, run)
  button.run = run
  Kit.Shown(button, label)
  if not label then return end
  Kit.Label(button, L(label))
  Kit.Enabled(button, run)
end

-- back: returns to the list; open(item): shows another entry.
function Contract.Build(view, back, open)
  card = Kit.Panel(view, 0, 0, Kit.WIDTH, Kit.HEIGHT)
  Kit.Button(card, 12, -5, 140, L("BACK"), back, false, 26)
  card.open = open
  load, deliver = End(0, "HAUL_LOAD"), End(SECOND, "HAUL_DELIVER")
  Skin.Icon(card, "TrendStable", (Kit.WIDTH - 24) / 2, -PICTURE - (HIGH - 24) / 2, 24)
  Kit.Line(card, 12, 8 - FACTS, Kit.WIDTH - 24)
  reward = Fact(load.column, 1, "Coins", "HAUL_REWARD", true)
  tax = Fact(load.column, 2, "Maintenance", nil, true)
  tax.name:SetText(string.format(L("HAUL_TAX"), UH.Settings.money.taxPercent))
  net = Fact(load.column, 3, "Crowns", "HEAD_GET", true, true)
  Kit.Color(net.value, Kit.GREEN)
  goods = Fact(deliver.column, 1, "Supplies", "HAUL_GOODS")
  owner = Fact(deliver.column, 2, "Orders", "HAUL_OWNER")
  time = Fact(deliver.column, 3, "Transport", nil, false, true)
  Kit.Info(card, 12, -340, Kit.WIDTH - 24, 16, 40):SetText(L("HAUL_RULE"))
  card.why = Middle(card, Kit.WIDTH / 2, -392)
  -- One action stands in the middle; of two, the one that goes on is on the right. None ever moves.
  card.alone = Action((Kit.WIDTH - 200) / 2, true)
  card.left = Action(Kit.WIDTH / 2 - 204)
  card.right = Action(Kit.WIDTH / 2 + 4, true)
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
  SetEnd(load, mission and (haul.loaded and "done" or "now"), atLoad, side .. Kit.ICONS[business], "left",
    Kit.ICONS[business], L(business) .. " - " .. (Kit.Place(place)), L(mission and haul.loaded and "LOADED" or "HAUL_ANY"))
  SetEnd(deliver, mission and haul.loaded and "now", atEnd, UH.Textures[town] and town or side, nil,
    into and Kit.ICONS[into] or "Settlements", Kit.Destination(haul.to), settlement and select(2, Kit.Place(town)) or "")

  local taken = UH.Money.Tax(haul.reward, UH.Purse.TaxOwed())
  reward.value:SetText(Crowns(Whole(haul.reward)))
  tax.value:SetText(Crowns(Whole(0 - taken)))
  net.value:SetText(Crowns("+" .. Whole(haul.reward - taken)))
  Skin.Apply(goods.icon, haul.resource)
  goods.value:SetText(Whole(haul.units) .. " " .. L(haul.resource))
  owner.value:SetText(author)
  time.name:SetText(L(mission and "HAUL_REMAINS" or "HAUL_LIMIT"))
  time.value:SetText(string.format(L("MINUTES"), minutes))
  Kit.Color(time.value, mission and minutes <= 10 and Kit.RED or Kit.WHITE)
  return atLoad, atEnd
end

local function Why(text, color)
  card.why:SetText(text)
  Kit.Color(card.why, color)
end

local function Refused(reason)
  Window.note = Kit.Reason(reason)
  Window.Refresh()
end

local function Offered(item)
  local haul = Deals.Get(item.place, item.owner, "haul" .. item.business .. item.slot)
  local status = Trade.Haul(haul, UH.Network.Now())
  if status == "closed" or status == "carried" then return false end
  card.title:SetText(string.format(L("ROW_haul"), L(haul.resource)))
  Describe(haul, item.place, item.owner, UH.Settings.transport.seconds / 60, false)

  local refusal = Deals.Refusal(item.place, item.owner, item.business, item.slot)
  if refusal then Why(Kit.Reason(refusal), refusal == "loading" and Kit.IVORY or Kit.RED)
  else Why(L("HAUL_ANYWHERE"), Kit.IVORY) end
  local busy = refusal == "busy"
  SetAction(card.alone, not busy and "ACCEPT" or nil, not refusal and function()
    local done, reason = Deals.Accept(item.place, item.owner, item.business, item.slot)
    if not done then return Refused(reason) end
    card.open({ type = "mission" })
    Window.Say(L("ACCEPTED"))
    Window.Refresh()
  end or nil)
  -- What can be done instead: see the one that keeps from accepting.
  Kit.Main(card.left, busy)
  SetAction(card.left, busy and "SEE_TRANSPORT" or nil, function() card.open({ type = "mission" }) end)
  SetAction(card.right, busy and "ACCEPT" or nil)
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
    Why(string.format(L(there and "DELIVER_HERE" or "DELIVER_TO"), Kit.Destination(mission.to)), there and Kit.GOLD or Kit.IVORY)
  else
    local place = L(Trade.SOURCE[mission.resource]) .. " - " .. (Kit.Place(mission.place))
    Why(string.format(L(there and "BUY_HERE" or "LOAD_AT"), place), there and Kit.GOLD or Kit.IVORY)
  end

  SetAction(card.alone)
  Kit.Main(card.left, false)
  SetAction(card.left, "GIVE_UP", function()
    local done, reason = Deals.GiveUp()
    if not done then return Refused(reason) end
    Window.Say(L("GIVEN_UP"))
    Window.Refresh()
  end)
  SetAction(card.right, loaded and "DELIVER" or "LOAD", there and function()
    local done, reason
    if loaded then done, reason = Deals.Unload() else done, reason = Deals.Load() end
    if not done then return Refused(reason) end
    Window.Say(loaded and string.format(L("HAUL_DONE"), Whole(done.net), Whole(done.tax)) or L("LOADED"))
    Window.Refresh()
  end or nil)
end

-- Returns false when it is no longer there.
function Contract.Refresh(item)
  if item.type == "mission" then return Carried() ~= false end
  return Offered(item) ~= false
end
