--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local TickClock = require(Shared.Utility.TickClock)
local FusionTemplate = require(script.FusionTemplate)
local Values = require(script.Values)

local TOAST_SLIDE_SECONDS = 0.25
local TOAST_HOLD_SECONDS = 2.5
local TOAST_AWAY = UDim2.fromScale(0, -0.2)

type Fields = {
	scope: Fusion.Scope<typeof(Fusion)>,
	values: Values.Values,
	nodes: FusionTemplate.Nodes,
	toastHome: UDim2,
	finish: (() -> ())?,
	token: number,
}

-- The Toast that drops from the top edge when a run earns something. Drawing only;
-- ProgressController decides what shows and in what order.
local ProgressPopups = {}
ProgressPopups.__index = ProgressPopups

export type ProgressPopups = typeof(setmetatable({} :: Fields, ProgressPopups))

local function slide(instance: Instance, goal: UDim2)
	TweenService:Create(instance, TweenInfo.new(TOAST_SLIDE_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = goal,
	}):Play()
end

function ProgressPopups.new(gui: ScreenGui?): ProgressPopups
	local scope = Fusion.scoped(Fusion)
	local values = Values.new(scope)
	local nodes = FusionTemplate(scope, gui, values)
	local fields: Fields = {
		scope = scope,
		values = values,
		nodes = nodes,
		toastHome = if nodes.toast ~= nil then nodes.toast.Position else UDim2.new(),
		finish = nil,
		token = 0,
	}

	return setmetatable(fields, ProgressPopups)
end

function ProgressPopups._finish(self: ProgressPopups)
	local finish = self.finish

	self.finish = nil
	self.token += 1
	self.values.Shown:set(false)

	if finish ~= nil then
		finish()
	end
end

-- Whatever is up goes at once; its callback still runs so the queue can end.
function ProgressPopups.clear(self: ProgressPopups)
	self:_finish()
end

function ProgressPopups.showToast(self: ProgressPopups, title: string, detail: string, onDone: () -> ())
	local toast = self.nodes.toast

	if toast == nil then
		onDone()
		return
	end

	self.finish = onDone
	self.token += 1

	local token = self.token

	self.values.Title:set(title)
	self.values.Detail:set(detail)
	toast.Position = self.toastHome + TOAST_AWAY
	self.values.Shown:set(true)
	slide(toast, self.toastHome)

	TickClock.Delay(TOAST_SLIDE_SECONDS + TOAST_HOLD_SECONDS, function()
		if self.token ~= token then
			return
		end

		slide(toast, self.toastHome + TOAST_AWAY)
		TickClock.Delay(TOAST_SLIDE_SECONDS, function()
			if self.token == token then
				self:_finish()
			end
		end)
	end)
end

function ProgressPopups.Destroy(self: ProgressPopups)
	self.token += 1
	Fusion.doCleanup(self.scope)
end

return ProgressPopups
