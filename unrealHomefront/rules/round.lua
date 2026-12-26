local UH = UnrealHomefront

local Round = {}
UH.Round = Round

local floor = math.floor

-- Fractions of a unit are kept in steps of 1/4096. A power of two makes every
-- sum exact, so the order of the sales cannot change a stock.
local STEPS = 4096

-- Whole number below, with a margin for floating-point error. Crowns always use
-- it: rounding to nearest would pay 1 Crown for a single Iron worth 0.5.
function Round.Whole(value)
  return floor(value + 0.000001)
end

function Round.Step(value)
  return floor(value * STEPS + 0.5) / STEPS
end

function Round.StepDown(value)
  return floor(value * STEPS) / STEPS
end

