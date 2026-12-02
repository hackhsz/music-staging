local LiveOpsPlan = {}

local StageThemeCatalog = require(script.Parent.StageThemeCatalog)

LiveOpsPlan.Cadence = {
	SongsPerWeek = 1,
	ChallengeReset = "weekly",
	CosmeticDrop = "biweekly",
}

-- { weekKey, featuredSongIds, challenge, rewardSoftCurrency, status } per drop, newest last.
-- Empty until a weekly drop is scheduled for a song in the catalog.
LiveOpsPlan.WeeklySongDrops = {}

LiveOpsPlan.SongDropWorkflow = {
	"Source or generate rights-cleared audio.",
	"Run scripts/generate-rhythm-map.py for a draft chart.",
	"Playtest timing with docs/timing-skill-gap-qa.md.",
	"Upload audio under Derail Games and fill AudioCatalog.audioAssetId.",
	"Add song metadata, unlock rule, and weekly drop entry.",
	"Run the specs, sync with Argon, smoke test in Studio, then publish.",
}

LiveOpsPlan.Requirements = {
	"Song maps must be cheap to author.",
	"Audio rights must be cleared before release.",
	"Memory loading must be profiled before large song libraries.",
	"Stage skins must map to StageCatalog and keep active tiles readable on phone.",
}

LiveOpsPlan.StageSkinThemes = StageThemeCatalog.Themes

LiveOpsPlan.StageSkinPipeline = {
	"Select a StageThemeCatalog id and attach it to StageCatalog.themeIds.",
	"Generate or import pixel-art prop sheets, decals, and low-part-count meshes for that theme.",
	"Add tile VFX presets that preserve 5x5 grid contrast and respect PerformanceBudget.",
	"QA each theme on phone, tablet, and desktop before scheduling it as a liveops drop.",
}

return LiveOpsPlan
