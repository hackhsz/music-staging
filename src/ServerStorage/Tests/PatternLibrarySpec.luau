--!strict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Rhythm = Shared:WaitForChild("Rhythm")
local Patterns = require(Rhythm:WaitForChild("Patterns"))
local PatternSets = require(Rhythm:WaitForChild("PatternSets"))
local Tiers = require(Rhythm:WaitForChild("Difficulty"):WaitForChild("Tiers"))
local Resolver = require(Rhythm:WaitForChild("Difficulty"):WaitForChild("Resolver"))
local Augmenter = require(Rhythm:WaitForChild("Difficulty"):WaitForChild("Augmenter"))
local Reach = require(Rhythm:WaitForChild("Reach"))
local SongMapCatalog = require(Shared:WaitForChild("Music"):WaitForChild("SongMapCatalog"))

local function expect(actual: any, wanted: any, what: string)
	assert(actual == wanted, string.format("%s: expected %s, got %s", what, tostring(wanted), tostring(actual)))
end

return {
	["every pattern in the library is valid"] = function()
		expect(#Patterns.ids(), 20, "pattern count")

		for _, id in Patterns.ids() do
			local ok, reason = Patterns.validate(Patterns.get(id))
			assert(ok, reason)
		end
	end,

	["a pattern that breaks a rule is refused"] = function()
		local one = { id = "X", frame = "player", sym = "D4", beats = 4, stretch = { 1 }, diff = { "easy" }, energy = { "low" } }

		one.steps = { { beat = 0, rule = "one", tiles = { { 1, 0 }, { -1, 0 } } } }
		expect((Patterns.validate(one)), false, "a one step on two tiles")

		one.steps = { { beat = 0, rule = "any", tiles = { { 1, 0 }, { 2, 0 }, { -2, 0 } } } }
		expect((Patterns.validate(one)), false, "a lopsided either/or")

		one.steps = { { beat = 0, rule = "hold", tiles = { { 1, 0 } } } }
		expect((Patterns.validate(one)), false, "a hold without a length")
	end,

	["either/or and zone sets read apart"] = function()
		expect(Patterns.connected({ { 1, 1 }, { 1, 2 }, { 2, 2 } }), true, "a block")
		expect(Patterns.connected({ { -1, 0 }, { 1, 0 } }), false, "two sides")
	end,

	["every set names patterns that exist"] = function()
		for _, id in PatternSets.ids() do
			local ok, reason = PatternSets.validate(PatternSets.get(id), Patterns)
			assert(ok, reason)
		end

		expect(PatternSets.intro().countIn, 4, "the intro counts in 4 beats")
	end,

	["each tier follows the spec's reach rule"] = function()
		expect(Tiers.reaches(Tiers.get("easy"), 1, 1, 120), true, "easy, one tile in a beat at 120")
		expect(Tiers.reaches(Tiers.get("easy"), 2, 1, 120), false, "easy, two tiles in a beat at 120")
		expect(Tiers.reaches(Tiers.get("hard"), 1, 0.5, 107), true, "hard, a half beat at 107")
		expect(Tiers.reaches(Tiers.get("hard"), 1, 0.5, 140), false, "hard, a half beat at 140")
		expect(Tiers.peakPer4(Tiers.get("hard"), 128), 4, "hard above 107 BPM")
		expect(Tiers.get("expert").id, "normal", "an unknown tier falls back")
	end,

	["every chart in the catalog passes the reach and readability rules"] = function()
		for _, map in SongMapCatalog.Maps do
			for index, problem in Reach.check(map.steps, map.difficulty, map.bpm, map.startTile) do
				error(("%s step %d (%s): %s"):format(map.id, index, tostring(map.steps[index].pid), problem))
			end
		end
	end,

	["every chart opens with the intro set on the start tile"] = function()
		for _, map in SongMapCatalog.Maps do
			local first = map.steps[1]
			local beatSeconds = 60 / map.bpm

			expect(map.sets[1].id, PatternSets.Intro, map.id .. " first set")
			expect(first.set, 1, map.id .. " first step's set")
			assert((first.beat - 1) * beatSeconds >= 2 - 1e-6, map.id .. " first step before 2 s")
			expect(map.countIn, 4, map.id .. " count-in")
		end
	end,

	["a run with no amplifier plays the chart as written"] = function()
		local map = SongMapCatalog.getMap("do-you-read-me")
		local profile = Resolver.resolve(map)

		expect(Augmenter.apply(map, profile), map, "the same map")
		expect(profile.warnBeats, 2, "normal warns 2 beats after its opening")
	end,

	["an amplifier reshapes a run's copy and keeps it fair"] = function()
		local map = SongMapCatalog.getMap("do-you-read-me-hard")
		local profile = Resolver.resolve(map, { amplifiers = { "mirror", "not-a-pass" } })
		local mirrored = Augmenter.apply(map, profile)

		expect(#profile.amplifiers, 1, "unknown amplifiers are dropped")
		expect(#mirrored.steps, #map.steps, "same steps")
		expect(mirrored.steps[1].x, 6 - map.steps[1].x, "mirrored")
		expect(next(Reach.check(mirrored.steps, map.difficulty, map.bpm, map.startTile)), nil, "still fair")
		assert(map.steps[1].x ~= mirrored.steps[1].x or map.steps[1].x == 3, "the chart itself is untouched")
	end,
}
