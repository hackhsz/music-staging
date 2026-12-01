--!strict
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Values = require(script.Parent.Values)
local MenuScreen = require(Client.Interface.Canvases.MainFrames.MainMenu.MenuScreen)
local Button = require(Client.Interface.Master.Button)
local Bind = require(Client.Interface.Utils.Bind)
local Format = require(Client.Interface.Utils.Format)
local UiKit = require(Client.Interface.Utils.UiKit)

local OnEvent = Fusion.OnEvent
local DONE_TEXT = "DONE"
local DONE_TRANSPARENCY = 0.45
local DAILY_ROWS = 3
local READY_TAG = "Done"
-- The lobby's buttons and what each asks for. A button is found by name wherever it sits, so
-- moving one in Studio does not break it.
local BUTTON_ASKS: { [string]: string } = {
	HomeButton = "home",
	SongButton = "songs",
	LoadoutButton = "abilities",
	ShopButton = "shop",
	WardrobeButton = "wardrobe",
	QuestsButton = "quests",
	IslandsButton = "islands",
	SettingsButton = "settings",
	GiftButton = "daily",
	PassButton = "pass",
	CommunityButton = "community",
}
-- The menu's own rail repeats the lobby's buttons, by window key.
local NAV_ASKS: { [string]: string } = {
	home = "home",
	song = "songs",
	loadout = "abilities",
	shop = "shop",
	wardrobe = "wardrobe",
	quests = "quests",
	islands = "islands",
	settings = "settings",
}

type Scope = Fusion.Scope<typeof(Fusion)>

export type Props = {
	OnAsk: (ask: string) -> (),
	OnStats: () -> (),
}

export type Nodes = {
	-- The lobby's buttons by name.
	buttons: { [string]: GuiButton },
	rail: GuiObject?,
	side: GuiObject?,
	column: GuiObject?,
	coinLabel: TextLabel?,
	coinGain: TextLabel?,
	rankFill: GuiObject?,
}

local function findButton(gui: Instance?, name: string): GuiButton?
	local found = if gui ~= nil then gui:FindFirstChild(name, true) else nil

	return if found ~= nil and found:IsA("GuiButton") then found else nil
end

local function rankHint(stages: Values.Stages): string
	local challenger = stages.challenger

	if challenger == nil then
		local opens = if stages.nextOpens ~= nil then stages.nextOpens[1] else nil

		return if opens ~= nil then ("OPENS %s"):format(tostring(opens)) else "MORE STAGES COMING"
	end

	return if challenger.state ~= "PRACTICE"
		then ("CHALLENGE %s READY"):format(tostring(challenger.name))
		else ("%s XP TO %s"):format(Format.commas(tonumber(stages.toChallenge) or 0), tostring(challenger.name))
end

-- The player card's stage line and rank strip, read from the stages snapshot.
local function bindRank(scope: Scope, card: Instance?, strip: GuiObject?, values: Values.Values)
	local function fromStages(read: (stages: Values.Stages) -> string)
		return scope:Computed(function(use): string?
			local stages = use(values.Stages)

			return if stages ~= nil then read(stages) else nil
		end)
	end

	local ready = scope:Computed(function(use): boolean?
		local stages = use(values.Stages)

		return if stages ~= nil then Values.challengeReady(stages) else nil
	end)

	Bind.text(scope, UiKit.authored(card, "LevelLabel", "TextLabel"), fromStages(function(stages)
		return ("STAGE %d · %s"):format(tonumber(stages.rank) or 1, string.upper(tostring(stages.name)))
	end))
	Bind.text(scope, UiKit.child(card, "RankNumber", "TextLabel"), fromStages(function(stages)
		return tostring(tonumber(stages.rank) or 1)
	end))
	Bind.text(scope, UiKit.authored(strip, "NextLabel", "TextLabel"), fromStages(function(stages)
		local following = Values.following(stages)

		return if following ~= nil then ("NEXT: %s"):format(tostring(following.name)) else "TOP STAGE"
	end))
	Bind.text(scope, UiKit.authored(strip, "XpLabel", "TextLabel"), fromStages(function(stages)
		local xp, threshold = tonumber(stages.xp) or 0, tonumber(stages.threshold)

		return if threshold ~= nil
			then ("%s / %s XP"):format(Format.commas(xp), Format.commas(threshold))
			else ("%s XP"):format(Format.commas(xp))
	end))
	Bind.text(scope, UiKit.authored(strip, "HintLabel", "TextLabel"), fromStages(rankHint))

	if strip ~= nil then
		scope:Observer(ready):onBind(function()
			local current = Fusion.peek(ready)

			if current == true then
				CollectionService:AddTag(strip, READY_TAG)
			elseif current == false then
				CollectionService:RemoveTag(strip, READY_TAG)
			end
		end)
	end
end

-- Up to three daily challenge rows; the list stays hidden until there is one.
local function bindDaily(scope: Scope, column: Instance?, values: Values.Values)
	local daily = UiKit.child(column, "Daily", "GuiObject")

	if daily == nil then
		return
	end

	Bind.props(scope, daily, {
		Visible = scope:Computed(function(use)
			local list = use(values.Daily)

			return list ~= nil and #list > 0 and not use(values.StatsOpen)
		end),
	})

	for index = 1, DAILY_ROWS do
		local row = UiKit.authored(daily, "Row" .. index, "GuiObject")
		local name = UiKit.child(row, "NameLabel", "TextLabel")

		local function fromEntry(read: (entry: Values.Daily) -> any)
			return scope:Computed(function(use)
				local list = use(values.Daily)
				local entry = if list ~= nil then list[index] else nil

				return if entry ~= nil then read(entry) else nil
			end)
		end

		Bind.authored(scope, row, "Visible", scope:Computed(function(use): boolean?
			local list = use(values.Daily)

			return if list ~= nil then list[index] ~= nil else nil
		end))
		Bind.text(scope, name, fromEntry(function(entry)
			return string.upper(tostring(entry.name or ""))
		end))
		Bind.authored(scope, name, "TextTransparency", fromEntry(function(entry)
			return if entry.done == true then DONE_TRANSPARENCY else 0
		end))
		Bind.text(scope, UiKit.child(row, "ProgressLabel", "TextLabel"), fromEntry(function(entry)
			return if entry.done == true then DONE_TEXT else ("%d/%d"):format(entry.value or 0, entry.target or 0)
		end))
	end
end

local function bindStats(scope: Scope, column: Instance?, values: Values.Values)
	local stats = UiKit.authored(column, "Stats", "GuiObject")

	if stats == nil then
		return
	end

	Bind.props(scope, stats, { Visible = values.StatsOpen })

	for _, row in stats:GetChildren() do
		Bind.text(scope, UiKit.child(row, "ProgressLabel", "TextLabel"), scope:Computed(function(use): string?
			return use(values.Stats)[row.Name]
		end))
	end
end

-- Binds the Lobby layer's HUD: the icon rail and side buttons, and the player card (avatar, stage,
-- name, coins, rank strip) with the daily challenges or the player's stats below it. windows is the
-- menu whose own rail repeats the lobby's buttons.
local function FusionTemplate(
	scope: Scope,
	gui: ScreenGui?,
	windows: MenuScreen.MenuScreen?,
	values: Values.Values,
	props: Props
): Nodes
	local column = UiKit.authored(gui, "RightColumn", "GuiObject")
	local card = UiKit.authored(column, "Card", "GuiObject")
	local strip = UiKit.authored(card, "RankStrip", "GuiObject")
	local buttons: { [string]: GuiButton } = {}

	for name, ask in BUTTON_ASKS do
		local button = findButton(gui, name)

		if button == nil then
			continue
		end

		buttons[name] = button
		Button.hydrate(scope, button, {
			OnActivated = function()
				props.OnAsk(ask)
			end,
		})
		Bind.authored(scope, UiKit.child(button, "Dot", "GuiObject"), "Visible", scope:Computed(function(use): boolean?
			return use(values.Dots)[name]
		end))
	end

	-- The menu's rail belongs to the menu, so its buttons are only listened to.
	if windows ~= nil then
		for key, ask in NAV_ASKS do
			local button = windows:navButton(key)

			if button ~= nil then
				table.insert(scope, button.Activated:Connect(function()
					props.OnAsk(ask)
				end))
			end
		end
	end

	Button.hydrate(scope, UiKit.authored(card, "AddCoinsButton", "GuiButton"), {
		OnActivated = function()
			props.OnAsk("shop")
		end,
	})
	Bind.props(scope, UiKit.authored(card, "StatsButton", "GuiButton"), { [OnEvent("Activated")] = props.OnStats })
	Bind.props(scope, UiKit.authored(strip, "RankButton", "GuiButton"), {
		[OnEvent("Activated")] = function()
			props.OnAsk("rank")
		end,
	})
	Bind.text(scope, UiKit.authored(card, "NameLabel", "TextLabel"), values.Name)
	Bind.authored(scope, UiKit.authored(card, "AvatarFrame.Avatar", "ImageLabel"), "Image", values.Avatar)
	bindRank(scope, card, strip, values)
	bindDaily(scope, column, values)
	bindStats(scope, column, values)

	return {
		buttons = buttons,
		rail = UiKit.authored(gui, "Rail", "GuiObject"),
		side = UiKit.child(gui, "Side", "GuiObject"),
		column = column,
		coinLabel = UiKit.authored(card, "CoinLabel", "TextLabel"),
		coinGain = UiKit.authored(card, "CoinGain", "TextLabel"),
		rankFill = UiKit.authored(strip, "Bar.Fill", "GuiObject"),
	}
end

return FusionTemplate
