--!strict
-- Buying and wearing cosmetics, and buying songs. Shop decides; this answers.
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local NetworkController = require(Server.Network.NetworkController)
local ProfileView = require(Server.Core.ProfileView)
local Shop = require(Server.Core.Shop)

local ShopDoor = {}

local function answer(player: Player, kind: string, itemId: string, ok: boolean, reason: string?)
	NetworkController.SendTo(player, "PurchaseResult", {
		ok = ok,
		kind = kind,
		itemId = itemId,
		reason = reason,
		softCurrency = Shop.Coins(player),
	})
end

function ShopDoor.Start()
	NetworkController.On("EquipCosmetic", function(player: Player, payload: any)
		if Shop.Equip(player, payload.cosmeticId) then
			ProfileView.Sync(player)
		end
	end)

	NetworkController.On("UnequipCosmetic", function(player: Player, payload: any)
		if Shop.Unequip(player, payload.category) then
			ProfileView.Sync(player)
		end
	end)

	NetworkController.On("PurchaseCosmetic", function(player: Player, payload: any)
		local ok, reason = Shop.BuyCosmetic(player, payload.cosmeticId)
		answer(player, "cosmetic", payload.cosmeticId, ok, reason)

		if ok then
			ProfileView.Sync(player)
		end
	end)

	NetworkController.On("PurchaseSong", function(player: Player, payload: any)
		local ok, reason = Shop.BuySong(player, payload.songId)
		answer(player, "song", payload.songId, ok, reason)

		if ok then
			ProfileView.Sync(player)
			ProfileView.SendSongCatalog(player)
		end
	end)
end

return ShopDoor
