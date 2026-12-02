--!strict
-- A rare set that can open a chorus: an either/or, a route and a fork in a row. Cleared, it
-- pays out, and a bonus box pattern emerges after it.
return {
	id = "RS-ENCORE",
	version = 1,
	tags = { "rare", "chorus" },
	place = "chorus",
	diff = { "normal", "hard" },
	weight = 1,
	chance = 0.35,
	slots = {
		{ pick = { "CH-SIDE", "CH-CORNERS" } },
		{ pick = { "RT-LINE3", "RT-BOX" } },
		{ pick = { "CH-FORK" } },
	},
	payoff = {
		score = 1500,
		fever = 6,
		hype = 20,
		effect = "burst",
		crowd = "cheer",
		emerge = { pid = "RT-BOX", after = 4 },
	},
}
