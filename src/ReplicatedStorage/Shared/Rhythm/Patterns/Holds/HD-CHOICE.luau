--!strict
-- Either/or that holds 4 beats; ends a chorus.
return {
	id = "HD-CHOICE",
	version = 1,
	frame = "player",
	beats = 8,
	steps = {
		{ beat = 0, rule = "hold", tiles = { { -1, 0 }, { 1, 0 } }, len = 4 },
	},
	stretch = { 1 },
	diff = { "easy", "normal" },
	energy = { "mid", "high" },
	sym = "D4",
	weight = 1,
	role = "ending",
	anim = nil,
}
