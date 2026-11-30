--!strict
-- Player data: loads each player's profile as they join and announces it on
-- Data.OnProfileLoaded, saves on a timer and at shutdown, and ends the session once
-- every other system has let go of a leaving player. A priority init, so any module
-- can use DataInit.Get() from its first line.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local PlayerDataService = require(Server.Services.PlayerDataService)
local Signals = require(Server.Network.Signals).Server
local CoreInit = require(script.Parent.CoreInit)
local TickClock = require(Shared.Utility.TickClock)

local AUTOSAVE_SECONDS = 60

local DataInit = {}

local playerData = PlayerDataService.new()
local loaded: { [Player]: boolean } = {}
local started = false

local function load(player: Player)
	local profile = playerData:load(player)

	if profile ~= nil and player.Parent == Players then
		loaded[player] = true
		Signals:Fire("Data.OnProfileLoaded", player, profile)
	end
end

function DataInit.Init(): boolean
	if started then
		return true
	end

	started = true

	CoreInit.ObservePlayers(function(player: Player)
		task.spawn(load, player)
	end)

	Signals:On("Player.OnPlayerRemoving", function(player: Player)
		loaded[player] = nil

		-- Deferred, so every system clearing this player still finds the profile.
		task.defer(function()
			playerData:release(player)
		end)
	end)

	TickClock.Every(AUTOSAVE_SECONDS, function()
		playerData:saveAll()
	end)

	game:BindToClose(function()
		playerData:saveAll()
	end)

	return true
end

function DataInit.Get(): any
	return playerData
end

function DataInit.IsLoaded(player: Player): boolean
	return loaded[player] == true
end

-- Calls back with (player, profile) for every profile already loaded, then for each one
-- as it loads, so a system that starts late misses nobody.
function DataInit.ObserveLoaded(callback: (Player, any) -> ()): any
	local connection = Signals:On("Data.OnProfileLoaded", callback)

	for player in loaded do
		local profile = playerData:get(player)

		if profile ~= nil then
			task.spawn(callback, player, profile)
		end
	end

	return connection
end

return DataInit
