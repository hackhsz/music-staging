--!strict
-- An amplifier: the whole chart mirrored left to right.
local BOARD_COLUMNS = 5

local function flip(tile: any): any
	local moved = table.clone(tile)
	moved.x = BOARD_COLUMNS + 1 - tile.x

	return moved
end

return {
	id = "mirror",
	stage = "placement",
	amplifier = true,
	apply = function(steps: { any }): { any }
		local result = {}

		for _, step in steps do
			local moved = flip(step)

			if step.zone ~= nil then
				local zone = {}

				for _, tile in step.zone do
					table.insert(zone, flip(tile))
				end

				moved.zone = zone
			end

			table.insert(result, moved)
		end

		return result
	end,
}
