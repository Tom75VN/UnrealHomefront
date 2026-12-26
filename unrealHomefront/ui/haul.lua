local UH = UnrealHomefront
local L, Trade, Deals, Skin, Window = UH.L, UH.Trade, UH.Deals, UH.Skin, UH.Window
local Kit = Window.Kit
local Middle, Whole = Kit.Middle, Kit.Whole

-- One of the character's own transport orders, a card of the trade page: what to send and
-- where on the left, how much and for which reward on the right, then what it would bring.
local Haul = {}
Window.Haul = Haul

-- Down the card: 36 + 8 + 24 (what it is) + 8 = 76, the columns to 396, 12, then the actions of 34 and 8.
local TOP, BOTTOM = 76, 396
local LEFT, RIGHT = 374, 356   -- 24 of margins, 16 between: 770
local HEADS = TOP + 30         -- under the goods
local ROW = 44
local LIST = BOTTOM - HEADS - 24
local STEP = (RIGHT - 3 * 8) / 4
local STEPS = { -100, -10, 10, 100 }
local GOODS = { "Gold", "Iron", "Food", "Wood" }
local SMALL = "GameFontHighlightSmall"

local card, form, carried
local current, chosen   -- the entry shown, and what the player has chosen for it
local shown = {}        -- what the card shows now: resource, units, reward, to...

local function Crowns(value)
  return string.format(L("CROWNS_HELD"), Whole(value))
end

local function Amount(units, resource)
  return Whole(units) .. " " .. L(resource)
end

local function Clamp(value, low, high)
  return math.max(low, math.min(high, value))
end

-- What a load would bring there now: the Crowns left after the tax and the quantity taken,
-- or nil and why. A workshop or a forge of the character takes the goods and pays nothing.
local function Quote(to, resource, units)
  local quote, reason = Deals.QuoteLoad(current.owner, to, resource, units)
  if not quote then return nil, reason end
  local tax = UH.Money.Tax(quote.total, UH.Purse.TaxOwed())
  return quote.total - tax, quote.quantity
end

local function Change(key, value)
  chosen[key] = value
  Window.note = nil
  Window.Refresh()
end

-- A number to choose: what it is, four buttons and a slider. Name() is where it is kept.
local function Number(parent, y, Name)
  local number = { text = Middle(parent, 0, y - 9, "LEFT") }
  for index, step in ipairs(STEPS) do
    Kit.Button(parent, (index - 1) * (STEP + 8), y - 22, STEP, (step > 0 and "+" or "") .. step, function()
      Change(Name(), Clamp(number.value + step, 1, number.most))
    end)
  end
  -- While it slides, only the card is written again.
  number.slider = Kit.Slider(parent, 0, y - 60, RIGHT, function(value)
    chosen[Name()] = value
    Window.note = nil
    if not Haul.Refresh(current, chosen) then Window.Refresh() end
  end)
  function number.Set(text, value, most)
    number.value, number.most = value, most
    number.text:SetText(text)
    number.slider.Set(1, most, value)
  end
  return number
end

-- A place where the goods can go, made the first time it is needed.
local function Place(index)
  local row, list = form.rows[index], form.list
  if row then return row end
  local top, width = (index - 1) * ROW, list.body:GetWidth()
  row = Kit.Row(list.body, index, 0, -top, width, ROW, function(self)
    if not list.Slid() then Change("to" .. shown.resource, self.to) end
  end)
  list.Button(row, top, ROW)
  row.icon = Skin.Icon(row, nil, 8, -(ROW - 32) / 2, 32)
  row.name = Middle(row, 48, -(ROW / 2 - 7), "LEFT")
  row.value = Middle(row, width - 4 - Kit.OVER, -(ROW / 2 - 7), "RIGHT")
  row.detail = Middle(row, 48, -(ROW / 2 + 8), "LEFT", nil, SMALL)
  form.rows[index] = row
  return row
end

local function Done(done, reason, text)
  if done then Window.Say(text) else Window.note = Kit.Reason(reason) end
  Window.Refresh()
end

local function BuildForm()
  form = Kit.View(card, 0, 0, Kit.WIDTH, Kit.HEIGHT)
  -- What: only a mine has two goods to choose from.
  form.goods = {}
  local wide = (LEFT - 8 - Kit.SCROLL - 8) / 2   -- as wide as the lines
  for index = 1, 2 do
    local button
    button = Kit.Choice(form, 12 + (index - 1) * (wide + 8), "", function() Change("resource", button.resource) end, wide, -TOP, 30)
    form.goods[index] = button
  end
  form.onlyIcon = Skin.Icon(form, nil, 24, -TOP - 3, 24)   -- above those of the places
  form.only = Middle(form, 60, -TOP - 15, "LEFT")
  -- Where.
  Middle(form, 60, -HEADS - 12, "LEFT", Kit.IVORY, SMALL):SetText(L("HAUL_WHERE"))
  form.head = Middle(form, 12 + LEFT - 8 - Kit.SCROLL - 4, -HEADS - 12, "RIGHT", Kit.IVORY, SMALL)
  Kit.Line(form, 12, -HEADS - 23, LEFT - 8 - Kit.SCROLL)
  form.list, form.rows = Kit.Scroll(form, 12, -HEADS - 24, LEFT), {}

  -- How much, for which reward, and what it would bring.
  local x = 12 + LEFT + 16
  local side = Kit.View(form, x, 0, RIGHT, Kit.HEIGHT)
  form.side = side
  form.units = Number(side, -TOP, function() return "units" .. shown.resource end)
  form.reward = Number(side, -TOP - 96, function() return "reward" end)
  Kit.Line(side, 0, -TOP - 184, RIGHT)
  local y = -TOP - 192
  form.sale, form.saleIcon, form.saleName = Kit.Fact(side, "Coins", "", y, 28, RIGHT - Kit.OVER)
  form.cost = Kit.Fact(side, "Transport", L("HAUL_COST"), y - 28, 28, RIGHT - Kit.OVER)
  form.keepName = select(3, Kit.Fact(side, "Crowns", "", y - 56, 28, RIGHT))
  form.keep = Middle(side, RIGHT - Kit.OVER, y - 70, "RIGHT", nil, "GameFontNormalLarge")
  form.why = Middle(side, 0, y - 97, "LEFT")
  form.also = Middle(side, 0, y - 115, "LEFT", Kit.IVORY)
  -- Instead of all that, when nothing can leave: why, and what to do.
  form.none = Middle(form, x + RIGHT / 2, -210, "CENTER", Kit.RED)
  form.noneMore = Middle(form, x + RIGHT / 2, -228, "CENTER", Kit.IVORY)

  form.publish = Kit.Button(form, Kit.WIDTH / 2 + 4, -408, 200, "", function()
    local done, reason = Deals.Haul(current.place, current.slot, shown.resource, shown.units, shown.reward, shown.to)
    Done(done, reason, L("PUBLISHED"))
  end, true, 34)
  form.remove = Kit.Button(form, Kit.WIDTH / 2 - 204, -408, 200, L("REMOVE"), function()
    local done, reason = Deals.Haul(current.place, current.slot, shown.resource, 0, 0, "")
    Done(done, reason, L("REMOVED"))
  end, false, 34)
end

-- On its way: nothing to choose until it is over.
local function BuildCarried()
  carried = Kit.View(card, 0, 0, Kit.WIDTH, Kit.HEIGHT)
  Skin.Icon(carried, "Transport", (Kit.WIDTH - 56) / 2, -150, 56)
  carried.text = Middle(carried, Kit.WIDTH / 2, -230)
  carried.left = Middle(carried, Kit.WIDTH / 2, -256, "CENTER", Kit.GOLD, "GameFontNormalLarge")
  carried.reward = Middle(carried, Kit.WIDTH / 2, -282)
  Middle(carried, Kit.WIDTH / 2, -308, "CENTER", Kit.IVORY):SetText(L("HAUL_AFTER"))
end

-- back: returns to the list.
function Haul.Build(view, back)
  card = Kit.Panel(view, 0, 0, Kit.WIDTH, Kit.HEIGHT)
  Kit.Button(card, 12, -5, 140, L("BACK"), back, false, 26)
  card.state = Kit.Info(card, 12, -44, Kit.WIDTH - 24, 16, 40)
  BuildForm()
  BuildCarried()
  return card
end

-- What the business has: the goods asked for first, or else those it has most of.
local function Resource(own, haul)
  local names, most = {}, nil
  for _, name in ipairs(GOODS) do
    if Trade.SOURCE[name] == current.business then names[#names + 1] = name end
  end
  if not chosen.resource then
    chosen.resource = haul and haul.resource or current.resource
    for _, name in ipairs(chosen.resource and {} or names) do
      local stock = Deals.Stock(own, current.slot, name)
      if not most or stock > most then chosen.resource, most = name, stock end
    end
  end
  return chosen.resource, names
end

-- The place chosen, or a first one: a workshop or a forge of the character that lacks the
-- goods, else the settlement that pays the most for them.
local function Where(places, owned, resource, haul)
  local key = "to" .. resource
  local first = chosen[key] or haul and haul.resource == resource and haul.to
  for _, id in ipairs(places) do
    if id == first then
      chosen[key] = id
      return id
    end
  end
  if owned > 0 and Deals.QuoteLoad(current.owner, places[1], resource, 1) then
    chosen[key] = places[1]
  else
    local _, best = Deals.BestPrice(resource)
    chosen[key] = best or places[owned + 1] or places[1]
  end
  return chosen[key]
end

-- The places, and what each would give for the same quantity.
local function RefreshPlaces(places, resource, units, to)
  local nets, reasons, best, least = {}, {}, 0, nil
  for index, id in ipairs(places) do
    nets[index], reasons[index] = Quote(id, resource, units)
    if not select(2, Trade.Where(id)) then
      local net = nets[index] or 0
      best, least = math.max(best, net), math.min(least or net, net)
    end
  end
  for index = 1, math.max(#places, #form.rows) do
    local row, id = Place(index), places[index]
    row.to = id
    Kit.Shown(row, id)
    if id then
      local town, business = Trade.Where(id)
      local net, detail, problem = nets[index], nil, false
      row.name:SetText(Kit.Destination(id))
      Skin.Apply(row.icon, business and Kit.ICONS[business] or "Settlements")
      if not net then
        detail, problem = Kit.Reason(reasons[index]), reasons[index] ~= "loading"
      elseif business then
        local room = Deals.QuoteLoad(current.owner, id, resource, UH.Settings.transport.maxUnits)
        detail = string.format(L("HAUL_ROOM"), Whole(room and room.quantity or 0))
      else
        detail = string.format(L("SETTLEMENT_PAYS"), string.format("%.2f", UH.Sale.Unit(UH.Market.State(town), resource)))
      end
      row.detail:SetText(detail)
      -- On the golden light grey is not read; why the place chosen takes nothing is said on the right too.
      Kit.Color(row.detail, id == to and Kit.IVORY or problem and Kit.ORANGE or Kit.GREY)
      row.value:SetText(net and not business and Crowns(net) or "")
      Kit.Color(row.value, net == best and best > least and Kit.GREEN or Kit.WHITE)
      row.Mark(id == to and "Selected" or "Normal")
    end
  end
  form.list.Set(#places * ROW, LIST)
end

-- What the transport would bring once delivered, and what to know before.
local function RefreshResult(resource, units, reward, to, short)
  local town, business = Trade.Where(to)
  local net, taken = Quote(to, resource, units)
  local gain = business and (Deals.Worth(to, resource, units) or 0) or net or 0
  Skin.Apply(form.saleIcon, business and Kit.ICONS[business] or "Coins")
  form.saleName:SetText(L(business and "HAUL_WORTH" or "HAUL_SALE"))
  form.sale:SetText(Crowns(gain))
  form.cost:SetText(Crowns(-reward))
  form.keepName:SetText(L(business and "HAUL_SAVE" or "HAUL_KEEP"))
  form.keep:SetText(Crowns(gain - reward))
  Kit.Color(form.keep, gain >= reward and Kit.GREEN or Kit.RED)
  local why, also, color = L("HAUL_NOW"), "", Kit.ORANGE
  if short then
    why, color = L("WHY_crowns"), Kit.RED
  elseif not net then
    why = Kit.Reason(taken)
    if taken ~= "loading" then also = L("HAUL_UNSOLD") end
  elseif taken < units then
    why, also = string.format(L("HAUL_PART"), Whole(taken)), L("HAUL_REST")
  else
    color = Kit.IVORY
  end
  form.why:SetText(why)
  form.also:SetText(also)
  Kit.Color(form.why, color)
end

local function RefreshForm(own, haul)
  local resource, names = Resource(own, haul)
  for index, button in ipairs(form.goods) do
    local name = #names > 1 and names[index]
    button.resource = name
    Kit.Shown(button, name)
    if name then
      Kit.Label(button, Skin.TextIcon(name) .. " " .. string.format(L("IN_STOCK"), Whole(Deals.Stock(own, current.slot, name)), L(name)))
      Kit.Enabled(button, name ~= resource)
    end
  end
  local stock = math.floor(Deals.Stock(own, current.slot, resource))
  Kit.Shown(form.onlyIcon, #names == 1)
  Skin.Apply(form.onlyIcon, resource)
  form.only:SetText(#names == 1 and string.format(L("IN_STOCK"), Whole(stock), L(resource)) or "")

  local places, owned = Deals.Destinations(resource)
  local to = places[1] and Where(places, owned, resource, haul)
  local most, reason = math.min(stock, UH.Settings.transport.maxUnits), "empty"
  if not to then
    most, reason = 0, "loading"
  elseif most >= 1 and select(2, Trade.Where(to)) then
    -- A business takes no more than its room.
    local quote, why = Deals.QuoteLoad(current.owner, to, resource, most)
    most, reason = quote and quote.quantity or 0, why
  end
  local same = haul and haul.resource == resource
  -- A part of the stock at first: what it carries is not for sale elsewhere.
  local units = Clamp(chosen["units" .. resource] or same and haul.units or 100, 1, math.max(1, most))
  form.head:SetText(string.format(L("HAUL_FOR"), Amount(units, resource)))
  RefreshPlaces(places, resource, units, to)

  local ready, short = most >= 1, false
  Kit.Shown(form.side, ready)
  form.none:SetText(ready and "" or Kit.Reason(reason))
  form.noneMore:SetText(not ready and (reason == "empty" and L("HAUL_FILL") or reason ~= "loading" and L("HAUL_OTHER")) or "")
  local reward = 0
  if ready then
    local crowns, limit = UH.Purse.Get("Crowns") or 0, UH.Settings.transport.maxReward
    -- It follows the quantity and the place until the player sets it.
    reward = chosen.reward or same and haul.to == to and haul.reward
      or math.min(Deals.Advised(current.place, to, resource, units), crowns)
    reward = Clamp(reward, 1, limit)
    short = reward - (haul and haul.reward or 0) > crowns
    form.units.Set(string.format(L("QTY"), Amount(units, resource)), units, most)
    form.reward.Set(string.format(L("REWARD_EACH"), Whole(reward)), reward, limit)
    RefreshResult(resource, units, reward, to, short)
  end
  shown.resource, shown.units, shown.reward, shown.to = resource, units, reward, to

  local changed = not same or haul.units ~= units or haul.reward ~= reward or haul.to ~= to
  Kit.Label(form.publish, L(haul and "HAUL_CHANGE" or "PUBLISH"))
  Kit.Enabled(form.publish, ready and not short and changed)
  Kit.Shown(form.remove, haul)
end

-- choices: what the player has chosen for this entry, empty at first. Returns false when the
-- business is no longer there.
function Haul.Refresh(item, choices, title)
  local own = UH.Owner.Get(item.place, item.business)
  if not own then return false end
  current, chosen = item, choices
  if title then card.title:SetText(title) end
  local haul = Deals.Get(item.place, item.owner, "haul" .. item.business .. item.slot)
  local status = Trade.Haul(haul, UH.Network.Now())
  Kit.Shown(form, status ~= "carried")
  Kit.Shown(carried, status == "carried")
  Kit.Shown(card.state, status ~= "carried")
  if status == "carried" then
    carried.text:SetText(string.format(L("HAUL_CARRIED"), Amount(haul.units, haul.resource), Kit.Destination(haul.to), haul.carrier))
    carried.left:SetText(string.format(L("HAUL_LEFT"), math.max(0, math.ceil((haul.deadline - UH.Network.Now()) / 60))))
    carried.reward:SetText(string.format(L("REWARD_IS"), Whole(haul.reward)))
    return true
  end
  if status == "closed" then haul = nil end
  card.state:SetText(haul and string.format(L("HAUL_OPEN"), Amount(haul.units, haul.resource), Kit.Destination(haul.to), Whole(haul.reward))
    or L("HAUL_NEW"))
  RefreshForm(own, haul)
  return true
end
