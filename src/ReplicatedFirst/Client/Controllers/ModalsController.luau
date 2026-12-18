--!strict
-- ModalsController: Full menu modals — Industries (Empire tree),
-- Upgrades, Staff management, and Prestige screen. Served by the bottom
-- navigation bar created in EconomyHUDController.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Network = require(Shared.Modules.Network)
local GameConfig = require(Shared.Config.GameConfig)
local IndustriesConfig = require(Shared.Config.IndustriesConfig)
local BuildingCatalog = require(Shared.Config.BuildingCatalog)
local Formatters = require(Shared.Modules.Formatters)

local UIController = require(script.Parent.UIController)
local EconomyHUDController = require(script.Parent.EconomyHUDController)

local player = Players.LocalPlayer

local ModalsController = {}

local openModalName: string? = nil
local modalFrames: { [string]: Frame } = {}

-- =====================================================================
-- MODAL SCAFFOLD
-- =====================================================================

local function createModalScaffold(name: string, title: string, size: UDim2): (Frame, ScrollingFrame)
    if modalFrames[name] and modalFrames[name].Parent then
        return modalFrames[name], modalFrames[name]:FindFirstChild("Content") :: ScrollingFrame
    end

    local screenGui = UIController.getScreenGui()
    if not screenGui then
        error("ScreenGui not ready")
    end

    local theme = UIController.getTheme()

    local modal = UIController.createStyledFrame(screenGui, {
        Name = name .. "Modal",
        Size = size,
        Position = UDim2.new(0.5, 0, 0.5, 0),
        AnchorPoint = Vector2.new(0.5, 0.5),
        Color = theme.Background,
        Stroke = true,
        StrokeColor = theme.Accent,
        CornerRadius = 14,
    })
    modal.Visible = false
    modalFrames[name] = modal

    UIController.createTextLabel(modal, {
        Size = UDim2.new(1, -80, 0, 40),
        Position = UDim2.new(0, 20, 0, 12),
        Text = title,
        Font = Enum.Font.GothamBlack,
        TextSize = 20,
        TextColor = theme.Accent,
    })

    UIController.createButton(modal, {
        Size = UDim2.new(0, 32, 0, 32),
        Position = UDim2.new(1, -44, 0, 12),
        Text = "X",
        Color = theme.Danger,
        CornerRadius = 8,
        TextSize = 14,
        OnClick = function()
            modal.Visible = false
            openModalName = nil
        end,
    })

    local scroll = Instance.new("ScrollingFrame")
    scroll.Name = "Content"
    scroll.Size = UDim2.new(1, -32, 1, -72)
    scroll.Position = UDim2.new(0, 16, 0, 60)
    scroll.BackgroundTransparency = 1
    scroll.BorderSizePixel = 0
    scroll.ScrollBarThickness = 6
    scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    scroll.Parent = modal

    local layout = Instance.new("UIListLayout")
    layout.Padding = UDim.new(0, 8)
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Parent = scroll

    return modal, scroll
end

function ModalsController.toggleModal(name: string)
    -- Close any open modal first
    for modalName, frame in pairs(modalFrames) do
        if frame.Visible then
            frame.Visible = false
        end
    end

    if openModalName == name then
        openModalName = nil
        return
    end

    if name == "Industries" then
        ModalsController.openIndustriesModal()
    elseif name == "Upgrades" then
        ModalsController.openUpgradesModal()
    elseif name == "Staff" then
        ModalsController.openStaffModal()
    elseif name == "Prestige" then
        ModalsController.openPrestigeModal()
    end
end

-- =====================================================================
-- INDUSTRIES (EMPIRE TREE)
-- =====================================================================

function ModalsController.openIndustriesModal()
    local modal, scroll = createModalScaffold("Industries", "YOUR EMPIRE — INDUSTRIES", UDim2.new(0, 560, 0, 480))
    local theme = UIController.getTheme()

    -- Clear old content for refresh
    for _, child in ipairs(scroll:GetChildren()) do
        if child:IsA("Frame") then
            child:Destroy()
        end
    end

    for index, industry in ipairs(IndustriesConfig.OrderedIndustries) do
        local card = UIController.createStyledFrame(scroll, {
            Size = UDim2.new(1, -8, 0, 88),
            Color = theme.Surface,
            Stroke = true,
            StrokeColor = industry.PrimaryColor,
            StrokeTransparency = 0.4,
            CornerRadius = 10,
            LayoutOrder = index,
        })

        UIController.createTextLabel(card, {
            Size = UDim2.new(0.6, 0, 0, 22),
            Position = UDim2.new(0, 14, 0, 8),
            Text = industry.Name,
            Font = Enum.Font.GothamBold,
            TextSize = 16,
            TextColor = industry.PrimaryColor,
        })

        UIController.createTextLabel(card, {
            Size = UDim2.new(0.62, 0, 0, 48),
            Position = UDim2.new(0, 14, 0, 32),
            Text = industry.Description,
            Font = Enum.Font.Gotham,
            TextSize = 11,
            TextColor = theme.TextSecondary,
            TextWrapped = true,
        })

        UIController.createTextLabel(card, {
            Size = UDim2.new(0.3, 0, 0, 20),
            Position = UDim2.new(0.62, 0, 0, 10),
            Text = Formatters.formatRate(industry.BaseRevenuePerSec) .. " base",
            Font = Enum.Font.GothamBold,
            TextSize = 12,
            TextColor = theme.Success,
            TextXAlignment = Enum.TextXAlignment.Right,
        })

        local unlockButton = UIController.createButton(card, {
            Size = UDim2.new(0, 150, 0, 36),
            Position = UDim2.new(1, -164, 1, -46),
            Text = "UNLOCK  " .. Formatters.formatCash(industry.UnlockCost),
            Color = industry.PrimaryColor,
            Font = Enum.Font.GothamBold,
            TextSize = 11,
            CornerRadius = 8,
        })

        if industry.UnlockCost == 0 then
            unlockButton.Text = "STARTER"
            unlockButton.AutoButtonColor = false
            unlockButton.BackgroundColor3 = theme.Success
        else
            unlockButton.MouseButton1Click:Connect(function()
                Network.getRemote("RequestUnlockIndustry"):FireServer(industry.Id)
                task.wait(0.3)
                ModalsController.openIndustriesModal() -- refresh
            end)
        end
    end

    modal.Visible = true
    openModalName = "Industries"
end

-- =====================================================================
-- UPGRADES
-- =====================================================================

function ModalsController.openUpgradesModal()
    local modal, scroll = createModalScaffold("Upgrades", "BUSINESS UPGRADES", UDim2.new(0, 560, 0, 480))
    local theme = UIController.getTheme()

    local oldChildren = table.clone(scroll:GetChildren())
    for _, child in ipairs(oldChildren) do
        if not child:IsA("UIListLayout") then
            child:Destroy()
        end
    end

    UIController.createTextLabel(scroll, {
        Size = UDim2.new(1, -8, 0, 20),
        Text = "Tip: step on the green MULTIPLY pad in front of a store to upgrade it in-world!",
        Font = Enum.Font.Gotham,
        TextSize = 11,
        TextColor = theme.TextSecondary,
        LayoutOrder = 0,
    })

    -- Show all owned businesses (from server data via profile sync)
    -- Client asks the server for fresh state on open
    local profileData = Network.getRemoteFunction("GetProfileState"):InvokeServer()
    local owned = profileData and profileData.OwnedBusinesses or {}

    if #owned == 0 then
        UIController.createTextLabel(scroll, {
            Size = UDim2.new(1, -8, 0, 60),
            Text = "Build businesses first! Open BUILD to construct your first venture.",
            TextColor = theme.TextSecondary,
            TextSize = 14,
            TextWrapped = true,
            TextXAlignment = Enum.TextXAlignment.Center,
            LayoutOrder = 1,
        })
    end

    local MAX_LEVEL = 25
    for index, business in ipairs(owned) do
        local buildingData = BuildingCatalog.Buildings[business.BuildingId]
        if buildingData then
            local card = UIController.createStyledFrame(scroll, {
                Size = UDim2.new(1, -8, 0, 70),
                Color = theme.Surface,
                Stroke = true,
                StrokeColor = buildingData.SecondaryColor,
                StrokeTransparency = 0.5,
                CornerRadius = 10,
                LayoutOrder = index,
            })

            UIController.createTextLabel(card, {
                Size = UDim2.new(0.6, 0, 0, 22),
                Position = UDim2.new(0, 12, 0, 8),
                Text = buildingData.Name .. "  [Lv." .. business.Level .. "]",
                Font = Enum.Font.GothamBold,
                TextSize = 14,
                TextColor = theme.TextPrimary,
            })

            -- Matches server UpgradeService.getRevenueMultiplier(level)
            local multiplier = 1 + business.Level * 0.25 + math.floor(business.Level / 10) * 0.5

            UIController.createTextLabel(card, {
                Size = UDim2.new(0.6, 0, 0, 28),
                Position = UDim2.new(0, 12, 0, 32),
                Text = ("Revenue: %s  (x%.2f)"):format(
                    Formatters.formatRate(buildingData.RevenuePerSec * multiplier), multiplier
                ),
                Font = Enum.Font.Gotham,
                TextSize = 11,
                TextColor = theme.TextSecondary,
            })

            -- Upgrade cost curve: BaseUpgradeCost * 1.18^(level-1)
            local industryData = IndustriesConfig.Industries[buildingData.Industry]
            local upgradeCost = math.floor(
                industryData.BaseUpgradeCost * (1.18 ^ (business.Level - 1))
            )
            local isMaxLevel = business.Level >= MAX_LEVEL

            UIController.createButton(card, {
                Size = UDim2.new(0, 140, 0, 40),
                Position = UDim2.new(1, -152, 0.5, 0),
                AnchorPoint = Vector2.new(0, 0.5),
                Text = isMaxLevel and "MAX LEVEL" or ("UPGRADE\n" .. Formatters.formatCash(upgradeCost)),
                Color = isMaxLevel and theme.SurfaceDark or theme.Warning,
                TextColor = isMaxLevel and theme.TextSecondary or Color3.fromRGB(20, 20, 20),
                Font = Enum.Font.GothamBold,
                TextSize = 11,
                CornerRadius = 8,
                OnClick = function()
                    if isMaxLevel then
                        EconomyHUDController.showNotification("Max level reached!", "warn")
                        return
                    end
                    Network.getRemote("RequestUpgradeBusiness"):FireServer(business.BuildingId)
                    task.wait(0.3)
                    ModalsController.openUpgradesModal()
                end,
            })
        end
    end

    modal.Visible = true
    openModalName = "Upgrades"
end

-- =====================================================================
-- STAFF
-- =====================================================================

function ModalsController.openStaffModal()
    local modal, scroll = createModalScaffold("Staff", "EMPLOYEE MANAGEMENT", UDim2.new(0, 560, 0, 480))
    local theme = UIController.getTheme()

    for _, child in ipairs(scroll:GetChildren()) do
        if child:IsA("Frame") then
            child:Destroy()
        end
    end

    local profileData = Network.getRemoteFunction("GetProfileState"):InvokeServer()
    local owned = profileData and profileData.OwnedBusinesses or {}

    if #owned == 0 then
        UIController.createTextLabel(scroll, {
            Size = UDim2.new(1, -8, 0, 60),
            Text = "Construct businesses first, then hire staff to boost their revenue!",
            TextColor = theme.TextSecondary,
            TextSize = 14,
            TextWrapped = true,
            TextXAlignment = Enum.TextXAlignment.Center,
        })
    end

    local hireIndex = 0
    for _, business in ipairs(owned) do
        local buildingData = BuildingCatalog.Buildings[business.BuildingId]
        if buildingData then
            local industryData = IndustriesConfig.Industries[buildingData.Industry]

            UIController.createTextLabel(scroll, {
                Size = UDim2.new(1, -8, 0, 26),
                Text = buildingData.Name,
                Font = Enum.Font.GothamBold,
                TextSize = 14,
                TextColor = buildingData.SecondaryColor,
                LayoutOrder = hireIndex * 10,
            })
            hireIndex += 1

            for _, role in ipairs(industryData.Employees) do
                hireIndex += 1
                local roleCard = UIController.createStyledFrame(scroll, {
                    Size = UDim2.new(1, -8, 0, 56),
                    Color = theme.SurfaceDark,
                    CornerRadius = 8,
                    LayoutOrder = hireIndex * 10,
                })

                UIController.createTextLabel(roleCard, {
                    Size = UDim2.new(0.55, 0, 0, 20),
                    Position = UDim2.new(0, 12, 0, 6),
                    Text = role.Title .. "  (+" .. math.floor(role.RevenueMultiplierBonus * 100) .. "% revenue)",
                    Font = Enum.Font.GothamBold,
                    TextSize = 12,
                    TextColor = theme.TextPrimary,
                })

                UIController.createTextLabel(roleCard, {
                    Size = UDim2.new(0.55, 0, 0, 22),
                    Position = UDim2.new(0, 12, 0, 28),
                    Text = "Salary: " .. Formatters.formatCash(role.SalaryPerTick) .. "/s",
                    Font = Enum.Font.Gotham,
                    TextSize = 10,
                    TextColor = theme.TextSecondary,
                })

                UIController.createButton(roleCard, {
                    Size = UDim2.new(0, 130, 0, 36),
                    Position = UDim2.new(1, -142, 0.5, 0),
                    AnchorPoint = Vector2.new(0, 0.5),
                    Text = "HIRE  " .. Formatters.formatCash(role.HireCost),
                    Color = Color3.fromRGB(14, 165, 233),
                    Font = Enum.Font.GothamBold,
                    TextSize = 11,
                    CornerRadius = 8,
                    OnClick = function()
                        Network.getRemote("RequestHireEmployee"):FireServer(buildingData.Id, role.Id)
                        task.wait(0.3)
                        ModalsController.openStaffModal()
                    end,
                })
            end
        end
    end

    modal.Visible = true
    openModalName = "Staff"
end

-- =====================================================================
-- PRESTIGE
-- =====================================================================

function ModalsController.openPrestigeModal()
    local modal, scroll = createModalScaffold("Prestige", "PRESTIGE & LEGACY", UDim2.new(0, 480, 0, 400))
    local theme = UIController.getTheme()

    for _, child in ipairs(scroll:GetChildren()) do
        if child:IsA("Frame") then
            child:Destroy()
        end
    end

    local profileData = Network.getRemoteFunction("GetProfileState"):InvokeServer()
    local lifetime = profileData and profileData.LifetimeEarnings or 0
    local prestigeLevel = profileData and profileData.PrestigeLevel or 0

    local earned = math.floor(10 * math.sqrt(lifetime / GameConfig.PrestigeRequirementNetWorth))
    local canPrestige = lifetime >= GameConfig.PrestigeRequirementNetWorth

    local infoCard = UIController.createStyledFrame(scroll, {
        Size = UDim2.new(1, -8, 0, 160),
        Color = theme.Surface,
        Stroke = true,
        StrokeColor = theme.Success,
        CornerRadius = 10,
    })

    UIController.createTextLabel(infoCard, {
        Size = UDim2.new(1, -24, 0, 60),
        Position = UDim2.new(0, 12, 0, 10),
        Text = ("Lifetime Earnings: %s\nCurrent Prestige: %d\nAvailable Prestige Points: %d"):format(
            Formatters.formatCash(lifetime), prestigeLevel, math.max(0, earned - prestigeLevel)
        ),
        Font = Enum.Font.GothamBold,
        TextSize = 14,
        TextColor = theme.TextPrimary,
        TextWrapped = true,
    })

    UIController.createTextLabel(infoCard, {
        Size = UDim2.new(1, -24, 0, 60),
        Position = UDim2.new(0, 12, 0, 90),
        Text = ("Each Prestige Point grants +%.0f%% permanent income and unlocks advanced industries."):format(
            GameConfig.PrestigeBonusPerPoint * 100
        ),
        Font = Enum.Font.Gotham,
        TextSize = 12,
        TextColor = theme.TextSecondary,
        TextWrapped = true,
    })

    UIController.createButton(scroll, {
        Size = UDim2.new(1, -8, 0, 52),
        Text = canPrestige and ("PRESTIGE NOW  (+%d points)"):format(math.max(0, earned - prestigeLevel)) or "REQUIREMENTS NOT MET",
        Color = canPrestige and theme.Success or theme.SurfaceDark,
        TextColor = canPrestige and Color3.fromRGB(10, 20, 10) or theme.TextSecondary,
        Font = Enum.Font.GothamBlack,
        TextSize = 15,
        CornerRadius = 10,
        OnClick = function()
            if canPrestige then
                Network.getRemote("RequestPrestige"):FireServer()
                task.wait(0.4)
                ModalsController.openPrestigeModal()
            end
        end,
    })

    modal.Visible = true
    openModalName = "Prestige"
end

function ModalsController.Init(playerGui: PlayerGui)
    print("[ModalsController] Menus ready.")
end

return ModalsController
