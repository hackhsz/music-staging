--!strict
-- The player's own choices kept on the profile: play mode, stage reveals seen, the ability
-- loadout and the Settings window. The profile's Preferences record checks each one, and the
-- profile view follows the write.
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local NetworkController = require(Server.Network.NetworkController)
local DataInit = require(Server.Inits.Priority.DataInit)

local ProfileDoor = {}

local function preferencesOf(player: Player): any
	local profile = DataInit.Get():Get(player)

	return if profile ~= nil then profile.Methods.Preferences else nil
end

function ProfileDoor.Start()
	NetworkController.On("SetPlayMode", function(player: Player, payload: any)
		local preferences = preferencesOf(player)

		if preferences ~= nil then
			preferences:SetPlayMode(payload.modeId)
		end
	end)

	NetworkController.On("StageSeen", function(player: Player, payload: any)
		local preferences = preferencesOf(player)

		if preferences ~= nil then
			preferences:MarkStageSeen(payload.what, payload.rank)
		end
	end)

	NetworkController.On("SetAbilityLoadout", function(player: Player, payload: any)
		local preferences = preferencesOf(player)

		if preferences ~= nil then
			preferences:SetAbilityLoadout(payload.abilityIds)
		end
	end)

	NetworkController.On("SetPlayerSetting", function(player: Player, payload: any)
		local preferences = preferencesOf(player)

		if preferences ~= nil then
			preferences:SetSetting(payload.settingId, payload.value)
		end
	end)
end

return ProfileDoor
