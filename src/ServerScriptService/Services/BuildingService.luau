--!strict
-- BuildingService: The hybrid building system. Handles construction,
-- server-authoritative placement validation, ownership checks, and the
-- procedural 3D building generator for every catalog entry.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared.Config.GameConfig)
local Network = require(Shared.Modules.Network)
local PlacementValidator = require(Shared.Modules.PlacementValidator)
local BuildingCatalog = require(Shared.Config.BuildingCatalog)

local DataService = require(script.Parent.DataService)
local PlotService = require(script.Parent.PlotService)
local EconomyService = require(script.Parent.EconomyService)
local BusinessService = require(script.Parent.BusinessService)

local BuildingService = {}

local recentRequests: { [number]: number } = {}

local function isRateLimited(userId: number): boolean
    local now = os.clock()
    local last = recentRequests[userId]
    if last and now - last < 0.25 then
        return true
    end
    recentRequests[userId] = now
    return false
end

-- =====================================================================
-- PROCEDURAL BUILDING GENERATOR
-- =====================================================================

local function addSign(name: string, text: string, color: Color3, size: Vector3, cframe: CFrame, parent: Instance)
    local sign = Instance.new("Part")
    sign.Name = name
    sign.Size = size
    sign.CFrame = cframe
    sign.Color = color
    sign.Material = Enum.Material.Neon
    sign.Anchored = true
    sign.Parent = parent

    local gui = Instance.new("BillboardGui")
    gui.Size = UDim2.fromScale(6, 1.6)
    gui.StudsOffset = Vector3.new(0, size.Y / 2 + 1.5, 0)
    gui.AlwaysOnTop = false
    gui.MaxDistance = 200
    gui.Parent = sign

    local label = Instance.new("TextLabel")
    label.Size = UDim2.fromScale(1, 1)
    label.BackgroundTransparency = 1
    label.Font = Enum.Font.GothamBlack
    label.TextScaled = true
    label.TextColor3 = Color3.fromRGB(255, 255, 255)
    label.TextStrokeTransparency = 0.3
    label.Text = text
    label.Parent = gui
end

-- Builds a structure model at the given world CFrame. Returns the model.
local function generateBuilding(buildingData, industryData, worldCFrame: CFrame, ownerName: string): Model
    local model = Instance.new("Model")
    model.Name = buildingData.Id

    local size = buildingData.Size
    local primary = buildingData.PrimaryColor
    local secondary = buildingData.SecondaryColor

    -- Main body
    local body = Instance.new("Part")
    body.Name = "Body"
    body.Size = Vector3.new(size.X, size.Y * 0.75, size.Z)
    body.CFrame = worldCFrame * CFrame.new(0, size.Y * 0.375, 0)
    body.Color = primary
    body.Material = Enum.Material.SmoothPlastic
    body.Anchored = true
    body.Parent = model

    -- Glass upper section
    local upper = Instance.new("Part")
    upper.Name = "UpperGlass"
    upper.Size = Vector3.new(size.X * 0.92, size.Y * 0.25, size.Z * 0.92)
    upper.CFrame = worldCFrame * CFrame.new(0, size.Y * 0.875, 0)
    upper.Color = secondary
    upper.Material = Enum.Material.Glass
    upper.Transparency = 0.35
    upper.Anchored = true
    upper.Parent = model

    -- Roof cap
    local roof = Instance.new("Part")
    roof.Name = "Roof"
    roof.Size = Vector3.new(size.X * 0.96, 0.6, size.Z * 0.96)
    roof.CFrame = worldCFrame * CFrame.new(0, size.Y + 0.3, 0)
    roof.Color = secondary
    roof.Material = Enum.Material.Metal
    roof.Anchored = true
    roof.Parent = model

    -- Entrance door
    local door = Instance.new("Part")
    door.Name = "Door"
    door.Size = Vector3.new(size.X * 0.3, size.Y * 0.4, 0.4)
    door.CFrame = worldCFrame * CFrame.new(0, size.Y * 0.2, size.Z / 2 + 0.2)
    door.Color = secondary
    door.Material = Enum.Material.Neon
    door.Anchored = true
    door.Parent = model

    -- Industry accent trim strips
    for _, xOffset in ipairs({ -1, 1 }) do
        local trim = Instance.new("Part")
        trim.Name = "Trim"
        trim.Size = Vector3.new(0.8, size.Y * 0.5, size.Z * 0.6)
        trim.CFrame = worldCFrame * CFrame.new(xOffset * size.X * 0.48, size.Y * 0.4, 0)
        trim.Color = secondary
        trim.Material = Enum.Material.Neon
        trim.Anchored = true
        trim.CanCollide = false
        trim.Parent = model
    end

    -- Business sign
    addSign(
        "BusinessSign",
        buildingData.Name,
        secondary,
        Vector3.new(size.X * 0.7, 0.8, 0.5),
        worldCFrame * CFrame.new(0, size.Y + 1.4, size.Z / 2 - 2),
        model
    )

    return model
end

-- =====================================================================
-- PLACEMENT LOGIC
-- =====================================================================

-- Collect the placed-building footprint list for a player's plot.
local function getExistingFootprints(plot): { { position: Vector3, size: Vector3 } }
    local footprints = {}
    local profile
    for _, player in ipairs(Players:GetPlayers()) do
        profile = DataService.getProfileDirect(player)
        if profile and profile.PlotId == plot.Id then
            break
        else
            profile = nil
        end
    end

    if not profile then
        return footprints
    end

    for _, business in ipairs(profile.OwnedBusinesses) do
        local buildingData = BuildingCatalog.Buildings[business.BuildingId]
        if buildingData then
            table.insert(footprints, {
                position = Vector3.new(
                    business.Position[1],
                    business.Position[2],
                    business.Position[3]
                ),
                size = buildingData.Size,
            })
        end
    end
    return footprints
end

-- Server-authoritative placement validation.
-- positionCFrame must be in WORLD space; conversion to plot-local happens here.
function BuildingService.validatePlacement(player: Player, buildingId: string, worldCFrame: CFrame): (boolean, string?)
    local buildingData = BuildingCatalog.Buildings[buildingId]
    if not buildingData then
        return false, "Unknown building"
    end

    local profile = DataService.getProfileDirect(player)
    if not profile or not profile.PlotId then
        return false, "Claim a plot first"
    end

    -- OWNERSHIP GUARD: player must own the plot they are building on.
    local plot = PlotService.getPlotById(profile.PlotId)
    if not plot or plot.OwnerUserId ~= player.UserId then
        return false, "You do not own this plot"
    end

    -- Industry must be unlocked
    if not table.find(profile.UnlockedIndustries, buildingData.Industry) then
        return false, "Industry not unlocked"
    end

    local localPosition = PlotService.toLocalPosition(plot, worldCFrame.Position)

    -- Rotate building size according to Y rotation
    local rotatedSize = buildingData.Size
    local rotationY = select(2, worldCFrame:ToOrientation())
    local angle = math.abs(rotationY) % math.pi
    if angle > math.pi / 4 and angle < 3 * math.pi / 4 then
        rotatedSize = Vector3.new(buildingData.Size.Z, buildingData.Size.Y, buildingData.Size.X)
    end

    local existing = getExistingFootprints(plot)
    local valid, reason = PlacementValidator.validatePlacement(
        plot.Size,
        rotatedSize,
        localPosition,
        existing
    )

    if not valid then
        return false, reason
    end

    -- Affordability
    if (DataService.getProfileDirect(player) :: any).Cash < buildingData.BaseCost then
        return false, "Not enough cash"
    end

    return true
end

function BuildingService.handlePurchaseBuilding(player: Player, buildingId: string, worldCFrame: CFrame)
    if typeof(buildingId) ~= "string" or typeof(worldCFrame) ~= "CFrame" then
        return
    end

    if isRateLimited(player.UserId) then
        return
    end

    local valid, reason = BuildingService.validatePlacement(player, buildingId, worldCFrame)
    if not valid then
        Network.getRemote("Notification"):FireClient(player, reason or "Invalid placement", "error")
        return
    end

    local buildingData = BuildingCatalog.Buildings[buildingId]
    local profile = DataService.getProfileDirect(player) :: any
    local plot = PlotService.getPlotById(profile.PlotId :: number)

    -- Charge
    if not EconomyService.trySpend(player, buildingData.BaseCost) then
        return
    end

    -- Register in profile (plot-local position for persistence)
    local localPosition = PlotService.toLocalPosition(plot :: any, worldCFrame.Position)
    local _, rotationY = worldCFrame:ToOrientation()

    local record = {
        BuildingId = buildingId,
        Industry = buildingData.Industry,
        Level = 1,
        Position = { localPosition.X, localPosition.Y, localPosition.Z },
        RotationY = rotationY,
    }
    table.insert(profile.OwnedBusinesses, record)

    -- Construct the physical model
    local model = generateBuilding(buildingData, nil, worldCFrame, player.DisplayName)
    model.Parent = PlotService.getStructuresFolder(plot :: any)

    EconomyService.pushBalance(player)
    Network.getRemote("BuildingConstructed"):FireClient(player, buildingId, worldCFrame)
    Network.getRemote("Notification"):FireClient(
        player,
        buildingData.Name .. " constructed! Generating " .. buildingData.RevenuePerSec .. "/s",
        "success"
    )
end

-- Rebuild physical structures from profile data (used on plot claim/load).
function BuildingService.restoreStructures(player: Player)
    local profile = DataService.getProfileDirect(player)
    if not profile or not profile.PlotId then
        return
    end

    local plot = PlotService.getPlotById(profile.PlotId)
    if not plot or plot.OwnerUserId ~= player.UserId then
        return
    end

    local structuresFolder = PlotService.getStructuresFolder(plot)
    structuresFolder:ClearAllChildren()

    for _, business in ipairs(profile.OwnedBusinesses) do
        local buildingData = BuildingCatalog.Buildings[business.BuildingId]
        if buildingData then
            local localPosition = Vector3.new(
                business.Position[1],
                business.Position[2],
                business.Position[3]
            )
            local worldPosition = PlotService.toWorldPosition(plot, localPosition)
            local worldCFrame = CFrame.new(worldPosition) * CFrame.Angles(0, business.RotationY or 0, 0)
            local model = generateBuilding(buildingData, nil, worldCFrame, player.DisplayName)
            model.Parent = structuresFolder
        end
    end
end

function BuildingService.Init()
    Network.getRemote("RequestPurchaseBuilding").OnServerEvent:Connect(function(player, buildingId, cframe)
        if typeof(buildingId) ~= "string" or typeof(cframe) ~= "CFrame" then
            return
        end
        task.spawn(function()
            BuildingService.handlePurchaseBuilding(player, buildingId, cframe)
            -- Restore any structures on first construction to sync visuals
            BuildingService.restoreStructures(player)
        end)
    end)
    print("[BuildingService] Building system ready.")
end

return BuildingService
