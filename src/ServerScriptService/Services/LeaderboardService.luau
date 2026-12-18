--!strict
-- LeaderboardService: In-server leaderboards plus global DataStore-backed
-- OrderedDataStore top-net-worth board.

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")

local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)

local LeaderboardService = {}

local UPDATE_INTERVAL = 30
local netWorthStore = nil

local function createServerLeaderboard()
    local surfaceGui = Instance.new("SurfaceGui")
    surfaceGui.Name = "ServerLeaderboard"
    surfaceGui.Face = Enum.NormalId.Front
    surfaceGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
    surfaceGui.PixelsPerStud = 50
    surfaceGui.CanvasSize = Vector2.new(800, 600)

    local frame = Instance.new("Frame")
    frame.Size = UDim2.fromScale(1, 1)
    frame.BackgroundColor3 = Color3.fromRGB(18, 20, 28)
    frame.BackgroundTransparency = 0.1
    frame.Parent = surfaceGui

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 12)
    corner.Parent = frame

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, 0, 0.18, 0)
    title.BackgroundTransparency = 1
    title.Font = Enum.Font.GothamBlack
    title.TextScaled = true
    title.TextColor3 = Color3.fromRGB(255, 215, 64)
    title.Text = "TOP EMPIRES"
    title.Parent = frame

    local listLayout = Instance.new("UIListLayout")
    listLayout.Padding = UDim.new(0.02, 0)
    listLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
    listLayout.Parent = frame

    -- Container for rows
    local rows = Instance.new("Frame")
    rows.Name = "Rows"
    rows.Size = UDim2.new(0.9, 0, 0.78, 0)
    rows.Position = UDim2.new(0.05, 0, 0.2, 0)
    rows.BackgroundTransparency = 1
    rows.Parent = frame

    local rowLayout = Instance.new("UIListLayout")
    rowLayout.Padding = UDim.new(0.03, 0)
    rowLayout.Parent = rows

    surfaceGui.Parent = workspace

    -- Attach to a physical board
    local board = Instance.new("Part")
    board.Name = "LeaderboardBoard"
    board.Size = Vector3.new(16, 12, 1)
    board.CFrame = CFrame.new(0, 8, 120)
    board.Color = Color3.fromRGB(30, 32, 42)
    board.Material = Enum.Material.Metal
    board.Anchored = true
    surfaceGui.Adornee = board
    surfaceGui.Parent = board
    board.Parent = workspace

    return rows
end

local function updateServerLeaderboard(rows: Frame)
    for _, child in ipairs(rows:GetChildren()) do
        if child:IsA("TextLabel") then
            child:Destroy()
        end
    end

    -- Rank players by lifetime earnings
    local ranked = {}
    for _, player in ipairs(Players:GetPlayers()) do
        local profile = DataService.getProfileDirect(player)
        if profile then
            table.insert(ranked, {
                Name = player.DisplayName,
                Earnings = profile.LifetimeEarnings,
                Prestige = profile.PrestigeLevel,
            })
        end
    end

    table.sort(ranked, function(a, b)
        return a.Earnings > b.Earnings
    end)

    for i = 1, math.min(8, #ranked) do
        local entry = ranked[i]
        local row = Instance.new("TextLabel")
        row.Size = UDim2.new(1, 0, 0.09, 0)
        row.BackgroundColor3 = Color3.fromRGB(35, 38, 52)
        row.BackgroundTransparency = 0.2
        row.Font = Enum.Font.Gotham
        row.TextScaled = true
        row.TextColor3 = i == 1 and Color3.fromRGB(255, 215, 64) or Color3.fromRGB(230, 230, 240)
        row.Text = (" #%d  %s  |  $%d  |  Prestige %d "):format(
            i, entry.Name, math.floor(entry.Earnings), entry.Prestige
        )
        row.Parent = rows
    end
end

function LeaderboardService.reportNetWorth(player: Player)
    if not netWorthStore then
        return
    end
    local profile = DataService.getProfileDirect(player)
    if profile and profile.LifetimeEarnings > 0 then
        task.spawn(function()
            pcall(function()
                netWorthStore:SetAsync(tostring(player.UserId), math.floor(profile.LifetimeEarnings))
            end)
        end)
    end
end

function LeaderboardService.Init()
    if not RunService:IsStudio() then
        pcall(function()
            netWorthStore = DataStoreService:GetOrderedDataStore("MET_NetWorth_v1")
        end)
    end

    local rows = createServerLeaderboard()

    task.spawn(function()
        while true do
            task.wait(UPDATE_INTERVAL)
            updateServerLeaderboard(rows)

            for _, player in ipairs(Players:GetPlayers()) do
                LeaderboardService.reportNetWorth(player)
            end
        end
    end)

    print("[LeaderboardService] Ready.")
end

return LeaderboardService
