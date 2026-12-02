--!strict
-- Coins, read. Spending and earning are the server's.
local Wallet = {}

function Wallet.Balance(self: any): number
	return tonumber(self:Get("softCurrency")) or 0
end

-- Callback(balance) now and on every change.
function Wallet.Observe(self: any, callback: (number) -> ()): any
	return self:Observe("softCurrency", function(coins: any)
		callback(tonumber(coins) or 0)
	end)
end

return Wallet
