--!strict
-- Passes the reach rule only at about 107 BPM or less.
return {
	id = "RT-HALFPAIR",
	version = 1,
	frame = "player",
	beats = 4,
	steps = {
		{ beat = 0, rule = "one", tiles = { { 1, 0 } } },
		{ beat = 0.5, rule = "one", tiles = { { 0, 0 } } },
		{ beat = 1, rule = "one", tiles = { { -1, 0 } } },
	},
	stretch = { 1 },
	diff = { "hard" },
	energy = { "high" },
	sym = "D4",
	weight = 1,
	anim = nil,
}
