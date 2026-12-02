--!strict
-- The shapes progression passes around, read the same on both sides: a run's tags (what it counts
-- for), a finished run (what ingestion takes) and an outcome (what ingestion produces).
export type Tag = {
	Kind: string,
	[string]: any,
}

export type RunResult = {
	-- The chart played, and the stage level it is when a stage plays it.
	ChartId: string,
	Stage: string?,
	Song: string?,
	Difficulty: string?,
	Level: string?,
	-- A ScoreSummary grade: S, A, B, C, or "-" for none.
	Grade: string,
	Score: number,
	Accuracy: number,
	MaxCombo: number,
	-- Finished rather than failed.
	Cleared: boolean,
	-- Anti-cheat counted something suspicious in it.
	Flagged: boolean,
	AbilitiesUsed: number,
	Tutorial: boolean,
	-- Handed in by an operator's command rather than played.
	Simulated: boolean,
	EndedAt: number,
	Tags: { Tag },
}

export type Outcome = {
	Kind: string,
	Stage: string,
	[string]: any,
}

return {}
