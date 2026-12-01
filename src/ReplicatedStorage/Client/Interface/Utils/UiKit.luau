--!strict
local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Device = require(script.Parent.Device)
local UiSprites = require(script.Parent.UiSprites)

local UiKit = {}

export type ImageState = { image: string, offset: Vector2, size: Vector2 }

UiKit.FontFace = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold)

UiKit.Colors = {
	Panel = Color3.fromRGB(24, 25, 42),
	Surface = Color3.fromRGB(15, 18, 42),
	Deep = Color3.fromRGB(6, 7, 20),
	Track = Color3.fromRGB(36, 37, 61),
	Yellow = Color3.fromRGB(255, 226, 76),
	Cyan = Color3.fromRGB(83, 224, 255),
	Green = Color3.fromRGB(106, 255, 128),
	Pink = Color3.fromRGB(255, 132, 229),
	Red = Color3.fromRGB(255, 76, 91),
	Amber = Color3.fromRGB(255, 211, 92),
	Purple = Color3.fromRGB(190, 120, 255),
	Fever = Color3.fromRGB(255, 37, 172),
	White = Color3.fromRGB(255, 255, 255),
	Dim = Color3.fromRGB(148, 150, 170),
}

local POP_IN_FROM = 0.6
local POP_IN_SECONDS = 0.32
local POP_IN_STAGGER = 0.035
local POP_IN_LIMIT = 24


function UiKit.create(className: string, properties: { [string]: any }, parent: Instance?): any
	local instance: any = Instance.new(className)

	for key, value in properties do
		instance[key] = value
	end

	instance.Parent = parent

	return instance
end

function UiKit.label(parent: Instance, name: string, text: string, color: Color3, properties: { [string]: any }?): any
	local label = UiKit.create("TextLabel", {
		Name = name,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		TextColor3 = color,
		FontFace = UiKit.FontFace,
		TextScaled = true,
		Text = text,
	}, nil)

	if properties ~= nil then
		for key, value in properties do
			label[key] = value
		end
	end

	label.Parent = parent

	return label
end

function UiKit.button(parent: Instance, name: string, text: string, color: Color3, properties: { [string]: any }?): any
	local button = UiKit.create("TextButton", {
		Name = name,
		BackgroundTransparency = 0.18,
		BackgroundColor3 = UiKit.Colors.Surface,
		BorderSizePixel = 0,
		TextColor3 = color,
		FontFace = UiKit.FontFace,
		TextScaled = true,
		Text = text,
	}, nil)

	if properties ~= nil then
		for key, value in properties do
			button[key] = value
		end
	end

	button.Parent = parent

	return button
end

-- TextScaled sizes each label on its own, so a short row renders far bigger
-- than a long one beside it and a list looks broken. Cap the size to keep a
-- group even; the text still shrinks to fit when it is long.
function UiKit.capTextSize(instance: Instance, maxTextSize: number)
	UiKit.create("UITextSizeConstraint", { MaxTextSize = maxTextSize }, instance)
end

-- Key labels only help players who have a keyboard; touch and gamepad players
-- get buttons instead and never see a letter they cannot press.
function UiKit.keyHint(text: string): string
	return if UserInputService.KeyboardEnabled then text else ""
end

-- Wraps text in a RichText colour tag; the label must have RichText on.
function UiKit.tint(text: string, color: Color3): string
	return ('<font color="#%s">%s</font>'):format(color:ToHex(), text)
end

-- parent's child of that name and class; nil when either is missing.
function UiKit.child(parent: Instance?, name: string, className: string): any
	local found = if parent ~= nil then parent:FindFirstChild(name) else nil

	return if found ~= nil and found:IsA(className) then found else nil
end

-- An item's picture: its uploaded icon when it has one, drawn by an Art image
-- beside the glyph (authored, or made to match the glyph), else its placeholder glyph.
function UiKit.setIcon(glyph: TextLabel?, text: string?, icon: string?)
	local holder = if glyph ~= nil then glyph.Parent else nil

	if glyph == nil or holder == nil then
		return
	end

	local hasIcon = type(icon) == "string" and icon ~= ""
	-- Two glyphs can share a holder (a quest row has its icon and its reward), so each gets its own image.
	local artName = if glyph.Name == "Glyph" then "Art" else glyph.Name .. "Art"
	local art = UiKit.child(holder, artName, "ImageLabel")

	if art == nil and hasIcon then
		art = UiKit.create("ImageLabel", {
			Name = artName,
			BackgroundTransparency = 1,
			AnchorPoint = glyph.AnchorPoint,
			Position = glyph.Position,
			Size = glyph.Size,
			ZIndex = glyph.ZIndex,
			ScaleType = Enum.ScaleType.Fit,
		}, holder)
	end

	if art ~= nil then
		if hasIcon then
			UiKit.setImage(art, icon :: string)
		else
			art.Image = ""
		end

		art.Visible = hasIcon
	end

	glyph.Text = if hasIcon then "" else text or ""
end

function UiKit.imageState(target: ImageLabel | ImageButton): ImageState
	return { image = target.Image, offset = target.ImageRectOffset, size = target.ImageRectSize }
end

-- Draws a UiSprites name (Name_Tint for its grey copy), a saved ImageState, or a
-- plain asset id. Sprites share atlas pages, so the rect has to change with the id.
function UiKit.setImage(target: GuiObject, image: string | ImageState)
	if not (target:IsA("ImageLabel") or target:IsA("ImageButton")) then
		return
	end

	if type(image) == "table" then
		target.Image = image.image
		target.ImageRectOffset = image.offset
		target.ImageRectSize = image.size
		return
	end

	local base, tinted = image:match("^(.-)(_Tint)$")
	local sprite = UiSprites[base or image]

	if sprite == nil then
		target.Image = image
		target.ImageRectOffset = Vector2.zero
		target.ImageRectSize = Vector2.zero
		return
	end

	target.Image = if tinted ~= nil then sprite.Tint else sprite.Image
	target.ImageRectOffset = sprite.Offset
	target.ImageRectSize = sprite.Size
end

local function laidOutItems(root: Instance): { GuiObject }
	local items: { GuiObject } = {}

	for _, child in root:GetDescendants() do
		local parent = child.Parent

		if
			child:IsA("GuiObject")
			and child.Visible
			and parent ~= nil
			and (parent:FindFirstChildOfClass("UIGridLayout") ~= nil or parent:FindFirstChildOfClass("UIListLayout") ~= nil)
			and string.sub(child.Name, -8) ~= "Template"
			and child.AbsoluteSize.X > 0
		then
			table.insert(items, child)
		end
	end

	table.sort(items, function(a, b)
		local pa, pb = a.AbsolutePosition, b.AbsolutePosition

		return if math.abs(pa.Y - pb.Y) > 4 then pa.Y < pb.Y else pa.X < pb.X
	end)

	return items
end

-- The song picker's entrance for any window: the cards and rows in its lists spring in
-- one after another. Drives the same Pop scale the hover uses, ending at rest.
function UiKit.popIn(root: Instance)
	if GuiService.ReducedMotionEnabled then
		return
	end

	for index, item in laidOutItems(root) do
		if index > POP_IN_LIMIT then
			break
		end

		local scale = UiKit.scaleOf(item, "Pop")

		if item:FindFirstChildOfClass("UIScale") ~= scale then
			continue
		end

		scale.Scale = POP_IN_FROM
		TweenService:Create(
			scale,
			TweenInfo.new(POP_IN_SECONDS, Enum.EasingStyle.Back, Enum.EasingDirection.Out, 0, false, (index - 1) * POP_IN_STAGGER),
			{ Scale = 1 }
		):Play()
	end
end

function UiKit.scaleOf(gui: Instance, name: string?): UIScale
	local existing = if name ~= nil then gui:FindFirstChild(name) else gui:FindFirstChildOfClass("UIScale")

	if existing ~= nil and existing:IsA("UIScale") then
		return existing
	end

	return UiKit.create("UIScale", if name ~= nil then { Name = name } else {}, gui)
end

-- A named descendant of the authored root, or nil with a warning naming what is
-- missing. A missing root has already been reported, so it stays quiet.
function UiKit.authored(root: Instance?, path: string, className: string): any
	if root == nil then
		return nil
	end

	local node: Instance? = root

	for _, name in string.split(path, ".") do
		node = if node ~= nil then node:FindFirstChild(name) else nil
	end

	if node == nil or not node:IsA(className) then
		warn(("[DanceDanceStep] %s has no %s %s"):format(root:GetFullName(), className, path))
		return nil
	end

	return node
end

-- Stretches a frame from a ScreenGui's top-left corner over the whole screen,
-- under Roblox's top bar and any notch, which the gui's safe insets keep out.
function UiKit.coverScreen(frame: GuiObject, gui: ScreenGui)
	local missing = Device.viewportSize() - gui.AbsoluteSize
	local top = math.clamp(GuiService:GetGuiInset().Y, 0, math.max(missing.Y, 0))
	frame.Position = UDim2.fromOffset(-missing.X / 2, -top)
	frame.Size = UDim2.new(1, missing.X, 1, missing.Y)
end

-- A slice that spans the art's full height stretches only its middle; its ends
-- keep the art's shape only while SliceScale follows the drawn height.
function UiKit.fitSliceToHeight(gui: GuiObject)
	if not gui:IsA("ImageLabel") then
		return
	end

	local image = gui :: ImageLabel
	local artHeight = image.SliceCenter.Max.Y

	if image.ScaleType ~= Enum.ScaleType.Slice or image.SliceCenter.Min.Y ~= 0 or artHeight <= 0 then
		return
	end

	local function fit()
		image.SliceScale = image.AbsoluteSize.Y / artHeight
	end

	image:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
end

return UiKit
