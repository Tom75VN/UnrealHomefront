local UH = UnrealHomefront
local L, Skin, Window = UH.L, UH.Skin, UH.Window
local Kit = Window.Kit

-- Where the text of the web page is pasted (modules/web.lua), when neither Warfront nor a
-- companion does it.
local WIDTH, HEIGHT = 480, 178
-- Without a companion, what it is for and its button under the others: 16, a line of 18, 8
-- and 30.
local MORE, GET = 72, 240
local INNER = WIDTH - 24
local frame, pasted

local function Say(key, color)
  frame.message:SetText(key and L(key) or "")
  Kit.Color(frame.message, color or Kit.WHITE)
end

local function Refresh()
  -- The pasted text itself is never shown: this client neither clips nor hides it.
  frame.hint:SetText(L(pasted and "SYNC_PASTED" or UH.Core() and UH.Core().Mobile() and "SYNC_BOX_TOUCH" or "SYNC_BOX"))
  Kit.Color(frame.hint, pasted and Kit.GREEN or Kit.IVORY)
  Kit.Enabled(frame.import, pasted ~= nil)
end

local function Import()
  if not pasted then return end
  local _, taken = UH.Web.Paste(pasted)
  pasted = nil
  if taken then
    frame:Hide()
    Window.Say(L("SYNC_DONE"))
  else
    Refresh()
    Say("SYNC_REFUSED", Kit.RED)
    UH.Sound.Play("refuse")
  end
end

local function Build()
  local parent = Window.Alone()
  frame = CreateFrame("Frame", "UnrealHomefrontPaste", parent)
  frame:SetWidth(WIDTH)
  local missing = UH.Web.CompanionState() == "missing"
  frame:SetHeight(HEIGHT + (missing and MORE or 0))
  frame:SetPoint("CENTER", parent, "CENTER", 0, 0)
  frame:SetFrameStrata("DIALOG")
  frame:EnableMouse(true)
  Skin.Box(frame, "Panel", Skin.PANEL)
  Kit.Middle(frame, WIDTH / 2, -20, "CENTER", Kit.HEADING, "GameFontNormalLarge"):SetText(L("SYNC_TITLE"))
  local copy = Kit.Middle(frame, WIDTH / 2, -46, "CENTER", Kit.IVORY)
  copy:SetText(L("SYNC_COPY"))
  Kit.Fit(copy, INNER)

  -- The same box as Warfront's, seen working on this client: emptied as soon as it is
  -- filled, one very long line being drawn over everything.
  local field = Kit.View(frame, 12, -62, INNER, 34)
  field:EnableMouse(true)
  Skin.Box(field, "Panel", Skin.PANEL)
  frame.hint = Kit.Middle(field, INNER / 2, -17)
  local box = CreateFrame("EditBox", nil, field)
  box:SetPoint("LEFT", field, "LEFT", 10, 0)
  box:SetWidth(INNER - 20)
  box:SetHeight(18)
  box:SetFontObject(GameFontHighlightSmall)
  box:SetAutoFocus(false)
  box:EnableMouse(true)
  if box.SetMaxLetters then box:SetMaxLetters(0) end
  if box.SetMaxBytes then box:SetMaxBytes(200001) end
  frame.box = box
  field:SetScript("OnMouseDown", function() box:SetFocus() end)
  box:SetScript("OnTextChanged", function(edit)
    local text = edit:GetText() or ""
    if text == "" then return end
    pasted = text
    edit:SetText("")
    edit:ClearFocus()
    Say(nil)
    Refresh()
  end)
  box:SetScript("OnEnterPressed", Import)
  box:SetScript("OnEscapePressed", function(edit) edit:ClearFocus() end)

  frame.message = Kit.Middle(frame, WIDTH / 2, -114)
  local wide = (INNER - 8) / 2
  Kit.Button(frame, 12, -132, wide, L("CANCEL"), function() frame:Hide() end, false, 34)
  frame.import = Kit.Button(frame, 20 + wide, -132, wide, L("SYNC_IMPORT"), Import, true, 34)
  if missing then
    local note = Kit.Middle(frame, WIDTH / 2, -191, "CENTER", Kit.IVORY)
    note:SetText(L("COMPANION_PASTE"))
    Kit.Fit(note, INNER)
    frame.companion = Kit.Button(frame, (WIDTH - GET) / 2, -208, GET, L("COMPANION_GET"), function()
      UH.Web.GetCompanion()
      Say("COMPANION_OPENED")
    end)
  end
  frame:SetScript("OnHide", function()
    pasted = nil
    box:ClearFocus()
    box:SetText("")
  end)
  frame:Hide()
end

-- Also opened by /uh paste. With Warfront, its own box takes both texts.
function Window.PasteBox()
  local panel = type(Warfront) == "table" and Warfront.SettingsPanel
  if type(panel) == "table" and type(panel.OpenCloudPaste) == "function" then
    panel:OpenCloudPaste()
    return
  end
  if not frame then Build() end
  Say(nil)
  Refresh()
  frame:Show()
end
