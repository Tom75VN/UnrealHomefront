local UH = UnrealHomefront
local P = UH.Settings.production
local Round = UH.Round

-- The one recipe of every workshop and forge, public or private: Iron and Wood
-- become a product, and Supplies improve the crafts they cover.
-- Changes stock; returns the number of crafts made.
function UH.Craft(stock, product, output, wanted, capacity)
  local possible = Round.StepDown(math.min(stock.Iron / P.ironPerCraft, stock.Wood / P.woodPerCraft))
  local crafts = math.max(0, math.min(Round.Step(math.min(wanted / output, capacity)), possible))
  local supplies = math.min(stock.Supplies, Round.Step(crafts / P.craftsPerSupply))
  stock.Iron = stock.Iron - crafts * P.ironPerCraft
  stock.Wood = stock.Wood - crafts * P.woodPerCraft
  stock.Supplies = stock.Supplies - supplies
  local improved = supplies * P.craftsPerSupply * P.supplyBonusPercent / 100
  stock[product] = Round.Step(stock[product] + (crafts + improved) * output)
  return crafts
end
