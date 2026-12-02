--!strict
return {
	id = "CH-WIDE",
	version = 1,
	frame = "player",
	beats = 4,
	steps = {
		{ beat = 0, rule = "any", tiles = { { -2, 0 }, { 2, 0 } } },
		{ beat = 2, rule = "one", tiles = { { 0, 0 } } },
	},
	stretch = { 1, 2 },
	diff = { "easy", "normal" },
	energy = { "mid", "high" },
	sym = "D4",
	weight = 1,
	anim = nil,
}
