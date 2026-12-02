--!strict
-- The local run's pattern sets on the client: which were cleared (the server's SetResult), the
-- payoff's effect and crowd reaction, whether an emerged pattern plays, and which tiles of a
-- shape being cleared the dancer has stood on, so the floor drops them at once.
local PatternSetController = {}
PatternSetController.__index = PatternSetController

local CROWD_SOUNDS: { [string]: string } = { cheer = "cheerMilestone", pop = "crowdPop", roar = "cheerStart" }
local FLASH = Color3.fromRGB(255, 214, 60)
local SHAKE = 0.6

export type Deps = { hud: any, sfx: any, camera: any, boardView: any }

type Fields = {
	deps: Deps,
	results: { [number]: boolean },
	visits: { [number]: { [number]: boolean } },
}

export type PatternSetController = typeof(setmetatable({} :: Fields, PatternSetController))

local function tryCall(target: any, method: string, ...: any)
	if target ~= nil and type(target[method]) == "function" then
		target[method](target, ...)
	end
end

function PatternSetController.new(deps: Deps): PatternSetController
	return setmetatable({ deps = deps, results = {}, visits = {} } :: Fields, PatternSetController)
end

function PatternSetController.reset(self: PatternSetController)
	table.clear(self.results)
	table.clear(self.visits)
end

-- An emerged pattern's steps play only once their set is known to be cleared, so nothing is
-- drawn that may not come.
function PatternSetController.plays(self: PatternSetController, step: any): boolean
	return step.emerge == nil or self.results[step.emerge] == true
end

-- An emerged step the server will skip: its set was not cleared, or its beat came first.
function PatternSetController.dropped(self: PatternSetController, step: any, elapsed: number, targetTime: number): boolean
	if step.emerge == nil then
		return false
	end

	local result = self.results[step.emerge]

	return result == false or (result == nil and elapsed >= targetTime)
end

function PatternSetController.onResult(self: PatternSetController, payload: any, padMode: boolean)
	if type(payload) ~= "table" or type(payload.index) ~= "number" then
		return
	end

	local cleared = payload.cleared == true
	self.results[payload.index] = cleared

	local score = tonumber(payload.score) or 0

	if not cleared or (score <= 0 and payload.effect == nil and payload.crowd == nil) then
		return
	end

	local deps = self.deps
	deps.hud:showMilestone(if score > 0 then ("SET CLEAR  +%d"):format(score) else "SET CLEAR")

	if type(payload.crowd) == "string" then
		deps.sfx:play(CROWD_SOUNDS[payload.crowd] or "cheerMilestone")
	end

	if payload.effect ~= nil then
		deps.hud.run:flashScreen(FLASH)
		tryCall(deps.camera, "shake", SHAKE)

		if padMode then
			tryCall(deps.boardView, "padMilestone", 0)
		end
	end
end

-- The tiles of a shape stood on so far, by their index in its zone, counted from its beat.
function PatternSetController.cleared(
	self: PatternSetController,
	index: number,
	step: any,
	coord: { x: number, y: number }?,
	elapsed: number,
	targetTime: number
): { [number]: boolean }
	local visited = self.visits[index]

	if visited == nil then
		visited = {}
		self.visits[index] = visited
	end

	if coord ~= nil and elapsed >= targetTime then
		for tileIndex, tile in step.zone or {} do
			if tile.x == coord.x and tile.y == coord.y then
				visited[tileIndex] = true
			end
		end
	end

	return visited
end

return PatternSetController
