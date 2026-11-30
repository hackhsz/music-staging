--!strict
-- What a finished run does outside the run: pays it, ranks it when it may rank, counts it
-- toward the match, saves, and brings the profile view and the song locks up to date. The
-- run's Verdicts call Apply with the summary.
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local DataInit = require(Server.Inits.Priority.DataInit)
local MatchHarness = require(Server.Harnesses.MatchHarness)
local Funnels = require(script.Parent.Funnels)
local Leaderboards = require(script.Parent.Leaderboards)
local Onboarding = require(script.Parent.Onboarding)
local ProfileView = require(script.Parent.ProfileView)
local Rewards = require(script.Parent.Rewards)

local RunResults = {}

local function isFlagged(summary: any): boolean
	if type(summary.suspicious) ~= "table" then
		return false
	end

	for _, count in summary.suspicious do
		if (tonumber(count) or 0) > 0 then
			return true
		end
	end

	return false
end

function RunResults.Apply(player: Player, summary: any): any
	-- The lesson pays nothing, ranks nowhere and counts toward no stat.
	if summary.tutorial == true then
		return { tutorial = Onboarding.Service:drillFinished(player, summary.drill, summary) }
	end

	if summary.cleared == true then
		Funnels.Service:onboarding(player, "first_song_cleared")
	end

	summary.flagged = isFlagged(summary)

	local rewards = Rewards.Service:applySongSummary(player, summary)

	-- A failed run, one that used abilities or one anti-cheat flagged still pays, but
	-- does not rank.
	if summary.cleared == true and (summary.abilitiesUsed or 0) == 0 and not summary.flagged then
		Leaderboards.RecordRun(player, summary)
	end

	Leaderboards.RecordXp(player)
	MatchHarness.Service:complete(player, summary)
	DataInit.Get():save(player)
	ProfileView.Sync(player)
	-- Rewards can unlock achievement-gated songs.
	ProfileView.SendSongCatalog(player)

	return rewards
end

return RunResults
