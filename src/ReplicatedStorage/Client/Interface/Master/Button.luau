--!strict
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Client = ReplicatedStorage:WaitForChild("Client")
local UiKit = require(Client.Interface.Utils.UiKit)
local UiSound = require(Client.Interface.Utils.UiSound)

local BUTTON_HOVER_SCALE = 1.06
local BUTTON_HOVER_TILT = 0
local BUTTON_PRESS_SCALE = 0.92
local BUTTON_HOVER_SECONDS = 0.14
-- A button with this Color3 attribute tints its labels while hovered (the sticker tiles' pink).
local HOVER_ACCENT_ATTRIBUTE = "HoverAccent"
local BUTTON_PRESS_SECONDS = 0.06
local DISABLED_TRANSPARENCY = 0.45
local LIT_TAG = "Primary"
local LIT_FILL = ColorSequence.new(Color3.fromRGB(255, 95, 225), Color3.fromRGB(185, 70, 255))
local RESTING_FILL = ColorSequence.new(Color3.fromRGB(70, 30, 130), Color3.fromRGB(40, 14, 85))
local LIT_STROKE = Color3.fromRGB(255, 199, 242)
local RESTING_STROKE = Color3.fromRGB(210, 160, 255)
-- Sweeping the pointer along a row of buttons ticks, but never as a buzz.
local HOVER_SOUND_GAP_SECONDS = 0.05

local Button = {}

local lastHoverSound = 0

-- Lights a picked tab or a ready button. The style sheet follows the tag, but the
-- imported NeonFill and NeonStroke are set on the instance, so they are recoloured here.
function Button.setLit(button: GuiObject, lit: boolean)
	if lit then
		CollectionService:AddTag(button, LIT_TAG)
	else
		CollectionService:RemoveTag(button, LIT_TAG)
	end

	local fill = button:FindFirstChild("NeonFill")
	local stroke = button:FindFirstChild("NeonStroke")

	if fill ~= nil and fill:IsA("UIGradient") and fill.Enabled then
		fill.Color = if lit then LIT_FILL else RESTING_FILL
	end

	if stroke ~= nil and stroke:IsA("UIStroke") and stroke.Enabled then
		stroke.Color = if lit then LIT_STROKE else RESTING_STROKE
	end

	local skin = button:FindFirstChild("Skin")
	local litImage = button:GetAttribute("LitImage")
	local restingImage = button:GetAttribute("RestingImage")

	if skin ~= nil and skin:IsA("ImageLabel") and typeof(litImage) == "string" and typeof(restingImage) == "string" then
		skin.Image = if lit then litImage else restingImage
	end
end

-- A button authored with a DisabledImage attribute swaps to that art while it is off;
-- without one it is dimmed instead.
function Button.setEnabled(button: ImageButton, enabled: boolean)
	local disabled = button:GetAttribute("DisabledImage")

	if typeof(disabled) ~= "string" then
		button.ImageTransparency = if enabled then 0 else DISABLED_TRANSPARENCY
		return
	end

	if button:GetAttribute("IdleImage") == nil then
		button:SetAttribute("IdleImage", button.Image)
	end

	button.Image = if enabled then button:GetAttribute("IdleImage") :: string else disabled
	button.Active = enabled
	button.AutoButtonColor = enabled
end

-- A tick under the pointer and a click on press. A tap fires both, so touch
-- only gets the click.
function Button.bindSounds(button: GuiButton)
	button.MouseEnter:Connect(function()
		local now = os.clock()

		if UserInputService.MouseEnabled and now - lastHoverSound >= HOVER_SOUND_GAP_SECONDS then
			lastHoverSound = now
			UiSound.play("uiHover")
		end
	end)
	button.MouseButton1Down:Connect(function()
		UiSound.play("uiClick")
	end)
end

-- Grows and tilts a button under the pointer and dips it on press. It drives the
-- button's Pop scale, which a GuiObject can only have one of, so a screen that
-- also animates Pop gets onHover to step aside while the pointer is on it.
function Button.bindHover(button: GuiButton, onHover: ((boolean) -> ())?): () -> ()
	local authoredScale = button:FindFirstChildOfClass("UIScale")

	-- A designer's own UIScale already animates this button, and a GuiObject
	-- honours only one, so a Pop scale here would be ignored or fight it.
	if authoredScale ~= nil and authoredScale.Name ~= "Pop" then
		Button.bindSounds(button)

		return function() end
	end

	local scale = UiKit.scaleOf(button, "Pop")
	local restTilt = button.Rotation
	local hovered = false
	local accent = button:GetAttribute(HOVER_ACCENT_ATTRIBUTE)
	local labels: { [TextLabel]: Color3 } = {}

	if typeof(accent) == "Color3" then
		for _, child in button:GetChildren() do
			if child:IsA("TextLabel") then
				labels[child] = child.TextColor3
			end
		end
	end

	Button.bindSounds(button)

	local function scaleTo(goal: number, seconds: number)
		TweenService:Create(scale, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Scale = goal,
		}):Play()
	end

	local function setHovered(active: boolean)
		hovered = active
		scaleTo(if active then BUTTON_HOVER_SCALE else 1, BUTTON_HOVER_SECONDS)
		TweenService:Create(button, TweenInfo.new(BUTTON_HOVER_SECONDS, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Rotation = if active then restTilt + BUTTON_HOVER_TILT else restTilt,
		}):Play()

		for label, rest in labels do
			TweenService:Create(label, TweenInfo.new(BUTTON_HOVER_SECONDS), {
				TextColor3 = if active then accent :: Color3 else rest,
			}):Play()
		end

		if onHover ~= nil then
			onHover(active)
		end
	end

	button.MouseEnter:Connect(function()
		setHovered(true)
	end)
	button.MouseLeave:Connect(function()
		setHovered(false)
	end)
	button.MouseButton1Down:Connect(function()
		scaleTo(BUTTON_PRESS_SCALE, BUTTON_PRESS_SECONDS)
	end)
	button.MouseButton1Up:Connect(function()
		scaleTo(if hovered then BUTTON_HOVER_SCALE else 1, BUTTON_HOVER_SECONDS)
	end)

	-- Touch never sends MouseLeave, so a closing screen calls this to let go.
	return function()
		if hovered then
			setHovered(false)
		end
	end
end

return Button
