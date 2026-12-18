--!strict
-- PrestigeService: Handles prestige requests server-side with strict
-- validation of lifetime earnings and point calculations.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared.Config.GameConfig)
local Network = require(Shared.Modules.Network)

local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)

local PrestigeService = {}

-- Injected by ServerMain after all services are required (no lazy requires)
local PlotService = nil
local BuildingService = nil

function PrestigeService.setDependencies(plotService, buildingService)
    PlotService = plotService
    BuildingService = buildingService
end

local recentRequests: { [number]: number } = {}

function PrestigeService.handlePrestige(player)
    local now = os.clock()
    if recentRequests[player.UserId] and now - recentRequests[player.UserId] < 5 then
        return
    end
    recentRequests[player.UserId] = now

    local profile = DataService.getProfileDirect(player)
    if not profile then
        return
    end

    if profile.LifetimeEarnings < GameConfig.PrestigeRequirementNetWorth then
        Network.getRemote("Notification"):FireClient(player, "Need $" .. GameConfig.PrestigeRequirementNetWorth .. " lifetime earnings!", "error")
        return
    end

    local earnedPoints = math.floor(
        10 * math.sqrt(profile.LifetimeEarnings / GameConfig.PrestigeRequirementNetWorth)
    )
    local newPoints = earnedPoints - profile.PrestigeLevel

    if newPoints <= 0 then
        Network.getRemote("Notification"):FireClient(player, "No new prestige points available.", "warn")
        return
    end

    -- Reset progression but keep prestige bonuses
    profile.PrestigeLevel += newPoints
    profile.Cash = GameConfig.StartingCash
    profile.LifetimeEarnings = 0
    profile.OwnedBusinesses = {}
    profile.Employees = {}
    profile.UnlockedIndustries = { "fashion" }

    -- Clear placed structures on the plot
    local plot = PlotService.getPlotByOwner(player.UserId)
    if plot then
        local structures = plot.Folder:FindFirstChild("Structures")
        if structures then
            structures:ClearAllChildren()
        end
    end

    EconomyService.pushBalance(player)
    Network.getRemote("PrestigeComplete"):FireClient(player, profile.PrestigeLevel, newPoints)
    Network.getRemote("Notification"):FireClient(
        player,
        ("PRESTIGE %d! Permanent +%d%% income bonus."):format(
            profile.PrestigeLevel,
            math.floor(profile.PrestigeLevel * GameConfig.PrestigeBonusPerPoint * 100)
        ),
        "success"
    )
end

function PrestigeService.Init()
    Network.getRemote("RequestPrestige").OnServerEvent:Connect(function(player)
        PrestigeService.handlePrestige(player)
    end)
    print("[PrestigeService] Ready.")
end

return PrestigeService
