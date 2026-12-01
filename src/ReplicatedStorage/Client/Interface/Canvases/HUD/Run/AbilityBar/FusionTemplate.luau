--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local AbilityCatalog = require(Shared.Catalogs.AbilityCatalog)
local Values = require(script.Parent.Values)
local Bind = require(Client.Interface.Utils.Bind)
local UiKit = require(Client.Interface.Utils.UiKit)

local Colors = UiKit.Colors
local child = UiKit.child
local peek = Fusion.peek

local LOCKED_TRANSPARENCY = 0.5
local ON_FLOOR_TEXT = "ON FLOOR!"

type Scope = Fusion.Scope<typeof(Fusion)>
type Card = Values.Card

-- A card's moving parts, which the bar animates.
export type Slot = {
	frame: GuiObject,
	glyph: TextLabel,
	glyphHome: UDim2,
	scale: UIScale,
	gradient: UIGradient?,
}

export type View = { frame: GuiObject, slots: { Slot } }

local FusionTemplate = {}

-- The Icon is a placeholder, so without an authored Glyph one is drawn over it.
local function makeGlyph(scope: Scope, frame: GuiObject, icon: ImageLabel?): TextLabel
	local glyph = UiKit.label(icon or frame, "Glyph", "", Colors.White, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(if icon ~= nil then 1.3 else 0.5, if icon ~= nil then 1 else 0.4),
		ZIndex = frame.ZIndex + 3,
	})

	UiKit.create("UIStroke", {
		Thickness = 2,
		StrokeSizingMode = Enum.StrokeSizingMode.FixedSize,
		BorderStrokePosition = Enum.BorderStrokePosition.Outer,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
		LineJoinMode = Enum.LineJoinMode.Round,
		BorderOffset = UDim.new(0, 0),
		Color = Colors.Deep,
		Transparency = 0,
		ZIndex = 1,
		Enabled = true,
	}, glyph)
	table.insert(scope, glyph)

	return glyph
end

local function timerOf(card: Card): (string, Color3)
	if card.running then
		return ("%ds"):format(math.ceil(card.secondsLeft)), card.ability.color
	elseif card.onFloor then
		return ON_FLOOR_TEXT, Colors.Pink
	elseif card.cooling then
		return ("%ds"):format(math.ceil(card.readyIn)), Colors.Dim
	end

	return ("%d%%"):format(math.floor(card.share * 100)), Colors.White
end

-- One card: the slot's ability (glyph, name and charge colour) from the loadout, then what it is
-- doing from the state: charging with a bar, counting down, running, or waiting on the floor.
local function bindSlot(scope: Scope, frame: GuiObject, index: number, values: Values.Values): Slot
	local icon = child(frame, "Icon", "ImageLabel")
	-- An authored Glyph keeps its own font and outline.
	local glyph: TextLabel = child(icon or frame, "Glyph", "TextLabel") or makeGlyph(scope, frame, icon)
	local charge = child(frame, "Charge", "GuiObject")
	local fill = if charge ~= nil then child(charge, "Fill", "GuiObject") else nil
	local timer = child(frame, "Timer", "TextLabel")
	local card = values.Cards[index]
	local ability = scope:Computed(function(use): AbilityCatalog.Ability?
		local loadout = use(values.Loadout)

		return if loadout ~= nil then Values.abilityOf(loadout, index) else nil
	end)
	local slotted = scope:Computed(function(use)
		return use(values.Loadout) ~= nil
	end)
	local onCard = Bind.under(scope, frame, card)

	Bind.props(scope, icon, { ImageTransparency = 1 })
	scope:Observer(ability):onBind(function()
		local current = peek(ability)

		if current ~= nil then
			UiKit.setIcon(glyph, current.glyph, current.icon)
		elseif peek(slotted) then
			UiKit.setIcon(glyph, "", nil)
		end
	end)
	Bind.authored(scope, glyph, "TextColor3", scope:Computed(function(use)
		local current = use(ability)

		return if current ~= nil then current.color elseif use(slotted) then Colors.Dim else nil
	end))
	Bind.text(scope, child(frame, "Title", "TextLabel"), scope:Computed(function(use)
		local current = use(ability)

		return if current ~= nil then string.upper(current.name) elseif use(slotted) then "" else nil
	end))
	Bind.authored(scope, fill, "BackgroundColor3", scope:Computed(function(use)
		local current = use(ability)

		return if current ~= nil then current.color else nil
	end))
	Bind.authored(scope, glyph, "TextTransparency", onCard.from(function(current: Card)
		return if current.onFloor or current.running then 0 else LOCKED_TRANSPARENCY
	end))
	Bind.authored(scope, charge, "Visible", onCard.from(function(current: Card)
		return current.charging
	end))
	Bind.authored(scope, fill, "Size", onCard.from(function(current: Card)
		return UDim2.fromScale(current.share, 1)
	end))
	-- With a charge bar the timer only speaks up for a countdown or the floor.
	Bind.authored(scope, timer, "Visible", onCard.from(function(current: Card)
		return not current.charging or charge == nil
	end))
	Bind.text(scope, timer, onCard.from(function(current: Card)
		return (timerOf(current))
	end))
	Bind.authored(scope, timer, "TextColor3", onCard.from(function(current: Card)
		local _, color = timerOf(current)

		return color
	end))

	return {
		frame = frame,
		glyph = glyph,
		glyphHome = glyph.Position,
		scale = UiKit.scaleOf(frame),
		gradient = child(frame, "UIGradient", "UIGradient"),
	}
end

-- One layout's Abilities frame of Slot1-4 (Icon, Badge, Title, Timer, an optional Charge with a
-- Fill), shown while the bar is up on that layout. A frame missing a slot is not drawn at all.
function FusionTemplate.View(scope: Scope, name: string, frame: GuiObject, values: Values.Values): View?
	local frames: { GuiObject } = {}

	for index = 1, AbilityCatalog.Slots do
		local slot = frame:FindFirstChild("Slot" .. index)

		if slot == nil or not slot:IsA("GuiObject") then
			local missing = ("%s has no Slot%d"):format(frame:GetFullName(), index)

			warn("[DanceDanceStep] " .. missing .. "; its ability bar will not draw")
			return nil
		end

		table.insert(frames, slot)
	end

	local slots: { Slot } = {}

	for index, slot in frames do
		table.insert(slots, bindSlot(scope, slot, index, values))
	end

	Bind.props(scope, frame, {
		Visible = scope:Computed(function(use)
			return use(values.Shown) and use(values.Active) == name
		end),
	})

	return { frame = frame, slots = slots }
end

return FusionTemplate
