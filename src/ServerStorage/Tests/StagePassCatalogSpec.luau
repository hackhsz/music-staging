--!strict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local StagePassCatalog = require(Shared:WaitForChild("Catalogs"):WaitForChild("StagePassCatalog"))

local function expect(actual: any, wanted: any, what: string)
	assert(actual == wanted, string.format("%s: expected %s, got %s", what, tostring(wanted), tostring(actual)))
end

local DAY = 86400
local START = 1794787200
local LENGTH = 28 * DAY

local function withSeasons(seasons: { StagePassCatalog.Season }, test: () -> ())
	local kept = StagePassCatalog.Seasons

	StagePassCatalog.Seasons = seasons

	local ok, err = pcall(test)

	StagePassCatalog.Seasons = kept

	if not ok then
		error(err, 0)
	end
end

return {
	["a season runs again as a fresh one when nothing follows it"] = function()
		withSeasons({ { id = "a", name = "A", startUtc = START, weeks = 4 } }, function()
			expect(StagePassCatalog.seasonAt(START - DAY).id, "a", "before it starts")
			expect(StagePassCatalog.seasonAt(START + LENGTH - 1).id, "a", "on its last second")
			expect(StagePassCatalog.seasonAt(START + LENGTH).id, "a-2", "the repeat")
			expect(StagePassCatalog.seasonAt(START + LENGTH).startUtc, START + LENGTH, "the repeat's start")
			expect(StagePassCatalog.seasonAt(START + 2 * LENGTH + DAY).id, "a-3", "the next repeat")
			expect(StagePassCatalog.weekOf(START + LENGTH + 8 * DAY), 2, "a repeat counts its own weeks")
		end)
	end,

	["the next season takes over on its start, cutting a repeat short"] = function()
		local nextStart = START + LENGTH + 10 * DAY

		withSeasons({
			{ id = "a", name = "A", startUtc = START, weeks = 4 },
			{ id = "b", name = "B", startUtc = nextStart, weeks = 4 },
		}, function()
			expect(StagePassCatalog.seasonAt(START + LENGTH).endsUtc, nextStart, "the repeat ends where b starts")
			expect(StagePassCatalog.seasonAt(nextStart).id, "b", "b on its start")
			expect(StagePassCatalog.seasonAt(nextStart).name, "B", "b's name")
		end)
	end,

	["a state from another season starts over"] = function()
		withSeasons({ { id = "a", name = "A", startUtc = START, weeks = 4 } }, function()
			local state = StagePassCatalog.fresh(START)

			state.points = 400
			state.claimedFree["1"] = true

			expect(StagePassCatalog.normalize(state, START + DAY).points, 400, "the same season keeps its points")

			local repeated = StagePassCatalog.normalize(state, START + LENGTH)

			expect(repeated.season, "a-2", "the repeat's id")
			expect(repeated.points, 0, "points start over")
			expect(repeated.claimedFree["1"], nil, "claims start over")
		end)
	end,
}
