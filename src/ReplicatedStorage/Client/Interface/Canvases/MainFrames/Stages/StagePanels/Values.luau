--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)

-- The stages snapshot from the server, with every stage's charts in stageList.
export type Snapshot = { [string]: any }
-- A finished run's summary, whose stages snapshot and XP parts the results panel reads.
export type Summary = { [string]: any }
-- The browser's picked chart, its stage, and the snapshot they came in.
export type Pick = { chart: any, stage: any, snapshot: Snapshot }

export type Values = {
	-- nil until the first snapshot, so the designer's sample shows until then.
	Snapshot: Fusion.Value<Snapshot?>,
	-- Which songs the browser lists: all, stage (this stage's), older or new.
	Filter: Fusion.Value<string>,
	-- The difficulty tab picked; nil lists every difficulty.
	Difficulty: Fusion.Value<string?>,
	Selected: Fusion.Value<string?>,
	-- The browser's notice was closed since it last opened.
	NoticeClosed: Fusion.Value<boolean>,
	-- The finished run the results XP panel shows.
	Summary: Fusion.Value<Summary?>,
	Pick: Fusion.Computed<Pick?>,
}

local Values = {}

-- The browser's filter tabs, and the stage state each keeps to.
Values.FilterTabs = { AllTab = "all", StageTab = "stage", OlderTab = "older", NewTab = "new" } :: { [string]: string }
local FILTER_STATES: { [string]: string } = { stage = "current", older = "done" }
-- The difficulty tabs, and the chart difficulties each lists.
Values.DifficultyTabs = {
	EasyTab = { "EASY" },
	NormalTab = { "NORMAL" },
	HardTab = { "HARD", "EXPERT" },
} :: { [string]: { string } }

function Values.chartOf(snapshot: Snapshot?, chartId: string?): (any, any)
	if snapshot == nil or chartId == nil then
		return nil, nil
	end

	for _, stage in snapshot.stageList do
		for _, chart in stage.charts do
			if chart.chartId == chartId then
				return chart, stage
			end
		end
	end

	return nil, nil
end

-- Whether the browser lists chart under the filter and difficulty picked.
function Values.lists(filter: string, difficulty: string?, stage: any, chart: any): boolean
	local only = FILTER_STATES[filter]

	if only ~= nil and stage.state ~= only then
		return false
	elseif filter == "new" and (chart.finished or stage.state == "locked") then
		return false
	end

	local wanted = if difficulty ~= nil then Values.DifficultyTabs[difficulty] else nil

	return wanted == nil or table.find(wanted, chart.difficulty) ~= nil
end

-- How full a snapshot's XP bar is.
function Values.share(snapshot: Snapshot): number
	local share = if snapshot.threshold ~= nil then snapshot.xp / math.max(snapshot.threshold, 1) else 1

	return math.clamp(share, 0, 1)
end

function Values.new(scope: Fusion.Scope<typeof(Fusion)>): Values
	local snapshot = scope:Value(nil :: Snapshot?)
	local selected = scope:Value(nil :: string?)

	return {
		Snapshot = snapshot,
		Filter = scope:Value("all"),
		Difficulty = scope:Value(nil :: string?),
		Selected = selected,
		NoticeClosed = scope:Value(false),
		Summary = scope:Value(nil :: Summary?),
		Pick = scope:Computed(function(use): Pick?
			local current = use(snapshot)
			local chart, stage = Values.chartOf(current, use(selected))

			return if chart ~= nil then { chart = chart, stage = stage, snapshot = current :: Snapshot } else nil
		end),
	}
end

return Values
