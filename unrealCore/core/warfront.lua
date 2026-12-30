local Core = UnrealCore

-- With Warfront, Core uses it as it is, without changing it: Warfront's save of
-- Gold, Wood and Food is the real one. Everything is read at each call, so the
-- order in which the addons load does not matter. core/api.lua calls this side or
-- core/solo.lua.
local Linked = {}
Core.linked = Linked

local KEYS = { Gold = "gold", Wood = "wood", Food = "food" }

local NEEDED = {
  { "Economy", "Wallet" }, { "Economy", "Add" }, { "Capture", "Me" }, { "Capture", "MyFaction" },
  { "Capture", "CanTalk" }, { "Capture", "HasPresence" }, { "Capture", "OnEvent" }, { "Capture", "RecentlyIn" },
  { "Campaign", "Current" }, { "Names", "Complete" }, { "Names", "Identity" }, { "Map", "CanonicalMapName" }, { "Map", "FrontZoneName" }, { "Compat", "IsMobile" },
  { "Ruleset", "Scope" }, { "Ruleset", "Region" }, { "Ruleset", "BucketKey" }, { "Ruleset", "Module" }, { "Storage", "GetDB" },
  { "SendQueue", "Submit" }, { "SendQueue", "Pending" }, { "Stock", "Resource" }, { "P2PTest", "ChannelTarget" },
}

-- Warfront when it can be used. Otherwise nil and why: "missing", "outdated" (a
-- function Core needs is not there), "loading" (saved data or character name not
-- known yet) or "blocked" (Warfront left its save untouched: another build's or
-- another realm type's).
-- Asked many times a frame: once found good, only "blocked" is looked at again before
-- the next frame (GetTime does not move within one). A refusal is never kept.
local good, goodAt
function Core.Warfront()
  local WF, now = Warfront, Core.Now()
  if type(WF) ~= "table" then return nil, "missing" end
  local known = WF == good and now == goodAt
  if not known then
    for index = 1, #NEEDED do
      local owner = WF[NEEDED[index][1]]
      if type(owner) ~= "table" or type(owner[NEEDED[index][2]]) ~= "function" then return nil, "outdated" end
    end
    if type(WF.Economy.CAPS) ~= "table" or type(WF.Presence) ~= "table" then
      return nil, "outdated"
    end
  end
  if WF.Storage.readOnly or WF.Ruleset.conflict or WF.Ruleset.unsupported then return nil, "blocked" end
  if not known then
    local me = WF.Capture:Me()
    if not WF.Storage:GetDB() or not me or not WF.Names.Complete(me) or not WF.Ruleset:Scope() then
      return nil, "loading"
    end
    good, goodAt = WF, now
  end
  return WF
end

-- The character's name as the other players see it.
function Linked.Me()
  local WF = Core.Warfront()
  return WF and WF.Capture:Me() or nil
end

-- "A", "H" or nil.
function Linked.Faction()
  local WF = Core.Warfront()
  return WF and WF.Capture:MyFaction() or nil
end

-- What separates saved data between realms, "1:NORMAL" on Emberveil.
function Linked.Realm()
  local WF = Core.Warfront()
  return WF and WF.Ruleset.BucketKey(WF.Ruleset:Scope(), WF.Ruleset:Region()) or nil
end

-- Resources --------------------------------------------------------------------

local function Wallet(resource)
  local key = KEYS[resource]
  local WF = key and Core.Warfront()
  local wallet = WF and WF.Economy:Wallet()
  if not wallet then return nil end
  return wallet, key, WF
end

-- The character's Gold, Wood or Food and its limit; nil when unknown, never 0.
function Linked.Get(resource)
  local wallet, key, WF = Wallet(resource)
  if not wallet then return nil end
  return wallet[key], WF.Economy.CAPS[key]
end

-- Adds up to the limit; returns what was really added.
function Linked.Add(resource, amount)
  local wallet, key, WF = Wallet(resource)
  if not wallet then return 0 end
  return WF.Economy:Add(key, amount)
end

-- Takes the whole amount and returns true, or takes nothing and returns false.
-- Changes the wallet in place, as Warfront's own purchases do.
function Linked.Spend(resource, amount)
  local wallet, key = Wallet(resource)
  if not wallet or wallet[key] < amount then return false end
  wallet[key] = wallet[key] - amount
  return true
end

-- Place ------------------------------------------------------------------------

-- One spelling for a map name, whatever the source.
function Linked.MapKey(name)
  local WF = Core.Warfront()
  return WF and WF.Map.CanonicalMapName(name) or nil
end

-- The name to show for a map, in the player's language.
function Linked.ZoneName(map)
  local WF = Core.Warfront()
  local name = WF and WF.Map.FrontZoneName({ map = map })
  if name and type(WF.L) == "function" then return WF.L(name) end
  return name or map
end

-- Whether this is the Android client.
function Linked.Mobile()
  local WF = Core.Warfront()
  return WF ~= nil and WF.Compat.IsMobile()
end

-- Warfront's capture panel, at the top of the screen, while it is shown; nil
-- otherwise. Its height changes: to anchor to, never to change.
function Linked.CapturePanel()
  local panel = Core.Warfront() and WarfrontCaptureHUD
  return panel and panel:IsShown() and panel or nil
end

-- A frame that makes that panel longer, to write in: it covers the bottom border of
-- the panel and draws the same one lower. Warfront's own frame is not changed; as its
-- child, this one comes and goes with it. BORDER: what it covers, its top being that
-- much above the bottom of the panel. The caller sets its height.
local BORDER = 12.8            -- 128 pixels at the scale of Warfront's border
local extension
local function Extend(WF, panel)
  local skin = WF.Skin
  if type(skin) ~= "table" or type(skin.Piece) ~= "function" or type(skin.Apply) ~= "function" then return nil end
  for _, name in ipairs({ "hud.left", "hud.right", "hud.bottom", "hud.centre", "hud.bar.frame" }) do
    if not skin:Piece(name) then return nil end
  end
  local frame = CreateFrame("Frame", "UnrealCorePanelExtension", panel)
  frame:SetFrameLevel((panel:GetFrameLevel() or 0) + 2)     -- its border is at 0, its button at 4
  frame:SetPoint("TOPLEFT", panel, "BOTTOMLEFT", 0, BORDER)
  frame:SetPoint("TOPRIGHT", panel, "BOTTOMRIGHT", 0, BORDER)
  frame:SetHeight(4 * BORDER)
  -- Between two points of frame, a part of a piece in its own pixels.
  local function Draw(layer, name, from, x, y, to, x2, y2, left, right, top, bottom)
    local texture = frame:CreateTexture(nil, layer)
    texture:SetPoint("TOPLEFT", frame, from, x, y)
    texture:SetPoint("BOTTOMRIGHT", frame, to, x2, y2)
    skin:Apply(texture, name, left, right, top, bottom)
  end
  -- The middle starts lower: once reduced, Warfront's bar is close to its border.
  Draw("BACKGROUND", "hud.centre", "TOPLEFT", BORDER / 2, -6, "BOTTOMRIGHT", -BORDER / 2, BORDER / 2)
  Draw("BORDER", "hud.left", "TOPLEFT", 0, 0, "BOTTOMLEFT", BORDER, BORDER - 1, nil, nil, 10, skin:Piece("hud.left").h - 10)
  Draw("BORDER", "hud.right", "TOPRIGHT", -BORDER, 0, "BOTTOMRIGHT", 0, BORDER - 1, nil, nil, 10, skin:Piece("hud.right").h - 10)
  local wide = skin:Piece("hud.bottom").w
  Draw("ARTWORK", "hud.bottom", "BOTTOMLEFT", 0, BORDER, "BOTTOMLEFT", BORDER, 0, 0, 128)
  Draw("ARTWORK", "hud.bottom", "BOTTOMLEFT", BORDER, BORDER, "BOTTOMRIGHT", -BORDER, 0, 128, wide - 128)
  Draw("ARTWORK", "hud.bottom", "BOTTOMRIGHT", -BORDER, BORDER, "BOTTOMRIGHT", 0, 0, wide - 128, wide)
  -- The frame of a bar, as Warfront's.
  function frame.BarFrame(texture) skin:Apply(texture, "hud.bar.frame") end
  -- The grey fill of its bars, with their relief, to tint. False when Warfront has none.
  function frame.BarFill(texture) return skin:Apply(texture, "fill.grey") end
  return frame
end

function Linked.PanelExtension()
  local panel = Linked.CapturePanel()
  if not panel then return nil end
  local WF = Core.Warfront()
  if extension == nil then extension = Extend(WF, panel) or false end
  if not extension then return nil end
  return extension, type(WF.CaptureHUD) == "table" and WF.CaptureHUD.collapsed and true or false
end

-- The player's map key, x and y in percent, at most half a second old; nil in
-- an instance or while another map is open.
function Linked.Position()
  local WF = Core.Warfront()
  local position = WF and WF.Presence.position
  if type(position) ~= "table" then return nil end
  return WF.Map.CanonicalMapName(position.map), position.x, position.y
end

-- "GOLD_MINE", "FARM" or "FOREST"; nil when no such place has this id.
function Linked.SiteKind(id)
  local WF = Core.Warfront()
  local area = WF and WF.Stock:Resource(id)
  return area and area.type or nil
end

-- Whether Warfront counts that player in a mine, farm or forest now. Its own
-- lines say so every 30 seconds: 75 seconds without one and the player is gone.
function Linked.Present(id, player)
  local WF = Core.Warfront()
  return WF ~= nil and WF.Capture:HasPresence(id, player, Core.Now())
end

-- The mine, farm or forest the player stands in: its id, its type and whether
-- Warfront lets the character gather there now. An inventory full of Warfront's
-- resource does not count: it says nothing of the other addons' resources.
function Linked.Site()
  local WF = Core.Warfront()
  local here = WF and WF.Stock.here
  local area = here and WF.Stock:Resource(here.id)
  if not area then return nil end
  return here.id, area.type, here.status == "IN" or here.status == "NC" and here.reason == "inventory full"
end

-- The captures the character took part in, by the rule of Warfront's own scoreboard
-- (its Capture:HandleEvent): counted inside for the winning side, now or in the last
-- minute. The campaign is read at once: the fall of a capital starts the next one.
local MAX_CAPTURES = 20
local captures, watched = {}, nil
function Linked.Watch()
  local WF = Core.Warfront()
  if not WF or watched == WF.Capture then return end
  watched = WF.Capture
  watched:OnEvent(function(kind, id, side)
    local capture = WF.Capture
    if kind ~= "CAPTURED" or side ~= capture:MyFaction() then return end
    local here = capture.here
    local inside = type(here) == "table" and here.id == id and here.status == "IN"
    if not inside and not capture:RecentlyIn(id, capture:Me(), side, Core.Now()) then return end
    if #captures >= MAX_CAPTURES then table.remove(captures, 1) end
    captures[#captures + 1] = { id = id, campaign = WF.Campaign:Current() or 0 }
  end)
end

function Linked.Captured()
  local first = table.remove(captures, 1)
  if first then return first.id, first.campaign end
end

-- Warfront stops an absent player by itself.
function Linked.Away() return false end

-- The number of this device's last share in Warfront's sync between devices, the
-- number of the one its cloud gives back, and whether it gives the share of
-- another device. nil without this sync.
local function Cloud(WF)
  local holdings = WF.Ruleset:Module("holdings")
  local entry = holdings and type(holdings.chars) == "table" and holdings.chars[Linked.Me()]
  if type(entry) ~= "table" or type(entry.n) ~= "number" then return nil end
  local all = type(WarfrontCloud) == "table" and WarfrontCloud.holdings
  local rows = type(all) == "table" and all[Linked.Realm() .. ":" .. Linked.Me()]
  local own, synced = 0, false
  for index = 1, type(rows) == "table" and #rows or 0 do
    local row = rows[index]
    if type(row) == "table" and row.s == entry.s and type(row.n) == "number" then own = math.max(own, row.n) end
    synced = synced or type(row) == "table" and row.s ~= entry.s and WarfrontCloud.schema == 1   -- Warfront's own test
  end
  return { number = entry.n, row = own, synced = synced }
end

-- Gives Warfront what the character gained or spent without it, then keeps the
-- copy used the day the player has Core without Warfront.
function Linked.Follow()
  local WF = Core.Warfront()
  local wallet = WF and WF.Economy:Wallet()
  local character = wallet and Core.Store.Character(Linked.Realm(), Linked.Me())
  if character then Core.Store.Follow(character, wallet, Cloud(WF), WF.Economy.CAPS) end
end

-- Messages ---------------------------------------------------------------------

function Linked.Identity(author)
  local WF = Core.Warfront()
  return WF and WF.Names.Identity(author) or nil
end

function Linked.CanTalk()
  local WF = Core.Warfront()
  return WF ~= nil and WF.Capture:CanTalk() and true or false
end

function Linked.Channel()
  local WF = Core.Warfront()
  return WF and tonumber((WF.P2PTest.ChannelTarget())) or nil
end

function Linked.Pending() return Core.Warfront().SendQueue:Pending() end
function Linked.Submit(entry) return Core.Warfront().SendQueue:Submit(entry) end
