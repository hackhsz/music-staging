--!strict
local Workspace = game:GetService("Workspace")

-- The floor and the arena live in different client scripts. Both require this
-- module, which the client caches once, so the pad can cue the room without a
-- global or a replicated object.
export type Listener = (cue: string, value: any) -> ()

local StageCue = {}

local listeners: { Listener } = {}
local onStage = Workspace:GetAttribute("DanceHub") ~= true
local beatPhase, beatIndex, beatAt = 0, 0, -math.huge

function StageCue.connect(listener: Listener)
	table.insert(listeners, listener)
end

function StageCue.fire(cue: string, value: any)
	if cue == "stage" then
		onStage = value == true
	end

	for _, listener in listeners do
		task.spawn(listener, cue, value)
	end
end

-- Whether the player is at the stage. A place that is not a hub is all stage.
function StageCue.isOnStage(): boolean
	return onStage
end

-- The run sets the song's beat every frame and the arena reads it on its own
-- schedule, so none of the room's work runs inside RenderStepped.
function StageCue.setBeat(phase: number, index: number)
	beatPhase, beatIndex, beatAt = phase, index, os.clock()
end

function StageCue.getBeat(): (number, number, number)
	return beatPhase, beatIndex, beatAt
end

return StageCue
