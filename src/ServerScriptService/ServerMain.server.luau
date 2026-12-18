--!strict
-- ServerMain: Server bootstrap. Initializes all services in dependency order
-- and wires the network endpoints. Single entry point for the server.

local ServerScriptService = game:GetService("ServerScriptService")
local Players = game:GetService("Players")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Network = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Modules"):WaitForChild("Network"))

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

-- Dependency injection: wire cross-service dependencies AFTER all requires
-- (breaks load-time require cycles cleanly, no lazy requires at call sites)
EconomyService.initDependencies(BusinessService, UpgradeService, EmployeeService)
BusinessService.setEconomy(EconomyService)
UpgradeService.setEconomy(EconomyService)
UpgradeService.setBuildingService(BuildingService)
EmployeeService.setEconomy(EconomyService)
PlotService.setBuildingService(BuildingService)
PrestigeService.setDependencies(PlotService, BuildingService)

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
    -- Create all RemoteEvents/Functions up front so they replicate to
    -- clients before client controllers run (prevents impostor-remote race).
    Network.ensureAll()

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
    -- Trigger the profile load (synchronous in Studio, async in production)
    DataService.getProfile(player)

    -- Wait (bounded) for the async profile load to finish before assigning a plot.
    local deadline = os.clock() + 20
    while os.clock() < deadline do
        if DataService.hasLoadFailed(player) then
            player:Kick("Your empire data could not be loaded. Please rejoin.")
            return
        end
        if DataService.isProfileReady(player) then
            break
        end
        task.wait(0.25)
    end

    if not DataService.isProfileReady(player) then
        player:Kick("Your empire data took too long to load. Please rejoin.")
        return
    end

    PlotService.assignPlot(player)

    local profile = DataService.getProfileDirect(player)
    print(("[ServerMain] Player %s joined (cash=%s, plot=%s)"):format(
        player.Name,
        tostring(profile and math.floor(profile.Cash)),
        tostring(profile and profile.PlotId)
    ))

    -- Client health check: the client HUD fires ClientReady on startup.
    -- If it never arrives, the client scripts are missing from the place
    -- (check Explorer: ReplicatedFirst > Client must contain ClientMain and
    -- the Controllers folder).
    task.delay(8, function()
        if player.Parent ~= nil and not EconomyService.isPlayerReady(player) then
            warn(("[ServerMain] WARNING: no ClientReady from %s after 8s - client scripts did not run. "):format(player.Name)
                .. "Check Explorer: ReplicatedFirst > Client must contain 'ClientMain' and 'Controllers'.")
        end
    end)
end

local function onPlayerRemoving(player: Player)
    DataService.releaseProfile(player)
    PlotService.releasePlot(player)
end

-- Initialize all services FIRST (plots, remotes, economy loop) so that any
-- player joining during startup finds a fully initialized world.
initializeServices()

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)

-- Handle players who joined before this script ran (now safe: services ready)
for _, player in ipairs(Players:GetPlayers()) do
    task.spawn(onPlayerAdded, player)
end

print("[ServerMain] Multiverse Empire Tycoon server initialized.")
