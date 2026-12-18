--!strict
-- EmployeeService: Hiring staff, wage deductions, and efficiency bonuses.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Network = require(Shared.Modules.Network)

local DataService = require(script.Parent.DataService)
local BusinessService = require(script.Parent.BusinessService)

local EmployeeService = {}

-- Injected by ServerMain after all services are required (breaks load-time cycles)
local EconomyService = nil

function EmployeeService.setEconomy(economy)
    EconomyService = economy
end

local MAX_EMPLOYEES_PER_BUILDING = 3

-- Total employee revenue bonus for a specific business (sum of role bonuses).
function EmployeeService.getBusinessEmployeeBonus(profile, buildingId: string): number
    local bonus = 0
    for _, employee in ipairs(profile.Employees) do
        if employee.BuildingId == buildingId then
            local buildingData = BusinessService.getBuildingData(employee.BuildingId)
            if buildingData then
                local industryData = BusinessService.getIndustryData(buildingData.Industry)
                if industryData then
                    for _, role in ipairs(industryData.Employees) do
                        if role.Id == employee.RoleId then
                            bonus += role.RevenueMultiplierBonus
                            break
                        end
                    end
                end
            end
        end
    end
    return bonus
end

function EmployeeService.handleHire(player: Player, buildingId: string, roleId: string)
    if type(buildingId) ~= "string" or type(roleId) ~= "string" then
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

    -- Count employees already at this building
    local count = 0
    for _, employee in ipairs(profile.Employees) do
        if employee.BuildingId == buildingId then
            count += 1
            if employee.RoleId == roleId then
                Network.getRemote("Notification"):FireClient(player, "Role already filled!", "warn")
                return
            end
        end
    end

    if count >= MAX_EMPLOYEES_PER_BUILDING then
        Network.getRemote("Notification"):FireClient(player, "All positions filled!", "warn")
        return
    end

    local industryData = BusinessService.getIndustryData(buildingData.Industry)
    local roleData = nil
    for _, role in ipairs(industryData.Employees) do
        if role.Id == roleId then
            roleData = role
            break
        end
    end

    if not roleData then
        Network.getRemote("Notification"):FireClient(player, "Unknown role!", "error")
        return
    end

    if not EconomyService.trySpend(player, roleData.HireCost) then
        return
    end

    table.insert(profile.Employees, {
        BuildingId = buildingId,
        RoleId = roleId,
    })

    EconomyService.pushBalance(player)
    Network.getRemote("Notification"):FireClient(
        player,
        ("%s hired as %s!"):format(roleData.Title, buildingData.Name),
        "success"
    )
end

function EmployeeService.Init()
    Network.getRemote("RequestHireEmployee").OnServerEvent:Connect(function(player, buildingId, roleId)
        if type(buildingId) ~= "string" or type(roleId) ~= "string" then
            return
        end
        EmployeeService.handleHire(player, buildingId, roleId)
    end)
    print("[EmployeeService] Ready.")
end

return EmployeeService
