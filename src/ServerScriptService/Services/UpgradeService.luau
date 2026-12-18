--!strict
-- UpgradeService: Business level upgrades using the documented cost curve
-- Cost(n) = BaseUpgradeCost * 1.18^(n-1), and revenue multipliers per level.
-- Businesses are upgraded either from the Upgrades modal or by stepping on
-- the physical MULTIPLY pad next to the store (Touched -> BuildingService).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Network = require(Shared.Modules.Network)
local Formatters = require(Shared.Modules.Formatters)

local DataService = require(script.Parent.DataService)
local BusinessService = require(script.Parent.BusinessService)

local UpgradeService = {}

-- Injected by ServerMain after all services are required (breaks load-time cycles)
local EconomyService = nil
local BuildingService = nil

function UpgradeService.setEconomy(economy)
    EconomyService = economy
end

function UpgradeService.setBuildingService(buildingService)
    BuildingService = buildingService
end

local UPGRADE_GROWTH = 1.18
local MAX_LEVEL = 25
local PAD_COOLDOWN = 0.9 -- seconds between upgrade triggers per player

UpgradeService.MAX_LEVEL = MAX_LEVEL

-- Cost to upgrade a business from level `level` to `level + 1`.
function UpgradeService.getUpgradeCost(baseUpgradeCost: number, currentLevel: number): number
    return math.floor(baseUpgradeCost * (UPGRADE_GROWTH ^ (currentLevel - 1)))
end

-- Revenue multiplier at a given level: 1 + n*0.25 + floor(n/10)*0.5
function UpgradeService.getRevenueMultiplier(level: number): number
    return 1 + (level * 0.25) + math.floor(level / 10) * 0.5
end

-- Cooldown tracking (prevents pad/remote spam; standing on a pad triggers once)
local lastUpgradeAttempt: { [number]: number } = {}

function UpgradeService.handleUpgrade(player: Player, buildingId: string)
    if type(buildingId) ~= "string" then
        return
    end

    local now = os.clock()
    local last = lastUpgradeAttempt[player.UserId]
    if last and now - last < PAD_COOLDOWN then
        return
    end
    lastUpgradeAttempt[player.UserId] = now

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
        Network.getRemote("Notification"):FireClient(
            player,
            ("%s is already at MAX level (%d)!"):format(buildingData.Name, MAX_LEVEL),
            "warn"
        )
        return
    end

    local industryData = BusinessService.getIndustryData(buildingData.Industry)
    local cost = UpgradeService.getUpgradeCost(industryData.BaseUpgradeCost, business.Level)

    if profile.Cash < cost then
        Network.getRemote("Notification"):FireClient(
            player,
            ("Need %s to multiply %s to Lv.%d"):format(
                Formatters.formatCash(cost), buildingData.Name, business.Level + 1
            ),
            "error"
        )
        return
    end

    if not EconomyService.trySpend(player, cost) then
        return
    end

    business.Level += 1
    local multiplier = UpgradeService.getRevenueMultiplier(business.Level)

    EconomyService.pushBalance(player)

    -- Refresh the physical building (taller + new level sign) and its pad label
    if BuildingService and BuildingService.refreshBusiness then
        BuildingService.refreshBusiness(player, buildingId)
    end

    Network.getRemote("BusinessUpgraded"):FireClient(player, buildingId, business.Level, multiplier)
    Network.getRemote("Notification"):FireClient(
        player,
        ("%s multiplied to Lv.%d! Now x%.2f revenue (%s)"):format(
            buildingData.Name,
            business.Level,
            multiplier,
            Formatters.formatRate(buildingData.RevenuePerSec * multiplier)
        ),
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
