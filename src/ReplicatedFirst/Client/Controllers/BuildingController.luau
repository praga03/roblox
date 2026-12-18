--!strict
-- BuildingController: Hybrid building placement. Displays the building
-- catalog, renders a client-side ghost preview that snaps to grid, colors
-- green/red based on shared placement validation, and submits the final
-- placement to the server for authoritative validation.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Network = require(Shared.Modules.Network)
local GameConfig = require(Shared.Config.GameConfig)
local BuildingCatalog = require(Shared.Config.BuildingCatalog)
local PlacementValidator = require(Shared.Modules.PlacementValidator)
local Formatters = require(Shared.Modules.Formatters)

local UIController = require(script.Parent.UIController)
local PlotController = require(script.Parent.PlotController)
local EconomyHUDController = require(script.Parent.EconomyHUDController)

local player = Players.LocalPlayer
local camera = Workspace.CurrentCamera

local BuildingController = {}

-- State
local catalogModal: Frame? = nil
local catalogScroll: ScrollingFrame? = nil
local ghostModel: Model? = nil
local activeBuildingId: string? = nil
local placementActive: boolean = false
local currentRotation: number = 0
local mouseHit: Vector3? = nil

local VALID_COLOR = Color3.fromRGB(80, 255, 120)
local INVALID_COLOR = Color3.fromRGB(255, 80, 80)

-- =====================================================================
-- GHOST PREVIEW
-- =====================================================================

local function destroyGhost()
    if ghostModel then
        ghostModel:Destroy()
        ghostModel = nil
    end
end

local function createGhost(buildingId: string)
    destroyGhost()
    local buildingData = BuildingCatalog.Buildings[buildingId]
    if not buildingData then
        return
    end

    local model = Instance.new("Model")
    model.Name = "GhostPreview"

    local function ghostPart(size: Vector3, offset: Vector3, color: Color3): Part
        local part = Instance.new("Part")
        part.Size = size
        part.Color = color
        part.Material = Enum.Material.ForceField
        part.Transparency = 0.55
        part.Anchored = true
        part.CanCollide = false
        part.CastShadow = false
        part.CFrame = CFrame.new(0, -1000, 0) -- hidden until first placement update
        part.Parent = model
        return part
    end

    ghostPart(buildingData.Size, Vector3.new(0, buildingData.Size.Y / 2, 0), VALID_COLOR)
    ghostPart(
        Vector3.new(buildingData.Size.X * 0.5, 0.2, buildingData.Size.Z * 0.5),
        Vector3.new(0, 0.1, 0),
        VALID_COLOR
    )

    model.Parent = Workspace
    ghostModel = model
end

local function updateGhost()
    if not placementActive or not ghostModel or not activeBuildingId then
        return
    end

    local buildingData = BuildingCatalog.Buildings[activeBuildingId]
    if not buildingData then
        return
    end

    -- Raycast from camera through mouse to find surface
    local mouseLocation = UserInputService:GetMouseLocation()
    local ray = camera:ViewportPointToRay(mouseLocation.X, mouseLocation.Y)
    local raycastParams = RaycastParams.new()
    raycastParams.FilterType = Enum.RaycastFilterType.Exclude
    raycastParams.FilterDescendantsInstances = { ghostModel, player.Character }

    local result = Workspace:Raycast(ray.Origin, ray.Direction * 500, raycastParams)
    if not result then
        return
    end

    -- Snap to grid
    local snapped = PlacementValidator.snapToGrid(result.Position)
    local worldCFrame = CFrame.new(snapped) * CFrame.Angles(0, currentRotation, 0)

    -- Validate against assigned plot
    local plotCenter = PlotController.getPlotCenter()
    local plotId = PlotController.getAssignedPlotId()
    local valid = false
    local reason = "Claim a plot first!"

    if plotCenter and plotId then
        local plotFolder = Workspace:FindFirstChild("Plots") and Workspace.Plots:FindFirstChild("Plot_" .. plotId)
        if plotFolder then
            local foundation = plotFolder:FindFirstChild("Foundation")
            if foundation then
                local plotSize = foundation.Size
                local localPosition = plotCenter:PointToObjectSpace(snapped)

                -- Gather existing structures on this plot
                local existingFootprints = {}
                local structures = plotFolder:FindFirstChild("Structures")
                if structures then
                    for _, structureModel in ipairs(structures:GetChildren()) do
                        if structureModel:IsA("Model") and structureModel.PrimaryPart then
                            local bodyPart = structureModel:FindFirstChild("Body")
                            if bodyPart then
                                table.insert(existingFootprints, {
                                    position = plotCenter:PointToObjectSpace(bodyPart.Position),
                                    size = bodyPart.Size,
                                })
                            end
                        end
                    end
                end

                -- Rotate footprint with the same rule the server uses
                local rotatedSize = buildingData.Size
                local angle = math.abs(currentRotation) % math.pi
                if angle > math.pi / 4 and angle < 3 * math.pi / 4 then
                    rotatedSize = Vector3.new(buildingData.Size.Z, buildingData.Size.Y, buildingData.Size.X)
                end

                valid, reason = PlacementValidator.validatePlacement(
                    plotSize,
                    rotatedSize,
                    localPosition,
                    existingFootprints
                )
            end
        end
    end

    -- Color ghost based on validity
    local color = valid and VALID_COLOR or INVALID_COLOR
    for _, part in ipairs(ghostModel:GetChildren()) do
        if part:IsA("Part") then
            part.Color = color
        end
    end

    -- Position ghost (slightly above ground)
    ghostModel:PivotTo(worldCFrame * CFrame.new(0, buildingData.Size.Y / 2 + 0.1, 0))
    mouseHit = snapped
end

-- =====================================================================
-- SUBMIT PLACEMENT
-- =====================================================================

local function confirmPlacement()
    if not placementActive or not activeBuildingId or not mouseHit then
        return
    end

    local worldCFrame = CFrame.new(mouseHit) * CFrame.Angles(0, currentRotation, 0)
    Network.getRemote("RequestPurchaseBuilding"):FireServer(activeBuildingId, worldCFrame)
end

local function cancelPlacement()
    placementActive = false
    activeBuildingId = nil
    destroyGhost()
end

-- =====================================================================
-- CATALOG MODAL UI
-- =====================================================================

-- Ask the server which businesses the player already owns (one per kind).
local function fetchOwnedMap(): { [string]: number }
    local owned: { [string]: number } = {}
    local ok, profileData = pcall(function()
        return Network.getRemoteFunction("GetProfileState"):InvokeServer()
    end)
    if ok and type(profileData) == "table" and type(profileData.OwnedBusinesses) == "table" then
        for _, business in ipairs(profileData.OwnedBusinesses) do
            if type(business) == "table" and type(business.BuildingId) == "string" then
                owned[business.BuildingId] = business.Level or 1
            end
        end
    end
    return owned
end

-- (Re)build the catalog cards from the current server state.
local function populateCatalog()
    local modal = catalogModal
    local scroll = catalogScroll
    if not modal or not scroll or not modal.Parent then
        return
    end

    local theme = UIController.getTheme()

    local oldChildren = table.clone(scroll:GetChildren())
    for _, child in ipairs(oldChildren) do
        if not child:IsA("UIListLayout") then
            child:Destroy()
        end
    end

    local owned = fetchOwnedMap()

    local orderedBuildings = {}
    for _, buildingData in pairs(BuildingCatalog.Buildings) do
        table.insert(orderedBuildings, buildingData)
    end
    table.sort(orderedBuildings, function(a, b)
        if a.Industry ~= b.Industry then
            return a.Industry < b.Industry
        end
        return a.BaseCost < b.BaseCost
    end)

    for index, buildingData in ipairs(orderedBuildings) do
        local ownedLevel = owned[buildingData.Id]
        local isOwned = ownedLevel ~= nil

        local card = UIController.createStyledFrame(scroll, {
            Name = buildingData.Id,
            Size = UDim2.new(1, -8, 0, 64),
            Color = theme.Surface,
            Stroke = true,
            StrokeColor = isOwned and theme.Success or buildingData.SecondaryColor,
            StrokeTransparency = 0.5,
            CornerRadius = 10,
            LayoutOrder = index,
        })

        UIController.createTextLabel(card, {
            Size = UDim2.new(0.55, 0, 0, 22),
            Position = UDim2.new(0, 12, 0, 8),
            Text = buildingData.Name .. (isOwned and ("  [Lv." .. tostring(ownedLevel) .. "]") or ""),
            Font = Enum.Font.GothamBold,
            TextSize = 15,
            TextColor = theme.TextPrimary,
        })

        UIController.createTextLabel(card, {
            Size = UDim2.new(0.55, 0, 0, 30),
            Position = UDim2.new(0, 12, 0, 30),
            Text = buildingData.Description .. "  •  " .. Formatters.formatRate(buildingData.RevenuePerSec),
            Font = Enum.Font.Gotham,
            TextSize = 11,
            TextColor = theme.TextSecondary,
            TextWrapped = true,
        })

        if isOwned then
            UIController.createButton(card, {
                Size = UDim2.new(0, 130, 0, 36),
                Position = UDim2.new(1, -142, 0.5, 0),
                AnchorPoint = Vector2.new(0, 0.5),
                Text = "OWNED  Lv." .. tostring(ownedLevel),
                Color = theme.Success,
                TextColor = Color3.fromRGB(10, 25, 15),
                Font = Enum.Font.GothamBold,
                TextSize = 11,
                CornerRadius = 8,
                OnClick = function()
                    EconomyHUDController.showNotification(
                        "Only one of each store - step on its green MULTIPLY pad to upgrade it!",
                        "info"
                    )
                end,
            })
        else
            UIController.createButton(card, {
                Size = UDim2.new(0, 110, 0, 36),
                Position = UDim2.new(1, -122, 0.5, 0),
                AnchorPoint = Vector2.new(0, 0.5),
                Text = "BUY  " .. Formatters.formatCash(buildingData.BaseCost),
                Color = buildingData.SecondaryColor,
                Font = Enum.Font.GothamBold,
                TextSize = 12,
                CornerRadius = 8,
                OnClick = function()
                    modal.Visible = false
                    activeBuildingId = buildingData.Id
                    currentRotation = 0
                    placementActive = true
                    createGhost(buildingData.Id)

                    EconomyHUDController.showNotification(
                        "Click to place • R to rotate • X to cancel",
                        "info"
                    )
                end,
            })
        end
    end
end

function BuildingController.toggleCatalogModal()
    if catalogModal and catalogModal.Parent then
        if catalogModal.Visible then
            catalogModal.Visible = false
            cancelPlacement()
        else
            populateCatalog()
            catalogModal.Visible = true
        end
        return
    end

    local screenGui = UIController.getScreenGui()
    if not screenGui then
        return
    end

    local theme = UIController.getTheme()

    local modal = UIController.createStyledFrame(screenGui, {
        Name = "CatalogModal",
        Size = UDim2.new(0, 640, 0, 480),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        AnchorPoint = Vector2.new(0.5, 0.5),
        Color = theme.Background,
        Stroke = true,
        StrokeColor = theme.Accent,
        CornerRadius = 14,
    })
    catalogModal = modal

    -- Header
    UIController.createTextLabel(modal, {
        Size = UDim2.new(1, -32, 0, 40),
        Position = UDim2.new(0, 16, 0, 12),
        Text = "BUILD CATALOG",
        Font = Enum.Font.GothamBlack,
        TextSize = 20,
        TextColor = theme.Accent,
    })

    -- Hint: one store of each kind, upgrade via the physical pad
    UIController.createTextLabel(modal, {
        Name = "CatalogHint",
        Size = UDim2.new(1, -32, 0, 20),
        Position = UDim2.new(0, 16, 0, 52),
        Text = "One store of each kind • Step on the green MULTIPLY pad in front of a store to upgrade it",
        Font = Enum.Font.Gotham,
        TextSize = 12,
        TextColor = theme.TextSecondary,
    })

    UIController.createButton(modal, {
        Name = "CloseButton",
        Size = UDim2.new(0, 32, 0, 32),
        Position = UDim2.new(1, -44, 0, 12),
        Text = "X",
        Color = theme.Danger,
        CornerRadius = 8,
        TextSize = 14,
        OnClick = function()
            modal.Visible = false
            cancelPlacement()
        end,
    })

    -- Scrolling building list
    local scroll = Instance.new("ScrollingFrame")
    scroll.Name = "BuildingList"
    scroll.Size = UDim2.new(1, -32, 1, -100)
    scroll.Position = UDim2.new(0, 16, 0, 84)
    scroll.BackgroundTransparency = 1
    scroll.BorderSizePixel = 0
    scroll.ScrollBarThickness = 6
    scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    scroll.Parent = modal
    catalogScroll = scroll

    local layout = Instance.new("UIListLayout")
    layout.Padding = UDim.new(0, 8)
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Parent = scroll

    populateCatalog()
    modal.Visible = true
end

-- =====================================================================
-- INPUT HANDLING
-- =====================================================================

local function onInput(input: InputObject, gameProcessed: boolean)
    if gameProcessed then
        return
    end

    if not placementActive then
        return
    end

    if input.KeyCode == Enum.KeyCode.R then
        currentRotation = PlacementValidator.snapRotation(currentRotation + math.rad(45))
    elseif input.KeyCode == Enum.KeyCode.X then
        cancelPlacement()
    elseif input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        confirmPlacement()
    end
end

function BuildingController.Init(playerGui: PlayerGui)
    UserInputService.InputBegan:Connect(onInput)

    RunService.RenderStepped:Connect(function()
        if placementActive then
            updateGhost()
        end
    end)

    -- Listen for server confirmation
    Network.getRemote("BuildingConstructed").OnClientEvent:Connect(function(buildingId, cframe)
        -- Keep placement mode active for rapid multi-building sessions
        -- but refresh ghost since validation state changed
        if placementActive and activeBuildingId then
            createGhost(activeBuildingId)
        end
    end)

    print("[BuildingController] Building system ready.")
end

return BuildingController
