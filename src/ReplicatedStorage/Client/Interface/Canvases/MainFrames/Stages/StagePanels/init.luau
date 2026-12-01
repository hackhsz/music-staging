--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Signal = require(Shared.Utility.Signal)
local FusionTemplate = require(script.FusionTemplate)
local Values = require(script.Values)
local PanelMotion = require(Client.Interface.Utils.PanelMotion)

-- How the browser orders stages: the player's own setlist, then what they left behind, then what is ahead.
local STAGE_ORDER: { [string]: number } = { current = 0, done = 1, locked = 2 }

export type Snapshot = Values.Snapshot

type Scope = Fusion.Scope<typeof(Fusion)>

type Fields = {
	scope: Scope,
	values: Values.Values,
	nodes: FusionTemplate.Nodes,
	motion: PanelMotion.PanelMotion,
	-- The browser's list, bound in a scope of its own render.
	rowScope: Scope?,
	songsOpen: boolean,
	roadmapOpen: boolean,
	promptOpen: boolean,
	resultsUp: boolean,
	onAccept: (() -> ())?,
	Played: Signal.Signal<string>,
	SetlistAsked: Signal.Signal<>,
	Seen: Signal.Signal<string, number>,
	OpenChanged: Signal.Signal<boolean>,
}

-- The rest of the Stages screens: the song browser with XP chips, the stages roadmap, the challenge
-- prompt and the results XP panel. Drawing only; StagesController feeds it the snapshot and takes its taps.
local StagePanels = {}
StagePanels.__index = StagePanels

export type StagePanels = typeof(setmetatable({} :: Fields, StagePanels))

function StagePanels.new(gui: ScreenGui?): StagePanels
	local scope = Fusion.scoped(Fusion)
	local values = Values.new(scope)
	local fields = {
		scope = scope,
		values = values,
		motion = PanelMotion.new(),
		rowScope = nil,
		songsOpen = false,
		roadmapOpen = false,
		promptOpen = false,
		resultsUp = false,
		onAccept = nil,
		Played = Signal.new(),
		SetlistAsked = Signal.new(),
		Seen = Signal.new(),
		OpenChanged = Signal.new(),
	}
	local self = setmetatable(fields :: any, StagePanels) :: StagePanels

	local function challenger(): any
		local snapshot = Fusion.peek(values.Snapshot)

		return if snapshot ~= nil then snapshot.challenger else nil
	end

	self.nodes = FusionTemplate.Window(scope, gui, values, {
		OnCloseSongs = function()
			self:closeSongs()
		end,
		OnNoticeClosed = function()
			local snapshot = Fusion.peek(values.Snapshot)

			values.NoticeClosed:set(true)

			if snapshot ~= nil then
				self.Seen:Fire("notice", snapshot.rank)
			end
		end,
		OnPlayPicked = function()
			self:_play(Fusion.peek(values.Selected))
		end,
		OnFullXp = function()
			self:closeSongs()
			self.SetlistAsked:Fire()
		end,
		OnFilter = function(filter: string)
			values.Filter:set(filter)
			self:_renderSongs()
		end,
		OnDifficulty = function(tabName: string)
			values.Difficulty:set(if Fusion.peek(values.Difficulty) == tabName then nil else tabName)
			self:_renderSongs()
		end,
		OnCloseRoadmap = function()
			self:closeRoadmap()
		end,
		OnPlayGoal = function()
			local snapshot = Fusion.peek(values.Snapshot)
			local goal = if snapshot ~= nil then snapshot.nextGoal else nil

			if goal ~= nil then
				self:_play(goal.chartId)
			end
		end,
		OnChallenge = function()
			local current = challenger()

			if current ~= nil and current.state ~= "PRACTICE" then
				self:_play(current.chartId)
			end
		end,
		OnPrompt = function(accepted: boolean)
			self:_closePrompt(accepted)
		end,
		OnResultsChallenge = function()
			local current = challenger()

			if current ~= nil then
				self:_play(current.chartId)
			end
		end,
	})

	return self
end

function StagePanels.bindPlay(self: StagePanels, callback: (chartId: string) -> ())
	self.Played:Connect(callback)
end

function StagePanels.bindSetlist(self: StagePanels, callback: () -> ())
	self.SetlistAsked:Connect(callback)
end

function StagePanels.bindSeen(self: StagePanels, callback: (what: string, rank: number) -> ())
	self.Seen:Connect(callback)
end

-- Told whenever the browser or the roadmap opens or closes, so what sits under them can step aside.
function StagePanels.bindOpenChanged(self: StagePanels, callback: (open: boolean) -> ())
	self.OpenChanged:Connect(callback)
end

function StagePanels._play(self: StagePanels, chartId: string?)
	if chartId ~= nil then
		self.Played:Fire(chartId)
	end
end

function StagePanels.update(self: StagePanels, snapshot: Snapshot?)
	if type(snapshot) ~= "table" or type(snapshot.stageList) ~= "table" then
		return
	end

	self.values.Snapshot:set(snapshot)

	if self.songsOpen then
		self:_renderSongs()
	end
end

function StagePanels.closeAll(self: StagePanels)
	self:closeSongs()
	self:closeRoadmap()
	self:_closePrompt(false)
end

-- Closes whichever panel is on top; false when none was open.
function StagePanels.closeTop(self: StagePanels): boolean
	if self.promptOpen then
		self:_closePrompt(false)
	elseif self.songsOpen then
		self:closeSongs()
	elseif self.roadmapOpen then
		self:closeRoadmap()
	else
		return false
	end

	return true
end

-- The prompt is a card over whatever is up, so it does not count as a panel being open.
function StagePanels.isOpen(self: StagePanels): boolean
	return self.songsOpen or self.roadmapOpen
end

function StagePanels.openSongs(self: StagePanels, chartId: string?)
	local snapshot = Fusion.peek(self.values.Snapshot)
	local songs = self.nodes.songs

	if songs == nil or snapshot == nil then
		return
	end

	self.values.Selected:set(chartId or snapshot.nextChart)
	self.values.NoticeClosed:set(false)
	self.songsOpen = true
	self:_renderSongs()
	self.motion:open(songs)
	self.OpenChanged:Fire(self:isOpen())
end

function StagePanels.closeSongs(self: StagePanels)
	local songs = self.nodes.songs

	if songs ~= nil and self.songsOpen then
		self.songsOpen = false
		self.motion:close(songs)
	end

	self.OpenChanged:Fire(self:isOpen())
end

function StagePanels._addRow(self: StagePanels, scope: Scope, templateName: string, order: number): GuiObject?
	local template = self.nodes.templates[templateName]

	if template == nil then
		return nil
	end

	local row = template:Clone()

	row.Name = "Item"
	row.LayoutOrder = order
	row.Visible = true
	table.insert(scope, row)
	row.Parent = self.nodes.list

	return row
end

-- The browser's list: a header per stage that has a chart to list, then its charts.
function StagePanels._renderSongs(self: StagePanels)
	local values = self.values
	local snapshot = Fusion.peek(values.Snapshot)
	local filter, difficulty = Fusion.peek(values.Filter), Fusion.peek(values.Difficulty)
	local selected = Fusion.peek(values.Selected)

	if self.rowScope ~= nil then
		Fusion.doCleanup(self.rowScope)
	end

	local rowScope = self.scope:innerScope()

	self.rowScope = rowScope

	if snapshot == nil or self.nodes.list == nil then
		return
	end

	local challenger = snapshot.challenger
	local stages = table.clone(snapshot.stageList)
	local order, number = 0, 0

	table.sort(stages, function(a: any, b: any)
		local orderA, orderB = STAGE_ORDER[a.state] or 2, STAGE_ORDER[b.state] or 2

		if orderA ~= orderB then
			return orderA < orderB
		end

		return if a.state == "done" then a.rank > b.rank else a.rank < b.rank
	end)

	for _, stage in stages do
		local listed = {}

		for _, chart in stage.charts do
			if Values.lists(filter, difficulty, stage, chart) then
				table.insert(listed, chart)
			end
		end

		if #listed > 0 then
			order += 1

			local header = self:_addRow(rowScope, "HeaderCurrent", order)

			if header ~= nil then
				FusionTemplate.Header(rowScope, header, stage)
			end
		end

		for _, chart in listed do
			order += 1
			number += 1

			local locked = stage.state == "locked"
			local templateName = if locked
				then "LockedRow"
				elseif chart.chartId == selected then "RowSelected"
				elseif chart.xp.payClass == "LOWER" then "Row3"
				else "Row"
			local row = self:_addRow(rowScope, templateName, order)
			local attempt = challenger ~= nil and challenger.chartId == chart.chartId and challenger.state ~= "PRACTICE"

			if row == nil then
				continue
			end

			FusionTemplate.Row(rowScope, row, chart, stage, number, attempt, function()
				if not locked and Fusion.peek(values.Selected) ~= chart.chartId then
					values.Selected:set(chart.chartId)
					self:_renderSongs()
				end
			end)
		end
	end
end

function StagePanels.openRoadmap(self: StagePanels)
	local roadmap = self.nodes.roadmap

	if roadmap == nil or Fusion.peek(self.values.Snapshot) == nil then
		return
	end

	self.roadmapOpen = true
	self.motion:open(roadmap)
	self.OpenChanged:Fire(self:isOpen())
end

function StagePanels.closeRoadmap(self: StagePanels)
	local roadmap = self.nodes.roadmap

	if roadmap ~= nil and self.roadmapOpen then
		self.roadmapOpen = false
		self.motion:close(roadmap)
	end

	self.OpenChanged:Fire(self:isOpen())
end

-- The card between pressing a challenger's chart and starting it.
function StagePanels.showPrompt(self: StagePanels, onAccept: () -> ())
	local snapshot = Fusion.peek(self.values.Snapshot)
	local prompt = self.nodes.prompt

	if prompt == nil or snapshot == nil or snapshot.challenger == nil then
		onAccept()
		return
	end

	self.onAccept = onAccept
	self.promptOpen = true
	self.motion:open(prompt)
end

function StagePanels._closePrompt(self: StagePanels, accepted: boolean)
	local onAccept = self.onAccept
	local prompt = self.nodes.prompt

	self.onAccept = nil

	if prompt ~= nil and self.promptOpen then
		self.promptOpen = false
		self.motion:close(prompt)
	end

	if accepted and onAccept ~= nil then
		onAccept()
	end
end

-- A finished run's XP, line by line, beside the results.
function StagePanels.showResults(self: StagePanels, summary: Values.Summary?)
	local results = self.nodes.results
	local parts = if type(summary) == "table" then summary.xpParts else nil
	local snapshot = if type(summary) == "table" then summary.stages else nil

	if
		results == nil
		or self.nodes.xpPanel == nil
		or type(parts) ~= "table"
		or type(snapshot) ~= "table"
		or (summary :: Values.Summary).tutorial == true
	then
		self:hideResults()
		return
	end

	self.values.Snapshot:set(snapshot)
	self.values.Summary:set(summary)

	if not self.resultsUp then
		self.resultsUp = true
		self.motion:open(results)
	end
end

function StagePanels.hideResults(self: StagePanels)
	local results = self.nodes.results

	if results ~= nil and self.resultsUp then
		self.resultsUp = false
		self.motion:close(results)
	end
end

function StagePanels.Destroy(self: StagePanels)
	self.Played:Destroy()
	self.SetlistAsked:Destroy()
	self.Seen:Destroy()
	self.OpenChanged:Destroy()
	Fusion.doCleanup(self.scope)
end

return StagePanels
