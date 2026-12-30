local UH = UnrealHomefront

-- The optional cloud (rules/cloud.lua). The addon never talks to it: the
-- companion reads what this device told (character.cloud) after the game, and
-- writes what the other devices told into UnrealHomefrontCloud, a data addon of
-- its own, before the game; without a companion the web page does both
-- (modules/web.lua). Without them, nothing here changes anything.
local Cloud = {}
UH.Cloud = Cloud

local Rules = UH.CloudRules

local PERIOD = 5   -- seconds between two looks; a logout cannot be relied on
local STREAM = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-"

local started   -- the character the other devices were added to, this session
local waited = 0
local built     -- what the last report was made from

-- The reports whose actions of the ledger are still to be taken, once it is
-- there. Reading them again changes nothing: they are taken every session, so
-- that a ledger lost on this device gets them back.
local ledgerFrom

local function Entry(source, key)
  local value = type(source) == "table" and source[key]
  return type(value) == "table" and value or nil
end

local function Number(value)
  value = tonumber(value)
  return value and value == value and value > -1e12 and value < 1e12 and math.floor(value) or 0
end

local function Scope()
  local core = UH.Core()
  local me = core and core.Me()
  if not me then return nil end
  local realm = core.Realm()   -- "1:NORMAL"
  if not realm then return nil end
  return realm, me
end

-- What the player pasted from the web page this session (modules/web.lua).
local pasted

-- The rows of the other devices for this character: { s, n, report }.
local function Rows()
  local found = {}
  local function Add(rows)
    for index = 1, table.getn(rows or {}) do
      local row = rows[index]
      if type(row) == "table" and type(row.s) == "string" and tonumber(row.n) then
        local report = Rules.Read(row.d)
        if report then found[#found + 1] = { s = row.s, n = tonumber(row.n), report = report } end
      end
    end
  end
  local data = UnrealHomefrontCloud
  if type(data) == "table" and data.schema == 1 then
    local scope, me = Scope()
    Add(Entry(Entry(data, "characters"), tostring(scope) .. ":" .. tostring(me)))
  end
  Add(pasted)
  return found
end

-- The saved character as rules/cloud.lua takes it.
local function Values(character)
  local values = { crowns = UH.Purse.Total("Crowns"), iron = UH.Purse.Total("Iron"),
    supplies = UH.Purse.Total("Supplies"), tools = UH.Purse.Total("Tools"), materials = UH.Purse.Total("Materials"),
    refugees = UH.Purse.Total("Refugees"),
    reserved = {}, goods = {},
    sales = {}, prices = {}, score = Number(character.score), guide = Number(character.guide),
    welcomed = character.welcomed and true or nil }
  for place, record in pairs(Entry(character, "trade") or {}) do
    if type(place) == "string" and type(record) == "table" then
      values.reserved[place] = Number(record.reserved)
      values.sales[place] = { paid = Number(record.paid), got = Number(record.got) }
    end
  end
  for resource, amount in pairs(Entry(character, "ownGoods") or {}) do
    if type(resource) == "string" then values.goods[resource] = Number(amount) end
  end
  for key, price in pairs(Entry(character, "paid") or {}) do
    if type(key) == "string" then values.prices[key] = Number(price) end
  end
  local captures = Entry(character, "captures")
  if captures and Entry(captures, "places") then
    values.captures = { campaign = Number(captures.campaign), places = captures.places }
  end
  values.mission = Entry(character, "mission")
  return values
end

local function Store(character, values)
  UH.Purse.SetTotal("Crowns", values.crowns)
  UH.Purse.SetTotal("Iron", values.iron)
  UH.Purse.SetTotal("Supplies", values.supplies)
  UH.Purse.SetTotal("Tools", values.tools)
  UH.Purse.SetTotal("Materials", values.materials)
  UH.Purse.SetTotal("Refugees", values.refugees)
  local places = {}
  for place in pairs(values.reserved) do places[place] = true end
  for place in pairs(values.sales) do places[place] = true end
  for place in pairs(places) do
    local sale = values.sales[place] or {}
    if type(character.trade) ~= "table" then character.trade = {} end
    character.trade[place] = { reserved = values.reserved[place] or 0, paid = sale.paid or 0, got = sale.got }
  end
  if next(values.goods) then
    if type(character.ownGoods) ~= "table" then character.ownGoods = {} end
    for resource, amount in pairs(values.goods) do character.ownGoods[resource] = amount end
  end
  if next(values.prices) then
    if type(character.paid) ~= "table" then character.paid = {} end
    for key, price in pairs(values.prices) do character.paid[key] = price end
  end
  if values.score > 0 then character.score = values.score end
  if values.guide > 0 then character.guide = values.guide end
  if values.welcomed then character.welcomed = true end
  if values.captures then character.captures = values.captures end
  character.mission = values.mission
end

-- The name of this device for this character, never to be met on another. The
-- clocks and math.random can be the same on two devices: the addresses of new
-- objects are mixed in instead. The shared generator of the game is not touched.
local function Stream(me)
  local seed = table.concat({ tostring(time()), tostring(GetTime()), tostring({}), tostring(function() end),
    tostring(GetScreenWidth and GetScreenWidth()), me }, "/")
  local hash = 5381
  for index = 1, string.len(seed) do
    hash = (hash * 33 + string.byte(seed, index)) % 2147483647
  end
  local out = {}
  for index = 1, 16 do
    hash = (hash * 48271 + index) % 2147483647
    local at = math.floor(hash / 1024) % string.len(STREAM) + 1
    out[index] = string.sub(STREAM, at, at)
  end
  return table.concat(out)
end

local function State(character)
  local state = Entry(character, "cloud")
  if not state then
    state = { n = 0 }
    character.cloud = state
  end
  if type(state.s) ~= "string" or string.len(state.s) ~= 16 then
    state.s, state.n, state.d = Stream(UH.Core().Me()), 0, nil
  end
  return state
end

-- Gold, Wood and Food gained without Warfront follow through Core, which keeps
-- what the other devices told. True when an amount may have changed.
local function Bring(rows)
  local records = {}
  for _, row in ipairs(rows) do
    for _, record in ipairs(row.report.records) do records[#records + 1] = record end
  end
  return UH.Core().Bring(records)
end

-- Once per session, as soon as the character and the ledger are there.
local function Start(character)
  local rows = Rows()
  local state = State(character)
  local values = Values(character)
  local fresh = Rules.Apply(values, state, rows, time())
  if rows[1] then Store(character, values) end   -- without cloud data, nothing moves
  local brought = Bring(rows)
  ledgerFrom = rows[1] and rows or nil
  started = character
  built = nil
  -- Amounts brought over are not gathered ones.
  if (fresh > 0 or brought) and UH.Score then UH.Score.Moved() end
end

-- True while what the other devices told of the ledger is not in it yet: what is
-- put aside must not be judged without it.
function Cloud.Pending()
  return ledgerFrom ~= nil
end

local function ImportLedger()
  if not ledgerFrom or not UH.Network.Version() then return end
  for _, row in ipairs(ledgerFrom) do
    UH.Network.Import(row.report.day, row.report.states, row.report.lines, row.report.denied)
  end
  ledgerFrom = nil
  if UH.Told then UH.Told.Quiet() end   -- the other device already told them
end

-- What this device holds, written when it changed.
local function Publish(character)
  local day, version = UH.Network.Version()
  if not day or ledgerFrom then return end
  local state = State(character)
  -- What did not fit, or was spent on two devices, is settled as soon as it can.
  if Bring({}) and UH.Score then UH.Score.Moved() end
  local values = Values(character)
  values.records = UH.Core().Records()
  Rules.Apply(values, state, {}, time())
  local states, lines, denied
  if built and built.day == day and built.version == version then
    states, lines, denied = built.states, built.lines, built.denied
  else
    states, lines, denied = UH.Network.Own()
    built = { day = day, version = version, states = states, lines = lines, denied = denied }
  end
  local text = Rules.Write(Rules.Report(values, state, day, states, lines, denied))
  if text ~= state.d then
    state.n, state.d = state.n + 1, text
  end
end

function Cloud.Tick()
  local character = UH.Character()
  if not character or not Scope() or not UH.Network.Status then return end
  if started ~= character then
    Start(character)
    waited = PERIOD
  end
  ImportLedger()
  waited = waited + 1
  if waited < PERIOD then return end
  waited = 0
  Publish(character)
end

-- UnrealHomefrontCloud changed: it is read again at the next look.
function Cloud.Again() started = nil end

-- rows = { { s, n, d } }, read like those of the companion, at the next look.
function Cloud.Take(rows)
  pasted, started = rows, nil
end

-- This device's latest report, { s, n, d }, or nil before the first one.
function Cloud.Report()
  local character = UH.Character()
  if character and started == character then Publish(character) end
  local state = Entry(character, "cloud")
  return state and type(state.s) == "string" and type(state.d) == "string" and state.n > 0 and state or nil
end

UH.EverySecond(Cloud.Tick)
UH.On("PLAYER_LOGOUT", function()
  local character = UH.Character()
  if character and started == character then Publish(character) end
end)
