--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local LineFit = require(script.Parent.LineFit)
local Motion = require(script.Parent.Motion)
local Values = require(script.Parent.Values)
local Bind = require(Client.Interface.Utils.Bind)
local Button = require(Client.Interface.Master.Button)
local Format = require(Client.Interface.Utils.Format)
local UiKit = require(Client.Interface.Utils.UiKit)

local OnEvent = Fusion.OnEvent
local Out = Fusion.Out
local peek = Fusion.peek

local STAR_IMAGE = "rbxassetid://81973069496048"
local PINK = Color3.fromRGB(255, 85, 255)
local BLACK = Color3.new(0, 0, 0)
local WHITE = Color3.new(1, 1, 1)
local SELECTED_STAR_OFF = Color3.fromRGB(186, 186, 186)
local ROW_STAR_OFF = Color3.fromRGB(70, 70, 92)
-- What is not there yet reads grey: an empty rank box and a locked song.
local EMPTY_RANK_FADE = 0.55
local EMPTY_RANK_TEXT = Color3.fromRGB(130, 130, 140)
local LOCKED_TINT = Color3.fromRGB(120, 120, 130)
local LOCKED_FADE = 0.45
local LIST_GAP = 8
local HOVER_SCALE = 1.04
local BACK_HOVER_SCALE = 1.08
local HOVER_SECONDS = 0.1
local HOVER_TINT = Color3.fromRGB(255, 85, 255)
local PRESS_SCALE = 0.92
local PRESS_SECONDS = 0.06
local TAB_HOVER_SCALE = 1.08
local TAB_HOVER_TILT = -3
local TAB_SOON_TEXT = "SOON"
local READY_TEXT = "GET READY"

type Scope = Fusion.Scope<typeof(Fusion)>
-- A difficulty badge's chart on the highlighted song, and whether it is the one picked.
type Badge = { chart: Values.Chart, picked: boolean }

export type Props = {
	OnContinue: () -> (),
	OnContinueHover: (hovered: boolean) -> (),
	OnBack: () -> (),
	OnSetlist: () -> (),
	-- A difficulty badge, by its place in the row.
	OnBadge: (order: number) -> (),
	OnBadgeHover: (order: number, hovered: boolean) -> (),
	-- A pack's tab, by its place in the row of tabs.
	OnTab: (pack: number) -> (),
}

export type RowProps = {
	OnPick: () -> (),
	OnConfirm: () -> (),
}

-- One song's rows: the plain one, and the one shown while it is highlighted.
export type Row = {
	normal: GuiButton,
	selected: GuiButton,
	normalScale: UIScale,
	selectedScale: UIScale,
	numberGradient: UIGradient?,
	starScales: { UIScale },
}

export type Nodes = {
	root: GuiObject?,
	-- The art behind everything and the colour under it, both stretched over the whole screen.
	background: ImageLabel?,
	backdrop: GuiObject?,
	backdropGradient: UIGradient?,
	list: ScrollingFrame?,
	rowTemplate: GuiButton?,
	selectedTemplate: GuiButton?,
	titleFrame: GuiObject?,
	-- The title's tile art, taken out of its frame.
	tileTemplates: { GuiObject },
	info: TextLabel?,
	infoPanel: GuiObject?,
	bestPanel: GuiObject?,
	preview: GuiObject?,
	previewLabel: TextLabel?,
	songTag: GuiObject?,
	continueButton: GuiButton?,
	backButton: GuiButton?,
	-- Left to right, one per chart of the highlighted song.
	badges: { GuiButton },
	-- Left to right, one per pack.
	tabs: { GuiButton },
	-- SELECT's letters, in layout order.
	selectLetters: { GuiObject },
	bars: { GuiObject },
	marquees: { GuiObject },
	sparkles: { GuiObject },
}

local FusionTemplate = {}

local function byLayout(a: GuiObject, b: GuiObject): boolean
	if a.LayoutOrder ~= b.LayoutOrder then
		return a.LayoutOrder < b.LayoutOrder
	end

	return a.Name < b.Name
end

local function starsIn(container: Instance): { ImageLabel }
	local stars = {}

	for _, child in container:GetChildren() do
		if child:IsA("ImageLabel") and child.Image == STAR_IMAGE then
			table.insert(stars, child)
		end
	end

	table.sort(stars, byLayout)

	return stars
end

local function childLabel(parent: Instance, predicate: (TextLabel) -> boolean): TextLabel?
	for _, child in parent:GetChildren() do
		if child:IsA("TextLabel") and predicate(child) then
			return child
		end
	end

	return nil
end

local function hasGradient(label: TextLabel): boolean
	return label:FindFirstChildOfClass("UIGradient") ~= nil
end

local function isBpmLine(label: TextLabel): boolean
	return string.find(label.Name, "Bpm", 1, true) ~= nil
end

-- yes or no as flag holds, and nil (the designer's look) while it is nil.
local function either<T>(scope: Scope, flag: Fusion.Computed<boolean?>, yes: T, no: T): Fusion.Computed<T?>
	return scope:Computed(function(use): T?
		local value = use(flag)

		return if value == nil then nil elseif value then yes else no
	end)
end

-- The rows are copies of the designer's two samples, so the samples and the spares beside them come out.
local function bindList(scope: Scope, nodes: Nodes)
	local list = nodes.list

	if list == nil then
		return
	end

	for _, child in list:GetChildren() do
		local spare = child:IsA("GuiButton") and string.match(child.Name, "^SongButton%d+$") ~= nil

		if spare and child ~= nodes.selectedTemplate then
			child:Destroy()
		end
	end

	local templates: { GuiButton? } = { nodes.rowTemplate, nodes.selectedTemplate }

	for _, template in templates do
		if template ~= nil then
			template.Parent = nil
			table.insert(scope, template)
		end
	end

	local layout = list:FindFirstChildOfClass("UIListLayout")

	if layout == nil then
		return
	end

	local padding = list:FindFirstChildOfClass("UIPadding")
	local edges = if padding ~= nil then padding.PaddingTop.Offset + padding.PaddingBottom.Offset else 0
	local content = scope:Value(layout.AbsoluteContentSize)

	-- A scale gap would be measured against the canvas it decides, so it is a
	-- plain pixel gap, and the canvas follows the rows.
	Bind.props(scope, layout, {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, LIST_GAP),
		[Out("AbsoluteContentSize")] = content,
	})
	Bind.props(scope, list, {
		AutomaticCanvasSize = Enum.AutomaticSize.None,
		CanvasSize = scope:Computed(function(use)
			return UDim2.fromOffset(0, use(content).Y + edges + LIST_GAP)
		end),
	})
end

local function bindTitleFrame(scope: Scope, nodes: Nodes)
	local frame = nodes.titleFrame

	if frame == nil then
		return
	end

	for _, child in frame:GetChildren() do
		if child:IsA("ImageLabel") then
			table.insert(nodes.tileTemplates, child)
		end
	end

	for _, template in nodes.tileTemplates do
		template.Parent = nil
		table.insert(scope, template)
	end

	Bind.props(scope, frame:FindFirstChildOfClass("UIListLayout"), {
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Center,
	})
end

-- Every badge gets the same centred star row, copied from the first one the designer drew.
local function starRows(badges: { GuiButton }): { [GuiButton]: GuiObject }
	local sample: GuiObject? = nil
	local rows: { [GuiButton]: GuiObject } = {}

	for _, badge in badges do
		for _, part in badge:GetChildren() do
			if sample == nil and part:IsA("Frame") and #starsIn(part) > 0 then
				sample = part
			end
		end
	end

	if sample == nil then
		return rows
	end

	-- Copied before any badge loses its own stars, the sample's included.
	local template = sample:Clone()
	local y, height = sample.Position.Y.Scale, sample.Size.Y.Scale

	for _, badge in badges do
		for _, part in badge:GetChildren() do
			if (part:IsA("Frame") and #starsIn(part) > 0) or (part:IsA("ImageLabel") and part.Image == STAR_IMAGE) then
				part:Destroy()
			end
		end

		local row = template:Clone()
		local layout = row:FindFirstChildOfClass("UIListLayout")

		row.Name = "Stars"
		row.AnchorPoint = Vector2.new(0.5, 0.5)
		row.Position = UDim2.fromScale(0.5, y)
		row.Size = UDim2.fromScale(1, height)

		if layout ~= nil then
			layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
		end

		row.Parent = badge
		rows[badge] = row
	end

	template:Destroy()

	return rows
end

-- As many stars as the chart is rated, pink on the picked chart and black on the rest.
local function paintBadgeStars(row: GuiObject, wanted: number, picked: boolean)
	local have = starsIn(row)

	if #have == 0 then
		return
	end

	for index = #have + 1, wanted do
		local star = have[1]:Clone()
		star.Name = "Star" .. index
		star.LayoutOrder = index
		star.Parent = row
	end

	for index, star in starsIn(row) do
		star.LayoutOrder = index
		star.Visible = index <= wanted
		star.ImageColor3 = if picked then PINK else BLACK
	end
end

-- The chart in the badge's place on the highlighted song: black on white, or white on black while
-- picked, and faded while locked. A song with fewer charts hides the rest.
local function bindBadge(
	scope: Scope,
	button: GuiButton,
	stars: GuiObject?,
	order: number,
	values: Values.Values,
	props: Props
)
	local look = scope:Computed(function(use): Badge?
		local pick = use(values.Pick)
		local chart = if pick ~= nil then pick.song.charts[order] else nil

		return if pick ~= nil and chart ~= nil then { chart = chart, picked = order == pick.picked } else nil
	end)
	local badge = Bind.under(scope, button, look)
	local label = button:FindFirstChildOfClass("TextLabel")

	button.LayoutOrder = order
	Button.hydrate(scope, button, {
		Hover = false,
		OnActivated = function()
			props.OnBadge(order)
		end,
	})
	Bind.props(scope, button, {
		Visible = scope:Computed(function(use)
			return use(look) ~= nil
		end),
		[OnEvent("MouseEnter")] = function()
			props.OnBadgeHover(order, true)
		end,
		[OnEvent("MouseLeave")] = function()
			props.OnBadgeHover(order, false)
		end,
	})
	Bind.text(scope, label, badge.from(function(current: Badge)
		return Values.label(current.chart.difficulty)
	end))
	Bind.authored(scope, label, "TextColor3", badge.from(function(current: Badge)
		return if current.picked then WHITE else BLACK
	end))

	if button:IsA("ImageButton") then
		Bind.authored(scope, button, "ImageColor3", badge.from(function(current: Badge)
			return if current.picked then BLACK else WHITE
		end))
		Bind.authored(scope, button, "ImageTransparency", badge.from(function(current: Badge)
			return if current.chart.entry.locked == true then LOCKED_FADE else 0
		end))
	end

	if stars ~= nil then
		scope:Observer(look):onBind(function()
			local current = peek(look)

			if current ~= nil then
				paintBadgeStars(stars, Values.starsOf(current.chart), current.picked)
			end
		end)
	end
end

local function bindBadges(scope: Scope, root: GuiObject, nodes: Nodes, values: Values.Values, props: Props)
	local frame = UiKit.authored(root, "SongsFrame4", "GuiObject")

	if frame == nil then
		return
	end

	for _, child in frame:GetChildren() do
		if child:IsA("GuiButton") then
			table.insert(nodes.badges, child)
		end
	end

	Bind.props(scope, frame:FindFirstChildOfClass("UIListLayout"), {
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Center,
	})

	local rows = starRows(nodes.badges)

	for order, button in nodes.badges do
		bindBadge(scope, button, rows[button], order, values, props)
	end
end

-- The listed pack's tab wears the first tab's art and the others the second's; a pack with no songs
-- keeps its own, and its tab only answers that the songs are coming.
local function bindTab(
	scope: Scope,
	button: GuiButton,
	pack: number,
	art: { lit: UiKit.ImageState?, resting: UiKit.ImageState? },
	values: Values.Values,
	props: Props
)
	local pop = UiKit.scaleOf(button, "Pop")
	local image = scope:Computed(function(use): UiKit.ImageState?
		if #Values.packSongs(use(values.Songs), pack) == 0 then
			return nil
		end

		return if use(values.Pack) == pack then art.lit else art.resting
	end)

	scope:Observer(image):onBind(function()
		local current = peek(image)

		if current ~= nil then
			UiKit.setImage(button, current)
		end
	end)
	Bind.text(scope, button:FindFirstChildOfClass("TextLabel"), scope:Computed(function(use)
		return if use(values.Soon)[pack] then TAB_SOON_TEXT else nil
	end))
	Button.hydrate(scope, button, { Hover = false })
	Bind.props(scope, button, {
		[OnEvent("MouseEnter")] = function()
			Motion.tween(pop, HOVER_SECONDS, { Scale = TAB_HOVER_SCALE }, Enum.EasingStyle.Back)
			Motion.tween(button, HOVER_SECONDS, { Rotation = TAB_HOVER_TILT }, Enum.EasingStyle.Back)
		end,
		[OnEvent("MouseLeave")] = function()
			Motion.tween(pop, HOVER_SECONDS, { Scale = 1 })
			Motion.tween(button, HOVER_SECONDS, { Rotation = 0 })
		end,
		[OnEvent("MouseButton1Down")] = function()
			Motion.tween(pop, PRESS_SECONDS, { Scale = PRESS_SCALE })
		end,
		[OnEvent("Activated")] = function()
			Motion.tween(pop, Motion.PopSeconds, { Scale = TAB_HOVER_SCALE }, Enum.EasingStyle.Back)
			props.OnTab(pack)
		end,
	})
end

local function bindTabs(scope: Scope, root: GuiObject, nodes: Nodes, values: Values.Values, props: Props)
	local frame = UiKit.authored(root, "SongsFrame2", "GuiObject")

	if frame == nil then
		return
	end

	local childOrder: { [Instance]: number } = {}

	for index, child in frame:GetChildren() do
		if child:IsA("GuiButton") then
			table.insert(nodes.tabs, child)
			childOrder[child] = index
		end
	end

	-- In the order the list layout shows them, which for equal LayoutOrders is
	-- the Explorer's, not the names'.
	table.sort(nodes.tabs, function(a, b)
		if a.LayoutOrder ~= b.LayoutOrder then
			return a.LayoutOrder < b.LayoutOrder
		end

		return childOrder[a] < childOrder[b]
	end)

	local first, second = nodes.tabs[1], nodes.tabs[2]
	local art = {
		lit = if first ~= nil and first:IsA("ImageButton") then UiKit.imageState(first) else nil,
		resting = if second ~= nil and second:IsA("ImageButton") then UiKit.imageState(second) else nil,
	}

	for pack, button in nodes.tabs do
		bindTab(scope, button, pack, art, values, props)
	end
end

local function bindInfo(scope: Scope, nodes: Nodes, values: Values.Values)
	Bind.text(scope, nodes.info, scope:Computed(function(use): string
		local launched = use(values.Launched)
		local pick = use(values.Pick)

		if launched ~= nil then
			return READY_TEXT .. " - " .. Values.label(launched)
		elseif pick == nil then
			return ""
		end

		local song = pick.song

		return (if song.artist ~= "" then song.artist .. " - " else "") .. ("%d BPM"):format(song.bpm)
	end))
end

-- The highlighted chart's best run, or its goal and length before there is one.
local function bindBest(scope: Scope, nodes: Nodes, values: Values.Values)
	local entry = scope:Computed(function(use): any
		local pick = use(values.Pick)

		return if pick ~= nil then pick.chart.entry else nil
	end)
	local best = Bind.under(scope, nodes.bestPanel, entry)

	best.text("BestLabel", function(chart: any)
		return if Values.hasBest(chart) then "BEST" else "GOAL"
	end)
	best.text("ALabel", function(chart: any)
		return if Values.hasBest(chart) and type(chart.bestRank) == "string" then chart.bestRank else "-"
	end)
	best.text("ComboLabel", function(chart: any)
		return if Values.hasBest(chart) and tonumber(chart.bestCombo) ~= nil
			then ("COMBO %d"):format(chart.bestCombo)
			else Values.length(chart.durationSeconds)
	end)
	best.text("ClearLabel", function(chart: any)
		return if chart.locked == true then "LOCKED" elseif Values.hasBest(chart) then "CLEAR" else "NEW"
	end)
	Bind.text(scope, UiKit.authored(nodes.bestPanel, "BestpanelLabel", "TextLabel"), scope:Computed(function(use)
		local score = use(values.Score)

		if use(entry) == nil then
			return nil
		end

		return if score ~= nil then Format.commas(score) else "-"
	end))
end

local function bindButtons(scope: Scope, root: GuiObject, nodes: Nodes, values: Values.Values, props: Props)
	local backButton = nodes.backButton

	Button.hydrate(scope, nodes.continueButton, { Hover = false, OnActivated = props.OnContinue })
	Bind.props(scope, nodes.continueButton, {
		[OnEvent("MouseEnter")] = function()
			props.OnContinueHover(true)
		end,
		[OnEvent("MouseLeave")] = function()
			props.OnContinueHover(false)
		end,
	})
	Button.hydrate(scope, backButton, { Hover = false, OnActivated = props.OnBack })
	-- Touch has no key to reopen the picker, so it never closes there.
	Bind.authored(scope, backButton, "Visible", scope:Computed(function(use)
		local touch = use(values.Touch)

		return if touch ~= nil then not touch else nil
	end))

	if backButton ~= nil then
		local pop = UiKit.scaleOf(backButton, "Pop")

		Bind.props(scope, backButton, {
			[OnEvent("MouseEnter")] = function()
				Motion.tween(pop, HOVER_SECONDS, { Scale = BACK_HOVER_SCALE }, Enum.EasingStyle.Back)
			end,
			[OnEvent("MouseLeave")] = function()
				Motion.tween(pop, HOVER_SECONDS, { Scale = 1 })
			end,
		})
	end

	Button.hydrate(scope, UiKit.authored(root, "SetlistButton", "GuiButton"), { OnActivated = props.OnSetlist })
end

-- What the beat moves: SELECT's letters, the preview's bars, and the background's marquees and stars.
local function findMovers(root: GuiObject, nodes: Nodes)
	local select = root:FindFirstChild("SongsFrame3")
	local visualizer = UiKit.authored(root, "SongsPanel2.Visualizer", "GuiObject")
	local fx = UiKit.authored(nodes.background, "BackgroundFx", "GuiObject")

	if select ~= nil then
		for _, child in select:GetChildren() do
			if child:IsA("GuiObject") then
				table.insert(nodes.selectLetters, child)
			end
		end

		table.sort(nodes.selectLetters, byLayout)
	end

	if visualizer ~= nil then
		for _, child in visualizer:GetChildren() do
			if child:IsA("GuiObject") and child.Name == "Bar" then
				table.insert(nodes.bars, child)
			end
		end

		table.sort(nodes.bars, function(a, b)
			return a.Position.X.Scale < b.Position.X.Scale
		end)
	end

	if fx ~= nil then
		for _, child in fx:GetChildren() do
			if child:IsA("GuiObject") and child.Name == "Marquee" then
				table.insert(nodes.marquees, child)
			elseif child:IsA("GuiObject") and child.Name == "Sparkle" then
				table.insert(nodes.sparkles, child)
			end
		end

		table.sort(nodes.marquees, byLayout)
		table.sort(nodes.sparkles, byLayout)
	end
end

-- The song picker, authored in the Songs template: one row per song, a badge per chart of the
-- highlighted one, a tab per pack, and the highlighted chart's info and best beside them.
function FusionTemplate.Window(scope: Scope, gui: ScreenGui?, values: Values.Values, props: Props): Nodes
	local root = UiKit.authored(gui, "Songs", "GuiObject")
	local list = UiKit.authored(root, "Holder.HolderFrame.HolderframeList", "ScrollingFrame")
	local infoPanel = UiKit.authored(root, "EncoreOriginalBpmPanel", "GuiObject")
	local nodes: Nodes = {
		root = root,
		background = UiKit.authored(root, "SongsPanel", "ImageLabel"),
		backdrop = UiKit.authored(root, "Backdrop", "GuiObject"),
		backdropGradient = UiKit.authored(root, "Backdrop.UIGradient", "UIGradient"),
		list = list,
		rowTemplate = UiKit.authored(list, "SongButton", "GuiButton"),
		selectedTemplate = UiKit.authored(list, "SongButton2", "GuiButton"),
		titleFrame = UiKit.authored(root, "SongsFrame", "GuiObject"),
		tileTemplates = {},
		info = UiKit.authored(infoPanel, "EncoreOriginalBpmLabel", "TextLabel"),
		infoPanel = infoPanel,
		bestPanel = UiKit.authored(root, "BestPanel", "GuiObject"),
		preview = UiKit.authored(root, "SongsPanel2", "GuiObject"),
		previewLabel = UiKit.authored(root, "SongsPanel2.PreviewLabel", "TextLabel"),
		songTag = UiKit.authored(root, "ASongPanel", "GuiObject"),
		continueButton = UiKit.authored(root, "ContinueButton", "GuiButton"),
		backButton = UiKit.authored(root, "BackButton", "GuiButton"),
		badges = {},
		tabs = {},
		selectLetters = {},
		bars = {},
		marquees = {},
		sparkles = {},
	}

	if root == nil then
		return nodes
	end

	Bind.props(scope, root, { Visible = values.Shown })
	bindList(scope, nodes)
	bindTitleFrame(scope, nodes)
	bindBadges(scope, root, nodes, values, props)
	bindTabs(scope, root, nodes, values, props)
	bindInfo(scope, nodes, values)
	bindBest(scope, nodes, values)
	bindButtons(scope, root, nodes, values, props)
	findMovers(root, nodes)

	return nodes
end

-- One of a song's rows: its number, title and BPM (or what unlocks it), its best rank, and its
-- chart's stars, pink on the highlighted row. A locked song is tinted and faded.
local function fillRow(
	scope: Scope,
	row: GuiButton,
	pick: Fusion.Computed<Values.Pick?>,
	number: number,
	highlighted: boolean
)
	local entry = scope:Computed(function(use): any
		local current = use(pick)

		return if current ~= nil then current.chart.entry else nil
	end)
	local locked = scope:Computed(function(use): boolean?
		local current = use(entry)

		return if current ~= nil then current.locked == true else nil
	end)
	local ranked = scope:Computed(function(use): boolean?
		local current = use(entry)

		return if current ~= nil then type(current.bestRank) == "string" and current.bestRank ~= "" else nil
	end)
	local stars = scope:Computed(function(use): number?
		local current = use(pick)

		return if current ~= nil then Values.starsOf(current.chart) else nil
	end)
	local fade = either(scope, locked, LOCKED_FADE, 0)
	local rank = row:FindFirstChild("APanel")
	local rankLabel = if rank ~= nil then rank:FindFirstChildOfClass("TextLabel") else nil
	local title = row:FindFirstChild("SongLabel")
	local lit = if highlighted then PINK else WHITE
	local unlit = if highlighted then SELECTED_STAR_OFF else ROW_STAR_OFF

	Bind.props(scope, childLabel(row, hasGradient), { Text = ("%02d"):format(number) })
	LineFit.bind(scope, if title ~= nil and title:IsA("TextLabel") then title else nil, scope:Computed(function(use)
		local current = use(pick)

		return if current ~= nil then current.song.title else nil
	end))
	LineFit.bind(scope, childLabel(row, isBpmLine), scope:Computed(function(use): string?
		local current = use(pick)

		if current == nil then
			return nil
		end

		local chart = current.chart.entry

		return if chart.locked == true
			then string.upper(tostring(chart.requirementText or "LOCKED"))
			else ("%d BPM"):format(current.song.bpm)
	end))

	if rankLabel ~= nil then
		Bind.text(scope, rankLabel, scope:Computed(function(use): string?
			local current = use(entry)

			if current == nil then
				return nil
			end

			return if type(current.bestRank) == "string" and current.bestRank ~= "" then current.bestRank else "-"
		end))
		Bind.authored(scope, rankLabel, "TextColor3", either(scope, ranked, rankLabel.TextColor3, EMPTY_RANK_TEXT))
	end

	if rank ~= nil and rank:IsA("ImageLabel") then
		Bind.authored(scope, rank, "ImageTransparency", either(scope, ranked, 0, EMPTY_RANK_FADE))
	end

	if row:IsA("ImageButton") then
		Bind.authored(scope, row, "ImageColor3", either(scope, locked, LOCKED_TINT, WHITE))
		Bind.authored(scope, row, "ImageTransparency", fade)
	end

	for _, part in row:GetChildren() do
		if part:IsA("Frame") then
			for place, star in starsIn(part) do
				Bind.authored(scope, star, "ImageColor3", scope:Computed(function(use)
					local count = use(stars)

					return if count == nil then nil elseif place <= count then lit else unlit
				end))
			end
		end
	end

	for _, label in row:GetDescendants() do
		if label:IsA("TextLabel") then
			Bind.authored(scope, label, "TextTransparency", fade)
		end
	end
end

-- A song's pair of rows, bound to the song listed in its place: the plain one picks it, and the
-- highlighted one confirms it.
function FusionTemplate.Row(
	scope: Scope,
	normal: GuiButton,
	selected: GuiButton,
	index: number,
	values: Values.Values,
	props: RowProps
): Row
	local pick = scope:Computed(function(use): Values.Pick?
		local song = use(values.Listed)[index]

		return if song ~= nil then Values.pickOf(song, use(values.Picks)) else nil
	end)
	local highlighted = scope:Computed(function(use)
		return use(values.Selected) == index
	end)
	local normalScale = UiKit.scaleOf(normal, "Pop")
	local title = normal:FindFirstChild("SongLabel")
	local titleLabel = if title ~= nil and title:IsA("TextLabel") then title else nil
	local titleColor = if titleLabel ~= nil then titleLabel.TextColor3 else WHITE
	local number = childLabel(selected, hasGradient)
	local starScales = {}

	for _, part in selected:GetChildren() do
		if part:IsA("Frame") then
			for _, star in starsIn(part) do
				table.insert(starScales, UiKit.scaleOf(star, "Twinkle"))
			end
		end
	end

	fillRow(scope, normal, pick, index, false)
	fillRow(scope, selected, pick, index, true)
	Button.hydrate(scope, normal, { Hover = false, OnActivated = props.OnPick })
	Bind.props(scope, normal, {
		Visible = scope:Computed(function(use)
			return not use(highlighted)
		end),
		[OnEvent("MouseEnter")] = function()
			Motion.tween(normalScale, HOVER_SECONDS, { Scale = HOVER_SCALE }, Enum.EasingStyle.Back)

			if titleLabel ~= nil then
				Motion.tween(titleLabel, HOVER_SECONDS, { TextColor3 = HOVER_TINT })
			end
		end,
		[OnEvent("MouseButton1Down")] = function()
			Motion.tween(normalScale, PRESS_SECONDS, { Scale = PRESS_SCALE })
		end,
		[OnEvent("MouseLeave")] = function()
			Motion.tween(normalScale, HOVER_SECONDS, { Scale = 1 })

			if titleLabel ~= nil then
				Motion.tween(titleLabel, HOVER_SECONDS, { TextColor3 = titleColor })
			end
		end,
	})
	Bind.props(scope, selected, {
		Visible = highlighted,
		[OnEvent("Activated")] = props.OnConfirm,
	})

	return {
		normal = normal,
		selected = selected,
		normalScale = normalScale,
		selectedScale = UiKit.scaleOf(selected, "Pop"),
		numberGradient = if number ~= nil then number:FindFirstChildOfClass("UIGradient") else nil,
		starScales = starScales,
	}
end

return FusionTemplate
