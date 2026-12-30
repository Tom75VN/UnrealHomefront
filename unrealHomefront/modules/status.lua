local UH = UnrealHomefront

-- /uh opens the window, /uh settings the settings, /uh paste the box for the web page. /uh status: what to read when something is wrong, in
-- English like /ucore.
function UH.StatusLines()
  local lines = {}
  local function Line(...) lines[#lines + 1] = string.format(...) end
  local core, problem = UH.Core()
  if not core then
    Line("not ready: %s", problem and UH.L(problem) or "still loading")
  elseif not UH.Character() then
    Line("not ready: %s", select(2, UH.Saved()) and "this save comes from a newer version" or "still loading")
  else
    for _, resource in ipairs({ "Crowns", "Iron", "Gold", "Wood", "Food", "Supplies" }) do
      local amount, limit = UH.Purse.Get(resource)
      Line("%s: %s%s", resource, tostring(amount), limit and (" of " .. limit) or "")
    end
    Line("capture bonus: %d places in the last campaign, %d CR", UH.Capture.Count())
    local crowns, days = UH.Network.Crowns()
    if crowns then
      local made, gone = crowns.gold + crowns.injection, crowns.tax + crowns.purchases + crowns.upkeep + crowns.gifts
      Line("Crowns made in %.1f days, without captures: %.0f (Gold %.0f, help to settlements %.0f)", days, made, crowns.gold,
        crowns.injection)
      Line("Crowns destroyed: %.0f, %.0f%% (tax %.0f, businesses %.0f, upkeep %.0f, gifts %.0f)", gone, made > 0 and gone * 100 / made or 0,
        crowns.tax, crowns.purchases, crowns.upkeep, crowns.gifts)
    end
    local id, kind = core.Site()
    if kind == "GOLD_MINE" then
      local level, stock, count, mining = UH.Iron.View(id)
      Line("this mine: %d Iron of %d, %d gathering, you: %s", level, stock, count, mining and "yes" or "no")
    else
      Line("not in a mine")
    end
    local place = UH.Market.Here()
    local map, x, y = core.Position()
    if not map then
      map, x, y = core.ContinentPosition()
      map = map and "zone unknown, continent " .. map
    end
    Line("settlement here: %s, of %d for this faction; position: %s", place or "none", #UH.Market.List(),
      map and string.format("%s %.1f %.1f", map, x, y) or "unknown")
    local hunt = UH.Hunt.Current()
    Line("hunting mission: %s; %s finished today", hunt and string.format("%s, %d killed, %d not grey", hunt.place,
      hunt.kills, hunt.paid) or "none", tostring(UH.Hunt.Today()))
    for _, id in ipairs(UH.Market.List()) do
      local tavern = UH.Party.State(id)
      if tavern and (tavern.food > 0 or tavern.left) then
        Line("tavern of %s: %s, %d / %d Food, %d min left", id, tavern.phase, tavern.food, tavern.size, (tavern.left or 0) / 60)
      end
    end
    Line("refugees: %d with the character, %d more to find today", UH.Refugees.Count(), UH.Refugees.Left())
    Line("instance: %s; last kill there: %s", UH.Kills.Instance() or "none", UH.Dungeon.latest or "none")
    local network = UH.Network.Status()
    -- Two players side by side read the same code when they hold the same data.
    Line("shared data: %s, actions: %d, players heard: %d, clock %+d s%s", network.code, network.actions, network.players, network.correction,
      network.back and ", the date of this device went back" or "")
    Line("played elsewhere since the last time: %s; false actions put aside: %d", UH.Played.Status(), network.denied)
    Line("sync between devices: %s", UH.Web.Status())
    Line("players online: %s", UH.Online.Status(GetTime()))
    Line("lines: %d sent, %d received, %d not understood, %d waiting", network.sent, network.received, network.ignored,
      network.waiting)
  end
  Line("version %s, level %d; later one known: %s", UH.version, UH.level, UH.Version.newest or "none")
  Line("errors: %d%s", #UH.errors, #UH.errors > 0 and (", last " .. UH.errors[#UH.errors]) or "")
  return lines
end

local PREFIX = "|cffffffffUnreal |cfff5ae0aHomefront|r"

-- The login line, like the other Unreal addons. The client may log in before
-- ADDON_LOADED: the line waits for both, to be in the language the player chose.
local login, own, told
local function Greet()
  if told or not (login and own) then return end
  told = true
  -- core/start.lua says why it cannot start.
  local _, problem = UH.Core()
  if problem then return end
  DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. " |cffb3b3b3: " .. string.format(UH.L("LOGIN_LINE"), UH.version) .. "|r")
end
UH.On("PLAYER_LOGIN", function()
  login = true
  Greet()
end)
UH.On("ADDON_LOADED", function(name)
  if type(name) ~= "string" or string.lower(name) ~= "unrealhomefront" then return end
  own = true
  Greet()
end)

SLASH_UNREALHOMEFRONT1 = "/uh"
SlashCmdList.UNREALHOMEFRONT = function(text)
  local word = string.lower((string.gsub(text or "", "%s", "")))
  if word == "settings" then
    UH.OpenSettings()
    return
  elseif word == "paste" then
    UH.Window.PasteBox()
    return
  elseif word ~= "status" then
    UH.Window.Toggle()
    return
  end
  for _, line in ipairs(UH.StatusLines()) do
    DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. ": " .. (string.gsub(line, "|", "||")))
  end
end
