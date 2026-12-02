--!strict
return {
	id = "CH-CORNERS",
	version = 1,
	frame = "player",
	beats = 4,
	steps = {
		{ beat = 0, rule = "any", tiles = { { -1, -1 }, { 1, 1 } } },
		{ beat = 2, rule = "one", tiles = { { 0, 0 } } },
	},
	stretch = { 1, 2 },
	diff = { "normal" },
	energy = { "mid", "high" },
	sym = "D4",
	weight = 1,
	anim = nil,
}
