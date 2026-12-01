--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Values = require(script.Parent.Values)
local PadHud = require(Client.Interface.Canvases.HUD.Run.Pad.PadHud)
local Bind = require(Client.Interface.Utils.Bind)
local UiKit = require(Client.Interface.Utils.UiKit)
local VisibleCullState = require(Client.Interface.Utils.VisibleCullState)

local Colors = UiKit.Colors
local OnEvent = Fusion.OnEvent
local peek = Fusion.peek

local GRID_BUTTON_SIZE = 72
local BUTTON_GAP = 6
local MARGIN = 16
local IDLE_TRANSPARENCY = 0.4
local KEYS_NAME = "Keys"
local PRESS_NAME = "Press"

type Scope = Fusion.Scope<typeof(Fusion)>
type KeySpec = { name: string, action: string, dx: number, dy: number, clap: boolean? }

-- One authored copy of a key, in one layout.
export type Part = {
	button: GuiButton,
	back: GuiObject,
	fill: GuiObject,
	cap: ImageLabel,
	flash: GuiObject,
	press: UIScale,
	letter: GuiObject?,
	onScreen: any?,
}

-- A key the player sees: the same key in every layout, lit together.
export type Key = { dx: number, dy: number, clap: boolean?, parts: { Part } }
export type GridButton = { button: GuiButton, tile: { x: number, y: number } }
export type Entry = Key | GridButton

export type Props = {
	-- A finger or the mouse went down on a key or grid button.
	OnPress: (entry: Entry, input: InputObject) -> (),
}

export type Nodes = {
	clusters: { GuiObject },
	clusterOnScreen: { [GuiObject]: any },
	-- Keys a layout puts outside its cluster, with the size they were authored at.
	looseKeys: { { button: GuiButton, size: Vector2 } },
	-- The step keys by direction ("dx,dy").
	keys: { [string]: Key },
	clapKey: Key?,
	-- The grid's holder, built here: the floor has no authored pad.
	frame: Frame,
	keysShown: Fusion.Computed<boolean>,
}

local KEYS: { KeySpec } = {
	{ name = "Clap", action = "clap", dx = 0, dy = 0, clap = true },
	{ name = "Up", action = "up", dx = 0, dy = -1 },
	{ name = "Left", action = "left", dx = -1, dy = 0 },
	{ name = "Down", action = "down", dx = 0, dy = 1 },
	{ name = "Right", action = "right", dx = 1, dy = 0 },
}

local FusionTemplate = {}

function FusionTemplate.directionKey(dx: number, dy: number): string
	return ("%d,%d"):format(dx, dy)
end

local function findPart(button: Instance): Part?
	local back = button:FindFirstChild("Back")
	local fill = if back ~= nil then back:FindFirstChild("Fill") else nil
	local cap = button:FindFirstChild("Cap")
	local flash = button:FindFirstChild("Flash")
	local letter = button:FindFirstChild("Letter")

	if
		not button:IsA("GuiButton")
		or back == nil
		or not back:IsA("GuiObject")
		or fill == nil
		or not fill:IsA("GuiObject")
		or cap == nil
		or not cap:IsA("ImageLabel")
		or flash == nil
		or not flash:IsA("GuiObject")
	then
		warn("[DanceDanceStep] PadHud key " .. button:GetFullName() .. " is missing Back, Back.Fill, Cap or Flash")
		return nil
	end

	return {
		button = button,
		back = back,
		fill = fill,
		cap = cap,
		flash = flash,
		press = UiKit.scaleOf(button, PRESS_NAME),
		letter = if letter ~= nil and letter:IsA("GuiObject") then letter else nil,
	}
end

-- The keys' letters hide on touch, and a rebound key writes its own.
local function bindLetter(scope: Scope, letter: GuiObject?, action: string, values: Values.Values)
	Bind.authored(scope, letter, "Visible", values.ShowLetters)

	if letter ~= nil and letter:IsA("TextLabel") then
		Bind.text(scope, letter, scope:Computed(function(use)
			return use(values.Letters)[action]
		end))
	end
end

-- The on-screen pad: the WASD keys authored in each PadHud layout under the left thumb and CLAP
-- under the right, shown while the pad is up and no grid stands in for them.
function FusionTemplate.Pad(
	scope: Scope,
	parent: Instance,
	gui: ScreenGui?,
	values: Values.Values,
	props: Props
): Nodes
	local frame: Frame = UiKit.create("Frame", {
		Name = "StepPad",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, MARGIN, 1, -MARGIN),
		BackgroundTransparency = 1,
	}, parent)
	local clusters: { GuiObject } = {}
	local nodes: Nodes = {
		clusters = clusters,
		clusterOnScreen = {},
		looseKeys = {},
		keys = {},
		clapKey = nil,
		frame = frame,
		keysShown = scope:Computed(function(use)
			return use(values.Visible) and use(values.Grid) == nil and #clusters > 0
		end),
	}
	local specs: { [Key]: KeySpec } = {}

	table.insert(scope, frame)
	Bind.props(scope, frame, {
		Visible = scope:Computed(function(use)
			return use(values.Visible) and use(values.Grid) ~= nil
		end),
		Size = scope:Computed(function(use)
			local grid = use(values.Grid)

			if grid == nil then
				return UDim2.new()
			end

			return UDim2.fromOffset(
				GRID_BUTTON_SIZE * grid.columns + BUTTON_GAP * (grid.columns - 1),
				GRID_BUTTON_SIZE * grid.rows + BUTTON_GAP * (grid.rows - 1)
			)
		end),
	})

	for _, spec in KEYS do
		local key: Key = { dx = spec.dx, dy = spec.dy, clap = spec.clap, parts = {} }

		specs[key] = spec

		if spec.clap then
			nodes.clapKey = key
		else
			nodes.keys[FusionTemplate.directionKey(spec.dx, spec.dy)] = key
		end
	end

	for _, layoutName in PadHud.Layouts do
		local layout = if gui ~= nil then gui:FindFirstChild(layoutName) else nil
		local cluster = if layout ~= nil then layout:FindFirstChild(KEYS_NAME, true) else nil

		if layout == nil or not layout:IsA("GuiObject") or cluster == nil or not cluster:IsA("GuiObject") then
			if gui ~= nil then
				warn("[DanceDanceStep] PadHud." .. layoutName .. " has no Keys")
			end

			continue
		end

		local onScreen = VisibleCullState.new(cluster)

		table.insert(clusters, cluster)
		table.insert(scope, onScreen)
		-- The pad shot frames around these every frame; the states keep their rects
		-- current from property events, so nothing reads the layout per frame.
		nodes.clusterOnScreen[cluster] = onScreen
		Bind.props(scope, cluster, { Visible = nodes.keysShown })

		-- A layout may put a key outside the cluster: CLAP sits under the other thumb.
		for _, spec in KEYS do
			local button = cluster:FindFirstChild(spec.name) or layout:FindFirstChild(spec.name, true)
			local part = if button ~= nil then findPart(button) else nil
			local key = if spec.clap then nodes.clapKey else nodes.keys[FusionTemplate.directionKey(spec.dx, spec.dy)]

			if part == nil or key == nil then
				continue
			end

			local entry: Key = key

			table.insert(key.parts, part)
			bindLetter(scope, part.letter, spec.action, values)
			Bind.props(scope, part.button, {
				[OnEvent("InputBegan")] = function(input: InputObject)
					props.OnPress(entry, input)
				end,
			})

			if spec.clap then
				part.onScreen = VisibleCullState.new(part.button)
				table.insert(scope, part.onScreen)
				Bind.props(scope, part.button, {
					Visible = scope:Computed(function(use)
						return use(values.ClapEnabled) and use(nodes.keysShown)
					end),
				})
			end

			if not part.button:IsDescendantOf(cluster) then
				local size = part.button.Size
				local authored = Vector2.new(size.X.Offset, size.Y.Offset)

				table.insert(nodes.looseKeys, { button = part.button, size = authored })
			end
		end
	end

	if gui ~= nil then
		scope:Observer(nodes.keysShown):onBind(function()
			PadHud.setShown(gui, "KeysShown", peek(nodes.keysShown))
		end)
	end

	return nodes
end

-- One tile of the grid, built here, standing for the floor tile at x, y.
function FusionTemplate.GridButton(
	scope: Scope,
	frame: Frame,
	x: number,
	y: number,
	text: string,
	props: Props
): GridButton
	local step = GRID_BUTTON_SIZE + BUTTON_GAP
	local button = UiKit.button(frame, ("Pad_%d_%d"):format(x, y), text, Colors.White, {
		BackgroundTransparency = IDLE_TRANSPARENCY,
		Position = UDim2.fromOffset((x - 1) * step, (y - 1) * step),
		Size = UDim2.fromOffset(GRID_BUTTON_SIZE, GRID_BUTTON_SIZE),
	})
	local entry: GridButton = { button = button, tile = { x = x, y = y } }

	table.insert(scope, button)
	Bind.props(scope, button, {
		[OnEvent("InputBegan")] = function(input: InputObject)
			props.OnPress(entry, input)
		end,
	})

	return entry
end

return FusionTemplate
