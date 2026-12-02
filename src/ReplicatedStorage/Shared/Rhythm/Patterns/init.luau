--!strict
-- The pattern library: one plain-data module per pattern under its family folder, by id.
-- scripts/music reads the same files to place charts, so a pattern lives in one place. Version
-- goes up whenever any pattern changes, and every chart records the version it was made from.
local Patterns = {}

export type Tile = { number }
export type Step = { beat: number, rule: string, tiles: { Tile }, len: number? }
export type Pattern = {
	id: string,
	version: number,
	frame: string,
	beats: number,
	steps: { Step },
	stretch: { number },
	diff: { string },
	energy: { string },
	sym: string,
	weight: number,
	role: string?,
	perSection: number?,
	anim: any?,
}

Patterns.Version = 1
Patterns.Rules = { one = true, any = true, hold = true, all = true }
Patterns.Frames = { player = true, board = true }
Patterns.Syms = { D4 = true, mirror = true, none = true }
Patterns.Difficulties = { easy = true, normal = true, hard = true }
Patterns.Energies = { low = true, mid = true, high = true }
Patterns.MaxTiles = 10
Patterns.BoardSize = 5

local byId: { [string]: Pattern } = {}
local ids: { string } = {}

for _, family in script:GetChildren() do
	for _, module in family:GetChildren() do
		if module:IsA("ModuleScript") then
			local pattern = require(module) :: any
			byId[pattern.id] = pattern
			table.insert(ids, pattern.id)
		end
	end
end

table.sort(ids)

function Patterns.get(id: string): Pattern?
	return byId[id]
end

function Patterns.ids(): { string }
	return table.clone(ids)
end

local function has(list: { string }, value: string): boolean
	return table.find(list, value) ~= nil
end

function Patterns.allows(pattern: Pattern, difficulty: string, energy: string?): boolean
	return has(pattern.diff, difficulty) and (energy == nil or has(pattern.energy, energy))
end

local function key(x: number, y: number): string
	return ("%d,%d"):format(x, y)
end

local function connected(tiles: { Tile }): boolean
	local wanted: { [string]: boolean } = {}

	for _, tile in tiles do
		wanted[key(tile[1], tile[2])] = true
	end

	local seen = { [key(tiles[1][1], tiles[1][2])] = true }
	local stack = { tiles[1] }
	local count = 1

	while #stack > 0 do
		local tile = table.remove(stack) :: Tile

		for _, offset in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
			local nextKey = key(tile[1] + offset[1], tile[2] + offset[2])

			if wanted[nextKey] and not seen[nextKey] then
				seen[nextKey] = true
				count += 1
				table.insert(stack, { tile[1] + offset[1], tile[2] + offset[2] })
			end
		end
	end

	return count == #tiles
end

Patterns.connected = connected

-- An either/or set: tiles with dark tiles between them, mirrored about the player's row,
-- column or tile, so every choice is the same distance away (spec readability rule 2).
local function readsAsEitherOr(tiles: { Tile }): boolean
	for index, a in tiles do
		for other = index + 1, #tiles do
			local b = tiles[other]

			if math.abs(a[1] - b[1]) + math.abs(a[2] - b[2]) == 1 then
				return false
			end
		end
	end

	local set: { [string]: boolean } = {}

	for _, tile in tiles do
		set[key(tile[1], tile[2])] = true
	end

	local function mirrored(flipX: number, flipY: number): boolean
		for _, tile in tiles do
			if not set[key(tile[1] * flipX, tile[2] * flipY)] then
				return false
			end
		end

		return true
	end

	return mirrored(-1, 1) or mirrored(1, -1) or mirrored(-1, -1)
end

function Patterns.validate(pattern: any): (boolean, string)
	local function fail(reason: string): (boolean, string)
		return false, ("%s: %s"):format(tostring(pattern.id), reason)
	end

	if type(pattern.id) ~= "string" or pattern.id == "" then
		return fail("needs an id")
	end

	if not Patterns.Frames[pattern.frame] or not Patterns.Syms[pattern.sym] then
		return fail("frame or sym is not known")
	end

	if pattern.beats ~= 4 and pattern.beats ~= 8 then
		return fail("beats must be 4 or 8")
	end

	if type(pattern.steps) ~= "table" or #pattern.steps == 0 then
		return fail("needs steps")
	end

	local last = -1

	for index, step in pattern.steps do
		local tiles = step.tiles

		if not Patterns.Rules[step.rule] or type(tiles) ~= "table" or #tiles == 0 or #tiles > Patterns.MaxTiles then
			return fail(("step %d needs a known rule and 1 to %d tiles"):format(index, Patterns.MaxTiles))
		end

		if step.beat < last or step.beat < 0 or step.beat >= pattern.beats then
			return fail(("step %d is out of order or outside the pattern"):format(index))
		end

		last = step.beat

		if step.rule == "one" and #tiles ~= 1 then
			return fail(("step %d: a one step is a single tile"):format(index))
		end

		if (step.rule == "any" or step.rule == "all") and #tiles < 2 then
			return fail(("step %d: %s needs two tiles or more"):format(index, step.rule))
		end

		if (step.rule == "hold" or step.rule == "all") and (type(step.len) ~= "number" or step.len <= 0) then
			return fail(("step %d: %s needs a positive len"):format(index, step.rule))
		end

		if pattern.frame == "board" then
			for _, tile in tiles do
				if tile[1] < 1 or tile[1] > Patterns.BoardSize or tile[2] < 1 or tile[2] > Patterns.BoardSize then
					return fail(("step %d has a tile off the board"):format(index))
				end
			end
		end

		local split = #tiles > 1 and step.rule ~= "all" and not connected(tiles)

		if split and pattern.frame == "player" and not readsAsEitherOr(tiles) then
			return fail(("step %d: an either/or set must be mirrored about the player with a dark tile between"):format(index))
		end
	end

	for _, value in pattern.diff do
		if not Patterns.Difficulties[value] then
			return fail("unknown difficulty " .. tostring(value))
		end
	end

	for _, value in pattern.energy do
		if not Patterns.Energies[value] then
			return fail("unknown energy " .. tostring(value))
		end
	end

	for _, value in pattern.stretch do
		if type(value) ~= "number" or value <= 0 then
			return fail("stretch values must be positive")
		end
	end

	return true, "ok"
end

return Patterns
