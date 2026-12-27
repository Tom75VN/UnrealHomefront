local UH = UnrealHomefront

-- Who is online with the addon, for its page (ui/online.lua), as in Warfront: the members of our
-- channel, which the server lists when asked, and the players heard since. Asked only while the
-- page is open; nothing is sent to the others or saved for it, and no rule reads it.
local Online = {}
UH.Online = Online

Online.REFRESH = 30        -- seconds between two lists while the page is open
local GAP = 5              -- at least, when the page is closed and opened again
local BATCH = 3            -- the lines of one answer are this close together
local KEPT = 90            -- an older list says nothing of now
local MAX_NAMES = 500

local askedAt, listedAt
local listed, count = {}, 0

-- A name as in the messages, without the marks of the list ("*" owner, "@" moderator), links
-- and colors; nil when it is not one.
local function Clean(text)
  text = string.gsub(text, "|H.-|h", "")
  text = string.gsub(text, "|h", "")
  text = string.gsub(text, "|c%x%x%x%x%x%x%x%x", "")
  text = string.gsub(text, "|r", "")
  text = string.gsub(text, "^[%s%*@#%[%(]+", "")
  text = string.gsub(text, "[%s%]%),%.]+$", "")
  if #text < 2 or #text > 48 or string.find(text, "[%d%c|:]") then return nil end
  return text
end

-- One line of the answer: "Name, *Name, @Name".
function Online.Listed(text, now)
  if type(text) ~= "string" then return end
  if not listedAt or now - listedAt > BATCH then listed, count = {}, 0 end
  listedAt = now
  for part in string.gmatch(text, "[^,]+") do
    local name = Clean(part)
    if name and not listed[name] and count < MAX_NAMES then listed[name], count = true, count + 1 end
  end
end

-- opened: the page was just opened.
function Online.Ask(now, opened)
  if askedAt and now - askedAt < (opened and GAP or Online.REFRESH) then return end
  if UH.AskMembers() then askedAt = now end
end

-- The players in the order of their names, { name, faction, mine }, faction being nil when not
-- known; and whether the server told who is there. Without its list, those heard lately.
function Online.List(now)
  local core = UH.Core()
  local me = core and core.Me()
  if not me or not UH.Connected() then return {}, false end
  local known = listedAt ~= nil and now - listedAt <= KEPT
  local names, list = { [me] = true }, {}
  if known then for name in pairs(listed) do names[name] = true end end
  UH.News.Since(known and listedAt or now - UH.News.RECENT, names)
  for name in pairs(names) do
    local mine = name == me
    list[#list + 1] = { name = name, faction = mine and core.Faction() or UH.Score.Faction(name), mine = mine }
  end
  table.sort(list, function(a, b) return a.name < b.name end)
  return list, known
end

-- For /uh status.
function Online.Status(now)
  return string.format("%d in the last list, %s", count, listedAt and string.format("%d s ago", now - listedAt)
    or askedAt and "asked, no answer" or "never asked")
end
