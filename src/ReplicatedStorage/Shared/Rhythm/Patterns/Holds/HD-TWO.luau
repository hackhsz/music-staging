--!strict
return {
	id = "HD-TWO",
	version = 1,
	frame = "player",
	beats = 4,
	steps = {
		{ beat = 0, rule = "hold", tiles = { { 1, 0 } }, len = 2 },
		{ beat = 3, rule = "one", tiles = { { 0, 0 } } },
	},
	stretch = { 1 },
	diff = { "easy", "normal", "hard" },
	energy = { "low", "mid" },
	sym = "D4",
	weight = 1,
	anim = nil,
}
