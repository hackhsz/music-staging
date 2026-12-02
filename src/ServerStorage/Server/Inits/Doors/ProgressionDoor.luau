--!strict
-- Progression's asks: MarkStageRevealed, the client has shown a stage's stage-up reveal. Resolves
-- the player's progression and hands the ask over; decides nothing.
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local NetworkController = require(Server.Network.NetworkController)
local ProgressionHarness = require(Server.Harnesses.ProgressionHarness)

local ProgressionDoor = {}

function ProgressionDoor.Start()
	NetworkController.On("MarkStageRevealed", function(player: Player, payload: any)
		local progression = ProgressionHarness.Get(player)

		if progression ~= nil then
			progression:MarkRevealed(payload.stageId)
		end
	end)
end

return ProgressionDoor
