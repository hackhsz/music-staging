--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)

local MAX_PLACES = 8

export type Island = {
	id: string,
	name: string,
	blurb: string,
	tag: string,
	scene: string?,
	-- Where the place sits on its area's map, each axis from 0 to 1; nil leaves it off the map.
	pin: Vector2?,
	what: { string },
	area: string,
	here: boolean,
}
export type Area = { id: string, name: string, map: string? }

export type Values = {
	-- nil until the first render, so the designer's window shows as authored.
	Areas: Fusion.Value<{ Area }?>,
	Islands: Fusion.Value<{ Island }?>,
	Area: Fusion.Value<number>,
	Picked: Fusion.Value<number>,
	Current: Fusion.Computed<Area?>,
	-- The places of the picked area, at most one per authored row.
	Shown: Fusion.Computed<{ Island }?>,
	-- The area has a map and at least one of its places a pin on it.
	HasMap: Fusion.Computed<boolean?>,
	Island: Fusion.Computed<Island?>,
}

local Values = {}

function Values.new(scope: Fusion.Scope<typeof(Fusion)>): Values
	local areas = scope:Value(nil :: { Area }?)
	local islands = scope:Value(nil :: { Island }?)
	local area = scope:Value(1)
	local picked = scope:Value(1)
	local current = scope:Computed(function(use): Area?
		local list = use(areas)

		return if list ~= nil then list[use(area)] else nil
	end)
	local shown = scope:Computed(function(use): { Island }?
		local all = use(islands)

		if all == nil then
			return nil
		end

		local here = use(current)
		local list = {}

		for _, island in all do
			if (here == nil or island.area == here.id) and #list < MAX_PLACES then
				table.insert(list, island)
			end
		end

		return list
	end)

	return {
		Areas = areas,
		Islands = islands,
		Area = area,
		Picked = picked,
		Current = current,
		Shown = shown,
		HasMap = scope:Computed(function(use): boolean?
			local list = use(shown)

			if list == nil then
				return nil
			end

			local here = use(current)

			if here == nil or here.map == nil then
				return false
			end

			for _, island in list do
				if island.pin ~= nil then
					return true
				end
			end

			return false
		end),
		Island = scope:Computed(function(use): Island?
			local list = use(shown)

			return if list ~= nil then list[use(picked)] else nil
		end),
	}
end

return Values
