--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)

export type GiftState = "waiting" | "ready" | "claimed"
-- coins is false for a gift that is an item, which hides the coin icon.
export type GiftPrize = { text: string, coins: boolean, color: Color3 }
export type Gift = { state: GiftState, label: string }

-- A nil value keeps what the designer authored.
export type Values = {
	Played: Fusion.Value<string?>,
	CodeResult: Fusion.Value<{ text: string, ok: boolean }?>,
	-- By gift id; one table, set again after each change.
	Gifts: Fusion.Value<{ [string]: Gift }>,
	Prizes: Fusion.Value<{ [string]: GiftPrize }>,
}

local Values = {}

function Values.new(scope: Fusion.Scope<typeof(Fusion)>): Values
	return {
		Played = scope:Value(nil :: string?),
		CodeResult = scope:Value(nil :: { text: string, ok: boolean }?),
		Gifts = scope:Value({} :: { [string]: Gift }),
		Prizes = scope:Value({} :: { [string]: GiftPrize }),
	}
end

return Values
