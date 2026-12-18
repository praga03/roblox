--!strict
-- ClientMain: Client bootstrap. Initializes all UI controllers in order.

print("[ClientMain] Script started (top of file).")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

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

for _, controller in ipairs(INIT_ORDER) do
    if controller.Init then
        local ok, err = pcall(controller.Init, playerGui)
        if not ok then
            warn(("[ClientMain] Controller %s failed: %s"):format(tostring(controller), tostring(err)))
        end
    end
end

print("[ClientMain] Client controllers initialized.")
