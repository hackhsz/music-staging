--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Signal = require(Shared.Utility.Signal)
local TickClock = require(Shared.Utility.TickClock)
local FusionTemplate = require(script.FusionTemplate)
local Values = require(script.Values)
local UiKit = require(Client.Interface.Utils.UiKit)

local FADE_SECONDS = 0.15
local POP_SECONDS = 0.25
local POP_FROM_SCALE = 0.88
local CLOSE_SECONDS = 0.18
local CLOSE_TO_SCALE = 0.7

type Fields = {
	scope: Fusion.Scope<typeof(Fusion)>,
	gui: ScreenGui?,
	values: Values.Values,
	nodes: FusionTemplate.Nodes,
	closing: boolean,
	closeToken: number,
	Toggled: Signal.Signal<>,
	Restarted: Signal.Signal<>,
	Left: Signal.Signal<>,
	SettingsAsked: Signal.Signal<>,
	Closed: Signal.Signal<>,
}

-- The pause screen: a dimmed overlay over a card with resume, restart and settings. The
-- GameHud PauseButton only stands in when the run HUD has no pause button of its own.
local PauseOverlay = {}
PauseOverlay.__index = PauseOverlay

export type PauseOverlay = typeof(setmetatable({} :: Fields, PauseOverlay))

function PauseOverlay.new(gui: ScreenGui?): PauseOverlay
	local scope = Fusion.scoped(Fusion)
	local values = Values.new(scope)
	local fields = {
		scope = scope,
		gui = gui,
		values = values,
		closing = false,
		closeToken = 0,
		Toggled = Signal.new(),
		Restarted = Signal.new(),
		Left = Signal.new(),
		SettingsAsked = Signal.new(),
		Closed = Signal.new(),
	}
	local self = setmetatable(fields :: any, PauseOverlay) :: PauseOverlay

	self.nodes = FusionTemplate(scope, gui, values, {
		OnToggle = function()
			self.Toggled:Fire()
		end,
		OnRestart = function()
			self.Restarted:Fire()
		end,
		OnLeave = function()
			self.Left:Fire()
		end,
		OnSettings = function()
			self.SettingsAsked:Fire()
		end,
	})

	return self
end

function PauseOverlay.setPaused(self: PauseOverlay, paused: boolean)
	local overlay = self.nodes.overlay

	if overlay == nil then
		return
	end

	local shown = Fusion.peek(self.values.OverlayShown)

	if paused and (not shown or self.closing) then
		self.closing = false
		self.closeToken += 1

		if self.gui ~= nil then
			UiKit.coverScreen(overlay, self.gui)
		end

		overlay.BackgroundTransparency = 1
		TweenService:Create(overlay, TweenInfo.new(FADE_SECONDS), {
			BackgroundTransparency = self.nodes.overlayRest,
		}):Play()

		local cardScale = self.nodes.cardScale

		if cardScale ~= nil then
			cardScale.Scale = POP_FROM_SCALE
			TweenService:Create(cardScale, TweenInfo.new(POP_SECONDS, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
				Scale = 1,
			}):Play()
		end
	end

	if paused then
		self.values.OverlayShown:set(true)
	elseif shown and not self.closing then
		self.Closed:Fire()
		self:_playClose(overlay)
	end
end

function PauseOverlay._playClose(self: PauseOverlay, overlay: GuiObject)
	self.closing = true
	self.closeToken += 1

	local token = self.closeToken

	for _, release in self.nodes.releaseHovers do
		release()
	end

	TweenService:Create(overlay, TweenInfo.new(CLOSE_SECONDS), { BackgroundTransparency = 1 }):Play()

	if self.nodes.cardScale ~= nil then
		TweenService:Create(self.nodes.cardScale, TweenInfo.new(CLOSE_SECONDS, Enum.EasingStyle.Back, Enum.EasingDirection.In), {
			Scale = CLOSE_TO_SCALE,
		}):Play()
	end

	TickClock.Delay(CLOSE_SECONDS, function()
		if self.closeToken == token then
			self.closing = false
			self.values.OverlayShown:set(false)
		end
	end)
end

function PauseOverlay.setRunActive(self: PauseOverlay, active: boolean)
	self.values.RunActive:set(active)
end

-- The authored HUD has its own pause button; this one only stands in without it.
function PauseOverlay.setButtonReplaced(self: PauseOverlay, replaced: boolean)
	self.values.ButtonReplaced:set(replaced)
end

-- The pause button and the resume button both toggle.
function PauseOverlay.bindToggle(self: PauseOverlay, callback: () -> ())
	self.Toggled:Connect(callback)
end

function PauseOverlay.bindRestart(self: PauseOverlay, callback: () -> ())
	self.Restarted:Connect(callback)
end

-- Only a place with somewhere to leave to binds this; the button stays hidden otherwise.
function PauseOverlay.bindLeave(self: PauseOverlay, callback: () -> ())
	self.values.LeaveShown:set(true)
	self.Left:Connect(callback)
end

function PauseOverlay.bindSettings(self: PauseOverlay, callback: () -> ())
	self.SettingsAsked:Connect(callback)
end

-- callback runs when the pause screen closes, so what it opened can close with it.
function PauseOverlay.bindClosed(self: PauseOverlay, callback: () -> ())
	self.Closed:Connect(callback)
end

function PauseOverlay.Destroy(self: PauseOverlay)
	self.closeToken += 1

	for _, signal in { self.Toggled, self.Restarted, self.Left, self.SettingsAsked, self.Closed } do
		signal:Destroy()
	end

	Fusion.doCleanup(self.scope)
end

return PauseOverlay
