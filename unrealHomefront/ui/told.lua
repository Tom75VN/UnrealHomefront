local UH = UnrealHomefront
local L, Window, Trade = UH.L, UH.Window, UH.Trade
local Kit = Window.Kit

-- Tells the character what the other players did with what it published: a delivery to its order,
-- a purchase, its transport accepted, then delivered. Read in the actions every addon already
-- keeps: nothing is sent or saved for it. Those already there at the login are not news; those made
-- while the character was away come in after it, and are.
local Told = {}
UH.Told = Told

local function Goods(line) return Kit.Whole(line.units) .. " " .. L(line.resource) end

local function Paid(line)
  return string.format(L("TOLD_FOR"), Kit.Whole(line.total), (Kit.Place(line.place)))
end

-- The transport of a line, or nil when its owner has published another one in its place.
local function Haul(line, state)
  local haul = Trade.Deal(state, line.owner, "haul" .. Trade.SOURCE[line.resource] .. line.slot)
  return haul and haul.at == line.since and haul.resource == line.resource and haul.units > 0 and haul or nil
end

local function Load(line, haul)
  if not haul then return L(line.resource) .. " - " .. (Kit.Place(line.place)) end
  return string.format(L("LATE_GOODS"), Kit.Whole(haul.units) .. " " .. L(haul.resource), Kit.Destination(haul.to))
end

-- By kind of line (rules/trade.lua). The order counts for those that come in together.
local TELL = {}

function TELL.V(line)
  Window.Notice(line.resource, string.format(L("TOLD_V"), line.author, Goods(line)), Paid(line), Kit.GREEN, "goods")
end

function TELL.M(line)
  Window.Notice(line.resource, string.format(L("TOLD_M"), line.author, Goods(line)), Paid(line), Kit.GREEN, "coins")
end

-- Not when it is known too late: delivered, given up or out of time since.
function TELL.A(line, state)
  local haul = Haul(line, state)
  if not haul or haul.carrier ~= line.author or Trade.Haul(haul, UH.Network.Now()) ~= "carried" then return end
  Window.Notice("Transport", string.format(L("TOLD_A"), line.author), Load(line, haul), Kit.GOLD, "contract")
end

function TELL.E(line, state)
  Window.Notice("Transport", string.format(L("TOLD_E"), line.author), Load(line, Haul(line, state)), Kit.GREEN, "delivered")
end

local seen = {}      -- [text of the line] = true
local looked = {}    -- [place] = its state when last looked at: the same table until something changes

-- What is there at the next look is not told: another device of the player already did.
function Told.Quiet() looked = {} end

local function Look()
  local core = UH.Core()
  local me, _, _, sync = core and core.Me(), UH.Network.Version()
  if not me or not sync then return end
  local news = {}
  for _, place in ipairs(UH.Network.Places()) do
    local state, entry = UH.Network.State(place), sync.ledger.places[place]
    if state and state ~= looked[place] then
      for text, line in pairs(entry and entry.lines or {}) do
        -- One without effect may count later, when what it is about comes in.
        if line.owner == me and TELL[line.kind] and line.counted and not seen[text] then
          seen[text] = true
          if looked[place] then news[#news + 1] = { line = line, state = state } end
        end
      end
      looked[place] = state
    end
  end
  table.sort(news, function(a, b)
    if a.line.stamp ~= b.line.stamp then return a.line.stamp < b.line.stamp end
    return a.line.text < b.line.text
  end)
  for _, one in ipairs(news) do TELL[one.line.kind](one.line, one.state) end
end

UH.EverySecond(Look)
