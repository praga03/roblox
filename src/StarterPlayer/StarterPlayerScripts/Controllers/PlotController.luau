--!strict
-- PlotController: Client-side plot claiming UX. Guides the player to an
-- unclaimed plot and syncs plot assignment from the server.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Network = require(Shared.Modules.Network)
local GameConfig = require(Shared.Config.GameConfig)

local player = Players.LocalPlayer

local PlotController = {}

local assignedPlotId: number? = nil
local plotCenterCFrame: CFrame? = nil

function PlotController.getAssignedPlotId(): number?
    return assignedPlotId
end

function PlotController.getPlotCenter(): CFrame?
    return plotCenterCFrame
end

-- Update an on-screen guidance arrow/indicator toward the nearest claim pad
-- until the player claims a plot.
local function startClaimGuidance()
    task.spawn(function()
        while not assignedPlotId do
            task.wait(0.5)
            -- Find nearest unclaimed plot in workspace
            local plotsFolder = Workspace:FindFirstChild("Plots")
            if not plotsFolder then
                continue
            end

            local character = player.Character
            if not character then
                continue
            end

            local rootPart = character:FindFirstChild("HumanoidRootPart")
            if not rootPart then
                continue
            end

            local nearestPlot = nil
            local nearestDistance = math.huge

            for _, plotFolder in ipairs(plotsFolder:GetChildren()) do
                local claimPad = plotFolder:FindFirstChild("ClaimPad")
                if claimPad then
                    local distance = (claimPad.Position - rootPart.Position).Magnitude
                    if distance < nearestDistance then
                        nearestDistance = distance
                        nearestPlot = claimPad
                    end
                end
            end

            if nearestPlot and nearestDistance > 20 then
                Network.getRemote("Notification"):FireClient(
                    player,
                    "Walk to a glowing green pad and hold E to claim your plot!",
                    "info"
                )
            end
        end
    end)
end

function PlotController.Init(playerGui: PlayerGui)
    Network.getRemote("PlotAssigned").OnClientEvent:Connect(function(plotId, centerCFrame, plotSize)
        assignedPlotId = plotId
        plotCenterCFrame = centerCFrame

        Network.getRemote("Notification"):FireClient(
            player,
            ("Plot #%d claimed! Open BUILD to start constructing."):format(plotId),
            "success"
        )
    end)

    startClaimGuidance()
    print("[PlotController] Ready.")
end

return PlotController
