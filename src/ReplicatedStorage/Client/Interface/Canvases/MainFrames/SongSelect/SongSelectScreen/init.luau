--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Signal = require(Shared.Utility.Signal)
local TickClock = require(Shared.Utility.TickClock)
local BeatLoop = require(script.BeatLoop)
local FusionTemplate = require(script.FusionTemplate)
local Motion = require(script.Motion)
local Title = require(script.Title)
local Values = require(script.Values)
local Device = require(Client.Interface.Utils.Device)
local UiKit = require(Client.Interface.Utils.UiKit)

local peek = Fusion.peek

local SLIDE_DISTANCE = 0.6
local OPEN_SECONDS = 0.5
local CLOSE_SECONDS = 0.2
local SLIDE_STAGGER = 0.05
local FADE_SECONDS = 0.25
local ROW_STAGGER = 0.035
local BADGE_SMALL = 1.9
-- The picked badge grows, but stays clear of the bars above and below it.
local BADGE_BIG = 2.3
local BADGE_SECONDS = 0.22
local CONFIRM_PRESS = 0.9
-- The best panel counts up to a new score rather than jumping to it.
local COUNT_SECONDS = 0.45
local LAUNCH_SECONDS = 0.45
local LAUNCH_TITLE_SCALE = 1.45
local LAUNCH_TITLE_Y = 0.44
local LAUNCH_INFO_Y = 0.6
-- The cover holds at least this long, so a quick server still shows the launch,
-- and gives up after the timeout if the run never starts.
local LAUNCH_HOLD_SECONDS = 0.8
local LAUNCH_TIMEOUT_SECONDS = 10
-- The run starts: the screen leans in, the title's tiles burst away one after
-- another, and the picker fades through to the stage.
local REVEAL_SECONDS = 0.55
local REVEAL_ZOOM = 1.08
-- A new song deals its right side in again, panel by panel.
local SWAP_DISTANCE = 0.05
local SWAP_STAGGER = 0.045
local SWAP_PANELS = { "SongsPanel2", "EncoreOriginalBpmPanel", "SongsFrame4", "BestPanel" }
local TAB_SHAKE_DEGREES = 8
local TAB_SOON_SECONDS = 1.2
local LOADING_TITLE = "LOADING"

type Scope = Fusion.Scope<typeof(Fusion)>
-- A panel and where it rests, entering from the side of the screen it is nearest.
type Slide = { object: GuiObject, home: UDim2, side: number }
-- What fades out when the run starts, and the transparency it comes back to for the next open.
type Fade = { object: Instance, property: string, value: number }

type Fields = {
	scope: Scope,
	values: Values.Values,
	nodes: FusionTemplate.Nodes,
	title: Title.Title,
	beat: BeatLoop.BeatLoop,
	gui: ScreenGui?,
	-- The listed pack's rows, bound in a scope of their own build.
	rowScope: Scope?,
	rows: { FusionTemplate.Row },
	-- Which songs the rows were built for, so a refresh of the same list keeps them.
	signature: string,
	-- The row last shown highlighted, so a newly highlighted one pops in.
	shownRow: number?,
	slides: { Slide },
	homes: { [GuiObject]: UDim2 },
	fades: { Fade },
	letterPops: { UIScale },
	counter: NumberValue,
	counterTween: Tween?,
	continueHover: boolean,
	badgeHover: number?,
	launchScale: UIScale?,
	zoom: UIScale?,
	open: boolean,
	launching: boolean,
	launchedAt: number,
	closeToken: number,
	audioState: (() -> (number?, number))?,
	Chosen: Signal.Signal<number>,
	BackAsked: Signal.Signal<>,
	SetlistAsked: Signal.Signal<>,
	Focused: Signal.Signal<number>,
}

-- The song picker: the catalog lists every chart on its own, and the picker groups them into one
-- row per song and one badge per chart. Drawing only; LobbyController feeds it the catalog.
local SongSelectScreen = {}
SongSelectScreen.__index = SongSelectScreen

export type SongSelectScreen = typeof(setmetatable({} :: Fields, SongSelectScreen))

local function offside(slide: Slide): UDim2
	local home = slide.home

	return UDim2.new(home.X.Scale + SLIDE_DISTANCE * slide.side, home.X.Offset, home.Y.Scale, home.Y.Offset)
end

local function leave(object: Instance, goal: { [string]: any }, seconds: number)
	Motion.tween(object, seconds, goal, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
end

local function slideOut(slide: Slide)
	leave(slide.object, { Position = offside(slide) }, CLOSE_SECONDS)
end

function SongSelectScreen.new(gui: ScreenGui?): SongSelectScreen
	local scope = Fusion.scoped(Fusion)
	local values = Values.new(scope)
	local counter = Instance.new("NumberValue")
	local fields = {
		scope = scope,
		values = values,
		gui = gui,
		rowScope = nil,
		rows = {},
		signature = "",
		shownRow = nil,
		slides = {},
		homes = {},
		fades = {},
		letterPops = {},
		counter = counter,
		counterTween = nil,
		continueHover = false,
		badgeHover = nil,
		launchScale = nil,
		zoom = nil,
		open = false,
		launching = false,
		launchedAt = 0,
		closeToken = 0,
		audioState = nil,
		Chosen = Signal.new(),
		BackAsked = Signal.new(),
		SetlistAsked = Signal.new(),
		Focused = Signal.new(),
	}
	local self = setmetatable(fields :: any, SongSelectScreen) :: SongSelectScreen

	table.insert(scope, counter)
	self.nodes = FusionTemplate.Window(scope, gui, values, {
		OnContinue = function()
			self:confirm()
		end,
		OnContinueHover = function(hovered: boolean)
			self.continueHover = hovered
		end,
		OnBack = function()
			self.BackAsked:Fire()
		end,
		OnSetlist = function()
			self.SetlistAsked:Fire()
		end,
		OnBadge = function(order: number)
			local pick = peek(values.Pick)
			local chart = if pick ~= nil then pick.song.charts[order] else nil

			if chart ~= nil then
				self:_pickDifficulty(chart.difficulty)
			end
		end,
		OnBadgeHover = function(order: number, hovered: boolean)
			if hovered then
				self.badgeHover = order
			elseif self.badgeHover == order then
				self.badgeHover = nil
			end
		end,
		OnTab = function(pack: number)
			if #Values.packSongs(peek(values.Songs), pack) > 0 then
				self:_setPack(pack)
			else
				self:_tabSoon(pack)
			end
		end,
	})

	local nodes = self.nodes

	self.title = Title.new(scope, nodes.titleFrame, nodes.tileTemplates)
	self.beat = BeatLoop.new({
		continueButton = nodes.continueButton,
		preview = nodes.preview,
		previewLabel = nodes.previewLabel,
		songTag = nodes.songTag,
		backdropGradient = nodes.backdropGradient,
		badges = nodes.badges,
		selectLetters = nodes.selectLetters,
		marquees = nodes.marquees,
		sparkles = nodes.sparkles,
		bars = nodes.bars,
		panels = { nodes.infoPanel, nodes.bestPanel, nodes.continueButton },
		title = self.title,
	}, function()
		return self:_beatNow()
	end)

	local root = nodes.root

	if gui == nil or root == nil then
		return self
	end

	-- The picker keeps its own state across respawns, as the run HUD does.
	gui.ResetOnSpawn = false
	self.launchScale = if nodes.titleFrame ~= nil then UiKit.scaleOf(nodes.titleFrame, "Launch") else nil
	self.zoom = UiKit.scaleOf(root, "Zoom")
	self:_bindSlides(root)
	self:_bindFades()
	table.insert(
		scope,
		counter.Changed:Connect(function(value: number)
			values.Score:set(value)
		end)
	)
	table.insert(
		scope,
		gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			self:_coverScreen()
			self.title:fit()
		end)
	)

	return self
end

-- Each panel slides from the edge nearest where the designer put it.
function SongSelectScreen._bindSlides(self: SongSelectScreen, root: GuiObject)
	local nodes = self.nodes

	for _, child in root:GetChildren() do
		if child:IsA("GuiObject") and child ~= nodes.background and child ~= nodes.backdrop then
			table.insert(self.slides, {
				object = child,
				home = child.Position,
				side = if child.Position.X.Scale < 0.5 then -1 else 1,
			})
			self.homes[child] = child.Position
		end
	end

	for _, letter in nodes.selectLetters do
		table.insert(self.letterPops, UiKit.scaleOf(letter, "Pop"))
	end
end

function SongSelectScreen._bindFades(self: SongSelectScreen)
	local nodes = self.nodes
	local fx = if nodes.background ~= nil then nodes.background:FindFirstChild("BackgroundFx") else nil
	local parts: { Instance } = if fx ~= nil then fx:GetDescendants() else {}

	local function add(object: Instance?, property: string)
		if object ~= nil then
			table.insert(self.fades, { object = object, property = property, value = (object :: any)[property] })
		end
	end

	add(nodes.background, "ImageTransparency")
	add(nodes.backdrop, "BackgroundTransparency")
	add(nodes.info, "TextTransparency")

	if nodes.infoPanel ~= nil and nodes.infoPanel:IsA("ImageLabel") then
		add(nodes.infoPanel, "ImageTransparency")
	end

	for _, part in parts do
		if part:IsA("TextLabel") then
			add(part, "TextTransparency")
		elseif part:IsA("ImageLabel") then
			add(part, "ImageTransparency")
		end
	end
end

function SongSelectScreen._beatNow(self: SongSelectScreen): BeatLoop.Beat
	local pick = peek(self.values.Pick)
	local beats, loudness = nil, 0

	if self.audioState ~= nil then
		beats, loudness = self.audioState()
	end

	return {
		bpm = if pick ~= nil then pick.song.bpm else Values.DefaultBpm,
		picked = if pick ~= nil then pick.picked else nil,
		lit = if pick ~= nil then Values.starsOf(pick.chart) else 0,
		row = if pick ~= nil then self.rows[peek(self.values.Selected)] else nil,
		continueHover = self.continueHover,
		badgeHover = self.badgeHover,
		launching = self.launching,
		beats = beats,
		loudness = loudness,
	}
end

function SongSelectScreen._coverScreen(self: SongSelectScreen)
	local gui = self.gui
	local layers: { GuiObject? } = { self.nodes.backdrop, self.nodes.background }

	if gui == nil then
		return
	end

	for _, layer in layers do
		if layer ~= nil then
			layer.AnchorPoint = Vector2.zero
			UiKit.coverScreen(layer, gui)
		end
	end
end

function SongSelectScreen.applyLayout(self: SongSelectScreen, _isSmall: boolean)
	self.values.Touch:set(Device.isTouch())
	self:_coverScreen()
end

function SongSelectScreen.bindChosen(self: SongSelectScreen, callback: (index: number) -> ())
	self.Chosen:Connect(callback)
end

function SongSelectScreen.bindBack(self: SongSelectScreen, callback: () -> ())
	self.BackAsked:Connect(callback)
end

function SongSelectScreen.bindSetlist(self: SongSelectScreen, callback: () -> ())
	self.SetlistAsked:Connect(callback)
end

-- provider answers the playing preview's beat on its own grid, or nil, and its loudness.
function SongSelectScreen.bindAudio(self: SongSelectScreen, provider: () -> (number?, number))
	self.audioState = provider
end

-- callback hears the catalog index of each chart the picker highlights.
function SongSelectScreen.bindFocused(self: SongSelectScreen, callback: (index: number) -> ())
	self.Focused:Connect(callback)
end

function SongSelectScreen._focus(self: SongSelectScreen)
	local pick = peek(self.values.Pick)

	if pick ~= nil and self.open then
		self.Focused:Fire(pick.chart.index)
	end
end

function SongSelectScreen.isVisible(self: SongSelectScreen): boolean
	return self.open
end

function SongSelectScreen._setPick(self: SongSelectScreen, song: Values.Song, chartIndex: number)
	local picks = table.clone(peek(self.values.Picks))

	picks[song.id] = chartIndex
	self.values.Picks:set(picks)
end

function SongSelectScreen.show(self: SongSelectScreen, entries: any)
	local values = self.values

	if self.nodes.root == nil then
		return
	end

	local songs = Values.groupSongs(if type(entries) == "table" then entries else {})
	local kept: { [string]: number } = {}
	local picks: { [string]: number } = {}
	local pack = peek(values.Pack)
	local opening = not self.open

	for _, song in peek(values.Songs) do
		kept[song.id] = Values.pickOf(song, peek(values.Picks)).picked
	end

	for _, song in songs do
		picks[song.id] = math.clamp(kept[song.id] or song.opens, 1, #song.charts)
	end

	if #Values.packSongs(songs, pack) == 0 and songs[1] ~= nil then
		pack = songs[1].pack
	end

	values.Picks:set(picks)
	values.Songs:set(songs)
	values.Pack:set(pack)
	self:_useSongs()
	self.open = true
	self.closeToken += 1
	values.Launched:set(nil)
	values.Shown:set(true)

	if opening then
		self:_playOpen()
	end

	self:_refresh(opening)
	self.beat:start()
end

function SongSelectScreen.hide(self: SongSelectScreen)
	local root = self.nodes.root

	if root ~= nil and self.launching then
		local token = self.closeToken

		TickClock.Delay(math.max(LAUNCH_HOLD_SECONDS - (os.clock() - self.launchedAt), 0), function()
			if self.closeToken == token then
				self:_reveal()
			end
		end)

		return
	end

	if root == nil or not self.open then
		return
	end

	self.open = false
	self.closeToken += 1

	local token = self.closeToken
	local background = self.nodes.background

	for _, slide in self.slides do
		slideOut(slide)
	end

	if background ~= nil then
		leave(background, { ImageTransparency = 1 }, CLOSE_SECONDS)
	end

	TickClock.Delay(CLOSE_SECONDS, function()
		if self.closeToken == token then
			self.values.Shown:set(false)
			self.beat:stop()
		end
	end)
end

-- A song was picked: everything but its title clears away, the title grows in
-- the middle and holds the screen until the run starts and hide() reveals it.
function SongSelectScreen.launch(self: SongSelectScreen)
	local nodes = self.nodes
	local pick = peek(self.values.Pick)

	if nodes.root == nil or not self.open then
		return
	end

	self.open = false
	self.launching = true
	self.launchedAt = os.clock()
	self.closeToken += 1

	if pick ~= nil then
		self.values.Launched:set(pick.chart.difficulty)
	end

	local token = self.closeToken

	for _, slide in self.slides do
		local object = slide.object

		if object == nodes.titleFrame or object == nodes.infoPanel then
			local y = if object == nodes.titleFrame then LAUNCH_TITLE_Y else LAUNCH_INFO_Y

			Motion.tween(object, LAUNCH_SECONDS, { Position = UDim2.fromScale(0.5, y) }, Enum.EasingStyle.Back)
		else
			slideOut(slide)
		end
	end

	if self.launchScale ~= nil then
		Motion.tween(self.launchScale, LAUNCH_SECONDS, { Scale = LAUNCH_TITLE_SCALE }, Enum.EasingStyle.Back)
	end

	self.title:wave(LAUNCH_SECONDS)
	TickClock.Delay(LAUNCH_TIMEOUT_SECONDS, function()
		if self.closeToken == token and self.launching then
			self:_reveal()
		end
	end)
end

-- The launch cover sweeps off onto the stage.
function SongSelectScreen._reveal(self: SongSelectScreen)
	if self.nodes.root == nil or not self.launching then
		return
	end

	self.launching = false
	self.closeToken += 1

	local token = self.closeToken

	-- The fade owns every transparency from here, so the beat loop stops.
	self.beat:stop()

	if self.zoom ~= nil then
		Motion.tween(self.zoom, REVEAL_SECONDS, { Scale = REVEAL_ZOOM }, Enum.EasingStyle.Quad)
	end

	local seconds = self.title:burst(REVEAL_SECONDS)

	for _, fade in self.fades do
		leave(fade.object, { [fade.property] = 1 }, REVEAL_SECONDS)
	end

	TickClock.Delay(seconds, function()
		if self.closeToken ~= token then
			return
		end

		self.values.Shown:set(false)

		if self.launchScale ~= nil then
			self.launchScale.Scale = 1
		end

		if self.zoom ~= nil then
			self.zoom.Scale = 1
		end

		for _, fade in self.fades do
			(fade.object :: any)[fade.property] = fade.value
		end
	end)
end

-- index is the catalog entry the lobby last played; the picker opens on its song and chart.
function SongSelectScreen.setSelected(self: SongSelectScreen, index: number?)
	local values = self.values

	if index == nil then
		return
	end

	for _, song in peek(values.Songs) do
		for chartIndex, chart in song.charts do
			if chart.index ~= index then
				continue
			end

			self:_setPick(song, chartIndex)

			if song.pack ~= peek(values.Pack) then
				values.Pack:set(song.pack)
				self:_useSongs()
			end

			self:_select(table.find(peek(values.Listed), song) or 1, false)
			return
		end
	end
end

function SongSelectScreen.moveSong(self: SongSelectScreen, delta: number)
	local count = #peek(self.values.Listed)

	if self.open and count > 0 then
		self:_select((peek(self.values.Selected) - 1 + delta) % count + 1, true)
	end
end

function SongSelectScreen.moveDifficulty(self: SongSelectScreen, delta: number)
	local pick = peek(self.values.Pick)

	if self.open and pick ~= nil then
		local picked = math.clamp(pick.picked + delta, 1, #pick.song.charts)
		self:_pickDifficulty(pick.song.charts[picked].difficulty)
	end
end

function SongSelectScreen.confirm(self: SongSelectScreen)
	local pick = peek(self.values.Pick)
	local continueButton = self.nodes.continueButton

	if not self.open or pick == nil then
		return
	end

	if continueButton ~= nil then
		local press = UiKit.scaleOf(continueButton, "Beat")

		press.Scale = CONFIRM_PRESS
		Motion.tween(press, Motion.PopSeconds, { Scale = 1 }, Enum.EasingStyle.Back)
	end

	self.Chosen:Fire(pick.chart.index)
end

function SongSelectScreen._buildRows(self: SongSelectScreen, count: number)
	local nodes = self.nodes
	local list, rowTemplate, selectedTemplate = nodes.list, nodes.rowTemplate, nodes.selectedTemplate

	if self.rowScope ~= nil then
		Fusion.doCleanup(self.rowScope)
	end

	local rowScope = self.scope:innerScope()

	self.rowScope = rowScope
	self.rows = {}
	self.shownRow = nil

	if list == nil or rowTemplate == nil or selectedTemplate == nil then
		return
	end

	for index = 1, count do
		local normal = rowTemplate:Clone() :: GuiButton
		local selected = selectedTemplate:Clone() :: GuiButton

		normal.Name = "Song" .. index
		selected.Name = "Song" .. index .. "Selected"
		normal.LayoutOrder = index
		selected.LayoutOrder = index
		table.insert(rowScope, normal)
		table.insert(rowScope, selected)
		self.rows[index] = FusionTemplate.Row(rowScope, normal, selected, index, self.values, {
			OnPick = function()
				self:_select(index, true)
			end,
			OnConfirm = function()
				self:confirm()
			end,
		})
		normal.Parent = list
		selected.Parent = list
	end
end

-- Lists the open pack's songs, rebuilding the rows only when they changed.
function SongSelectScreen._useSongs(self: SongSelectScreen)
	local values = self.values
	local songs = peek(values.Listed)
	local ids = { tostring(peek(values.Pack)) }

	for _, song in songs do
		table.insert(ids, song.id .. ":" .. #song.charts)
	end

	local signature = table.concat(ids, ",")

	if signature ~= self.signature then
		self.signature = signature
		self:_buildRows(#songs)
	end

	values.Selected:set(math.clamp(peek(values.Selected), 1, math.max(#songs, 1)))
end

function SongSelectScreen._setPack(self: SongSelectScreen, pack: number)
	local values = self.values

	if pack == peek(values.Pack) or not self.open then
		return
	end

	values.Pack:set(pack)
	values.Selected:set(1)
	self:_useSongs()
	self:_refresh(true)
	self:_dealRight()

	for index, row in self.rows do
		Motion.popIn(row.normalScale, index * ROW_STAGGER)
	end
end

-- A tab whose pack has no songs yet shakes and answers that they are coming.
function SongSelectScreen._tabSoon(self: SongSelectScreen, pack: number)
	local values = self.values
	local button = self.nodes.tabs[pack]

	if button == nil or peek(values.Soon)[pack] then
		return
	end

	local soon = table.clone(peek(values.Soon))

	soon[pack] = true
	values.Soon:set(soon)
	button.Rotation = TAB_SHAKE_DEGREES
	Motion.tween(button, Motion.PopSeconds, { Rotation = 0 }, Enum.EasingStyle.Elastic)
	TickClock.Delay(TAB_SOON_SECONDS, function()
		local after = table.clone(peek(values.Soon))

		after[pack] = nil
		values.Soon:set(after)
	end)
end

function SongSelectScreen._select(self: SongSelectScreen, index: number, animate: boolean)
	local values = self.values

	if peek(values.Listed)[index] == nil then
		return
	end

	local changed = index ~= peek(values.Selected)

	values.Selected:set(index)

	if self.open then
		self:_refresh(animate and changed)

		if animate and changed then
			self:_dealRight()
		end
	end
end

-- The right side's panels come in again from the right, one after another.
function SongSelectScreen._dealRight(self: SongSelectScreen)
	local root = self.nodes.root

	if root == nil then
		return
	end

	for order, name in SWAP_PANELS do
		local panel = root:FindFirstChild(name)
		local home = if panel ~= nil and panel:IsA("GuiObject") then self.homes[panel] else nil

		if panel ~= nil and panel:IsA("GuiObject") and home ~= nil then
			local delay = (order - 1) * SWAP_STAGGER

			panel.Position = home + UDim2.fromScale(SWAP_DISTANCE, 0)
			Motion.tween(panel, Motion.PopSeconds, { Position = home }, Enum.EasingStyle.Back, nil, delay)
		end
	end
end

function SongSelectScreen._pickDifficulty(self: SongSelectScreen, difficulty: string)
	local pick = peek(self.values.Pick)

	if pick == nil then
		return
	end

	for chartIndex, chart in pick.song.charts do
		if chart.difficulty == difficulty and chartIndex ~= pick.picked then
			self:_setPick(pick.song, chartIndex)
			self:_sizeBadges(true)
			self:_countBest()
			self:_focus()
			return
		end
	end
end

function SongSelectScreen._refresh(self: SongSelectScreen, animate: boolean)
	local pick = peek(self.values.Pick)

	self:_popRows(animate)
	self.title:set(if pick ~= nil then pick.song.title else LOADING_TITLE, animate)
	self:_sizeBadges(animate)
	self:_countBest()
	task.defer(function()
		self:_scrollToSelected()
	end)
	self:_focus()
end

-- The newly highlighted row pops in, and the one it replaces comes back at rest.
function SongSelectScreen._popRows(self: SongSelectScreen, animate: boolean)
	local selected = peek(self.values.Selected)

	for index, row in self.rows do
		local isSelected = index == selected
		local wasSelected = index == self.shownRow

		if isSelected and (animate or not wasSelected) then
			Motion.popIn(row.selectedScale, 0)
		elseif not isSelected and wasSelected then
			row.normalScale.Scale = 1
		end
	end

	self.shownRow = selected
end

function SongSelectScreen._sizeBadges(self: SongSelectScreen, animate: boolean)
	local pick = peek(self.values.Pick)

	if pick == nil then
		return
	end

	for order, button in self.nodes.badges do
		local size = if order == pick.picked then BADGE_BIG else BADGE_SMALL

		if pick.song.charts[order] == nil then
			continue
		elseif animate then
			Motion.tween(button, BADGE_SECONDS, { Size = UDim2.fromScale(size, size) }, Enum.EasingStyle.Back)
		else
			button.Size = UDim2.fromScale(size, size)
		end
	end
end

function SongSelectScreen._countBest(self: SongSelectScreen)
	local pick = peek(self.values.Pick)

	if pick == nil then
		return
	end

	if self.counterTween ~= nil then
		self.counterTween:Cancel()
		self.counterTween = nil
	end

	local score = Values.scoreOf(pick.chart.entry)

	if score == nil then
		self.values.Score:set(nil)
		return
	end

	self.values.Score:set(self.counter.Value)
	self.counterTween = Motion.tween(self.counter, COUNT_SECONDS, { Value = score }, Enum.EasingStyle.Quad)
end

function SongSelectScreen._scrollToSelected(self: SongSelectScreen)
	local list = self.nodes.list
	local row = self.rows[peek(self.values.Selected)]

	if list == nil or row == nil or not self.open then
		return
	end

	local target = row.selected
	local top = target.AbsolutePosition.Y - list.AbsolutePosition.Y + list.CanvasPosition.Y
	local wanted = top - (list.AbsoluteSize.Y - target.AbsoluteSize.Y) / 2
	local limit = math.max(list.AbsoluteCanvasSize.Y - list.AbsoluteSize.Y, 0)

	Motion.tween(list, Motion.PopSeconds, { CanvasPosition = Vector2.new(0, math.clamp(wanted, 0, limit)) })
end

function SongSelectScreen._playOpen(self: SongSelectScreen)
	local background = self.nodes.background

	self:_coverScreen()
	self.beat:open()

	if background ~= nil then
		background.ImageTransparency = 1
		Motion.tween(background, FADE_SECONDS, { ImageTransparency = 0 }, Enum.EasingStyle.Quad)
	end

	for order, slide in self.slides do
		slide.object.Position = offside(slide)
		Motion.tween(slide.object, OPEN_SECONDS, { Position = slide.home }, nil, nil, (order % 6) * SLIDE_STAGGER)
	end

	for order, pop in self.letterPops do
		Motion.popIn(pop, 0.1 + order * Motion.TileStagger)
	end

	for index, row in self.rows do
		Motion.popIn(row.normalScale, 0.12 + index * ROW_STAGGER)
	end
end

function SongSelectScreen.Destroy(self: SongSelectScreen)
	self.beat:stop()
	self.Chosen:Destroy()
	self.BackAsked:Destroy()
	self.SetlistAsked:Destroy()
	self.Focused:Destroy()
	Fusion.doCleanup(self.scope)
end

return SongSelectScreen
