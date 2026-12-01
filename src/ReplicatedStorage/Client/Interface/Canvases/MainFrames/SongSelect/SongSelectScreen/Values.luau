--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)

local DIFFICULTIES = { "easy", "normal", "hard", "expert" }
local DIFFICULTY_LABELS: { [string]: string } = {
	easy = "EASY",
	normal = "NORMAL",
	hard = "HARD",
	expert = "EXPERT",
}
local DIFFICULTY_STARS: { [string]: number } = { easy = 1, normal = 2, hard = 3, expert = 4 }
local DEFAULT_BPM = 120

-- One chart of a song, with its place in the catalog the server sent.
export type Chart = { index: number, difficulty: string, entry: any }
export type Song = {
	id: string,
	title: string,
	artist: string,
	bpm: number,
	pack: number,
	-- Easiest first.
	charts: { Chart },
	-- The chart the song opens on: its main one, or its easiest open one while that is locked.
	opens: number,
}
-- A song with the chart picked on it.
export type Pick = { song: Song, chart: Chart, picked: number }

type Scope = Fusion.Scope<typeof(Fusion)>

export type Values = {
	-- The catalog's charts grouped into songs; empty until the picker first opens.
	Songs: Fusion.Value<{ Song }>,
	-- The chart picked on each song, by song id, kept from one open to the next.
	Picks: Fusion.Value<{ [string]: number }>,
	-- Which pack is listed: its tab's place in the row of tabs.
	Pack: Fusion.Value<number>,
	-- The highlighted row, counted in the listed pack.
	Selected: Fusion.Value<number>,
	-- On screen from the open until the close or the reveal has played out.
	Shown: Fusion.Value<boolean>,
	-- The launched chart's difficulty, from the launch until the picker opens again.
	Launched: Fusion.Value<string?>,
	-- The best panel's score as it counts up; nil shows a dash.
	Score: Fusion.Value<number?>,
	-- The packs whose tab is answering that their songs are coming.
	Soon: Fusion.Value<{ [number]: boolean }>,
	-- nil until the first layout, which keeps the designer's look.
	Touch: Fusion.Value<boolean?>,
	-- The listed pack's songs.
	Listed: Fusion.Computed<{ Song }>,
	-- The highlighted song and its picked chart; nil with nothing listed.
	Pick: Fusion.Computed<Pick?>,
}

local Values = {}

Values.DefaultBpm = DEFAULT_BPM

-- "<song id>-<difficulty>" is that song's other chart; the bare id is its main one.
local function baseIdOf(entry: any): string
	local id = tostring(entry.id)
	local suffix = "-" .. tostring(entry.difficulty)

	if #id > #suffix and string.sub(id, -#suffix) == suffix then
		return string.sub(id, 1, -#suffix - 1)
	end

	return id
end

local function difficultyOrder(chart: Chart): number
	return table.find(DIFFICULTIES, chart.difficulty) or 9
end

-- The catalog lists every chart on its own; the picker shows one row per song.
function Values.groupSongs(entries: { any }): { Song }
	local songs: { Song } = {}
	local byId: { [string]: Song } = {}

	for index, entry in entries do
		if type(entry) ~= "table" or entry.id == nil then
			continue
		end

		local id = baseIdOf(entry)
		local song = byId[id]

		if song == nil then
			song = {
				id = id,
				title = string.upper(tostring(entry.title or id)),
				artist = string.upper(tostring(entry.artist or "")),
				bpm = tonumber(entry.bpm) or DEFAULT_BPM,
				pack = tonumber(entry.pack) or 1,
				charts = {},
				opens = 1,
			}
			byId[id] = song
			table.insert(songs, song)
		end

		table.insert(song.charts, {
			index = index,
			difficulty = string.lower(tostring(entry.difficulty or "normal")),
			entry = entry,
		})
	end

	for _, song in songs do
		local main = song.charts[1]

		table.sort(song.charts, function(a, b)
			return difficultyOrder(a) < difficultyOrder(b)
		end)

		if main.entry.locked == true then
			for _, chart in song.charts do
				if chart.entry.locked ~= true then
					main = chart
					break
				end
			end
		end

		song.opens = table.find(song.charts, main) or 1
	end

	return songs
end

function Values.packSongs(songs: { Song }, pack: number): { Song }
	local listed = {}

	for _, song in songs do
		if song.pack == pack then
			table.insert(listed, song)
		end
	end

	return listed
end

function Values.pickOf(song: Song, picks: { [string]: number }): Pick
	local picked = math.clamp(picks[song.id] or song.opens, 1, #song.charts)

	return { song = song, chart = song.charts[picked], picked = picked }
end

-- The chart's own rating from the catalog, or its difficulty's when it has none.
function Values.starsOf(chart: Chart): number
	return tonumber(chart.entry.stars) or DIFFICULTY_STARS[chart.difficulty] or 1
end

function Values.label(difficulty: string): string
	return DIFFICULTY_LABELS[difficulty] or string.upper(difficulty)
end

function Values.length(seconds: any): string
	local total = math.floor(tonumber(seconds) or 0)

	return ("%d:%02d"):format(total // 60, total % 60)
end

function Values.hasBest(entry: any): boolean
	return type(entry.bestScore) == "number" and entry.bestScore > 0
end

-- What the best panel counts to: the best so far, or the goal before there is one.
function Values.scoreOf(entry: any): number?
	if Values.hasBest(entry) then
		return entry.bestScore
	end

	local goal = entry.performanceGoal

	return if type(goal) == "table" then tonumber(goal.targetScore) else nil
end

function Values.new(scope: Scope): Values
	local songs = scope:Value({} :: { Song })
	local picks = scope:Value({} :: { [string]: number })
	local pack = scope:Value(1)
	local selected = scope:Value(1)
	local listed = scope:Computed(function(use): { Song }
		return Values.packSongs(use(songs), use(pack))
	end)

	return {
		Songs = songs,
		Picks = picks,
		Pack = pack,
		Selected = selected,
		Shown = scope:Value(false),
		Launched = scope:Value(nil :: string?),
		Score = scope:Value(nil :: number?),
		Soon = scope:Value({} :: { [number]: boolean }),
		Touch = scope:Value(nil :: boolean?),
		Listed = listed,
		Pick = scope:Computed(function(use): Pick?
			local song = use(listed)[use(selected)]

			return if song ~= nil then Values.pickOf(song, use(picks)) else nil
		end),
	}
end

return Values
