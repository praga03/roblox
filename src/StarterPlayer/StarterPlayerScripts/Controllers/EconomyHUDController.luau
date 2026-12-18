--!strict
-- EconomyHUDController: Top/bottom HUD displaying Money, Income per second,
-- Reputation, and menu navigation buttons (Build, Industries, Upgrades, Staff, Prestige).
-- Also renders animated toast notifications from the server.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Network = require(Shared.Modules.Network)
local Formatters = require(Shared.Modules.Formatters)

local UIController = require(script.Parent.UIController)

local EconomyHUDController = {}

local cashLabel: TextLabel
local incomeLabel: TextLabel
local repLabel: TextLabel
local notificationContainer: Frame

local currentCash = 0
local currentIncome = 0

-- Animated toast notification system
function EconomyHUDController.showNotification(message: string, kind: string?)
    local theme = UIController.getTheme()
    local color = theme.Accent
    if kind == "success" then
        color = theme.Success
    elseif kind == "warn" then
        color = theme.Warning
    elseif kind == "error" then
        color = theme.Danger
    end

    local toast = UIController.createStyledFrame(notificationContainer, {
        Name = "Toast",
        Size = UDim2.new(0, 320, 0, 44),
        Color = theme.SurfaceDark,
        Stroke = true,
        StrokeColor = color,
        CornerRadius = 8,
    })

    local indicator = Instance.new("Frame")
    indicator.Size = UDim2.new(0, 6, 1, 0)
    indicator.BackgroundColor3 = color
    indicator.BorderSizePixel = 0
    indicator.Parent = toast

    local indCorner = Instance.new("UICorner")
    indCorner.CornerRadius = UDim.new(0, 4)
    indCorner.Parent = indicator

    local text = UIController.createTextLabel(toast, {
        Size = UDim2.new(1, -20, 1, 0),
        Position = UDim2.new(0, 16, 0, 0),
        Text = message,
        TextColor = theme.TextPrimary,
        TextSize = 13,
        Font = Enum.Font.GothamMedium,
        TextScaled = false,
    })

    toast.Position = UDim2.new(0, 360, 0, 0) -- Slide in from right
    TweenService:Create(toast, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
        Position = UDim2.new(0, 0, 0, 0),
    }):Play()

    task.delay(3.5, function()
        if toast.Parent then
            local tween = TweenService:Create(toast, TweenInfo.new(0.25), {
                Position = UDim2.new(0, 360, 0, 0),
            })
            tween:Play()
            tween.Completed:Connect(function()
                toast:Destroy()
            end)
        end
    end)
end

function EconomyHUDController.updateBalance(cash: number, incomePerSec: number)
    currentCash = cash
    currentIncome = incomePerSec

    if cashLabel then
        cashLabel.Text = Formatters.formatCash(cash)
    end
    if incomeLabel then
        incomeLabel.Text = "+" .. Formatters.formatRate(incomePerSec)
    end
end

function EconomyHUDController.Init(playerGui: PlayerGui)
    local screenGui = UIController.getScreenGui()
    if not screenGui then
        return
    end

    local theme = UIController.getTheme()

    -- =================================================================
    -- TOP HUD: Cash & Income Pill
    -- =================================================================
    local topPill = UIController.createStyledFrame(screenGui, {
        Name = "TopHudPill",
        Size = UDim2.new(0, 340, 0, 68),
        Position = UDim2.new(0.5, 0, 0, 16),
        AnchorPoint = Vector2.new(0.5, 0),
        Color = theme.SurfaceDark,
        Stroke = true,
        StrokeColor = theme.Accent,
        CornerRadius = 16,
    })

    -- Cash Icon & Label
    cashLabel = UIController.createTextLabel(topPill, {
        Name = "CashLabel",
        Size = UDim2.new(1, -24, 0, 32),
        Position = UDim2.new(0, 16, 0, 8),
        Text = "$1,000",
        TextColor = theme.Success,
        Font = Enum.Font.GothamBlack,
        TextSize = 24,
    })

    -- Income rate indicator
    incomeLabel = UIController.createTextLabel(topPill, {
        Name = "IncomeLabel",
        Size = UDim2.new(1, -24, 0, 20),
        Position = UDim2.new(0, 16, 0, 40),
        Text = "+$0.0/s",
        TextColor = theme.TextSecondary,
        Font = Enum.Font.GothamBold,
        TextSize = 13,
    })

    -- =================================================================
    -- NOTIFICATION CONTAINER (Top Right)
    -- =================================================================
    notificationContainer = Instance.new("Frame")
    notificationContainer.Name = "NotificationContainer"
    notificationContainer.Size = UDim2.new(0, 320, 0.4, 0)
    notificationContainer.Position = UDim2.new(1, -336, 0, 16)
    notificationContainer.BackgroundTransparency = 1
    notificationContainer.Parent = screenGui

    local notifLayout = Instance.new("UIListLayout")
    notifLayout.Padding = UDim.new(0, 8)
    notifLayout.VerticalAlignment = Enum.VerticalAlignment.Top
    notifLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
    notifLayout.Parent = notificationContainer

    -- =================================================================
    -- BOTTOM HUD: Main Navigation Action Bar
    -- =================================================================
    local bottomBar = UIController.createStyledFrame(screenGui, {
        Name = "BottomNavBar",
        Size = UDim2.new(0, 560, 0, 60),
        Position = UDim2.new(0.5, 0, 1, -20),
        AnchorPoint = Vector2.new(0.5, 1),
        Color = theme.SurfaceDark,
        Stroke = true,
        StrokeColor = theme.Accent,
        CornerRadius = 14,
    })

    local navLayout = Instance.new("UIListLayout")
    navLayout.FillDirection = Enum.FillDirection.Horizontal
    navLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
    navLayout.VerticalAlignment = Enum.VerticalAlignment.Center
    navLayout.Padding = UDim.new(0, 10)
    navLayout.Parent = bottomBar

    local function createNavButton(name: string, text: string, color: Color3, callback: () -> ())
        local btn = UIController.createButton(bottomBar, {
            Name = name,
            Size = UDim2.new(0, 96, 0, 44),
            Text = text,
            Color = color,
            Font = Enum.Font.GothamBold,
            TextSize = 13,
            CornerRadius = 8,
            OnClick = callback,
        })
        return btn
    end

    createNavButton("BuildBtn", "BUILD", theme.Accent, function()
        local BuildingController = require(script.Parent.BuildingController)
        BuildingController.toggleCatalogModal()
    end)

    createNavButton("IndustriesBtn", "EMPIRE", theme.AccentAlt, function()
        local ModalsController = require(script.Parent.ModalsController)
        ModalsController.toggleModal("Industries")
    end)

    createNavButton("UpgradesBtn", "UPGRADES", theme.Warning, function()
        local ModalsController = require(script.Parent.ModalsController)
        ModalsController.toggleModal("Upgrades")
    end)

    createNavButton("StaffBtn", "STAFF", Color3.fromRGB(14, 165, 233), function()
        local ModalsController = require(script.Parent.ModalsController)
        ModalsController.toggleModal("Staff")
    end)

    createNavButton("PrestigeBtn", "PRESTIGE", theme.Success, function()
        local ModalsController = require(script.Parent.ModalsController)
        ModalsController.toggleModal("Prestige")
    end)

    -- Remote Event Listeners
    Network.getRemote("BalanceUpdated").OnClientEvent:Connect(function(cash, income)
        EconomyHUDController.updateBalance(cash, income)
    end)

    Network.getRemote("Notification").OnClientEvent:Connect(function(msg, kind)
        EconomyHUDController.showNotification(msg, kind)
    end)

    -- Signal to server that client listeners are ready
    Network.getRemote("ClientReady"):FireServer()

    print("[EconomyHUDController] HUD ready.")
end

return EconomyHUDController
