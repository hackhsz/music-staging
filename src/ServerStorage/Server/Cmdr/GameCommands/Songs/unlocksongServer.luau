local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local DataInit = require(Server.Inits.Priority.DataInit)
local ProfileView = require(Server.Core.ProfileView)
local Songs = require(Server.Data.Songs)

return function(_context: any, players: { Player }, songId: string): string
	local playerData = DataInit.Get()
	local unlocked = 0

	for _, player in players do
		local profile = playerData:get(player)

		if profile ~= nil and Songs.Unlock(profile, songId) then
			playerData:markDirty(player)
			ProfileView.SendSongCatalog(player)
			unlocked += 1
		end
	end

	return ("Unlocked %s for %d player(s)."):format(songId, unlocked)
end
