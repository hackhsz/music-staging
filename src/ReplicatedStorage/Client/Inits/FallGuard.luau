local KILL_Y = 223
local CHECK_INTERVAL_SEC = 0.15
local FADE_SEC = 0.25
local SPAWN_LIFT = Vector3.new(0, 4, 0)
-- The dance stage sits far below the island; a player there has not fallen.
local STAGE_REACH = 160

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Client = ReplicatedStorage:WaitForChild("Client")
local Stepper = require(Shared.Utility.Stepper)
local UILoader = require(Client.Interface.UILoader)

local FALL_COVER = "GameInteractions/Transition/FallCover"

local FallGuard = {}

function FallGuard.Start()
	local spawnLocation = workspace:WaitForChild("SpawnLocation")
	local player = Players.LocalPlayer
	local fadeInfo = TweenInfo.new(FADE_SEC, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

	local function bounceBack(rootPart: BasePart)
		UILoader.Load()

		local cover = UILoader.Clone(FALL_COVER)

		if cover ~= nil then
			cover.Parent = UILoader.Layer("Fade")
			TweenService:Create(cover, fadeInfo, { BackgroundTransparency = 0 }):Play()
			task.wait(FADE_SEC)
		end

		local character = rootPart.Parent
		if character and character.Parent then
			rootPart.AssemblyLinearVelocity = Vector3.zero
			rootPart.AssemblyAngularVelocity = Vector3.zero
			character:PivotTo(spawnLocation.CFrame + SPAWN_LIFT)
		end

		if cover ~= nil then
			local reveal = TweenService:Create(cover, fadeInfo, { BackgroundTransparency = 1 })
			reveal:Play()
			reveal.Completed:Wait()
			cover:Destroy()
		end
	end

	local function onStage(position: Vector3): boolean
		local origin = workspace:GetAttribute("DanceFloorOrigin")

		return typeof(origin) == "Vector3" and (position - origin).Magnitude < STAGE_REACH
	end

	local bouncing = false

	Stepper.new(1 / CHECK_INTERVAL_SEC):Add(function()
		if bouncing then
			return
		end

		local character = player.Character
		local rootPart = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?

		if rootPart and not rootPart.Anchored and rootPart.Position.Y < KILL_Y and not onStage(rootPart.Position) then
			bouncing = true
			task.spawn(function()
				bounceBack(rootPart)
				bouncing = false
			end)
		end
	end)
end

return FallGuard
