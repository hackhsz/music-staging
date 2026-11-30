-- What every part of a run shares: the Backend once it is wired, the player's profile,
-- the one AbilityService and the floor settings the judge reads.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Timing = require(Shared:WaitForChild("Core"):WaitForChild("Timing"))
local BoardLayouts = require(Shared:WaitForChild("Floor"):WaitForChild("BoardLayouts"))
local ArrivalLedger = require(Shared:WaitForChild("Core"):WaitForChild("ArrivalLedger"))
local AbilityService = require(Server.Services.AbilityService)
local BackendInit = require(Server.Inits.Backend)

local abilityService = AbilityService.new()

-- Highway charts are the authored charts remapped onto four lanes.
local HIGHWAY_LAYOUT = "lanes4"
local HIGHWAY_LANES = BoardLayouts.get(HIGHWAY_LAYOUT).columns
local ARRIVAL_CONFIG: ArrivalLedger.Config = Timing.Arrival

local function getBackend()
	return BackendInit.Get()
end

-- The lesson counts toward the onboarding funnel; every other run is a session of
-- the run funnel.
local function logRunStep(player: Player, state: any, runStep: string, lessonStep: string?)
	local backend = getBackend()

	if backend == nil or backend.Funnels == nil then
		return
	end

	if not state.tutorial then
		backend.Funnels:step(player, "run", state.funnelSessionId, runStep)
	elseif lessonStep ~= nil then
		backend.Funnels:onboarding(player, lessonStep)
	end
end

local function getProfile(player: Player)
	local backend = getBackend()

	return backend ~= nil and backend.PlayerData ~= nil and backend.PlayerData:get(player) or nil
end

return {
	abilityService = abilityService,
	HIGHWAY_LAYOUT = HIGHWAY_LAYOUT,
	HIGHWAY_LANES = HIGHWAY_LANES,
	ARRIVAL_CONFIG = ARRIVAL_CONFIG,
	getBackend = getBackend,
	logRunStep = logRunStep,
	getProfile = getProfile,
}
