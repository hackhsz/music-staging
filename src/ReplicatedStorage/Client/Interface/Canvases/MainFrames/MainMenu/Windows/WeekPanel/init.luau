--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Signal = require(Shared.Utility.Signal)
local FusionTemplate = require(script.FusionTemplate)
local Values = require(script.Values)
local MenuLife = require(Client.Interface.Utils.MenuLife)
local MenuScreen = require(Client.Interface.Canvases.MainFrames.MainMenu.MenuScreen)

local WINDOW = "home"
local TRACK_COLUMNS = 6
local TRACK_LEAD = 2
local VIEWS = { "Live", "League", "Pass", "Daily", "Shop" }

export type Hero = Values.Hero
export type UpcomingRow = Values.UpcomingRow
export type Player = Values.Player
export type LeagueRow = Values.LeagueRow
export type League = Values.League
export type PassCell = Values.PassCell
export type PassTier = Values.PassTier
export type Pass = Values.Pass
export type DailyRow = Values.DailyRow
export type Daily = Values.Daily
export type ShopStep = Values.ShopStep
export type ShopCard = Values.ShopCard
export type Shop = Values.Shop

type Fields = {
	scope: Fusion.Scope<typeof(Fusion)>,
	menu: MenuScreen.MenuScreen,
	values: Values.Values,
	nodes: FusionTemplate.Nodes,
	ShopAsked: Signal.Signal<>,
	PassAsked: Signal.Signal<>,
	QuestsAsked: Signal.Signal<>,
	FollowAsked: Signal.Signal<>,
}

-- The Week window (the rail's EVENTS): this week's live event, the league, the pass, the
-- daily challenges and the shop's set road, one view at a time. Drawing only;
-- WeekController feeds every card.
local WeekPanel = {}
WeekPanel.__index = WeekPanel

export type WeekPanel = typeof(setmetatable({} :: Fields, WeekPanel))

function WeekPanel.new(menu: MenuScreen.MenuScreen): WeekPanel
	local scope = Fusion.scoped(Fusion)
	local values = Values.new(scope, VIEWS[1])
	local fields = {
		scope = scope,
		menu = menu,
		values = values,
		ShopAsked = Signal.new(),
		PassAsked = Signal.new(),
		QuestsAsked = Signal.new(),
		FollowAsked = Signal.new(),
	}
	local self = setmetatable(fields :: any, WeekPanel) :: WeekPanel

	self.nodes = FusionTemplate(scope, menu:window(WINDOW), values, {
		Views = VIEWS,
		OnView = function(view: string)
			self:showView(view)
		end,
		OnShop = function()
			self.ShopAsked:Fire()
		end,
		OnPass = function()
			self.PassAsked:Fire()
		end,
		OnQuests = function()
			self.QuestsAsked:Fire()
		end,
		OnFollow = function()
			self.FollowAsked:Fire()
		end,
		OnSlide = function(by: number)
			self:_slideTrack(by)
		end,
		OnClose = function()
			self:setVisible(false)
		end,
	})

	return self
end

function WeekPanel.showView(self: WeekPanel, name: string)
	self.values.View:set(name)

	local card = self.nodes.cards[name]

	if card ~= nil and self:isVisible() then
		MenuLife.enter(card)
	end
end

function WeekPanel.bindShop(self: WeekPanel, callback: () -> ())
	self.ShopAsked:Connect(callback)
end

function WeekPanel.bindPass(self: WeekPanel, callback: () -> ())
	self.PassAsked:Connect(callback)
end

function WeekPanel.bindQuests(self: WeekPanel, callback: () -> ())
	self.QuestsAsked:Connect(callback)
end

function WeekPanel.bindFollow(self: WeekPanel, callback: () -> ())
	self.FollowAsked:Connect(callback)
end

-- nil hides the follow button; true reads FOLLOWING.
function WeekPanel.setFollow(self: WeekPanel, following: boolean?)
	self.values.Following:set(following)
end

function WeekPanel.isVisible(self: WeekPanel): boolean
	return self.menu:isOpen(WINDOW)
end

function WeekPanel.setVisible(self: WeekPanel, visible: boolean)
	if visible then
		self:showView(VIEWS[1])
		self.menu:open(WINDOW)
	else
		self.menu:close(WINDOW)
	end
end

function WeekPanel.toggle(self: WeekPanel)
	self:setVisible(not self:isVisible())
end

function WeekPanel.drawWeek(self: WeekPanel, label: string)
	self.values.Week:set(label)
end

function WeekPanel.drawPlayer(self: WeekPanel, player: Player)
	self.values.Player:set(player)
end

function WeekPanel.setAvatar(self: WeekPanel, image: string)
	self.values.Avatar:set(image)
end

function WeekPanel.drawHero(self: WeekPanel, hero: Hero)
	self.values.Hero:set(hero)
end

function WeekPanel.drawUpcoming(self: WeekPanel, rows: { UpcomingRow })
	self.values.Upcoming:set(rows)
end

function WeekPanel.drawLeague(self: WeekPanel, league: League)
	self.values.League:set(league)
end

local function clampStart(start: number, pass: Pass): number
	return math.clamp(start, 1, math.max(#pass.tiers - TRACK_COLUMNS + 1, 1))
end

function WeekPanel._slideTrack(self: WeekPanel, by: number)
	local pass = Fusion.peek(self.values.Pass)

	if pass ~= nil then
		self.values.TrackStart:set(clampStart(Fusion.peek(self.values.TrackStart) + by, pass))
	end
end

function WeekPanel.drawPass(self: WeekPanel, pass: Pass)
	local last = Fusion.peek(self.values.Pass)

	if last == nil or last.current ~= pass.current then
		self.values.TrackStart:set(clampStart(pass.current - TRACK_LEAD, pass))
	end

	self.values.Pass:set(pass)
end

function WeekPanel.drawDaily(self: WeekPanel, daily: Daily)
	self.values.Daily:set(daily)
end

function WeekPanel.drawReset(self: WeekPanel, text: string)
	self.values.Reset:set(text)
end

function WeekPanel.drawShop(self: WeekPanel, shop: Shop)
	self.values.Shop:set(shop)
end

function WeekPanel.Destroy(self: WeekPanel)
	for _, signal in { self.ShopAsked, self.PassAsked, self.QuestsAsked, self.FollowAsked } do
		signal:Destroy()
	end

	Fusion.doCleanup(self.scope)
end

return WeekPanel
