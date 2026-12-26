local Core = UnrealCore

-- The channels Core joins by itself and keeps out of the first chat window: Warfront's
-- for a player without Warfront, and those the other addons name (Core.Listen).
-- All of them share one send queue, which follows Warfront's own pace.
local START_DELAY, CHANNELS_WAIT = 5, 20    -- the client joins its own channels first
local JOIN_GAP, MAX_JOINS = 30, 8           -- a player who keeps leaving is left alone
local MIN_GAP, FLOOD_GAP, FLOOD_BURST = 0.25, 1.1, 5   -- the server mutes faster players
local MAIN_WINDOW = 1
local LIST_GAP = 10                         -- between two looks at the first chat window

local queue, lastSentAt, chain = {}, nil, 0

local EVENTS = {
  CHAT_MSG_CHANNEL = true, CHAT_MSG_CHANNEL_JOIN = true, CHAT_MSG_CHANNEL_LEAVE = true,
  CHAT_MSG_CHANNEL_NOTICE = true, CHAT_MSG_CHANNEL_NOTICE_USER = true, CHAT_MSG_CHANNEL_LIST = true,
}

-- Players coming and going: only of use in a window made for the channel.
local CROWD = { CHAT_MSG_CHANNEL_JOIN = true, CHAT_MSG_CHANNEL_LEAVE = true }

-- arg9 is the bare name, arg4 the numbered one ("7. Warfront").
local function EventName(numbered, bare)
  if type(bare) == "string" and bare ~= "" then return bare end
  return type(numbered) == "string" and string.match(numbered, "^%d+%.%s*(.+)$") or nil
end

local function New(channelName)
  local One = { NAME = channelName }
  local startedAt, nextJoinAt, joins = nil, nil, 0
  local readAt, number, shownNumber, nextLookAt

  function One.Is(name)
    return type(name) == "string" and string.lower(name) == string.lower(channelName)
  end

  -- The number of the joined channel, or nil; read once a second. The client
  -- lists pairs of a number and a name, and also finds one channel by its name:
  -- either is enough not to join it again.
  function One.Number()
    local now = Core.Now()
    if readAt and now >= readAt and now - readAt < 1 then return number end
    readAt, number = now, nil
    if type(GetChannelList) ~= "function" then return nil end
    local list = { GetChannelList() }
    for index = 1, table.maxn(list) - 1 do
      if type(list[index]) == "number" and list[index] > 0 and One.Is(list[index + 1]) then number = list[index] end
    end
    if not number and type(GetChannelName) == "function" then
      local found, name = GetChannelName(channelName)
      if type(found) == "number" and found > 0 and One.Is(name) then number = found end
    end
    return number
  end

  -- Whether the first chat window shows this channel: saved by the client, or on
  -- the window itself.
  local function Listed()
    local lists = { type(ChatFrame1) == "table" and ChatFrame1.channelList or nil }
    if type(GetChatWindowChannels) == "function" then lists[#lists + 1] = { GetChatWindowChannels(MAIN_WINDOW) } end
    for _, list in ipairs(lists) do
      for _, name in pairs(type(list) == "table" and list or {}) do if One.Is(name) then return true end end
    end
    return false
  end

  local function Hide()
    if type(RemoveChatWindowChannel) == "function" then pcall(RemoveChatWindowChannel, MAIN_WINDOW, channelName) end
    local list = type(ChatFrame1) == "table" and ChatFrame1.channelList
    for index = type(list) == "table" and #list or 0, 1, -1 do
      if One.Is(list[index]) then
        table.remove(list, index)
        if type(ChatFrame1.zoneChannelList) == "table" then table.remove(ChatFrame1.zoneChannelList, index) end
      end
    end
  end

  -- True when it has just asked to join.
  function One.Tick(now)
    startedAt = startedAt or now
    local current = One.Number()
    if current then
      -- The client may list it again by itself, some time after the join.
      if current ~= shownNumber or now >= nextLookAt and Listed() then Hide() end
      if current ~= shownNumber or now >= nextLookAt then nextLookAt = now + LIST_GAP end
      shownNumber = current
      return false
    end
    shownNumber = nil
    if joins >= MAX_JOINS or now < (nextJoinAt or startedAt + START_DELAY) or type(JoinChannelByName) ~= "function" then return false end
    if type(GetChannelList) == "function" and GetChannelList() == nil and now - startedAt < CHANNELS_WAIT then return false end
    joins, nextJoinAt, readAt = joins + 1, now + JOIN_GAP, nil
    Hide()
    JoinChannelByName(channelName)
    return true
  end

  -- The player asks: one more join, even after the last one, still JOIN_GAP apart.
  function One.Again() joins = math.min(joins, MAX_JOINS - 1) end

  return One
end

local Channel = New("Warfront")
Core.Channel = Channel
Channel.EventName = EventName
Channel.all = { Channel }

-- The channel of this name, joined from now on.
function Channel.Named(name)
  for _, one in ipairs(Channel.all) do if one.Is(name) then return one end end
  local one = New(name)
  Channel.all[#Channel.all + 1] = one
  return one
end

-- Whether this chat window skips an event of that channel. The first one skips them
-- all, whatever it lists; another one shows the lines when the player adds the channel.
local function Skips(window, one, event)
  local index = type(window) == "table" and type(window.GetID) == "function" and window:GetID()
  if type(index) ~= "number" or index <= MAIN_WINDOW then return true end
  -- "Player X is already on the channel": the client asks for its own saved channels
  -- again at every /reload, and the server answers so each time.
  if event == "CHAT_MSG_CHANNEL_NOTICE_USER" or type(arg1) == "string" and string.find(arg1, "ALREADY_MEMBER", 1, true) then
    return true
  end
  if not CROWD[event] then return false end
  return type(GetChatWindowInfo) ~= "function" or not one.Is((GetChatWindowInfo(index)))
end

-- From the load on: the client may be back in a channel before Core looks at it.
-- Warfront takes care of its own.
local original = ChatFrame_OnEvent
if type(original) == "function" then
  ChatFrame_OnEvent = function(...)
    local name = EVENTS[event] and EventName(arg4, arg9)
    for _, one in ipairs(name and Channel.all or {}) do
      if one.Is(name) and not (one == Channel and type(Warfront) == "table") and Skips(this, one, event) then return end
    end
    return original(...)
  end
end

-- One join at a time. linked: Warfront joins its own channel itself.
function Channel.Follow(now, linked)
  for _, one in ipairs(Channel.all) do
    if not (linked and one == Channel) and one.Tick(now) then return end
  end
end

-- Queue ------------------------------------------------------------------------------

local function Ready(now)
  local gap = lastSentAt and now - lastSentAt or FLOOD_GAP
  return gap >= FLOOD_GAP or gap >= MIN_GAP and chain < FLOOD_BURST
end

local function Dispatch(entry, now)
  local sent, reason = false, "route unavailable"
  if entry.guard() then
    chain = lastSentAt and now - lastSentAt < FLOOD_GAP and chain + 1 or 0
    lastSentAt = now
    sent, reason = pcall(entry.fn, entry.a1, entry.a2, entry.a3, entry.a4)
  end
  entry.done(sent, not sent and tostring(reason) or nil)
end

function Channel.Pending() return #queue end

function Channel.Submit(entry)
  queue[#queue + 1] = entry
  Channel.Pump(Core.Now())
  return true
end

function Channel.Pump(now)
  if queue[1] and Ready(now) then Dispatch(table.remove(queue, 1), now) end
end
