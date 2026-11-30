local ServerStorage = game:GetService("ServerStorage")

return function(_context: any, players: { Player }, songId: string): string
	local backend = require(ServerStorage.Server.Inits.Backend).Get()

	if backend == nil then
		return "The Backend has not started yet."
	end

	for _, player in players do
		local profile = backend.PlayerData:get(player)

		if profile ~= nil then
			profile.unlockedSongs = profile.unlockedSongs or {}

			if not table.find(profile.unlockedSongs, songId) then
				table.insert(profile.unlockedSongs, songId)
			end

			backend.PlayerData:markDirty(player)
			backend.syncProfile(player)
			backend.sendSongCatalog(player)
		end
	end

	return ("Unlocked %s for %d player(s)."):format(songId, #players)
end
