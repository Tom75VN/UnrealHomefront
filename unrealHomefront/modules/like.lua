local UH = UnrealHomefront

-- Asks the player to like Homefront on its web page, with the window the Unreal addons
-- share (libs/UnrealSettings/Like.lua), one addon a login, until the player says it is done.
UnrealSettings.WatchLike("homefront", {
  url = "https://emberveil.org/wiki/addons/unreal-homefront",
  language = function() return UH.Language() end,
  dismissed = function()
    local saved = UH.Preferences()
    return not saved or saved.liked == true
  end,
  dismiss = function()
    local saved = UH.Preferences()
    if saved then saved.liked = true end
  end,
  turn = function()
    local saved = UH.Preferences()
    if saved then return saved.likeTurn, saved.likeAt end
  end,
  remember = function(turn, at)
    local saved = UH.Preferences()
    if saved then saved.likeTurn, saved.likeAt = turn, at end
  end,
  busy = function()
    local update = UnrealHomefrontCompanion
    local shown = update and update:IsShown()
    return shown and shown ~= 0 and true or false
  end,
})
