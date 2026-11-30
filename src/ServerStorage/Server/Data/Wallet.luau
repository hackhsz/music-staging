--!strict
-- A profile's coins (softCurrency). Every change to them goes through here; the caller
-- marks the profile dirty.
local Wallet = {}

function Wallet.Balance(profile: any): number
	return tonumber(profile.softCurrency) or 0
end

-- Never takes the balance below zero.
function Wallet.Add(profile: any, amount: number): number
	profile.softCurrency = math.max(0, Wallet.Balance(profile) + amount)

	return profile.softCurrency
end

-- False, and nothing spent, when the balance is short.
function Wallet.Spend(profile: any, amount: number): boolean
	if amount < 0 or Wallet.Balance(profile) < amount then
		return false
	end

	profile.softCurrency = Wallet.Balance(profile) - amount

	return true
end

return Wallet
