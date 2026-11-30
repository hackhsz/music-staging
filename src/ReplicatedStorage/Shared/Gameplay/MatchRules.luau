--!strict
-- The match rules that need no players: who pairs up from a mode's queue, and how a finished
-- match reads for each side. MultiplayerService applies them to real players; the specs feed
-- them plain values.
local MatchRules = {}

export type Side = {
	score: number,
	cleared: boolean,
}

-- The first two entries free to play, in the order they queued; nil while there are not two.
function MatchRules.pickPair<T>(queue: { T }, isFree: (T) -> boolean): (T?, T?)
	local first: T? = nil

	for _, entry in queue do
		if not isFree(entry) then
			continue
		end

		if first == nil then
			first = entry
		else
			return first, entry
		end
	end

	return nil, nil
end

-- A finished match as one side reads it. Co-op clears only when both players cleared, and in
-- a battle a player who failed never beats one who cleared, whatever their frozen score.
function MatchRules.resultFor(scoreMode: string, own: Side, rival: Side): string
	if scoreMode == "team_total" then
		return if own.cleared and rival.cleared then "TEAM CLEAR" else "TEAM FAILED"
	end

	if own.cleared ~= rival.cleared then
		return if own.cleared then "YOU WIN" else "RIVAL WINS"
	end

	if own.score == rival.score then
		return "DRAW"
	end

	return if own.score > rival.score then "YOU WIN" else "RIVAL WINS"
end

return MatchRules
