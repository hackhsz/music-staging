local ServerStorage = game:GetService("ServerStorage")

return function(_context: any, players: { Player }, amount: number): string
	local backend = require(ServerStorage.Server.Inits.Backend).Get()

	if backend == nil then
		return "The Backend has not started yet."
	end

	for _, player in players do
		local profile = backend.PlayerData:get(player)

		if profile ~= nil then
			profile.softCurrency = math.max(0, (profile.softCurrency or 0) + amount)
			backend.PlayerData:markDirty(player)
			backend.syncProfile(player)
		end
	end

	return ("Gave %d coins to %d player(s)."):format(amount, #players)
end
