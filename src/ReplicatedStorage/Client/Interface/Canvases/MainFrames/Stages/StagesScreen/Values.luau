--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)

-- The stages snapshot from the server (RankCatalog.stages): rank, xp, rows, challenger and so on.
export type Snapshot = { [string]: any }
export type StageUp = {
	rank: number,
	name: string,
	stages: Snapshot,
	challenge: { [string]: any }?,
	opens: { string },
}

export type Values = {
	-- nil until the first snapshot, so the designer's sample shows until then.
	Snapshot: Fusion.Value<Snapshot?>,
	-- The chart picked on the setlist board.
	Selected: Fusion.Value<string?>,
	-- The mode tapped in the PLAY menu, shown as picked before the server confirms it.
	PickedMode: Fusion.Value<string?>,
	-- The stage-up being revealed.
	StageUp: Fusion.Value<StageUp?>,
	-- The board's notice was closed since the board last opened.
	NoticeClosed: Fusion.Value<boolean>,
	-- The mode the PLAY menu shows as picked.
	Mode: Fusion.Computed<string?>,
	-- The picked chart's row, or the challenger's; nil when the pick is not on the board.
	Row: Fusion.Computed<any>,
}

local Values = {}

Values.StageMode = "StageChallenge"
Values.FreeMode = "FreePlay"

function Values.rowOf(snapshot: Snapshot?, chartId: string?): any
	if snapshot == nil or chartId == nil then
		return nil
	end

	for _, row in snapshot.rows do
		if row.chartId == chartId then
			return row
		end
	end

	local challenger = snapshot.challenger

	return if challenger ~= nil and challenger.chartId == chartId then challenger else nil
end

-- How full the XP bar is.
function Values.share(snapshot: Snapshot): number
	local share = if snapshot.threshold ~= nil then snapshot.xp / math.max(snapshot.threshold, 1) else 1

	return math.clamp(share, 0, 1)
end

function Values.new(scope: Fusion.Scope<typeof(Fusion)>): Values
	local snapshot = scope:Value(nil :: Snapshot?)
	local selected = scope:Value(nil :: string?)
	local picked = scope:Value(nil :: string?)

	return {
		Snapshot = snapshot,
		Selected = selected,
		PickedMode = picked,
		StageUp = scope:Value(nil :: StageUp?),
		NoticeClosed = scope:Value(false),
		Mode = scope:Computed(function(use): string?
			local current = use(snapshot)

			return use(picked) or (if current ~= nil then current.playMode else nil)
		end),
		Row = scope:Computed(function(use): any
			return Values.rowOf(use(snapshot), use(selected))
		end),
	}
end

return Values
