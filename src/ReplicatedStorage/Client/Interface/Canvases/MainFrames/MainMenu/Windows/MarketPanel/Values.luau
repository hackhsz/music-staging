--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)

-- sellable is false for one of your own items whose sale location keeps it out of games.
export type Item = {
	name: string,
	glyph: string,
	icon: string?,
	assetId: number?,
	price: number?,
	forSale: boolean,
	sellable: boolean?,
}
-- owner is nil for a free stall; mine is the local player's own stall.
export type Stall = { id: string, name: string, owner: string?, mine: boolean, items: { Item } }
-- What the action button says and, when it can be pressed, what it does: claim a stall,
-- add an item, remove one or buy one, with the stall or asset it acts on.
export type Action = { label: string, kind: ("claim" | "add" | "remove" | "buy")?, target: any }

export type Values = {
	-- nil until the first render, so the designer's window shows as authored.
	Stalls: Fusion.Value<{ Stall }?>,
	Open: Fusion.Value<boolean>,
	HasStall: Fusion.Value<boolean>,
	ActionsBound: Fusion.Value<boolean>,
	Stall: Fusion.Value<number>,
	Picked: Fusion.Value<number>,
	Browsing: Fusion.Value<boolean>,
	Creations: Fusion.Value<{ Item }>,
	Notice: Fusion.Value<string?>,
	Current: Fusion.Computed<Stall?>,
	-- MY ITEMS is on and the picked stall is yours.
	IsBrowsing: Fusion.Computed<boolean>,
	-- The cards: the stall's rack, or your creations while browsing.
	Rack: Fusion.Computed<{ Item }>,
	Item: Fusion.Computed<Item?>,
	Action: Fusion.Computed<Action>,
}

local Values = {}

local SHOP_ONLY_TEXT = "SHOP ONLY"
local OFF_SALE_TEXT = "OFF SALE"

function Values.priceText(item: Item): string
	if not item.forSale then
		return OFF_SALE_TEXT
	end

	return if item.price ~= nil then ("R$ %d"):format(item.price) else "BUY"
end

function Values.onStall(stall: Stall?, assetId: number?): boolean
	for _, item in if stall ~= nil and stall.mine then stall.items else {} do
		if item.assetId == assetId then
			return true
		end
	end

	return false
end

local function action(open: boolean, bound: boolean, hasStall: boolean, stall: Stall?, item: Item?, browsing: boolean): Action
	if not open or stall == nil or not bound then
		return { label = "SOON" }
	end

	if stall.owner == nil then
		return if hasStall then { label = "YOU HAVE A STALL" } else { label = "CLAIM STALL", kind = "claim", target = stall.id }
	end

	local assetId = if item ~= nil then item.assetId else nil

	if browsing then
		if item == nil or assetId == nil then
			return { label = "NOTHING TO ADD" }
		elseif Values.onStall(stall, assetId) then
			return { label = "ON YOUR STALL" }
		elseif item.sellable == false then
			return { label = SHOP_ONLY_TEXT }
		end

		return { label = "ADD TO STALL", kind = "add", target = tostring(assetId) }
	end

	if item == nil or assetId == nil then
		return { label = if stall.mine then "ADD ITEMS BELOW" else "EMPTY RACK" }
	elseif stall.mine then
		return { label = "REMOVE", kind = "remove", target = assetId }
	elseif not item.forSale then
		return { label = OFF_SALE_TEXT }
	end

	return { label = Values.priceText(item), kind = "buy", target = assetId }
end

function Values.new(scope: Fusion.Scope<typeof(Fusion)>): Values
	local stalls = scope:Value(nil :: { Stall }?)
	local open = scope:Value(false)
	local hasStall = scope:Value(false)
	local bound = scope:Value(false)
	local stallIndex = scope:Value(1)
	local picked = scope:Value(1)
	local browsing = scope:Value(false)
	local creations = scope:Value({} :: { Item })
	local current = scope:Computed(function(use): Stall?
		local list = use(stalls)

		return if list ~= nil then list[use(stallIndex)] else nil
	end)
	local isBrowsing = scope:Computed(function(use): boolean
		local stall = use(current)

		return use(browsing) and stall ~= nil and stall.mine
	end)
	local rack = scope:Computed(function(use): { Item }
		if use(isBrowsing) then
			return use(creations)
		end

		local stall = use(current)

		return if stall ~= nil then stall.items else {}
	end)
	local item = scope:Computed(function(use): Item?
		return use(rack)[use(picked)]
	end)

	return {
		Stalls = stalls,
		Open = open,
		HasStall = hasStall,
		ActionsBound = bound,
		Stall = stallIndex,
		Picked = picked,
		Browsing = browsing,
		Creations = creations,
		Notice = scope:Value(nil :: string?),
		Current = current,
		IsBrowsing = isBrowsing,
		Rack = rack,
		Item = item,
		Action = scope:Computed(function(use): Action
			return action(use(open), use(bound), use(hasStall), use(current), use(item), use(isBrowsing))
		end),
	}
end

return Values
