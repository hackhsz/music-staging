--!strict
-- Turns the local player's character events into the signals declared in
-- Client.Network.Signals, so nothing else connects to them. It is a priority init
-- and binds before anything listens; a module that also needs the character that
-- is already here calls ObserveCharacter.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Signals = require(Client.Network.Signals).Client

local CHARACTER_ADDED = "Character.OnCharacterAdded"
local CHARACTER_REMOVING = "Character.OnCharacterRemoving"

local CoreInit = {}

local bound = false

function CoreInit.Init(): boolean
	if bound then
		return true
	end

	bound = true

	local player = Players.LocalPlayer

	player.CharacterAdded:Connect(function(character)
		Signals:Fire(CHARACTER_ADDED, character)
	end)

	player.CharacterRemoving:Connect(function(character)
		Signals:Fire(CHARACTER_REMOVING, character)
	end)

	return true
end

function CoreInit.ObserveCharacter(callback: (Model) -> ()): any
	local connection = Signals:On(CHARACTER_ADDED, callback)
	local character = Players.LocalPlayer.Character

	if character ~= nil then
		task.spawn(callback, character)
	end

	return connection
end

return CoreInit
