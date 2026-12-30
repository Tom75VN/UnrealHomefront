local UH = UnrealHomefront
local Ledger, Money, Clock = UH.Ledger, UH.Money, UH.Clock
local C = UH.Settings.clock

-- How players come to hold the same ledger (UnrealHomefront-reseau.md). Nothing
-- here reads the game: the caller gives the time, the chance and the channel.
--
-- L  one action, by its author, once
-- D  digest: device clock, day, old states, nine days of actions
-- H  digest of the 24 hours of a day that differs
-- R  the actions of the hours that differ, or of a day the other knows nothing of
-- C  names and digests of the old states, for a range of names
-- B  the old states that differ
-- X  the actions its sender denies: false ones, made in its name by another
--
-- An answer waits a little and is dropped when another player gives it first.
local Sync = {}
Sync.__index = Sync
UH.Sync = Sync

local MAX_BYTES = 249          -- 255 less the prefix, the kind and their commas
local ANSWER_SECONDS = 20      -- longest wait before an answer
local HEARD_SECONDS = 45       -- the same answer is not given again before
local FIRST_DIGEST = 15        -- after the login, up to twice that
local SECOND_DIGEST = 150      -- after the first, which may be lost
local DIGEST_SECONDS = 600     -- then every 10 to 15 minutes
local AGAIN_SECONDS = 60       -- after a difference, up to twice that,
local AGAIN, MOST_AGAIN = 2, 6 -- twice more, and six times at most while nothing new comes
local LINES_A_MINUTE = 10
local GIVE_UP_SECONDS = 120    -- answers nobody could send are dropped
-- In memory; far above what a full server makes. Twice as many would take four
-- times as long to load.
Sync.MAX_LINES = 10000
local MAX_LIVE = 1000          -- more, but only told by their own author
Sync.MAX_STATES = 5000         -- old states taken from the others
local MAX_QUEUE = 300
local MAX_PLAYERS = 200
local DAYS = UH.Settings.ledger.windowDays + 1
local DAY, YEAR = 86400, 366 * 86400
local SMALL = 7200             -- a change of the clock that moves no action
local OWN_DAYS = 21            -- how long the first date of our actions is kept
local MOST_DATES = 20          -- dates remembered of one of our actions
local MAX_MARKS = 500          -- actions denied by one player,
local MAX_DENIED = 5000        -- and by all of them
local MAX_EARLY = 100          -- actions waiting for our clock
local EARLY = UH.Settings.ledger.earlySeconds

local floor, concat = math.floor, table.concat

-- Writing ------------------------------------------------------------------------

-- The channel takes printable ASCII only, and names may hold any letter: a field
-- with anything else is written whole in base 64 after "*", never "%": 1.12 writes the
-- name of the target in place of "%t". Two names of 48 bytes, the longest, must fit in
-- one line.
local LETTERS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
local POWERS, BYTES = { 262144, 4096, 64, 1 }, { 65536, 256, 1 }
local function letters(field)
  if not string.find(field, "[^ -~]") and not string.find(field, "[%*%%|;=~]") then return nil end
  local parts = { "*" }
  for index = 1, #field, 3 do
    local a, b, c = string.byte(field, index, index + 2)
    local value = a * 65536 + (b or 0) * 256 + (c or 0)
    for place = 1, c and 4 or b and 3 or 2 do
      local digit = floor(value / POWERS[place]) % 64 + 1
      parts[#parts + 1] = string.sub(LETTERS, digit, digit)
    end
  end
  return concat(parts)
end
local function bytes(digits)
  local parts = {}
  for index = 1, #digits, 4 do
    local group, value = string.sub(digits, index, index + 3), 0
    if #group < 2 then return nil end
    for place = 1, #group do
      local digit = string.find(LETTERS, string.sub(group, place, place), 1, true)
      if not digit then return nil end
      value = value + (digit - 1) * POWERS[place]
    end
    for place = 1, #group - 1 do parts[#parts + 1] = string.char(floor(value / BYTES[place]) % 256) end
  end
  return concat(parts)
end
local function code(text)
  return (string.gsub(text, "[^,]+", letters))
end
-- nil when the text is not exactly the one code writes.
local function decode(text)
  local plain = string.gsub(text, "%*([^,]*)", bytes)
  if code(plain) ~= text then return nil end
  return plain
end
Sync.Code, Sync.Decode = code, decode

-- Digests in base 36.
local short = Ledger.Short
local function long(text)
  if text == "" then return 0 end
  if #text > 6 or not string.find(text, "^[1-9a-z][0-9a-z]*$") then return nil end
  return tonumber(text, 36)
end

local function split(text, separator)
  local parts = {}
  for part in string.gmatch(text .. separator, "([^" .. separator .. "]*)" .. separator) do parts[#parts + 1] = part end
  return parts
end

local function whole(text)
  if not text or #text > 10 or not string.find(text, "^%d+$") then return nil end
  return tonumber(text)
end

-- State --------------------------------------------------------------------------

-- saved is kept up to date at every change, so that nothing depends on the
-- logout: { ledger, backup, ahead, seenAt, correction, agreed, clock, broken, own,
-- denied, alone, imported }.
-- own[text] = { raw, first, at, dates } is an action of this device: the device's
-- clock and the date it was given when made, the correction behind the date it has
-- now, and every date it ever had.
-- denied[player][mark] = last UTC day it is kept (Denials, below).
-- alone[character] = { since, correction }: since when only this device played it.
-- imported[text] = last UTC day: our actions told by another device of ours.
-- random(n) gives 0 to n - 1.
function Sync.New(world, saved, random)
  local self = setmetatable({
    world = world, saved = saved, random = random,
    others = {}, known = 0,    -- [player] = its clock minus ours, this session
    queue = {}, heard = {}, credit = LINES_A_MINUTE, version = 0, hours = {},
    left = 0, again = 0,       -- digests still to send soon, and those sent so
    early = {}, earlyCount = 0,    -- [text] = action dated ahead of our clock, and how many
    count = { sent = 0, received = 0, ignored = 0 },
  }, Sync)
  self.correction = type(saved.correction) == "number" and saved.correction or 0
  if type(saved.seenAt) ~= "number" then saved.seenAt = nil end
  for _, name in ipairs({ "clock", "broken" }) do
    if type(saved[name]) ~= "number" then saved[name] = nil end
  end
  if type(saved.own) ~= "table" then saved.own = {} end
  for text, made in pairs(saved.own) do
    if type(text) ~= "string" or type(made) ~= "table" or type(made.raw) ~= "number" or type(made.first) ~= "number"
      or type(made.at) ~= "number" or world.from and math.max(made.first, made.raw) < world.from then
      saved.own[text] = nil
    elseif type(made.dates) ~= "table" then
      made.dates = nil
    end
  end
  self:LoadDenials()
  local agreed = saved.agreed
  if type(agreed) ~= "table" or type(agreed.at) ~= "number" or type(agreed.correction) ~= "number"
    or type(agreed.players) ~= "table" then saved.agreed = nil end
  local first                      -- the first day of all: a settlement may open long after it
  for _, town in pairs(world.settlements) do first = math.min(first or town.opening, town.opening) end
  self.opening = first or 0
  self:Use(Ledger.Load(world, saved.ledger))
  return self
end

-- The common time: the device's, corrected by the other players.
function Sync:Clock(epoch)
  return epoch + self.correction
end

-- place: the only one that changed, or nil for all.
function Sync:Changed(place)
  self.digest = nil
  self.version = self.version + 1
  if place then self.versions[place] = self.version else self.versions, self.since = {}, self.version end
end

-- A value that changes with the actions and the old states of a place.
function Sync:Version(place)
  return self.versions[place] or self.since
end

function Sync:Use(ledger)
  self.ledger = ledger
  self.lines, self.states = 0, 0
  self.unread = true           -- its actions in our name are to be judged again
  if ledger then
    ledger.denied = self.saved.denied
    self.saved.ledger = Ledger.Save(ledger)
    for _ in pairs(self.saved.ledger.lines) do self.lines = self.lines + 1 end
    for _ in pairs(self.saved.ledger.states) do self.states = self.states + 1 end
  end
  self:Changed()
end

local function add(self, line, now)
  local accepted, detail = Ledger.Add(self.ledger, self.world, line, now)
  if not accepted then return false, detail end
  self.saved.ledger.lines[line.text] = true
  for _, text in ipairs(detail or {}) do self.saved.ledger.lines[text] = nil end
  self.lines = self.lines + 1 - (detail and #detail or 0)
  self:Changed(line.place)
  return true
end

-- Another ledger, plus the actions of ours that are still recent enough.
local function replace(self, ledger, now)
  local own = self.ledger
  ledger.denied = self.saved.denied
  Ledger.Move(ledger, self.world, now)
  self:Use(ledger)
  for _, entry in pairs(own.places) do
    for text in pairs(entry.lines) do add(self, Ledger.Read(text), now) end
  end
end

-- The date of the device was changed: what it said before is no guide any more. An
-- action keeps its date, or takes this one when that is not possible.
local function restart(self, now)
  local list = {}
  for text in pairs(self.saved.own) do list[#list + 1] = Ledger.Read(text) end
  table.sort(list, function(a, b)
    if a.stamp ~= b.stamp then return a.stamp > b.stamp end
    return Ledger.Less(b.text or Ledger.Text(b), a.text or Ledger.Text(a))
  end)
  local late, before = 0, Ledger.FirstDay(now) * DAY
  for _, line in ipairs(list) do
    local made = self.saved.own[Ledger.Text(line)]
    -- Out of the week although it was just made: that date was false.
    local young = line.stamp < before and self.saved.broken - made.raw < 6 * DAY
    if line.stamp > now + EARLY or young then
      made.raw, made.at = now - late - self.correction, nil
      late = late + 1
    else
      made.first, made.raw, made.at = line.stamp, line.stamp - self.correction, self.correction
    end
  end
end

-- Gives each action of this device the date that suits the clock as it is known now:
-- the first one it had as soon as that is right again, so that it is the very line
-- the others may know and never counts twice.
local function settle(self, now, epoch)
  local saved, list, moved = self.saved, {}, false
  local from, to, correction, late = Ledger.FirstDay(now) * DAY, now + EARLY, self.correction, 0
  for text, made in pairs(saved.own) do
    if epoch - made.raw > OWN_DAYS * DAY then
      saved.own[text] = nil
    else
      list[#list + 1] = Ledger.Read(text)
      if list[#list] then list[#list].text = text else saved.own[text] = nil end
    end
  end
  table.sort(list, function(a, b)       -- the last first, to date back from now
    if a.stamp ~= b.stamp then return a.stamp > b.stamp end
    return Ledger.Less(b.text, a.text)
  end)
  for _, line in ipairs(list) do
    local made, stamp, text = saved.own[line.text], line.stamp, line.text
    if made.jump and math.abs(correction) <= DAY then made.raw, made.jump = made.first - correction, nil end
    local first, raw = made.first, made.raw + correction
    if not made.at then
      made.first, stamp, made.at = raw, raw, correction
    elseif stamp ~= first and first <= to
      and math.abs(correction - (first - made.raw)) < math.abs(correction - made.at) then
      stamp, made.at = first, first - made.raw
    elseif stamp > now + SMALL or stamp < from and raw >= from and math.abs(raw - stamp) > DAY then
      if raw > to then               -- the device was a few hours ahead
        raw, late = now - late, late + 1
        made.raw, made.first = raw - correction, raw
      elseif raw < from then        -- or it jumped since: still bought
        raw, late = now - late, late + 1
      end
      stamp, made.at = raw, correction
    end
    if stamp ~= first then          -- a ledger taken back may hold the first one
      local old = Ledger.Read(text)
      old.stamp = first
      old.text = Ledger.Text(old)
      if saved.ledger.lines[old.text] then
        Ledger.Remove(self.ledger, old)
        saved.ledger.lines[old.text], moved = nil, true
      end
    end
    if stamp ~= line.stamp then
      moved = true
      self:Dated(made, stamp)
      Ledger.Remove(self.ledger, line)
      saved.ledger.lines[text], saved.own[text] = nil, nil
      line.stamp = stamp
      line.text = Ledger.Text(line)
      saved.own[line.text] = made
      local ahead = saved.ahead
      if ahead and type(ahead.lines) == "table" then
        ahead.lines[text] = nil
        if stamp == first then ahead.lines[line.text] = true end
      end
      for _, entry in ipairs(self.queue) do
        if entry.kind == "L" and entry.text == code(text) then entry.text = code(line.text) end
      end
    end
  end
  if moved then
    self:Use(self.ledger)
    -- Answers made ready with the dates of before.
    for index = #self.queue, 1, -1 do
      if self.queue[index].kind ~= "L" then table.remove(self.queue, index) end
    end
  end
  for _, line in ipairs(list) do add(self, Ledger.Read(line.text), now) end
end

-- The old states and actions of another ledger, all of them or those of an
-- author, once brought to our day. Returns true when something was new.
local function absorb(self, other, now, author)
  other.denied = self.saved.denied
  if other.day < self.ledger.day then Ledger.Move(other, self.world, now) end
  local new = false
  if other.day == self.ledger.day then
    for _, item in ipairs(Ledger.Entities(other)) do
      if not author or item.key and item.entity.author == author then
        new = Ledger.Merge(self.ledger, other.day, item.place, item.key, item.entity) or new
      end
    end
  end
  for _, entry in pairs(other.places) do
    for text, line in pairs(entry.lines) do
      if (not author or line.author == author or line.owner == author) and add(self, Ledger.Read(text), now) then new = true end
    end
  end
  if new then self:Use(self.ledger) end
  return new
end

-- What another device of the character kept of its own part (rules/cloud.lua):
-- old states and actions, checked like any saved ledger. Its states are first
-- brought to our day. denied: what it found false (Denials). Returns true when
-- something was new.
function Sync:Import(author, day, states, lines, epoch, denied)
  if not self.ledger then return false end
  local now = self:Clock(epoch)
  local texts, keep = {}, Money.Day(now) + DAYS
  for _, text in ipairs(lines) do
    texts[text] = true
    local line = Ledger.Read(text)
    if line and line.author == author then self.saved.imported[text] = keep end
  end
  local new = self:Believe(author, denied or {}, Money.Day(now))
  local other = Ledger.Load(self.world, { day = day, states = states, lines = texts })
  return other ~= nil and absorb(self, other, now, author) or new
end

local function save(self, epoch)
  local kept = Ledger.Save(self.ledger)
  kept.at = epoch
  return kept
end

-- The date of a device can be wrong, and so can that of the others. A jump of more
-- than a day may be an absence or a wrong date, and it absorbs actions for good:
-- the ledger from before is kept until the device and two players agree on the
-- date, and comes back if the date does. After a week it would lose what was done
-- since, and is dropped; after three when the date came from other players, who may
-- all have lied: our own actions are kept that long (settle).
function Sync:Follow(epoch)
  local saved, sure = self.saved, self.known >= C.minimumOthers
  -- As long as the date does not jump, what was known of it stays true.
  local agreed, last = saved.agreed, saved.clock or epoch
  local steady = agreed ~= nil and math.abs(epoch - agreed.at) <= DAY
  if steady then
    agreed.at = epoch
    if not sure and math.abs(self.correction) > DAY then
      self.correction, saved.correction = agreed.correction, agreed.correction
    end
  end
  local now = self:Clock(epoch)
  local first = Ledger.FirstDay(now)
  local far = math.abs(self.correction) > DAY
  if not self.ledger then self:Use(Ledger.New(now)) end
  if epoch < last - DAY then saved.broken = last end
  -- Dates from before and after it cannot be compared.
  if epoch < last - SMALL then saved.alone = {} end
  if epoch > last + DAY then
    -- As far as others said it was late: an absence, or its owner put it right. The
    -- next correction tells (settle).
    for _, made in pairs(saved.own) do
      local late = made.first - made.raw
      if late > DAY and epoch - last >= late - DAY then made.jump = true end
    end
  end
  saved.clock = epoch
  local kept, ahead = saved.backup, saved.ahead
  if type(ahead) ~= "table" or type(ahead.day) ~= "number" then saved.ahead = nil end
  if type(kept) == "table" and sure and far then kept.told = true end
  if kept and (type(kept) ~= "table" or type(kept.at) == "number" and epoch - kept.at > (kept.told and OWN_DAYS or 7) * DAY) then saved.backup = nil end
  if saved.backup and first < self.ledger.day and (first < self.ledger.day - 1 or (saved.seenAt or now) - now > DAY / 2) then
    local old = Ledger.Load(self.world, saved.backup)
    saved.backup = nil
    if old then replace(self, old, now) end
    saved.seenAt, self.settled = now, nil
  elseif sure or steady and not far then
    if sure and not far then saved.backup = nil end
    -- A ledger of the future accepts no action of today: start again from what the
    -- others know, and take ours back if that date was right. As soon as two days
    -- ahead when there is nothing old to miss: one day passes by itself.
    if self.ledger.day > Money.Day(now) or self.ledger.day > first + 1 and self.states == 0 then
      saved.ahead = saved.ahead or save(self, epoch)
      replace(self, Ledger.New(now), now)
      self.settled = nil
    end
  end
  local jump = saved.seenAt and now - saved.seenAt > DAY
  if first > self.ledger.day and (sure and far and not saved.backup or not sure and jump) then
    saved.backup = save(self, epoch)
  end
  if sure or steady and not far then saved.seenAt = now end
  self.back = saved.seenAt ~= nil and saved.seenAt - now > DAY
  if not self.back then
    saved.seenAt = math.max(now, saved.seenAt or now)
    if saved.broken then
      restart(self, now)
      saved.broken, self.settled = nil, nil
    end
    if self.settled ~= self.correction then
      settle(self, now, epoch)
      self.settled = self.correction
    end
  end
  if saved.ahead and first >= saved.ahead.day then
    local other = Ledger.Load(self.world, saved.ahead)
    saved.ahead = nil
    if other then
      Ledger.Move(self.ledger, self.world, now)
      self:Use(self.ledger)
      absorb(self, other, now)
    end
  end
  local day = self.ledger.day
  Ledger.Move(self.ledger, self.world, now)
  if self.ledger.day ~= day then self:Use(self.ledger) end
end

-- What the clocks heard this session say of ours.
local function compare(self, epoch)
  local saved = self.saved
  if self.known >= C.minimumOthers then
    local correction, void = Clock.Checked(self.others, saved.agreed, epoch)
    local changed = correction ~= self.correction
    self.correction, saved.correction = correction, correction
    if void then saved.agreed = nil end
    -- Before answering anyone: with the dates that are right now.
    if changed then self:Follow(epoch) end
    local near = {}
    for name, difference in pairs(self.others) do
      if math.abs(difference) <= DAY then near[#near + 1] = name end
    end
    if math.abs(correction) <= DAY and #near >= C.minimumOthers then
      local agreed, count = saved.agreed or { players = {} }, 0
      saved.agreed, agreed.at, agreed.correction = agreed, epoch, correction
      for _ in pairs(agreed.players) do count = count + 1 end
      table.sort(near, Ledger.Less)
      for _, name in ipairs(near) do
        if not agreed.players[name] and count < C.rememberedOthers then agreed.players[name], count = true, count + 1 end
      end
    end
  end
end

-- The hour at which to look at a place: now, or the hour of its last action when
-- that one is a little ahead. Otherwise goods just taken would still be shown, and
-- could be taken twice, until the clock reaches that hour.
function Sync:Hour(place, epoch)
  local version, known = self:Version(place), self.hours[place]
  if not known or known.version ~= version then
    known = { version = version, hour = 0 }
    self.hours[place] = known
    local entry = self.ledger.places[place]
    for _, line in pairs(entry and entry.lines or {}) do known.hour = math.max(known.hour, line.hour) end
  end
  return math.max(floor(self:Clock(epoch) / 3600), known.hour)
end

-- A full ledger refuses the lines of the others until old ones leave. It then
-- opens no comparison: it would ask for the same lines again and again. It still
-- answers the others, who may lack what it knows.
function Sync:Full()
  return self.lines >= Sync.MAX_LINES
end

-- Acting --------------------------------------------------------------------------

-- An action of the local player, before anything is paid. Returns true when it is
-- recorded, or false and why: "clock" (the date of the device went back),
-- "full" (too many today in this place), "old", "early" or "invalid".
function Sync:Act(line, epoch, time)
  if not self.ledger or self.back then return false, "clock" end
  local now = self:Clock(epoch)
  -- Always after the author's last action there. In the same second, or when the
  -- clock was just corrected, a deposit could otherwise come before the purchase
  -- of the forge it goes to, and count for nothing. After the owner's too: a clock a
  -- little late would date a purchase before the price it pays was published.
  line.stamp = now
  for _, other in pairs(self.ledger.places[line.place] and self.ledger.places[line.place].lines or {}) do
    if (other.author == line.author or other.author == line.owner) and other.stamp >= line.stamp then line.stamp = other.stamp + 1 end
  end
  local accepted, reason = Ledger.Check(self.ledger, self.world, line, now)
  if not accepted then return false, reason end
  -- What everyone will read must be what we record.
  line = Ledger.Read(Ledger.Text(line))
  local text = line and code(Ledger.Text(line))
  -- A line the channel can never take would keep all the others waiting.
  if not text or #text > MAX_BYTES then return false, "invalid" end
  add(self, line, now)
  self.saved.own[Ledger.Text(line)] = { raw = line.stamp - self.correction, first = line.stamp, at = self.correction,
    dates = { line.stamp } }
  self.bodies = nil
  table.insert(self.queue, 1, { kind = "L", text = text, at = time })
  return true
end

-- Denials -------------------------------------------------------------------------

-- Any player may tell an action of another, so a false one can be made in its name.
-- The addon of that player knows what it did (saved.own): it denies the false ones
-- to all, and they no longer count (Ledger.Denied). Only the player itself is
-- believed, never another who repeats it, so it tells those it meets again.
--
-- An action it does not know may come from another device of the player. It is
-- false only when this device alone played the character since then, which the
-- caller finds with the play time kept by the server (Sync:Alone).

local function mark(text)
  return type(text) == "string" and #text <= 13 and string.find(text, "^[0-9a-z]*%.[0-9a-z]*$") ~= nil
end

function Sync:LoadDenials()
  local saved = self.saved
  for _, name in ipairs({ "denied", "alone", "imported" }) do
    if type(saved[name]) ~= "table" then saved[name] = {} end
  end
  self.marks, self.denials = {}, 0      -- [player] = how many, and all of them
  for player, marks in pairs(saved.denied) do
    local count = 0
    for text, day in pairs(type(marks) == "table" and marks or {}) do
      if mark(text) and type(day) == "number" and count < MAX_MARKS and self.denials < MAX_DENIED then
        count, self.denials = count + 1, self.denials + 1
      else
        marks[text] = nil
      end
    end
    if type(player) == "string" and count > 0 then self.marks[player] = count else saved.denied[player] = nil end
  end
  for player, alone in pairs(saved.alone) do
    if type(alone) ~= "table" or type(alone.since) ~= "number" or type(alone.correction) ~= "number" then
      saved.alone[player] = nil
    end
  end
  for text, day in pairs(saved.imported) do
    if type(text) ~= "string" or type(day) ~= "number" then saved.imported[text] = nil end
  end
end

-- One more action denied by that player. Returns true when it is new.
local function deny(self, player, text, day)
  local marks = self.saved.denied[player]
  if marks and marks[text] then
    marks[text] = math.max(marks[text], day)
    return false
  end
  if (self.marks[player] or 0) >= MAX_MARKS or self.denials >= MAX_DENIED then return false end
  if not marks then
    marks = {}
    self.saved.denied[player] = marks
  end
  marks[text] = day
  self.marks[player], self.denials = (self.marks[player] or 0) + 1, self.denials + 1
  return true
end

-- Those too old to be about any action still kept.
local function expire(self, day)
  local saved = self.saved
  for player, marks in pairs(saved.denied) do
    for text, last in pairs(marks) do
      if last < day then
        marks[text] = nil
        self.marks[player], self.denials = self.marks[player] - 1, self.denials - 1
      end
    end
    if not next(marks) then saved.denied[player], self.marks[player] = nil, nil end
  end
  for text, last in pairs(saved.imported) do
    if last < day then saved.imported[text] = nil end
  end
end

-- One of our actions gets another date. With too many, any date is taken for ours.
function Sync:Dated(made, stamp)
  self.bodies = nil
  if not made.dates then return end
  for _, date in ipairs(made.dates) do if date == stamp then return end end
  if #made.dates < MOST_DATES then made.dates[#made.dates + 1] = stamp else made.dates = nil end
end

local function body(text)
  return (string.gsub(text, "^(%u,[^,]*,)%d+", "%1"))
end

-- Whether this device made that action, at any date it ever gave it: the others may
-- still hold one of those. Saved before the dates were, it may be at any.
local function made(self, line)
  if self.saved.own[line.text] then return true end
  if not self.bodies then
    self.bodies = {}
    for text, own in pairs(self.saved.own) do
      local key = body(text)
      self.bodies[key] = self.bodies[key] or {}
      table.insert(self.bodies[key], own)
    end
  end
  for _, own in ipairs(self.bodies[body(line.text)] or {}) do
    if not own.dates or own.first == line.stamp then return true end
    for _, date in ipairs(own.dates) do if date == line.stamp then return true end end
  end
  return false
end

-- Since when only this device played the character, or nil when that cannot be
-- used now. A clock corrected by hours makes the dates of before unlike those after.
local function since(self, now)
  if not self.me or self.back or not self:Believed() then return nil end
  local alone = self.saved.alone[self.me]
  if not alone or math.abs(alone.correction - self.correction) > SMALL then
    -- After those already here, which a clock put back would date in the future.
    alone = { since = now, correction = self.correction }
    for _, entry in pairs(self.ledger.places) do
      for _, line in pairs(entry.lines) do
        if line.author == self.me then alone.since = math.max(alone.since, line.stamp) end
      end
    end
    self.saved.alone[self.me] = alone
  end
  return alone.since + SMALL
end

local function judge(self, line, from)
  if line.author ~= self.me or not Ledger.Takes(line) or line.stamp < from
    or made(self, line) or self.saved.imported[line.text] then return end
  if deny(self, self.me, Ledger.Mark(line.text), Money.Day(line.stamp) + DAYS) then
    self.untold = true
    self:Changed(line.place)
  end
end

-- What another device of the player denies is false here too, but never an action
-- this one made: the other could not know it. Returns true when something was new.
function Sync:Believe(player, denied, today)
  if not denied[1] then return false end
  local own, new = {}, false
  for text, action in pairs(self.saved.own) do
    own[Ledger.Mark(text)] = true
    local line = Ledger.Read(text)
    for _, date in ipairs(line and action.dates or {}) do
      line.stamp = date
      own[Ledger.Mark(Ledger.Text(line))] = true
    end
  end
  for _, entry in ipairs(denied) do
    if mark(entry.mark) and entry.day >= today and not own[entry.mark] then
      new = deny(self, player, entry.mark, math.min(entry.day, today + DAYS)) or new
    end
  end
  if new then self:Changed() end
  return new
end

-- me is the character playing. alone: it was played nowhere else since this device
-- last played it. To call once after each login.
function Sync:Alone(me, alone, epoch)
  self.me, self.unread = me, true
  if not alone then self.saved.alone[me] = nil end
  since(self, self:Clock(epoch))
  self.untold = self.saved.denied[me] ~= nil
end

-- What we deny: when it is new, for a player just met, and again now and then since
-- any line may be lost. Nothing at all as long as we deny nothing.
local function tellDenied(self, time)
  local marks = self.me and self.saved.denied[self.me]
  if not marks then return end
  local wait = (self.untold or self.met) and HEARD_SECONDS + ANSWER_SECONDS or DIGEST_SECONDS
  if self.deniedAt and time - self.deniedAt < wait then return end
  self.untold, self.met, self.deniedAt = nil, nil, time
  local list, text = {}, nil
  for name in pairs(marks) do list[#list + 1] = name end
  table.sort(list, Ledger.Less)
  for _, name in ipairs(list) do
    if text and #text + 1 + #name <= MAX_BYTES then
      text = text .. "," .. name
    else
      if text then self:Answer("X", text, time) end
      text = name
    end
  end
  self:Answer("X", text, time)
end

local function reviewDenials(self, time, now)
  local day = Money.Day(now)
  if self.expired ~= day and not self.back then
    if self.expired then self.unread = true end
    self.expired = day
    expire(self, day)
  end
  local from = self.unread and since(self, now)
  if from then
    self.unread = false
    local list = {}
    for _, entry in pairs(self.ledger.places) do
      for _, line in pairs(entry.lines) do if line.author == self.me then list[#list + 1] = line end end
    end
    for _, line in ipairs(list) do judge(self, line, from) end
  end
  tellDenied(self, time)
end

-- Answers -------------------------------------------------------------------------

function Sync:Answer(kind, text, time)
  local name = kind .. text
  if #text > MAX_BYTES or #self.queue >= MAX_QUEUE then return end
  if self.heard[name] and time - self.heard[name] < HEARD_SECONDS then return end
  for _, entry in ipairs(self.queue) do if entry.kind == kind and entry.text == text then return end end
  self.queue[#self.queue + 1] = { kind = kind, text = text, at = time + self.random(ANSWER_SECONDS + 1) }
end

-- After a difference with someone, digests follow sooner until the ledgers agree:
-- any line of the exchange may be lost, and nobody would know. While new things
-- keep coming, the next one waits for the end.
function Sync:Soon(time, coming)
  if not self.digestAt or self:Full() then return end
  if self.version ~= self.toldVersion then self.again = 0 end
  if self.again >= MOST_AGAIN then return end
  local at = time + AGAIN_SECONDS + self.random(AGAIN_SECONDS + 1)
  if not (coming and self.left > 0) then at = math.min(at, self.digestAt) end
  self.left, self.digestAt = AGAIN, at
end

-- Our digest in a moment: it asks for all we lack, and gives our clock.
function Sync:Tell(time)
  if not self.digestAt or self:Full() or self.toldAt and time - self.toldAt < HEARD_SECONDS then return end
  self.digestAt = math.min(self.digestAt, time + self.random(ANSWER_SECONDS + 1))
end

-- Back in the channel: the lines said meanwhile are lost, so digests start again as
-- after the login. Those heard before say nothing of now. Nothing to do when ours
-- never left: it leaves at once.
function Sync:Back(time)
  if not self.toldAt then return end
  for name in pairs(self.heard) do if string.sub(name, 1, 1) == "D" then self.heard[name] = nil end end
  self.told, self.digestAt = false, math.min(self.digestAt, time + self.random(ANSWER_SECONDS + 1))
end

function Sync:Digest()
  if not self.digest then self.digest = Ledger.Digest(self.ledger) end
  return self.digest
end

local function digestText(digest)
  local parts = { digest.day, short(digest.base) }
  for offset = 0, DAYS do parts[#parts + 1] = short(digest[offset]) end
  return concat(parts, ",")
end

-- A short code of all we hold: the same for two players who know the same.
function Sync:Fingerprint()
  return self.ledger and short(Ledger.Hash(digestText(self:Digest()))) or ""
end

local function hoursText(self, day)
  local hours, parts = Ledger.Hours(self.ledger, day), { day }
  for hour = 0, 23 do parts[#parts + 1] = short(hours[hour]) end
  return concat(parts, ",")
end

-- One waiting for each day: it is written again when it leaves (Tick), since an old one
-- would ask for what came meanwhile.
local function answerHours(self, day, time)
  for _, entry in ipairs(self.queue) do if entry.kind == "H" and entry.day == day then return end end
  local before = #self.queue
  self:Answer("H", hoursText(self, day), time)
  if #self.queue > before then self.queue[#self.queue].day = day end
end

-- The actions of an R line, as written.
local function actions(text) return string.gmatch(text, "[^;]+") end

-- The same, "~" standing for a field like that of the action before. Taking an action out
-- never makes the line longer.
local function squeeze(text)
  local parts, previous = {}, {}
  for line in actions(text) do
    local fields, written = split(line, ","), {}
    for index, field in ipairs(fields) do written[index] = #field > 1 and field == previous[index] and "~" or field end
    parts[#parts + 1], previous = concat(written, ","), fields
  end
  return concat(parts, ";")
end

-- These actions were just told, by us or by another: nobody needs them again for a
-- while, and they leave the answers still waiting.
local function told(self, text, time)
  local given = {}
  for line in actions(text) do given[line], self.heard["A" .. line] = true, time end
  for index = #self.queue, 1, -1 do
    local entry = self.queue[index]
    if entry.kind == "R" then
      local left, all = {}, 0
      for line in actions(entry.text) do
        all = all + 1
        if not given[line] then left[#left + 1] = line end
      end
      if #left == 0 then table.remove(self.queue, index)
      elseif #left < all then entry.text = concat(left, ";") end
    end
  end
end

local function hourOf(line)
  return floor((tonumber((string.match(line, "^%u,[^,]*,(%d+)"))) or 0) / 3600)
end

-- The actions of these hours and those already in texts, as many as fit in each line,
-- without those just told or already waiting. Hour by hour, so that an hour is whole as
-- soon as possible: one that is not has to be told again from its start.
-- begun: the other knows a part of these hours. One we are still telling explains itself.
local function answerLines(self, hours, texts, time, begun)
  local waiting, telling, left = {}, {}, {}
  for _, entry in ipairs(self.queue) do
    if entry.kind == "R" then for line in actions(entry.text) do waiting[line], telling[hourOf(line)] = true, true end end
  end
  for _, hour in ipairs(hours) do
    for _, text in ipairs(begun and telling[hour] and {} or Ledger.Texts(self.ledger, hour)) do texts[#texts + 1] = code(text) end
  end
  for _, line in ipairs(texts) do
    local at = self.heard["A" .. line]
    if not waiting[line] and not (at and time - at < HEARD_SECONDS) then
      waiting[line], left[#left + 1] = true, { text = line, hour = hourOf(line) }
    end
  end
  table.sort(left, function(a, b)
    if a.hour ~= b.hour then return a.hour < b.hour end
    return Ledger.Less(a.text, b.text)
  end)
  local text
  for _, line in ipairs(left) do
    if text and #text + 1 + #line.text <= MAX_BYTES then
      text = text .. ";" .. line.text
    else
      if text then self:Answer("R", text, time) end
      text = line.text
    end
  end
  if text then self:Answer("R", text, time) end
end

-- In a list, "TOWN/" for a settlement and "TOWN/1k2j3h" for a business: a name
-- in foreign letters would fill the line.
local function listed(item)
  return item.place .. "/" .. (item.key and short(Ledger.Hash(item.key)) or "")
end

local function listable(name)
  return string.find(name, "^%w+/[0-9a-z]*$") ~= nil
end

-- Old states listed after first and up to last, "~" being after all.
local function range(self, first, last)
  local all, list = Ledger.Entities(self.ledger), {}
  if self.listed ~= all then
    self.listed, self.names = all, {}
    for index, item in ipairs(all) do
      item.code = listed(item)
      self.names[index] = item
    end
    table.sort(self.names, function(a, b) return Ledger.Less(a.code, b.code) end)
  end
  for _, item in ipairs(self.names) do
    if Ledger.Less(first, item.code) and not Ledger.Less(last, item.code) then list[#list + 1] = item end
  end
  return list
end

-- Each line says which range it covers, so it can be read without the others.
local function answerNames(self, first, last, time)
  local start, text = first, ""
  local previous = first
  for _, item in ipairs(range(self, first, last)) do
    local part = ";" .. item.code .. "=" .. short(item.hash)
    if text ~= "" and 14 + #start + #item.code + #text + #part > MAX_BYTES then
      self:Answer("C", self.ledger.day .. ";" .. start .. ";" .. previous .. text, time)
      start, text = previous, ""
    end
    text, previous = text .. part, item.code
  end
  self:Answer("C", self.ledger.day .. ";" .. start .. ";" .. last .. text, time)
end

-- The name already gives the type and the owner of a business.
local function answerStates(self, items, time)
  for _, item in ipairs(items) do
    local text = Ledger.Describe(item.entity)
    if item.key then
      text = code(string.sub(text, #(item.entity.tag or item.entity.kind) + #item.entity.author + 3))
    end
    self:Answer("B", self.ledger.day .. ";" .. code(item.name) .. ";" .. text, time)
  end
end

-- Receiving -----------------------------------------------------------------------

local receive = {}

-- An action of another, once it is understood.
local function enter(self, line, now)
  local accepted, reason = add(self, line, now)
  if accepted and line.author == self.me and not self.unread then
    local from = since(self, now)
    if from then judge(self, line, from) else self.unread = true end
  end
  return accepted, reason
end

-- Two clocks a few minutes wrong, one each way, are left as they are, but an action of
-- the first is too early for the second. It waits here: refused, it would be asked for
-- and told again until then.
local function admit(self, now)
  if self.earlyCount == 0 then return end
  for text, line in pairs(self.early) do
    if line.stamp <= now + EARLY or line.stamp > now + 2 * EARLY then
      self.early[text], self.earlyCount = nil, self.earlyCount - 1
      if self.lines < Sync.MAX_LINES then enter(self, line, now) end
    end
  end
end

local function learn(self, text, sender, epoch)
  local plain = decode(text)
  local line = plain and Ledger.Read(plain)
  if not line or sender and line.author ~= sender or self.lines >= Sync.MAX_LINES + (sender and MAX_LIVE or 0) then return false end
  local now = self:Clock(epoch)
  local accepted, reason = enter(self, line, now)
  if reason == "early" and line.stamp <= now + 2 * EARLY and not self.early[plain] and self.earlyCount < MAX_EARLY then
    self.early[plain], self.earlyCount = line, self.earlyCount + 1
  end
  return accepted or reason ~= "invalid", accepted
end

function receive:L(text, sender, time, epoch)
  return (learn(self, text, sender, epoch))
end

function receive:R(text, sender, time, epoch)
  local fine, new, previous, whole = true, false, {}, {}
  for index, part in ipairs(split(text, ";")) do
    local fields = split(part, ",")
    for place, field in ipairs(fields) do
      if field == "~" then fields[place] = previous[place] or "~" end
    end
    whole[index] = concat(fields, ",")
    local understood, learned = learn(self, whole[index], nil, epoch)
    fine, new, previous = understood and fine, learned or new, fields
  end
  if fine then told(self, concat(whole, ";"), time) end
  if new then self:Soon(time, true) end
  return fine
end

-- Only a player can deny its own actions: the sender is given by the server.
function receive:X(text, sender, time, epoch)
  local names, fresh, day = split(text, ","), {}, Money.Day(self:Clock(epoch)) + DAYS
  for _, name in ipairs(names) do if not mark(name) then return false end end
  if sender == self.me then return true end
  for _, name in ipairs(names) do if deny(self, sender, name, day) then fresh[name] = true end end
  if not next(fresh) then return true end
  for id, entry in pairs(self.ledger.places) do
    for _, line in pairs(entry.lines) do
      if line.author == sender and Ledger.Denied(self.ledger, line) and fresh[line.mark] then
        self:Changed(id)
        break
      end
    end
  end
  return true
end

function receive:D(text, sender, time, epoch)
  local parts = split(text, ",")
  local clock, day = whole(parts[1]), whole(parts[2])
  if #parts ~= 4 + DAYS or not clock or not day then return false end
  local digest = { day = day, base = long(parts[3]) }
  for offset = 0, DAYS do
    digest[offset] = long(parts[4 + offset])
    if not digest[offset] then return false end
  end
  if not digest.base then return false end
  -- A clock more than a year ahead is wrong, and following it would freeze the
  -- game: every hour is computed. Unless ours is from before the first day.
  local possible = clock - epoch <= YEAR or epoch < self.opening * DAY
  local new = not self.others[sender]
  if possible and (not new or self.known < MAX_PLAYERS) then
    if new then self.known, self.met = self.known + 1, true end
    self.others[sender] = clock - epoch
  end
  compare(self, epoch)
  -- A player just heard for the first time, or whose clock or day is unlike ours,
  -- needs as many clocks as it takes to correct one. Those who speak first are enough.
  local other = math.abs(clock - self:Clock(epoch)) > C.toleranceSeconds or day ~= Ledger.FirstDay(clock)
  if new or other and not (self.toldAt and time - self.toldAt <= 2 * AGAIN_SECONDS) then
    self.clocks = C.minimumOthers
    self:Tell(time)
  elseif self.clocks then
    self.clocks = self.clocks > 1 and self.clocks - 1 or nil
  end
  self.heard["D" .. digestText(digest)] = time
  local own, whole, texts, lacking = self:Digest(), {}, {}, false
  for offset = 0, DAYS do
    local mine = own[day + offset - own.day]
    if day + offset >= own.day and mine and mine ~= digest[offset] then
      if digest[offset] == 0 then
        for hour = 0, 23 do whole[#whole + 1] = (day + offset) * 24 + hour end
      elseif mine == 0 then
        lacking = true
      else
        -- One or two actions lost, the usual case: told at once.
        local first = (day + offset) * 24
        local missing = Ledger.Missing(self.ledger, first, first + 23, mine, digest[offset])
        if not missing then answerHours(self, day + offset, time) end
        for _, text in ipairs(missing or {}) do texts[#texts + 1] = code(text) end
      end
    end
  end
  answerLines(self, whole, texts, time)
  if #whole > 0 then self:Soon(time) end
  if lacking then
    self:Tell(time)
    self:Soon(time)
  end
  if own.day == day and own.base ~= digest.base then
    local missing = digest.base == 0 and Ledger.Entities(self.ledger) or Ledger.MissingStates(self.ledger, own.base, digest.base)
    if missing then answerStates(self, missing, time) else answerNames(self, "", "~", time) end
    self:Soon(time)
  end
  return true
end

function receive:H(text, sender, time)
  local parts = split(text, ",")
  local day = whole(parts[1])
  if #parts ~= 25 or not day then return false end
  if day < self.ledger.day or day > self.ledger.day + DAYS then return true end
  local hours, own, known, texts, lacking = {}, Ledger.Hours(self.ledger, day), {}, {}, false
  for hour = 0, 23 do
    hours[hour] = long(parts[2 + hour])
    if not hours[hour] then return false end
  end
  for hour = 0, 23 do
    if own[hour] ~= hours[hour] then
      lacking = lacking or hours[hour] ~= 0
      local at = day * 24 + hour
      local missing = own[hour] ~= 0 and Ledger.Missing(self.ledger, at, at, own[hour], hours[hour])
      if own[hour] ~= 0 and not missing then known[#known + 1] = at end
      for _, text in ipairs(missing or {}) do texts[#texts + 1] = code(text) end
    end
  end
  answerLines(self, known, texts, time, true)
  if lacking and not self:Full() then
    answerHours(self, day, time)
    self:Soon(time)
  end
  return true
end

function receive:C(text, sender, time)
  local parts = split(text, ";")
  local day, first, last = whole(parts[1]), parts[2], parts[3]
  -- Written again in our own list: what the channel refuses would hold every answer back.
  if not day or not first or not last or first ~= "" and not listable(first) or last ~= "~" and not listable(last) then return false end
  if day ~= self.ledger.day then return true end
  local list, differs, missing = {}, {}, false
  for index = 4, #parts do
    local _, _, name, value = string.find(parts[index], "^([^=]+)=(.*)$")
    value = value and long(value)
    if not value then return false end
    list[name] = value
  end
  for _, item in ipairs(range(self, first, last)) do
    if list[item.code] ~= item.hash then differs[#differs + 1] = item end
    list[item.code] = nil
  end
  answerStates(self, differs, time)
  -- What we lack: our own list of that range asks for it.
  for name in pairs(list) do
    local id = Ledger.Split(name)
    missing = missing or self.world.settlements[id] ~= nil or self.world.zones[id] ~= nil or id == UH.Trade.RANK
  end
  if missing and self.states < Sync.MAX_STATES then
    answerNames(self, first, last, time)
    self:Soon(time)
  end
  return true
end

-- Returns false when nobody can have that state, or true and "new" or "worse".
local function take(self, day, name, written)
  name, written = decode(name), decode(written)
  local id, key = Ledger.Split(name or "")
  if not id or not written then return false end
  if key then
    local _, _, author, kind = string.find(key, "^(.+),(%a+)$")
    if not author then return false end
    written = kind .. "," .. author .. "," .. written
  end
  local entity = Ledger.ReadState(self.world, day, id, key, written)
  if not entity then return false end
  local new = not self.saved.ledger.states[name]
  if new and self.states >= Sync.MAX_STATES then return true end
  local done, why = Ledger.Merge(self.ledger, day, id, key, entity)
  if not done then return true, why, Ledger.Item(self.ledger, id, key) end
  if new then self.states = self.states + 1 end
  self.saved.ledger.states[name] = written
  self:Changed(id)
  return true, "new"
end

function receive:B(text, sender, time)
  local parts = split(text, ";")
  local day, fine, new, better = whole(parts[1]), true, false, {}
  if not day or #parts < 3 or #parts % 2 == 0 then return false end
  if day ~= self.ledger.day then return true end
  for index = 2, #parts, 2 do
    local understood, result, own = take(self, day, parts[index], parts[index + 1])
    fine, new = understood and fine, new or result == "new"
    if result == "worse" then better[#better + 1] = own end
  end
  answerStates(self, better, time)
  if new then self:Soon(time, true) end
  return fine
end

-- text is what followed the kind; sender is the author written by the server.
-- time only goes forward, epoch is the clock of the device.
function Sync:Receive(kind, text, sender, time, epoch)
  if not self.ledger or not receive[kind] then return end
  self.count.received = self.count.received + 1
  -- An answer another gave is not given twice. A denial is no answer: from another,
  -- the same text denies nothing of ours.
  if kind ~= "X" then
    if kind ~= "D" then self.heard[kind .. text] = time end
    for index = #self.queue, 1, -1 do
      local entry = self.queue[index]
      if entry.kind == kind and entry.text == text then table.remove(self.queue, index) end
    end
  end
  if not receive[kind](self, text, sender, time, epoch) then self.count.ignored = self.count.ignored + 1 end
end

-- Sending -------------------------------------------------------------------------

local function forget(self, time)
  if self.forgetAt and time < self.forgetAt then return end
  self.forgetAt = time + 60
  for name, at in pairs(self.heard) do
    if time - at > (string.sub(name, 1, 1) == "D" and DIGEST_SECONDS or HEARD_SECONDS) then self.heard[name] = nil end
  end
end

-- A correction kept from another day may be wrong: our actions are told only once
-- someone heard now goes along with it, or their false date would spread.
function Sync:Believed()
  if math.abs(self.correction) <= SMALL or self.known >= C.minimumOthers then return true end
  for _, difference in pairs(self.others) do
    if math.abs(difference - self.correction) <= SMALL then return true end
  end
  return false
end

-- About once a second. send(kind, text, done) returns true when the channel took
-- it; done(false) says later that it did not leave after all.
-- One line at a time, so that Warfront's own lines never wait behind ours.
function Sync:Tick(time, epoch, send)
  self:Follow(epoch)
  forget(self, time)
  admit(self, self:Clock(epoch))
  reviewDenials(self, time, self:Clock(epoch))
  self.credit = math.min(LINES_A_MINUTE, self.credit + (time - (self.lastTime or time)) * LINES_A_MINUTE / 60)
  self.lastTime = time
  self.digestAt = self.digestAt or time + FIRST_DIGEST + self.random(FIRST_DIGEST + 1)
  if time >= self.digestAt then
    if self.left > 0 and self.again < MOST_AGAIN then
      self.left, self.again = self.left - 1, self.again + 1
      self.digestAt = time + AGAIN_SECONDS + self.random(AGAIN_SECONDS + 1)
    else
      -- After too many, a whole usual pause before any other soon.
      self.left, self.again = 0, self.again == MOST_AGAIN and MOST_AGAIN + 1 or 0
      self.digestAt = time + (self.told and DIGEST_SECONDS + self.random(DIGEST_SECONDS / 2 + 1) or SECOND_DIGEST)
    end
    self.told, self.toldVersion = true, self.version
    self.telling = not self:Full() and (self.clocks or not self:Believed() or not self.heard["D" .. digestText(self:Digest())])
    self.clocks = nil
  end
  if self.credit < 1 then return end
  for index = #self.queue, 1, -1 do
    local entry = self.queue[index]
    if entry.day and time >= entry.at then
      entry.text = hoursText(self, entry.day)
      local at = self.heard["H" .. entry.text]
      if at and time - at < HEARD_SECONDS then table.remove(self.queue, index) end
    end
  end
  local kind, text, taken
  local believed, ready = self:Believed(), self.queue[1] and {}
  for index, entry in ipairs(self.queue) do
    if time >= entry.at and (believed or entry.kind == "H") then
      ready[#ready + 1] = index
      if entry.kind == "L" then break end
    end
  end
  if ready and ready[1] then
    -- An action first, else the first answer. Several players have the same ones waiting,
    -- and in the same order each would tell the same line at the same moment: any of them.
    taken = ready[#ready]
    if self.queue[taken].kind ~= "L" then taken = ready[self.known > 1 and self.random(#ready) + 1 or 1] end
    kind, text = self.queue[taken].kind, self.queue[taken].text
  end
  -- An action first, then our digest, then the answers.
  if self.telling and kind ~= "L" then
    kind, taken = "D", nil
    local digest = self:Digest()
    if not believed then
      -- Told from the day before: a day unlike our clock asks the others for theirs.
      local shifted = { day = digest.day - 1, base = 0, [0] = 0 }
      for offset = 1, DAYS do shifted[offset] = digest[offset - 1] end
      digest = shifted
    end
    text = string.format("%.0f", epoch) .. "," .. digestText(digest)
  end
  if not kind then
    self.refusedAt = nil
    return
  end
  local entry, done, lost = taken and table.remove(self.queue, taken), nil, false
  if kind == "R" then
    -- The other answers waiting fill the line, first those that followed it.
    local index = taken
    for _ = 1, #self.queue do
      if index > #self.queue then index = 1 end
      local other, left = self.queue[index], nil
      if other.kind == "R" then
        left = {}
        for line in actions(other.text) do
          if not left[1] and #squeeze(text .. ";" .. line) <= MAX_BYTES then text = text .. ";" .. line else left[#left + 1] = line end
        end
        other.text = concat(left, ";")
      end
      if left and not left[1] then table.remove(self.queue, index) else index = index + 1 end
      if left and left[1] then break end
    end
    entry.text = text
  end
  if kind == "L" then
    done = function(left) if not left then table.insert(self.queue, 1, entry) end end
  elseif kind == "D" then
    -- It may be the only one for ten minutes.
    done = function(left) if not left then lost, self.telling = true, true end end
  end
  if send(kind, kind == "R" and squeeze(text) or text, done) then
    self.credit = self.credit - 1
    self.count.sent = self.count.sent + 1
    self.refusedAt = nil
    if not entry then self.telling, self.toldAt = lost, time end
    -- Our own digest is not one heard: it may be lost, and is told again.
    if kind ~= "D" then self.heard[kind .. text] = time end
    if kind == "R" then told(self, text, time) end
  else
    if entry then table.insert(self.queue, math.min(taken, #self.queue + 1), entry) end
    self.refusedAt = self.refusedAt or time
    if time - self.refusedAt > GIVE_UP_SECONDS then
      for index = #self.queue, 1, -1 do
        if self.queue[index].kind ~= "L" then table.remove(self.queue, index) end
      end
    end
  end
end
