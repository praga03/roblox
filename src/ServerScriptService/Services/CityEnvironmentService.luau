--!strict
-- CityEnvironmentService: Procedurally constructs the shared modern city —
-- central boulevard, roads, sidewalks, streetlights, landscaping, skyline
-- backdrop towers, and the player plot foundations with claiming pads.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared.Config.GameConfig)

local CityEnvironmentService = {}

local cityFolder: Folder

local function createPart(props: { [string]: any }, parent: Instance): Part
    local part = Instance.new(props.Class or "Part")
    part.Anchored = true
    part.Size = props.Size or Vector3.new(4, 1, 2)
    part.CFrame = props.CFrame or CFrame.new(0, 0, 0)
    part.Color = props.Color or Color3.fromRGB(163, 162, 165)
    part.Material = props.Material or Enum.Material.SmoothPlastic
    part.Name = props.Name or "Part"
    part.Transparency = props.Transparency or 0
    part.CastShadow = props.CastShadow ~= false
    part.TopSurface = Enum.SurfaceType.Smooth
    part.BottomSurface = Enum.SurfaceType.Smooth
    if props.Reflectance then
        part.Reflectance = props.Reflectance
    end
    part.Parent = parent
    return part
end

local function createRoadSegment(centerZ: number, length: number)
    -- Asphalt
    createPart({
        Name = "Road_Asphalt",
        Size = Vector3.new(28, 0.4, length),
        CFrame = CFrame.new(0, 0.2, centerZ),
        Color = Color3.fromRGB(52, 54, 58),
        Material = Enum.Material.Asphalt,
    }, cityFolder)

    -- Lane dashes down the middle
    local dashes = math.floor(length / 12)
    for i = 1, dashes do
        createPart({
            Name = "Road_Dash",
            Size = Vector3.new(0.6, 0.05, 5),
            CFrame = CFrame.new(0, 0.45, centerZ - length / 2 + i * 12),
            Color = Color3.fromRGB(255, 213, 79),
            Material = Enum.Material.SmoothPlastic,
        }, cityFolder)
    end

    -- Sidewalks both sides
    for _, sideX in ipairs({ -17, 17 }) do
        createPart({
            Name = "Sidewalk",
            Size = Vector3.new(6, 0.5, length),
            CFrame = CFrame.new(sideX, 0.25, centerZ),
            Color = Color3.fromRGB(200, 198, 196),
            Material = Enum.Material.Concrete,
        }, cityFolder)
    end
end

local function createStreetlight(x: number, z: number)
    local pole = createPart({
        Name = "Streetlight_Pole",
        Size = Vector3.new(0.5, 14, 0.5),
        CFrame = CFrame.new(x, 7.5, z),
        Color = Color3.fromRGB(70, 74, 80),
        Material = Enum.Material.Metal,
    }, cityFolder)

    local arm = createPart({
        Name = "Streetlight_Arm",
        Size = Vector3.new(4, 0.4, 0.4),
        CFrame = CFrame.new(x + (x < 0 and 2 or -2), 14.2, z),
        Color = Color3.fromRGB(70, 74, 80),
        Material = Enum.Material.Metal,
    }, cityFolder)

    local lamp = createPart({
        Name = "Streetlight_Lamp",
        Size = Vector3.new(1.6, 0.3, 0.9),
        CFrame = CFrame.new(x + (x < 0 and 3.6 or -3.6), 14, z),
        Color = Color3.fromRGB(255, 241, 200),
        Material = Enum.Material.Neon,
    }, cityFolder)

    local light = Instance.new("PointLight")
    light.Brightness = 1.2
    light.Range = 28
    light.Color = Color3.fromRGB(255, 235, 190)
    light.Parent = lamp
end

local function createTree(x: number, z: number)
    local trunk = createPart({
        Name = "Tree_Trunk",
        Size = Vector3.new(1, 5, 1),
        CFrame = CFrame.new(x, 3, z),
        Color = Color3.fromRGB(94, 66, 47),
        Material = Enum.Material.Wood,
        Shape = Enum.PartType.Cylinder,
    }, cityFolder)
    trunk.CFrame = CFrame.new(x, 3, z) * CFrame.Angles(0, 0, math.rad(90))

    for i, radius in ipairs({ 5, 3.6, 2.2 }) do
        local blob = createPart({
            Name = "Tree_Leaves",
            Size = Vector3.new(radius * 2, radius * 1.4, radius * 2),
            CFrame = CFrame.new(x, 5.5 + i * 1.6, z),
            Color = Color3.fromRGB(58 + i * 12, 125 + i * 10, 60 + i * 8),
            Material = Enum.Material.Grass,
            Shape = Enum.PartType.Ball,
        }, cityFolder)
        blob.CanCollide = false
    end
end

-- Distant skyline towers purely for atmosphere (non-interactive)
local function createBackdropTower(x: number, z: number, height: number, width: number, color: Color3)
    createPart({
        Name = "Backdrop_Tower",
        Size = Vector3.new(width, height, width),
        CFrame = CFrame.new(x, height / 2, z),
        Color = color,
        Material = Enum.Material.Glass,
        Transparency = 0.25,
        Reflectance = 0.1,
    }, cityFolder)

    local crown = createPart({
        Name = "Backdrop_Crown",
        Size = Vector3.new(width * 0.5, 2, width * 0.5),
        CFrame = CFrame.new(x, height + 1, z),
        Color = Color3.fromRGB(255, 255, 255),
        Material = Enum.Material.Neon,
        Transparency = 0.4,
    }, cityFolder)
    crown.CanCollide = false
end

function CityEnvironmentService.Init()
    cityFolder = Instance.new("Folder")
    cityFolder.Name = "CityEnvironment"
    cityFolder.Parent = workspace

    -- Lighting polish
    local lighting = game:GetService("Lighting")
    lighting.Brightness = 2.6
    lighting.Ambient = Color3.fromRGB(120, 130, 145)
    lighting.OutdoorAmbient = Color3.fromRGB(140, 150, 165)
    lighting.ClockTime = 14.5
    lighting.GeographicLatitude = 28
    lighting.EnvironmentDiffuseScale = 0.6
    lighting.EnvironmentSpecularScale = 0.8

    local bloom = Instance.new("BloomEffect")
    bloom.Intensity = 0.4
    bloom.Size = 32
    bloom.Threshold = 1.1
    bloom.Parent = lighting

    local sun = Instance.new("SunRaysEffect")
    sun.Intensity = 0.12
    sun.Spread = 0.6
    sun.Parent = lighting

    -- Ground plane
    createPart({
        Name = "City_Ground",
        Size = Vector3.new(2048, 1, 2048),
        CFrame = CFrame.new(0, -0.5, 0),
        Color = Color3.fromRGB(96, 142, 88),
        Material = Enum.Material.Grass,
    }, cityFolder)

    -- Central boulevard: roads at Z = 0, plots on both sides
    createRoadSegment(0, 2048)

    -- Streetlights and trees along boulevard
    for i = -8, 8 do
        local z = i * 90
        createStreetlight(-20, z)
        createStreetlight(20, z)
        createTree(-32, z + 30)
        createTree(32, z - 30)
    end

    -- Backdrop skyline far from playable area
    local towerColors = {
        Color3.fromRGB(130, 160, 200),
        Color3.fromRGB(150, 140, 180),
        Color3.fromRGB(120, 150, 170),
        Color3.fromRGB(160, 155, 195),
    }
    for i = 1, 10 do
        local side = (i % 2 == 0) and 1 or -1
        local x = side * (320 + (i * 55) % 200)
        local z = -700 + i * 145
        local height = 90 + ((i * 37) % 120)
        createBackdropTower(x, z, height, 24 + (i * 7) % 20, towerColors[(i % #towerColors) + 1])
    end

    -- Plot foundations & claim pads (Plots folder created by PlotService)

    -- Create a SpawnLocation so players spawn in the city center, not at origin
    local spawn = Instance.new("SpawnLocation")
    spawn.Name = "CitySpawn"
    spawn.Size = Vector3.new(12, 1, 12)
    spawn.CFrame = CFrame.new(0, 5, 0) -- Above the city ground at y=5
    spawn.Neutral = true
    spawn.TeamColor = BrickColor.new("Institutional white")
    spawn.AllowTeamChangeOnTouch = true
    spawn.Transparency = 1 -- Invisible
    spawn.CanCollide = false
    spawn.Anchored = true
    spawn.Parent = cityFolder

    print("[CityEnvironmentService] City environment generated.")
end

function CityEnvironmentService.getCityFolder(): Folder
    return cityFolder
end

return CityEnvironmentService
