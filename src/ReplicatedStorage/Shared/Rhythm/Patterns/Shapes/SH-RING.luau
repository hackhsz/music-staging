--!strict
-- Clear 8 tiles in 8 beats, in any order.
return {
	id = "SH-RING",
	version = 1,
	frame = "board",
	beats = 8,
	steps = {
		{ beat = 0, rule = "all", tiles = { { 2, 2 }, { 3, 2 }, { 4, 2 }, { 2, 3 }, { 4, 3 }, { 2, 4 }, { 3, 4 }, { 4, 4 } }, len = 8 },
	},
	stretch = { 1 },
	diff = { "hard" },
	energy = { "high" },
	sym = "D4",
	weight = 1,
	perSection = 1,
	anim = nil,
}
