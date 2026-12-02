--!strict
return {
	id = "ZN-BLOCKS",
	version = 1,
	frame = "board",
	beats = 8,
	steps = {
		{ beat = 0, rule = "any", tiles = { { 1, 1 }, { 2, 1 }, { 1, 2 }, { 2, 2 } } },
		{ beat = 2, rule = "any", tiles = { { 4, 1 }, { 5, 1 }, { 4, 2 }, { 5, 2 } } },
		{ beat = 4, rule = "any", tiles = { { 4, 4 }, { 5, 4 }, { 4, 5 }, { 5, 5 } } },
		{ beat = 6, rule = "any", tiles = { { 1, 4 }, { 2, 4 }, { 1, 5 }, { 2, 5 } } },
	},
	stretch = { 1 },
	diff = { "easy", "normal" },
	energy = { "mid", "high" },
	sym = "D4",
	weight = 1,
	anim = nil,
}
