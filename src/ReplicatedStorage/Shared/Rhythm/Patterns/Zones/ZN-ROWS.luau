--!strict
return {
	id = "ZN-ROWS",
	version = 1,
	frame = "board",
	beats = 8,
	steps = {
		{ beat = 0, rule = "any", tiles = { { 1, 2 }, { 2, 2 }, { 3, 2 }, { 4, 2 }, { 5, 2 } } },
		{ beat = 2, rule = "any", tiles = { { 1, 4 }, { 2, 4 }, { 3, 4 }, { 4, 4 }, { 5, 4 } } },
		{ beat = 4, rule = "any", tiles = { { 1, 2 }, { 2, 2 }, { 3, 2 }, { 4, 2 }, { 5, 2 } } },
		{ beat = 6, rule = "any", tiles = { { 1, 4 }, { 2, 4 }, { 3, 4 }, { 4, 4 }, { 5, 4 } } },
	},
	stretch = { 1 },
	diff = { "easy" },
	energy = { "low", "mid", "high" },
	sym = "D4",
	weight = 1,
	anim = nil,
}
