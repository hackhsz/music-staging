--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Values = require(script.Parent.Values)
local PadHud = require(Client.Interface.Canvases.HUD.Run.Pad.PadHud)
local Bind = require(Client.Interface.Utils.Bind)
local UiKit = require(Client.Interface.Utils.UiKit)

local peek = Fusion.peek

local TIME_FROM = Color3.fromRGB(255, 90, 210)
local TIME_TO = Color3.fromRGB(80, 230, 255)
local STATS_COLOR = Color3.fromRGB(235, 225, 255)
local RANK_COLORS: { [string]: Color3 } = {
	S = UiKit.Colors.Yellow,
	A = UiKit.Colors.Green,
	B = UiKit.Colors.Cyan,
	C = Color3.fromRGB(201, 188, 230),
}
local TIME_COLORS = ColorSequence.new(TIME_FROM, TIME_TO)
local FEVER_COLORS = ColorSequence.new(UiKit.Colors.Amber, UiKit.Colors.Fever)

type Scope = Fusion.Scope<typeof(Fusion)>

export type Icon = {
	frame: GuiObject,
	image: ImageLabel,
	initial: TextLabel,
	scale: UIScale,
	userId: number?,
}

-- The parts the bar's motion moves every frame.
export type Parts = {
	root: Frame,
	time: Frame,
	timeStroke: UIStroke,
	timeFill: Frame,
	timeLabel: TextLabel,
	feverGlow: Frame,
	rankScale: UIScale,
	head: Frame,
	headScale: UIScale,
	rivalFill: Frame,
	ownIcon: Icon,
	rivalIcon: Icon,
}

local FusionTemplate = {}

local function find(root: Instance, path: string, className: string, missing: { string }): any
	local node: Instance? = root

	for _, name in string.split(path, ".") do
		node = if node ~= nil then node:FindFirstChild(name) else nil
	end

	if node == nil or not node:IsA(className) then
		table.insert(missing, path)
		return nil
	end

	return node
end

local function iconOf(root: Instance, path: string, missing: { string }): Icon
	local frame = find(root, path, "GuiObject", missing)

	return {
		frame = frame,
		image = find(root, path .. ".Face", "ImageLabel", missing),
		initial = find(root, path .. ".Initial", "TextLabel", missing),
		scale = if frame ~= nil then UiKit.scaleOf(frame) else nil :: any,
		userId = nil,
	}
end

-- The highway's bar, authored as SongBar in the Built layer: the stats, fever and tug-of-war are
-- bound from values, and the clock, fills and faces are moved by the bar every frame. A bar
-- missing a part warns and is not drawn.
function FusionTemplate.Bar(scope: Scope, root: Frame?, values: Values.Values): Parts?
	if root == nil then
		return nil
	end

	local missing = {}
	local time = find(root, "Time", "Frame", missing)
	local head = find(root, "Time.Head", "Frame", missing)
	local rank = find(root, "Stats.Rank", "TextLabel", missing)
	local parts = {
		root = root,
		time = time,
		timeStroke = if time ~= nil then time:FindFirstChildOfClass("UIStroke") else nil,
		timeFill = find(root, "Time.Fill", "Frame", missing),
		timeLabel = find(root, "Time.Clock", "TextLabel", missing),
		feverGlow = find(root, "FeverGlow", "Frame", missing),
		rankScale = if rank ~= nil then UiKit.scaleOf(rank) else nil,
		head = head,
		headScale = if head ~= nil then UiKit.scaleOf(head) else nil,
		rivalFill = find(root, "Versus.RivalFill", "Frame", missing),
		ownIcon = iconOf(root, "Versus.You", missing),
		rivalIcon = iconOf(root, "Versus.Rival", missing),
	}

	if parts.timeStroke == nil then
		table.insert(missing, "Time's UIStroke")
	end

	if #missing > 0 then
		warn(("[DanceDanceStep] SongBar is missing %s; the bar will not draw"):format(table.concat(missing, ", ")))
		return nil
	end

	Bind.props(scope, root, { Visible = values.BarShown })
	Bind.props(scope, parts.feverGlow, { Visible = values.Fever })
	Bind.props(scope, parts.timeFill:FindFirstChildOfClass("UIGradient"), {
		Color = scope:Computed(function(use)
			return if use(values.Fever) then FEVER_COLORS else TIME_COLORS
		end),
	})
	Bind.props(scope, root:FindFirstChild("Stats"), { Visible = values.StatsShown })
	Bind.text(scope, UiKit.authored(root, "Stats.Accuracy", "TextLabel"), values.AccuracyText)
	Bind.text(scope, rank, values.RankText)
	Bind.authored(scope, rank, "TextColor3", scope:Computed(function(use): Color3?
		local current = use(values.Stats)

		return if current ~= nil then RANK_COLORS[current.rank] or STATS_COLOR else nil
	end))
	Bind.text(scope, UiKit.authored(root, "Stats.Misses", "TextLabel"), values.MissText)
	Bind.props(scope, root:FindFirstChild("Versus"), { Visible = values.VersusShown })
	Bind.text(scope, UiKit.authored(root, "Versus.RivalName", "TextLabel"), values.RivalNameText)

	return parts :: any
end

-- PadHud's thin time and versus lines, which stand in for the bar on the pad. PadHud owns them,
-- so they are driven rather than hydrated into this scope.
function FusionTemplate.Thin(scope: Scope, lines: { PadHud.Lines }, values: Values.Values)
	local function drive<T>(source: Fusion.StateObject<T>, apply: (value: T) -> ())
		scope:Observer(source):onBind(function()
			apply(peek(source))
		end)
	end

	for _, set in lines do
		drive(values.ThinTimeShown, function(shown: boolean)
			set.time.Visible = shown
		end)
		drive(values.ThinVersusShown, function(shown: boolean)
			set.versus.Visible = shown
		end)

		local gradient = set.timeGradient

		if gradient ~= nil then
			drive(values.Fever, function(fever: boolean)
				gradient.Color = if fever then FEVER_COLORS else set.timeRest or TIME_COLORS
			end)
		end
	end
end

return FusionTemplate
