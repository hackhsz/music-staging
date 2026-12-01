--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local FusionTemplate = require(script.FusionTemplate)
local Values = require(script.Values)
local TweenSlots = require(Client.Interface.Utils.TweenSlots)
local VisibleCullState = require(Client.Interface.Utils.VisibleCullState)

local peek = Fusion.peek

local POP_SCALE = 1.22
local POP_SECONDS = 0.25
local SHAKE_PIXELS = 4
local FLOOR_BOB_SCALE = 1.08
local FLOOR_BOB_SECONDS = 0.45
local SPIN_SECONDS = 1.2
local GRADIENT_REST = 90

export type SlotState = Values.SlotState
export type State = Values.State

type Scope = Fusion.Scope<typeof(Fusion)>

type Fields = {
	scope: Scope,
	values: Values.Values,
	views: { [string]: FusionTemplate.View },
	onScreen: { [string]: any },
	tweens: TweenSlots.TweenSlots,
}

-- The four abilities of a run on the slot cards authored in the place: PadHud's Desktop and
-- PhoneLandscape layouts and the Derail HUD each carry an Abilities frame. Abilities fire from the
-- floor, so the cards only show what each is doing.
local AbilityBar = {}
AbilityBar.__index = AbilityBar

export type AbilityBar = typeof(setmetatable({} :: Fields, AbilityBar))

-- frames maps a layout name to its authored Abilities frame.
function AbilityBar.new(frames: { [string]: GuiObject }): AbilityBar
	local scope = Fusion.scoped(Fusion)
	local values = Values.new(scope)
	local fields: Fields = {
		scope = scope,
		values = values,
		views = {},
		onScreen = {},
		tweens = TweenSlots.new(),
	}
	local self = setmetatable(fields, AbilityBar)

	for name, frame in frames do
		local view = FusionTemplate.View(scope, name, frame, values)

		if view ~= nil then
			local onScreen = VisibleCullState.new(frame)

			self.views[name] = view
			self.onScreen[name] = onScreen
			table.insert(scope, onScreen)
		end
	end

	for index, card in values.Cards do
		local onFloor = scope:Computed(function(use)
			local current = use(card)

			return current ~= nil and current.onFloor
		end)
		local running = scope:Computed(function(use)
			local current = use(card)

			return current ~= nil and current.running
		end)

		scope:Observer(onFloor):onChange(function()
			self:_bob(index, peek(onFloor))
		end)
		scope:Observer(running):onChange(function()
			self:_spin(index, peek(running))
		end)
	end

	return self
end

-- On the floor the card bobs until the player steps on it.
function AbilityBar._bob(self: AbilityBar, index: number, onFloor: boolean)
	for _, view in self.views do
		local scale = view.slots[index].scale

		if onFloor then
			self.tweens:play(
				scale,
				TweenInfo.new(FLOOR_BOB_SECONDS, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
				{ Scale = FLOOR_BOB_SCALE }
			)
		else
			self.tweens:stop(scale)
			scale.Scale = 1
		end
	end
end

-- A running ability's card turns its gradient.
function AbilityBar._spin(self: AbilityBar, index: number, running: boolean)
	for _, view in self.views do
		local gradient = view.slots[index].gradient

		if gradient == nil then
			continue
		elseif running then
			gradient.Rotation = 0
			self.tweens:play(
				gradient,
				TweenInfo.new(SPIN_SECONDS, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1),
				{ Rotation = 360 }
			)
		else
			self.tweens:stop(gradient)
			gradient.Rotation = GRADIENT_REST
		end
	end
end

-- Which layout's cards draw: "Desktop" or "PhoneLandscape" on the pad, "Highway" otherwise.
function AbilityBar.setView(self: AbilityBar, name: string)
	if self.views[name] ~= nil then
		self.values.Active:set(name)
	end
end

function AbilityBar.setVisible(self: AbilityBar, visible: boolean)
	self.values.Shown:set(visible)
end

function AbilityBar.isVisible(self: AbilityBar): boolean
	return peek(self.values.Shown)
end

-- The corner the cards take at the bottom right of a screen at origin, size
-- big, for the pad shot to keep the floor clear of them; zero while hidden.
function AbilityBar.reach(self: AbilityBar, origin: Vector2, size: Vector2): Vector2
	local active = peek(self.values.Active)
	local onScreen = if peek(self.values.Shown) and active ~= nil then self.onScreen[active] else nil
	local rect = if onScreen ~= nil then onScreen:GetRect() else nil

	return if rect ~= nil then origin + size - rect.Position else Vector2.zero
end

function AbilityBar.setLoadout(self: AbilityBar, loadout: { string })
	self.values.Loadout:set(table.clone(loadout))
end

function AbilityBar.setState(self: AbilityBar, state: State)
	self.values.State:set(state)
end

-- The server took it: the card swells and settles.
function AbilityBar.flashUsed(self: AbilityBar, slotIndex: number)
	for name, view in self.views do
		local slot = view.slots[slotIndex]

		if slot ~= nil then
			local settle = TweenInfo.new(POP_SECONDS, Enum.EasingStyle.Back)

			slot.scale.Scale = POP_SCALE
			self.tweens:play(slot.scale, settle, { Scale = 1 }, "pop" .. name .. slotIndex)
		end
	end
end

-- The server said no: a short shake of the glyph.
function AbilityBar.flashRefused(self: AbilityBar, slotIndex: number)
	for name, view in self.views do
		local slot = view.slots[slotIndex]

		if slot == nil then
			continue
		end

		local glyph, home = slot.glyph, slot.glyphHome
		local shake = TweenInfo.new(0.05, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 3, true)
		local far = { Position = home - UDim2.fromOffset(SHAKE_PIXELS, 0) }

		glyph.Position = home + UDim2.fromOffset(SHAKE_PIXELS, 0)
		self.tweens:play(glyph, shake, far, "shake" .. name .. slotIndex).Completed:Once(function()
			glyph.Position = home
		end)
	end
end

function AbilityBar.Destroy(self: AbilityBar)
	self.tweens:cancelAll()
	Fusion.doCleanup(self.scope)
end

return AbilityBar
