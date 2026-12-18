--!strict
-- MonetizationService: Ethical monetization via MarketplaceService.
-- Only real Roblox passes/products are processed. No fake purchases.
-- IDs are configured in GameConfig.Monetization; zero IDs are skipped safely.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared.Config.GameConfig)
local Network = require(Shared.Modules.Network)

local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)

local MonetizationService = {}

local vipOwners: { [number]: boolean } = {}

local function hasPass(player: Player, passId: number): boolean
    if passId <= 0 then
        return false
    end
    local ok, owns = pcall(function()
        return MarketplaceService:UserOwnsGamePassAsync(player.UserId, passId)
    end)
    return ok and owns
end

function MonetizationService.isVip(player: Player): boolean
    return vipOwners[player.UserId] == true
end

local function onProcessReceipt(player: Player, productId: number): Enum.ProductPurchaseDecision
    local config = GameConfig.Monetization

    if productId == config.CashPackSmallProductId and config.CashPackSmallProductId > 0 then
        EconomyService.addCash(player, 25000, false)
        return Enum.ProductPurchaseDecision.PurchaseGranted
    elseif productId == config.CashPackLargeProductId and config.CashPackLargeProductId > 0 then
        EconomyService.addCash(player, 150000, false)
        return Enum.ProductPurchaseDecision.PurchaseGranted
    end

    return Enum.ProductPurchaseDecision.NotProcessedYet
end

function MonetizationService.Init()
    MarketplaceService.ProcessReceipt = function(receiptInfo)
        local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
        if not player then
            return Enum.ProductPurchaseDecision.NotProcessedYet
        end
        return onProcessReceipt(player, receiptInfo.ProductId)
    end

    Players.PlayerAdded:Connect(function(player)
        task.spawn(function()
            if hasPass(player, GameConfig.Monetization.VipPassId) then
                vipOwners[player.UserId] = true
                Network.getRemote("Notification"):FireClient(player, "VIP perks active!", "success")
            end
            if hasPass(player, GameConfig.Monetization.DoubleIncomePassId) then
                vipOwners[player.UserId .. "_2x"] = true
            end
        end)
    end)

    Players.PlayerRemoving:Connect(function(player)
        vipOwners[player.UserId] = nil
        vipOwners[player.UserId .. "_2x"] = nil
    end)

    print("[MonetizationService] Ready (ethical mode, no fake purchases).")
end

return MonetizationService
