--!strict
-- Turns Roblox's player and character events into the signals declared in
-- Server.Network.Signals, so nothing else connects to Players. It is a priority
-- init and binds before any other init starts; a module that needs every player
-- calls ObservePlayers, which hands it the players already here and then each one
-- who joins, whichever order the inits started in.
local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local Signals = require(Server.Network.Signals).Server

local PLAYER_ADDED = "Player.OnPlayerAdded"
local PLAYER_REMOVING = "Player.OnPlayerRemoving"
local CHARACTER_ADDED = "Player.Character.OnCharacterAdded"
local CHARACTER_REMOVING = "Player.Character.OnCharacterRemoving"

local CoreInit = {}

local bound = false
local tracked: { [Player]: { RBXScriptConnection } } = {}

local function bindPlayer(player: Player)
	if tracked[player] ~= nil then
		return
	end

	tracked[player] = {
		player.CharacterAdded:Connect(function(character)
			Signals:Fire(CHARACTER_ADDED, player, character)
		end),
		player.CharacterRemoving:Connect(function(character)
			Signals:Fire(CHARACTER_REMOVING, player, character)
		end),
	}

	Signals:Fire(PLAYER_ADDED, player)
end

local function unbindPlayer(player: Player)
	local connections = tracked[player]

	if connections == nil then
		return
	end

	-- Fired while the player is still tracked, so a listener releasing what it
	-- held for them still sees them as here.
	Signals:Fire(PLAYER_REMOVING, player)
	tracked[player] = nil

	for _, connection in connections do
		connection:Disconnect()
	end
end

function CoreInit.Init(): boolean
	if bound then
		return true
	end

	bound = true
	Players.PlayerAdded:Connect(bindPlayer)
	Players.PlayerRemoving:Connect(unbindPlayer)

	for _, player in Players:GetPlayers() do
		bindPlayer(player)
	end

	return true
end

function CoreInit.IsTracking(player: Player): boolean
	return tracked[player] ~= nil
end

function CoreInit.ObservePlayers(callback: (Player) -> ()): any
	local connection = Signals:On(PLAYER_ADDED, callback)

	for player in tracked do
		task.spawn(callback, player)
	end

	return connection
end

function CoreInit.ObserveCharacters(callback: (Player, Model) -> ()): any
	local connection = Signals:On(CHARACTER_ADDED, callback)

	for player in tracked do
		local character = player.Character

		if character ~= nil then
			task.spawn(callback, player, character)
		end
	end

	return connection
end

return CoreInit
