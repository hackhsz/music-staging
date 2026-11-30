--!strict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local MatchRules = require(Shared:WaitForChild("Gameplay"):WaitForChild("MatchRules"))

local function isFree(name: string): boolean
	return string.sub(name, 1, 4) ~= "busy"
end

local cleared = { score = 100, cleared = true }
local failedHigher = { score = 900, cleared = false }

return {
	["the first two free players pair, in the order they queued"] = function()
		local first, second = MatchRules.pickPair({ "a", "b", "c" }, isFree)
		assert(first == "a" and second == "b", "the two earliest should pair")
	end,

	["a player mid-song keeps their place but is passed over"] = function()
		local queue = { "busyA", "b", "c" }
		local first, second = MatchRules.pickPair(queue, isFree)
		assert(first == "b" and second == "c", "the free players behind should pair")
		assert(#queue == 3, "picking leaves the queue as it was")
	end,

	["nobody pairs while fewer than two are free"] = function()
		local first, second = MatchRules.pickPair({ "busyA", "b" }, isFree)
		assert(first == nil and second == nil, "one free player should keep waiting")

		first, second = MatchRules.pickPair({}, isFree)
		assert(first == nil and second == nil, "an empty queue pairs nobody")
	end,

	["co-op clears only when both players cleared"] = function()
		assert(MatchRules.resultFor("team_total", cleared, cleared) == "TEAM CLEAR", "both cleared")
		assert(MatchRules.resultFor("team_total", cleared, failedHigher) == "TEAM FAILED", "the rival failed")
		assert(MatchRules.resultFor("team_total", failedHigher, cleared) == "TEAM FAILED", "this player failed")
	end,

	["in a battle a failed player never beats a cleared one"] = function()
		assert(MatchRules.resultFor("highest_score_wins", cleared, failedHigher) == "YOU WIN", "the clear wins")
		assert(MatchRules.resultFor("highest_score_wins", failedHigher, cleared) == "RIVAL WINS", "the fail loses")
	end,

	["an even battle goes to the higher score, or is a draw"] = function()
		local low = { score = 300, cleared = true }
		local high = { score = 500, cleared = true }
		assert(MatchRules.resultFor("highest_score_wins", high, low) == "YOU WIN", "higher wins")
		assert(MatchRules.resultFor("highest_score_wins", low, high) == "RIVAL WINS", "lower loses")
		assert(MatchRules.resultFor("highest_score_wins", high, high) == "DRAW", "equal scores draw")

		local failedLower = { score = 300, cleared = false }
		assert(MatchRules.resultFor("highest_score_wins", failedHigher, failedLower) == "YOU WIN", "two fails compare scores")
	end,
}
