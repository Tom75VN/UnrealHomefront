-- Every balancing value of the addon, and nowhere else. "GDD n" is the chapter
-- that owns the value. All of them are starting values, reviewed before release.
-- Percentages and per-100 amounts stay whole numbers so that every client
-- computes the same totals.
-- Gold, Wood and Food gathering belongs to the common base, not to this file.
local UH = UnrealHomefront

UH.Settings = {
  money = {
    crownsPerGold = 10,            -- GDD 18
    mintSecondsPerGold = 1,        -- GDD 9, 18: before the treasury's part is there
    goldShare = {                  -- GDD 9, 18: parts of the created Crowns
      player = 3,
      treasury = 7,
    },
    taxPercent = 5,                -- GDD 18
    mintCapPerInhabitant = 30,     -- GDD 18: Crowns per day
    mintCapMinimum = 30000,        -- GDD 18: Crowns per day
    injectionPerInhabitant = 2,    -- GDD 18: Crowns per day
    injectionThreshold = 5,        -- GDD 18: treasury Crowns per inhabitant
    captureBonus = 500,            -- GDD 9, 11
  },

  price = {
    base = {                       -- GDD 18: Crowns per unit
      Food = 5,
      Wood = 3,
      Iron = 1,
      Supplies = 8,
      Tools = 16,
      Materials = 30,
    },
    emptyPercent = 150,            -- GDD 18: of the base price, empty stock
    limitPercent = 50,             -- GDD 18: of the base price, at the buying limit
    zone = {                       -- GDD 10, 18: base price by the potential of the zone
      absentPercent = 150,         -- at a potential of 0; 100 % at licence.potentialPercent
      richPercent = 75,            -- from richPotential upwards
      richPotential = 50,
    },
  },

  settlement = {
    start = {
      population = 100,            -- GDD 7, 18
      housing = 120,               -- GDD 18
      treasury = 50000,            -- GDD 18
      stockDays = {                -- GDD 18: days of need
        Food = 3.5,
        Tools = 3.5,
        Materials = 3.5,
        Iron = 3.5,
        Wood = 3.5,
        Supplies = 0,
      },
    },
    needPer100 = {                 -- GDD 18: units per day for 100 inhabitants
      Food = 375,
      Tools = 80,
      Materials = 20,              -- housing upkeep
      Iron = 360,                  -- public workshop and forge
      Wood = 360,                  -- public workshop and forge
      Supplies = 60,               -- public workshop and forge
    },
    limitDays = {                  -- the settlement stops buying at this many days
      Food = 7,                    -- GDD 7
      Tools = 7,               -- GDD 7
      Materials = 7,               -- GDD 7: housing upkeep, plus the places to build
      Iron = 7,                    -- GDD 10
      Wood = 7,                    -- GDD 10
      Supplies = 7,                -- GDD 8
    },
    freeHousingPercent = 20,       -- GDD 7: places wanted above the population
    materialsPerPlace = 10,        -- GDD 18
    fullHappinessDays = 2,         -- GDD 7: 0 day = 0 %, half = 50 %
    stableHappinessPercent = 50,   -- GDD 7, 18
    growthPercent = 10,            -- GDD 18: per day at 100 % happiness
    declinePercent = 5,            -- GDD 18: per day at 0 % happiness
  },

  tavern = {                       -- GDD 7, 18
    gaugePer100 = 1000,            -- Food for 100 inhabitants
    arrivePercent = 10,            -- of the population, at once when the party starts
    growthTimes = 4,               -- during the party
    partyHours = 24,
    restHours = 48,                -- after a party, before another
  },

  production = {
    ironPerCraft = 3,              -- GDD 18
    woodPerCraft = 3,              -- GDD 18
    publicOutput = 1,              -- GDD 18: units per craft
    privateOutput = 2.5,           -- GDD 6, 18: units per craft
    publicMaxPercent = 150,        -- GDD 18: of the need of one day
    publicRelayDays = 3.5,         -- GDD 6: public stops above this, private active
    privateMaxPerDay = 250,        -- GDD 18: units per day
    privateStockDays = 5,          -- GDD 6, 18: full-speed days of Iron, Wood, products
    craftsPerSupply = 2,           -- GDD 18
    supplyBonusPercent = 50,       -- GDD 18
    privateSupplyDays = 5,         -- GDD 8: Supplies a private business may hold
  },

  ironGathering = {                -- by hand, in a mine, on top of the Gold
    amount = 10,                   -- GDD 18
    seconds = 6,                   -- GDD 18
    stock = 640,                   -- GDD 18
    refillPerMinute = 18,          -- GDD 18
    carryLimit = 4000,             -- GDD 18
  },

  placeStock = {                   -- GDD 5, 18: what a place holds, by the potential of its zone;
    poorPercent = 65,              -- at 0; 100 % at licence.potentialPercent. Warfront has the same
    richPercent = 250,             -- rule for Gold, Wood and Food (its modules/stock.lua)
    richPotential = 65,            -- richPercent from here upwards
  },

  supplies = {                     -- earned in dungeons, by each player of the group
    trash = 1,                     -- GDD 8, 18: a monster that is not grey
    boss = 20,                     -- GDD 8, 18: the optional and the rare ones too
    finish = 50,                   -- GDD 8, 18: more for the last boss
    outpost = 50,                  -- GDD 8, 11: an Outpost captured in Warfront
    stronghold = 100,              -- GDD 8, 11: a Stronghold, Warfront's SETTLEMENT
    carryLimit = 2000,             -- GDD 8, 18
  },

  products = {                     -- Tools and Materials a player carries
    carryLimit = 1250,             -- GDD 18, temporary: a full stock of a business
  },

  business = {
    price = {                      -- GDD 18: each type is paid back in about 9 to 14 days
      mine = 6000,
      farm = 500,
      forest = 1500,
      workshop = 3000,
      forge = 3000,
    },
    pricePercentPerOwner = 5,      -- GDD 18: mine, farm and forest only
    upkeep = 500,                  -- GDD 6, 18: per period, first business
    upkeepPercentPerOther = 50,    -- GDD 6: of the base, for each other business
    upkeepPercent = {              -- GDD 6, 18: of the upkeep above, by type
      mine = 100,
      farm = 10,
      forest = 10,
      workshop = 50,
      forge = 50,
    },
    upkeepDays = 7,                -- GDD 6
    graceDays = 7,                 -- GDD 6
    licence = {
      potentialPercent = 25,       -- GDD 18: zone potential of the amounts below
      perDay = {                   -- GDD 18
        mine = { Gold = 300, Iron = 840 },
        farm = { Food = 420 },
        forest = { Wood = 700 },
      },
      stockDays = 3,               -- GDD 18
      zoneCap = 5,                 -- GDD 18: full productions per type and faction
    },
  },

  market = {
    advisedPercent = 80,           -- GDD 10: of the best settlement price
    priceChangeSeconds = 60,       -- GDD 10
    previousSeconds = 3600,        -- GDD 10, 18: the price before a change still counts this long
    orderAbovePercent = 20,   -- GDD 10, 18: a buy order is published at least this much above the settlement
    maxPriceTimes = 3,             -- GDD 10, 18: of the base price of the resource in the zone
    perBusiness = 3,               -- GDD 10, 18: orders or transports of one business at once
  },

  transport = {
    maxUnits = 7000,               -- GDD 10: more than any business holds, so no limit for a player
    seconds = 3600,                -- GDD 18
    maxReward = 5000,              -- GDD 18: Crowns
    valuePercent = 20,             -- GDD 10, 18: of the value on arrival, always part of the reward
  },

  hunt = {                         -- a hunting mission of a settlement
    monsters = 30,                 -- GDD 10, 18: to kill in any zone, grey or not
    crowns = 10,                   -- GDD 10, 18: from its treasury, for each one that is not grey
    created = 20,                  -- GDD 10, 18: new Crowns added to them; each client counts only its own
    perDay = 3,                    -- GDD 10, 18: finished by one character, everywhere
  },

  security = {                     -- of a zone, for one faction
    perMission = 25,               -- GDD 4, 18: percent, 100 at most
    bonusPercent = 50,             -- GDD 4, 18: more output of its licences at 100 %
    keptPerHour = 971532,          -- GDD 4, 18: millionths, half of it after 24 hours
  },

  refugees = {                     -- GDD 7, 18: found by a character, then settled with a free home
    gatherPercent = 25,            -- chance of one, for each place gathered
    gatherUnits = 100,             -- to gather in the place before that chance
    gatherHours = 4,               -- before the same place gives another chance
    questPercent = 25,             -- chance of one, for each quest turned in
    killPercent = 1,               -- chance of one, for each monster not grey in the zone of a settlement
    perHunt = 1,                   -- for each hunting mission finished
    perDungeon = 3,                -- for each last boss killed
    perDay = 5,                    -- found by one character
    carryLimit = 10,               -- with one character
    townPerDay = 200,              -- settled in one settlement by everyone, only against false actions
  },

  patron = {                       -- GDD 9, 18: Crowns given to a settlement, and destroyed
    minimum = 1000,                -- in one gift
  },

  score = {                        -- GDD 3: the two rankings
    perUnit = 1,                   -- GDD 18: points for a unit gathered
    carriedPerPoint = 5,           -- GDD 18: units carried to a settlement for one point
    gatherCap = 10,                -- GDD 18: units more in one second that still are gathering
    publishSeconds = 900,          -- GDD 12: a character tells the others this often at most
  },

  ledger = {                       -- GDD 12: the actions shared between players
    windowDays = 7,                -- GDD 9: an action received later is ignored
    maxUnits = 7000,               -- units in one action: a whole transport too
    maxLines = 500,                -- actions of one character, per place and day
    startDays = 30,                -- longest empty life computed for a new place
    earlySeconds = 300,            -- an action further in the future is refused
    openingDay = 20814,            -- UTC day the settlements open; to fix at the release
    openingTime = 1798394400,      -- what is older than this moment of that day counts for nothing
  },

  -- true: open since ledger.openingDay; a number: the UTC day it opens, to fix at the release that opens it.
  openSettlements = {              -- GDD 4: the others stay closed, on the map only
    EFEC01 = true, WFEC01 = true, RREC01 = true, DKEC01 = true, -- Goldshire, Sentinel Hill, Lakeshire, Darkshire
    DUEC01 = true, MUEC01 = true, BREC01 = true, SMEC01 = true, -- Razor Hill, Bloodhoof Village, Crossroads, Sun Rock Retreat
    AVEC02 = 20817, HFEC02 = 20817, AHEC01 = 20817, TAEC01 = 20817, -- Astranaar, Southshore, Refuge Pointe, Gadgetzan
    AVEC01 = 20817, HFEC01 = 20817, AHEC02 = 20817, TAEC02 = 20817, -- Splintertree Post, Tarren Mill, Hammerfall, Gadgetzan
  },

  played = {                       -- GDD 12: the play time kept by the server
    marginSeconds = 10,            -- GDD 18: more than this unseen, the character was played elsewhere
    askSeconds = 600,              -- GDD 18: asked again this often, so that the addon's count stays right
  },

  clock = {                        -- GDD 12: the clock of the device may be wrong
    minimumOthers = 2,             -- players to compare with before correcting it
    toleranceSeconds = 300,        -- a smaller error is left as it is
    rememberedOthers = 5,          -- players who agreed with our date, kept as witnesses
  },
}
