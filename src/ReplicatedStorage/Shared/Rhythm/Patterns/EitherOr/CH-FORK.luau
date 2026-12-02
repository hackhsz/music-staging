--!strict
return {
	id = "CH-FORK",
	version = 1,
	frame = "player",
	beats = 4,
	steps = {
		{ beat = 0, rule = "any", tiles = { { -1, 0 }, { 1, 0 } } },
		{ beat = 1, rule = "any", tiles = { { -1, -1 }, { 1, -1 } } },
		{ beat = 2, rule = "any", tiles = { { -1, -2 }, { 1, -2 } } },
		{ beat = 3, rule = "one", tiles = { { 0, -2 } } },
	},
	stretch = { 1, 2 },
	diff = { "normal", "hard" },
	energy = { "high" },
	sym = "D4",
	weight = 1,
	anim = nil,
}
