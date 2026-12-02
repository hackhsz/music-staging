--!strict
return {
	id = "easy",
	order = 1,
	stepsPerBeat = { 0.40, 0.50 },
	peakPer4 = 2,
	minGap = 2,
	medianTiles = { 4, 4 },
	share = {
		{ kinds = { "zone" }, share = 0.60 },
		{ kinds = { "either" }, share = 0.20 },
		{ kinds = { "one" }, share = 0.20 },
	},
	rests = { count = 4, per = 16 },
	reach = { msPerTile = 400, slackMs = 100 },
}
