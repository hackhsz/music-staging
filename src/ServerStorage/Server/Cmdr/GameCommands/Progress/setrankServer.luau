local ServerStorage = game:GetService("ServerStorage")

return function(_context: any, players: { Player }, rank: number): string
	local backend = require(ServerStorage.Server.Inits.Backend).Get()

	if backend == nil then
		return "The Backend has not started yet."
	end

	if rank < 1 then
		return "A rank starts at 1."
	end

	for _, player in players do
		local profile = backend.PlayerData:get(player)

		if profile ~= nil then
			profile.rank = rank
			backend.PlayerData:markDirty(player)
			backend.syncProfile(player)
		end
	end

	return ("Set %d player(s) to rank %d."):format(#players, rank)
end
