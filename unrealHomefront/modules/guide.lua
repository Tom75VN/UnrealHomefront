local UH = UnrealHomefront

-- The first steps of a character (GDD 13): gather, sell, buy a business, help a
-- settlement grow, then hunt for one. Their tab (ui/start.lua) goes away once all are
-- done; nothing is blocked and nothing is given. Saved: character.guide, the number of
-- steps done, and hunted, true once a hunting mission was finished.
local Guide = { STEPS = 5 }
UH.Guide = Guide

local function Carries()
  for _, resource in ipairs({ "Gold", "Iron", "Food", "Wood", "Supplies" }) do
    local amount = UH.Purse.Get(resource)
    if amount and amount > 0 then return true end
  end
  return false
end

-- The number of steps done, from what the character has now; nil while loading.
local function Done()
  local character = UH.Character()
  if not character then return nil end
  local done = tonumber(character.guide) or 0
  if done < 3 then
    if done < 1 and Carries() then done = 1 end
    if done < 2 and (UH.Purse.Get("Crowns") or 0) > 0 then done = 2 end
    if UH.Owner.List()[1] then done = 3 end
    character.guide = done
  end
  -- A mission finished earlier counts, on another device of the character today too.
  if done == 4 and (character.hunted or (UH.Hunt.Today() or 0) > 0) then
    done = 5
    character.guide = done
  end
  return done, character
end

-- The next step, 1 to STEPS, or nil when all are done or while loading.
function Guide.Step()
  local done = Done()
  if done and done < Guide.STEPS then return done + 1 end
  return nil
end

-- A sale to a settlement: the fourth step, once the character owns a business.
function Guide.Sold()
  local done, character = Done()
  if not done then return end
  if done == 3 then character.guide = 4 elseif done < 2 then character.guide = 2 end
end

-- A hunting mission was finished.
function Guide.Hunted()
  local character = UH.Character()
  if character then character.hunted = true end
end
