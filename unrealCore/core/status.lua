local Core = UnrealCore

-- /ucore: what to read in game, in English like the other diagnostics.
local REASONS = {
  outdated = "this Warfront version is not supported",
  loading = "still loading",
  blocked = "Warfront keeps its save closed on this realm",
}

function Core.StatusLines()
  local lines = {}
  local function Line(...) lines[#lines + 1] = string.format(...) end
  Line("version %s, loaded before Warfront: %s, before Homefront: %s", Core.version,
    Core.first.warfront and "yes" or "no", Core.first.homefront and "yes" or "no")
  local backend, reason = Core.Backend()
  if not backend then
    Line("not ready: %s", REASONS[reason])
  else
    local WF = Core.Warfront()
    Line("%s: %s, faction %s, realm %s", WF and "linked to Warfront " .. tostring(WF.version) or "without Warfront",
      tostring(Core.Me()), tostring(Core.Faction()), tostring(Core.Realm()))
    for _, resource in ipairs({ "Gold", "Wood", "Food" }) do
      local amount, cap = Core.Get(resource)
      Line("%s: %s of %s", resource, tostring(amount), tostring(cap))
    end
    local map, x, y = Core.Position()
    if map then Line("position: %s %.1f, %.1f", map, x, y) else Line("position: unknown") end
    local id, kind, gathering = Core.Site()
    Line("gathering place: %s", id and (id .. " " .. kind .. (gathering and ", gathering" or ", not gathering")) or "none")
    local view = Core.Gathering()
    if view then
      Line("%s: %d left of %d, %d gathering%s", view.resource, view.left, view.stock, view.count,
        view.refusal and ", not you: " .. view.refusal or "")
    end
    for _, one in ipairs(Core.Channel.all) do
      local number = one == Core.Channel and backend.Channel() or one ~= Core.Channel and one.Number()
      Line("channel %s: %s", one.NAME, number and "joined" or "not joined")
    end
  end
  if Core.Outdated() then Line("a later Warfront is heard: update unrealCore") end
  local count = Core.messages
  Line("messages: %d sent, %d failed, %d received, %d refused", count.sent, count.failed, count.received, count.refused)
  Line("errors: %d%s", #Core.errors, #Core.errors > 0 and (", last " .. Core.errors[#Core.errors]) or "")
  return lines
end

SLASH_UNREALCORE1 = "/ucore"
SlashCmdList.UNREALCORE = function()
  for _, line in ipairs(Core.StatusLines()) do
    DEFAULT_CHAT_FRAME:AddMessage("|cffffffffUnreal |cfff5ae0aCore|r: " .. (string.gsub(line, "|", "||")))
  end
end
