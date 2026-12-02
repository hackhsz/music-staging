--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local GradeLine = require(script.Parent.GradeLine)
local HudFx = require(script.Parent.HudFx)
local HudWave = require(script.Parent.HudWave)
local NeonPanel = require(script.Parent.NeonPanel)
local Values = require(script.Parent.Values)
local Bind = require(Client.Interface.Utils.Bind)
local UiKit = require(Client.Interface.Utils.UiKit)

local Colors = UiKit.Colors
local OnEvent = Fusion.OnEvent

local POP_NAME = "Pop"
local BOP_NAME = "Bop"
local BEAT_NAME = "Beat"
local GLOW_NAMES = { "Fever", "Danger", "Break" }

type Scope = Fusion.Scope<typeof(Fusion)>

export type Props = {
	OnPause: () -> (),
}

-- The thin time and versus lines along the top edge, which SongBar drives.
export type Lines = {
	time: GuiObject,
	timeStroke: UIStroke?,
	timeFill: GuiObject,
	timeGradient: UIGradient?,
	timeRest: ColorSequence?,
	head: GuiObject,
	headScale: UIScale,
	elapsed: TextLabel?,
	total: TextLabel?,
	versus: GuiObject,
	rivalFill: GuiObject,
	ownIcon: GuiObject,
	ownFace: ImageLabel,
	ownInitial: TextLabel,
	ownScale: UIScale,
	rivalIcon: GuiObject,
	rivalFace: ImageLabel,
	rivalInitial: TextLabel,
	rivalScale: UIScale,
}

export type View = {
	name: string,
	frame: GuiObject,
	lines: Lines,
	songCard: GuiObject,
	songHome: UDim2,
	songBeat: UIScale,
	title: TextLabel,
	pill: GuiObject,
	pillText: TextLabel,
	scorePanel: GuiObject,
	scoreBeat: UIScale,
	scoreValue: TextLabel,
	lifePanel: GuiObject,
	lifeBeat: UIScale,
	lifeFill: GuiObject,
	lifeGhost: GuiObject?,
	lifeShine: UIGradient?,
	pause: GuiButton,
	pauseBeat: UIScale,
	neons: { NeonPanel.NeonPanel },
	waves: { HudWave.Wave },
	combo: GuiObject,
	comboBeat: UIScale,
	body: GuiObject,
	bodyScale: UIScale,
	number: TextLabel,
	numberShine: UIGradient?,
	burst: GuiObject?,
	burstBeat: UIScale?,
	burstColor: Color3,
	row: GuiObject,
	rowScale: UIScale,
	rowShine: { UIGradient },
	label: TextLabel,
	multiplier: TextLabel,
	shield: TextLabel,
	line: GuiObject,
	lineScale: UIScale,
	gradeLine: GradeLine.GradeLine,
	ring: HudFx.Effect?,
	sparkle: HudFx.Effect?,
	shatter: HudFx.Effect?,
	hitBurst: HudFx.Effect?,
	glows: { [string]: HudFx.Fade },
	edges: GuiObject?,
}

local FusionTemplate = {}

-- A top-level element may sit in a designer's group, so it is found anywhere
-- in the layout; its parts are found under it by path.
local function find(root: Instance, path: string, missing: { string }): any
	local names = string.split(path, ".")
	local node: Instance? = root:FindFirstChild(names[1], true)

	for index = 2, #names do
		node = if node ~= nil then node:FindFirstChild(names[index]) else nil
	end

	if node == nil then
		table.insert(missing, path)
	end

	return node
end

local function bindLines(frame: GuiObject, missing: { string }): Lines?
	local time = find(frame, "TimeLine", missing)
	local head = find(frame, "TimeLine.Head", missing)
	local fill = find(frame, "TimeLine.Fill", missing)
	local gradient = if fill ~= nil then fill:FindFirstChildOfClass("UIGradient") else nil
	local own = find(frame, "VersusLine.You", missing)
	local rival = find(frame, "VersusLine.Rival", missing)
	local lines = {
		time = time,
		timeStroke = if time ~= nil then time:FindFirstChildOfClass("UIStroke") else nil,
		timeFill = fill,
		timeGradient = gradient,
		timeRest = if gradient ~= nil then gradient.Color else nil,
		head = head,
		headScale = if head ~= nil then UiKit.scaleOf(head, BOP_NAME) else nil,
		elapsed = if time ~= nil then time:FindFirstChild("Elapsed") else nil,
		total = if time ~= nil then time:FindFirstChild("Total") else nil,
		versus = find(frame, "VersusLine", missing),
		rivalFill = find(frame, "VersusLine.RivalFill", missing),
		ownIcon = own,
		ownFace = find(frame, "VersusLine.You.Face", missing),
		ownInitial = find(frame, "VersusLine.You.Initial", missing),
		ownScale = if own ~= nil then UiKit.scaleOf(own, BOP_NAME) else nil,
		rivalIcon = rival,
		rivalFace = find(frame, "VersusLine.Rival.Face", missing),
		rivalInitial = find(frame, "VersusLine.Rival.Initial", missing),
		rivalScale = if rival ~= nil then UiKit.scaleOf(rival, BOP_NAME) else nil,
	}

	return if #missing == 0 then lines :: any else nil
end

-- Everything optional: a layout without one of these simply skips it.
local function bindExtras(view: View)
	view.neons = {}
	view.waves = {}

	for _, panel in { view.songCard, view.scorePanel } do
		local outline = UiKit.child(panel, "Outline", "ImageLabel")
		local neon = if outline ~= nil and panel:IsA("ImageLabel") then NeonPanel.bind(outline, panel) else nil

		if neon ~= nil then
			table.insert(view.neons, neon)
		end
	end

	for _, panel in { view.songCard, view.scorePanel, view.lifePanel } do
		local wave = HudWave.bind(panel)

		if wave ~= nil then
			table.insert(view.waves, wave)
		end
	end

	view.lifeGhost = UiKit.child(view.lifeFill.Parent, "Ghost", "GuiObject")
	view.lifeShine = UiKit.child(view.lifeFill, "Shine", "UIGradient")
	local burst = UiKit.child(view.body, "Burst", "GuiObject")
	view.burst = burst
	view.burstBeat = if burst ~= nil then UiKit.scaleOf(burst, BEAT_NAME) else nil
	view.burstColor = if burst ~= nil and burst:IsA("ImageLabel") then burst.ImageColor3 else Colors.White
	view.numberShine = view.number:FindFirstChildOfClass("UIGradient")
	view.ring = HudFx.effectOf(view.combo:FindFirstChild("BeatRing"))
	view.sparkle = HudFx.effectOf(view.combo:FindFirstChild("Sparkle"))
	view.shatter = HudFx.effectOf(view.combo:FindFirstChild("Shatter"))
	view.hitBurst = HudFx.effectOf(view.combo:FindFirstChild("HitBurst"))
	view.rowShine = {}

	for _, label in { view.label, view.multiplier, view.shield } do
		local gradient = label:FindFirstChildOfClass("UIGradient")

		if gradient ~= nil then
			table.insert(view.rowShine, gradient)
		end
	end

	view.edges = UiKit.child(view.frame, "EdgeGlow", "GuiObject")
	view.glows = {}

	for _, name in GLOW_NAMES do
		local fade = HudFx.fadeOf(if view.edges ~= nil then view.edges:FindFirstChild(name) else nil)

		if fade ~= nil then
			view.glows[name] = fade
		end
	end
end

-- One layout of the block: the song card, score, life, pause, combo and grade line, each shown
-- from values. A layout missing a required part warns and is not drawn.
function FusionTemplate.View(scope: Scope, name: string, frame: GuiObject, values: Values.Values, props: Props): View?
	local missing = {}
	local lines = bindLines(frame, missing)
	local body = find(frame, "Combo.Body", missing)
	local row = find(frame, "Combo.Row", missing)
	local line = find(frame, "GradeLine", missing)
	local grade = find(frame, "GradeLine.Grade", missing)
	local detail = find(frame, "GradeLine.Detail", missing)
	local view = {
		name = name,
		frame = frame,
		lines = lines,
		songCard = find(frame, "SongCard", missing),
		title = find(frame, "SongCard.Title", missing),
		pill = find(frame, "SongCard.Difficulty", missing),
		pillText = find(frame, "SongCard.Difficulty.Label", missing),
		scorePanel = find(frame, "ScorePanel", missing),
		scoreValue = find(frame, "ScorePanel.Value", missing),
		lifePanel = find(frame, "LifePanel", missing),
		lifeFill = find(frame, "LifePanel.Track.Fill", missing),
		pause = find(frame, "Pause", missing),
		combo = find(frame, "Combo", missing),
		body = body,
		number = find(frame, "Combo.Body.Number", missing),
		row = row,
		label = find(frame, "Combo.Row.Label", missing),
		multiplier = find(frame, "Combo.Row.Multiplier", missing),
		shield = find(frame, "Combo.Row.Shield", missing),
		line = line,
	}

	if #missing > 0 then
		local list = table.concat(missing, ", ")
		warn(("[DanceDanceStep] PadHud.%s is missing %s; that layout will not draw"):format(name, list))
		return nil
	end

	local bound = view :: any
	bound.songHome = view.songCard.Position
	bound.bodyScale = UiKit.scaleOf(body, POP_NAME)
	bound.rowScale = UiKit.scaleOf(row, POP_NAME)
	bound.lineScale = UiKit.scaleOf(line, POP_NAME)
	bound.gradeLine = GradeLine.bind(line, bound.lineScale, grade, detail)
	-- A UIScale only takes effect alone, so the beat scales the parents of the
	-- parts that already pop.
	bound.comboBeat = UiKit.scaleOf(view.combo, BEAT_NAME)
	bound.songBeat = UiKit.scaleOf(view.songCard, BEAT_NAME)
	bound.scoreBeat = UiKit.scaleOf(view.scorePanel, BEAT_NAME)
	bound.lifeBeat = UiKit.scaleOf(view.lifePanel, BEAT_NAME)
	bound.pauseBeat = UiKit.scaleOf(view.pause, BEAT_NAME)
	UiKit.fitSliceToHeight(view.lifePanel)
	bindExtras(bound)

	Bind.props(scope, view.songCard, { Visible = values.BlockShown })
	Bind.props(scope, view.title, { Text = values.TitleText })
	Bind.props(scope, view.pill, { Visible = values.PillShown })
	Bind.props(scope, view.pillText, { Text = values.DifficultyText })
	Bind.props(scope, view.scorePanel, { Visible = values.BlockShown })
	Bind.props(scope, view.scoreValue, { Text = values.Score })
	Bind.props(scope, view.lifePanel, { Visible = values.LifePanelShown })
	Bind.props(scope, view.pause, { Visible = values.BlockShown, [OnEvent("Activated")] = props.OnPause })
	Bind.props(scope, view.combo, { Visible = values.BlockShown })
	Bind.props(scope, body, { Visible = values.ComboShown })
	Bind.text(scope, view.number, values.NumberText)
	Bind.props(scope, row, { Visible = values.ComboShown })
	Bind.props(scope, view.label, { Text = values.ComboLabel })
	Bind.props(scope, view.multiplier, { Text = values.MultiplierText, Visible = values.MultiplierShown })
	Bind.props(scope, view.shield, { Visible = values.ShieldReady })
	Bind.props(scope, line, { Visible = values.LineVisible })

	return bound
end

return FusionTemplate
