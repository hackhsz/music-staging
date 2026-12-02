--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Signal = require(Shared.Utility.Signal)
local TickClock = require(Shared.Utility.TickClock)
local FusionTemplate = require(script.FusionTemplate)
local Values = require(script.Values)
local PadHud = require(Client.Interface.Canvases.HUD.Run.Pad.PadHud)
local Device = require(Client.Interface.Utils.Device)
local UiKit = require(Client.Interface.Utils.UiKit)

local Colors = UiKit.Colors
local directionKey = FusionTemplate.directionKey
local peek = Fusion.peek

local IDLE_TRANSPARENCY = 0.4
local PRESSED_TRANSPARENCY = 0.05
local FIT_NAME = "Fit"
local KEY_SIZE = 58
local DESKTOP_KEY_SCALE = 0.11
local DESKTOP_KEY_MIN = 64
local DESKTOP_KEY_MAX = 120
local TOUCH_KEY_SCALE = 0.13
local TOUCH_KEY_MIN = 64
local TOUCH_KEY_MAX = 104
local PHONE_KEY_SCALE = 0.12
local PHONE_KEY_MIN = 44
local PHONE_KEY_MAX = 54
-- The gap the pad shot keeps between the keys and the floor.
local KEY_EDGE = 12
local KEY_COLOR = Color3.fromRGB(26, 26, 30)
local KEY_STROKE = Color3.fromRGB(175, 175, 182)
local CAP_IDLE_TRANSPARENCY = 0
local GUIDE_COLOR = Color3.fromRGB(255, 64, 160)
local CLAP_GUIDE_COLOR = Color3.fromRGB(255, 214, 40)
-- The guided key fills from the bottom with the same level as its tile on the
-- floor, full on the beat, then turns white for the press itself.
local GUIDE_TICK_BEATS = 0.3
local GUIDE_DIM_MIX = 0.2
local GUIDE_HIT_BEATS = 0.12
local GUIDE_HIT_MIX = 0.7
local FLASH_TRANSPARENCY = 0.55
local PRESS_SCALE = 0.86
local PRESS_INFO = TweenInfo.new(0.03, Enum.EasingStyle.Linear)
local RELEASE_INFO = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

type Scope = Fusion.Scope<typeof(Fusion)>
type Key = FusionTemplate.Key
type GridButton = FusionTemplate.GridButton
type Entry = FusionTemplate.Entry
type Part = FusionTemplate.Part

type Fields = {
	scope: Scope,
	values: Values.Values,
	nodes: FusionTemplate.Nodes,
	gui: ScreenGui?,
	-- The grid's buttons, built in a scope of their own grid.
	gridScope: Scope?,
	grid: { GridButton },
	held: { [InputObject]: Entry },
	guided: { Key },
	keyScale: number,
	Direction: Signal.Signal<number?, number?>,
	Tile: Signal.Signal<number, number>,
	Clapped: Signal.Signal<>,
}

-- The on-screen pad: the WASD keys under the left thumb and CLAP under the right, or, as a grid,
-- a button per floor tile, so on a 3x3 pad a diagonal is one tap. Each finger is tracked on its
-- own, so chords and fast alternation never drop a press.
local StepPad = {}
StepPad.__index = StepPad

export type StepPad = typeof(setmetatable({} :: Fields, StepPad))

local function isPress(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1
end

local function setRim(part: Part, color: Color3, lit: boolean)
	part.cap.ImageColor3 = color
	part.cap.ImageTransparency = if lit then 0 else CAP_IDLE_TRANSPARENCY
end

local function unpaintGuide(key: Key)
	for _, part in key.parts do
		setRim(part, KEY_STROKE, false)
		part.back.BackgroundColor3 = KEY_COLOR
		part.fill.Visible = false
	end
end

local function paintGuide(key: Key, color: Color3, level: number, beatsAway: number?)
	local amount = math.clamp(level, 0, 1)
	local tick, hit = 0, 0

	if beatsAway ~= nil then
		tick = math.max(1 - (math.ceil(beatsAway) - beatsAway) / GUIDE_TICK_BEATS, 0) ^ 2
		hit = math.clamp(1 - beatsAway / GUIDE_HIT_BEATS, 0, 1)
	end

	for _, part in key.parts do
		setRim(part, color:Lerp(Colors.White, math.max(tick * 0.5, hit)), true)
		part.back.BackgroundColor3 = KEY_COLOR:Lerp(color, GUIDE_DIM_MIX)
		part.fill.Visible = amount > 0
		part.fill.Size = UDim2.fromScale(1, amount)
		part.fill.BackgroundColor3 = color:Lerp(Colors.White, GUIDE_HIT_MIX * hit)
	end
end

-- built is the Built layer, where the grid is authored; gui is the PadHud layer, without which
-- only the grid can draw.
function StepPad.new(built: ScreenGui?, gui: ScreenGui?): StepPad
	local scope = Fusion.scoped(Fusion)
	local values = Values.new(scope)
	local fields = {
		scope = scope,
		values = values,
		gui = gui,
		gridScope = nil,
		grid = {},
		held = {},
		guided = {},
		keyScale = 1,
		Direction = Signal.new(),
		Tile = Signal.new(),
		Clapped = Signal.new(),
	}
	local self = setmetatable(fields :: any, StepPad) :: StepPad

	self.nodes = FusionTemplate.Pad(scope, built, gui, values, {
		OnPress = function(entry: Entry, input: InputObject)
			self:_press(entry, input)
		end,
	})

	for _, key in self:_allKeys() do
		unpaintGuide(key)

		for _, part in key.parts do
			part.flash.BackgroundTransparency = 1
		end
	end

	-- A finger that slides off a key still releases it.
	table.insert(
		scope,
		UserInputService.InputEnded:Connect(function(input: InputObject)
			self:_release(input)
		end)
	)
	Device.onViewportChanged(function()
		self:_fitKeys()
	end)

	return self
end

function StepPad._press(self: StepPad, entry: Entry, input: InputObject)
	if not isPress(input) then
		return
	end

	local tile = (entry :: any).tile :: { x: number, y: number }?
	local key = entry :: Key

	self.held[input] = entry
	self:_light(entry, true)

	if tile ~= nil then
		self.Tile:Fire(tile.x, tile.y)
	elseif key.clap then
		self.Clapped:Fire()
	else
		self.Direction:Fire(key.dx, key.dy)
	end
end

function StepPad._release(self: StepPad, input: InputObject)
	local entry = self.held[input]

	if entry == nil then
		return
	end

	self.held[input] = nil

	if not self:_isHeld(entry) then
		self:_light(entry, false)
	end

	if next(self.held) == nil then
		self.Direction:Fire(nil, nil)
	end
end

function StepPad.setVisible(self: StepPad, visible: boolean)
	self.values.Visible:set(visible)

	if not visible then
		self:_releaseAll()
	end
end

-- callback receives the pressed direction, or nil when every finger has lifted.
function StepPad.bind(self: StepPad, callback: (dx: number?, dy: number?) -> ())
	self.Direction:Connect(callback)
end

-- callback receives the tile a grid button stands for.
function StepPad.bindTiles(self: StepPad, callback: (x: number, y: number) -> ())
	self.Tile:Connect(callback)
end

function StepPad.bindClap(self: StepPad, callback: () -> ())
	self.Clapped:Connect(callback)
end

function StepPad.setClapEnabled(self: StepPad, enabled: boolean)
	self.values.ClapEnabled:set(enabled)

	if not enabled then
		self:setClapGuide(nil)
	end
end

-- A grid of columns x rows tile buttons, or the WASD keys when nil.
-- labels, if given, are read column by column, then row by row.
function StepPad.setGrid(self: StepPad, columns: number?, rows: number?, labels: { string }?)
	if self.gridScope ~= nil then
		Fusion.doCleanup(self.gridScope)
	end

	self.gridScope = nil
	table.clear(self.grid)
	table.clear(self.held)

	if columns == nil or rows == nil then
		self.values.Grid:set(nil)
		return
	end

	local gridScope = self.scope:innerScope()
	local index = 0
	local props = {
		OnPress = function(entry: Entry, input: InputObject)
			self:_press(entry, input)
		end,
	}

	self.gridScope = gridScope
	self.values.Grid:set({ columns = columns, rows = rows, labels = labels })

	for x = 1, columns do
		for y = 1, rows do
			local text = if labels ~= nil then labels[index + 1] or "" else ""

			index += 1

			local button = FusionTemplate.GridButton(gridScope, self.nodes, x, y, text, props)

			if button ~= nil then
				table.insert(self.grid, button)
			end
		end
	end
end

function StepPad._releaseAll(self: StepPad)
	table.clear(self.held)

	for _, key in self:_allKeys() do
		self:_light(key, false)
	end

	for _, entry in self.grid do
		self:_light(entry, false)
	end
end

function StepPad._keySize(self: StepPad): number
	local viewport = Device.viewportSize()
	local short = math.min(viewport.X, viewport.Y)
	local scale = if Device.isTouch() then self.keyScale else 1

	if Device.isPhoneViewport(viewport) then
		return math.floor(math.clamp(short * PHONE_KEY_SCALE, PHONE_KEY_MIN, PHONE_KEY_MAX) * scale)
	elseif not Device.isTouch() then
		return math.floor(math.clamp(viewport.Y * DESKTOP_KEY_SCALE, DESKTOP_KEY_MIN, DESKTOP_KEY_MAX))
	end

	return math.floor(math.clamp(short * TOUCH_KEY_SCALE, TOUCH_KEY_MIN, TOUCH_KEY_MAX) * scale)
end

-- The Settings window's button size, on touch screens only.
function StepPad.setKeyScale(self: StepPad, scale: number)
	self.keyScale = scale
	self:_fitKeys()
end

-- The keys are authored at KEY_SIZE and scaled to the screen, or to the thumb on touch.
function StepPad._fitKeys(self: StepPad)
	local gui = self.gui

	if gui == nil then
		return
	end

	local scale = self:_keySize() / KEY_SIZE

	PadHud.showLayout(gui, Device.viewportSize())
	self.values.ShowLetters:set(not Device.isTouch())

	for _, cluster in self.nodes.clusters do
		UiKit.scaleOf(cluster, FIT_NAME).Scale = scale
	end

	-- A key outside the cluster already has a Press UIScale, and a second one on it would be ignored.
	for _, loose in self.nodes.looseKeys do
		loose.button.Size = UDim2.fromOffset(loose.size.X * scale, loose.size.Y * scale)
	end
end

-- Writes a rebound key on its pad key in every layout; action is "up", "down",
-- "left", "right" or "clap".
function StepPad.setKeyLetter(self: StepPad, action: string, text: string)
	local letters = table.clone(peek(self.values.Letters))

	letters[action] = text
	self.values.Letters:set(letters)
end

function StepPad._allKeys(self: StepPad): { Key }
	local all = {}

	for _, key in self.nodes.keys do
		table.insert(all, key)
	end

	if self.nodes.clapKey ~= nil then
		table.insert(all, self.nodes.clapKey)
	end

	return all
end

-- The corner the step keys take at the bottom left of a screen at origin, size
-- big, with a margin on the floor's side, so the pad can be framed clear of
-- it; zero while they are hidden.
function StepPad.footprint(self: StepPad, origin: Vector2, size: Vector2): Vector2
	if not peek(self.nodes.keysShown) then
		return Vector2.zero
	end

	for _, cluster in self.nodes.clusters do
		local rect = self.nodes.clusterOnScreen[cluster]:GetRect()

		if rect ~= nil then
			local reach = rect.Position + rect.Size - origin

			return Vector2.new(reach.X, size.Y - (rect.Position.Y - origin.Y)) + Vector2.one * KEY_EDGE
		end
	end

	return Vector2.zero
end

-- The corner the CLAP key takes at the bottom right, with the same margin;
-- zero while it is hidden.
function StepPad.clapReach(self: StepPad, origin: Vector2, size: Vector2): Vector2
	local clapKey = self.nodes.clapKey

	if clapKey == nil or not peek(self.values.ClapEnabled) or not peek(self.nodes.keysShown) then
		return Vector2.zero
	end

	for _, part in clapKey.parts do
		local rect = if part.onScreen ~= nil then part.onScreen:GetRect() else nil

		if rect ~= nil then
			return origin + size - rect.Position + Vector2.one * KEY_EDGE
		end
	end

	return Vector2.zero
end

-- Lights the key for a step taken from the keyboard, stick or a tap.
function StepPad.flashDirection(self: StepPad, dx: number, dy: number)
	for _, key in self:_keysFor(dx, dy) do
		self:_flash(key)
	end
end

-- A diagonal has no key of its own on the four-key pad: it is both of its keys.
function StepPad._keysFor(self: StepPad, dx: number, dy: number): { Key }
	local keys = self.nodes.keys
	local key = keys[directionKey(dx, dy)]
	local axes = {}

	if key ~= nil then
		return { key }
	end

	for _, axis in { directionKey(dx, 0), directionKey(0, dy) } do
		local axisKey = keys[axis]

		if axisKey ~= nil then
			table.insert(axes, axisKey)
		end
	end

	return axes
end

function StepPad.flashClap(self: StepPad)
	if self.nodes.clapKey ~= nil then
		self:_flash(self.nodes.clapKey)
	end
end

function StepPad._flash(self: StepPad, key: Key)
	self:_light(key, true)
	TickClock.Delay(PRESS_INFO.Time + 0.05, function()
		if not self:_isHeld(key) then
			self:_light(key, false)
		end
	end)
end

-- Fills the key that steps toward the next target to level 0..1, in color or
-- pink; beatsAway, when given, ticks it on the beat. nil clears it.
function StepPad.setGuide(self: StepPad, dx: number?, dy: number?, level: number, beatsAway: number?, color: Color3?)
	local keys = if dx ~= nil and dy ~= nil then self:_keysFor(dx, dy) else {}

	for _, previous in self.guided do
		if table.find(keys, previous) == nil then
			unpaintGuide(previous)
		end
	end

	self.guided = keys

	for _, key in keys do
		paintGuide(key, color or GUIDE_COLOR, level, beatsAway)
	end
end

-- Fills the CLAP key yellow while the next note is a clap, the same way the
-- step keys fill; nil clears it.
function StepPad.setClapGuide(self: StepPad, level: number?, beatsAway: number?)
	local key = self.nodes.clapKey

	if key == nil then
		return
	elseif level == nil then
		unpaintGuide(key)
	else
		paintGuide(key, CLAP_GUIDE_COLOR, level, beatsAway)
	end
end

function StepPad._isHeld(self: StepPad, entry: Entry): boolean
	for _, held in self.held do
		if held == entry then
			return true
		end
	end

	return false
end

function StepPad._light(_self: StepPad, entry: Entry, on: boolean)
	local parts = (entry :: any).parts :: { Part }?
	local info = if on then PRESS_INFO else RELEASE_INFO

	if parts == nil then
		(entry :: GridButton).button.BackgroundTransparency = if on then PRESSED_TRANSPARENCY else IDLE_TRANSPARENCY
		return
	end

	for _, part in parts do
		TweenService:Create(part.flash, info, { BackgroundTransparency = if on then FLASH_TRANSPARENCY else 1 }):Play()
		TweenService:Create(part.press, info, { Scale = if on then PRESS_SCALE else 1 }):Play()
	end
end

function StepPad.Destroy(self: StepPad)
	self.Direction:Destroy()
	self.Tile:Destroy()
	self.Clapped:Destroy()
	Fusion.doCleanup(self.scope)
end

return StepPad
