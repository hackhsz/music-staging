--!strict
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local FALLBACK_VIEWPORT = Vector2.new(1280, 720)
local SMALL_VIEWPORT_WIDTH = 900
local SMALL_VIEWPORT_HEIGHT = 600
local PHONE_VIEWPORT_HEIGHT = 520

local Device = {}

Device.MinTouchTarget = 44

function Device.isTouch(): boolean
	return UserInputService.TouchEnabled
end

function Device.viewportSize(): Vector2
	local camera = Workspace.CurrentCamera

	return if camera ~= nil then camera.ViewportSize else FALLBACK_VIEWPORT
end

-- Calls back now and on every resize, following the camera when it is replaced.
function Device.onViewportChanged(callback: () -> ())
	local connection: RBXScriptConnection? = nil

	local function hook()
		if connection ~= nil then
			connection:Disconnect()
			connection = nil
		end

		local camera = Workspace.CurrentCamera

		if camera ~= nil then
			connection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(callback)
		end

		callback()
	end

	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(hook)
	hook()
end

function Device.isSmallViewport(): boolean
	local viewport = Device.viewportSize()

	return viewport.X < SMALL_VIEWPORT_WIDTH or viewport.Y < SMALL_VIEWPORT_HEIGHT
end

-- A phone: upright, or on its side and too short for the desktop layouts.
function Device.isPhoneViewport(viewport: Vector2): boolean
	return viewport.X < viewport.Y or viewport.Y < PHONE_VIEWPORT_HEIGHT
end

function Device.topInset(): number
	local inset = GuiService:GetGuiInset()

	return inset.Y
end

return Device
