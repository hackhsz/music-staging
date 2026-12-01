--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Moods = require(script.Parent.Moods)
local Values = require(script.Parent.Values)
local Bind = require(Client.Interface.Utils.Bind)
local UiKit = require(Client.Interface.Utils.UiKit)

local Colors = UiKit.Colors
local child = UiKit.child

local CARD_NAME = "RivalCard"
local CAMERA_FOV = 26
local LOSING_TINT = Color3.fromRGB(150, 150, 165)
local BUBBLE_TEXT: { [string]: Color3 } = { Light = Color3.new(0, 0, 0), Dark = Color3.new(1, 1, 1) }
local BUBBLE_STYLES: { Moods.BubbleStyle } = { "Light", "Dark" }

type Scope = Fusion.Scope<typeof(Fusion)>

-- The card's parts the portrait moves and fills.
export type Card = {
	layout: GuiObject,
	root: GuiObject,
	scale: UIScale,
	avatar: ViewportFrame,
	world: WorldModel,
	camera: Camera,
	headshot: ImageLabel,
	bubble: GuiObject,
	bubbleScale: UIScale,
}

local FusionTemplate = {}

-- One layout's RivalCard: hidden without a rival, the rival's name in their colour, and the mood's
-- ring colour, word bubble and tint. A card missing a required part warns and is not drawn.
function FusionTemplate.Card(scope: Scope, layout: GuiObject, values: Values.Values): Card?
	local root = child(layout, CARD_NAME, "GuiObject")
	local back = child(root, "Back", "GuiObject")
	local avatar = child(root, "Avatar", "ViewportFrame")
	local bubble = child(root, "Bubble", "GuiObject")
	local headshot = child(root, "Headshot", "ImageLabel")
	local name = child(root, "RivalName", "TextLabel")
	local bubbleText = child(bubble, "Text", "TextLabel")
	local ring = if back ~= nil then back:FindFirstChildOfClass("UIStroke") else nil

	if avatar == nil or ring == nil or headshot == nil or name == nil or bubbleText == nil then
		warn(("[DanceDanceStep] PadHud.%s has no complete %s; the rival will not show"):format(layout.Name, CARD_NAME))
		return nil
	end

	local style = scope:Computed(function(use): Moods.MoodStyle?
		local mood = use(values.Mood)

		return if mood ~= nil then Moods.Styles[mood] else nil
	end)
	local mood = Bind.under(scope, root, style)
	local ringColor = scope:Computed(function(use): Color3?
		local current = use(style)

		return if current ~= nil then current.ring or use(values.Color) else nil
	end)
	local camera = UiKit.create("Camera", { FieldOfView = CAMERA_FOV }, avatar)

	table.insert(scope, camera)
	avatar.CurrentCamera = camera
	Bind.props(scope, root, {
		Visible = scope:Computed(function(use)
			return use(values.Rival) ~= nil
		end),
	})
	Bind.props(scope, name, {
		Text = scope:Computed(function(use)
			local rival = use(values.Rival)

			return string.upper(if rival ~= nil then rival.name else "")
		end),
		TextColor3 = values.Color,
	})
	Bind.authored(scope, ring, "Color", ringColor)
	Bind.authored(scope, child(root, "Art", "ImageLabel"), "ImageColor3", ringColor)
	Bind.authored(scope, bubble, "Visible", mood.from(function(current: Moods.MoodStyle)
		return current.word ~= nil
	end))
	Bind.authored(scope, bubble, "BackgroundColor3", ringColor)
	Bind.text(scope, bubbleText, mood.from(function(current: Moods.MoodStyle)
		return current.word or ""
	end))
	Bind.authored(scope, avatar, "ImageColor3", scope:Computed(function(use): Color3?
		local current = use(values.Mood)

		return if current == nil then nil elseif current == "worried" then LOSING_TINT else Colors.White
	end))

	-- Optional art inside the bubble, one image per style; without it the bubble keeps its plain fill.
	local boxes: { [string]: GuiObject } = {}

	for _, boxStyle in BUBBLE_STYLES do
		local box = child(bubble, boxStyle, "GuiObject")

		if box ~= nil then
			boxes[boxStyle] = box
		end
	end

	local boxStyle = mood.from(function(current: Moods.MoodStyle)
		return if current.box ~= nil and boxes[current.box] ~= nil then current.box else nil
	end)

	for boxName, box in boxes do
		Bind.authored(scope, box, "Visible", scope:Computed(function(use)
			local shown = use(boxStyle)

			return if shown ~= nil then shown == boxName else nil
		end))
	end

	Bind.authored(scope, bubbleText, "TextColor3", scope:Computed(function(use)
		local shown = use(boxStyle)

		return if shown ~= nil then BUBBLE_TEXT[shown] else nil
	end))

	return {
		layout = layout,
		root = root,
		scale = UiKit.scaleOf(root),
		avatar = avatar,
		world = avatar:FindFirstChildOfClass("WorldModel") or UiKit.create("WorldModel", {}, avatar),
		camera = camera,
		headshot = headshot,
		bubble = bubble,
		bubbleScale = UiKit.scaleOf(bubble),
	}
end

return FusionTemplate
