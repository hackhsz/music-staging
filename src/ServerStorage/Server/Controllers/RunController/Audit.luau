-- Where the player really is: their tile from the replicated character, and the travel
-- checks that record what no real step could do.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Timing = require(Shared:WaitForChild("Core"):WaitForChild("Timing"))
local Board = require(Shared:WaitForChild("Floor"):WaitForChild("Board"))

local COORD_HISTORY_LENGTH = 48

local function maxTileTravelStudsPerSecond(): number
	return Board.longestStep() / Timing.getStepSeconds("expert") * Timing.MaxTravelSpeedSlack
end

local function getCharacterParts(player: Player)
	local character = player.Character
	local rootPart = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")

	return character, rootPart, humanoid
end

-- Read for every playing player every frame, so it looks up only the root part.
local function getPlayerBoardCoord(player: Player, origin: Vector3)
	local character = player.Character
	local rootPart = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil

	if rootPart ~= nil and rootPart:IsA("BasePart") and Board.isWorldPointInside(rootPart.Position, origin) then
		return Board.worldToCoord(rootPart.Position, origin)
	end

	return nil
end

-- Every player judges against a floor of their own, so a run begins with the
-- player standing in the middle of it.
-- Onto the floor itself, standing on it: in a hub place the player arrives from
-- an island far above the stage, so their height is no guide.
local function moveToFloor(player: Player, origin: Vector3)
	local _, rootPart, humanoid = getCharacterParts(player)

	if rootPart == nil then
		return
	end

	local standing = (if humanoid ~= nil then humanoid.HipHeight else 2) + rootPart.Size.Y / 2

	rootPart.CFrame = CFrame.new(origin + Vector3.new(0, standing, 0)) * rootPart.CFrame.Rotation
	rootPart.AssemblyLinearVelocity = Vector3.zero
end

local function sameCoord(left: any?, right: any?): boolean
	return left ~= nil and right ~= nil and left.x == right.x and left.y == right.y
end

local function toMs(seconds: number): number
	return math.floor(seconds * 1000 + 0.5)
end

local function coordDistance(left: any, right: any): number
	local leftWorld = Board.coordToWorld(left.x, left.y)
	local rightWorld = Board.coordToWorld(right.x, right.y)

	return (Vector3.new(leftWorld.X, 0, leftWorld.Z) - Vector3.new(rightWorld.X, 0, rightWorld.Z)).Magnitude
end

local function recordSuspicious(state: any, reason: string)
	state.suspicious[reason] = (state.suspicious[reason] or 0) + 1
end

local function updatePositionAudit(player: Player, state: any, now: number)
	local coord = getPlayerBoardCoord(player, state.origin)

	if coord == nil then
		-- Off the board (or no character): reset dwell tracking so stepping
		-- off and back onto a tile cannot inflate accumulated dwell time.
		if state.currentCoord ~= nil and state.coordHistory ~= nil then
			table.insert(state.coordHistory, { at = now })
		end

		state.currentCoord = nil
		state.coordEnteredAt = nil

		return nil
	end

	if state.currentCoord == nil or not sameCoord(state.currentCoord, coord) then
		if state.currentCoord ~= nil and state.coordEnteredAt ~= nil then
			local elapsed = math.max(now - state.coordEnteredAt, 0.001)
			local maxDistance = (maxTileTravelStudsPerSecond() * elapsed) + Board.TileSize

			if coordDistance(state.currentCoord, coord) > maxDistance then
				recordSuspicious(state, "impossible_tile_travel")
			end
		end

		state.currentCoord = coord
		state.coordEnteredAt = now

		local history = state.coordHistory

		if history ~= nil then
			table.insert(history, { x = coord.x, y = coord.y, at = now })

			if #history > COORD_HISTORY_LENGTH then
				table.remove(history, 1)
			end
		end

		for _, reason in state.ledger:onPositionSeen(coord.x, coord.y, now) do
			recordSuspicious(state, reason)
		end
	end

	return coord
end

return {
	getPlayerBoardCoord = getPlayerBoardCoord,
	moveToFloor = moveToFloor,
	sameCoord = sameCoord,
	toMs = toMs,
	recordSuspicious = recordSuspicious,
	updatePositionAudit = updatePositionAudit,
}
