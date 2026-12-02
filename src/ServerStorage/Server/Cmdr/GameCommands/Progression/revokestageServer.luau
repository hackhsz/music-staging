local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local ProgressionHarness = require(Server.Harnesses.ProgressionHarness)

return function(_context: any, players: { Player }, stageId: string): string
	local taken = 0

	for _, player in players do
		local progression = ProgressionHarness.Get(player)

		if progression ~= nil and progression.Profile.Methods.SongCollection:RevokeStage(stageId) then
			taken += 1
		end
	end

	return ("Took stage %s from %d player(s)."):format(stageId, taken)
end
