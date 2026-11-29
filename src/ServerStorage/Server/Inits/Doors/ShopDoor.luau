--!strict
-- Buying and wearing cosmetics, and buying songs.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local SongMapCatalog = require(Shared.Music.SongMapCatalog)
local SongCollection = require(Shared.Music.SongCollection)
local NetworkController = require(Server.Network.NetworkController)
local BackendInit = require(Server.Inits.Backend)

local ShopDoor = {}

function ShopDoor.Start()
	BackendInit.Observe(function(backend: any)
		NetworkController.On("EquipCosmetic", function(player: Player, payload: any)
			local equipped = backend.Inventory:equip(player, payload.cosmeticId)

			if equipped then
				backend.CosmeticVisuals:applyEquipped(player)
				backend.syncProfile(player)
			end
		end)

		NetworkController.On("UnequipCosmetic", function(player: Player, payload: any)
			if backend.Inventory:unequip(player, payload.category) then
				backend.CosmeticVisuals:applyEquipped(player)
				backend.syncProfile(player)
			end
		end)

		NetworkController.On("PurchaseCosmetic", function(player: Player, payload: any)
			backend.Funnels:shop(player, "purchase_requested")

			local ok, reason = backend.Inventory:purchase(player, payload.cosmeticId)
			local profile = backend.PlayerData:get(player)

			NetworkController.SendTo(player, "PurchaseResult", {
				ok = ok,
				kind = "cosmetic",
				itemId = payload.cosmeticId,
				reason = reason,
				softCurrency = profile ~= nil and profile.softCurrency or 0,
			})

			if ok then
				backend.Funnels:shop(player, "purchased")
				backend.PlayerData:save(player)
				backend.syncProfile(player)
			end
		end)

		NetworkController.On("PurchaseSong", function(player: Player, payload: any)
			backend.Funnels:shop(player, "purchase_requested")

			local profile = backend.PlayerData:get(player)
			local ok = false
			local reason

			if profile == nil then
				reason = "profile_not_loaded"
			elseif SongMapCatalog.getMap(payload.songId) == nil then
				reason = "unknown_song"
			elseif SongCollection.isUnlocked(payload.songId, profile) then
				reason = "already_unlocked"
			else
				local rule = SongCollection.getRule(payload.songId)

				if rule == nil or rule.type ~= "soft_currency" or not SongCollection.UnlockRules.SoftCurrencyUnlock then
					-- Achievement-gated tracks are never coin-purchasable.
					reason = "locked_requirement"
				elseif (profile.softCurrency or 0) < (tonumber(rule.price) or 0) then
					reason = "insufficient_funds"
				else
					profile.softCurrency -= tonumber(rule.price) or 0
					table.insert(profile.unlockedSongs, payload.songId)
					backend.PlayerData:markDirty(player)
					ok = true
					reason = "purchased"
				end
			end

			NetworkController.SendTo(player, "PurchaseResult", {
				ok = ok,
				kind = "song",
				itemId = payload.songId,
				reason = reason,
				softCurrency = profile ~= nil and profile.softCurrency or 0,
			})

			if ok then
				backend.Funnels:shop(player, "purchased")
				backend.PlayerData:save(player)
				backend.syncProfile(player)
				backend.sendSongCatalog(player)
			end
		end)
	end)
end

return ShopDoor
