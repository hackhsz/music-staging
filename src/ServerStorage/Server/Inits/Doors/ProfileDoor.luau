--!strict
-- The player's own choices kept on the profile: play mode, stage reveals seen, the ability
-- loadout and the Settings window. Data/Preferences checks each one; a change marks the
-- profile dirty, and the profile view follows.
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local NetworkController = require(Server.Network.NetworkController)
local DataInit = require(Server.Inits.Priority.DataInit)
local Preferences = require(Server.Data.Preferences)

local ProfileDoor = {}

-- Runs the setter on a loaded profile and marks it dirty when it changed.
local function write(player: Player, setter: (any, ...any) -> boolean, ...: any)
	local playerData = DataInit.Get()
	local profile = playerData:get(player)

	if profile ~= nil and setter(profile, ...) then
		playerData:markDirty(player)
	end
end

function ProfileDoor.Start()
	NetworkController.On("SetPlayMode", function(player: Player, payload: any)
		write(player, Preferences.SetPlayMode, payload.modeId)
	end)

	NetworkController.On("StageSeen", function(player: Player, payload: any)
		write(player, Preferences.MarkStageSeen, payload.what, payload.rank)
	end)

	NetworkController.On("SetAbilityLoadout", function(player: Player, payload: any)
		write(player, Preferences.SetAbilityLoadout, payload.abilityIds)
	end)

	NetworkController.On("SetPlayerSetting", function(player: Player, payload: any)
		write(player, Preferences.SetSetting, payload.settingId, payload.value)
	end)
end

return ProfileDoor
