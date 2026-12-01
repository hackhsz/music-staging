--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local TickClock = require(Shared.Utility.TickClock)
local PlayerSettings = require(Shared:WaitForChild("Configurations"):WaitForChild("PlayerSettings"))
local FusionTemplate = require(script.FusionTemplate)
local Values = require(script.Values)
local MenuScreen = require(Client.Interface.Canvases.MainFrames.MainMenu.MenuScreen)
local UiSound = require(Client.Interface.Utils.UiSound)

local WINDOW = "settings"
local ABOUT_DEFAULT = "Changes save as you make them."
local CONTROLS_SECTION = "controls"
local DEVICE_TITLES = { keyboard = "KEYBOARD", gamepad = "CONTROLLER", touch = "TOUCH" }
local DEVICE_ABOUT = {
	keyboard = "Click a key, then press the one you want for it. Escape cancels.",
	gamepad = "Pick a row, then press the button you want for it.",
	touch = ABOUT_DEFAULT,
}
-- A key pick that never gets a key gives up, so the hotkeys are not held for ever.
local CAPTURE_TIMEOUT_SECONDS = 6
local CAPTURE_RELEASE_SECONDS = 0.1
local OFFSET_BLURB = "Steps feel early or late? Nudge the offset until a Perfect feels like it lands on the beat. The game also tunes it a little after every run."
local ABOUT_BY_SECTION = { gameplay = OFFSET_BLURB }
local TITLE_BY_SECTION = { gameplay = "TIMING OFFSET" }

type Fields = {
	scope: Fusion.Scope<typeof(Fusion)>,
	menu: MenuScreen.MenuScreen,
	values: Values.Values,
	nodes: FusionTemplate.Nodes,
	captureConnection: RBXScriptConnection?,
	offsetSeconds: number,
	onSettingChanged: ((id: string, value: any) -> ())?,
	onReset: ((section: string) -> ())?,
	adjustOffset: ((deltaSeconds: number) -> ())?,
}

-- The Settings window: a tab per PlayerSettings section, each a page of rows, with the
-- timing offset on the gameplay page; the pause screen keeps its own small offset panel.
-- Drawing and taps only: SettingsController applies and saves, CalibrationController owns
-- the offset.
local SettingsPanel = {}
SettingsPanel.__index = SettingsPanel

export type SettingsPanel = typeof(setmetatable({} :: Fields, SettingsPanel))

-- The heading over a tab's rows: its own title, or the tab's name.
local function sectionTitle(section: string): string
	if TITLE_BY_SECTION[section] ~= nil then
		return TITLE_BY_SECTION[section]
	end

	for _, entry in PlayerSettings.Sections do
		if entry.id == section then
			return entry.label
		end
	end

	return ""
end

-- Which controls the Controls tab shows: those of the device last used.
local function deviceOf(inputType: Enum.UserInputType): string?
	local name = inputType.Name

	if string.sub(name, 1, 7) == "Gamepad" then
		return "gamepad"
	elseif inputType == Enum.UserInputType.Touch then
		return "touch"
	elseif inputType == Enum.UserInputType.Keyboard or string.sub(name, 1, 5) == "Mouse" then
		return "keyboard"
	end

	return nil
end

local function startingDevice(): string
	local device = deviceOf(UserInputService:GetLastInputType())

	if device ~= nil then
		return device
	elseif UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		return "touch"
	end

	return if UserInputService.GamepadEnabled and not UserInputService.KeyboardEnabled then "gamepad" else "keyboard"
end

function SettingsPanel.new(gui: ScreenGui?, menu: MenuScreen.MenuScreen): SettingsPanel
	local scope = Fusion.scoped(Fusion)
	local values = Values.new(scope, PlayerSettings.Sections[1].id, startingDevice())
	local fields = {
		scope = scope,
		menu = menu,
		values = values,
		captureConnection = nil,
		offsetSeconds = 0,
		onSettingChanged = nil,
		onReset = nil,
		adjustOffset = nil,
	}
	local self = setmetatable(fields :: any, SettingsPanel) :: SettingsPanel

	self.nodes = FusionTemplate(scope, gui, menu:window(WINDOW), values, {
		OnSection = function(section: string)
			self:_showSection(section)
		end,
		OnToggle = function(id: string)
			self:_changed(id, not self:_value(id))
		end,
		OnCapture = function(id: string)
			self:_startCapture(id)
		end,
		OnStep = function(id: string, step: number)
			self:_stepChoice(id, step)
		end,
		OnAdjust = function(deltaSeconds: number)
			if self.adjustOffset ~= nil then
				self.adjustOffset(deltaSeconds)
			end
		end,
		OnReset = function()
			self:_resetSection()
		end,
		OnClose = function()
			menu:close(WINDOW)
		end,
		OnWindowHidden = function()
			self:_stopCapture()
		end,
		OnOffsetHover = function()
			self:_describe(sectionTitle(Fusion.peek(values.Section)), OFFSET_BLURB)
		end,
	})

	for id, track in self.nodes.tracks do
		self:_bindSlider(id, track)
	end

	table.insert(
		scope,
		UserInputService.LastInputTypeChanged:Connect(function(inputType: Enum.UserInputType)
			local device = deviceOf(inputType)

			if device ~= nil and device ~= Fusion.peek(values.Device) and not self:isCapturingKey() then
				values.Device:set(device)
				self:_showDevice()
			end
		end)
	)

	self:_showSection(Fusion.peek(values.Section))

	return self
end

function SettingsPanel._value(self: SettingsPanel, id: string): any
	local entry = self.values.Settings[id]

	return if entry ~= nil then Fusion.peek(entry.Value) else nil
end

function SettingsPanel._showDevice(self: SettingsPanel)
	local device = Fusion.peek(self.values.Device)

	if Fusion.peek(self.values.Section) == CONTROLS_SECTION then
		self:_describe(DEVICE_TITLES[device], DEVICE_ABOUT[device])
	end
end

function SettingsPanel._showSection(self: SettingsPanel, section: string)
	self:_stopCapture()
	self.values.Section:set(section)
	self:_describe(sectionTitle(section), ABOUT_BY_SECTION[section] or ABOUT_DEFAULT)
	self:_showDevice()
end

function SettingsPanel._describe(self: SettingsPanel, title: string, blurb: string)
	self.values.Heading:set(title)
	self.values.About:set(blurb)
end

-- The open tab back to its defaults; on the gameplay tab, the timing offset to zero.
function SettingsPanel._resetSection(self: SettingsPanel)
	local section = Fusion.peek(self.values.Section)

	self:_stopCapture()

	if section == "gameplay" then
		if self.adjustOffset ~= nil then
			self.adjustOffset(-self.offsetSeconds)
		end
	elseif self.onReset ~= nil then
		self.onReset(section)
	end
end

function SettingsPanel.bindReset(self: SettingsPanel, callback: (section: string) -> ())
	self.onReset = callback
end

function SettingsPanel._changed(self: SettingsPanel, id: string, value: any)
	if self.onSettingChanged ~= nil then
		self.onSettingChanged(id, value)
	end
end

-- A choice's arrows step through its options and wrap round at either end.
function SettingsPanel._stepChoice(self: SettingsPanel, id: string, step: number)
	local setting = PlayerSettings.get(id)
	local options = if setting ~= nil then setting.options or {} else {}

	if #options == 0 then
		return
	end

	local index = table.find(options, self:_value(id)) or 1

	self:_changed(id, options[(index - 1 + step) % #options + 1])
end

-- Waits for the next keyboard key, or controller button for a button row, and
-- offers it as the new binding. Picking the same row again, or Escape, cancels.
function SettingsPanel._startCapture(self: SettingsPanel, id: string)
	if Fusion.peek(self.values.Capturing) == id then
		self:_stopCapture()
		return
	end

	self:_stopCapture()
	self.values.Capturing:set(id)

	local setting = PlayerSettings.get(id)
	local wantsButton = setting ~= nil and setting.kind == "button"

	self.captureConnection = UserInputService.InputBegan:Connect(function(input: InputObject)
		local cancel = input.KeyCode == Enum.KeyCode.Escape
		local offered = if wantsButton
			then PlayerSettings.buttonCode(input.KeyCode.Name) ~= nil
			else input.UserInputType == Enum.UserInputType.Keyboard

		if not (offered or cancel) or self.captureConnection == nil then
			return
		end

		self.captureConnection:Disconnect()
		self.captureConnection = nil

		if not cancel then
			self:_changed(id, input.KeyCode.Name)
		end

		-- The hotkeys see this same key; capturing stays on until they have, so
		-- binding B does not also open the shop.
		TickClock.Delay(CAPTURE_RELEASE_SECONDS, function()
			if Fusion.peek(self.values.Capturing) == id then
				self:_stopCapture()
			end
		end)
	end)

	TickClock.Delay(CAPTURE_TIMEOUT_SECONDS, function()
		if Fusion.peek(self.values.Capturing) == id then
			self:_stopCapture()
		end
	end)
end

function SettingsPanel._stopCapture(self: SettingsPanel)
	if self.captureConnection ~= nil then
		self.captureConnection:Disconnect()
		self.captureConnection = nil
	end

	self.values.Capturing:set(nil)
end

function SettingsPanel.isCapturingKey(self: SettingsPanel): boolean
	return Fusion.peek(self.values.Capturing) ~= nil
end

-- Press anywhere on the track and drag; the value follows the pointer.
function SettingsPanel._bindSlider(self: SettingsPanel, id: string, track: GuiObject)
	local dragging = false

	local function follow(x: number)
		local share = (x - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1)

		self:_changed(id, math.clamp(share, 0, 1))
	end

	local function isPress(input: InputObject): boolean
		return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
	end

	for _, connection in {
		track.InputBegan:Connect(function(input: InputObject)
			if isPress(input) then
				dragging = true
				follow(input.Position.X)
				UiSound.play("uiClick")
			end
		end),
		UserInputService.InputChanged:Connect(function(input: InputObject)
			local moved = input.UserInputType == Enum.UserInputType.MouseMovement
				or input.UserInputType == Enum.UserInputType.Touch

			if dragging and moved then
				follow(input.Position.X)
			end
		end),
		UserInputService.InputEnded:Connect(function(input: InputObject)
			if isPress(input) then
				dragging = false
			end
		end),
	} do
		table.insert(self.scope, connection)
	end
end

-- One setting changed by the player; SettingsController applies and saves it.
function SettingsPanel.bindSettingChanged(self: SettingsPanel, callback: (id: string, value: any) -> ())
	self.onSettingChanged = callback
end

function SettingsPanel.setSettingValue(self: SettingsPanel, id: string, value: any)
	local entry = self.values.Settings[id]

	if entry ~= nil then
		entry.Value:set(value)
	end
end

function SettingsPanel.isVisible(self: SettingsPanel): boolean
	return self.menu:isOpen(WINDOW) or Fusion.peek(self.values.PauseShown)
end

function SettingsPanel.setVisible(self: SettingsPanel, visible: boolean)
	if visible then
		self:toggle()
		return
	end

	self.menu:close(WINDOW)
	self.values.PauseShown:set(false)
end

-- During a run the menu is blocked, so the pause screen's panel stands in.
function SettingsPanel.toggle(self: SettingsPanel)
	if not self.menu:isBlocked() then
		self.menu:toggle(WINDOW)
		return
	end

	self.values.PauseShown:set(not Fusion.peek(self.values.PauseShown))
end

function SettingsPanel.updateOffset(self: SettingsPanel, offsetSeconds: number)
	self.offsetSeconds = offsetSeconds
	self.values.Offset:set(offsetSeconds)
end

function SettingsPanel.bindAdjust(self: SettingsPanel, adjust: (deltaSeconds: number) -> ())
	self.adjustOffset = adjust
end

function SettingsPanel.Destroy(self: SettingsPanel)
	self:_stopCapture()
	Fusion.doCleanup(self.scope)
end

return SettingsPanel
