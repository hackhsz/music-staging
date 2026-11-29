--!strict
-- The player's own choices kept on the profile: play mode, stage reveals seen, the
-- ability loadout and the Settings window.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local RankCatalog = require(Shared.Catalogs.RankCatalog)
local AbilityCatalog = require(Shared.Catalogs.AbilityCatalog)
local PlayerSettings = require(Shared.Configurations.PlayerSettings)
local NetworkController = require(Server.Network.NetworkController)
local BackendInit = require(Server.Inits.Backend)

local STAGE_SEEN_KEYS = { reveal = "stageRevealSeen", notice = "stageNoticeSeen" }

local ProfileDoor = {}

function ProfileDoor.Start()
	BackendInit.Observe(function(backend: any)
		NetworkController.On("SetPlayMode", function(player: Player, payload: any)
			if not RankCatalog.PlayModes[payload.modeId] then
				return
			end

			local profile = backend.PlayerData:get(player)

			if profile == nil or profile.playMode == payload.modeId then
				return
			end

			profile.playMode = payload.modeId
			backend.PlayerData:markDirty(player)
			backend.syncProfile(player)
		end)

		NetworkController.On("StageSeen", function(player: Player, payload: any)
			local profile = backend.PlayerData:get(player)
			local key = STAGE_SEEN_KEYS[payload.what]

			-- Only the stage the player is on can be marked, so a client cannot skip a later reveal.
			if profile == nil or key == nil or payload.rank ~= RankCatalog.clampRank(profile.rank) then
				return
			end

			if (tonumber(profile[key]) or 0) >= payload.rank then
				return
			end

			profile[key] = payload.rank
			backend.PlayerData:markDirty(player)
			backend.syncProfile(player)
		end)

		NetworkController.On("SetAbilityLoadout", function(player: Player, payload: any)
			local profile = backend.PlayerData:get(player)

			if profile == nil then
				return
			end

			profile.abilityLoadout = AbilityCatalog.sanitizeLoadout(payload.abilityIds)
			backend.PlayerData:markDirty(player)
			backend.syncProfile(player)
		end)

		-- A preference only: nothing here changes a grade, so the client applies it at once
		-- and this just keeps it for next time.
		NetworkController.On("SetPlayerSetting", function(player: Player, payload: any)
			local value = PlayerSettings.sanitize(payload.settingId, payload.value)
			local profile = backend.PlayerData:get(player)

			if value == nil or profile == nil then
				return
			end

			if type(profile.settings) ~= "table" then
				profile.settings = {}
			end

			profile.settings[payload.settingId] = value
			backend.PlayerData:markDirty(player)
		end)
	end)
end

return ProfileDoor
