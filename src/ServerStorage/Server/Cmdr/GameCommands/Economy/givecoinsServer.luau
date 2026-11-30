local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local DataInit = require(Server.Inits.Priority.DataInit)
local Wallet = require(Server.Data.Wallet)

return function(_context: any, players: { Player }, amount: number): string
	local playerData = DataInit.Get()
	local given = 0

	for _, player in players do
		local profile = playerData:get(player)

		if profile ~= nil then
			Wallet.Add(profile, amount)
			playerData:markDirty(player)
			given += 1
		end
	end

	return ("Gave %d coins to %d player(s)."):format(amount, given)
end
