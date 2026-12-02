--!strict
-- What a finished run does outside the run: pays it, hands it to progression, ranks it when
-- it may rank, counts it toward the match, saves, and brings the profile view and the song
-- locks up to date. The run's Verdicts call Apply with the summary and the run's RunResult;
-- Apply answers the rewards and progression's outcomes.
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local DataInit = require(Server.Inits.Priority.DataInit)
local MatchHarness = require(Server.Harnesses.MatchHarness)
local ProgressionHarness = require(Server.Harnesses.ProgressionHarness)
local Signals = require(Server.Network.Signals).Server
local Analytics = require(script.Parent.Analytics)
local Leaderboards = require(script.Parent.Leaderboards)
local Onboarding = require(script.Parent.Onboarding)
local ProfileView = require(script.Parent.ProfileView)
local Rewards = require(script.Parent.Rewards)

local RunResults = {}

function RunResults.Apply(player: Player, summary: any, result: any): (any, { any })
	-- The lesson pays nothing, ranks nowhere and counts toward no stat.
	if summary.tutorial == true then
		return { tutorial = Onboarding.Service:drillFinished(player, summary.drill, summary) }, {}
	end

	if summary.cleared == true then
		Analytics.Funnels:Onboard(player, "first_song_cleared")
	end

	summary.flagged = result.Flagged

	local rewards = Rewards.Service:applySongSummary(player, summary)
	local outcomes = ProgressionHarness.Ingest(player, result)

	-- A failed run, one that used abilities or one anti-cheat flagged still pays, but
	-- does not rank.
	if summary.cleared == true and (summary.abilitiesUsed or 0) == 0 and not summary.flagged then
		Leaderboards.RecordRun(player, summary)
	end

	Leaderboards.RecordXp(player)
	Signals:Fire("Run.OnFinished", player, summary)
	MatchHarness.Service:complete(player, summary)
	DataInit.Get():Save(player)
	ProfileView.Sync(player)
	-- Rewards can unlock achievement-gated songs.
	ProfileView.SendSongCatalog(player)

	return rewards, outcomes
end

return RunResults
