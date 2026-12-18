--!strict
-- ClientMain: Client bootstrap. Initializes all UI controllers in order.

print("[ClientMain] Script started (top of file).")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- =====================================================================
-- DIAGNOSTIC BANNER (removed once UI is up). Proves the client script
-- is executing even if the Output window hides Client messages.
-- =====================================================================
local diagGui: ScreenGui? = nil
do
    local sg = Instance.new("ScreenGui")
    sg.Name = "ClientBootDiagnostic"
    sg.ResetOnSpawn = false
    sg.DisplayOrder = 999
    sg.IgnoreGuiInset = true
    sg.Parent = playerGui

    local lbl = Instance.new("TextLabel")
    lbl.Name = "Status"
    lbl.Size = UDim2.new(1, 0, 0, 32)
    lbl.Position = UDim2.new(0, 0, 0, 0)
    lbl.BackgroundColor3 = Color3.fromRGB(0, 110, 220)
    lbl.BackgroundTransparency = 0.05
    lbl.BorderSizePixel = 0
    lbl.TextColor3 = Color3.new(1, 1, 1)
    lbl.TextSize = 16
    lbl.Font = Enum.Font.GothamBold
    lbl.Text = "ClientMain running - loading UI..."
    lbl.Parent = sg
    diagGui = sg
end

local controllersFolder = script.Parent:WaitForChild("Controllers")

local UIController = require(controllersFolder.UIController)
local PlotController = require(controllersFolder.PlotController)
local BuildingController = require(controllersFolder.BuildingController)
local EconomyHUDController = require(controllersFolder.EconomyHUDController)

local INIT_ORDER = {
    UIController,        -- Creates the ScreenGui root first
    EconomyHUDController, -- Binds balance displays
    PlotController,      -- Claim pad prompts & plot sync
    BuildingController,  -- Ghost preview placement system
}

local failed = {}
for _, controller in ipairs(INIT_ORDER) do
    if controller.Init then
        local ok, err = pcall(controller.Init, playerGui)
        if not ok then
            table.insert(failed, tostring(err))
            warn(("[ClientMain] Controller %s failed: %s"):format(tostring(controller), tostring(err)))
        end
    end
end

if diagGui then
    if #failed > 0 then
        -- Keep a red banner on screen so init failures are visible in-game
        local lbl = diagGui:FindFirstChild("Status")
        if lbl and lbl:IsA("TextLabel") then
            lbl.BackgroundColor3 = Color3.fromRGB(200, 30, 30)
            lbl.Text = "Client init error: " .. failed[1]
        end
        task.delay(15, function()
            if diagGui then
                diagGui:Destroy()
            end
        end)
    else
        diagGui:Destroy()
        diagGui = nil
    end
end

print("[ClientMain] Client controllers initialized.")
