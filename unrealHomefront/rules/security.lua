local UH = UnrealHomefront
local S = UH.Settings.security

-- The security of a zone for one faction (GDD 4). A level is a whole number of
-- 1/4096 of a percent, so that every client counts the same one.
local Security = {}
UH.Security = Security

local PERCENT = 4096
local FULL = 100 * PERCENT
Security.FULL = FULL

-- One more hunting mission.
function Security.Raise(level)
  return math.min(FULL, level + S.perMission * PERCENT)
end

-- One hour later. Always rounded down, or it would never come back to 0.
function Security.Fade(level)
  return math.floor(level * S.keptPerHour / 1000000)
end

-- As it is shown, in whole percent.
function Security.Percent(level)
  return math.floor(level / PERCENT + 0.5)
end

-- What a licence makes with it, above the cap of the zone.
function Security.Output(amount, level)
  return amount * (100 * FULL + S.bonusPercent * level) / (100 * FULL)
end
