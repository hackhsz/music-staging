--!strict
return {
	id = "RT-LINE3",
	version = 1,
	frame = "player",
	beats = 4,
	steps = {
		{ beat = 0, rule = "one", tiles = { { 1, 0 } } },
		{ beat = 1, rule = "one", tiles = { { 2, 0 } } },
		{ beat = 2, rule = "one", tiles = { { 1, 0 } } },
		{ beat = 3, rule = "one", tiles = { { 0, 0 } } },
	},
	stretch = { 1, 2 },
	diff = { "normal", "hard" },
	energy = { "mid", "high" },
	sym = "D4",
	weight = 1,
	anim = nil,
}
