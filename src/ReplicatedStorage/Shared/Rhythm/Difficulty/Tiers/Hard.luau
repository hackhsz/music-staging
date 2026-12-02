--!strict
-- Six steps in any 4 beats only up to 107 BPM; faster songs keep to four.
return {
	id = "hard",
	order = 3,
	stepsPerBeat = { 0.95, 1.15 },
	peakPer4 = 6,
	peakPer4Fast = 4,
	fastBpm = 107,
	minGap = 0.5,
	medianTiles = { 1, 1 },
	share = {
		{ kinds = { "one" }, share = 0.75 },
		{ kinds = { "either" }, share = 0.15 },
		{ kinds = { "hold", "zone", "all" }, share = 0.10 },
	},
	rests = { count = 2, per = 32 },
	reach = { msPerTile = 220, slackMs = 60 },
}
