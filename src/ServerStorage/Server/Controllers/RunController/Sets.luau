--!strict
-- The run's pattern sets: a set clears when every one of its steps is hit, at any grade, and
-- then pays its payoff (PatternSets) and lets its emerged pattern play. An emerged pattern of a
-- set that was not cleared is skipped, as a rest.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local PatternSets = require(Shared.Rhythm.PatternSets)
local CrowdHype = require(Shared.Gameplay.CrowdHype)
local FeverSystem = require(Shared.Gameplay.FeverSystem)
local NetworkController = require(Server.Network.NetworkController)
local Analytics = require(Server.Core.Analytics)
local AnalyticsSender = require(Server.Services.AnalyticsSender)

type Progress = { id: string, index: number, remaining: number, missed: boolean, cleared: boolean? }

local Sets = {}

local function progressOf(state: any): { [number]: Progress }
	if state.setProgress == nil then
		local progress = {}

		for index, span in state.session.map.sets or {} do
			progress[index] = { id = span.id, index = index, remaining = #span.steps, missed = false }
		end

		state.setProgress = progress
		state.setResults = {}
		state.setsCleared = 0
		state.patternMisses = {}
	end

	return state.setProgress
end

local function payOut(player: Player, state: any, progress: Progress, now: number)
	local set = PatternSets.get(progress.id)
	local payoff = if set ~= nil then set.payoff else nil
	local scoreBonus = 0

	if payoff ~= nil then
		scoreBonus = payoff.score or 0
		state.scoreState.score += scoreBonus

		if payoff.hype ~= nil then
			state.hype = CrowdHype.boost(state.hype, payoff.hype)
		end

		if payoff.fever ~= nil then
			FeverSystem.burst(state.feverState, payoff.fever, now)
		end
	end

	NetworkController.SendTo(player, "SetResult", {
		index = progress.index,
		id = progress.id,
		cleared = progress.cleared == true,
		score = scoreBonus,
		effect = if payoff ~= nil then payoff.effect else nil,
		crowd = if payoff ~= nil then payoff.crowd else nil,
		emerges = progress.cleared == true and payoff ~= nil and payoff.emerge ~= nil,
	})
end

-- After each verdict: counts the step toward its set, and settles the set on its last step.
function Sets.note(player: Player, state: any, step: any, grade: string, now: number)
	local progress = progressOf(state)

	if grade == "Miss" and step.pid ~= nil then
		state.patternMisses[step.pid] = (state.patternMisses[step.pid] or 0) + 1
	end

	if step.pid ~= nil then
		state.lastPattern = step.pid
	end

	local entry = progress[step.set or 0]

	if entry == nil or step.emerge ~= nil or entry.cleared ~= nil then
		return
	end

	entry.remaining -= 1
	entry.missed = entry.missed or grade == "Miss"

	if entry.remaining > 0 then
		return
	end

	entry.cleared = not entry.missed
	state.setResults[tostring(entry.index)] = entry.cleared
	state.setsJudged = (state.setsJudged or 0) + 1

	if entry.cleared then
		state.setsCleared += 1
	end

	payOut(player, state, entry, now)
end

-- Whether a step of an emerged pattern plays: only after its set was cleared.
function Sets.plays(state: any, step: any): boolean
	if step.emerge == nil then
		return true
	end

	local entry = progressOf(state)[step.emerge]

	return entry ~= nil and entry.cleared == true
end

function Sets.summary(state: any): (number, number, string?)
	local progress = progressOf(state)
	local worst, most = nil, 0

	for pid, misses in state.patternMisses do
		if misses > most or (misses == most and worst ~= nil and pid < worst) then
			worst, most = pid, misses
		end
	end

	return state.setsCleared, #progress, worst
end

-- One analytics event a finished run: sets cleared, out of how many, and the pattern missed most.
function Sets.report(player: Player, state: any)
	if state.tutorial then
		return
	end

	local cleared, total, worst = Sets.summary(state)
	local sender = Analytics.Sender
	local map = state.session.map

	if sender:Take(player) then
		local fields = AnalyticsSender.Fields({ tostring(map.id), ("%d/%d"):format(cleared, total), worst or "none" })
		sender:Send("LogCustomEvent", player, "RunPatterns", cleared, fields)
	end
end

return Sets
