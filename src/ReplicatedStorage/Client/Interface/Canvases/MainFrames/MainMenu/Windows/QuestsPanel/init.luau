--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Signal = require(Shared.Utility.Signal)
local FusionTemplate = require(script.FusionTemplate)
local Values = require(script.Values)
local MenuScreen = require(Client.Interface.Canvases.MainFrames.MainMenu.MenuScreen)
local MenuLife = require(Client.Interface.Utils.MenuLife)
local UiSound = require(Client.Interface.Utils.UiSound)

local WINDOW = "quests"

export type DailyQuest = Values.DailyQuest
export type Today = Values.Today
export type Achievement = Values.Achievement
export type Level = Values.Level

type Scope = Fusion.Scope<typeof(Fusion)>

type Fields = {
	scope: Scope,
	menu: MenuScreen.MenuScreen,
	values: Values.Values,
	nodes: FusionTemplate.Nodes,
	roadScope: Scope?,
	Claimed: Signal.Signal<string>,
}

-- The Quests window: today's challenges with their claims, the streak and the first-song
-- bonus, and the road of medals for the achievements. Drawing only; QuestController builds
-- the rows and sends the claims.
local QuestsPanel = {}
QuestsPanel.__index = QuestsPanel

export type QuestsPanel = typeof(setmetatable({} :: Fields, QuestsPanel))

function QuestsPanel.new(menu: MenuScreen.MenuScreen): QuestsPanel
	local scope = Fusion.scoped(Fusion)
	local values = Values.new(scope)
	local fields = {
		scope = scope,
		menu = menu,
		values = values,
		roadScope = nil,
		Claimed = Signal.new(),
	}
	local self = setmetatable(fields :: any, QuestsPanel) :: QuestsPanel

	self.nodes = FusionTemplate.Window(scope, menu:window(WINDOW), values, {
		OnTab = function(index: number)
			values.Tab:set(index)

			local page = self.nodes.pages[index]

			if page ~= nil then
				MenuLife.enter(page)
			end
		end,
		OnClaim = function(row: number)
			local daily = Fusion.peek(values.Daily)
			local quest = if daily ~= nil then daily[row] else nil

			if quest ~= nil and quest.state == "claim" then
				self.Claimed:Fire(quest.id)
			else
				UiSound.play("uiDenied")
			end
		end,
		OnClose = function()
			self:setVisible(false)
		end,
	})

	return self
end

function QuestsPanel.bindClaim(self: QuestsPanel, callback: (questId: string) -> ())
	self.Claimed:Connect(callback)
end

function QuestsPanel.isVisible(self: QuestsPanel): boolean
	return self.menu:isOpen(WINDOW)
end

function QuestsPanel.setVisible(self: QuestsPanel, visible: boolean)
	if visible then
		self.menu:open(WINDOW)
	else
		self.menu:close(WINDOW)
	end
end

function QuestsPanel.setResetText(self: QuestsPanel, text: string)
	self.values.ResetText:set(text)
end

function QuestsPanel.setLevel(self: QuestsPanel, level: Level)
	self.values.Level:set(level)
end

function QuestsPanel.drawToday(self: QuestsPanel, today: Today)
	self.values.Today:set(today)
end

function QuestsPanel.render(self: QuestsPanel, daily: { DailyQuest }, achievements: { Achievement })
	self.values.Daily:set(daily)
	self.values.Achievements:set(achievements)

	if self.roadScope ~= nil then
		Fusion.doCleanup(self.roadScope)
	end

	local roadScope = self.scope:innerScope()

	self.roadScope = roadScope
	FusionTemplate.Road(roadScope, self.nodes, achievements, self.values, function(id: string)
		self.values.Picked:set(id)
	end)
end

function QuestsPanel.Destroy(self: QuestsPanel)
	self.Claimed:Destroy()
	Fusion.doCleanup(self.scope)
end

return QuestsPanel
