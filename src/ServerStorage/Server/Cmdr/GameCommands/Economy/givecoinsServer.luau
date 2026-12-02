local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local DataInit = require(Server.Inits.Priority.DataInit)

return function(_context: any, players: { Player }, amount: number): string
	local given = 0

	for _, player in players do
		local profile = DataInit.Get():Get(player)

		if profile ~= nil then
			profile.Methods.Wallet:Add(amount, "Cmdr")
			given += 1
		end
	end

	return ("Gave %d coins to %d player(s)."):format(amount, given)
end
