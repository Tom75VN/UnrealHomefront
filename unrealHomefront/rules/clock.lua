local UH = UnrealHomefront
local S = UH.Settings.clock

local Clock = {}
UH.Clock = Clock
local DAY = 86400

-- Seconds to add to the clock of the device. differences holds, for each other
-- player, its clock minus ours: always the raw clocks, never corrected ones, or
-- two players would keep correcting each other. The middle value, ours included,
-- ignores a few wrong clocks.
function Clock.Correction(differences)
  if #differences < S.minimumOthers then return 0 end
  local sorted = { 0 }
  for index, value in ipairs(differences) do sorted[index + 1] = value end
  table.sort(sorted)
  local middle = sorted[math.floor((#sorted + 1) / 2)]
  if math.abs(middle) <= S.toleranceSeconds then return 0 end
  return middle
end

-- The same, when others agreed before with the date of the device, to within a
-- day: agreed = { at, correction, players = { [name] = true } }, at being the
-- device's clock the last time its date was surely right. others[name] is what one
-- heard now says. A correction of more than a day is then believed only if
-- - the date of the device went back since, or jumped ahead by at least as much; or
-- - more players ask for it than agreed before and have not changed their mind.
-- Returns the correction, and true when the old agreement is worth nothing now.
function Clock.Checked(others, agreed, epoch)
  local differences = {}
  for _, value in pairs(others) do differences[#differences + 1] = value end
  local correction = Clock.Correction(differences)
  if not agreed or math.abs(correction) <= DAY then return correction, false end
  if epoch < agreed.at - DAY then return correction, true end
  if correction < 0 and epoch + correction >= agreed.at - S.toleranceSeconds then return correction, false end
  local near, far = {}, 0
  for _, value in ipairs(differences) do
    if math.abs(value) <= DAY then near[#near + 1] = value else far = far + 1 end
  end
  local witnesses = 0
  for name in pairs(agreed.players) do
    if not others[name] or math.abs(others[name]) <= DAY then witnesses = witnesses + 1 end
  end
  if far > witnesses then return correction, true end
  if #near < S.minimumOthers then return agreed.correction, false end
  return Clock.Correction(near), false
end
