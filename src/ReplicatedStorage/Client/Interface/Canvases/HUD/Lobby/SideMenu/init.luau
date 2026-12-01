--!strict
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Signal = require(Shared.Utility.Signal)
local TickClock = require(Shared.Utility.TickClock)
local FusionTemplate = require(script.FusionTemplate)
local Values = require(script.Values)
local MenuScreen = require(Client.Interface.Canvases.MainFrames.MainMenu.MenuScreen)
local Format = require(Client.Interface.Utils.Format)

local SLIDE_IN_SECONDS = 0.42
local SLIDE_OUT_SECONDS = 0.22
-- The card, the side column and the dock go one after another, not as one block.
local SLIDE_STAGGER_SECONDS = 0.06
-- Retry and Next close the results a moment before the run starts; the menu waits
-- this long so it does not slide in just to slide out again.
local SHOW_DELAY_SECONDS = 0.6
-- The rail is the dock along the bottom, between the Roblox thumbstick and jump button
-- (Roblox keeps the top-left for its menu and chat); it slides down out of the way.
local RAIL_OFFSCREEN = UDim2.fromScale(0, 0.3)
-- The middle-left column of buttons (Side), where Roblox suggests frequent buttons go.
local SIDE_OFFSCREEN = UDim2.fromScale(-0.25, 0)
-- Roblox's top bar leaves its right side to the game; the profile card rises into it, its top
-- this far below the screen edge, level with Roblox's own buttons.
local TOP_BAR_MARGIN = 10
-- Far enough to carry the Card's TopButtons, which sit left of the column, off too.
local COLUMN_OFFSCREEN = UDim2.fromScale(0.5, 0)
local NO_RANK_TEXT = "-"
local GAIN_ROLL_SECONDS = 0.7
local GAIN_FLOAT_SECONDS = 1.1
local GAIN_FLOAT_RISE = UDim2.fromScale(0, -0.12)
local STAT_ROWS = {
	bestScore = "BestScore",
	bestCombo = "BestCombo",
	songsCompleted = "SongsPlayed",
	totalPerfects = "Perfects",
}
local RANK_ROWS: { [string]: string } = {
	all_time_high_score = "ScoreRank",
	weekly_perfect_beats = "WeeklyRank",
}
-- The buttons the walkthrough can point at, by the window each opens.
local NAV_BUTTONS: { [string]: string } = {
	shop = "ShopButton",
	wardrobe = "WardrobeButton",
	quests = "QuestsButton",
	islands = "IslandsButton",
	loadout = "LoadoutButton",
	settings = "SettingsButton",
}

type Scope = Fusion.Scope<typeof(Fusion)>

type Fields = {
	scope: Scope,
	values: Values.Values,
	nodes: FusionTemplate.Nodes,
	railHome: UDim2,
	sideHome: UDim2,
	columnHome: UDim2,
	coinGainHome: UDim2,
	coinCounter: NumberValue,
	coinTween: Tween?,
	coinShown: number?,
	rankShareShown: number?,
	-- What the HUD last slid to, and whether a stage panel covers it.
	shown: boolean,
	covered: boolean,
	slideToken: number,
	Asked: Signal.Signal<string>,
	ShownChanged: Signal.Signal<boolean>,
}

-- The lobby HUD: the icon rail and side buttons, and the player card (avatar, stage, name, coins)
-- with Travel, Rewards and Settings beside it (Card.TopButtons), then the daily challenges. Clicking
-- the card swaps the challenges for the player's stats. Shown between runs; it slides off while one plays.
local SideMenu = {}
SideMenu.__index = SideMenu

export type SideMenu = typeof(setmetatable({} :: Fields, SideMenu))

local function tween(instance: Instance, goal: { [string]: any }, entering: boolean, order: number): Tween
	local delay = order * SLIDE_STAGGER_SECONDS
	local info = if entering
		then TweenInfo.new(SLIDE_IN_SECONDS, Enum.EasingStyle.Quint, Enum.EasingDirection.Out, 0, false, delay)
		else TweenInfo.new(SLIDE_OUT_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, delay)
	local playing = TweenService:Create(instance, info, goal)

	playing:Play()

	return playing
end

-- windows is the menu whose own rail repeats this one; its buttons do the same.
function SideMenu.new(gui: ScreenGui?, windows: MenuScreen.MenuScreen?): SideMenu
	local scope = Fusion.scoped(Fusion)
	local values = Values.new(scope)
	local coinCounter = Instance.new("NumberValue")
	local fields = {
		scope = scope,
		values = values,
		coinCounter = coinCounter,
		coinTween = nil,
		coinShown = nil,
		rankShareShown = nil,
		shown = true,
		covered = false,
		slideToken = 0,
		Asked = Signal.new(),
		ShownChanged = Signal.new(),
	}
	local self = setmetatable(fields :: any, SideMenu) :: SideMenu
	local nodes = FusionTemplate(scope, gui, windows, values, {
		OnAsk = function(ask: string)
			self.Asked:Fire(ask)
		end,
		OnStats = function()
			values.StatsOpen:set(not Fusion.peek(values.StatsOpen))
		end,
	})
	local column, coinGain = nodes.column, nodes.coinGain

	self.nodes = nodes
	self.railHome = if nodes.rail ~= nil then nodes.rail.Position else UDim2.new()
	self.sideHome = if nodes.side ~= nil then nodes.side.Position else UDim2.new()
	self.columnHome = UDim2.new()
	self.coinGainHome = if coinGain ~= nil then coinGain.Position else UDim2.new()

	if column ~= nil then
		local x = column.Position.X

		self.columnHome = UDim2.new(x.Scale, x.Offset, 0, TOP_BAR_MARGIN - GuiService:GetGuiInset().Y)
		column.Position = self.columnHome
	end

	if coinGain ~= nil then
		coinGain.Visible = false
	end

	table.insert(scope, coinCounter)
	table.insert(scope, coinCounter.Changed:Connect(function(value: number)
		if nodes.coinLabel ~= nil then
			nodes.coinLabel.Text = Format.commas(value)
		end
	end))
	self:_showPlayer()

	return self
end

function SideMenu._showPlayer(self: SideMenu)
	local player = Players.LocalPlayer

	self.values.Name:set(string.upper(player.DisplayName))
	task.spawn(function()
		local ok, image = pcall(function()
			local headShot, size = Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150

			return Players:GetUserThumbnailAsync(player.UserId, headShot, size)
		end)

		if ok and type(image) == "string" then
			self.values.Avatar:set(image)
		end
	end)
end

function SideMenu.updateBalance(self: SideMenu, amount: number?)
	self.values.Coins:set(math.max(tonumber(amount) or 0, 0))
	self:_showGains()
end

-- The rank strip reads the stages snapshot, so it says what the setlist board says.
function SideMenu.updateStage(self: SideMenu, stages: Values.Stages?)
	if type(stages) ~= "table" then
		return
	end

	self.values.Stages:set(stages)
	self:_showGains()
end

-- A run's gains land while the results hide this menu, so they play when it is back.
function SideMenu._showGains(self: SideMenu)
	local target = Fusion.peek(self.values.Coins)
	local share = Fusion.peek(self.values.RankShare)
	local fill = self.nodes.rankFill

	if target ~= nil and self.coinShown == nil then
		self.coinShown = target
		self.coinCounter.Value = target
	end

	if share ~= nil and fill ~= nil and self.rankShareShown == nil then
		self.rankShareShown = share
		fill.Size = UDim2.fromScale(share, 1)
	end

	if not self.shown then
		return
	end

	if share ~= nil and fill ~= nil and share ~= self.rankShareShown then
		self.rankShareShown = share
		TweenService:Create(fill, TweenInfo.new(GAIN_ROLL_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = UDim2.fromScale(share, 1),
		}):Play()
	end

	if target == nil or target == self.coinShown then
		return
	end

	local gained = target - (self.coinShown or target)

	self.coinShown = target

	if self.coinTween ~= nil then
		self.coinTween:Cancel()
		self.coinTween = nil
	end

	if gained < 0 then
		self.coinCounter.Value = target
		return
	end

	local rollInfo = TweenInfo.new(GAIN_ROLL_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local roll = TweenService:Create(self.coinCounter, rollInfo, { Value = target })

	self.coinTween = roll
	roll:Play()
	self:_floatCoinGain(gained)
end

function SideMenu._floatCoinGain(self: SideMenu, gained: number)
	local label = self.nodes.coinGain

	if label == nil then
		return
	end

	local info = TweenInfo.new(GAIN_FLOAT_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local stroke = label:FindFirstChildOfClass("UIStroke")

	label.Text = ("+%s"):format(Format.commas(gained))
	label.Position = self.coinGainHome
	label.TextTransparency = 0
	label.Visible = true
	TweenService:Create(label, info, { Position = self.coinGainHome + GAIN_FLOAT_RISE, TextTransparency = 1 }):Play()

	if stroke ~= nil then
		stroke.Transparency = 0
		TweenService:Create(stroke, info, { Transparency = 1 }):Play()
	end
end

function SideMenu.updateDaily(self: SideMenu, list: { Values.Daily }?)
	self.values.Daily:set(if type(list) == "table" then list else {})
end

function SideMenu.updateStats(self: SideMenu, stats: { [string]: number }?)
	if type(stats) ~= "table" then
		return
	end

	local rows = table.clone(Fusion.peek(self.values.Stats))

	for key, rowName in STAT_ROWS do
		rows[rowName] = Format.commas(math.max(tonumber(stats[key]) or 0, 0))
	end

	self.values.Stats:set(rows)
end

-- boards is the leaderboard push; a rank past the first page reads 100+.
function SideMenu.updateRanks(self: SideMenu, boards: { any })
	local rows = table.clone(Fusion.peek(self.values.Stats))

	for _, board in boards do
		local rowName = RANK_ROWS[board.id]
		local you = board.you

		if rowName ~= nil then
			rows[rowName] = if you == nil then NO_RANK_TEXT elseif you.rank ~= nil then "#" .. you.rank else "100+"
		end
	end

	self.values.Stats:set(rows)
end

-- Idle means no run is going on; the menu is only for the lobby and results.
function SideMenu.setIdle(self: SideMenu, idle: boolean)
	self.values.Idle:set(idle)
	self:_refresh()
end

function SideMenu.setPhotoMode(self: SideMenu, active: boolean)
	self.values.PhotoMode:set(active)
	self:_refresh()
end

-- An open window brings its own rail, so this one steps aside.
function SideMenu.setMenuOpen(self: SideMenu, open: boolean)
	self.values.MenuOpen:set(open)
	self:_refresh(0)
end

-- A full-screen stage panel is over the lobby. The rail and card slide off without the
-- lobby counting as hidden, since hiding it would close the panel that hangs off it.
function SideMenu.setCovered(self: SideMenu, covered: boolean)
	if self.covered == covered then
		return
	end

	self.covered = covered
	self.slideToken += 1
	self:_slideAll()
end

-- A rail button by the window it opens, for the walkthrough to point at.
function SideMenu.navButton(self: SideMenu, key: string): GuiButton?
	local name = NAV_BUTTONS[key]

	return if name ~= nil then self.nodes.buttons[name] else nil
end

function SideMenu._onAsk(self: SideMenu, ask: string, callback: () -> ())
	self.Asked:Connect(function(asked: string)
		if asked == ask then
			callback()
		end
	end)
end

function SideMenu.bindShop(self: SideMenu, callback: () -> ())
	self:_onAsk("shop", callback)
end

function SideMenu.bindWardrobe(self: SideMenu, callback: () -> ())
	self:_onAsk("wardrobe", callback)
end

function SideMenu.bindQuests(self: SideMenu, callback: () -> ())
	self:_onAsk("quests", callback)
end

function SideMenu.bindIslands(self: SideMenu, callback: () -> ())
	self:_onAsk("islands", callback)
end

function SideMenu.bindDaily(self: SideMenu, callback: () -> ())
	self:_onAsk("daily", callback)
end

function SideMenu.bindPass(self: SideMenu, callback: () -> ())
	self:_onAsk("pass", callback)
end

function SideMenu.bindCommunity(self: SideMenu, callback: () -> ())
	self:_onAsk("community", callback)
end

function SideMenu.bindSettings(self: SideMenu, callback: () -> ())
	self:_onAsk("settings", callback)
end

function SideMenu.bindAbilities(self: SideMenu, callback: () -> ())
	self:_onAsk("abilities", callback)
end

function SideMenu.bindRank(self: SideMenu, callback: () -> ())
	self:_onAsk("rank", callback)
end

function SideMenu.bindSongs(self: SideMenu, callback: () -> ())
	self:_onAsk("songs", callback)
end

function SideMenu.bindHome(self: SideMenu, callback: () -> ())
	self:_onAsk("home", callback)
end

-- Told whenever the lobby HUD slides on or off, and once with where it stands now.
function SideMenu.bindShown(self: SideMenu, callback: (shown: boolean) -> ())
	self.ShownChanged:Connect(callback)
	callback(self.shown)
end

function SideMenu._setDot(self: SideMenu, button: string, on: boolean)
	local dots = table.clone(Fusion.peek(self.values.Dots))

	dots[button] = on
	self.values.Dots:set(dots)
end

-- The red dot on the Rewards button while a play-time gift is waiting.
function SideMenu.setGiftReady(self: SideMenu, ready: boolean)
	self:_setDot("GiftButton", ready)
end

-- The red dot on the Group button while the daily gift is waiting.
function SideMenu.setCommunityReady(self: SideMenu, ready: boolean)
	self:_setDot("CommunityButton", ready)
end

function SideMenu.setQuestsReady(self: SideMenu, ready: boolean)
	self:_setDot("QuestsButton", ready)
end

function SideMenu.setPassReady(self: SideMenu, ready: boolean)
	self:_setDot("PassButton", ready)
end

function SideMenu.setShopReady(self: SideMenu, ready: boolean)
	self:_setDot("ShopButton", ready)
end

function SideMenu.setEventLive(self: SideMenu, live: boolean)
	self:_setDot("HomeButton", live)
end

-- showDelay holds the slide-in back (Retry's flicker guard); a closing window
-- passes 0 so the lobby comes straight back.
function SideMenu._refresh(self: SideMenu, showDelay: number?)
	local shown = Fusion.peek(self.values.Shown)

	if shown == self.shown then
		return
	end

	self.shown = shown
	self.slideToken += 1
	self.ShownChanged:Fire(shown)

	local token = self.slideToken

	TickClock.Delay(if shown then showDelay or SHOW_DELAY_SECONDS else 0, function()
		if self.slideToken == token then
			self:_slideAll()
		end
	end)
end

function SideMenu._slideAll(self: SideMenu)
	local nodes = self.nodes

	self:_slide(nodes.column, self.columnHome, COLUMN_OFFSCREEN, 0)
	self:_slide(nodes.side, self.sideHome, SIDE_OFFSCREEN, 1)
	self:_slide(nodes.rail, self.railHome, RAIL_OFFSCREEN, 2)
end

function SideMenu._slide(self: SideMenu, gui: GuiObject?, home: UDim2, away: UDim2, order: number)
	if gui == nil then
		return
	end

	if self.shown and not self.covered then
		gui.Visible = true
		gui.Position = home + away
		tween(gui, { Position = home }, true, order).Completed:Connect(function()
			self:_showGains()
		end)
		return
	end

	local token = self.slideToken

	tween(gui, { Position = home + away }, false, order).Completed:Connect(function()
		if self.slideToken == token then
			gui.Visible = false
		end
	end)
end

function SideMenu.Destroy(self: SideMenu)
	self.Asked:Destroy()
	self.ShownChanged:Destroy()
	Fusion.doCleanup(self.scope)
end

return SideMenu
