--!strict
-- Coins (softCurrency), the only writer of them. Every change carries its reason, a key of
-- Shared/Analytics/Economy.Reasons (or one it excludes, such as "Cmdr"), and an optional detail
-- such as the item or offer, and is announced on Economy.OnCoinsChanged for the economy log.
--
--     object.Methods.Wallet:Add(50, "DailyGift")             --> the balance
--     object.Methods.Wallet:Spend(120, "Cosmetic", itemId)   --> false when short
local ServerStorage = game:GetService("ServerStorage")

local Signals = require(ServerStorage:WaitForChild("Server").Network.Signals).Server

local ROOT = "softCurrency"

local Wallet = {}

function Wallet.Balance(self: any): number
	return tonumber(self:Get(ROOT)) or 0
end

local function announce(self: any, delta: number, balance: number, reason: string, detail: string?)
	if delta ~= 0 then
		Signals:Fire("Economy.OnCoinsChanged", self.Player, delta, balance, reason, detail)
	end
end

-- Never takes the balance below zero.
function Wallet.Add(self: any, amount: number, reason: string, detail: string?): number
	local before = Wallet.Balance(self)
	local after = math.max(0, before + amount)

	if not self:Set(ROOT, after) then
		return before
	end

	announce(self, after - before, after, reason, detail)

	return after
end

-- False, and nothing spent, when the balance is short.
function Wallet.Spend(self: any, amount: number, reason: string, detail: string?): boolean
	local balance = Wallet.Balance(self)

	if amount < 0 or balance < amount or not self:Set(ROOT, balance - amount) then
		return false
	end

	announce(self, -amount, balance - amount, reason, detail)

	return true
end

return Wallet
