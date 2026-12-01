--!strict
-- When a window under Menu.Root.Holder (other than the Rail) becomes visible it pops in
-- (UIScale 0.8 to 1), light streaks burst out of its edges, a few notes fly out
-- spinning and a chime plays. Again for every open window when the Menu is enabled.
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local STREAK = "rbxassetid://87804698868502"
local NOTES = {
	"rbxassetid://108918428558299",
	"rbxassetid://81324196387428",
	"rbxassetid://73858630748845",
	"rbxassetid://111698679526362",
}
local SOUND_ID = "rbxassetid://9125635285"
local STREAKS = 14
local FLY_NOTES = 6
local POP_INFO = TweenInfo.new(0.38, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local FX_SECONDS = 0.9

local MenuOpenFx = {}

local function edgePoint(width: number, height: number, angle: number): (number, number, number, number)
	local dx, dy = math.cos(angle), math.sin(angle)
	local t = 1 / math.max(math.abs(dx) / (width / 2), math.abs(dy) / (height / 2))

	return dx * t, dy * t, dx, dy
end

local function streaks(fx: Frame, width: number, height: number, rng: Random)
	for i = 1, STREAKS do
		local angle = (i / STREAKS) * math.pi * 2 + rng:NextNumber(-0.18, 0.18)
		local ex, ey, dx, dy = edgePoint(width, height, angle)
		local length = rng:NextNumber(150, 260)
		local streak = Instance.new("ImageLabel")
		streak.BackgroundTransparency = 1
		streak.Image = STREAK
		streak.AnchorPoint = Vector2.new(0.5, 0.5)
		streak.Rotation = math.deg(math.atan2(dy, dx))
		streak.ZIndex = 50
		streak.Size = UDim2.fromOffset(length * 0.15, length * 0.15 * 0.375)
		streak.Position = UDim2.new(0.5, ex, 0.5, ey)
		streak.Parent = fx

		local out = TweenInfo.new(rng:NextNumber(0.32, 0.45), Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
		TweenService:Create(streak, out, {
			Size = UDim2.fromOffset(length, length * 0.375),
			Position = UDim2.new(0.5, ex + dx * length * 0.55, 0.5, ey + dy * length * 0.55),
		}):Play()
		task.delay(0.18, function()
			TweenService:Create(streak, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				ImageTransparency = 1,
				Position = UDim2.new(0.5, ex + dx * length * 0.9, 0.5, ey + dy * length * 0.9),
			}):Play()
		end)
	end
end

local function flyingNotes(fx: Frame, width: number, height: number, rng: Random)
	for i = 1, FLY_NOTES do
		local ex, ey, dx, dy = edgePoint(width, height, rng:NextNumber(0, math.pi * 2))
		local note = Instance.new("ImageLabel")
		note.BackgroundTransparency = 1
		note.Image = NOTES[(i - 1) % #NOTES + 1]
		note.AnchorPoint = Vector2.new(0.5, 0.5)
		note.ZIndex = 51
		note.Size = UDim2.fromOffset(10, 10)
		note.Position = UDim2.new(0.5, ex * 0.9, 0.5, ey * 0.9)
		note.Rotation = rng:NextNumber(-30, 30)
		note.Parent = fx

		local distance = rng:NextNumber(90, 170)
		local size = rng:NextNumber(46, 72)
		TweenService:Create(note, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Size = UDim2.fromOffset(size, size),
			Position = UDim2.new(0.5, ex + dx * distance, 0.5, ey + dy * distance),
			Rotation = note.Rotation + rng:NextNumber(-90, 90),
		}):Play()
		task.delay(0.35, function()
			TweenService:Create(note, TweenInfo.new(0.35), {
				ImageTransparency = 1,
				Position = UDim2.new(0.5, ex + dx * distance * 1.3, 0.5, ey + dy * distance * 1.3 + 30),
			}):Play()
		end)
	end
end

function MenuOpenFx.bind(menu: ScreenGui)
	local root = menu:FindFirstChild("Root")
	local holder = if root ~= nil then root:FindFirstChild("Holder") else nil

	if holder == nil then
		return
	end

	local chime = Instance.new("Sound")
	chime.Name = "MenuOpenChime"
	chime.SoundId = SOUND_ID
	chime.Volume = 0.55
	chime.PlaybackSpeed = 1.15
	chime.Parent = menu

	local busy: { [GuiObject]: boolean } = {}

	local function play(window: GuiObject)
		if busy[window] then
			return
		end

		busy[window] = true

		local scale = window:FindFirstChild("OpenPop") :: UIScale? or Instance.new("UIScale")
		scale.Name = "OpenPop"
		scale.Parent = window
		scale.Scale = 0.8
		TweenService:Create(scale, POP_INFO, { Scale = 1 }):Play()
		SoundService:PlayLocalSound(chime)

		local fx = Instance.new("Frame")
		fx.Name = "OpenFX"
		fx.BackgroundTransparency = 1
		fx.AnchorPoint = Vector2.new(0.5, 0.5)
		fx.Position = UDim2.fromScale(0.5, 0.5)
		fx.Size = UDim2.fromScale(1, 1)
		fx.ZIndex = 50
		fx.Parent = window

		local rng = Random.new()
		streaks(fx, window.AbsoluteSize.X, window.AbsoluteSize.Y, rng)
		flyingNotes(fx, window.AbsoluteSize.X, window.AbsoluteSize.Y, rng)

		task.delay(FX_SECONDS, function()
			fx:Destroy()
			busy[window] = nil
		end)
	end

	local function watch(child: Instance)
		if not child:IsA("GuiObject") or child.Name == "Rail" then
			return
		end

		local window = child :: GuiObject

		window:GetPropertyChangedSignal("Visible"):Connect(function()
			if window.Visible then
				play(window)
			end
		end)
	end

	for _, child in holder:GetChildren() do
		watch(child)
	end

	holder.ChildAdded:Connect(watch)
	menu:GetPropertyChangedSignal("Enabled"):Connect(function()
		if not menu.Enabled then
			return
		end

		for _, child in holder:GetChildren() do
			if child:IsA("GuiObject") and child.Name ~= "Rail" and child.Visible then
				play(child)
			end
		end
	end)
end

return MenuOpenFx
