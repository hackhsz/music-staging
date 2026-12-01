--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Signal = require(Shared.Utility.Signal)
local FusionTemplate = require(script.FusionTemplate)
local Values = require(script.Values)
local MenuLife = require(Client.Interface.Utils.MenuLife)
local PanelMotion = require(Client.Interface.Utils.PanelMotion)
local UiKit = require(Client.Interface.Utils.UiKit)

local MAX_REVEAL_CARDS = 4
local POP_SECONDS = 0.3
local POP_FROM = 1.4
local POP_NAME = "Pop"
local VINYL_TURN_SECONDS = 3
local CARD_SLIDE = UDim2.fromScale(0.05, 0)
local CARD_SLIDE_SECONDS = 0.16
local LOBBY_AWAY = UDim2.fromScale(0, 0.4)
local LOBBY_IN_SECONDS = 0.45
local LOBBY_IN_DELAY = 0.1
local LOBBY_OUT_SECONDS = 0.2
local MENU_RISE = UDim2.fromScale(0, 0.1)
local MENU_FROM_SCALE = 0.9
local MENU_IN_SECONDS = 0.36
local MENU_OUT_SECONDS = 0.16
local MENU_SCALE_NAME = "Open"

export type Snapshot = Values.Snapshot
export type StageUp = Values.StageUp

type Scope = Fusion.Scope<typeof(Fusion)>

type Fields = {
	scope: Scope,
	values: Values.Values,
	nodes: FusionTemplate.Nodes,
	motion: PanelMotion.PanelMotion,
	-- The board's rows and the reveal's cards, each bound in a scope of their own render.
	rowScope: Scope?,
	cardScope: Scope?,
	lobbyShown: boolean,
	covered: boolean,
	setlistOpen: boolean,
	modeListOpen: boolean,
	lobbyUp: boolean,
	lobbyHome: UDim2?,
	lobbyToken: number,
	menuHome: UDim2?,
	menuDim: number?,
	menuToken: number,
	stageUpRank: number?,
	finishStageUp: (() -> ())?,
	Played: Signal.Signal<string?>,
	AllSongsAsked: Signal.Signal<>,
	ModePicked: Signal.Signal<string>,
	Seen: Signal.Signal<string, number>,
	RoadmapAsked: Signal.Signal<>,
	LobbyShown: Signal.Signal<>,
	SetlistOpened: Signal.Signal<>,
	OpenChanged: Signal.Signal<>,
}

-- The Stages screens: the lobby's mode tile and PLAY, the mode list, the setlist board and the
-- stage-up reveal. Drawing only; the snapshot comes from the server through StagesController.
local StagesScreen = {}
StagesScreen.__index = StagesScreen

export type StagesScreen = typeof(setmetatable({} :: Fields, StagesScreen))

function StagesScreen.new(gui: ScreenGui?): StagesScreen
	local scope = Fusion.scoped(Fusion)
	local values = Values.new(scope)
	local fields = {
		scope = scope,
		values = values,
		motion = PanelMotion.new(),
		rowScope = nil,
		cardScope = nil,
		lobbyShown = false,
		covered = false,
		setlistOpen = false,
		modeListOpen = false,
		lobbyUp = false,
		lobbyHome = nil,
		lobbyToken = 0,
		menuHome = nil,
		menuDim = nil,
		menuToken = 0,
		stageUpRank = nil,
		finishStageUp = nil,
		Played = Signal.new(),
		AllSongsAsked = Signal.new(),
		ModePicked = Signal.new(),
		Seen = Signal.new(),
		RoadmapAsked = Signal.new(),
		LobbyShown = Signal.new(),
		SetlistOpened = Signal.new(),
		OpenChanged = Signal.new(),
	}
	local self = setmetatable(fields :: any, StagesScreen) :: StagesScreen

	self.nodes = FusionTemplate.Window(scope, gui, values, {
		OnModeList = function(open: boolean)
			self:_setModeListOpen(open)
		end,
		OnPickMode = function(modeId: string)
			values.PickedMode:set(modeId)
			self.ModePicked:Fire(modeId)
		end,
		OnStart = function()
			local snapshot, mode = Fusion.peek(values.Snapshot), Fusion.peek(values.Mode)

			self:_setModeListOpen(false)

			if snapshot ~= nil then
				self.Played:Fire(if mode == Values.StageMode then snapshot.nextChart else nil)
			end
		end,
		OnCloseSetlist = function()
			self:closeSetlist()
		end,
		OnNoticeClosed = function()
			local snapshot = Fusion.peek(values.Snapshot)

			values.NoticeClosed:set(true)

			if snapshot ~= nil then
				self.Seen:Fire("notice", snapshot.rank)
			end
		end,
		OnRoadmap = function()
			self:closeSetlist()
			self.RoadmapAsked:Fire()
		end,
		OnAllSongs = function()
			self:closeSetlist()
			self.AllSongsAsked:Fire()
		end,
		OnPlayPicked = function()
			local chartId = Fusion.peek(values.Selected)

			self:closeSetlist()
			self.Played:Fire(chartId)
		end,
		OnPickChallenger = function()
			local snapshot = Fusion.peek(values.Snapshot)
			local challenger = if snapshot ~= nil then snapshot.challenger else nil

			if challenger ~= nil then
				self:_select(challenger.chartId)
			end
		end,
		OnStageUpTap = function()
			self:_endStageUp(nil)
		end,
		OnStageUpSetlist = function()
			self:_endStageUp(function()
				self:openSetlist()
			end)
		end,
		OnStageUpPlay = function()
			local snapshot = Fusion.peek(values.Snapshot)

			self:_endStageUp(function()
				if snapshot ~= nil then
					self.Played:Fire(snapshot.nextChart)
				end
			end)
		end,
	})

	if gui ~= nil then
		gui.Enabled = true
	end

	local roots: { GuiObject? } = { self.nodes.lobby, self.nodes.modeList, self.nodes.setlist, self.nodes.stageUp }

	for _, root in roots do
		if root ~= nil then
			root.Visible = false
		end
	end

	self:_animatePlay()

	return self
end

-- The lobby PLAY button is layered art and still until hovered: then its Vinyl turns and its
-- Card slides out of the sleeve.
function StagesScreen._animatePlay(self: StagesScreen)
	local play = self.nodes.playButton
	local vinyl = UiKit.child(play, "Vinyl", "GuiObject")
	local card = UiKit.child(play, "Card", "GuiObject")

	if play == nil or card == nil then
		return
	end

	local turn = TweenInfo.new(VINYL_TURN_SECONDS, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1)
	local spin = if vinyl ~= nil then TweenService:Create(vinyl, turn, { Rotation = vinyl.Rotation + 360 }) else nil
	local slideInfo = TweenInfo.new(CARD_SLIDE_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local home = card.Position

	local function slide(out: boolean)
		TweenService:Create(card, slideInfo, { Position = if out then home + CARD_SLIDE else home }):Play()
	end

	table.insert(self.scope, play.MouseEnter:Connect(function()
		slide(true)

		if spin ~= nil then
			spin:Play()
		end
	end))
	table.insert(self.scope, play.MouseLeave:Connect(function()
		slide(false)

		if spin ~= nil then
			spin:Pause()
		end
	end))
end

function StagesScreen.bindPlay(self: StagesScreen, callback: (chartId: string?) -> ())
	self.Played:Connect(callback)
end

function StagesScreen.bindAllSongs(self: StagesScreen, callback: () -> ())
	self.AllSongsAsked:Connect(callback)
end

function StagesScreen.bindMode(self: StagesScreen, callback: (modeId: string) -> ())
	self.ModePicked:Connect(callback)
end

function StagesScreen.bindSeen(self: StagesScreen, callback: (what: string, rank: number) -> ())
	self.Seen:Connect(callback)
end

function StagesScreen.bindRoadmap(self: StagesScreen, callback: () -> ())
	self.RoadmapAsked:Connect(callback)
end

function StagesScreen.bindLobbyShown(self: StagesScreen, callback: () -> ())
	self.LobbyShown:Connect(callback)
end

function StagesScreen.bindSetlistOpened(self: StagesScreen, callback: () -> ())
	self.SetlistOpened:Connect(callback)
end

function StagesScreen.bindOpenChanged(self: StagesScreen, callback: () -> ())
	self.OpenChanged:Connect(callback)
end

function StagesScreen.isLobbyShown(self: StagesScreen): boolean
	return self.lobbyShown
end

function StagesScreen.isShowingStageUp(self: StagesScreen): boolean
	return self.finishStageUp ~= nil
end

function StagesScreen.isOpen(self: StagesScreen): boolean
	return self.setlistOpen
end

function StagesScreen.isModeListOpen(self: StagesScreen): boolean
	return self.modeListOpen
end

-- The lobby pieces follow the lobby HUD on and off, and step aside for the board.
function StagesScreen.setLobbyShown(self: StagesScreen, shown: boolean)
	self.lobbyShown = shown

	if not shown then
		self:closeAll()
	end

	self:_refreshLobby()

	if shown then
		self.LobbyShown:Fire()
	end
end

-- Another full-screen stage panel is up, so the lobby pieces would only show through it.
function StagesScreen.setCovered(self: StagesScreen, covered: boolean)
	self.covered = covered
	self:_refreshLobby()
end

function StagesScreen._refreshLobby(self: StagesScreen)
	local up = self.lobbyShown
		and Fusion.peek(self.values.Snapshot) ~= nil
		and not self.covered
		and not self.setlistOpen
		and not self.modeListOpen

	if self.nodes.lobby == nil or up == self.lobbyUp then
		return
	end

	self.lobbyUp = up
	self:_slideLobby(up)
end

-- PLAY leaves and returns with the dock under it: straight down and back up, landing with a
-- small overshoot, instead of flying in from the side like a full-screen panel.
function StagesScreen._slideLobby(self: StagesScreen, up: boolean)
	local lobby = self.nodes.lobby

	if lobby == nil then
		return
	end

	local home = self.lobbyHome or lobby.Position

	self.lobbyHome = home
	self.lobbyToken += 1

	if up then
		local back, out = Enum.EasingStyle.Back, Enum.EasingDirection.Out
		local info = TweenInfo.new(LOBBY_IN_SECONDS, back, out, 0, false, LOBBY_IN_DELAY)

		lobby.Visible = true
		lobby.Position = home + LOBBY_AWAY
		TweenService:Create(lobby, info, { Position = home }):Play()
		return
	end

	local token = self.lobbyToken
	local leaveInfo = TweenInfo.new(LOBBY_OUT_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	local leave = TweenService:Create(lobby, leaveInfo, { Position = home + LOBBY_AWAY })

	leave.Completed:Connect(function()
		if self.lobbyToken == token then
			lobby.Visible = false
		end
	end)
	leave:Play()
end

function StagesScreen._setModeListOpen(self: StagesScreen, open: boolean)
	local up = open and Fusion.peek(self.values.Snapshot) ~= nil

	if self.nodes.modeList == nil or up == self.modeListOpen then
		return
	end

	self.modeListOpen = up
	self.values.PickedMode:set(nil)
	self:_slideModeList(up)
	self:_refreshLobby()
	self.OpenChanged:Fire()
end

-- The PLAY menu opens like the lobby's windows: its panel rises and settles while the dimmer
-- fades in, and it drops away on close.
function StagesScreen._slideModeList(self: StagesScreen, up: boolean)
	local menu, panel, dimmer = self.nodes.modeList, self.nodes.panel, self.nodes.dimmer

	if menu == nil or panel == nil then
		return
	end

	local home = self.menuHome or panel.Position
	local dim = self.menuDim or (if dimmer ~= nil then dimmer.BackgroundTransparency else 1)
	local scale = UiKit.scaleOf(panel, MENU_SCALE_NAME)

	self.menuHome, self.menuDim = home, dim
	self.menuToken += 1

	if up then
		menu.Visible = true
		panel.Position = home + MENU_RISE
		scale.Scale = MENU_FROM_SCALE
		TweenService:Create(panel, TweenInfo.new(MENU_IN_SECONDS, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
			Position = home,
		}):Play()
		TweenService:Create(scale, TweenInfo.new(MENU_IN_SECONDS, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Scale = 1,
		}):Play()

		if dimmer ~= nil then
			dimmer.BackgroundTransparency = 1
			TweenService:Create(dimmer, TweenInfo.new(MENU_IN_SECONDS), { BackgroundTransparency = dim }):Play()
		end

		MenuLife.enter(panel)
		return
	end

	local token = self.menuToken
	local leaveInfo = TweenInfo.new(MENU_OUT_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	local leave = TweenService:Create(panel, leaveInfo, { Position = home + MENU_RISE })

	if dimmer ~= nil then
		TweenService:Create(dimmer, TweenInfo.new(MENU_OUT_SECONDS), { BackgroundTransparency = 1 }):Play()
	end

	leave.Completed:Connect(function()
		if self.menuToken == token then
			menu.Visible = false
		end
	end)
	leave:Play()
end

function StagesScreen.openSetlist(self: StagesScreen)
	local snapshot = Fusion.peek(self.values.Snapshot)
	local setlist = self.nodes.setlist

	if setlist == nil or snapshot == nil then
		return
	end

	self:_setModeListOpen(false)
	self.values.Selected:set(snapshot.nextChart)
	self.setlistOpen = true
	self:_renderSetlist()
	self.motion:open(setlist)
	self:_refreshLobby()
	self.SetlistOpened:Fire()
	self.OpenChanged:Fire()
end

function StagesScreen.closeSetlist(self: StagesScreen)
	local setlist = self.nodes.setlist

	if setlist ~= nil and self.setlistOpen then
		self.setlistOpen = false
		self.motion:close(setlist)
	end

	self:_refreshLobby()
	self.OpenChanged:Fire()
end

function StagesScreen.closeAll(self: StagesScreen)
	self:_setModeListOpen(false)
	self:closeSetlist()
end

-- Closes whichever of these screens is on top; false when none was open.
function StagesScreen.closeTop(self: StagesScreen): boolean
	if self:isShowingStageUp() then
		self:_endStageUp(nil)
	elseif self.modeListOpen then
		self:_setModeListOpen(false)
	elseif self.setlistOpen then
		self:closeSetlist()
	else
		return false
	end

	return true
end

function StagesScreen.update(self: StagesScreen, snapshot: Snapshot?)
	if type(snapshot) ~= "table" or type(snapshot.rows) ~= "table" then
		return
	end

	self.values.Snapshot:set(snapshot)

	if self.setlistOpen then
		self:_renderSetlist()
	end

	self:_refreshLobby()
end

-- The board opens fresh: its notice shows again, a pick no longer on the board falls back to the
-- next chart, and the rows are laid out.
function StagesScreen._renderSetlist(self: StagesScreen)
	local values = self.values
	local snapshot = Fusion.peek(values.Snapshot)

	values.NoticeClosed:set(false)

	if Values.rowOf(snapshot, Fusion.peek(values.Selected)) == nil and snapshot ~= nil then
		values.Selected:set(snapshot.nextChart)
	end

	self:_renderRows()
end

-- The board's rows, the picked one drawn from its own template.
function StagesScreen._renderRows(self: StagesScreen)
	local nodes = self.nodes
	local snapshot = Fusion.peek(self.values.Snapshot)
	local selected = Fusion.peek(self.values.Selected)

	if self.rowScope ~= nil then
		Fusion.doCleanup(self.rowScope)
	end

	local rowScope = self.scope:innerScope()

	self.rowScope = rowScope

	if snapshot == nil or nodes.list == nil then
		return
	end

	for index, row in snapshot.rows do
		local template = if row.chartId == selected then nodes.selectedTemplate else nodes.rowTemplate

		if template == nil then
			continue
		end

		local gui = template:Clone()

		gui.Name = "Row"
		gui.LayoutOrder = index
		gui.Visible = true
		table.insert(rowScope, gui)
		FusionTemplate.Row(rowScope, gui, row, index, function()
			self:_select(row.chartId)
		end)
		gui.Parent = nodes.list
	end
end

function StagesScreen._select(self: StagesScreen, chartId: string)
	if Fusion.peek(self.values.Selected) == chartId then
		return
	end

	self.values.Selected:set(chartId)
	self:_renderRows()
end

function StagesScreen._endStageUp(self: StagesScreen, after: (() -> ())?)
	local finish = self.finishStageUp

	if finish == nil then
		return
	end

	local rank = self.stageUpRank

	self.finishStageUp = nil
	self.stageUpRank = nil

	if self.nodes.stageUp ~= nil then
		self.motion:close(self.nodes.stageUp)
	end

	if rank ~= nil then
		self.Seen:Fire("reveal", rank)
	end

	finish()

	if after ~= nil then
		after()
	end
end

-- Whatever is up goes at once; its callback still runs so the popup queue can end.
function StagesScreen.clear(self: StagesScreen)
	self:_endStageUp(nil)
end

-- The reveal's chart cards: the new setlist, then the challenger's song.
function StagesScreen._renderCards(self: StagesScreen, snapshot: Snapshot)
	local template = self.nodes.cardTemplate
	local charts = table.clone(snapshot.rows)

	if self.cardScope ~= nil then
		Fusion.doCleanup(self.cardScope)
	end

	local cardScope = self.scope:innerScope()

	self.cardScope = cardScope

	if snapshot.challenger ~= nil then
		table.insert(charts, snapshot.challenger)
	end

	if template == nil then
		return
	end

	for index = 1, math.min(#charts, MAX_REVEAL_CARDS) do
		local card = template:Clone()

		card.Name = "Card"
		card.LayoutOrder = index
		card.Visible = true
		table.insert(cardScope, card)
		FusionTemplate.Card(cardScope, card, charts[index])
		card.Parent = template.Parent
	end
end

function StagesScreen.showStageUp(self: StagesScreen, info: StageUp, done: () -> ())
	local root = self.nodes.stageUp
	local snapshot = info.stages

	if root == nil or type(snapshot) ~= "table" or type(snapshot.rows) ~= "table" then
		done()
		return
	end

	self:clear()
	self:update(snapshot)
	self.values.StageUp:set(info)
	self:_renderCards(snapshot)
	self.finishStageUp = done
	self.stageUpRank = info.rank
	self.motion:open(root)

	local title = self.nodes.stageUpTitle

	if title ~= nil then
		local scale = UiKit.scaleOf(title, POP_NAME)

		scale.Scale = POP_FROM
		TweenService:Create(scale, TweenInfo.new(POP_SECONDS, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Scale = 1,
		}):Play()
	end
end

function StagesScreen.Destroy(self: StagesScreen)
	self.Played:Destroy()
	self.AllSongsAsked:Destroy()
	self.ModePicked:Destroy()
	self.Seen:Destroy()
	self.RoadmapAsked:Destroy()
	self.LobbyShown:Destroy()
	self.SetlistOpened:Destroy()
	self.OpenChanged:Destroy()
	Fusion.doCleanup(self.scope)
end

return StagesScreen
