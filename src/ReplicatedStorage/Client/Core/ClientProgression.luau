--!strict
-- Progression as the client sees it, and the one place the frontend reads it from: every stage
-- with its progress (Configurations.Stages and the profile's SongCollection), the stage the player
-- is on, the stage-up reveals still to show, and the local run's tags and outcomes (its Run
-- object). Read only: marking a reveal seen is a controller's ask (MarkStageRevealed).
--
--     ClientProgression.Observe(fn)     fn() now once the profile is here, then once a frame at
--                                       most while the songs or stages move
--     ClientProgression.RunOutcomes     (outcomes) the local run was ingested
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Stages = require(Shared:WaitForChild("Configurations"):WaitForChild("Stages"))
local RunTags = require(Shared:WaitForChild("Progression"):WaitForChild("RunTags"))
local Signal = require(Shared:WaitForChild("Utility"):WaitForChild("Signal"))
local ClientData = require(Client:WaitForChild("Inits"):WaitForChild("ClientData"))
local ClientRun = require(script.Parent.ClientRun)

export type StageView = {
	Stage: Stages.Stage,
	Progress: any,
	Songs: { any },
}

local ROOT = "SongCollection"

local ClientProgression = {}

ClientProgression.Changed = Signal.new()
ClientProgression.RunOutcomes = Signal.new()

local started = false
local profile: any = nil

local function collection(): any?
	return if profile ~= nil then profile.Methods.SongCollection else nil
end

function ClientProgression.Start()
	if started then
		return
	end

	started = true

	task.spawn(function()
		profile = ClientData.WaitForDataAsync()

		if profile == nil then
			return
		end

		profile:OnSetDeferred({ ROOT, "**" }, function()
			ClientProgression.Changed:Fire()
		end)

		ClientProgression.Changed:Fire()
	end)

	ClientRun.Start()
	ClientRun.Watch("Outcomes", function(outcomes: any)
		if type(outcomes) == "table" then
			ClientProgression.RunOutcomes:Fire(outcomes)
		end
	end)
end

function ClientProgression.IsReady(): boolean
	ClientProgression.Start()

	return profile ~= nil
end

function ClientProgression.Observe(callback: () -> ()): any
	ClientProgression.Start()

	if profile ~= nil then
		task.spawn(callback)
	end

	return ClientProgression.Changed:Connect(callback)
end

function ClientProgression.GetStage(stageId: string): StageView?
	local stage = Stages.Get(stageId)
	local songs = collection()

	if stage == nil or songs == nil then
		return nil
	end

	return {
		Stage = stage,
		Progress = songs:GetStageProgress(stageId),
		Songs = songs:GetStageCollection(stageId),
	}
end

-- Every stage in the order they open, owned or not; empty until the profile is here.
function ClientProgression.GetStages(): { StageView }
	local views = {}

	for _, stage in Stages.GetAll() do
		local view = ClientProgression.GetStage(stage.Id)

		if view ~= nil then
			table.insert(views, view)
		end
	end

	return views
end

-- The furthest stage owned: the stage the player is on.
function ClientProgression.GetCurrentStage(): string?
	local songs = collection()

	return if songs ~= nil then songs:GetOwnedStage() else nil
end

-- Stages opened whose stage-up reveal has not been shown, in the order they opened.
function ClientProgression.GetPendingReveals(): { string }
	local songs = collection()

	return if songs ~= nil then songs:GetPendingReveals() else {}
end

function ClientProgression.GetRunTags(): { any }
	local run = ClientRun.Get()

	return if run ~= nil then run:GetTags() else {}
end

-- The local run's tag of the kind (StageLevel, Keeper), or nil.
function ClientProgression.GetRunTag(kind: string): any?
	return RunTags.Find(ClientProgression.GetRunTags(), kind)
end

function ClientProgression.GetRunOutcomes(): { any }
	local run = ClientRun.Get()

	return if run ~= nil then run:GetOutcomes() or {} else {}
end

return ClientProgression
