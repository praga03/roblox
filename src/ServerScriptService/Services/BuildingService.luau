--!strict
-- BuildingService: The hybrid building system. Handles construction,
-- server-authoritative placement validation, ownership checks, and the
-- procedural 3D building generator for every catalog entry.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared.Config.GameConfig)
local Network = require(Shared.Modules.Network)
local Formatters = require(Shared.Modules.Formatters)
local PlacementValidator = require(Shared.Modules.PlacementValidator)
local BuildingCatalog = require(Shared.Config.BuildingCatalog)

local DataService = require(script.Parent.DataService)
local PlotService = require(script.Parent.PlotService)
local EconomyService = require(script.Parent.EconomyService)
local BusinessService = require(script.Parent.BusinessService)
local UpgradeService = require(script.Parent.UpgradeService)

local BuildingService = {}

-- One store of each kind per player: duplicates are merged into levels on load
-- and rejected on placement. Stores grow via the MULTIPLY pad beside them.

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
-- `level` makes the store taller (up to +48%) so upgrades are visible in-world.
local function generateBuilding(buildingData, industryData, worldCFrame: CFrame, ownerName: string, level: number?): Model
    local model = Instance.new("Model")
    model.Name = buildingData.Id

    local levelNumber = math.max(level or 1, 1)
    local heightScale = 1 + math.min(levelNumber - 1, 12) * 0.04
    local hs = heightScale

    local size = buildingData.Size
    local primary = buildingData.PrimaryColor
    local secondary = buildingData.SecondaryColor

    -- Main body
    local body = Instance.new("Part")
    body.Name = "Body"
    body.Size = Vector3.new(size.X, size.Y * 0.75 * hs, size.Z)
    body.CFrame = worldCFrame * CFrame.new(0, size.Y * 0.375 * hs, 0)
    body.Color = primary
    body.Material = Enum.Material.SmoothPlastic
    body.Anchored = true
    body.Parent = model

    -- Glass upper section
    local upper = Instance.new("Part")
    upper.Name = "UpperGlass"
    upper.Size = Vector3.new(size.X * 0.92, size.Y * 0.25 * hs, size.Z * 0.92)
    upper.CFrame = worldCFrame * CFrame.new(0, size.Y * 0.875 * hs, 0)
    upper.Color = secondary
    upper.Material = Enum.Material.Glass
    upper.Transparency = 0.35
    upper.Anchored = true
    upper.Parent = model

    -- Roof cap
    local roof = Instance.new("Part")
    roof.Name = "Roof"
    roof.Size = Vector3.new(size.X * 0.96, 0.6, size.Z * 0.96)
    roof.CFrame = worldCFrame * CFrame.new(0, size.Y * hs + 0.3, 0)
    roof.Color = secondary
    roof.Material = Enum.Material.Metal
    roof.Anchored = true
    roof.Parent = model

    -- Entrance door
    local door = Instance.new("Part")
    door.Name = "Door"
    door.Size = Vector3.new(size.X * 0.3, size.Y * 0.4 * hs, 0.4)
    door.CFrame = worldCFrame * CFrame.new(0, size.Y * 0.2 * hs, size.Z / 2 + 0.2)
    door.Color = secondary
    door.Material = Enum.Material.Neon
    door.Anchored = true
    door.Parent = model

    -- Industry accent trim strips
    for _, xOffset in ipairs({ -1, 1 }) do
        local trim = Instance.new("Part")
        trim.Name = "Trim"
        trim.Size = Vector3.new(0.8, size.Y * 0.5 * hs, size.Z * 0.6)
        trim.CFrame = worldCFrame * CFrame.new(xOffset * size.X * 0.48, size.Y * 0.4 * hs, 0)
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
        worldCFrame * CFrame.new(0, size.Y * hs + 1.4, size.Z / 2 - 2),
        model
    )

    -- Level badge floating above the roof: "Lv.3 • x1.75"
    local multiplier = UpgradeService.getRevenueMultiplier(levelNumber)
    local levelBillboard = Instance.new("BillboardGui")
    levelBillboard.Name = "LevelBillboard"
    levelBillboard.Size = UDim2.fromScale(9, 2.2)
    levelBillboard.StudsOffset = Vector3.new(0, 3.2, 0)
    levelBillboard.AlwaysOnTop = false
    levelBillboard.MaxDistance = 140
    levelBillboard.Adornee = roof
    levelBillboard.Parent = roof

    local levelLabel = Instance.new("TextLabel")
    levelLabel.Name = "LevelLabel"
    levelLabel.Size = UDim2.fromScale(1, 1)
    levelLabel.BackgroundTransparency = 1
    levelLabel.Font = Enum.Font.GothamBlack
    levelLabel.TextScaled = true
    levelLabel.TextColor3 = Color3.fromRGB(255, 226, 120)
    levelLabel.TextStrokeTransparency = 0.2
    levelLabel.Text = ("Lv.%d  •  x%.2f income"):format(levelNumber, multiplier)
    levelLabel.Parent = levelBillboard

    return model
end

-- =====================================================================
-- MULTIPLY PAD (physical upgrade button next to each store)
-- =====================================================================

local function getBusinessCFrame(plot, business): CFrame
    local localPosition = Vector3.new(
        business.Position[1],
        business.Position[2],
        business.Position[3]
    )
    local worldPosition = PlotService.toWorldPosition(plot, localPosition)
    return CFrame.new(worldPosition) * CFrame.Angles(0, business.RotationY or 0, 0)
end

local function getPlayerFromHit(hit: Instance): Player?
    local node: Instance? = hit
    while node do
        if node:IsA("Model") then
            local player = Players:GetPlayerFromCharacter(node)
            if player then
                return player
            end
        end
        node = node.Parent
    end
    return nil
end

-- Update the pad's billboard text/color for the business's current level.
local function updatePadVisual(pad: Instance, business, buildingData)
    local billboard = pad:FindFirstChild("PadBillboard")
    local label = billboard and billboard:FindFirstChild("PadLabel")
    if not label then
        return
    end

    local level = math.max(business.Level or 1, 1)
    local multiplier = UpgradeService.getRevenueMultiplier(level)

    if level >= UpgradeService.MAX_LEVEL then
        pad.Color = Color3.fromRGB(110, 110, 120)
        label.Text = ("MAX LEVEL  Lv.%d  •  x%.2f income"):format(level, multiplier)
        return
    end

    local industryData = BusinessService.getIndustryData(buildingData.Industry)
    local cost = UpgradeService.getUpgradeCost(industryData.BaseUpgradeCost, level)
    local nextMultiplier = UpgradeService.getRevenueMultiplier(level + 1)

    pad.Color = Color3.fromRGB(60, 230, 120)
    label.Text = ("MULTIPLY  Lv.%d > Lv.%d  •  %s\nincome x%.2f > x%.2f"):format(
        level, level + 1, Formatters.formatCash(cost), multiplier, nextMultiplier
    )
end

local function createUpgradePad(plot, business, buildingData, structuresFolder: Folder): BasePart
    local baseCF = getBusinessCFrame(plot, business)

    -- Place the pad just in front of the store's door (+Z is the door side),
    -- clamped so it always stays on the plot foundation.
    local padCF = baseCF * CFrame.new(0, 0.25, buildingData.Size.Z / 2 + 3.5)
    local localPad = PlotService.toLocalPosition(plot, padCF.Position)
    local maxX = plot.Size.X / 2 - 3
    local maxZ = plot.Size.Z / 2 - 3
    local clampedLocal = Vector3.new(
        math.clamp(localPad.X, -maxX, maxX),
        localPad.Y,
        math.clamp(localPad.Z, -maxZ, maxZ)
    )

    local pad = Instance.new("Part")
    pad.Name = "UpgradePad_" .. buildingData.Id
    pad.Size = Vector3.new(4.5, 0.5, 4.5)
    pad.CFrame = CFrame.new(PlotService.toWorldPosition(plot, clampedLocal))
    pad.Material = Enum.Material.Neon
    pad.Anchored = true
    pad.CanCollide = true
    pad.TopSurface = Enum.SurfaceType.Smooth
    pad.BottomSurface = Enum.SurfaceType.Smooth
    pad.Parent = structuresFolder

    local billboard = Instance.new("BillboardGui")
    billboard.Name = "PadBillboard"
    billboard.Size = UDim2.fromScale(10, 3)
    billboard.StudsOffset = Vector3.new(0, 2.8, 0)
    billboard.AlwaysOnTop = true
    billboard.MaxDistance = 160
    billboard.Parent = pad

    local label = Instance.new("TextLabel")
    label.Name = "PadLabel"
    label.Size = UDim2.fromScale(1, 1)
    label.BackgroundTransparency = 1
    label.Font = Enum.Font.GothamBlack
    label.TextScaled = true
    label.TextColor3 = Color3.fromRGB(255, 255, 255)
    label.TextStrokeTransparency = 0.2
    label.Text = ""
    label.Parent = billboard

    updatePadVisual(pad, business, buildingData)

    -- Step on the pad to multiply the store (server-authoritative).
    pad.Touched:Connect(function(hit)
        local player = getPlayerFromHit(hit)
        if not player then
            return
        end
        if plot.OwnerUserId ~= player.UserId then
            return
        end
        UpgradeService.handleUpgrade(player, buildingData.Id)
    end)

    return pad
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

    -- ONE STORE OF EACH KIND: duplicates are not allowed; multiply the store
    -- you already own by stepping on the MULTIPLY pad beside it instead.
    if BusinessService.findBusiness(profile, buildingId) then
        return false, "You already own this store - step on its MULTIPLY pad to upgrade it"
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

    -- Construct the physical model + its MULTIPLY pad
    local structuresFolder = PlotService.getStructuresFolder(plot :: any)
    local model = generateBuilding(buildingData, nil, worldCFrame, player.DisplayName, 1)
    model.Parent = structuresFolder
    createUpgradePad(plot :: any, record, buildingData, structuresFolder)

    EconomyService.pushBalance(player)
    Network.getRemote("BuildingConstructed"):FireClient(player, buildingId, worldCFrame)
    Network.getRemote("Notification"):FireClient(
        player,
        buildingData.Name .. " constructed! Step on the green MULTIPLY pad in front of it to upgrade.",
        "success"
    )
end

-- Rebuild the building model + pad visuals for one business (after an upgrade).
function BuildingService.refreshBusiness(player: Player, buildingId: string)
    local profile = DataService.getProfileDirect(player)
    if not profile or not profile.PlotId then
        return
    end

    local plot = PlotService.getPlotById(profile.PlotId)
    if not plot or plot.OwnerUserId ~= player.UserId then
        return
    end

    local business = BusinessService.findBusiness(profile, buildingId)
    local buildingData = BuildingCatalog.Buildings[buildingId]
    if not business or not buildingData then
        return
    end

    local structuresFolder = PlotService.getStructuresFolder(plot)
    local baseCF = getBusinessCFrame(plot, business)
    local newModel = generateBuilding(buildingData, nil, baseCF, player.DisplayName, business.Level or 1)

    local existingModel = structuresFolder:FindFirstChild(buildingId)
    if existingModel then
        existingModel:Destroy()
    end
    newModel.Parent = structuresFolder

    -- Update the existing pad's label in place (do not recreate the pad:
    -- recreating it while the player stands on it could re-trigger Touched).
    local pad = structuresFolder:FindFirstChild("UpgradePad_" .. buildingId)
    if pad then
        updatePadVisual(pad, business, buildingData)
    else
        createUpgradePad(plot, business, buildingData, structuresFolder)
    end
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
            local baseCF = getBusinessCFrame(plot, business)
            local model = generateBuilding(buildingData, nil, baseCF, player.DisplayName, business.Level or 1)
            model.Parent = structuresFolder
            createUpgradePad(plot, business, buildingData, structuresFolder)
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
        end)
    end)
    print("[BuildingService] Building system ready.")
end

return BuildingService
