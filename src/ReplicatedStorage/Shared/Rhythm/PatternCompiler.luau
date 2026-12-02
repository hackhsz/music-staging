--!strict
-- Turns a song and one of its pattern charts (Music/Songs/<Song>/<Difficulty>) into the map the run
-- plays: beats moved onto the audio's clock (beat 1 is the audio's start), each pattern step into a
-- floor step the judge knows, and the chart's sets into the step ranges a run tracks.
local PatternCompiler = {}

export type SetSpan = {
	id: string,
	index: number,
	beat: number,
	endBeat: number,
	steps: { number },
	emerge: { number },
}

local TYPE_BY_RULE = { any = "shape", hold = "hold", all = "all" }

local function tileList(tiles: { { number } }): { { x: number, y: number } }
	local list = {}

	for _, tile in tiles do
		table.insert(list, { x = tile[1], y = tile[2] })
	end

	return list
end

function PatternCompiler.offsetBeats(chart: any): number
	return (chart.offsetMs or 0) / 1000 * chart.bpm / 60
end

function PatternCompiler.compileStep(step: any, toClock: (number) -> number, beatSeconds: number): any
	local first = step.tiles[1]
	local compiled = {
		beat = toClock(step.beat),
		x = first[1],
		y = first[2],
		type = TYPE_BY_RULE[step.rule],
		rule = step.rule,
		pid = step.pid,
		tf = step.tf,
		pattern = step.pattern,
		set = step.set,
		slot = step.slot,
		emerge = step.emerge,
	}

	if #step.tiles > 1 then
		compiled.zone = tileList(step.tiles)
	end

	if step.len ~= nil then
		compiled.holdSeconds = step.len * beatSeconds
	end

	return compiled
end

local function spans(chart: any, steps: { any }, toClock: (number) -> number): { SetSpan }
	local list: { SetSpan } = {}

	for index, set in chart.sets or {} do
		list[index] = {
			id = set.id,
			index = index,
			beat = toClock(set.beat),
			endBeat = toClock(set.endBeat),
			steps = {},
			emerge = {},
		}
	end

	for position, step in steps do
		local span = list[step.set or step.emerge or 0]

		if span ~= nil then
			table.insert(if step.emerge ~= nil then span.emerge else span.steps, position)
		end
	end

	return list
end

function PatternCompiler.compile(song: any, chart: any): any
	local bpm = chart.bpm or song.bpm
	local shift = 1 + PatternCompiler.offsetBeats(chart)
	local beatSeconds = 60 / bpm

	local function toClock(beat: number): number
		return beat + shift
	end

	local steps = {}

	for _, step in chart.steps do
		table.insert(steps, PatternCompiler.compileStep(step, toClock, beatSeconds))
	end

	table.sort(steps, function(a, b)
		return a.beat < b.beat
	end)

	local sections = {}

	for _, section in song.sections or {} do
		table.insert(sections, { beat = toClock(section.beat), energy = section.energy })
	end

	local highway = {}

	for _, step in chart.highwaySteps or {} do
		local moved = table.clone(step)
		moved.beat = toClock(step.beat)
		table.insert(highway, moved)
	end

	local start = chart.startTile or { 3, 3 }

	return {
		id = song.id,
		title = song.title,
		artist = song.artist,
		difficulty = chart.difficulty,
		bpm = bpm,
		offsetMs = chart.offsetMs,
		durationSeconds = song.durationSeconds,
		previewBeats = song.previewBeats,
		performanceGoal = chart.performanceGoal,
		steps = steps,
		sections = sections,
		highwaySteps = highway,
		startTile = { x = start[1], y = start[2] },
		countIn = chart.countIn,
		seed = chart.seed,
		libVersion = chart.libVersion,
		sets = spans(chart, steps, toClock),
	}
end

return PatternCompiler
