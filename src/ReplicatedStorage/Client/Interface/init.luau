--!strict
local StarterGui = game:GetService("StarterGui")
local Workspace = game:GetService("Workspace")

local UILoader = require(script.UILoader)
local Device = require(script.Utils.Device)
local GameInteractions = require(script.Canvases.GameInteractions)
local HUD = require(script.Canvases.HUD)
local MainFrames = require(script.Canvases.MainFrames)

-- The layers to show once their screens are bound; most ship disabled so nothing shows unbound.
local BOUND_LAYERS = { "GameHud", "Lobby", "Menu", "Transition", "Progress" }

local PHOTO_HINT = "PHOTO MODE: CENTER AVATAR  /  P EXIT  /  R REPLAY"
local STRIP_HEIGHT = 30
local SMALL_STRIP_HEIGHT = 24
local STRIP_GAP = 6
-- The pad shot puts the floor's far edge at about this fraction of the screen
-- height, so a short screen pulls the call-out strip up over the song bar
-- rather than down onto the tiles.
local PAD_FLOOR_TOP = 0.27
local PAD_AREA_GAP = 8
-- Reading a HUD element's layout after the frame's animation has moved it lays the screen out
-- again, and the pad shot and rival card did that every frame. The area is kept, and rebuilt
-- when the keys, CLAP or ability cards move (their rects come from VisibleCullStates) or this
-- often for the top block, whose panels bop with the music.
local PAD_AREA_REFRESH_SECONDS = 0.5

type State = {
	resultsShown: boolean,
	runActive: boolean,
	padLayout: boolean,
	photoMode: boolean,
	lessonFocus: boolean,
	windowOpen: boolean,
	screenOrigin: Vector2,
	screenSize: Vector2,
	padAreaCache: { rect: Rect, at: number, keys: Vector2, clap: Vector2, abilities: Vector2 }?,
	rivalLimit: number?,
}

type Fields = HUD.HUD & MainFrames.MainFrames & GameInteractions.GameInteractions & State

-- The UI is three canvases of screens that draw state and report taps. It owns no
-- game rules and never touches a remote; the controllers talk to the screens through
-- the fields below, and only the behaviour that spans several screens lives here.
local Interface = {}
Interface.__index = Interface

export type Interface = typeof(setmetatable({} :: Fields, Interface))

function Interface.hideDefaultRobloxUi()
	for _, coreGuiType in { Enum.CoreGuiType.Chat, Enum.CoreGuiType.PlayerList, Enum.CoreGuiType.Backpack, Enum.CoreGuiType.EmotesMenu } do
		pcall(function()
			StarterGui:SetCoreGuiEnabled(coreGuiType, false)
		end)
	end

	pcall(function()
		StarterGui:SetCore("TopbarEnabled", false)
	end)
end

function Interface.new(): Interface
	UILoader.Load()

	local frames = MainFrames.build()
	local hud = HUD.build(frames.windows)
	local interactions = GameInteractions.build()
	local gui = hud.gui
	local self = setmetatable({
		gui = gui,
		run = hud.run,
		hints = hud.hints,
		menu = hud.menu,
		multiplayer = hud.multiplayer,
		pad = hud.pad,
		songBar = hud.songBar,
		rivalPortrait = hud.rivalPortrait,
		banner = hud.banner,
		abilityBar = hud.abilityBar,
		windows = frames.windows,
		pause = frames.pause,
		settings = frames.settings,
		shop = frames.shop,
		abilityPicker = frames.abilityPicker,
		quests = frames.quests,
		stagePass = frames.stagePass,
		week = frames.week,
		islands = frames.islands,
		market = frames.market,
		rewards = frames.rewards,
		community = frames.community,
		wardrobe = frames.wardrobe,
		songSelect = frames.songSelect,
		stages = frames.stages,
		stagePanels = frames.stagePanels,
		results = interactions.results,
		popups = interactions.popups,
		transition = interactions.transition,
		tutorial = interactions.tutorial,
		resultsShown = false,
		runActive = false,
		padLayout = false,
		photoMode = false,
		lessonFocus = false,
		windowOpen = false,
		screenOrigin = Vector2.zero,
		screenSize = Vector2.zero,
		padAreaCache = nil,
		rivalLimit = nil,
	} :: Fields, Interface)

	local function measureScreen()
		self.screenOrigin = gui.AbsolutePosition
		self.screenSize = gui.AbsoluteSize
		self.padAreaCache = nil
		self.rivalLimit = nil
	end

	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(measureScreen)
	gui:GetPropertyChangedSignal("AbsolutePosition"):Connect(measureScreen)
	measureScreen()

	for _, name in BOUND_LAYERS do
		local layer = UILoader.Layer(name)

		if layer ~= nil then
			layer.Enabled = true
		end
	end

	self.stages:bindOpenChanged(function()
		-- The PLAY menu stands alone: any window or stage panel closes under it.
		if self.stages:isModeListOpen() then
			self.windows:close()
			self.stagePanels:closeAll()
		end

		self:refreshStageCover()
	end)
	self.menu:bindShown(function(shown)
		self.stages:setLobbyShown(shown)

		if not shown then
			self.stagePanels:closeAll()
		end
	end)
	self.windows:bindChanged(function(open: string?)
		self.windowOpen = open ~= nil
		self.menu:setMenuOpen(self.windowOpen)
		self:refreshStageCover()
	end)

	self:applyDeviceLayout()

	return self
end

function Interface.applyDeviceLayout(self: Interface)
	self.padAreaCache = nil
	self.rivalLimit = nil

	local isSmall = Device.isSmallViewport()
	local viewport = Device.viewportSize()

	self.run:setPadLayout(viewport, Device.topInset())
	self.hints:applyLayout(isSmall, Device.isTouch(), Device.isPhoneViewport(viewport))
	self.multiplayer:applyLayout(isSmall)
	self.songSelect:applyLayout(isSmall)
	self.results:applyLayout(isSmall)
	self.abilityBar:setView(if self.padLayout then self.run:padLayoutName() else "Highway")
	self.songBar:setThin(self.padLayout)

	local top, height = self:_calloutStrip(isSmall)
	self.banner:applyLayout(top, height)
end

-- The part of the screen in pixels the pad shot keeps the pad inside: under
-- the top block, so the combo and grade line never cover a target, and between
-- the step keys on the left and the CLAP key and ability cards on the right. On
-- a phone it also keeps clear of the score column, which sits beside the pad.
function Interface.padArea(self: Interface): Rect?
	local camera = Workspace.CurrentCamera

	if camera == nil then
		return nil
	end

	local origin, screen = self.screenOrigin, self.screenSize
	local keys = self.pad:footprint(origin, screen)
	local clap = self.pad:clapReach(origin, screen)
	local abilities = self.abilityBar:reach(origin, screen)
	local cache = self.padAreaCache
	local now = os.clock()

	if
		cache ~= nil
		and now - cache.at < PAD_AREA_REFRESH_SECONDS
		and cache.keys == keys
		and cache.clap == clap
		and cache.abilities == abilities
	then
		return cache.rect
	end

	local viewport = camera.ViewportSize
	local corner = Vector2.new(math.max(viewport.X - screen.X, 0) / 2, Device.topInset())
	local leftBottom, rightWidth, comboBottom = self.run:padFootprint(origin, screen)
	local phone = Device.isPhoneViewport(viewport)
	local top = math.max(leftBottom, comboBottom, self.rivalPortrait:bottom(origin.Y)) + PAD_AREA_GAP
	local left = math.max(keys.X, PAD_AREA_GAP)
	local right = math.max(clap.X, abilities.X + PAD_AREA_GAP, if phone then rightWidth + PAD_AREA_GAP else 0)
	local low = Vector2.new(left, top)
	local high = Vector2.new(screen.X - right, screen.Y - PAD_AREA_GAP)
	local rect = Rect.new(corner + low, corner + high)

	self.padAreaCache = { rect = rect, at = now, keys = keys, clap = clap, abilities = abilities }

	return rect
end

-- The rival's card sits where PadHud places it, shrunk if it would reach the
-- CLAP key or the ability cards under it.
function Interface.updateRivalPortrait(self: Interface, beat: number)
	local portrait = self.rivalPortrait

	if not portrait:isShown() then
		self.rivalLimit = nil
		return
	end

	local origin, screen = self.screenOrigin, self.screenSize
	local below = math.max(self.pad:clapReach(origin, screen).Y, self.abilityBar:reach(origin, screen).Y)
	local limit = origin.Y + screen.Y - below

	-- fit reads the card's layout, so it runs only when the room under the card changes.
	if limit ~= self.rivalLimit then
		self.rivalLimit = limit
		portrait:fit(limit)
	end

	portrait:update(beat)
end

-- Where floor events show: on the pad, in the grade line under the combo;
-- otherwise just under the song bar.
function Interface._calloutStrip(self: Interface, isSmall: boolean): (number, number)
	if self.padLayout then
		return self.run:padLineSpot(self.gui.AbsolutePosition)
	end

	local height = if isSmall then SMALL_STRIP_HEIGHT else STRIP_HEIGHT
	local viewportY = Device.viewportSize().Y
	local belowBar = self.songBar:bottom() + STRIP_GAP
	local aboveFloor = viewportY * PAD_FLOOR_TOP - Device.topInset() - height - STRIP_GAP

	return math.max(math.min(belowBar, aboveFloor), self.songBar:clockBottom() + STRIP_GAP), height
end

-- Re-lays the HUD out whenever the window or the device orientation changes.
function Interface.watchViewport(self: Interface)
	Device.onViewportChanged(function()
		self:applyDeviceLayout()
	end)
end

-- A run hides everything that is not part of it, so the screen is the floor, the
-- score column, and the pause and pad controls.
function Interface.setRunActive(self: Interface, active: boolean)
	self.runActive = active
	self.padAreaCache = nil
	self.rivalLimit = nil
	self.windows:setBlocked(active)

	if active then
		self.popups:clear()
		self.stages:clear()
		self.stagePanels:closeAll()
		self.stagePanels:hideResults()
		self.shop:setVisible(false)
		self.settings:setVisible(false)
		self.abilityPicker:setVisible(false)
		self.multiplayer:setStageLayout(true)
	end

	self.run:setRunActive(active)
	self.hints:setRunLayout(active)

	if not active then
		self.songBar:setVisible(false)
		self.abilityBar:setVisible(false)
		self.rivalPortrait:setRival(nil)
		self.banner:hide()
	end

	self.menu:setIdle(not active)
	self.multiplayer:setModeVisible(not active and not self.lessonFocus)
	self.pause:setRunActive(active)
	self.pad:setVisible(active and Device.isTouch())
end

-- The highway and the pad both show the song bar in place of the run column's
-- progress, and move the grade and combo off the middle of the screen.
function Interface.setRunLayout(self: Interface, highway: boolean, pad: boolean)
	self.padLayout = pad and not highway

	self.run:setPadActive(self.padLayout)
	self.run:setHighwayActive(highway)
	self.songBar:setVisible(highway or pad)

	-- On the pad the keys show on every device: they double as the guide to the next tile.
	if self.padLayout then
		self.pad:setVisible(true)
	end

	self:applyDeviceLayout()
end

function Interface.showAbility(self: Interface, title: string, detail: string?, color: Color3)
	self.run:showAbility(title, detail, color)
end

function Interface.showMilestone(self: Interface, text: string, combo: number?)
	self.run:showMilestone(text, combo)
	self.rivalPortrait:impressed()
end

function Interface.setComboExtras(self: Interface, multiplier: number, shieldReady: boolean)
	self.run:setComboExtras(multiplier, shieldReady)
end

function Interface.showShieldSave(self: Interface, combo: number)
	self.run:showShieldSave(combo)
end

-- callback toggles pause. The authored HUD's own button replaces the code-built
-- one when the place has tagged it.
function Interface.bindPauseToggle(self: Interface, callback: () -> ())
	self.pause:bindToggle(callback)
	self.pause:setButtonReplaced(self.run:bindPause(callback))
end

-- Song select is the lobby. The run column and the multiplayer status both sit
-- under the panel, so they come off the screen while it is open rather than
-- showing through the gaps.
function Interface.showSongSelect(self: Interface, songs: any)
	self:closePanels()

	if not self.songSelect:isVisible() then
		self.stages:closeAll()
		self.stagePanels:closeAll()
	end

	self.songSelect:show(songs)
	self:refreshStageCover()
	self.run:setIdle(true)
	self.multiplayer:setStageLayout(false)
	self.multiplayer:setVisible(false)
end

-- A picked song plays the picker's launch instead of closing it outright.
function Interface.launchSongSelect(self: Interface)
	self.songSelect:launch()
	self:refreshStageCover()
	self.run:setIdle(false)
	self.multiplayer:setVisible(true)
end

function Interface.hideSongSelect(self: Interface)
	self.songSelect:hide()
	self:refreshStageCover()
	self.run:setIdle(not self.runActive)
	self.multiplayer:setVisible(true)
end

-- The stage's lobby pieces step aside while the picker or a stage panel fills the screen,
-- and the rail, player card and mode button with them so nothing shows through.
function Interface.refreshStageCover(self: Interface)
	local panelOpen = self.stagePanels:isOpen() or self.stages:isOpen()

	self.stages:setCovered(self.songSelect:isVisible() or self.stagePanels:isOpen())
	self.menu:setCovered(panelOpen or self.stages:isModeListOpen())
	-- The solo/duo switch sits in the PLAY menu, so that menu does not cover it.
	self.multiplayer:setCovered(panelOpen or self.windowOpen)
end

function Interface.showSummary(self: Interface, summary: any)
	self:_setPhotoMode(false)
	self.run:showFinal(summary)
	self.results:show(summary)
	self.stagePanels:showResults(summary)
	self.resultsShown = true
	-- The authored results fill the screen; the lobby menu and hints would sit on it.
	self.multiplayer:setModeVisible(false)
	self.menu:setPhotoMode(true)
	self.hints:setResultsLayout(true)
	self.hints:setHint(nil)
end

-- The lesson keeps the lobby's rail, cards and play button out of the way, even
-- in the moments between its drills when no run is on.
function Interface.setLessonFocus(self: Interface, active: boolean)
	self.lessonFocus = active
	self.menu:setPhotoMode(active or self.photoMode or self.resultsShown)
	self.multiplayer:setVisible(not active and not self.photoMode)
	self.multiplayer:setModeVisible(not active and not self.runActive)
end

function Interface.isShowingResults(self: Interface): boolean
	return self.resultsShown
end

function Interface.hideResults(self: Interface)
	self:_setPhotoMode(false)

	-- The reveal and anything opened from it sat over the results, and leave with them.
	if self.resultsShown then
		self.stages:clear()
		self.stages:closeAll()
		self.stagePanels:closeAll()
	end

	self.results:hide()
	self.stagePanels:hideResults()
	self.resultsShown = false
	self.menu:setPhotoMode(self.lessonFocus)
	self.hints:setResultsLayout(false)
	self.multiplayer:setModeVisible(not self.runActive and not self.lessonFocus)

	-- The song card and score stay up beside the results; without a run they go too.
	if not self.runActive then
		self.run:setIdle(true)
	end
end

-- Home on the lobby rail: back to the bare lobby, whatever was open over it.
function Interface.closePanels(self: Interface)
	self.shop:setVisible(false)
	self.settings:setVisible(false)
	self.abilityPicker:setVisible(false)
	self.windows:close()
end

-- The dancer stays put while the picker or a run's results are up.
function Interface.blocksSteps(self: Interface): boolean
	return self.songSelect:isVisible() or self.results:hasPhoto()
end

function Interface.togglePhotoMode(self: Interface)
	if not self.results:hasPhoto() then
		return
	end

	self:_setPhotoMode(not self.photoMode)
end

function Interface._setPhotoMode(self: Interface, active: boolean)
	if self.photoMode == active then
		return
	end

	self.photoMode = active
	self.run:setPhotoMode(active)
	self.menu:setPhotoMode(active or self.results:hasPhoto() or self.lessonFocus)
	self.multiplayer:setVisible(not active and not self.lessonFocus)
	self.results:setPhotoMode(active)

	if active then
		self.shop:setVisible(false)
		self.hints:setHint(PHOTO_HINT)
	else
		self.hints:setHint(nil)
	end
end

return Interface
