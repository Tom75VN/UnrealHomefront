local UH = UnrealHomefront
local L, Trade, Deals, Skin, Window = UH.L, UH.Trade, UH.Deals, UH.Skin, UH.Window
local Kit, Card = Window.Kit, Window.Card
local Middle, Whole = Kit.Middle, Kit.Whole

-- A buy order of a workshop or a forge of the character, in the place of the page of that business
-- (ui/business.lua): under the same banner, what to buy, how many and for how much, then what is set aside.
local Order = {}
Window.Order = Order

local GOODS = { "Iron", "Wood", "Supplies" }
-- What it works with: Supplies are optional, so they are never the ones chosen first.
local NEEDED = { "Iron", "Wood" }
-- Down the panel: the banner, 58; 8, the three resources, 80; 8, a line, 8; two numbers of 80 side
-- by side, 4, a line of text under each, 16, to 262; 10, what is set aside, 56; 8, a box of 24; the sentence
-- in the middle of the 48 left; the buttons of 34 and 8: 450.
local TOP, CELL, NUMBERS, TOTAL = 58, 80, 162, 272
local BACK = 140

local panel, total, info, why
local cells, units, price = {}, nil, nil
local alone, change, remove   -- the action on its own, or with the one that removes the order
local current, chosen, shown  -- the order shown, what the player has chosen, the resource on screen

local function Money(cents) return string.format("%.2f", cents / 100) end
local function Amount(quantity, resource) return Whole(quantity) .. " " .. L(resource) end

-- What an order says in a few words, its color, and whether it waits: paid less than the
-- settlement pays, it brings nothing.
function Order.Status(order, settlement)
  if not order or order.left < 1 then return L("ORDER_NONE"), Kit.GREY end
  local amount, each = Amount(order.left, order.resource), Money(order.price)
  if not Trade.Open(order, UH.Price.Unit(settlement, order.resource)) then
    return string.format(L("ORDER_WAITS"), amount, each), Kit.GREY, true
  end
  return string.format(L("ORDER_AT"), amount, each), Kit.WHITE
end

local function Change(key, value, slides)
  chosen[key] = value
  Window.note = nil
  if not slides or not Order.Refresh(current, chosen) then Window.Refresh() end
end

-- What is chosen for this, or else default, between two limits.
local function Chosen(key, default, least, most)
  return math.max(least, math.min(most, chosen[key] or default))
end

-- The resource it lacks the most, less what its other orders already ask for.
local function Lacking(own, slot)
  local zone, first, most = UH.Network.Zone(own.place), nil, nil
  for _, resource in ipairs(NEEDED) do
    local share = Deals.Room(own, slot, resource) / UH.Business.Limit(own.kind, resource, zone)
    if not most or share > most then first, most = resource, share end
  end
  return first
end

local FACE = { Normal = "SecondaryNormal", Hover = "SecondaryHover", Pressed = "SecondaryPressed", Disabled = "QuantitySelected" }
-- One of the three resources to choose from: its picture beside its name and its stock, then its
-- gauge, where what the order would add follows in gold.
local function BuildCell(x, wide, resource)
  local cell = Kit.Plain(panel, x, -TOP - 8, wide, CELL)
  local face, style = Skin.Box(cell, FACE.Normal, Skin.PANEL), {}
  for state, piece in pairs(FACE) do style[state] = piece end
  Kit.Touch(cell, function(name) Skin.Face(face, name) end, style, function() Change("resource", resource) end)
  -- 12, two lines in 32, 12, the gauge of 12, 12: 80; higher on a phone, the same around the middle.
  local middle = -(CELL - 24) / 2
  Skin.Icon(cell, resource, 12, middle + 16, 32, 32, "OVERLAY")
  cell.label, cell.color, cell.offColor = Middle(cell, 52, middle + 9, "LEFT", Kit.WHITE), Kit.WHITE, Kit.GOLD
  cell.label:SetText(L(resource))
  cell.stock, cell.room = Middle(cell, 52, middle - 9, "LEFT"), wide - 52 - 8
  Kit.Fit(cell.label, cell.room)
  local bar = Kit.Bar(cell, 12, 24 - CELL, wide - 24, 12)
  bar.gauge.still = true   -- it follows the number chosen
  bar.Set(nil, "GaugeGold")
  local over = Kit.View(bar, 0, 0, wide - 24, 12)
  local held = Skin.Fill(over, "GaugeGreen", "ARTWORK", nil, "OVERLAY")
  held.Size(wide - 24, 12)
  -- added: what the order brings, 0 for a resource that is not chosen.
  function cell.Set(stock, limit, added)
    cell.stock:SetText(Whole(stock) .. " / " .. Whole(limit))
    Kit.Fit(cell.stock, cell.room)
    held.Set(limit > 0 and stock / limit or 0, Kit.turn)
    bar.Set(added > 0 and limit > 0 and (stock + added) / limit or 0)
  end
  return cell
end

-- A text and its value on the right, under a number.
local function BuildFact(x, wide)
  local y = -NUMBERS - 92
  local fact = { name = Middle(panel, x, y, "LEFT", Kit.IVORY), value = Middle(panel, x + wide, y, "RIGHT") }
  function fact.Set(name, value)
    fact.name:SetText(name)
    fact.value:SetText(value)
    Kit.Beside(fact.name, fact.value, wide)
  end
  return fact
end

-- In the place of the page of a business, wide from x. back: returns to where it was opened from.
function Order.Build(view, x, wide, back)
  -- A higher phone: up to 24 for the resources, then as much above the numbers as above the total.
  local more = Kit.HEIGHT - 450
  local grown = math.min(24, more)
  local gap = math.floor((more - grown) / 3)
  CELL, NUMBERS, TOTAL = CELL + grown, NUMBERS + grown + gap, TOTAL + grown + 2 * gap

  panel = Kit.Panel(view, x, 0, wide, Kit.HEIGHT, "Workshop", "", TOP)
  panel.Set = Kit.Banner(panel, TOP)
  panel.title:ClearAllPoints()
  panel.title:SetPoint("LEFT", panel, "TOPLEFT", 52, -20)
  panel.number = Middle(panel, 52, -42, "LEFT", Kit.GOLD)
  panel.whose = Middle(panel, 52, -42, "LEFT", Kit.IVORY)
  panel.whose:ClearAllPoints()
  panel.whose:SetPoint("LEFT", panel.number, "RIGHT", 6, 0)

  local inside = wide - 24
  local third, half = math.floor((inside - 2 * 8) / 3), math.floor((inside - 16) / 2)
  for index, name in ipairs(GOODS) do cells[name] = BuildCell(12 + (index - 1) * (third + 8), third, name) end
  Kit.Line(panel, 12, 8 - NUMBERS, inside)
  local right = wide - 12 - half
  units = Card.Number(panel, 12, -NUMBERS, half, Card.UNITS, function(value, slides) Change("units" .. shown, value, slides) end)
  price = Card.Number(panel, right, -NUMBERS, half, Card.CENTS, function(value, slides) Change("price" .. shown, value, slides) end)
  units.fact, price.fact, units.wide = BuildFact(12, half), BuildFact(right, half), half
  -- Why the price goes no lower, on its line.
  price.rule = Middle(panel, right + half, -NUMBERS - 9, "RIGHT", Kit.IVORY)
  price.rule:SetText(string.format(L("MIN_ABOVE"), UH.Settings.market.orderAbovePercent))
  total = Kit.Total(panel, 12, -TOTAL, inside, true)
  info = Kit.Info(panel, 12, -TOTAL - 64, inside, 16, 40)
  info:SetText(L("RETURNED"))
  Kit.Fit(info.text, inside - 52)

  local foot = 42 - Kit.HEIGHT
  why = Middle(panel, wide / 2, (foot - TOTAL - 88) / 2)
  why.room = inside
  -- One button for each place: SetPoint does not always take on this client.
  local function Button(from, width, main)
    local button
    button = Kit.Button(panel, from, foot, width, "", function() if button.run then button.run() end end, main, 34)
    return button
  end
  Kit.Button(panel, 12, foot, BACK, L("BACK"), back, false, 34)
  local from = 12 + BACK + 8
  local side = math.floor((wide - 12 - from - 8) / 2)
  alone = Button(from, wide - 12 - from, true)
  remove, change = Button(from, side), Button(wide - 12 - side, side, true)
  Kit.Label(remove, L("REMOVE"))
  Kit.Label(change, L("HAUL_CHANGE"))
  return panel
end

local function Say(text, color)
  why:SetText(text)
  Kit.Color(why, color)
  Kit.Fit(why)
end

-- item: the slot, as in Deals.Slots, with the resource to buy when one was asked for. choices: what
-- the player has chosen, empty at first. Returns false when the business is no longer there.
function Order.Refresh(item, choices)
  local own = UH.Owner.Get(item.place, item.business)
  if not own then return false end
  current, chosen = item, choices
  local order, state = Deals.Get(item.place, item.owner, "order" .. item.business .. item.slot)
  local open = order and order.left >= 1
  -- Kept from the first time: what it lacks may change while the player looks.
  chosen.resource = chosen.resource or open and order.resource or item.resource or Lacking(own, item.slot)
  local resource, zone = chosen.resource, UH.Network.Zone(item.place)
  shown = resource
  local public, same = UH.Price.Unit(state.settlement, resource), open and order.resource == resource
  local room = Deals.Room(own, item.slot, resource)
  Kit.About(item.place .. item.business)

  local core, icon = UH.Core(), Kit.ICONS[item.business]
  Skin.Apply(panel.icon, icon)
  panel.number:SetText(string.format(L("ORDER_OF"), item.number, #Trade.SLOTS))
  panel.whose:SetText(L("ORDER_" .. item.business))
  panel.Set((core and Kit.FACTIONS[core.Faction()] or Kit.FACTIONS.A) .. icon, L(item.business) .. " - " .. (Kit.Place(item.place)),
    52 + (panel.number:GetStringWidth() or 0) + 6 + (panel.whose:GetStringWidth() or 0))

  local least, most = Trade.MinPrice(public), math.max(1, math.floor(room))
  local highest = math.max(least, Trade.MaxPrice(zone or state.settlement.zone, resource))
  local quantity = Chosen("units" .. resource, same and order.left or 100, 1, most)
  -- Published, it is shown as it is until the player changes something: the lowest price may have risen.
  local touched = not same or chosen["units" .. resource] or chosen["price" .. resource]
  if not touched then least = math.min(least, order.price) end
  local each = Chosen("price" .. resource, same and order.price or least, least, highest)
  local added = room >= 1 and quantity or 0
  for name, cell in pairs(cells) do
    Kit.Enabled(cell, name ~= resource)
    cell.Set(own.business.stock[name] or 0, UH.Business.Limit(item.business, name, zone), name == resource and added or 0)
  end
  local amount = Amount(quantity, resource)
  units.Set(string.format(L("QTY"), amount), quantity, 1, most)
  Kit.Fit(units.text, units.wide)
  price.Set(string.format(L("PRICE_EACH"), Money(each)), each, least, highest)
  Kit.Beside(price.text, price.rule, units.wide)
  units.fact.Set(L("STOCK_AFTER"), Whole((own.business.stock[resource] or 0) + added) .. " / "
    .. Whole(UH.Business.Limit(item.business, resource, zone)))
  price.fact.Set(string.format(L("PAYS"), (Kit.Place(item.place))), Card.Crowns(string.format("%.2f", public)))

  local cost, purse = Trade.Total(quantity, each), UH.Purse.Get("Crowns") or 0
  local short = cost - (open and Trade.Total(order.left, order.price) or 0) > purse
  total.Set(L("SET_ASIDE"), room >= 1 and Whole(cost))
  total.Explain(1, "", string.format(L("IN_PURSE"), Whole(purse)), short and Kit.RED or Kit.IVORY)

  local changed = not same or order.left ~= quantity or order.price ~= each
  local refusal, now = room < 1 and "storage" or short and "crowns" or nil, UH.Network.Now()
  if not refusal and changed and order and now and now - order.at < UH.Settings.market.priceChangeSeconds then refusal = "wait" end
  if refusal and (refusal ~= "wait" or touched) then Say(Kit.Reason(refusal), refusal == "wait" and Kit.ORANGE or Kit.RED)
  elseif open then
    local text, _, waits = Order.Status(order, state.settlement)
    Say(text, waits and Kit.ORANGE or Kit.IVORY)
  else Say(string.format(L("BRING_" .. item.business), amount, (Kit.Place(item.place))), Kit.WHITE) end

  local run = changed and not refusal and function()
    local done, reason = Deals.Order(item.place, item.business, item.slot, resource, quantity, each)
    -- From now on the page follows what is published.
    if done then choices["units" .. resource], choices["price" .. resource] = nil, nil end
    Card.Done(done, reason, L("PUBLISHED"))
  end or nil
  alone.run, change.run = run, run
  function remove.run()
    local done, reason = Deals.Order(item.place, item.business, item.slot, resource, 0, 0)
    Card.Done(done, reason, L("REMOVED"))
  end
  Kit.Label(alone, string.format(L("ORDER_FOR"), amount, Whole(cost)))
  Kit.Enabled(alone, run)
  Kit.Enabled(change, run)
  Kit.Shown(alone, not open)
  Kit.Shown(remove, open)
  Kit.Shown(change, open)
  return true
end
