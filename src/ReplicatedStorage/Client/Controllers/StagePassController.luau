--!strict
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local ShopCatalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Catalogs"):WaitForChild("ShopCatalog"))
local Interface = require(Client.Interface)
local NetworkController = require(Client.Network.NetworkController)
local Telemetry = require(Client.Network.Telemetry)
local ClientProfile = require(Client.Core.ClientProfile)

local PASS_OFFER_ID = "stage-pass"
local READY = "ready"

type Deps = {
	network: NetworkController.Network,
	hud: Interface.Interface,
}

type Fields = {
	deps: Deps,
}

-- The Stage Pass window: the season track the server pushes with the profile, and the
-- claims sent back. The server decides every claim; this only asks.
local StagePassController = {}
StagePassController.__index = StagePassController

export type StagePassController = typeof(setmetatable({} :: Fields, StagePassController))

local function hasReadyTier(snapshot: any): boolean
	if type(snapshot) ~= "table" or type(snapshot.tiers) ~= "table" then
		return false
	end

	for _, tier in snapshot.tiers do
		if tier.freeState == READY or tier.passState == READY then
			return true
		end
	end

	return false
end

function StagePassController.new(deps: Deps): StagePassController
	return setmetatable({ deps = deps } :: Fields, StagePassController)
end

function StagePassController.start(self: StagePassController)
	local hud = self.deps.hud
	local network = self.deps.network

	hud.menu:bindPass(function()
		hud.stagePass:setVisible(not hud.stagePass:isVisible())
	end)
	local offer = ShopCatalog.getOffer(PASS_OFFER_ID)
	local productId = if offer ~= nil then offer.productId else nil

	hud.stagePass:setUnlockOffer(
		if offer ~= nil then offer.robux else 0,
		ShopCatalog.RobuxSalesOpen and productId ~= nil
	)
	hud.stagePass:bindUnlock(function()
		local ok, err = pcall(MarketplaceService.PromptProductPurchase, MarketplaceService, Players.LocalPlayer, productId)

		if not ok then
			warn("[DanceDanceStep] Stage Pass prompt failed: " .. tostring(err))
		end
	end)
	hud.stagePass:bindClaim(function(tier, row)
		network.Send("ClaimPassTier", { tier = tier, row = row })
	end)
	ClientProfile.Observe(function(payload)
		if type(payload) == "table" then
			hud.stagePass:update(payload.stagePass)
			hud.menu:setPassReady(hasReadyTier(payload.stagePass))
		end
	end)
end

function StagePassController.open(self: StagePassController)
	self.deps.hud.stagePass:setVisible(true)
	Telemetry.step("StagePass", "opened")
end

return StagePassController
