local UH = UnrealHomefront
local Skin = UH.Skin

-- Whatever the character gains rises above its head, like Warfront's Gold (its
-- modules/score_float.lua). In a mine, farm or forest that place is kept for what is
-- gathered there: the rest, Iron included, rises beside it, for the two are not in step.
local DURATION, FADE_IN, FADE_OUT, RISE = 2.2, 0.15, 0.7, 70
local SIDE, SIZE, GAP, LINE = 90, 26, 4, 26
local ABOVE = 18       -- more height for a line that says where it comes from
local MERGE = 0.6      -- seconds during which more of a resource adds to its line
local MOST = 4         -- lines at once; the oldest gives its place
local COLORS = { Crowns = { 1, 0.93, 0.7 }, Gold = { 1, 0.82, 0 }, Iron = { 0.82, 0.86, 0.92 },
  Wood = { 0.85, 0.62, 0.36 }, Food = { 0.6, 0.92, 0.4 },
  Supplies = { 0.95, 0.75, 0.45 }, Tools = { 0.8, 0.82, 0.88 }, Materials = { 0.9, 0.7, 0.45 }, Score = { 1, 0.75, 0.25 } }
local WHITE = { 1, 1, 1 }

local frame
local lines = {}       -- { text, icon, origin } and, while on screen, start, from, x, resource, amount, source, size

local function Height(line, now)
  return line.from + RISE * (now - line.start) / DURATION
end

local function Layout()
  local now, active = GetTime(), false
  for index = 1, MOST do
    local line = lines[index]
    local age = line.start and now - line.start
    if age and age >= DURATION then
      line.start = nil
      line.text:Hide()
      line.icon:Hide()
      line.origin:Hide()
    elseif age then
      active = true
      local alpha = 1
      if age < FADE_IN then
        alpha = age / FADE_IN
      elseif age > DURATION - FADE_OUT then
        alpha = (DURATION - age) / FADE_OUT
      end
      line.text:SetAlpha(alpha)
      line.icon:SetAlpha(alpha)
      line.origin:SetAlpha(alpha)
      line.text:ClearAllPoints()
      -- The icon and the amount are centred as one. Height is the top of the line, its
      -- origin included: the amount is below it.
      line.text:SetPoint("TOP", UIParent, "CENTER", line.x + (SIZE + GAP) / 2, Height(line, now) - (line.size - LINE))
    end
  end
  if not active then frame:Hide() end
end

local function Build()
  frame = CreateFrame("Frame", "UnrealHomefrontFloat", UIParent)
  frame:SetFrameStrata("DIALOG")   -- over our window, where most gains are made
  frame:SetAllPoints(UIParent)
  local font = CombatTextFont or GameFontNormalLarge
  for index = 1, MOST do
    local text = frame:CreateFontString(nil, "OVERLAY")
    if font then text:SetFontObject(font) end
    local path = text:GetFont()
    if path then text:SetFont(path, 24, "OUTLINE") end
    text:SetShadowOffset(1, -1)
    text:SetShadowColor(0, 0, 0, 0.8)
    local icon = Skin.Icon(frame, nil, 0, 0, SIZE, SIZE, "OVERLAY")
    icon:ClearAllPoints()
    icon:SetPoint("RIGHT", text, "LEFT", -GAP, 0)
    -- Smaller, over the icon and the amount: it widens nothing beside the other column.
    local origin = frame:CreateFontString(nil, "OVERLAY")
    -- The font of our other texts: it has the letters of the five languages.
    if GameFontHighlight then origin:SetFontObject(GameFontHighlight) end
    local plain = origin:GetFont()
    if plain then origin:SetFont(plain, 15, "OUTLINE") end
    origin:SetShadowOffset(1, -1)
    origin:SetShadowColor(0, 0, 0, 0.8)
    origin:SetTextColor(1, 1, 1)
    origin:SetPoint("BOTTOM", text, "TOP", -(SIZE + GAP) / 2, 1)
    text:Hide()
    icon:Hide()
    origin:Hide()
    lines[index] = { text = text, icon = icon, origin = origin }
  end
  frame:SetScript("OnUpdate", Layout)
end

-- A free line, or the oldest one, placed clear of the others of its column. All rise
-- at the same speed: apart at the start, they stay apart.
local function Take(x, now, size)
  local line
  for index = 1, MOST do
    local other = lines[index]
    if not line or line.start and (not other.start or other.start < line.start) then line = other end
  end
  line.start = nil
  local from = size - LINE      -- the amount starts at the same height, origin or not
  for _ = 1, MOST do
    for index = 1, MOST do
      local other = lines[index]
      if other.start and other.x == x then
        local height = Height(other, now)
        if from - height < size and height - from < other.size then from = height + size end
      end
    end
  end
  line.start, line.from, line.x, line.size, line.amount = now, from, x, size, 0
  return line
end

-- gathered: by hand, in the place where the character stands. source: where it comes
-- from, written over the amount, or nil.
function UH.Float(resource, amount, gathered, source)
  if amount < 1 then return end
  if not frame then Build() end
  local now, core = GetTime(), UH.Core()
  local x = not gathered and core and core.Site() and SIDE or 0
  local line
  for index = 1, MOST do
    local other = lines[index]
    if other.start and other.resource == resource and other.source == source and other.x == x
      and now - other.start < MERGE then line = other end
  end
  if not line then
    line = Take(x, now, source and LINE + ABOVE or LINE)
    line.resource, line.source = resource, source
    line.origin:SetText(source or "")
    Skin.Apply(line.icon, resource)
    local color = COLORS[resource] or WHITE
    line.text:SetTextColor(color[1], color[2], color[3])
  end
  line.amount = line.amount + amount
  local text = "+" .. UH.Window.Kit.Whole(line.amount)
  if resource == "Crowns" then text = string.format(UH.L("CROWNS_HELD", true), text) end
  line.text:SetText(text)
  frame:Show()
  line.text:Show()
  line.icon:Show()
  if source then line.origin:Show() else line.origin:Hide() end
  Layout()
end
