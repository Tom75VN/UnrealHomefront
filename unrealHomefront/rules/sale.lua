local UH = UnrealHomefront
local S = UH.Settings
local Money, Price = UH.Money, UH.Price

-- A sale by hand to a settlement: what the player would receive, before confirming.
local Sale = {}
UH.Sale = Sale

-- What a player can bring, in the order shown.
Sale.RESOURCES = { "Food", "Wood", "Iron", "Gold", "Supplies" }

-- Whether a point of the settlement's map is inside its outline (x1, y1, x2, y2...)
-- or its circle, where a vertical distance counts for 2/3 as in Warfront's.
function Sale.Inside(town, x, y)
  local outline = town.outline
  if outline then
    local inside = false
    local ax, ay = outline[#outline - 1], outline[#outline]
    for index = 1, #outline, 2 do
      local bx, by = outline[index], outline[index + 1]
      if (ay > y) ~= (by > y) and x < (bx - ax) * (y - ay) / (by - ay) + ax then inside = not inside end
      ax, ay = bx, by
    end
    return inside
  end
  local dx, dy = x - town.x, (y - town.y) * 2 / 3
  return dx * dx + dy * dy <= town.radius * town.radius
end

-- Why the settlement buys none of it now, whatever the quantity: "stocked", "poor" or
-- "mint" (Sale.Quote), or nil.
function Sale.Refusal(settlement, resource, day)
  if resource == "Gold" then return Money.QuoteGold(settlement, 1, day, 0).quantity < 1 and "mint" or nil end
  if Price.Limit(settlement, resource) - settlement.stock[resource] < 1 then return "stocked" end
  if settlement.treasury < Price.Unit(settlement, resource) then return "poor" end
  return nil
end

-- The most the settlement takes out of quantity, and what it pays: { quantity,
-- total, tax, net, carry }, total being before tax. Otherwise nil and why: "none"
-- (nothing to sell), "stocked" (it holds enough), "poor" (its treasury is empty),
-- "mint" (enough Gold bought today) or "small" (worth less than 1 Crown).
-- carry is the tax the character still owes, in hundredths of a Crown.
function Sale.Quote(settlement, resource, quantity, day, carry)
  quantity = math.min(quantity, S.ledger.maxUnits)
  if quantity < 1 then return nil, "none" end
  local refusal = Sale.Refusal(settlement, resource, day)
  if refusal then return nil, refusal end
  local total
  if resource == "Gold" then
    local gold = Money.QuoteGold(settlement, quantity, day, carry)
    quantity, total = gold.quantity, gold.gross
  else
    quantity, total = Price.Quote(settlement, resource, quantity)
  end
  if total < 1 then return nil, "small" end
  local tax, left = Money.Tax(total, carry)
  return { quantity = quantity, total = total, tax = tax, net = total - tax, carry = left }
end

-- Crowns before tax for the next unit sold, with decimals.
function Sale.Unit(settlement, resource)
  if resource == "Gold" then
    local share = S.money.goldShare
    return S.money.crownsPerGold * share.player / (share.player + share.treasury)
  end
  return Price.Unit(settlement, resource)
end
