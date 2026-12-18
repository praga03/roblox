--!strict
-- PlotService: Manages plot creation, automatic assignment, ownership,
-- visual claim pads, and anti-encroachment. One plot per player, released
-- when the player leaves.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared.Config.GameConfig)
local Network = require(Shared.Modules.Network)

local DataService = require(script.Parent.DataService)
local CityEnvironmentService = require(script.Parent.CityEnvironmentService)

local PlotService = {}

-- Injected by ServerMain after all services are required (breaks load-time cycles)
local BuildingService = nil

function PlotService.setBuildingService(service)
    BuildingService = service
end

export type Plot = {
    Id: number,
    OwnerUserId: number?,
    OwnerName: string?,
    CenterCFrame: CFrame,
    Size: Vector3,
    Folder: Folder,
    ClaimPad: BasePart?,
    Billboard: BillboardGui?,
    WallsVisible: boolean,
}

local plots: { Plot } = {}
local plotsFolder: Folder

local function createBillboard(plot: Plot)
    local billboard = Instance.new("BillboardGui")
    billboard.Name = "OwnerBillboard"
    billboard.Size = UDim2.fromScale(14, 3.5)
    billboard.StudsOffset = Vector3.new(0, 14, 0)
    billboard.AlwaysOnTop = true
    billboard.MaxDistance = 320

    local label = Instance.new("TextLabel")
    label.Name = "OwnerLabel"
    label.Size = UDim2.fromScale(1, 1)
    label.BackgroundTransparency = 1
    label.Font = Enum.Font.GothamBold
    label.TextScaled = true
    label.TextColor3 = Color3.fromRGB(255, 255, 255)
    label.TextStrokeTransparency = 0.2
    label.Text = "UNCLAIMED PLOT"

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 8)
    corner.Parent = label

    label.Parent = billboard
    billboard.Parent = plot.Folder
    plot.Billboard = billboard
end

local function createClaimPad(plot: Plot): BasePart
    local pad = Instance.new("Part")
    pad.Name = "ClaimPad"
    pad.Size = Vector3.new(8, 0.6, 8)
    pad.CFrame = plot.CenterCFrame * CFrame.new(0, 0.8, plot.Size.Z / 2 - 10)
    pad.Color = Color3.fromRGB(80, 220, 120)
    pad.Material = Enum.Material.Neon
    pad.Anchored = true
    pad.Parent = plot.Folder

    local prompt = Instance.new("ProximityPrompt")
    prompt.ActionText = "Claim Plot"
    prompt.ObjectText = "Multiverse Empire"
    prompt.HoldDuration = 0.6
    prompt.MaxActivationDistance = 14
    prompt.RequiresLineOfSight = false
    prompt.Parent = pad

    prompt.Triggered:Connect(function(player)
        PlotService.handleClaimRequest(player)
    end)

    return pad
end

local function createPlot(id: number, index: number): Plot
    local lane = (index % 2 == 0) and 1 or -1
    local row = math.floor((index - 1) / 2)
    local spacing = GameConfig.PlotSize.Z + GameConfig.PlotSpacers

    local x = lane * (GameConfig.PlotSize.X / 2 + 34)
    local z = -row * spacing

    local centerCFrame = CFrame.new(x, 0.25, z)

    local folder = Instance.new("Folder")
    folder.Name = "Plot_" .. tostring(id)
    folder.Parent = plotsFolder

    -- Plot foundation
    local foundation = Instance.new("Part")
    foundation.Name = "Foundation"
    foundation.Size = GameConfig.PlotSize
    foundation.CFrame = centerCFrame
    foundation.Color = Color3.fromRGB(180, 180, 175)
    foundation.Material = Enum.Material.Concrete
    foundation.Anchored = true
    foundation.Parent = folder

    -- Border outline (visual only)
    local border = Instance.new("SelectionBox")
    border.Name = "Border"
    border.Adornee = foundation
    border.Color3 = Color3.fromRGB(255, 255, 255)
    border.LineThickness = 0.08
    border.SurfaceTransparency = 1
    border.Transparency = 0.4
    border.Parent = folder

    local plot: Plot = {
        Id = id,
        OwnerUserId = nil,
        OwnerName = nil,
        CenterCFrame = centerCFrame,
        Size = GameConfig.PlotSize,
        Folder = folder,
        ClaimPad = nil :: BasePart?,
        Billboard = nil,
        WallsVisible = true,
    }

    plot.ClaimPad = createClaimPad(plot)
    createBillboard(plot)

    return plot
end
function PlotService.handleClaimRequest(player: Player)
    local profile = DataService.getProfileDirect(player)
    if not profile then
        Network.getRemote("Notification"):FireClient(player, "Your data is still loading...", "warn")
        return
    end

    if profile.PlotId then
        Network.getRemote("Notification"):FireClient(player, "You already own a plot!", "warn")
        return
    end

    local plot = PlotService.getFirstUnclaimedPlot()
    if not plot then
        Network.getRemote("Notification"):FireClient(player, "All plots are claimed!", "error")
        return
    end

    PlotService.claimPlot(player, plot)
end

function PlotService.claimPlot(player: Player, plot: Plot)
    plot.OwnerUserId = player.UserId
    plot.OwnerName = player.Name

    DataService.updateProfile(player, function(profile)
        profile.PlotId = plot.Id
    end)

    if plot.ClaimPad then
        plot.ClaimPad:Destroy()
        plot.ClaimPad = nil
    end

    if plot.Billboard and plot.Billboard:FindFirstChild("OwnerLabel") then
        plot.Billboard.OwnerLabel.Text = player.DisplayName .. "'s Empire"
        plot.Billboard.OwnerLabel.TextColor3 = Color3.fromRGB(120, 255, 160)
    end

    Network.getRemote("PlotAssigned"):FireClient(player, plot.Id, plot.CenterCFrame, plot.Size)
    Network.getRemote("Notification"):FireClient(player, "Plot claimed! Build your empire!", "success")

    -- Restore any persisted structures onto the plot (returning players)
    task.spawn(function()
        BuildingService.restoreStructures(player)
    end)
end

-- Automatically assigns an unclaimed plot to a player on join.
-- Also re-syncs the client when the player already owns a plot (respawn/rejoin).
function PlotService.assignPlot(player: Player)
    local profile = DataService.getProfileDirect(player)
    if not profile then
        return false
    end

    -- Player already owns a plot in this session: re-sync client state only.
    if profile.PlotId then
        local existing = PlotService.getPlotById(profile.PlotId)
        if existing and existing.OwnerUserId == player.UserId then
            Network.getRemote("PlotAssigned"):FireClient(player, existing.Id, existing.CenterCFrame, existing.Size)
            return true
        end
        -- Profile references a plot that was lost (edge case): clear stale reference.
        profile.PlotId = nil
    end

    local plot = PlotService.getFirstUnclaimedPlot()
    if not plot then
        Network.getRemote("Notification"):FireClient(player, "Server is full! All plots are claimed.", "error")
        return false
    end

    PlotService.claimPlot(player, plot)
    return true
end

function PlotService.releasePlot(player: Player)
    for _, plot in ipairs(plots) do
        if plot.OwnerUserId == player.UserId then
            plot.OwnerUserId = nil
            plot.OwnerName = nil

            -- Clear player-built structures
            local structures = plot.Folder:FindFirstChild("Structures")
            if structures then
                structures:Destroy()
            end

            if plot.Billboard and plot.Billboard:FindFirstChild("OwnerLabel") then
                plot.Billboard.OwnerLabel.Text = "UNCLAIMED PLOT"
                plot.Billboard.OwnerLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
            end

            if not plot.ClaimPad then
                plot.ClaimPad = createClaimPad(plot)
            end
        end
    end
end

function PlotService.getFirstUnclaimedPlot(): Plot?
    for _, plot in ipairs(plots) do
        if not plot.OwnerUserId then
            return plot
        end
    end
    return nil
end

function PlotService.getPlotById(id: number): Plot?
    return plots[id]
end

function PlotService.getPlotByOwner(userId: number): Plot?
    for _, plot in ipairs(plots) do
        if plot.OwnerUserId == userId then
            return plot
        end
    end
    return nil
end

function PlotService.getStructuresFolder(plot: Plot): Folder
    local structures = plot.Folder:FindFirstChild("Structures")
    if not structures then
        structures = Instance.new("Folder")
        structures.Name = "Structures"
        structures.Parent = plot.Folder
    end
    return structures
end

-- Convert world CFrame to plot-local position (for validation + storage)
function PlotService.toLocalPosition(plot: Plot, worldPosition: Vector3): Vector3
    return plot.CenterCFrame:PointToObjectSpace(worldPosition)
end

function PlotService.toWorldPosition(plot: Plot, localPosition: Vector3): Vector3
    return plot.CenterCFrame:PointToWorldSpace(localPosition)
end

function PlotService.Init()
    plotsFolder = Instance.new("Folder")
    plotsFolder.Name = "Plots"
    plotsFolder.Parent = workspace

    for i = 1, GameConfig.MaxPlots do
        local plot = createPlot(i, i)
        table.insert(plots, plot)
    end

    print(("[PlotService] %d plots initialized."):format(#plots))
end

return PlotService
