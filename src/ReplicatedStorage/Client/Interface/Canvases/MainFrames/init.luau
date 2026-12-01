--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local UILoader = require(Client.Interface.UILoader)
local AbilityPicker = require(script.MainMenu.Windows.AbilityPicker)
local CommunityPanel = require(script.MainMenu.Windows.CommunityPanel)
local IslandsPanel = require(script.MainMenu.Windows.IslandsPanel)
local MarketPanel = require(script.MainMenu.Windows.MarketPanel)
local MenuScreen = require(script.MainMenu.MenuScreen)
local PauseOverlay = require(script.Pause.PauseOverlay)
local QuestsPanel = require(script.MainMenu.Windows.QuestsPanel)
local RewardsPanel = require(script.MainMenu.Windows.RewardsPanel)
local SettingsPanel = require(script.Pause.SettingsPanel)
local ShopPanel = require(script.MainMenu.Windows.ShopPanel)
local SongSelectScreen = require(script.SongSelect.SongSelectScreen)
local StagePanels = require(script.Stages.StagePanels)
local StagePassPanel = require(script.MainMenu.Windows.StagePassPanel)
local StagesScreen = require(script.Stages.StagesScreen)
local WardrobePanel = require(script.MainMenu.Windows.WardrobePanel)
local WeekPanel = require(script.MainMenu.Windows.WeekPanel)

export type MainFrames = {
	-- The lobby's windows (loadout, shop, wardrobe, settings, quests, islands,
	-- market, rewards, community) that the rail, the gift button and the island prompts open.
	windows: MenuScreen.MenuScreen,
	pause: PauseOverlay.PauseOverlay,
	settings: SettingsPanel.SettingsPanel,
	shop: ShopPanel.ShopPanel,
	abilityPicker: AbilityPicker.AbilityPicker,
	quests: QuestsPanel.QuestsPanel,
	stagePass: StagePassPanel.StagePassPanel,
	week: WeekPanel.WeekPanel,
	islands: IslandsPanel.IslandsPanel,
	market: MarketPanel.MarketPanel,
	rewards: RewardsPanel.RewardsPanel,
	community: CommunityPanel.CommunityPanel,
	wardrobe: WardrobePanel.WardrobePanel,
	songSelect: SongSelectScreen.SongSelectScreen,
	stages: StagesScreen.StagesScreen,
	stagePanels: StagePanels.StagePanels,
}

local MainFrames = {}

function MainFrames.build(): MainFrames
	local gameGui = UILoader.Layer("GameHud")
	local stagesGui = UILoader.Layer("Stages")
	local windows = MenuScreen.new(UILoader.Layer("Menu"))
	local frames: MainFrames = {
		windows = windows,
		pause = PauseOverlay.new(gameGui),
		shop = ShopPanel.new(windows),
		songSelect = SongSelectScreen.new(UILoader.Layer("Songs")),
		stages = StagesScreen.new(stagesGui),
		stagePanels = StagePanels.new(stagesGui),
		settings = SettingsPanel.new(gameGui, windows),
		abilityPicker = AbilityPicker.new(windows),
		quests = QuestsPanel.new(windows),
		stagePass = StagePassPanel.new(windows),
		week = WeekPanel.new(windows),
		islands = IslandsPanel.new(windows),
		market = MarketPanel.new(windows),
		rewards = RewardsPanel.new(windows),
		community = CommunityPanel.new(windows),
		wardrobe = WardrobePanel.new(windows),
	}

	frames.pause:bindSettings(function()
		frames.settings:toggle()
	end)
	frames.pause:bindClosed(function()
		frames.settings:setVisible(false)
	end)

	return frames
end

return MainFrames
