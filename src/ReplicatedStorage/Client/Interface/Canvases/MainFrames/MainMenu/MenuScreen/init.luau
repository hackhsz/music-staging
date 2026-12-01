--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Signal = require(Shared.Utility.Signal)
local TickClock = require(Shared.Utility.TickClock)
local FeaturedStage = require(script.FeaturedStage)
local FusionTemplate = require(script.FusionTemplate)
local MenuDrift = require(script.MenuDrift)
local MenuOpenFx = require(script.MenuOpenFx)
local Values = require(script.Values)
local Device = require(Client.Interface.Utils.Device)
local MenuLife = require(Client.Interface.Utils.MenuLife)
local UiKit = require(Client.Interface.Utils.UiKit)
local UiSound = require(Client.Interface.Utils.UiSound)

local OPEN_SECONDS = 0.36
local OPEN_FROM = UDim2.fromScale(0, 0.1)
local SWITCH_SECONDS = 0.26
local SWITCH_FROM = UDim2.fromScale(0.035, 0)
local CLOSE_SECONDS = 0.16
local CLOSE_TO = UDim2.fromScale(0, 0.1)
local POP_FROM = 0.9
-- The camera reports a 1x1 viewport for its first frames; the layout waits this
-- long at most for the real one.
local VIEWPORT_WAIT_SECONDS = 2

type Scope = Fusion.Scope<typeof(Fusion)>

type Fields = {
	scope: Scope,
	values: Values.Values,
	nodes: FusionTemplate.Nodes,
	backdropRest: number,
	-- Each window's authored position, read once at rest.
	homes: { [GuiObject]: UDim2 },
	closeToken: number,
	Changed: Signal.Signal<string?>,
}

-- The lobby's windows in the Menu layer: one at a time beside the designer's rail, over a dimmed
-- backdrop. Each window's own screen fills it in; this opens, switches and closes them. On a phone or
-- tablet a window authored as "<Name>Phone" replaces its desktop one, and anything with a PhoneSize or
-- PhoneAspect attribute takes that size or aspect. A window marked Standalone opens without the rail.
local MenuScreen = {}
MenuScreen.__index = MenuScreen

export type MenuScreen = typeof(setmetatable({} :: Fields, MenuScreen))

local function settledViewport(): Vector2
	local deadline = os.clock() + VIEWPORT_WAIT_SECONDS
	local size = Device.viewportSize()

	while (size.X <= 1 or size.Y <= 1) and os.clock() < deadline do
		task.wait()
		size = Device.viewportSize()
	end

	return size
end

local function isPhone(viewport: Vector2): boolean
	local measured = viewport.X > 1 and viewport.Y > 1

	return (measured and Device.isPhoneViewport(viewport)) or (Device.isTouch() and not UserInputService.MouseEnabled)
end

-- from, when given, is where each property starts before it eases to goal.
local function tween(
	instance: Instance?,
	seconds: number,
	goal: { [string]: any },
	from: number?,
	style: Enum.EasingStyle,
	direction: Enum.EasingDirection
)
	if instance == nil then
		return
	end

	if from ~= nil then
		for property in goal do
			(instance :: any)[property] = from
		end
	end

	TweenService:Create(instance, TweenInfo.new(seconds, style, direction), goal):Play()
end

function MenuScreen.new(gui: ScreenGui?): MenuScreen
	if gui ~= nil then
		MenuDrift.bind(gui)
		MenuOpenFx.bind(gui)
		FeaturedStage.bind(gui)
	end

	local scope = Fusion.scoped(Fusion)
	-- Tablets take the phone layout too: it is the one built for touch.
	local values = Values.new(scope, isPhone(settledViewport()))
	local fields = {
		scope = scope,
		values = values,
		homes = {},
		closeToken = 0,
		Changed = Signal.new(),
	}
	local self = setmetatable(fields :: any, MenuScreen) :: MenuScreen

	self.nodes = FusionTemplate(scope, gui, values, {
		OnOpen = function(key: string)
			self:open(key)
		end,
	})
	self.backdropRest = if self.nodes.backdrop ~= nil then self.nodes.backdrop.BackgroundTransparency else 1

	-- Play can start while the window is still sizing up, so the layout follows the viewport.
	Device.onViewportChanged(function()
		values.Phone:set(isPhone(Device.viewportSize()))
	end)

	return self
end

function MenuScreen.window(self: MenuScreen, key: string): GuiObject?
	return self.nodes.windows[key]
end

function MenuScreen.navButton(self: MenuScreen, key: string): GuiButton?
	return self.nodes.nav[key]
end

function MenuScreen.isOpen(self: MenuScreen, key: string?): boolean
	local open = Fusion.peek(self.values.Open)

	return if key == nil then open ~= nil else open == key
end

-- name is the window just opened, or nil once the menu closes.
function MenuScreen.bindChanged(self: MenuScreen, callback: (name: string?) -> ())
	self.Changed:Connect(callback)
end

-- A run blocks the menu, and closes it if it is open.
function MenuScreen.setBlocked(self: MenuScreen, blocked: boolean)
	self.values.Blocked:set(blocked)

	if blocked then
		self:close()
	end
end

function MenuScreen.isBlocked(self: MenuScreen): boolean
	return Fusion.peek(self.values.Blocked)
end

function MenuScreen.open(self: MenuScreen, key: string)
	local values, nodes = self.values, self.nodes
	local window = nodes.windows[key]
	local current = Fusion.peek(values.Open)

	if Fusion.peek(values.Blocked) or nodes.root == nil or window == nil or current == key then
		return
	end

	local opening = current == nil
	-- Read once, at rest: a window switched to mid-slide must still land where it was authored.
	local home = self.homes[window] or window.Position

	self.homes[window] = home
	self.closeToken += 1
	values.Open:set(key)
	values.Shown:set(key)
	UiSound.play(if opening then "uiOpen" else "uiSwitch")

	window.Position = home + (if opening then OPEN_FROM else SWITCH_FROM)
	tween(
		window,
		if opening then OPEN_SECONDS else SWITCH_SECONDS,
		{ Position = home },
		nil,
		Enum.EasingStyle.Quint,
		Enum.EasingDirection.Out
	)

	if opening then
		tween(nodes.scale, OPEN_SECONDS, { Scale = 1 }, POP_FROM, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		tween(
			nodes.backdrop,
			OPEN_SECONDS,
			{ BackgroundTransparency = self.backdropRest },
			1,
			Enum.EasingStyle.Quad,
			Enum.EasingDirection.Out
		)
	end

	self.Changed:Fire(key)

	-- Deferred so the panel has drawn its cards before they pop.
	task.defer(UiKit.popIn, window)

	if nodes.ambient[window] then
		MenuLife.enter(window)
	end
end

-- Closes the menu, or only when key is the open window.
function MenuScreen.close(self: MenuScreen, key: string?)
	local values, nodes = self.values, self.nodes
	local current = Fusion.peek(values.Open)

	if current == nil or nodes.root == nil or (key ~= nil and current ~= key) then
		return
	end

	local window = nodes.windows[current]
	local quad, inward = Enum.EasingStyle.Quad, Enum.EasingDirection.In

	self.closeToken += 1

	local token = self.closeToken

	values.Open:set(nil)
	UiSound.play("uiClose")
	tween(nodes.scale, CLOSE_SECONDS, { Scale = POP_FROM }, nil, quad, inward)
	tween(nodes.backdrop, CLOSE_SECONDS, { BackgroundTransparency = 1 }, nil, quad, inward)

	if window ~= nil then
		local home = self.homes[window] or window.Position

		tween(window, CLOSE_SECONDS, { Position = home + CLOSE_TO }, nil, quad, inward)
	end

	-- The window stays on screen through its close motion; hiding it then is what tells its
	-- screen it closed.
	TickClock.Delay(CLOSE_SECONDS, function()
		if self.closeToken == token then
			values.Shown:set(nil)
		end
	end)
	self.Changed:Fire(nil)
end

function MenuScreen.toggle(self: MenuScreen, key: string)
	if self:isOpen(key) then
		self:close()
	else
		self:open(key)
	end
end

function MenuScreen.Destroy(self: MenuScreen)
	self.Changed:Destroy()
	Fusion.doCleanup(self.scope)
end

return MenuScreen
