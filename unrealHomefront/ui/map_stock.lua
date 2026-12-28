local UH = UnrealHomefront
local L, Skin, Kit = UH.L, UH.Skin, UH.Window.Kit

-- What the character's own business holds, at the end of a tooltip of the world map: a
-- number and a gauge for each good. The tooltip is the client's or Warfront's, whose
-- lines are placed when it is shown: the gauges join their lines at the next frame.
local MapStock = {}
UH.MapStock = MapStock

local ORDER = { "Gold", "Iron", "Food", "Wood", "Supplies", "Tools", "Materials" }
local HEIGHT, ROOM = 8, 12   -- of a gauge; of the empty line it takes in Warfront's tooltip
local MOST = 40              -- lines looked at in a tooltip
local hosts = {}             -- [tooltip] = its gauges, and the lines they belong to

-- The text of a line and its label, or nil after the last one.
local function Line(host, index)
  local tooltip = host.tooltip
  if tooltip.rows then   -- Warfront's
    if index > tooltip:NumLines() then return nil end
    local row = tooltip.rows[index]
    return row.left or "", row.leftLabel
  end
  local label = getglobal(host.name .. "TextLeft" .. index)
  if not label then return nil end
  return label:IsShown() and label:GetText() or "", label
end

-- The label of each line written here. Another addon may have taken the tooltip since: false then.
local function Find(host)
  local index = 0
  for number = 1, host.used do
    local row = host.rows[number]
    row.label = nil
    while not row.label do
      index = index + 1
      local text, label = nil, nil
      if index <= MOST then text, label = Line(host, index) end
      if not text then return false end
      if text == row.text then row.label = label end
    end
  end
  return true
end

local function Bar(host, index)
  local bar = host.bars[index]
  if bar then return bar end
  bar = CreateFrame("Frame", nil, host.frame)
  bar:EnableMouse(false)
  bar:SetHeight(HEIGHT)
  -- This client may not draw a BACKGROUND in a child frame.
  bar.track = Skin.Strip(bar, "GaugeTrack", HEIGHT, "ARTWORK")
  bar.fill = Skin.Fill(bar, "GaugeGreen", "OVERLAY")
  bar.fill.still = true
  host.bars[index] = bar
  return bar
end

local function Draw(host)
  local count = 0
  if host.used > 0 and Find(host) then
    -- As wide as the longest of these lines: always inside the tooltip.
    local width = 0
    for number = 1, host.used do width = math.max(width, host.rows[number].label:GetStringWidth() or 0) end
    local level = host.frame:GetParent():GetFrameLevel() + 2
    for number = 1, width > 0 and host.used or 0 do
      local row = host.rows[number]
      if row.share then
        count = count + 1
        local bar = Bar(host, count)
        bar:Show()   -- before it is placed: SetPoint on a hidden frame does not always take
        -- A child does not follow the level of its parent on this client.
        if bar:GetFrameLevel() ~= level then bar:SetFrameLevel(level) end
        if bar.label ~= row.label then
          bar.label = row.label
          bar:ClearAllPoints()
          bar:SetPoint("TOPLEFT", row.label, "BOTTOMLEFT", host.name and 2 or 0, -2)
        end
        if bar.width ~= width then
          bar.width = width
          bar:SetWidth(width)
          bar.fill.Size(width, HEIGHT)
        end
        Skin.Face(bar.fill.face, row.full and "GaugeOrange" or "GaugeGreen")
        bar.fill.Set(row.share)
      end
    end
  end
  for index = count + 1, table.getn(host.bars) do host.bars[index]:Hide() end
end

local function Host(tooltip)
  local host = hosts[tooltip]
  if host then return host end
  local parent = tooltip.rows and tooltip.frame or tooltip
  host = { tooltip = tooltip, name = not tooltip.rows and tooltip:GetName() or nil, bars = {}, rows = {}, used = 0 }
  host.frame = CreateFrame("Frame", nil, parent)
  host.frame:SetAllPoints(parent)
  host.frame:SetFrameStrata("TOOLTIP")
  host.frame:EnableMouse(false)
  -- A child of the tooltip runs only while the tooltip is on screen.
  local failed = false
  host.frame:SetScript("OnUpdate", function()
    if failed then return end
    local ok, err = pcall(Draw, host)
    -- Said once, not at every frame.
    if not ok then
      failed = true
      UH.errors[#UH.errors + 1] = "map stock: " .. tostring(err)
    end
  end)
  hosts[tooltip] = host
  return host
end

local function Write(host, text, color, share, full)
  host.used = host.used + 1
  local row = host.rows[host.used] or {}
  host.rows[host.used] = row
  row.text, row.share, row.full = text, share, full
  host.tooltip:AddLine(text, color[1], color[2], color[3])
end

-- The tooltip starts again: its gauges go, or follow their new lines, at the next frame.
function MapStock.Begin(tooltip)
  if hosts[tooltip] then hosts[tooltip].used = 0 end
end

-- False when the character has no such business there.
function MapStock.Tell(tooltip, place, kind)
  local own = UH.Owner.Get(place, kind)
  if not own then return false end
  local host, zone, full = Host(tooltip), UH.Network.Zone(place), {}
  for _, resource in ipairs(UH.Owner.Full(own)) do full[resource] = true end
  Write(host, string.format(L("MY_BUSINESS"), L(kind)), Kit.GOLD)
  for _, resource in ipairs(ORDER) do
    local stock = own.business.stock[resource]
    local limit = stock and UH.Business.Limit(kind, resource, zone) or 0
    -- Not what this zone has none of.
    if limit >= 1 then
      Write(host, L(resource) .. ": " .. Kit.Whole(stock) .. " / " .. Kit.Whole(limit), Kit.WHITE,
        stock / limit, full[resource])
      -- The room of the gauge.
      if tooltip.AddGap then tooltip:AddGap(ROOM) else tooltip:AddLine(" ") end
    end
  end
  return true
end
