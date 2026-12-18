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

-- Local helper to show toast via EconomyHUDController (avoids cross-remote issues)
local function showToast(message: string, kind: string?)
    local EconomyHUDController = require(script.Parent.EconomyHUDController)
    EconomyHUDController.showNotification(message, kind)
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
                showToast("Walk to a glowing green pad and hold E to claim your plot!", "info")
            end
        end
    end)
end

function PlotController.Init(playerGui: PlayerGui)
    Network.getRemote("PlotAssigned").OnClientEvent:Connect(function(plotId, centerCFrame, plotSize)
        assignedPlotId = plotId
        plotCenterCFrame = centerCFrame

        showToast(("Plot #%d claimed! Open BUILD to start constructing."):format(plotId), "success")
    end)

    -- Race-guard: the server may have fired PlotAssigned before this script
    -- connected (the client boots very early from ReplicatedFirst). Poll
    -- GetProfileState until the profile and plot foundation are available.
    task.spawn(function()
        local deadline = os.clock() + 20
        while not assignedPlotId and os.clock() < deadline do
            task.wait(0.25)
            local ok, profileData = pcall(function()
                return Network.getRemoteFunction("GetProfileState"):InvokeServer()
            end)
            if ok and profileData and profileData.PlotId then
                local plotId = profileData.PlotId
                local plotsFolder = Workspace:FindFirstChild("Plots")
                if plotsFolder then
                    local plotFolder = plotsFolder:FindFirstChild("Plot_" .. plotId)
                    if plotFolder then
                        local foundation = plotFolder:FindFirstChild("Foundation")
                        if foundation then
                            assignedPlotId = plotId
                            plotCenterCFrame = foundation.CFrame
                            break
                        end
                    end
                end
            end
        end
    end)

    startClaimGuidance()
    print("[PlotController] Ready.")
end

return PlotController
