-- What every part of a run shares: the player's profile, the funnels, the matchmaker, the
-- one AbilityService and the floor settings the judge reads.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Timing = require(Shared:WaitForChild("Core"):WaitForChild("Timing"))
local BoardLayouts = require(Shared:WaitForChild("Floor"):WaitForChild("BoardLayouts"))
local ArrivalLedger = require(Shared:WaitForChild("Core"):WaitForChild("ArrivalLedger"))
local AbilityService = require(Server.Services.AbilityService)
local DataInit = require(Server.Inits.Priority.DataInit)
local Analytics = require(Server.Core.Analytics)
local MatchHarness = require(Server.Harnesses.MatchHarness)

local abilityService = AbilityService.new()

-- Highway charts are the authored charts remapped onto four lanes.
local HIGHWAY_LAYOUT = "lanes4"
local HIGHWAY_LANES = BoardLayouts.get(HIGHWAY_LAYOUT).columns
local ARRIVAL_CONFIG: ArrivalLedger.Config = Timing.Arrival

local matchmaker = MatchHarness.Service

-- The lesson counts toward the onboarding funnel; every other run is a session of
-- the run funnel.
local function logRunStep(player: Player, state: any, runStep: string, lessonStep: string?)
	if not state.tutorial then
		Analytics.Funnels:Step(player, "Run", runStep, nil, state.funnelSessionId)
	elseif lessonStep ~= nil then
		Analytics.Funnels:Onboard(player, lessonStep)
	end
end

local function getProfile(player: Player)
	return DataInit.Get():GetData(player)
end

return {
	abilityService = abilityService,
	HIGHWAY_LAYOUT = HIGHWAY_LAYOUT,
	HIGHWAY_LANES = HIGHWAY_LANES,
	ARRIVAL_CONFIG = ARRIVAL_CONFIG,
	matchmaker = matchmaker,
	logRunStep = logRunStep,
	getProfile = getProfile,
}
