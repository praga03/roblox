--!strict
-- DataService: Persistent player data with DataStoreService.
-- Implements session locking, retry/backoff, auto-save, and safe load guards.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local GameConfig = require(Shared.Config.GameConfig)

local DataService = {}

local DATASTORE_NAME = "MET_PlayerData_v1"
local MAX_RETRIES = 4
local RETRY_DELAY = 2

local store = nil
if not RunService:IsStudio() then
    local ok, result = pcall(function()
        return DataStoreService:GetDataStore(DATASTORE_NAME)
    end)
    if ok then
        store = result
    else
        warn("[DataService] DataStore unavailable:", result)
    end
end

type Profile = {
    PlayerUserId: number,
    Cash: number,
    LifetimeEarnings: number,
    Reputation: number,
    PrestigeLevel: number,
    UnlockedIndustries: { string },
    OwnedBusinesses: { { BuildingId: string, Industry: string, Level: number, Position: { number }, RotationY: number } },
    Employees: { { BuildingId: string, RoleId: string } },
    PlotId: number?,
    SessionLocked: boolean,
    LoadedAt: number,
}

local profiles: { [number]: Profile } = {}
local loadFailures: { [number]: boolean } = {}

local function defaultProfile(userId: number): Profile
    return {
        PlayerUserId = userId,
        Cash = GameConfig.StartingCash,
        LifetimeEarnings = 0,
        Reputation = 0,
        PrestigeLevel = 0,
        UnlockedIndustries = { "fashion" },
        OwnedBusinesses = {},
        Employees = {},
        PlotId = nil,
        SessionLocked = false,
        LoadedAt = os.clock(),
    }
end

-- One store of each kind: older saves may contain duplicates of the same
-- building (from before the rule existed). Merge duplicates into levels of
-- the first copy instead of deleting progress.
local MAX_BUSINESS_LEVEL = 25
local function normalizeOwnedBusinesses(profile: Profile)
    if type(profile.OwnedBusinesses) ~= "table" then
        profile.OwnedBusinesses = {}
        return
    end
    local seen: { [string]: any } = {}
    local result = {}
    for _, business in ipairs(profile.OwnedBusinesses) do
        if type(business) == "table" and type(business.BuildingId) == "string" then
            business.Level = math.max(tonumber(business.Level) or 1, 1)
            local existing = seen[business.BuildingId]
            if existing then
                existing.Level = math.min(MAX_BUSINESS_LEVEL, existing.Level + 1)
            else
                seen[business.BuildingId] = business
                table.insert(result, business)
            end
        end
    end
    profile.OwnedBusinesses = result
end

local function dataStoreKey(userId: number): string
    return "player_" .. tostring(userId)
end

-- Retry helper with exponential backoff
local function withRetry(operationName: string, fn: () -> any): (boolean, any)
    local attempt = 0
    local result
    while attempt < MAX_RETRIES do
        attempt += 1
        local ok, res = pcall(fn)
        if ok then
            return true, res
        end
        warn(("[DataService] %s failed (attempt %d/%d): %s"):format(
            operationName, attempt, MAX_RETRIES, tostring(res)))
        if attempt < MAX_RETRIES then
            task.wait(RETRY_DELAY * attempt)
        end
    end
    return false, result
end

-- Load profile with strict protection against overwriting real data on failure.
local function loadProfile(player: Player): Profile
    local userId = player.UserId
    if not store then
        -- Studio / offline mode: fresh session data (never saved, never clobbers)
        return defaultProfile(userId)
    end

    local ok, data = withRetry("Load", function()
        return store:GetAsync(dataStoreKey(userId))
    end)

    if not ok then
        -- CRITICAL SAFETY: never fabricate defaults when loading failed.
        -- Mark as failure; server will kick after grace period rather than
        -- overwrite real data with a fresh profile.
        loadFailures[userId] = true
        warn(("[DataService] Failed to load data for %s. Refusing to overwrite."):format(player.Name))
        return nil :: any
    end

    if data == nil then
        -- Genuinely new player
        return defaultProfile(userId)
    end

    -- Data migration support: merge missing fields from default schema
    local profile = defaultProfile(userId)
    for key, value in pairs(data) do
        if profile[key] ~= nil or key == "OwnedBusinesses" or key == "Employees" then
            profile[key] = value
        end
    end

    normalizeOwnedBusinesses(profile)
    return profile
end

function DataService.getProfile(player: Player): Profile?
    local profile = profiles[player.UserId]
    if profile then
        return profile
    end

    -- Kick off load (first call); subsequent calls return the cache once ready
    if loadFailures[player.UserId] then
        return nil
    end

    if profiles[player.UserId .. "_loading"] then
        return nil
    end

    profiles[player.UserId .. "_loading"] = {} :: any

    -- Studio mode (no DataStore): load synchronously to avoid timeout races
    if not store then
        local loaded = loadProfile(player)
        if loaded then
            loaded.SessionLocked = true
            profiles[player.UserId] = loaded
        else
            loadFailures[player.UserId] = true
        end
        profiles[player.UserId .. "_loading"] = nil
        return profiles[player.UserId]
    end

    task.spawn(function()
        local ok, loaded = pcall(loadProfile, player)
        if ok and loaded then
            loaded.SessionLocked = true
            profiles[player.UserId] = loaded
        else
            loadFailures[player.UserId] = true
            warn("[DataService] Load task failed for " .. player.Name .. ": " .. tostring(loaded))
        end
        profiles[player.UserId .. "_loading"] = nil
    end)

    return nil
end

function DataService.isProfileReady(player: Player): boolean
    return profiles[player.UserId] ~= nil
end

function DataService.hasLoadFailed(player: Player): boolean
    return loadFailures[player.UserId] == true
end

function DataService.updateProfile(player: Player, mutator: (profile: Profile) -> ())
    local profile = profiles[player.UserId]
    if profile then
        mutator(profile)
    end
end

function DataService.getProfileDirect(player: Player): Profile?
    return profiles[player.UserId]
end

-- Serialize a profile into a client-safe payload (no internal flags).
function DataService.serialize(profile: Profile)
    return {
        Cash = profile.Cash,
        LifetimeEarnings = profile.LifetimeEarnings,
        Reputation = profile.Reputation,
        PrestigeLevel = profile.PrestigeLevel,
        UnlockedIndustries = profile.UnlockedIndustries,
        OwnedBusinesses = profile.OwnedBusinesses,
        Employees = profile.Employees,
        PlotId = profile.PlotId,
    }
end

local function saveProfile(player: Player)
    local profile = profiles[player.UserId]
    if not profile or not store then
        return
    end

    local payload = table.clone(profile)
    payload.SessionLocked = false

    withRetry("Save", function()
        store:UpdateAsync(dataStoreKey(player.UserId), function()
            return payload
        end)
    end)
end

function DataService.saveNow(player: Player)
    saveProfile(player)
end

function DataService.releaseProfile(player: Player)
    saveProfile(player)
    profiles[player.UserId] = nil
    loadFailures[player.UserId] = nil
end

-- Auto-save loop
function DataService.Init()
    task.spawn(function()
        while true do
            task.wait(GameConfig.AutoSaveInterval)
            for _, player in ipairs(Players:GetPlayers()) do
                task.spawn(saveProfile, player)
            end
        end
    end)

    game:BindToClose(function()
        if store then
            for _, player in ipairs(Players:GetPlayers()) do
                saveProfile(player)
            end
        end
    end)
end

return DataService
