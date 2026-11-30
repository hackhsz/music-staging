-- The highway judge: lane presses and holds graded against the four-lane chart.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Timing = require(Shared:WaitForChild("Core"):WaitForChild("Timing"))
local CoreRules = require(Shared:WaitForChild("Core"):WaitForChild("CoreRules"))
local Audit = require(script.Parent.Audit)
local Verdicts = require(script.Parent.Verdicts)

local finalizeStep = Verdicts.finalizeStep
local toMs = Audit.toMs

-- Highway notes are judged by the nearest press on their lane. A danger note is
-- a mine: pressing its lane near the beat is the Miss. Holds count as taps in
-- this prototype. Returns false while the note is still open.
local function judgeHighway(
	player: Player,
	state: any,
	step: any,
	stepIndex: number,
	targetTime: number,
	timingOffset: number,
	elapsed: number,
	now: number
): boolean
	local difficulty = state.session.map.difficulty
	local windows = Timing.getWindows(difficulty)
	local targetClock = state.session.startTime + targetTime + timingOffset
	local isMine = step.type == "danger"
	local holdSeconds = if step.type == "hold" then tonumber(step.holdSeconds) or 0 else 0
	local holding = state.highwayHold

	-- A hold whose head was pressed stays open until it is let go or runs out.
	if holding ~= nil and holding.stepIndex == stepIndex then
		local endClock = targetClock + holdSeconds
		local release = state.ledger:releaseBetween(step.x, holding.pressAt, endClock - Timing.HoldReleaseGrace)

		if release == nil and elapsed < targetTime + holdSeconds + Timing.HoldReleaseGrace then
			return false
		end

		local heldFraction = if release ~= nil
			then (release - math.max(holding.pressAt, targetClock)) / math.max(holdSeconds, 0.001)
			else 1
		local grade = CoreRules.gradeHold(holding.grade, heldFraction)

		state.highwayHold = nil
		state.attemptedSteps[stepIndex] = true
		state.session:advance()
		finalizeStep(player, state, step, stepIndex, {
			accepted = grade ~= "Miss",
			grade = grade,
			reason = if release ~= nil then "hold_released_early" else "hold_completed",
			deltaMs = holding.deltaMs,
			withholdTypeBonus = release ~= nil,
		}, now)

		return true
	end

	local window = if isMine then windows.perfectWindow else windows.goodWindow
	local press = state.ledger:nearestUnused(step.x, 1, targetClock, window)

	if press == nil and elapsed < targetTime + window + Timing.PressReportAllowance then
		return false
	end

	if press ~= nil then
		press.used = true
	end

	if press ~= nil and holdSeconds > 0 then
		local offset = press.at - targetClock

		state.highwayHold = {
			stepIndex = stepIndex,
			pressAt = press.at,
			grade = CoreRules.grade(CoreRules.Modes.Highway, offset, 0, Timing.beatSeconds(state.session.map.bpm), difficulty),
			deltaMs = toMs(offset),
		}

		return false
	end

	state.attemptedSteps[stepIndex] = true
	state.session:advance()

	local result

	if isMine then
		result = {
			accepted = press == nil,
			grade = if press == nil then "Perfect" else "Miss",
			reason = if press == nil then "mine_avoided" else "hit_mine",
		}
	else
		local offset = if press ~= nil then press.at - targetClock else nil
		local grade = CoreRules.grade(CoreRules.Modes.Highway, offset, 0, Timing.beatSeconds(state.session.map.bpm), difficulty)

		result = {
			accepted = grade ~= "Miss",
			grade = grade,
			reason = if press ~= nil then "pressed" else "no_press",
			deltaMs = if offset ~= nil then toMs(offset) else nil,
		}
	end

	finalizeStep(player, state, step, stepIndex, result, now)

	return true
end

return {
	judgeHighway = judgeHighway,
}
