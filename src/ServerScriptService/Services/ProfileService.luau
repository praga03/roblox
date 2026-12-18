--!strict
-- ProfileService (server side of profile state access).
-- Exposes RemoteFunction endpoints for client data requests with
-- strict sanitization.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Network = require(Shared.Modules.Network)

local DataService = require(script.Parent.DataService)

local ProfileService = {}

function ProfileService.Init()
    Network.getRemoteFunction("GetProfileState").OnServerInvoke = function(player)
        local profile = DataService.getProfileDirect(player)
        if not profile then
            return nil
        end
        return DataService.serialize(profile)
    end
end

return ProfileService
