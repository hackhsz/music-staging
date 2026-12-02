local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local DataInit = require(Server.Inits.Priority.DataInit)
local ProfileView = require(Server.Core.ProfileView)

return function(_context: any, players: { Player }, songId: string): string
	local unlocked = 0

	for _, player in players do
		local profile = DataInit.Get():Get(player)

		if profile ~= nil and profile.Methods.Songs:Unlock(songId) then
			ProfileView.SendSongCatalog(player)
			unlocked += 1
		end
	end

	return ("Unlocked %s for %d player(s)."):format(songId, unlocked)
end
