local UH = UnrealHomefront
local L, Trade, Deals, Skin, Window = UH.L, UH.Trade, UH.Deals, UH.Skin, UH.Window
local Kit, Card = Window.Kit, Window.Card
local Middle, Whole = Kit.Middle, Kit.Whole

-- The character's own transport orders of one business, a card of the trade page: what to send and
-- where on the left, how much and for which reward on the right, then what it would bring. It shows
-- the transport published for the place chosen, or else a new one with the stock that is left.
local Haul = {}
Window.Haul = Haul

-- Down the card: 36 + 8 + 24 (what it is) + 8 = 76, the columns to 380, 4, a sentence of 16, 8, then the
-- actions of 34 and 8. On the right: two numbers of 80 with 16 between, 8, then 120: 380.
local TOP = 76
local BOTTOM, LEFT, RIGHT, LIST   -- 374 and 356 for 770: 24 of margins, 16 between
local HEADS = TOP + 30         -- under the goods
local ROW = 44
local GOODS = { "Gold", "Iron", "Food", "Wood", "Tools", "Materials" }
local SMALL = "GameFontHighlightSmall"

local card, form, carried
local current, chosen   -- the entry shown, and what the player has chosen for it
local shown = {}        -- what the card shows now: resource, units, reward, to, slot...
local sent = {}         -- by slot, the transports waiting or on their way: { haul, status }

local function Crowns(value)
  return string.format(L("CROWNS_HELD"), Whole(value))
end

local function Amount(units, resource)
  return Whole(units) .. " " .. L(resource)
end

local function Clamp(value, low, high)
  return math.max(low, math.min(high, value))
end

local function ReadSent()
  sent = {}
  for _, slot in ipairs(Trade.SLOTS) do
    local haul = Deals.Get(current.place, current.owner, "haul" .. current.business .. slot)
    local status = Trade.Haul(haul, UH.Network.Now())
    if status ~= "closed" then sent[slot] = { haul = haul, status = status } end
  end
end

-- The slot looked at first: the last one published here, or the one opened.
local function First()
  return chosen.slot or current.slot
end

-- The units of these goods already published for this place, waiting or on their way.
local function Sending(resource, to)
  local units = 0
  for _, one in pairs(sent) do
    if one.haul.resource == resource and one.haul.to == to then units = units + one.haul.units end
  end
  return units
end

-- The slot of the transport of these goods to this place, else a free one, or nil when all are
-- used. One on its way is only shown when it is the one opened: another can follow it.
local function Slot(resource, to)
  local first, found, free = First(), nil, nil
  for _, slot in ipairs(Trade.SLOTS) do
    local one = sent[slot]
    if not one then
      if slot == first or not free then free = slot end
    elseif one.haul.resource == resource and one.haul.to == to then
      if slot == first then return slot end
      if one.status ~= "carried" then found = found or slot end
    end
  end
  return found or free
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

-- Name() is where a number is kept.
local function Kept(Name)
  return function(value, slides)
    if not slides then return Change(Name(), value) end
    -- While it slides, only the card is written again.
    chosen[Name()] = value
    Window.note = nil
    if not Haul.Refresh(current, chosen) then Window.Refresh() end
  end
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

local function BuildForm()
  form = Kit.View(card, 0, 0, Kit.WIDTH, Kit.HEIGHT)
  -- What: only a mine has two goods to choose from.
  form.goods = {}
  local wide = (LEFT - 8 - Kit.SCROLL - 8) / 2   -- as wide as the lines
  for index = 1, 2 do
    local button
    button = Kit.Choice(form, 12 + (index - 1) * (wide + 8), "", function() Change("resource", button.resource) end, wide, -TOP, 30)
    if Kit.Mobile() then Kit.Font(button.label, SMALL) end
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
  form.units = Card.Number(side, 0, -TOP, RIGHT, Card.UNITS, Kept(function() return "units" .. shown.key end))
  form.bonus = Card.Number(side, 0, -TOP - 96, RIGHT, Card.UNITS, Kept(function() return "bonus" .. shown.key end))
  -- On a phone the knob of the slider and the sentence below need more space: 112 high, 4 higher.
  if Kit.Mobile() then form.total = Kit.Total(side, 0, 116 - BOTTOM, RIGHT, nil, 112)
  else form.total = Kit.Total(side, 0, 120 - BOTTOM, RIGHT) end
  -- Instead of all that, when nothing can leave: why, and what to do.
  form.none = Middle(form, x + RIGHT / 2, -210, "CENTER", Kit.RED)
  form.noneMore = Middle(form, x + RIGHT / 2, -228, "CENTER", Kit.IVORY)

  form.actions = Card.Actions(form)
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
  BOTTOM, LEFT = Kit.HEIGHT - 70, math.floor(374 * Kit.WIDTH / 770)
  RIGHT, LIST = Kit.WIDTH - 40 - LEFT, BOTTOM - HEADS - 24
  card = Kit.Panel(view, 0, 0, Kit.WIDTH, Kit.HEIGHT)
  Kit.Button(card, 12, -5, 140, L("BACK"), back, false, 26)
  card.state = Kit.Info(card, 12, -44, Kit.WIDTH - 24, 24, 48)   -- as the places under it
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
      local stock = Deals.Stock(own, First(), name)
      if not most or stock > most then chosen.resource, most = name, stock end
    end
  end
  return chosen.resource, names
end

-- The place chosen, or a first one without a transport yet: a workshop or a forge of the character
-- that lacks the goods, else the settlement that pays the most for them.
local function Where(places, owned, resource, haul)
  local key = "to" .. resource
  local first = chosen[key] or haul and haul.resource == resource and haul.to
  for _, id in ipairs(places) do
    if id == first then
      chosen[key] = id
      return id
    end
  end
  local _, best = Deals.BestPrice(resource)
  local free
  for index, id in ipairs(places) do
    if Sending(resource, id) == 0 then
      if index <= owned and Deals.QuoteLoad(current.owner, id, resource, 1) then
        chosen[key] = id
        return id
      end
      if index > owned and (id == best or not free) then free = id end
    end
  end
  chosen[key] = free or best or places[owned + 1] or places[1]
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
      local units = Sending(resource, id)   -- already published for this place
      row.name:SetText(Kit.Destination(id) .. (units > 0 and "  " .. Skin.TextIcon("Transport") .. " " .. Whole(units) or ""))
      Skin.Apply(row.icon, business and Kit.ICONS[business] or "Settlements")
      if not net then
        detail, problem = Kit.Reason(reasons[index]), reasons[index] ~= "loading"
      elseif business then
        local room = Deals.QuoteLoad(current.owner, id, resource, UH.Settings.transport.maxUnits)
        detail = string.format(L("HAUL_ROOM"), Whole(room and room.quantity or 0))
      else
        detail = string.format(L("SETTLEMENT_PAYS"), string.format("%.2f", UH.Sale.Unit(UH.Market.State(town), resource, UH.Money.Day(UH.Network.Now()))))
      end
      row.detail:SetText(detail)
      -- On the golden light grey is not read; why the place chosen takes nothing is said under the list too.
      Kit.Color(row.detail, id == to and Kit.IVORY or problem and Kit.ORANGE or Kit.GREY)
      row.value:SetText(net and not business and Crowns(net) or "")
      Kit.Fit(row.name, row:GetWidth() - 64 - (row.value:GetStringWidth() or 0))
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
  local loss = gain < reward
  form.total.Set(L(loss and "HAUL_LOSE" or business and "HAUL_SAVE" or "HAUL_KEEP"), Whole(math.abs(gain - reward)), loss)
  form.total.Explain(1, L(business and "HAUL_WORTH" or "HAUL_SALE"), Crowns(gain))
  form.total.Explain(2, string.format(L("HAUL_COST"), UH.Settings.transport.valuePercent), Crowns(-reward))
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
  form.actions.Say(also ~= "" and why .. " " .. also or why, color)
end

-- slot: nil when all the transports of the business are used; haul: what it holds, or nil.
local function RefreshForm(own, resource, names, places, to, slot, haul)
  for index, button in ipairs(form.goods) do
    local name = #names > 1 and names[index]
    button.resource = name
    Kit.Shown(button, name)
    if name then
      Kit.Label(button, Skin.TextIcon(name) .. " " .. string.format(L("IN_STOCK"), Whole(Deals.Stock(own, slot, name)), L(name)))
      Kit.Enabled(button, name ~= resource)
    end
  end
  -- What the other transports leave, out of all it holds.
  local stock, held = Deals.Stock(own, slot, resource), math.floor(own.business.stock[resource])
  Kit.Shown(form.onlyIcon, #names == 1)
  Skin.Apply(form.onlyIcon, resource)
  form.only:SetText(#names > 1 and "" or stock < held and string.format(L("STOCK_FREE"), Whole(stock), Whole(held), L(resource))
    or string.format(L("IN_STOCK"), Whole(stock), L(resource)))

  local most, reason = math.min(stock, UH.Settings.transport.maxUnits), "empty"
  if not to then
    most, reason = 0, "loading"
  elseif not slot then
    most, reason = 0, "used"
  elseif most >= 1 and select(2, Trade.Where(to)) then
    -- A business takes no more than its room.
    local quote, why = Deals.QuoteLoad(current.owner, to, resource, most)
    most, reason = quote and quote.quantity or 0, why
  end
  -- What is changed on a published transport stays its own; a new one keeps its numbers from one
  -- place to the next, to compare them.
  local key = haul and slot or resource
  -- A part of the stock at first: what it carries is not for sale elsewhere.
  local units = Clamp(chosen["units" .. key] or haul and haul.units or 100, 1, math.max(1, most))
  form.head:SetText(string.format(L("HAUL_FOR"), Amount(units, resource)))
  RefreshPlaces(places, resource, units, to)

  local ready, short = most >= 1, false
  Kit.Shown(form.side, ready)
  if not ready then form.actions.Say("", Kit.IVORY) end
  local none, more = "", ""
  if reason == "used" then none, more = string.format(L("HAUL_FULL"), #Trade.SLOTS), L("HAUL_FREE")
  elseif reason == "empty" and held >= 1 then none, more = L("HAUL_TAKEN"), L("HAUL_FREE")
  elseif not ready then
    none, more = Kit.Reason(reason), reason == "empty" and L("HAUL_FILL") or reason ~= "loading" and L("HAUL_OTHER") or ""
  end
  form.none:SetText(ready and "" or none)
  form.noneMore:SetText(ready and "" or more)
  local reward, waiting = 0, false
  if ready then
    local crowns = UH.Purse.Get("Crowns") or 0
    local share = Deals.Share(current.owner, to, resource, units)
    local limit = math.max(0, UH.Settings.transport.maxReward - share)
    -- A published transport keeps its reward: its bonus is what that holds above the part of now.
    local bonus = chosen["bonus" .. key]
      or haul and math.max(0, haul.reward - Deals.Share(current.owner, haul.to, haul.resource, haul.units)) or 0
    bonus = Clamp(bonus, 0, limit)
    reward = Deals.Reward(share, bonus)
    -- Untouched, it pays what was published, whatever the prices did since.
    if not chosen["bonus" .. key] and haul and haul.units == units then reward = haul.reward end
    short = reward - (haul and haul.reward or 0) > crowns
    -- Without the price of the settlement, the part is not known yet.
    waiting = select(2, Quote(to, resource, units)) == "loading"
    form.units.Set(string.format(L("QTY"), Amount(units, resource)), units, 1, most)
    form.bonus.Set(string.format(L("HAUL_BONUS"), Whole(bonus)), bonus, 0, limit)
    RefreshResult(resource, units, reward, to, short)
  end
  shown.resource, shown.units, shown.reward, shown.to, shown.slot, shown.key = resource, units, reward, to, slot, key

  -- Once done, what is published speaks for itself, and a new one starts afresh.
  local function Forget()
    for _, name in ipairs({ key, slot }) do chosen["units" .. name], chosen["bonus" .. name] = nil, nil end
    chosen.slot = slot
  end
  local changed = not haul or haul.units ~= units or haul.reward ~= reward
  form.actions.Set({ text = L(haul and "HAUL_CHANGE" or "PUBLISH"), run = ready and not short and not waiting and changed and function()
    local done, reason = Deals.Haul(current.place, slot, resource, units, reward, to)
    if done then Forget() end
    Card.Done(done, reason, L("PUBLISHED"))
  end or nil }, haul and { text = L("REMOVE"), run = function()
    local done, reason = Deals.Haul(current.place, slot, resource, 0, 0, "")
    if done then Forget() end
    Card.Done(done, reason, L("REMOVED"))
  end } or nil)
end

-- choices: what the player has chosen for this entry, empty at first. Returns false when the
-- business is no longer there. Title(number, resource): the name of the card, number nil when all
-- the transports are used.
function Haul.Refresh(item, choices, Title)
  local own = UH.Owner.Get(item.place, item.business)
  if not own then return false end
  current, chosen = item, choices
  ReadSent()
  local first = sent[First()]
  local resource, names = Resource(own, first and first.haul)
  local places, owned = Deals.Destinations(resource)
  -- A transport whose place is gone, as a workshop lost since, can still be seen and removed.
  local known = {}
  for _, id in ipairs(places) do known[id] = true end
  for _, slot in ipairs(Trade.SLOTS) do
    local haul = sent[slot] and sent[slot].haul
    if haul and haul.resource == resource and not known[haul.to] then
      known[haul.to] = true
      places[#places + 1] = haul.to
    end
  end
  local to = places[1] and Where(places, owned, resource, first and first.haul)
  local slot = Slot(resource, to)
  local haul, status = sent[slot or ""] and sent[slot].haul, sent[slot or ""] and sent[slot].status
  if Title then
    local number
    for index, name in ipairs(Trade.SLOTS) do if name == slot then number = index end end
    card.title:SetText(Title(number, resource))
  end
  Kit.Shown(form, status ~= "carried")
  Kit.Shown(carried, status == "carried")
  Kit.Shown(card.state, status ~= "carried")
  if status == "carried" then
    carried.text:SetText(string.format(L("HAUL_CARRIED"), Amount(haul.units, haul.resource), Kit.Destination(haul.to), haul.carrier))
    carried.left:SetText(string.format(L("HAUL_LEFT"), math.max(0, math.ceil((haul.deadline - UH.Network.Now()) / 60))))
    carried.reward:SetText(string.format(L("REWARD_IS"), Whole(haul.reward)))
    return true
  end
  card.state:SetText(haul and string.format(L("HAUL_OPEN"), Amount(haul.units, haul.resource), Kit.Destination(haul.to), Whole(haul.reward))
    or string.format(L("HAUL_NEW"), UH.Settings.transport.valuePercent))
  RefreshForm(own, resource, names, places, to, slot, haul)
  return true
end
