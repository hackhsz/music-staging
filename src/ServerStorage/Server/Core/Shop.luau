--!strict
-- Buying and wearing: cosmetics bought with coins and worn (InventoryService), songs bought
-- with coins, and Robux offers and passes (PurchaseService). The purchase rules live here;
-- ShopDoor only answers the client.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local SongCollection = require(Shared.Music.SongCollection)
local SongMapCatalog = require(Shared.Music.SongMapCatalog)
local DataInit = require(Server.Inits.Priority.DataInit)
local NetworkController = require(Server.Network.NetworkController)
local Signals = require(Server.Network.Signals).Server
local InventoryService = require(Server.Services.InventoryService)
local PurchaseService = require(Server.Services.PurchaseService)
local Wallet = require(Server.Data.Wallet)
local Songs = require(Server.Data.Songs)
local Funnels = require(script.Parent.Funnels)
local ProfileView = require(script.Parent.ProfileView)
local Rewards = require(script.Parent.Rewards)
local World = require(script.Parent.World)

local Shop = {}

Shop.Inventory = InventoryService.new(DataInit.Get())
Shop.Purchases = PurchaseService.new(DataInit.Get(), Rewards.Service)

local started = false

function Shop.Coins(player: Player): number
	local profile = DataInit.Get():get(player)

	return if profile ~= nil then Wallet.Balance(profile) else 0
end

function Shop.Equip(player: Player, cosmeticId: string): boolean
	if not Shop.Inventory:equip(player, cosmeticId) then
		return false
	end

	World.CosmeticVisuals:applyEquipped(player)

	return true
end

function Shop.Unequip(player: Player, category: string): boolean
	if not Shop.Inventory:unequip(player, category) then
		return false
	end

	World.CosmeticVisuals:applyEquipped(player)

	return true
end

function Shop.BuyCosmetic(player: Player, cosmeticId: string): (boolean, string?)
	Funnels.Service:shop(player, "purchase_requested")

	local ok, reason = Shop.Inventory:purchase(player, cosmeticId)

	if ok then
		Funnels.Service:shop(player, "purchased")
		DataInit.Get():save(player)
	end

	return ok, reason
end

function Shop.BuySong(player: Player, songId: string): (boolean, string)
	Funnels.Service:shop(player, "purchase_requested")

	local playerData = DataInit.Get()
	local profile = playerData:get(player)

	if profile == nil then
		return false, "profile_not_loaded"
	elseif SongMapCatalog.getMap(songId) == nil then
		return false, "unknown_song"
	elseif SongCollection.isUnlocked(songId, profile) then
		return false, "already_unlocked"
	end

	local rule = SongCollection.getRule(songId)

	-- Achievement-gated tracks are never coin-purchasable.
	if rule == nil or rule.type ~= "soft_currency" or not SongCollection.UnlockRules.SoftCurrencyUnlock then
		return false, "locked_requirement"
	end

	if not Wallet.Spend(profile, tonumber(rule.price) or 0) then
		return false, "insufficient_funds"
	end

	Songs.Unlock(profile, songId)
	playerData:markDirty(player)
	Funnels.Service:shop(player, "purchased")
	playerData:save(player)

	return true, "purchased"
end

function Shop.Start()
	if started then
		return
	end

	started = true

	DataInit.ObserveLoaded(function(player: Player)
		task.spawn(Shop.Purchases.refreshPasses, Shop.Purchases, player)
	end)

	Signals:On("Shop.OnRobuxGranted", function(player: Player, itemId: string)
		NetworkController.SendTo(player, "PurchaseResult", {
			ok = true,
			kind = "robux",
			itemId = itemId,
			reason = "purchased",
			softCurrency = Shop.Coins(player),
		})
		ProfileView.Sync(player)
	end)

	Shop.Purchases:start()
end

return Shop
