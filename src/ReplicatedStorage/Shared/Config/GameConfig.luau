--!strict
local GameConfig = {
    GameName = "Multiverse Empire Tycoon",
    Tagline = "Build Your Dream. Own The World.",
    Version = "1.0.0",

    -- Economy
    StartingCash = 1000,
    IncomeTickRate = 1.0, -- Seconds per economic calculation cycle
    AutoSaveInterval = 120, -- Seconds between automated DataStore saves
    OfflineEarningsMaxHours = 6, -- Max hours of offline income accumulation (50% efficiency)
    OfflineEarningsEfficiency = 0.5,

    -- Plot System
    MaxPlots = 8,
    PlotSize = Vector3.new(120, 1, 120),
    PlotSpacers = 40, -- Distance between plots along the boulevard
    BuildHeightLimit = 75, -- Max height of placed structures above plot foundation
    GridSnapSize = 4, -- Grid snap resolution in studs
    RotationSnapDegrees = 90, -- Placement rotation increment

    -- Progression & Prestige
    PrestigeRequirementNetWorth = 1000000, -- $1M lifetime earnings required for Prestige
    PrestigeBonusPerPoint = 0.05, -- +5% permanent global income bonus per Prestige point
    ReputationCashRatio = 1000, -- 1 Reputation per $1,000 earned

    -- Placement Boundaries
    PlotMargin = 4, -- 4-stud border inside plot boundary where construction is allowed

    -- Game Passes & Developer Products (Roblox asset IDs, placeholder IDs safely handled)
    Monetization = {
        VipPassId = 0,
        DoubleIncomePassId = 0,
        InstantExpandProductId = 0,
        CashPackSmallProductId = 0,
        CashPackLargeProductId = 0,
    }
}

return table.freeze(GameConfig)
