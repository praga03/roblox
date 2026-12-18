--!strict
-- UpgradeService: Business level upgrades using the documented cost curve
-- Cost(n) = BaseCost * 1.18^n, and revenue multipliers per level.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Network = require(Shared.Modules.Network)

local DataService = require(script.Parent.DataService)
local BusinessService = require(script.Parent.BusinessService)

local UpgradeService = {}

-- Injected by ServerMain after all services are required (breaks load-time cycles)
local EconomyService = nil

function UpgradeService.setEconomy(economy)
    EconomyService = economy
end

local UPGRADE_GROWTH = 1.18
local MAX_LEVEL = 25

-- Cost to upgrade a business from level `level` to `level + 1`.
function UpgradeService.getUpgradeCost(baseUpgradeCost: number, currentLevel: number): number
    return math.floor(baseUpgradeCost * (UPGRADE_GROWTH ^ (currentLevel - 1)))
end

-- Revenue multiplier at a given level: 1 + n*0.25 + floor(n/10)*0.5
function UpgradeService.getRevenueMultiplier(level: number): number
    return 1 + (level * 0.25) + math.floor(level / 10) * 0.5
end

function UpgradeService.handleUpgrade(player: Player, buildingId: string)
    if type(buildingId) ~= "string" then
        return
    end

    local profile = DataService.getProfileDirect(player)
    if not profile then
        return
    end

    local buildingData = BusinessService.getBuildingData(buildingId)
    if not buildingData then
        return
    end

    local business = BusinessService.findBusiness(profile, buildingId)
    if not business then
        Network.getRemote("Notification"):FireClient(player, "You don't own this business!", "error")
        return
    end

    if business.Level >= MAX_LEVEL then
        Network.getRemote("Notification"):FireClient(player, "Max level reached!", "warn")
        return
    end

    local industryData = BusinessService.getIndustryData(buildingData.Industry)
    local cost = UpgradeService.getUpgradeCost(industryData.BaseUpgradeCost, business.Level)

    if not EconomyService.trySpend(player, cost) then
        return
    end

    business.Level += 1
    EconomyService.pushBalance(player)
    Network.getRemote("Notification"):FireClient(
        player,
        ("%s upgraded to Level %d! (+25%% revenue)"):format(buildingData.Name, business.Level),
        "success"
    )
end

function UpgradeService.Init()
    Network.getRemote("RequestUpgradeBusiness").OnServerEvent:Connect(function(player, buildingId)
        if type(buildingId) ~= "string" then
            return
        end
        UpgradeService.handleUpgrade(player, buildingId)
    end)
    print("[UpgradeService] Ready.")
end

return UpgradeService
