local UH = UnrealHomefront

-- The optional cloud without a companion, as Warfront does it: a web page opens at
-- login and at logout. The link carries this device's report (modules/cloud.lua); at
-- login the player copies the page's text and pastes it here.
--
-- One page for both addons: with Warfront, nothing opens from here. Warfront puts our
-- part in its own link and hands us our part of what is pasted (Warfront.WebSync:Join).
--
-- Link, read as data only (Warfront companions, worker/web/src/core/homefront.ts):
--   HomefrontLink = { v, char, realm, secret, nonce, report = { s, n, d }, n, reason }
-- Paste: UHP1.<base64url of "nonce\n1:NORMAL:Name\ns n d\n...">, taken only with the
-- nonce of the last login link.
-- UnrealHomefrontDB.webSync = { secret, n, nonce, liveAt }. The secret proves to the
-- cloud that this page and the companion of this device belong to one player.
local Web = { ADDRESS = "https://play.warfront.dpdns.org/#uh1." }
UH.Web = Web

local MAP = "1:NORMAL"                      -- the only realm synced
local MAX_LINK, MAX_LINK_PHONE = 16000, 40000   -- the longest measured whole on each
local MAX_PASTE = 200000
local COMPANION_KEPT = 30 * 86400   -- how long its stamp counts
-- The installers, one name for every version: the same as Warfront's (companion_download.lua).
local INSTALLERS = "https://github.com/Tom75VN/UnrealWarfront/releases/latest/download/"
local WINDOWS, ANDROID = "Warfront-Companion-win-x64.msi", "UnrealWarfront-Companion-android.apk"
local SMOOTH, GAP, FRAMES, TIMEOUT = 1, 0.5, 60, 60
local LIVE_EVERY, RELOAD_GAP = 30, 300
local LIVE, LIVE_WAIT = "unrealHomefront_CloudNow", 22   -- see Live
local QUIT = 30                     -- the end of a quit does not open the page again
local MAX_N = 2147483647
local ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"

local floor = math.floor
local DIGITS, VALUES = {}, {}
for index = 1, 64 do
  local digit = string.sub(ALPHABET, index, index)
  DIGITS[index - 1], VALUES[digit] = digit, index - 1
end

local function Encode(text)
  local out = {}
  for index = 1, #text, 3 do
    local a, b, c = string.byte(text, index, index + 2)
    local value = a * 65536 + (b or 0) * 256 + (c or 0)
    out[#out + 1] = DIGITS[floor(value / 262144)] .. DIGITS[floor(value / 4096) % 64]
      .. (b and DIGITS[floor(value / 64) % 64] or "") .. (c and DIGITS[value % 64] or "")
  end
  return table.concat(out)
end

local function Decode(text)
  local out = {}
  for index = 1, #text, 4 do
    local a, b = VALUES[string.sub(text, index, index)], VALUES[string.sub(text, index + 1, index + 1)]
    local c, d = VALUES[string.sub(text, index + 2, index + 2)], VALUES[string.sub(text, index + 3, index + 3)]
    if not a or not b then return nil end
    local value = a * 262144 + b * 4096 + (c or 0) * 64 + (d or 0)
    out[#out + 1] = string.char(floor(value / 65536)) .. (c and string.char(floor(value / 256) % 256) or "")
      .. (d and string.char(value % 256) or "")
  end
  return table.concat(out)
end

-- Random texts. The client has no strong source: frame timings, addresses of new
-- objects, the clocks and the memory count are mixed, so that nobody can guess them.
local pool, fed = { 0, 0, 0, 0, 0, 0, 0, 0 }, 0
local function Feed()
  fed = fed + 1
  local lane = fed % #pool + 1
  local text = tostring({}) .. string.format("%.6f", GetTime()) .. time() .. tostring(collectgarbage("count")) .. fed
  local state = pool[lane]
  for index = 1, #text do state = (state * 69069 + string.byte(text, index) + 1) % 2147483648 end
  pool[lane] = state
end

local function Random(length)
  local out = {}
  for index = 1, length do
    Feed()
    local lane = fed % #pool + 1
    local state = (pool[lane] * 69069 + pool[(lane + 2) % #pool + 1] + index) % 2147483648
    pool[lane] = state
    out[index] = DIGITS[floor(state / 32768) % 64]
  end
  return table.concat(out)
end

local function Secret(value)
  return type(value) == "string" and #value == 32 and not string.find(value, "[^%w%-_]") and value or nil
end

-- given: Warfront's, taken as ours when we have none yet.
local function State(given)
  local save = UH.WebSave()
  if save and not Secret(save.secret) then save.secret = Secret(given) or Random(32) end
  return save
end

local function Phone() return UH.Core() ~= nil and UH.Core().Mobile() and true or false end

local function Me()
  local core = UH.Core()
  if not core or core.Realm() ~= MAP then return nil end
  return core.Me()
end

-- The report without its oldest actions when it must be shorter, or nil.
local function Fitted(report, room)
  local text = report.d
  if #text <= room then return text end
  local cut, from = nil, 1
  while true do
    local at = string.find(text, ";l,", from, true)
    if not at or at - 1 > room then break end
    cut, from = at - 1, at + 1
  end
  return cut and string.sub(text, 1, cut) or nil
end

-- Our part of a link in at most room bytes, or nil. more: what a link of ours alone adds.
local function Part(room, reason, secret, more)
  local me, save = Me(), State(secret)
  if not me or not save or string.find(me, '["\\%c]') then return nil end
  local nonce = reason == "login" and Random(16) or nil
  local head = string.format('HomefrontLink={["v"]=1,["char"]="%s",["realm"]="Emberveil",["secret"]="%s"%s%s', me, save.secret,
    nonce and ',["nonce"]="' .. nonce .. '"' or "", more or "")
  local report = UH.Cloud.Report()
  if report then
    local first = string.format(',["report"]={["s"]="%s",["n"]=%.0f,["d"]="', report.s, report.n)
    local text = Fitted(report, room - #head - #first - 3)
    if text then head = head .. first .. text .. '"}' end
  end
  if #head + 1 > room then return nil end
  if nonce then save.nonce = nonce end
  return head .. "}"
end

local function Link(reason)
  local save = State()
  if not save then return nil end
  local n = math.min(math.max(floor(time()), (tonumber(save.n) or 0) + 1), MAX_N)
  local room = floor(((Phone() and MAX_LINK_PHONE or MAX_LINK) - #Web.ADDRESS) * 3 / 4) - 3
  local part = Part(room, reason, nil, string.format(',["n"]=%.0f,["reason"]="%s"', n, reason))
  if not part then return nil end
  save.n = n
  return Web.ADDRESS .. Encode(part)
end

-- Which way ---------------------------------------------------------------------------

local function Warfronts() return type(Warfront) == "table" end

-- True when the page is ours to open: the choice is then in our settings.
function Web.Ours() return not Warfronts() and type(LaunchURL) == "function" end

local function Stamped(data)
  return type(data) == "table" and data.schema == 1 and type(data.desktop) == "number"
    and time() - data.desktop < COMPANION_KEPT
end

local function Companion() return not Phone() and Stamped(UnrealHomefrontCloud) end

-- "installed", "missing", or nil when none can be offered here: the Android app serves
-- Homefront only beside Warfront. An older one told Warfront alone that it is there, and
-- updates itself. A PC and an emulator share these files: each looks at its own sign.
function Web.CompanionState()
  if type(LaunchURL) ~= "function" then return nil end
  local shared = WarfrontCloud
  if Phone() then
    if not Warfronts() then return nil end
    return type(shared) == "table" and shared.schema == 1 and shared.native == true and "installed" or "missing"
  end
  return (Companion() or Stamped(shared)) and "installed" or "missing"
end

-- Its installer, in the browser of the device.
function Web.GetCompanion() LaunchURL(INSTALLERS .. (Phone() and ANDROID or WINDOWS)) end

-- The choice is for the login only: what was played always leaves at logout.
function Web.AtLogin()
  local preferences = UH.Preferences()
  return not preferences or preferences.webSync ~= false
end
function Web.SetAtLogin(on)
  local preferences = UH.Preferences()
  if not preferences then return end
  if on then preferences.webSync = nil else preferences.webSync = false end
end

local latest = "none"
local function Open(reason)
  if not Web.Ours() or Companion() or not Me() or reason == "login" and not Web.AtLogin() then return false end
  local link = Link(reason)
  if not link then return false end
  latest = reason
  LaunchURL(link)
  return true
end

-- For /uh status.
function Web.Status()
  return Warfronts() and (Web.joined and "with Warfront's" or "Warfront is too old") or Companion() and "companion"
    or not Web.Ours() and "none" or "page, last opened: " .. latest
end

-- Paste -------------------------------------------------------------------------------

-- Takes our part of a pasted text. Returns the rest of the text, then true, or false when
-- it is not for this character or not from its last login; nil without a part of ours.
function Web.Paste(text)
  if type(text) ~= "string" or #text > MAX_PASTE + 400000 then return text end
  local first, last, data = string.find(text, "UHP1%.([%w%-_]+)")
  if not first then return text end
  local rest = string.sub(text, 1, first - 1) .. string.sub(text, last + 1)
  local save, me = UH.WebSave(), Me()
  local plain = #data <= MAX_PASTE and Decode(data)
  if not plain or not save or not me then return rest, false end
  local lines = {}
  for line in string.gmatch(plain, "[^\n]+") do lines[#lines + 1] = line end
  if not save.nonce or lines[1] ~= save.nonce or lines[2] ~= MAP .. ":" .. me then return rest, false end
  local rows = {}
  for index = 3, math.min(#lines, 2 + UH.CloudRules.MAX_STREAMS) do
    local _, _, stream, number, report = string.find(lines[index], "^([%w%-_]+) (%d+) (.+)$")
    if stream then rows[#rows + 1] = { s = stream, n = tonumber(number), d = report } end
  end
  UH.Cloud.Take(rows)
  return rest, true
end

-- The Android app takes Warfront's link and writes what the other devices told while the
-- game goes on. It cannot say when it is done: its load on demand copy is read once,
-- when Warfront reads its own. Later than that, it is there at the next login.
local readAt
local function Live(now)
  if not readAt or now < readAt then return end
  readAt = nil
  if type(LoadAddOn) == "function" and LoadAddOn(LIVE) then UH.Cloud.Again() end
end
UH.EverySecond(Live)

-- With Warfront: its link, its page and its box carry our part.
local function Join()
  local sync = type(Warfront.WebSync) == "table" and Warfront.WebSync
  if Web.joined or not sync or type(sync.Join) ~= "function" then return end
  Web.joined = sync:Join({ Link = function(room, reason, secret)
    local part = Part(room, reason, secret)
    if part and reason == "login" and Phone() then
      readAt = GetTime() + LIVE_WAIT
      UH.Companion.Wait(GetTime())
    end
    return part
  end, Paste = function(text)
    local rest, taken = Web.Paste(text)
    if taken == false then   -- Warfront tells the rest
      UH.Window.Chat(UH.L("SYNC_REFUSED"))
      UH.Sound.Play("refuse")
    end
    return rest
  end }) and true or nil
end

-- When --------------------------------------------------------------------------------

local reloaded, reloading     -- this session follows a /reload; one was asked
local stampAt, openedAt = 0, nil

-- When this device was last seen in the world: a /reload keeps it, a logout clears it.
local function Stamp(now)
  local save = UH.WebSave()
  if not save or reloaded == nil or now < stampAt then return end
  stampAt = now + LIVE_EVERY
  save.liveAt = time()
end

local function Leave()
  if reloading or Warfronts() then return end
  local now, save = GetTime(), UH.WebSave()
  if save then save.liveAt = nil end
  stampAt = now + QUIT + 10    -- a quit takes 20 seconds and may be given up
  if openedAt and now - openedAt < QUIT then return end
  if Open("logout") then openedAt = now end
end

local frame = CreateFrame("Frame", "UnrealHomefrontWeb", WorldFrame)
frame:Hide()
local began, previous, smooth, frames = nil, nil, 0, 0

-- Once the world has been drawn smoothly for a second, so that the loading is over.
local function Wait()
  local now = GetTime()
  if now <= 0 then return end   -- while the world loads
  if not began then began, previous = now, now end
  local gap = now - previous
  previous = now
  smooth = gap >= 0 and gap < GAP and smooth + gap or 0
  frames = frames + 1
  Feed()
  local save = UH.WebSave()
  if save and reloaded == nil then
    local last = tonumber(save.liveAt)
    reloaded = last ~= nil and time() >= last and time() - last <= RELOAD_GAP
  end
  if Warfronts() then
    Join()
    if Web.joined or now - began >= TIMEOUT then frame:Hide() end
    return
  end
  local late = now - began >= TIMEOUT
  if not late and (smooth < SMOOTH or frames < FRAMES or not save or not Me() or not UH.Character()) then return end
  frame:Hide()
  if State() and not reloaded and smooth >= SMOOTH and Open("login") then UH.Window.PasteBox() end
end
frame:SetScript("OnUpdate", function()
  local before = #UH.errors
  UH.Run("web", Wait)
  if #UH.errors > before then frame:Hide() end   -- never again at each frame
end)

UH.On("PLAYER_ENTERING_WORLD", function()
  if not began then frame:Show() end
end)
UH.EverySecond(Stamp)
UH.On("PLAYER_LOGOUT", Leave)

-- Leaving at once skips the logout: the page opens when the quit is asked. The game
-- refuses to quit in combat.
if type(hooksecurefunc) == "function" then
  local function After(name, callback)
    pcall(hooksecurefunc, name, function() UH.Run("web", callback) end)
  end
  After("Quit", function()
    local fighting = UnitAffectingCombat and UnitAffectingCombat("player")
    if not fighting or fighting == 0 then Leave() end
  end)
  After("ForceQuit", Leave)
  After("ReloadUI", function()
    reloading, stampAt = true, 0
    Stamp(GetTime())
  end)
end
