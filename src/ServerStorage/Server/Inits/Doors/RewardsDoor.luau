--!strict
-- Claiming a reward, a pass tier or a code; each answers with PurchaseResult.
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local NetworkController = require(Server.Network.NetworkController)
local DataInit = require(Server.Inits.Priority.DataInit)
local ProfileView = require(Server.Core.ProfileView)
local Rewards = require(Server.Core.Rewards)
local CodeService = require(Server.Services.CodeService)

local RewardsDoor = {}

function RewardsDoor.Start()
	NetworkController.On("ClaimReward", function(player: Player, payload: any)
		local ok, reason, reward = Rewards.Service:claimReward(player, payload.rewardId)
		local profile = DataInit.Get():GetData(player)

		NetworkController.SendTo(player, "PurchaseResult", {
			ok = ok,
			kind = "reward",
			itemId = payload.rewardId,
			reason = reason,
			softCurrency = profile ~= nil and profile.softCurrency or 0,
			reward = reward,
		})

		if ok then
			ProfileView.Sync(player)
		end
	end)

	NetworkController.On("ClaimPassTier", function(player: Player, payload: any)
		local ok, reason, reward = Rewards.Service:claimPassTier(player, math.floor(payload.tier), payload.row)
		local profile = DataInit.Get():GetData(player)

		NetworkController.SendTo(player, "PurchaseResult", {
			ok = ok,
			kind = "pass",
			itemId = ("%s:%d"):format(payload.row, math.floor(payload.tier)),
			reason = reason,
			softCurrency = profile ~= nil and profile.softCurrency or 0,
			reward = reward,
		})

		if ok then
			ProfileView.Sync(player)
		end
	end)

	NetworkController.On("RedeemCode", function(player: Player, payload: any)
		local ok, reason, coins = Rewards.Codes:redeem(player, payload.code)
		local profile = DataInit.Get():GetData(player)

		NetworkController.SendTo(player, "PurchaseResult", {
			ok = ok,
			kind = "code",
			itemId = CodeService.normalize(payload.code),
			reason = reason,
			softCurrency = profile ~= nil and profile.softCurrency or 0,
			reward = if ok then { type = "soft_currency", amount = coins } else nil,
		})

		if ok then
			ProfileView.Sync(player)
		end
	end)
end

return RewardsDoor
