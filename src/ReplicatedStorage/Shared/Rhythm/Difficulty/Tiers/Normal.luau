--!strict
return {
	id = "normal",
	order = 2,
	stepsPerBeat = { 0.75, 0.90 },
	peakPer4 = 4,
	minGap = 1,
	medianTiles = { 1, 2 },
	share = {
		{ kinds = { "one" }, share = 0.50 },
		{ kinds = { "either" }, share = 0.30 },
		{ kinds = { "zone" }, share = 0.20 },
	},
	rests = { count = 2, per = 16 },
	reach = { msPerTile = 300, slackMs = 100 },
}
