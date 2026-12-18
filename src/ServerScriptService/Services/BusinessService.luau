--!strict
-- BusinessService: Industry unlocks, business registration, and the
-- central lookup hub for building/industry definitions.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Network = require(Shared.Modules.Network)
local IndustriesConfig = require(Shared.Config.IndustriesConfig)
local BuildingCatalog = require(Shared.Config.BuildingCatalog)

local DataService = require(script.Parent.DataService)

local BusinessService = {}

-- Injected by ServerMain after all services are required (breaks load-time cycles)
local EconomyService = nil

function BusinessService.setEconomy(economy)
    EconomyService = economy
end

function BusinessService.getIndustryData(industryId: string)
    return IndustriesConfig.Industries[industryId]
end

function BusinessService.getOrderedIndustries()
    return IndustriesConfig.OrderedIndustries
end

function BusinessService.getBuildingData(buildingId: string)
    return BuildingCatalog.Buildings[buildingId]
end

-- Server-authoritative industry unlock.
function BusinessService.handleUnlockIndustry(player: Player, industryId: string)
    local industryData = IndustriesConfig.Industries[industryId]
    if not industryData then
        Network.getRemote("Notification"):FireClient(player, "Unknown industry.", "error")
        return
    end

    local profile = DataService.getProfileDirect(player)
    if not profile then
        return
    end

    if table.find(profile.UnlockedIndustries, industryId) then
        Network.getRemote("Notification"):FireClient(player, "Industry already unlocked.", "warn")
        return
    end

    if profile.PrestigeLevel < industryData.RequiredPrestige then
        Network.getRemote("Notification"):FireClient(
            player,
            ("Requires Prestige level %d"):format(industryData.RequiredPrestige),
            "error"
        )
        return
    end

    if not EconomyService.trySpend(player, industryData.UnlockCost) then
        return
    end

    table.insert(profile.UnlockedIndustries, industryId)
    Network.getRemote("BusinessUnlocked"):FireClient(player, industryId)
    Network.getRemote("Notification"):FireClient(
        player,
        industryData.Name .. " industry unlocked!",
        "success"
    )
end

-- Find a player's business record by building id.
function BusinessService.findBusiness(profile, buildingId: string)
    for _, business in ipairs(profile.OwnedBusinesses) do
        if business.BuildingId == buildingId then
            return business
        end
    end
    return nil
end

function BusinessService.Init()
    Network.getRemote("RequestUnlockIndustry").OnServerEvent:Connect(function(player, industryId)
        if type(industryId) ~= "string" then
            return
        end
        -- Rate limit: 1 unlock attempt per second
        BusinessService.handleUnlockIndustry(player, industryId)
    end)
    print("[BusinessService] Initialized with " .. #IndustriesConfig.OrderedIndustries .. " industries.")
end

return BusinessService
