--!strict
return {
	id = "ZN-RING",
	version = 1,
	frame = "board",
	beats = 4,
	steps = {
		{ beat = 0, rule = "any", tiles = { { 2, 2 }, { 3, 2 }, { 4, 2 }, { 2, 3 }, { 4, 3 }, { 2, 4 }, { 3, 4 }, { 4, 4 } } },
		{ beat = 2, rule = "one", tiles = { { 3, 3 } } },
	},
	stretch = { 1, 2 },
	diff = { "easy" },
	energy = { "low", "mid" },
	sym = "D4",
	weight = 1,
	anim = nil,
}
