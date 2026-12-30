local UH = UnrealHomefront
local S = UH.Settings.patron

-- The Crowns a character gives to a settlement, on the spot (rules/patron.lua). They leave its
-- purse for good: nobody receives them.
local Gift = {}
UH.Gift = Gift

-- { list, patron, own, left }: the donors of this week, the most generous first, the patron, first
-- of last week, or nil, what the character gave this week, and the seconds left to give. nil while
-- loading.
function Gift.State(id)
  local state, now, core = UH.Network.State(id), UH.Network.Now(), UH.Core()
  if not state or not state.settlement or not now then return nil end
  local list, patron = UH.Patron.List(state.deals, now)
  local me, own = core and core.Me(), 0
  for _, donor in ipairs(list) do
    if donor.name == me then own, donor.mine = donor.given, true end
  end
  return { list = list, patron = patron, own = own, left = (UH.Money.Monday(now) + 7) * 86400 - now }
end

-- { quantity } for up to this many Crowns, or nil and why.
function Gift.Quote(id, quantity)
  local held = UH.Purse.Get("Crowns")
  if not held or not UH.Market.State(id) or UH.Cloud.Pending() then return nil, "loading" end
  if held < S.minimum then return nil, "gift" end
  return { quantity = math.max(S.minimum, math.min(quantity, held, UH.Trade.MOST)) }
end

-- Gives exactly the quote the player confirmed.
function Gift.Give(id, shown)
  if UH.Market.Here() ~= id then return nil, "gift_away" end
  local quote, reason = Gift.Quote(id, shown.quantity)
  if not quote then return nil, reason end
  if quote.quantity ~= shown.quantity then return nil, "gift_changed" end
  if not UH.Network.Act({ kind = "C", place = id, total = quote.quantity }) then return nil, "gift_refused" end
  UH.Purse.Spend("Crowns", quote.quantity)
  UH.Sound.Play("coins")
  return quote
end
