--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local UILoader = require(Client.Interface.UILoader)
local HudLife = require(Client.Interface.Utils.HudLife)
local UiKit = require(Client.Interface.Utils.UiKit)
local MenuScreen = require(Client.Interface.Canvases.MainFrames.MainMenu.MenuScreen)
local AbilityBar = require(script.Run.AbilityBar)
local AuthoredRunHud = require(script.Run.Classic.AuthoredRunHud)
local EventBanner = require(script.Run.Overlay.EventBanner)
local HintBar = require(script.Lobby.HintBar)
local MultiplayerPanel = require(script.Lobby.MultiplayerPanel)
local PadHud = require(script.Run.Pad.PadHud)
local RivalPortrait = require(script.Run.Pad.RivalPortrait)
local SideMenu = require(script.Lobby.SideMenu)
local SongBar = require(script.Run.Pad.SongBar)
local StepPad = require(script.Run.Pad.StepPad)

local BUILT_GUI_NAME = "Built"

export type HUD = {
	-- The Built layer, where the step grid and the song bar are authored; the screen is measured by it.
	gui: ScreenGui,
	run: AuthoredRunHud.AuthoredRunHud,
	hints: HintBar.HintBar,
	menu: SideMenu.SideMenu,
	multiplayer: MultiplayerPanel.MultiplayerPanel,
	pad: StepPad.StepPad,
	songBar: SongBar.SongBar,
	rivalPortrait: RivalPortrait.RivalPortrait,
	banner: EventBanner.EventBanner,
	abilityBar: AbilityBar.AbilityBar,
}

local HUD = {}

-- The ability cards authored in each layout that can show during a run.
local function abilityFrames(padGui: ScreenGui?, run: AuthoredRunHud.AuthoredRunHud): { [string]: GuiObject }
	local frames: { [string]: GuiObject } = {}

	for _, layout in PadHud.Layouts do
		local layoutFrame = if padGui ~= nil then padGui:FindFirstChild(layout) else nil
		local cards = if layoutFrame ~= nil then layoutFrame:FindFirstChild("Abilities") else nil

		if cards ~= nil and cards:IsA("GuiObject") then
			frames[layout] = cards
		end
	end

	local highway = run:abilityFrame()

	if highway ~= nil then
		frames.Highway = highway
	end

	return frames
end

function HUD.build(windows: MenuScreen.MenuScreen): HUD
	-- The screen is measured by this layer, so a place that lost it still gets an empty one.
	local gui = UILoader.Layer(BUILT_GUI_NAME)
		or UiKit.create("ScreenGui", {
			Name = BUILT_GUI_NAME,
			ResetOnSpawn = false,
			IgnoreGuiInset = false,
		}, Players.LocalPlayer:WaitForChild("PlayerGui"))
	local padGui = UILoader.Layer("PadHud")
	local gameGui = UILoader.Layer("GameHud")
	local lobbyGui = UILoader.Layer("Lobby")
	local run = AuthoredRunHud.new(UILoader.Layer("Derail"), padGui)

	-- Construction order is draw order for siblings at the same ZIndex.
	local hud: HUD = {
		gui = gui,
		run = run,
		hints = HintBar.new(UiKit.authored(gameGui, "RunHint", "GuiObject"), lobbyGui),
		menu = SideMenu.new(lobbyGui, windows),
		multiplayer = MultiplayerPanel.new(lobbyGui),
		pad = StepPad.new(gui, padGui),
		songBar = SongBar.new(gui),
		rivalPortrait = RivalPortrait.new(padGui),
		banner = EventBanner.new(gameGui),
		abilityBar = AbilityBar.new(abilityFrames(padGui, run)),
	}

	HudLife.attach({
		UiKit.authored(lobbyGui, "Side", "GuiObject"),
		UiKit.authored(lobbyGui, "Rail.Buttons", "GuiObject"),
		UiKit.authored(lobbyGui, "RightColumn.Card.TopButtons", "GuiObject"),
	})

	hud.songBar:bindThin(run:padLines())
	hud.songBar.onPlayerRival = function(shown: boolean)
		run:setPadLifeShown(not shown)
	end

	return hud
end

return HUD
