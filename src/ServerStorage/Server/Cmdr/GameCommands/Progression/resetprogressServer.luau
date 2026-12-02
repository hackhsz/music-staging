local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local ProgressionHarness = require(Server.Harnesses.ProgressionHarness)

return function(_context: any, players: { Player }): string
	local reset = 0

	for _, player in players do
		local progression = ProgressionHarness.Get(player)

		if progression ~= nil then
			progression.Profile.Methods.SongCollection:Reset()
			reset += 1
		end
	end

	return ("Reset progress for %d player(s)."):format(reset)
end
