local UH = UnrealHomefront
local S = UH.Settings.ironGathering
local Mine = UH.Mine

-- Iron gathered by hand, on top of the Gold, which Warfront or Core gives and
-- counts, as they decide who may gather. Each stock goes on without the other.
--
-- One line, "M,<mine>,<Iron left>,<1 gathering, 0 not>": when a player starts or
-- stops, when the mine is empty, for a gatherer who arrives, and from whoever
-- knows a mine to be much emptier than a line says. Nothing in between:
-- Warfront's own lines, or Core's, already say who is still there.
local QUIET_SECONDS = 30       -- a gatherer heard that recently does not answer
local ARRIVE_SECONDS = 35      -- time for Warfront's first line about a player
local GAP_SECONDS = 3          -- between two lines of this player
local MAX_GATHERERS = 40

local Iron = {}
UH.Iron = Iron

local gatherers = {}           -- [mine][player] = when last heard gathering
local due, answer = {}, {}     -- [mine] = when to send our line
local told = {}                -- [mine] = when our last line said "gathering"
local again = {}               -- [mine] = when to say once more that we stopped
local here                     -- { id, nextAt, empty } while this character gathers
local lastLineAt
local waiting                  -- away with no Iron left: stays out until back (GDD 5)

local function Others(id)
  local count = 0
  for _ in pairs(gatherers[id] or {}) do count = count + 1 end
  return count
end

-- What the mine holds when full, by the potential of its zone.
local fulls = {}
local function Full(id)
  if fulls[id] then return fulls[id] end
  local core, potential = UH.Core(), UH.Settings.business.licence.potentialPercent
  local site = core and core.Sites[id]
  for _, zone in pairs(UH.World.zones) do
    if site and zone.map == site.map then potential = zone.Iron end
  end
  local full = Mine.Full(potential)
  if core then fulls[id] = full end
  return full
end

-- The mine brought to now, or nil when the save is not ready.
local function Current(id)
  local saved = UH.Saved()
  if not saved then return nil end
  local now = time()
  local mine = saved.mines[id]
  if type(mine) ~= "table" or type(mine.level) ~= "number" or type(mine.at) ~= "number"
      or mine.level ~= mine.level then
    mine = Mine.New(now, Full(id))
    saved.mines[id] = mine
  end
  Mine.Advance(mine, now, Others(id), here ~= nil and here.id == id, Full(id))
  return mine
end

-- inside: still in the mine, with a full bag for instance. Warfront's lines then
-- keep the player there, so a lost line would leave the mine without refill.
local function Stop(now, inside)
  if not here then return end
  local id = here.id
  Current(id)
  here = nil
  due[id] = told[id] and now or nil
  again[id] = due[id] and inside and now + QUIET_SECONDS or nil
end

local function SendLine(id, now)
  local mine = Current(id)
  local gathering = here ~= nil and here.id == id
  if not mine or not UH.Send("M", id .. "," .. math.floor(mine.level) .. "," .. (gathering and 1 or 0)) then return end
  lastLineAt = now
  told[id] = gathering and now or nil
  answer[id], due[id], again[id] = nil, again[id], nil
end

-- One line at a time. A refused one is tried again a second later, except an
-- answer: another player gives it, or the next line asks for it again.
local function SendLines(now)
  if lastLineAt and now - lastLineAt < GAP_SECONDS then return end
  for id, at in pairs(due) do
    if now >= at then return SendLine(id, now) end
  end
  for id, at in pairs(answer) do
    if now >= at then
      answer[id] = nil
      return SendLine(id, now)
    end
  end
end

-- Mines nobody gathers any more leave the save once full.
local function Follow(now)
  for id in pairs(UH.Saved().mines) do
    local mine = Current(id)
    local list = gatherers[id]
    for name, at in pairs(list or {}) do
      if now - at > ARRIVE_SECONDS and not UH.Core().Present(id, name) then list[name] = nil end
    end
    if list and not next(list) then gatherers[id] = nil end
    if mine.level >= Full(id) and not gatherers[id] and not (here and here.id == id) then
      UH.Saved().mines[id] = nil
    end
  end
end

function Iron.Tick(now)
  if not UH.Character() then return end
  Follow(now)
  local id, kind, allowed = UH.Core().Site()
  local owned, limit = UH.Purse.Get("Iron")
  if kind ~= "GOLD_MINE" or not UH.Core().Away() then
    waiting = nil
  elseif Current(id).level < 1 then
    waiting = true
  end
  local gathering = kind == "GOLD_MINE" and allowed and owned < limit and not waiting
  if here and (not gathering or here.id ~= id) then Stop(now, here.id == id) end
  if gathering and not here then
    Current(id)                -- its refill ends now
    here = { id = id, nextAt = now + S.seconds }
    due[id] = now
  end
  if here and now >= here.nextAt then
    here.nextAt = math.max(here.nextAt + S.seconds, now)
    UH.Purse.Gain("Iron", Mine.Take(Current(id), limit - owned))
  end
  if here and not here.empty and Current(id).level < 1 then
    here.empty = true
    due[id] = due[id] or now
  end
  SendLines(now)
end

UH.EverySecond(Iron.Tick)

UH.OnMessage("M", function(fields, sender, now)
  local _, _, id, level, gathering = string.find(fields, "^([^,]+),(%d%d?%d?%d?%d?),([01])$")
  level = tonumber(level)
  if not id or UH.Core().SiteKind(id) ~= "GOLD_MINE" or level > Full(id) then return end
  local mine = Current(id)
  if not mine then return end
  if gathering == "1" then
    gatherers[id] = gatherers[id] or {}
    if gatherers[id][sender] or Others(id) < MAX_GATHERERS then gatherers[id][sender] = now end
    -- It may not know that we gather here too. In an empty mine it does not matter.
    if here and here.id == id and level > 0 and told[id] and now - told[id] > QUIET_SECONDS then
      due[id] = due[id] or now + 0.5 + math.random() * 2.5
    end
  elseif gatherers[id] then
    gatherers[id][sender] = nil
  end
  if level == 0 and here and here.id == id then here.empty = true end
  if Mine.Compare(mine, level) then
    answer[id] = answer[id] or now + 0.5 + math.random() * 2.5
  else
    answer[id] = nil
  end
end)

-- For the windows: Iron left, the full stock, how many gather, and whether the
-- local character is one of them.
function Iron.View(id)
  local mine = Current(id)
  if not mine then return nil end
  local mining = here ~= nil and here.id == id
  return math.floor(mine.level), Full(id), Others(id) + (mining and 1 or 0), mining
end

-- For the map: Iron left and the full stock, without putting an untouched mine
-- in the save.
function Iron.Left(id)
  local saved = UH.Saved()
  if not saved then return nil end
  if saved.mines[id] == nil then return Full(id), Full(id) end
  local level, stock = Iron.View(id)
  return level, stock
end
