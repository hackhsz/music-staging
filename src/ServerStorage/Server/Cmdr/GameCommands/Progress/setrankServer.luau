local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local DataInit = require(Server.Inits.Priority.DataInit)

return function(_context: any, players: { Player }, rank: number): string
	if rank < 1 then
		return "A rank starts at 1."
	end

	local playerData = DataInit.Get()

	for _, player in players do
		local profile = playerData:get(player)

		if profile ~= nil then
			profile.rank = rank
			playerData:markDirty(player)
		end
	end

	return ("Set %d player(s) to rank %d."):format(#players, rank)
end
