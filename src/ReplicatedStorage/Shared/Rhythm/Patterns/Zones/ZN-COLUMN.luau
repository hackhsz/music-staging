--!strict
return {
	id = "ZN-COLUMN",
	version = 1,
	frame = "board",
	beats = 8,
	steps = {
		{ beat = 0, rule = "any", tiles = { { 1, 1 }, { 1, 2 }, { 1, 3 }, { 1, 4 }, { 1, 5 } } },
		{ beat = 4, rule = "any", tiles = { { 5, 1 }, { 5, 2 }, { 5, 3 }, { 5, 4 }, { 5, 5 } } },
	},
	stretch = { 1 },
	diff = { "easy", "normal" },
	energy = { "low", "mid", "high" },
	sym = "D4",
	weight = 1,
	anim = nil,
}
