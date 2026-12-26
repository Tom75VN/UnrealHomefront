local Core = UnrealCore

-- Messages of the other addons, on the channel each names or else Warfront's:
-- "<prefix>:<body>", such as "UH1:...", where the digit is the addon's own level.
-- Warfront ignores a line that does not start with "WF".
-- Every line goes through one send queue, Warfront's when the player has it: the
-- server mutes a player who sends too fast, whichever addon sent.
local MAX_BYTES = 255
-- Half of Warfront's queue: a full one drops lines, and its captures come first.
local MAX_WAITING = 8
local QUOTA, QUOTA_WINDOW, MAX_SENDERS = 60, 60, 200

Core.messages = { sent = 0, failed = 0, received = 0, refused = 0 }
local count = Core.messages
local handlers, channels = {}, {}
local senders, senderCount = {}, 0

-- handler(body, sender, now), for one prefix: two to four capitals, one level.
-- channel, a name in plain letters: Core joins it and keeps it out of the chat;
-- the prefix is then sent and heard there only. Without it, Warfront's channel.
function Core.Listen(prefix, handler, channel)
  if type(prefix) ~= "string" or not string.find(prefix, "^%u%u%u?%u?%d%d?$") or string.sub(prefix, 1, 2) == "WF" then
    error("invalid prefix " .. tostring(prefix), 2)
  end
  if channel ~= nil and (type(channel) ~= "string" or not string.find(channel, "^%a+$")) then
    error("invalid channel " .. tostring(channel), 2)
  end
  handlers[prefix], channels[prefix] = handler, Core.Channel.Named(channel or Core.Channel.NAME)
end

-- Whether the channel of this prefix is joined now.
function Core.Connected(prefix)
  local own, backend = channels[prefix], Core.Backend()
  if not own or not backend then return false end
  return (own == Core.Channel and backend.Channel or own.Number)() ~= nil
end

-- The player wants to be connected: asks for the channel of this prefix again, even
-- after the joins Core makes by itself. Nothing when it is joined. Warfront joins its own.
function Core.Connect(prefix)
  if channels[prefix] and not Core.Connected(prefix) then channels[prefix].Again() end
end

local function Outside()
  local inside = IsInInstance()
  return not inside or inside == 0
end

-- done(ok, reason) is called once, when the line left or was given up. Returns
-- true when the line was taken, or false and why; done is then not called.
function Core.Send(prefix, body, done)
  if not handlers[prefix] then error("unknown prefix " .. tostring(prefix), 2) end
  return Core.SendLine(prefix .. ":" .. tostring(body), done, channels[prefix])
end

-- A whole line, prefix included; for Core's own files. On Warfront's channel
-- unless another one is given.
function Core.SendLine(line, done, own)
  if #line > MAX_BYTES then return false, "too long" end
  -- The client refuses "|"; other bytes are not measured yet.
  if string.find(line, "[^\32-\126]") or string.find(line, "|", 1, true) then return false, "characters" end
  local backend, reason = Core.Backend()
  if not backend then return false, reason end
  local Number, CanTalk = backend.Channel, backend.CanTalk
  -- Warfront also refuses while its own channel is missing: not our concern here.
  if own and own ~= Core.Channel then Number, CanTalk = own.Number, Core.solo.CanTalk end
  if not CanTalk() then return false, "level or channel" end
  if not Outside() then return false, "instance" end
  -- By its number, as Warfront does: a name may not be delivered.
  local channel = Number()
  if not channel then return false, "channel" end
  if backend.Pending() >= MAX_WAITING then return false, "busy" end
  local taken, immediate = false, nil
  local function Finish(ok, err)
    if ok then count.sent = count.sent + 1 else count.failed = count.failed + 1 end
    if not taken then immediate = { ok, err } return end
    if done then done(ok, err) end
  end
  local accepted, err = backend.Submit({
    fn = SendChatMessage, n = 4, a1 = line, a2 = "CHANNEL", a3 = nil, a4 = channel,
    guard = function() return Outside() and Number() == channel end,
    done = Finish,
  })
  if not accepted then return false, tostring(err) end
  taken = true
  if immediate and done then done(immediate[1], immediate[2]) end
  return true
end

-- One sender may not flood: QUOTA lines a minute, all prefixes together.
local function Allowed(sender, now)
  local entry = senders[sender]
  if entry and now - entry.at < QUOTA_WINDOW then
    entry.lines = entry.lines + 1
    return entry.lines <= QUOTA
  end
  if not entry then
    if senderCount >= MAX_SENDERS then
      for name, other in pairs(senders) do
        if now - other.at >= QUOTA_WINDOW then
          senders[name] = nil
          senderCount = senderCount - 1
        end
      end
      if senderCount >= MAX_SENDERS then return false end
    end
    senderCount = senderCount + 1
  end
  senders[sender] = { at = now, lines = 1 }
  return true
end

-- 1 text, 2 author written by the server, 4 "7. Warfront", 9 "Warfront".
Core.On("CHAT_MSG_CHANNEL", function(text, author, _, numbered, _, _, _, _, name)
  if type(text) ~= "string" then return end
  local _, _, prefix, body = string.find(text, "^(%u+%d+):(.*)$")
  local backend = prefix and Core.Backend()
  local handler = handlers[prefix]
  -- Warfront's own lines, read only when it is not there to do it.
  local level = backend == Core.solo and tonumber(string.match(prefix, "^WF(%d+)$"))
  if level == Core.Rules.level then handler = Core.Gather.OnWarfront
  elseif level and level > Core.Rules.level then handler = Core.Gather.OnNewer end
  if not backend or not handler then return end
  local expected = level and Core.Channel or channels[prefix]
  if not expected.Is(Core.Channel.EventName(numbered, name)) then return end
  local sender = backend.Identity(author)
  if not sender or sender == backend.Me() then return end
  local now = Core.Now()
  -- Warfront's lines have their own allowance.
  if not Allowed(level and "WF " .. sender or sender, now) then
    count.refused = count.refused + 1
    return
  end
  count.received = count.received + 1
  handler(body, sender, now)
end)
