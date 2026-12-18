--!strict
-- Network: Centralized remote management shared between server and client.
-- Remotes are created once here, so both sides reference identical names.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Network = {}

-- All remote names in one authoritative list.
local REMOTE_NAMES = {
    -- Server -> Client
    "BalanceUpdated",          -- (cash, incomePerSec)
    "ProfileSynced",           -- (fullProfilePayload)
    "PlotAssigned",            -- (plotId, plotCenterCFrame, plotSize)
    "PlotStateUpdated",        -- (plotPayload)
    "Notification",            -- (message, kind)
    "BusinessUnlocked",        -- (industryId)
    "BuildingConstructed",     -- (buildingId, positionCFrame)
    "PrestigeComplete",        -- (newPrestigeLevel, bonusPercent)

    -- Client -> Server (RemoteEvents)
    "RequestClaimPlot",
    "RequestPurchaseBuilding", -- (buildingId, positionCFrame)
    "RequestUnlockIndustry",   -- (industryId)
    "RequestUpgradeBusiness",  -- (buildingId)
    "RequestHireEmployee",     -- (buildingId, roleId)
    "RequestMoveBuilding",     -- (buildingId, positionCFrame)
    "RequestPrestige",
    "RequestBuildingPreview",  -- client asks for a validation check before final placement
}

local REMOTE_FUNCTIONS = {
    -- Client -> Server (RemoteFunctions, expect a return value)
    "GetProfileState",         -- returns serialized profile
    "GetPlacementValidity",    -- (buildingId, positionCFrame) -> (valid: boolean, reason: string)
}

-- Ensure container exists
local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes")
if not remotesFolder then
    remotesFolder = Instance.new("Folder")
    remotesFolder.Name = "Remotes"
    remotesFolder.Parent = ReplicatedStorage
end

-- Lazily create/get a RemoteEvent by name.
function Network.getRemote(name: string): RemoteEvent
    assert(table.find(REMOTE_NAMES, name), "Unknown remote event name: " .. tostring(name))
    local remote = remotesFolder:FindFirstChild(name)
    if not remote then
        remote = Instance.new("RemoteEvent")
        remote.Name = name
        remote.Parent = remotesFolder
    end
    return remote :: RemoteEvent
end

-- Lazily create/get a RemoteFunction by name.
function Network.getRemoteFunction(name: string): RemoteFunction
    assert(table.find(REMOTE_FUNCTIONS, name), "Unknown remote function name: " .. tostring(name))
    local remote = remotesFolder:FindFirstChild(name)
    if not remote then
        remote = Instance.new("RemoteFunction")
        remote.Name = name
        remote.Parent = remotesFolder
    end
    return remote :: RemoteFunction
end

return table.freeze(Network)
