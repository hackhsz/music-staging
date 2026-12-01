--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Values = require(script.Parent.Values)
local Button = require(Client.Interface.Master.Button)
local Bind = require(Client.Interface.Utils.Bind)
local UiKit = require(Client.Interface.Utils.UiKit)

local TABS = { "Daily", "Achievements" }
local DAILY_ROWS = 3
local STREAK_DOTS = 7
-- The medal road: this many medals to a row, each row this share of the road's height. The
-- road snakes, so every other row runs right to left.
local MEDALS_PER_ROW = 3
local ROW_SHARE = 0.36
local MEDAL_INSET = 0.17
local LINE_PIXELS = 6
local CAPTIONS = { earned = "EARNED", progress = "NEXT UP", locked = "LOCKED" }
local DIM = 0.55

export type WindowProps = {
	OnTab: (index: number) -> (),
	OnClaim: (row: number) -> (),
	OnClose: () -> (),
}

export type Nodes = {
	pages: { [number]: GuiObject },
	canvas: GuiObject?,
}

type Scope = Fusion.Scope<typeof(Fusion)>

local FusionTemplate = {}

local function fill(share: number): UDim2
	return UDim2.fromScale(math.clamp(share, 0, 1), 1)
end

-- A Computed that reads one field of a value that is nil until the controller sends it.
local function field<T>(scope: Scope, value: Fusion.UsedAs<T?>, read: (T) -> any)
	return scope:Computed(function(use)
		local current = use(value)

		return if current ~= nil then read(current) else nil
	end)
end

local function bindDailyRow(scope: Scope, window: GuiObject?, index: number, values: Values.Values, props: WindowProps)
	local row = UiKit.authored(window, "Daily.Row" .. index, "GuiObject")
	local claim = UiKit.authored(row, "ClaimButton", "GuiButton")
	local quest = scope:Computed(function(use): Values.DailyQuest?
		local daily = use(values.Daily)

		return if daily ~= nil then daily[index] else nil
	end)

	local function fromQuest(read: (Values.DailyQuest) -> any)
		return scope:Computed(function(use)
			local current = use(quest)

			return if current ~= nil then read(current) else nil
		end)
	end

	local claimable = fromQuest(function(current)
		return current.state == "claim"
	end)

	Bind.authored(scope, row, "Visible", scope:Computed(function(use)
		return if use(values.Daily) == nil then nil else use(quest) ~= nil
	end))
	Bind.text(scope, UiKit.authored(row, "NameLabel", "TextLabel"), fromQuest(function(current)
		return string.upper(current.name)
	end))
	Bind.authored(scope, UiKit.authored(row, "IconTile.Icon", "ImageLabel"), "Image", fromQuest(function(current)
		return if current.icon ~= "" then current.icon else nil
	end))
	Bind.text(scope, UiKit.authored(row, "ProgressLabel", "TextLabel"), fromQuest(function(current)
		return current.progress
	end))
	Bind.authored(scope, UiKit.authored(row, "Bar.Fill", "GuiObject"), "Size", fromQuest(function(current)
		return fill(current.fraction)
	end))
	Bind.text(scope, UiKit.authored(row, "RewardLabel", "TextLabel"), fromQuest(function(current)
		return current.reward
	end))
	Bind.text(scope, UiKit.authored(claim, "Label", "TextLabel"), fromQuest(function(current)
		return if current.state == "claim" then "CLAIM " .. current.reward else current.reward .. " CLAIMED"
	end))

	for path, state in { ClaimButton = false, RewardChip = "progress", RewardLabel = "progress", DoneMark = "done" } do
		Bind.authored(scope, UiKit.authored(row, path, "GuiObject"), "Visible", fromQuest(function(current)
			return if state == false then current.state ~= "progress" else current.state == state
		end))
	end

	Button.bindLit(scope, row, claimable)
	Button.hydrate(scope, claim, {
		OnActivated = function()
			props.OnClaim(index)
		end,
		Lit = claimable,
	})
end

-- Binds the Quests window. Daily: today's challenges as rows with a claim button, the streak
-- and the first-song bonus. Achievements: the summary and the detail card; the medal road
-- itself is built by Road.
function FusionTemplate.Window(scope: Scope, window: GuiObject?, values: Values.Values, props: WindowProps): Nodes
	local pages: { [number]: GuiObject } = {}

	for index, name in TABS do
		local page = UiKit.authored(window, name, "GuiObject")

		if page ~= nil then
			pages[index] = page
		end

		Bind.props(scope, page, {
			Visible = scope:Computed(function(use)
				return use(values.Tab) == index
			end),
		})
		Button.hydrate(scope, UiKit.authored(window, "Tabs.Tab" .. index, "GuiButton"), {
			OnActivated = function()
				props.OnTab(index)
			end,
			Lit = scope:Computed(function(use)
				return use(values.Tab) == index
			end),
		})
	end

	local counts = scope:Computed(function(use)
		local daily, achievements = use(values.Daily), use(values.Achievements)

		if daily == nil or achievements == nil then
			return nil
		end

		local done, earned = 0, 0

		for _, quest in daily do
			if quest.state ~= "progress" then
				done += 1
			end
		end

		for _, achievement in achievements do
			if achievement.state == "earned" then
				earned += 1
			end
		end

		return { done = done, daily = #daily, earned = earned, total = #achievements }
	end)

	Bind.text(scope, UiKit.authored(window, "Tabs.Tab1.Count", "TextLabel"), field(scope, counts, function(count)
		return ("%d/%d"):format(count.done, count.daily)
	end))
	Bind.text(scope, UiKit.authored(window, "Tabs.Tab2.Count", "TextLabel"), field(scope, counts, function(count)
		return ("%d/%d"):format(count.earned, count.total)
	end))
	Bind.text(scope, UiKit.authored(window, "Achievements.Summary.CountLabel", "TextLabel"), field(scope, counts, function(count)
		return ("%d / %d"):format(count.earned, count.total)
	end))
	Bind.authored(scope, UiKit.authored(window, "Achievements.Summary.Bar.Fill", "GuiObject"), "Size", field(scope, counts, function(count)
		return fill(if count.total > 0 then count.earned / count.total else 0)
	end))

	for index = 1, DAILY_ROWS do
		bindDailyRow(scope, window, index, values, props)
	end

	local page = pages[1]

	Bind.text(scope, UiKit.authored(page, "ResetChip.Label", "TextLabel"), values.ResetText)

	for path, key in { ["TodayBar.DoneLabel"] = "done", ["TodayBar.CoinsLabel"] = "coins", ["Streak.ValueLabel"] = "streak", ["Bonus.ValueLabel"] = "bonus" } do
		Bind.text(scope, UiKit.authored(page, path, "TextLabel"), field(scope, values.Today, function(today)
			return (today :: any)[key]
		end))
	end

	for index = 1, STREAK_DOTS do
		Button.bindLit(scope, UiKit.authored(page, "Streak.Dot" .. index, "GuiObject"), field(scope, values.Today, function(today)
			return index <= today.lit
		end))
	end

	local strip = UiKit.authored(page, "Rank", "GuiObject")

	Bind.text(scope, UiKit.authored(strip, "NumberLabel", "TextLabel"), field(scope, values.Level, function(level)
		return tostring(level.level)
	end))
	Bind.text(scope, UiKit.authored(strip, "NameLabel", "TextLabel"), field(scope, values.Level, function(level)
		return string.upper(level.name)
	end))
	Bind.text(scope, UiKit.authored(strip, "XpLabel", "TextLabel"), field(scope, values.Level, function(level)
		return if level.maxed then "MAX RANK" else ("%d / %d XP"):format(level.into, level.need)
	end))
	Bind.authored(scope, UiKit.authored(strip, "Bar.Fill", "GuiObject"), "Size", field(scope, values.Level, function(level)
		return fill(if level.maxed then 1 else level.into / math.max(level.need, 1))
	end))

	local detail = UiKit.authored(window, "Achievements.Detail", "GuiObject")
	local shown = values.Shown

	Bind.text(scope, UiKit.authored(detail, "Caption.Label", "TextLabel"), field(scope, shown, function(achievement)
		return CAPTIONS[achievement.state] or ""
	end))
	Bind.authored(scope, UiKit.authored(detail, "Badge", "ImageLabel"), "Image", field(scope, shown, function(achievement)
		return achievement.badge
	end))
	Bind.text(scope, UiKit.authored(detail, "NameLabel", "TextLabel"), field(scope, shown, function(achievement)
		return string.upper(achievement.name)
	end))
	Bind.text(scope, UiKit.authored(detail, "GoalLabel", "TextLabel"), field(scope, shown, function(achievement)
		return achievement.goal
	end))
	Bind.text(scope, UiKit.authored(detail, "ProgressLabel", "TextLabel"), field(scope, shown, function(achievement)
		return achievement.progress
	end))
	Bind.authored(scope, UiKit.authored(detail, "Bar.Fill", "GuiObject"), "Size", field(scope, shown, function(achievement)
		return fill(achievement.fraction)
	end))
	Bind.text(scope, UiKit.authored(detail, "Reward.Label", "TextLabel"), field(scope, shown, function(achievement)
		return achievement.reward
	end))
	Bind.authored(scope, UiKit.authored(detail, "Reward.Icon", "ImageLabel"), "Image", field(scope, shown, function(achievement)
		return achievement.rewardIcon or ""
	end))

	local canvas = UiKit.authored(window, "Achievements.Road.Canvas", "GuiObject")

	Bind.props(scope, UiKit.authored(canvas, "MedalTemplate", "GuiObject"), { Visible = false })
	Button.hydrate(scope, UiKit.authored(window, "CloseButton", "GuiButton"), { OnActivated = props.OnClose })

	return { pages = pages, canvas = canvas }
end

-- Where medal number index sits on the road, as shares of the canvas.
local function medalSpot(index: number, rows: number): (number, number)
	local row = (index - 1) // MEDALS_PER_ROW
	local column = (index - 1) % MEDALS_PER_ROW
	local step = (1 - 2 * MEDAL_INSET) / math.max(MEDALS_PER_ROW - 1, 1)

	if row % 2 == 1 then
		column = MEDALS_PER_ROW - 1 - column
	end

	return MEDAL_INSET + column * step, (row + 0.5) / rows
end

-- The road of medals, one per achievement in the catalog's order, built into scope so the
-- next render can clean the whole road away.
function FusionTemplate.Road(scope: Scope, nodes: Nodes, achievements: { Values.Achievement }, values: Values.Values, onPick: (id: string) -> ())
	local canvas = nodes.canvas
	local template = UiKit.authored(canvas, "MedalTemplate", "GuiObject")
	local lineTemplate = UiKit.authored(canvas, "LineTemplate", "GuiObject")

	if canvas == nil or template == nil then
		return
	end

	local rows = math.max(math.ceil(#achievements / MEDALS_PER_ROW), 1)

	-- The canvas is the designer's and outlives the road, so its height is set, not bound.
	canvas.Size = UDim2.fromScale(1, math.max(rows * ROW_SHARE, 1))

	for index, achievement in achievements do
		local x, y = medalSpot(index, rows)
		local locked = achievement.state == "locked"
		local medal = scope:Hydrate(template:Clone())({
			Name = achievement.id,
			Position = UDim2.fromScale(x, y),
			Visible = true,
			Parent = canvas,
		}) :: GuiObject

		Bind.props(scope, UiKit.authored(medal, "Badge", "ImageLabel"), {
			Image = achievement.badge,
			ImageTransparency = if locked then DIM else 0,
		})
		Bind.props(scope, UiKit.authored(medal, "NameLabel", "TextLabel"), {
			Text = ("%d. %s"):format(index, string.upper(achievement.name)),
		})
		Bind.props(scope, UiKit.authored(medal, "RewardLabel", "TextLabel"), { Text = achievement.reward })
		Bind.props(scope, UiKit.authored(medal, "Lock", "GuiObject"), { Visible = locked })
		Button.bindLit(scope, medal, scope:Computed(function(use)
			local shown = use(values.Shown)

			return shown ~= nil and shown.id == achievement.id
		end))

		if medal:IsA("GuiButton") then
			Button.hydrate(scope, medal, {
				OnActivated = function()
					onPick(achievement.id)
				end,
			})
		end

		-- The stretch of road leading to this medal is lit once the one before it is earned.
		if index > 1 and lineTemplate ~= nil then
			local fromX, fromY = medalSpot(index - 1, rows)
			local sameRow = math.abs(fromY - y) < 0.001
			local line = scope:Hydrate(lineTemplate:Clone())({
				Name = "Line" .. index,
				Visible = true,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale((fromX + x) / 2, (fromY + y) / 2),
				Size = if sameRow
					then UDim2.new(math.abs(x - fromX), 0, 0, LINE_PIXELS)
					else UDim2.new(0, LINE_PIXELS, math.abs(y - fromY), 0),
				Parent = canvas,
			}) :: GuiObject

			Button.bindLit(scope, line, achievements[index - 1].state == "earned")
		end
	end
end

return FusionTemplate
