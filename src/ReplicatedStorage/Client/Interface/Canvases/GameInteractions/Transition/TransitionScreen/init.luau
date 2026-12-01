--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local TickClock = require(Shared.Utility.TickClock)
local FusionTemplate = require(script.FusionTemplate)
local Values = require(script.Values)

local COVER_SECONDS = 0.22
local REVEAL_SECONDS = 0.4
local CAPTION_POP_FROM = 0.85
local FLOOR_STEP_SECONDS = 0.3

type Fields = {
	scope: Fusion.Scope<typeof(Fusion)>,
	values: Values.Values,
	nodes: FusionTemplate.Nodes,
	floorClock: any?,
	token: number,
}

-- The cover for the trip between the island and the stage: it fades in, the world is
-- swapped underneath it, and it fades out once the player has arrived, so the lighting
-- and camera never cut in front of them.
local TransitionScreen = {}
TransitionScreen.__index = TransitionScreen

export type TransitionScreen = typeof(setmetatable({} :: Fields, TransitionScreen))

function TransitionScreen.new(gui: ScreenGui?): TransitionScreen
	local scope = Fusion.scoped(Fusion)
	local values = Values.new(scope)
	local fields: Fields = {
		scope = scope,
		values = values,
		nodes = FusionTemplate(scope, gui, values),
		floorClock = nil,
		token = 0,
	}

	return setmetatable(fields, TransitionScreen)
end

-- Fades the cover in and calls onCovered once nothing behind it shows. With no
-- authored cover, onCovered runs straight away.
function TransitionScreen.cover(self: TransitionScreen, text: string, onCovered: () -> ())
	local cover = self.nodes.cover

	self.token += 1

	local token = self.token

	if cover == nil then
		task.spawn(onCovered)
		return
	end

	self.values.Caption:set(text)

	if not Fusion.peek(self.values.Shown) then
		cover.GroupTransparency = 1
		self.values.Shown:set(true)
		self:_lightFloor()
	end

	local captionScale = self.nodes.captionScale

	if captionScale ~= nil then
		captionScale.Scale = CAPTION_POP_FROM
		TweenService:Create(captionScale, TweenInfo.new(COVER_SECONDS * 2, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	end

	local fade = TweenService:Create(cover, TweenInfo.new(COVER_SECONDS, Enum.EasingStyle.Quad), { GroupTransparency = 0 })

	fade.Completed:Connect(function()
		if self.token == token then
			onCovered()
		end
	end)
	fade:Play()
end

function TransitionScreen.reveal(self: TransitionScreen)
	local cover = self.nodes.cover

	if cover == nil or not Fusion.peek(self.values.Shown) then
		return
	end

	self.token += 1

	local token = self.token
	local fade = TweenService:Create(cover, TweenInfo.new(REVEAL_SECONDS, Enum.EasingStyle.Quad), { GroupTransparency = 1 })

	fade.Completed:Connect(function()
		if self.token == token then
			self.values.Shown:set(false)
			self:_darkenFloor()
		end
	end)
	fade:Play()
end

function TransitionScreen._lightFloor(self: TransitionScreen)
	local count = self.nodes.tileCount

	if count == 0 or self.floorClock ~= nil then
		return
	end

	self.values.LitTile:set(math.random(count))
	self.floorClock = TickClock.Every(FLOOR_STEP_SECONDS, function()
		self.values.LitTile:set(math.random(count))
	end)
end

function TransitionScreen._darkenFloor(self: TransitionScreen)
	if self.floorClock ~= nil then
		TickClock.Cancel(self.floorClock)
		self.floorClock = nil
	end

	self.values.LitTile:set(0)
end

function TransitionScreen.Destroy(self: TransitionScreen)
	self:_darkenFloor()
	Fusion.doCleanup(self.scope)
end

return TransitionScreen
