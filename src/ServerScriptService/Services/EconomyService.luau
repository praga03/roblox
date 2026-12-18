--!strict
-- EconomyService: Server-authoritative currency engine.
-- The ONLY place where cash is added or deducted. Clients can never
-- submit balances — they only receive updates.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared.Config.GameConfig)
local Network = require(Shared.Modules.Network)
local Formatters = require(Shared.Modules.Formatters)

local DataService = require(script.Parent.DataService)

local EconomyService = {}

-- Injected by ServerMain after all services are required (breaks load-time cycles)
local BusinessService = nil
local UpgradeService = nil
local EmployeeService = nil

function EconomyService.initDependencies(business, upgrade, employee)
    BusinessService = business
    UpgradeService = upgrade
    EmployeeService = employee
end

-- Track players whose clients have completed initialization
-- (prevents firing BalanceUpdated before client listener is connected)
local playersReady: { [Player]: boolean } = {}

function EconomyService.markPlayerReady(player: Player)
    playersReady[player] = true
    -- Push initial balance immediately
    EconomyService.pushBalance(player)
end

function EconomyService.unmarkPlayerReady(player: Player)
    playersReady[player] = nil
end

function EconomyService.isPlayerReady(player: Player): boolean
    return playersReady[player] == true
end

local lastTick = os.clock()

-- Calculate a player's total income per second from all their businesses.
function EconomyService.calculateIncomePerSecond(player: Player): number
    local profile = DataService.getProfileDirect(player)
    if not profile then
        return 0
    end

    local total = 0
    for _, business in ipairs(profile.OwnedBusinesses) do
        local buildingData = BusinessService.getBuildingData(business.BuildingId)
        if buildingData then
            local upgradeMultiplier = UpgradeService.getRevenueMultiplier(business.Level)
            local employeeBonus = EmployeeService.getBusinessEmployeeBonus(profile, business.BuildingId)
            total += buildingData.RevenuePerSec * upgradeMultiplier * (1 + employeeBonus)
        end
    end

    -- Prestige global bonus
    local prestigeBonus = 1 + profile.PrestigeLevel * GameConfig.PrestigeBonusPerPoint
    total *= prestigeBonus

    return total
end

-- Server-authoritative expense calculation: employee wages per second.
function EconomyService.calculateExpensesPerSecond(player: Player): number
    local profile = DataService.getProfileDirect(player)
    if not profile then
        return 0
    end

    local wages = 0
    for _, employee in ipairs(profile.Employees) do
        local buildingData = BusinessService.getBuildingData(employee.BuildingId)
        if buildingData then
            local industryData = BusinessService.getIndustryData(buildingData.Industry)
            if industryData then
                for _, role in ipairs(industryData.Employees) do
                    if role.Id == employee.RoleId then
                        wages += role.SalaryPerTick
                        break
                    end
                end
            end
        end
    end
    return wages
end

function EconomyService.addCash(player: Player, amount: number, trackLifetime: boolean?)
    if amount <= 0 then
        return
    end
    DataService.updateProfile(player, function(profile)
        profile.Cash += amount
        if trackLifetime ~= false then
            profile.LifetimeEarnings += amount
            profile.Reputation += math.floor(amount / GameConfig.ReputationCashRatio)
        end
    end)
    EconomyService.pushBalance(player)
end

function EconomyService.trySpend(player: Player, amount: number): boolean
    local profile = DataService.getProfileDirect(player)
    if not profile then
        return false
    end

    if profile.Cash < amount then
        Network.getRemote("Notification"):FireClient(player, "Not enough cash!", "error")
        return false
    end

    profile.Cash -= amount
    EconomyService.pushBalance(player)
    return true
end

-- Push the current balance to a specific client (only if client is ready).
function EconomyService.pushBalance(player: Player)
    if not playersReady[player] then
        return
    end
    local profile = DataService.getProfileDirect(player)
    if not profile then
        return
    end
    local income = EconomyService.calculateIncomePerSecond(player)
    Network.getRemote("BalanceUpdated"):FireClient(player, profile.Cash, income)
end

-- Core economic tick: passive income, wage deductions, leaderboard tracking.
function EconomyService.startLoop()
    task.spawn(function()
        while true do
            task.wait(GameConfig.IncomeTickRate)
            local now = os.clock()
            local deltaTime = now - lastTick
            lastTick = now

            for _, player in ipairs(Players:GetPlayers()) do
                local profile = DataService.getProfileDirect(player)
                if not profile then
                    continue
                end

                local income = EconomyService.calculateIncomePerSecond(player) * deltaTime
                local expenses = EconomyService.calculateExpensesPerSecond(player) * deltaTime
                local net = income - expenses

                if net ~= 0 then
                    profile.Cash += net
                    if net > 0 then
                        profile.LifetimeEarnings += net
                        profile.Reputation += net / GameConfig.ReputationCashRatio
                    end
                end

                -- Only push balance if client has initialized its listener
                EconomyService.pushBalance(player)
            end
        end
    end)
end

function EconomyService.Init()
    EconomyService.startLoop()

    -- Client signals when its HUD listeners are connected
    Network.getRemote("ClientReady").OnServerEvent:Connect(function(player)
        print(("[EconomyService] ClientReady from %s - client HUD connected."):format(player.Name))
        EconomyService.markPlayerReady(player)
    end)

    -- Clean up when player leaves
    Players.PlayerRemoving:Connect(function(player)
        EconomyService.unmarkPlayerReady(player)
    end)

    print("[EconomyService] Server-authoritative economy loop started.")
end

return EconomyService
