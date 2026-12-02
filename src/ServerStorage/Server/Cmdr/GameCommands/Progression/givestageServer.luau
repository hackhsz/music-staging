local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local ProgressionHarness = require(Server.Harnesses.ProgressionHarness)

return function(_context: any, players: { Player }, stageId: string): string
	local given = 0

	for _, player in players do
		local progression = ProgressionHarness.Get(player)

		if progression ~= nil and progression.Profile.Methods.SongCollection:GiveStage(stageId) then
			progression:Reconcile()
			given += 1
		end
	end

	return ("Gave stage %s to %d player(s)."):format(stageId, given)
end
