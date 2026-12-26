local UH = UnrealHomefront

UH.Locales = {}
UH.Manual = {}   -- the pages of the guide (ui/manual.lua), by language
UH.LANGUAGES = { "enUS", "frFR", "esES", "ruRU", "zhCN" }

local SAME = { enGB = "enUS", esMX = "esES" }

-- The language of the game, or English when there are no texts in it.
function UH.GameLanguage()
  local language = GetLocale()
  language = SAME[language] or language
  return UH.Locales[language] and language or "enUS"
end

-- The language to use from the next loading: the one the player chose, else the game's.
function UH.ChosenLanguage()
  local saved = UH.Preferences()
  return saved and type(saved.language) == "string" and UH.Locales[saved.language] and saved.language or UH.GameLanguage()
end

-- The game's language is not saved: the addon then keeps following the game.
function UH.ChooseLanguage(language)
  local saved = UH.Preferences()
  if not saved or not UH.Locales[language] then return end
  if language == UH.GameLanguage() then saved.language = nil else saved.language = language end
end

-- The language on screen. The same until the next loading:
-- most texts are written once, a change would mix two languages.
local current
function UH.Language()
  if current then return current end
  local language = UH.ChosenLanguage()
  if UH.Preferences() then current = language end
  return language
end

-- The text of a key in the player's language, or in English. An amount of Crowns reads
-- "icon 500 CR" (icon: ui/skin.lua); plain leaves the icon out, where one already stands beside.
function UH.L(key, plain)
  local text = UH.Locales[UH.Language()][key] or UH.Locales.enUS[key] or key
  -- Asked for most texts of a page every second: only one naming an amount is rewritten.
  if UH.Crown and not plain and string.find(text, " CR", 1, true) then
    text = string.gsub(text, "(%+?)%%s CR", UH.Crown .. " %1%%s CR")
    text = string.gsub(text, "(%d+) CR", UH.Crown .. " %1 CR")
  end
  return text
end
