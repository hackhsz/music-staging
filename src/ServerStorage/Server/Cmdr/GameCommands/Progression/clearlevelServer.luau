local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local ProgressionHarness = require(Server.Harnesses.ProgressionHarness)

local DEFAULT_SCORE = 100000

local function describe(outcomes: { any }): string
	if #outcomes == 0 then
		return "nothing changed"
	end

	local parts = {}

	for _, outcome in outcomes do
		local detail = outcome.Level or outcome.Reward or outcome.Grade or ""

		table.insert(parts, `{outcome.Kind} {outcome.Stage}{if detail ~= "" then " " .. detail else ""}`)
	end

	return table.concat(parts, ", ")
end

return function(
	_context: any,
	players: { Player },
	song: string,
	difficulty: string,
	grade: string,
	score: number?
): string
	local lines = {}

	for _, player in players do
		local progression = ProgressionHarness.Get(player)

		if progression == nil then
			table.insert(lines, `{player.Name}: no profile`)
			continue
		end

		local outcomes = progression:Simulate(song, difficulty, grade, score or DEFAULT_SCORE)

		table.insert(lines, `{player.Name}: {describe(outcomes)}`)
	end

	return table.concat(lines, "\n")
end
