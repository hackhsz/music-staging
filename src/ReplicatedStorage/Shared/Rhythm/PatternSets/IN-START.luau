--!strict
-- How every song begins: the run waits for the dancer on the start tile, counts in, then the
-- first 8 beats play at easy density on every difficulty. On easy the first step is the zone
-- round the start tile; on normal and hard it is within one tile of it.
return {
	id = "IN-START",
	version = 1,
	tags = { "intro" },
	place = "start",
	diff = { "easy", "normal", "hard" },
	weight = 1,
	startTile = { 3, 3 },
	countIn = 4,
	firstStep = { easy = "zone", normal = "near", hard = "near" },
	slots = {
		{ pick = { "ZN-RING", "CH-SIDE", "CH-FOUR", "RT-SHUTTLE", "RT-OUTBACK" }, stretch = 2 },
	},
	payoff = nil,
}
