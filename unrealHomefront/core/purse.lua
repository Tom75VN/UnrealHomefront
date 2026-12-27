local UH = UnrealHomefront

-- What the character carries, one door for everything: Gold, Wood and Food stay
-- with Core (Warfront's save when the player has it), the rest in ours. false: no
-- limit.
local OWN = {
  Crowns = false,
  Iron = UH.Settings.ironGathering.carryLimit,
  Supplies = UH.Settings.supplies.carryLimit,
  Tools = UH.Settings.products.carryLimit,
  Materials = UH.Settings.products.carryLimit,
  Refugees = UH.Settings.refugees.carryLimit,   -- modules/refugees.lua
}

local Purse = {}
UH.Purse = Purse

local floor = math.floor

local function Whole(amount)
  return type(amount) == "number" and amount > 0 and amount == floor(amount) and amount < 1e12
end

-- A damaged value counts as 0; one above the limit is kept, never cut.
local function Amount(value)
  value = tonumber(value)
  if not value or value ~= value or value <= 0 or value >= 1e15 then return 0 end
  return floor(value)
end

-- The amount carried and its limit; nil when it is not known yet, never 0.
function Purse.Get(resource)
  if OWN[resource] == nil then
    local core = UH.Core()
    if core then return core.Get(resource) end
    return nil
  end
  local character = UH.Character()
  if not character then return nil end
  return Amount(character[resource]), OWN[resource] or nil
end

-- What is brought from other devices can be more than the character can
-- carry, or less than nothing (both spent the same): character.carry keeps what
-- the shown amount cannot, so that nothing is lost and a debt is paid back.
function Purse.Total(resource)
  local character = UH.Character()
  if not character or OWN[resource] == nil then return 0 end
  local carry = type(character.carry) == "table" and tonumber(character.carry[resource]) or 0
  if carry ~= carry or carry <= -1e12 or carry >= 1e12 then carry = 0 end
  return Amount(character[resource]) + floor(carry)
end

function Purse.SetTotal(resource, total)
  local character = UH.Character()
  if not character or OWN[resource] == nil then return end
  local shown = math.max(0, total)
  if OWN[resource] then shown = math.min(shown, OWN[resource]) end
  if type(character.carry) ~= "table" then character.carry = {} end
  character[resource] = shown
  character.carry[resource] = total ~= shown and total - shown or nil
end

-- The tax too small to be taken yet, in hundredths of a Crown (0-99), kept for the
-- next sale of the character.
function Purse.TaxOwed()
  local character = UH.Character()
  local owed = character and tonumber(character.taxCarry) or 0
  if owed ~= owed or owed < 0 or owed >= 100 then return 0 end
  return owed
end
function Purse.OweTax(owed)
  local character = UH.Character()
  if character then character.taxCarry = owed end
end

-- Adds up to the limit; returns what was really added.
function Purse.Add(resource, amount)
  if OWN[resource] == nil then
    local core = UH.Core()
    return core and core.Add(resource, amount) or 0
  end
  local character = UH.Character()
  if not character or not Whole(amount) then return 0 end
  local owned = Amount(character[resource])
  if OWN[resource] then amount = math.max(0, math.min(amount, OWN[resource] - owned)) end
  if amount > 0 then
    local total = Purse.Total(resource)
    if total < 0 then
      Purse.SetTotal(resource, total + amount)   -- a debt is paid first
    else
      character[resource] = owned + amount
    end
  end
  return amount
end

-- The same for what the character earns, shown above its head. Not for its own
-- Crowns coming back. source: the text shown under it, or nil. An error of the
-- display must not stop a payment.
function Purse.Gain(resource, amount, source)
  local added = Purse.Add(resource, amount)
  UH.Run("float", UH.Float, resource, added, false, source)
  return added
end

-- Takes the whole amount and returns true, or takes nothing and returns false.
function Purse.Spend(resource, amount)
  if OWN[resource] == nil then
    local core = UH.Core()
    return core ~= nil and core.Spend(resource, amount)
  end
  local character = UH.Character()
  if not character or not Whole(amount) then return false end
  local owned = Amount(character[resource])
  if owned < amount then return false end
  local total = Purse.Total(resource)
  character[resource] = owned - amount
  if total > owned then Purse.SetTotal(resource, total - amount) end   -- what was kept comes back
  return true
end
