--!strict
-- Reports how players climb to Roblox Analytics: the stage challengers and the Stage Pass tiers as
-- progression events, and the milestones in Shared/Analytics/Progression as custom events. They
-- are rare and must not be lost, so each waits for the server's budget (AnalyticsSender.Later)
-- rather than being dropped.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Progression = require(Shared.Analytics.Progression)
local RankCatalog = require(Shared.Catalogs.RankCatalog)
local AnalyticsSender = require(script.Parent.AnalyticsSender)

type Fields = {
	sender: AnalyticsSender.AnalyticsSender,
	sent: number,
}

local ProgressionService = {}
ProgressionService.__index = ProgressionService

export type ProgressionService = typeof(setmetatable({} :: Fields, ProgressionService))

function ProgressionService.new(sender: AnalyticsSender.AnalyticsSender): ProgressionService
	return setmetatable({ sender = sender, sent = 0 } :: Fields, ProgressionService)
end

-- Each call gets its own queue id, so two events of one kind never collapse into one.
function ProgressionService._send(self: ProgressionService, player: Player, method: string, ...: any)
	if not AnalyticsSender.Active() then
		return
	end

	local args = table.pack(...)

	self.sent += 1
	self.sender:Later(player, ("%s/%d"):format(method, self.sent), function()
		self.sender:Send(method, player, table.unpack(args, 1, args.n))
	end)
end

-- A run at the stage's challenger started; rank is the stage being left.
function ProgressionService.ChallengeStarted(self: ProgressionService, player: Player, rank: number, chartId: string)
	local earned = RankCatalog.Ranks[rank + 1]

	if earned ~= nil then
		self:_send(player, "LogProgressionStartEvent", Progression.Paths.Stages, rank + 1, earned.name, AnalyticsSender.Fields({ chartId }))
	end
end

-- That run finished: the next stage earned, or the challenger not beaten (with the grade reached).
function ProgressionService.ChallengeEnded(self: ProgressionService, player: Player, rank: number, beaten: boolean, grade: string?)
	local earned = RankCatalog.Ranks[rank + 1]

	if earned == nil then
		return
	end

	local method = if beaten then "LogProgressionCompleteEvent" else "LogProgressionFailEvent"

	self:_send(player, method, Progression.Paths.Stages, rank + 1, earned.name, AnalyticsSender.Fields({ grade and ("Grade " .. grade) }))
end

function ProgressionService.PassTierReached(self: ProgressionService, player: Player, tier: number, seasonName: string)
	self:_send(player, "LogProgressionCompleteEvent", Progression.Paths.StagePass, tier, "Tier " .. tier, AnalyticsSender.Fields({ seasonName }))
end

-- A custom event by its key in Progression.Events; values are custom fields 1 to 3.
function ProgressionService.Event(self: ProgressionService, player: Player, key: string, value: number?, values: { any }?)
	local name = Progression.Events[key]

	if name == nil then
		warn(("[DanceDanceStep] Progression event %q is not in Progression.Events"):format(key))
		return
	end

	self:_send(player, "LogCustomEvent", name, value or 1, AnalyticsSender.Fields(values))
end

return ProgressionService
