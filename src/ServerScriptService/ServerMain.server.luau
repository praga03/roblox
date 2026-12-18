--!strict
-- ServerMain: Server bootstrap. Initializes all services in dependency order
-- and wires the network endpoints. Single entry point for the server.

local ServerScriptService = game:GetService("ServerScriptService")
local Players = game:GetService("Players")

local servicesFolder = ServerScriptService:WaitForChild("Services")

local DataService = require(servicesFolder.DataService)
local CityEnvironmentService = require(servicesFolder.CityEnvironmentService)
local PlotService = require(servicesFolder.PlotService)
local EconomyService = require(servicesFolder.EconomyService)
local BusinessService = require(servicesFolder.BusinessService)
local BuildingService = require(servicesFolder.BuildingService)
local UpgradeService = require(servicesFolder.UpgradeService)
local EmployeeService = require(servicesFolder.EmployeeService)
local LeaderboardService = require(servicesFolder.LeaderboardService)
local MonetizationService = require(servicesFolder.MonetizationService)
local ProfileService = require(servicesFolder.ProfileService)
local PrestigeService = require(servicesFolder.PrestigeService)

local INIT_ORDER = {
    CityEnvironmentService, -- Generates the modern city first so plots have anchors
    DataService,            -- Data layer before anything that reads profiles
    PlotService,            -- Plots depend on city anchors
    EconomyService,         -- Economy ticks depend on profiles + plots
    BusinessService,        -- Business logic registers industries
    BuildingService,        -- Construction depends on plots + business
    UpgradeService,
    EmployeeService,
    LeaderboardService,
    MonetizationService,
    ProfileService,         -- RemoteFunction endpoints last
    PrestigeService,
}

local function initializeServices()
    for _, service in ipairs(INIT_ORDER) do
        if service.Init then
            local ok, err = pcall(service.Init)
            if not ok then
                warn(("[ServerMain] Failed to init %s: %s"):format(tostring(service), tostring(err)))
            end
        end
    end
end

local function onPlayerAdded(player: Player)
    local profile = DataService.getProfile(player)
    if not profile then
        -- Data still loading or failed; give it a grace period before kicking
        task.delay(15, function()
            if player.Parent and not DataService.getProfile(player) then
                player:Kick("Your empire data could not be loaded. Please rejoin.")
            end
        end)
        return
    end
    PlotService.assignPlot(player)
end

local function onPlayerRemoving(player: Player)
    DataService.releaseProfile(player)
    PlotService.releasePlot(player)
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)

-- Handle players who joined before this script ran
for _, player in ipairs(Players:GetPlayers()) do
    task.spawn(onPlayerAdded, player)
end

initializeServices()
print("[ServerMain] Multiverse Empire Tycoon server initialized.")
