--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Signal = require(Shared.Utility.Signal)
local FusionTemplate = require(script.FusionTemplate)
local Values = require(script.Values)

export type Status = Values.Status

type Fields = {
	scope: Fusion.Scope<typeof(Fusion)>,
	values: Values.Values,
	ModeToggled: Signal.Signal<>,
}

-- The play-mode button and the match status.
local MultiplayerPanel = {}
MultiplayerPanel.__index = MultiplayerPanel

export type MultiplayerPanel = typeof(setmetatable({} :: Fields, MultiplayerPanel))

function MultiplayerPanel.new(gui: ScreenGui?): MultiplayerPanel
	local scope = Fusion.scoped(Fusion)
	local values = Values.new(scope)
	local self = setmetatable({
		scope = scope,
		values = values,
		ModeToggled = Signal.new(),
	} :: Fields, MultiplayerPanel)

	FusionTemplate(scope, gui, values, {
		OnModeToggle = function()
			self.ModeToggled:Fire()
		end,
	})

	return self
end

-- The authored screen scales itself.
function MultiplayerPanel.applyLayout(_self: MultiplayerPanel, _isSmall: boolean) end

function MultiplayerPanel.setStageLayout(self: MultiplayerPanel, active: boolean)
	self.values.StageLayout:set(active)
end

function MultiplayerPanel.setModeVisible(self: MultiplayerPanel, visible: boolean)
	self.values.ModeWanted:set(visible)
end

function MultiplayerPanel.setCovered(self: MultiplayerPanel, covered: boolean)
	self.values.Covered:set(covered)
end

function MultiplayerPanel.setVisible(self: MultiplayerPanel, visible: boolean)
	self.values.Wanted:set(visible)
end

function MultiplayerPanel.bindModeToggle(self: MultiplayerPanel, callback: () -> ())
	self.ModeToggled:Connect(callback)
end

function MultiplayerPanel.update(self: MultiplayerPanel, status: Status?)
	if status ~= nil then
		self.values.ModeText:set(Values.modeText(status))
	end

	self.values.Status:set(status)
end

function MultiplayerPanel.Destroy(self: MultiplayerPanel)
	self.ModeToggled:Destroy()
	Fusion.doCleanup(self.scope)
end

return MultiplayerPanel
