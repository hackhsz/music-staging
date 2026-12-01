--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local FusionTemplate = require(script.FusionTemplate)
local Values = require(script.Values)

local POP_SCALE = 1.1
local POP_SECONDS = 0.22
local FADE_SECONDS = 0.25
local COUNT_POP_SCALE = 1.6

type Fields = {
	scope: Fusion.Scope<typeof(Fusion)>,
	values: Values.Values,
	nodes: FusionTemplate.Nodes,
	shown: boolean,
}

-- The call-out for a floor event: a big title such as FLOOR IS LAVA!, what to do, and the
-- 3-2-1 before it starts. The game sets only its height on screen, so it lands in the grade
-- line's strip.
local EventBanner = {}
EventBanner.__index = EventBanner

export type EventBanner = typeof(setmetatable({} :: Fields, EventBanner))

local function pop(scale: UIScale?, from: number)
	if scale == nil then
		return
	end

	scale.Scale = from
	TweenService:Create(scale, TweenInfo.new(POP_SECONDS, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Scale = 1,
	}):Play()
end

function EventBanner.new(gui: ScreenGui?): EventBanner
	local scope = Fusion.scoped(Fusion)
	local values = Values.new(scope)
	local fields: Fields = {
		scope = scope,
		values = values,
		nodes = FusionTemplate(scope, gui, values),
		shown = false,
	}

	return setmetatable(fields, EventBanner)
end

-- top and height place the strip, in pixels from the top of the HUD.
function EventBanner.applyLayout(self: EventBanner, top: number?, height: number?)
	self.values.Top:set(top)
	self.values.Height:set(height)
end

function EventBanner.show(self: EventBanner, title: string, detail: string?, color: Color3)
	local nodes = self.nodes
	local frame = nodes.frame

	if frame == nil then
		return
	end

	self.values.Title:set(title)
	self.values.Color:set(color)
	self.values.Detail:set(detail or "")
	self.values.Shown:set(true)
	self.shown = true
	frame.BackgroundTransparency = 1

	local info = TweenInfo.new(POP_SECONDS)
	TweenService:Create(frame, info, { BackgroundTransparency = nodes.frameRest }):Play()

	if nodes.stroke ~= nil then
		nodes.stroke.Transparency = 1
		TweenService:Create(nodes.stroke, info, { Transparency = nodes.strokeRest }):Play()
	end

	pop(nodes.scale, POP_SCALE)

	for _, label in nodes.labels do
		label.TextTransparency = 0
	end
end

function EventBanner.setCount(self: EventBanner, text: string?)
	self.values.Count:set(text or "")

	if text ~= nil then
		pop(self.nodes.countScale, COUNT_POP_SCALE)
	end
end

function EventBanner.hide(self: EventBanner)
	local nodes = self.nodes
	local frame = nodes.frame

	if not self.shown or frame == nil then
		return
	end

	self.shown = false

	local info = TweenInfo.new(FADE_SECONDS)
	local fade = TweenService:Create(frame, info, { BackgroundTransparency = 1 })

	if nodes.stroke ~= nil then
		TweenService:Create(nodes.stroke, info, { Transparency = 1 }):Play()
	end

	for _, label in nodes.labels do
		TweenService:Create(label, info, { TextTransparency = 1 }):Play()
	end

	fade.Completed:Connect(function(state: Enum.PlaybackState)
		if state == Enum.PlaybackState.Completed and not self.shown then
			self.values.Shown:set(false)
			self.values.Count:set("")
		end
	end)
	fade:Play()
end

function EventBanner.Destroy(self: EventBanner)
	Fusion.doCleanup(self.scope)
end

return EventBanner
