--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)

export type Values = {
	-- The server's pass snapshot; nil until the first one arrives.
	Snapshot: Fusion.Value<any>,
	UnlockOpen: Fusion.Value<boolean>,
	UnlockText: Fusion.Value<string>,
	-- The reward in the preview; nil until the first snapshot picks one.
	PickedTier: Fusion.Value<number?>,
	PickedRow: Fusion.Value<string>,
	-- The picked tier's entry in the snapshot.
	Picked: Fusion.Computed<any>,
}

local Values = {}

function Values.new(scope: Fusion.Scope<typeof(Fusion)>): Values
	local snapshot = scope:Value(nil :: any)
	local pickedTier = scope:Value(nil :: number?)

	return {
		Snapshot = snapshot,
		UnlockOpen = scope:Value(false),
		UnlockText = scope:Value("UNLOCK PASS · COMING SOON"),
		PickedTier = pickedTier,
		PickedRow = scope:Value("free"),
		Picked = scope:Computed(function(use): any
			local current, tier = use(snapshot), use(pickedTier)

			return if current ~= nil and tier ~= nil then current.tiers[tier] else nil
		end),
	}
end

return Values
