local UH = UnrealHomefront

-- How a character follows its player from one device to another. Each device
-- tells only its own share of what the character holds (what it holds less what
-- the other devices told), under its own stream with a counter, and adds the
-- latest share of the others to its own. Reading a share twice changes nothing,
-- so nothing is ever counted double. The cloud only copies these texts.
--
-- values = { crowns, iron, supplies, tools, materials, refugees, reserved = { [place] }, goods = { [resource] },
--   sales = { [place] = { paid, got } }, score, guide, welcomed,
--   prices = { ["mine:EF"] }, captures = { campaign, places = { [id] } }, mission }
-- state = { s, n, peers = { [stream] = { n, crowns, iron, supplies, tools, materials, refugees, reserved, goods } },
--   mission, at }: saved with the character.
--
-- Amounts are summed. got, the Crowns credited for sales others made, is not:
-- two devices may credit the same sale, so the larger number is kept and is left
-- out of the shares. The mission is the one changed last.
--
-- Gold, Wood and Food belong to Core: a report only carries its records
-- (UnrealCore.Records), which Core merges itself.
local Cloud = {}
UH.CloudRules = Cloud

Cloud.VERSION = 1
Cloud.MAX_TEXT = 6000      -- one report; old actions are left out first
Cloud.MAX_STREAMS = 16     -- devices, reinstalls included
local MAX_NUMBER = 1e12
local MAX_ENTRIES = 200
local MAX_CAPTURES = 100    -- places paid in one campaign
local MAX_DENIED = 50       -- false actions told in one report

local floor, concat = math.floor, table.concat

local function whole(value)
  value = tonumber(value)
  if not value or value ~= value or value <= -MAX_NUMBER or value >= MAX_NUMBER then return 0 end
  return floor(value)
end

local function positive(value)
  return math.max(0, whole(value))
end

-- Printable ASCII without the separators, quotes and backslashes: a save file
-- and a link take it as it is.
local function code(text)
  return (string.gsub(tostring(text), ".", function(c)
    local byte = string.byte(c)
    if byte < 32 or byte > 126 or c == "%" or c == ";" or c == "~" or c == '"' or c == "\\" then
      return string.format("%%%02X", byte)
    end
    return c
  end))
end

local function decode(text)
  return (string.gsub(text, "%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end))
end

local function split(text, separator)
  local parts = {}
  for part in string.gmatch(text .. separator, "([^" .. separator .. "]*)" .. separator) do parts[#parts + 1] = part end
  return parts
end

local function keys(source)
  local list = {}
  for key in pairs(source) do
    if type(key) == "string" then list[#list + 1] = key end
  end
  table.sort(list, UH.Ledger.Less)
  return list
end

-- Missions -------------------------------------------------------------------------

local TEXTS = { "place", "owner", "slot", "resource", "to" }
local NUMBERS = { "since", "units", "reward", "deadline" }

local function writeMission(mission)
  if type(mission) ~= "table" then return "" end
  local parts = {}
  for _, field in ipairs(TEXTS) do
    local text = string.gsub(code(mission[field] or ""), ",", "%%2C")
    parts[#parts + 1] = text
  end
  for _, field in ipairs(NUMBERS) do parts[#parts + 1] = string.format("%.0f", whole(mission[field])) end
  local sold = type(mission.sold) == "table" and mission.sold
  parts[#parts + 1] = mission.loaded and "1" or "0"
  parts[#parts + 1] = sold and string.format("%.0f", positive(sold.units)) or "-1"
  parts[#parts + 1] = sold and string.format("%.0f", positive(sold.total)) or "-1"
  return concat(parts, ",")
end

local function readMission(parts, first)
  if #parts - first + 1 ~= #TEXTS + #NUMBERS + 3 then return nil end
  local mission, index = {}, first
  for _, field in ipairs(TEXTS) do
    mission[field] = decode(parts[index])
    index = index + 1
  end
  for _, field in ipairs(NUMBERS) do
    mission[field] = whole(parts[index])
    index = index + 1
  end
  if parts[index] == "1" then mission.loaded = true end
  local units, total = whole(parts[index + 1]), whole(parts[index + 2])
  if units >= 0 and total >= 0 then mission.sold = { units = units, total = total } end
  return mission
end

-- Reports --------------------------------------------------------------------------

-- report = the shares (crowns, iron, supplies, tools, materials, refugees, reserved, goods), the registers (sales,
-- score, guide, welcomed, prices, captures), mission = { at, value }, day,
-- states = { [name] = text } and lines = { text, ... }, the newest first;
-- denied = { { mark, day }, ... }, the false actions in its name (rules/sync.lua);
-- records = { { id, n, Gold, Wood, Food, linked, claims, at, total, own }, ... },
-- those of Core. A report also names the opening it was made after: from an earlier one, only what
-- the character holds is read.
function Cloud.Write(report)
  local records = { "H," .. Cloud.VERSION .. "," .. string.format("%.0f", report.day) }
  local size = #records[1]
  local function put(record)
    if size + 1 + #record > Cloud.MAX_TEXT then return false end
    size = size + 1 + #record
    records[#records + 1] = record
    return true
  end
  local function number(value) return string.format("%.0f", whole(value)) end
  put("o," .. number(UH.Settings.ledger.openingTime))
  if whole(report.crowns) ~= 0 then put("c," .. number(report.crowns)) end
  if whole(report.iron) ~= 0 then put("i," .. number(report.iron)) end
  if whole(report.supplies) ~= 0 then put("d," .. number(report.supplies)) end
  if whole(report.tools) ~= 0 then put("t," .. number(report.tools)) end
  if whole(report.materials) ~= 0 then put("a," .. number(report.materials)) end
  if whole(report.refugees) ~= 0 then put("f," .. number(report.refugees)) end
  local function amounts(source) return number(source.Gold) .. "," .. number(source.Wood) .. "," .. number(source.Food) end
  local function id(text) return (string.gsub(code(text), ",", "%%2C")) end
  for _, held in ipairs(report.records or {}) do
    local parts = { "n," .. id(held.id), number(held.n), amounts(held), held.linked and "1" or "0",
      held.total and number(held.at) or "0", held.total and amounts(held.total) or "0,0,0",
      held.own and amounts(held.own) or "0,0,0" }
    for _, origin in ipairs(keys(held.claims or {})) do
      parts[#parts + 1] = id(origin) .. "," .. amounts(held.claims[origin])
    end
    put(concat(parts, ","))
  end
  if positive(report.score) > 0 then put("s," .. number(report.score)) end
  if positive(report.guide) > 0 then put("u," .. number(report.guide)) end
  if report.welcomed then put("w,1") end
  local captures = report.captures
  if captures and next(captures.places) then
    local places = keys(captures.places)
    for index, place in ipairs(places) do places[index] = id(place) end
    put("k," .. number(captures.campaign) .. "," .. concat(places, ","))
  end
  if report.mission and report.mission.at > 0 then
    local value = writeMission(report.mission.value)
    put("m," .. number(report.mission.at) .. (value ~= "" and "," .. value or ""))
  end
  for _, place in ipairs(keys(report.reserved)) do
    if whole(report.reserved[place]) ~= 0 then put("r," .. code(place) .. "," .. number(report.reserved[place])) end
  end
  for _, resource in ipairs(keys(report.goods)) do
    if whole(report.goods[resource]) ~= 0 then put("g," .. code(resource) .. "," .. number(report.goods[resource])) end
  end
  for _, place in ipairs(keys(report.sales)) do
    local sale = report.sales[place]
    if positive(sale.paid) > 0 or positive(sale.got) > 0 then
      put("p," .. code(place) .. "," .. number(sale.paid) .. "," .. number(sale.got))
    end
  end
  for _, key in ipairs(keys(report.prices)) do put("b," .. code(key) .. "," .. number(report.prices[key])) end
  for index = 1, math.min(#(report.denied or {}), MAX_DENIED) do
    local denied = report.denied[index]
    put("x," .. denied.mark .. "," .. number(denied.day))
  end
  for _, name in ipairs(keys(report.states)) do put("e," .. code(name) .. "~" .. code(report.states[name])) end
  for _, line in ipairs(report.lines) do
    if not put("l," .. code(line)) then break end
  end
  return concat(records, ";")
end

-- nil for a text that is not a report this version can read.
function Cloud.Read(text)
  if type(text) ~= "string" or #text > 2 * Cloud.MAX_TEXT then return nil end
  local records = split(text, ";")
  local head = split(records[1] or "", ",")
  if head[1] ~= "H" or tonumber(head[2]) ~= Cloud.VERSION or #head ~= 3 then return nil end
  local report = { day = positive(head[3]), crowns = 0, iron = 0, supplies = 0, tools = 0, materials = 0, refugees = 0, reserved = {},
    goods = {}, sales = {}, score = 0, guide = 0, prices = {}, states = {}, lines = {}, records = {}, denied = {} }
  local entries, opening = 0, 0
  local function room()
    entries = entries + 1
    return entries <= MAX_ENTRIES
  end
  for index = 2, #records do
    local record = records[index]
    local kind, rest = string.sub(record, 1, 1), string.sub(record, 3)
    if kind == "e" then
      local _, _, name, state = string.find(rest, "^([^~]*)~([^~]*)$")
      if name and room() then report.states[decode(name)] = decode(state) end
    elseif kind == "l" then
      if room() then report.lines[#report.lines + 1] = decode(rest) end
    else
      local parts = split(rest, ",")
      if kind == "c" then report.crowns = whole(parts[1])
      elseif kind == "i" then report.iron = whole(parts[1])
      elseif kind == "d" then report.supplies = whole(parts[1])
      elseif kind == "t" then report.tools = whole(parts[1])
      elseif kind == "a" then report.materials = whole(parts[1])
      elseif kind == "f" then report.refugees = whole(parts[1])
      elseif kind == "n" and parts[13] and room() then
        local held = { id = decode(parts[1]), n = positive(parts[2]), Gold = whole(parts[3]),
          Wood = whole(parts[4]), Food = whole(parts[5]), linked = parts[6] == "1" or nil, claims = {} }
        if positive(parts[7]) > 0 then
          held.at = positive(parts[7])
          held.total = { Gold = whole(parts[8]), Wood = whole(parts[9]), Food = whole(parts[10]) }
          held.own = { Gold = whole(parts[11]), Wood = whole(parts[12]), Food = whole(parts[13]) }
        end
        for first = 14, #parts - 3, 4 do
          if not room() then break end
          held.claims[decode(parts[first])] = { Gold = whole(parts[first + 1]), Wood = whole(parts[first + 2]),
            Food = whole(parts[first + 3]) }
        end
        report.records[#report.records + 1] = held
      elseif kind == "x" and parts[2] and #report.denied < MAX_DENIED then
        report.denied[#report.denied + 1] = { mark = parts[1], day = positive(parts[2]) }
      elseif kind == "o" then opening = positive(parts[1])
      elseif kind == "s" then report.score = positive(parts[1])
      elseif kind == "u" then report.guide = positive(parts[1])
      elseif kind == "w" then report.welcomed = true
      elseif kind == "k" then
        report.captures = { campaign = positive(parts[1]), places = {} }
        for at = 2, math.min(#parts, MAX_CAPTURES + 1) do
          if parts[at] ~= "" then report.captures.places[decode(parts[at])] = true end
        end
      elseif kind == "m" then
        local at = positive(parts[1])
        if #parts == 1 then report.mission = { at = at }
        else
          local value = readMission(parts, 2)
          if value then report.mission = { at = at, value = value } end
        end
      elseif kind == "r" and parts[2] and room() then report.reserved[decode(parts[1])] = whole(parts[2])
      elseif kind == "g" and parts[2] and room() then report.goods[decode(parts[1])] = whole(parts[2])
      elseif kind == "p" and parts[3] and room() then
        report.sales[decode(parts[1])] = { paid = positive(parts[2]), got = positive(parts[3]) }
      elseif kind == "b" and parts[2] and room() then report.prices[decode(parts[1])] = positive(parts[2])
      end
    end
  end
  if opening < UH.Settings.ledger.openingTime then
    report.score, report.prices, report.mission = 0, {}, nil
    for _, sale in pairs(report.sales) do sale.paid = 0 end   -- got stays: it is part of the Crowns
  end
  return report
end

-- Merging --------------------------------------------------------------------------

local function copy(source)
  local result = {}
  for key, value in pairs(type(source) == "table" and source or {}) do
    if type(key) == "string" then result[key] = whole(value) end
  end
  return result
end

local function others(peers)
  local sum = { crowns = 0, iron = 0, supplies = 0, tools = 0, materials = 0, refugees = 0, reserved = {}, goods = {} }
  for _, peer in pairs(peers) do
    sum.crowns, sum.iron, sum.supplies = sum.crowns + peer.crowns, sum.iron + peer.iron, sum.supplies + peer.supplies
    sum.tools, sum.materials = sum.tools + peer.tools, sum.materials + peer.materials
    sum.refugees = sum.refugees + peer.refugees
    for place, amount in pairs(peer.reserved) do sum.reserved[place] = (sum.reserved[place] or 0) + amount end
    for resource, amount in pairs(peer.goods) do sum.goods[resource] = (sum.goods[resource] or 0) + amount end
  end
  return sum
end

local function credited(sales)
  local total = 0
  for _, sale in pairs(sales) do total = total + positive(sale.got) end
  return total
end

local function difference(all, part)
  local result = {}
  for key, amount in pairs(all) do result[key] = amount - (part[key] or 0) end
  for key, amount in pairs(part) do
    if all[key] == nil then result[key] = -amount end
  end
  return result
end

local function sum(a, b)
  local result = {}
  for key, amount in pairs(a) do result[key] = amount + (b[key] or 0) end
  for key, amount in pairs(b) do
    if a[key] == nil then result[key] = amount end
  end
  return result
end

-- What this device holds that no other told.
local function share(values, state)
  local rest = others(state.peers)
  return {
    crowns = values.crowns - rest.crowns - credited(values.sales),
    iron = values.iron - rest.iron,
    supplies = whole(values.supplies) - rest.supplies,
    tools = whole(values.tools) - rest.tools,
    materials = whole(values.materials) - rest.materials,
    refugees = whole(values.refugees) - rest.refugees,
    reserved = difference(values.reserved, rest.reserved),
    goods = difference(values.goods, rest.goods),
  }
end

-- Numbers that only grow, whichever device saw them.
local function keep(values, state, report)
  for place, sale in pairs(report.sales) do
    local own = values.sales[place] or { paid = 0, got = 0 }
    values.sales[place] = { paid = math.max(own.paid, sale.paid), got = math.max(own.got, sale.got) }
  end
  values.score = math.max(values.score, report.score)
  values.guide = math.max(values.guide, report.guide)
  values.welcomed = values.welcomed or report.welcomed
  for key, price in pairs(report.prices) do values.prices[key] = math.max(values.prices[key] or 0, price) end
  -- The places paid in the latest campaign, by any device.
  local told, own = report.captures, values.captures
  if told and (not own or told.campaign > own.campaign) then
    own = { campaign = told.campaign, places = {} }
    values.captures = own
  end
  if told and told.campaign == own.campaign then
    for place in pairs(told.places) do own.places[place] = true end
  end
  local mission = report.mission
  if mission and mission.at > state.at then
    values.mission, state.at = mission.value, mission.at
    state.mission = writeMission(mission.value)
  end
end

-- Cleans what was saved; a damaged peer is dropped and comes back with the next
-- download.
local function clean(state)
  state.n = positive(state.n)
  state.at = positive(state.at)
  local peers, count = {}, 0
  for stream, peer in pairs(type(state.peers) == "table" and state.peers or {}) do
    if type(stream) == "string" and stream ~= state.s and type(peer) == "table" and positive(peer.n) > 0
        and count < Cloud.MAX_STREAMS then
      count = count + 1
      peers[stream] = { n = positive(peer.n), crowns = whole(peer.crowns), iron = whole(peer.iron), supplies = whole(peer.supplies),
        tools = whole(peer.tools), materials = whole(peer.materials), refugees = whole(peer.refugees),
        reserved = copy(peer.reserved), goods = copy(peer.goods) }
    end
  end
  state.peers = peers
  return count
end

-- Adds to values what the other devices hold. rows = { { s, n, report } }.
-- Returns how many reports were read for the first time.
-- now dates a change of the mission.
function Cloud.Apply(values, state, rows, now)
  local count = clean(state)
  local mission = writeMission(values.mission)
  if state.mission == nil then
    state.mission, state.at = mission, mission ~= "" and now or 0
  elseif mission ~= state.mission then
    state.mission, state.at = mission, now
  end
  local own = share(values, state)
  local fresh = {}
  -- This save is older than what this device already told (restored copy, lost
  -- session): it takes its own last share back.
  for _, row in ipairs(rows) do
    if row.s == state.s and row.n > state.n then
      local report = row.report
      state.n = row.n
      own = { crowns = report.crowns, iron = report.iron, supplies = report.supplies, tools = report.tools,
        materials = report.materials, refugees = report.refugees, reserved = copy(report.reserved),
        goods = copy(report.goods) }
      keep(values, state, report)
      fresh[#fresh + 1] = report
    end
  end
  for _, row in ipairs(rows) do
    local peer = state.peers[row.s]
    if row.s ~= state.s and (peer or count < Cloud.MAX_STREAMS) and (not peer or row.n > peer.n) then
      if not peer then count = count + 1 end
      local report = row.report
      state.peers[row.s] = { n = row.n, crowns = report.crowns, iron = report.iron, supplies = report.supplies,
        tools = report.tools, materials = report.materials, refugees = report.refugees,
        reserved = copy(report.reserved), goods = copy(report.goods) }
      keep(values, state, report)
      fresh[#fresh + 1] = report
    end
  end
  local rest = others(state.peers)
  values.crowns = own.crowns + rest.crowns + credited(values.sales)
  values.iron = own.iron + rest.iron
  values.supplies = own.supplies + rest.supplies
  values.tools, values.materials = own.tools + rest.tools, own.materials + rest.materials
  values.refugees = own.refugees + rest.refugees
  values.reserved = sum(own.reserved, rest.reserved)
  values.goods = sum(own.goods, rest.goods)
  -- Two devices gave back the same Crowns: they were never there twice.
  for place, amount in pairs(values.reserved) do
    if amount < 0 then
      values.crowns = values.crowns + amount
      values.reserved[place] = 0
    end
  end
  for resource, amount in pairs(values.goods) do
    if amount < 0 then values.goods[resource] = 0 end
  end
  return table.getn(fresh)
end

-- The report of this device, for values that Apply has been given.
function Cloud.Report(values, state, day, states, lines, denied)
  local own = share(values, state)
  return {
    day = day, crowns = own.crowns, iron = own.iron, supplies = own.supplies, tools = own.tools, materials = own.materials,
    refugees = own.refugees, reserved = own.reserved, goods = own.goods,
    sales = values.sales, score = values.score, guide = values.guide, welcomed = values.welcomed,
    prices = values.prices, captures = values.captures, mission = { at = state.at, value = values.mission }, states = states, lines = lines,
    records = values.records, denied = denied,
  }
end

-- The character's own part of a ledger: its old states, and the actions it made
-- or that concern it, the newest first. Not those it denies: they are
-- false, and only their marks follow, the latest first.
function Cloud.Own(ledger, me)
  local states, lines = {}, {}
  for _, item in ipairs(UH.Ledger.Entities(ledger)) do
    if item.key and item.entity.author == me then states[item.name] = UH.Ledger.Describe(item.entity) end
  end
  local mine = {}
  for _, entry in pairs(ledger.places) do
    for _, line in pairs(entry.lines) do
      if (line.author == me or line.owner == me) and not UH.Ledger.Denied(ledger, line) then mine[#mine + 1] = line end
    end
  end
  table.sort(mine, function(a, b)
    if a.stamp ~= b.stamp then return a.stamp > b.stamp end
    return UH.Ledger.Less(a.text, b.text)
  end)
  for index, line in ipairs(mine) do lines[index] = line.text end
  local denied = {}
  for mark, day in pairs(ledger.denied and ledger.denied[me] or {}) do denied[#denied + 1] = { mark = mark, day = day } end
  table.sort(denied, function(a, b)
    if a.day ~= b.day then return a.day > b.day end
    return UH.Ledger.Less(a.mark, b.mark)
  end)
  return states, lines, denied
end
