--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local CosmeticsCatalog = require(Shared:WaitForChild("Catalogs"):WaitForChild("CosmeticsCatalog"))

export type Item = {
	kind: string,
	id: string,
	displayName: string,
	glyph: string?,
	icon: string?,
	rarity: string?,
	category: string,
	equipped: boolean,
}

export type Values = {
	Tab: Fusion.Value<number>,
	Picked: Fusion.Value<number>,
	Items: Fusion.Value<{ Item }>,
	-- The owned items the picked tab shows, in order.
	Shown: Fusion.Computed<{ Item }>,
	-- The picked item; nil when the tab has none.
	Item: Fusion.Computed<Item?>,
	-- Whether the avatar preview shows the item; nil before the first draw.
	Previewing: Fusion.Value<boolean?>,
	ShopBound: Fusion.Value<boolean>,
}

local Values = {}

function Values.new(scope: Fusion.Scope<typeof(Fusion)>): Values
	local tab = scope:Value(1)
	local picked = scope:Value(1)
	local items = scope:Value({} :: { Item })
	local shown = scope:Computed(function(use): { Item }
		local info = CosmeticsCatalog.WardrobeTabs[use(tab)]
		local categories = if info ~= nil then info.categories else nil
		local list = {}

		for _, item in use(items) do
			if categories == nil or table.find(categories, item.category) ~= nil then
				table.insert(list, item)
			end
		end

		return list
	end)

	return {
		Tab = tab,
		Picked = picked,
		Items = items,
		Shown = shown,
		Item = scope:Computed(function(use): Item?
			return use(shown)[use(picked)]
		end),
		Previewing = scope:Value(nil :: boolean?),
		ShopBound = scope:Value(false),
	}
end

return Values
