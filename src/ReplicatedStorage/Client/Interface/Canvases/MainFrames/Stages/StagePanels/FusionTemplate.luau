--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Values = require(script.Parent.Values)
local StageKit = require(Client.Interface.Canvases.MainFrames.Stages.StageKit)
local Button = require(Client.Interface.Master.Button)
local Bind = require(Client.Interface.Utils.Bind)
local Format = require(Client.Interface.Utils.Format)
local UiKit = require(Client.Interface.Utils.UiKit)

local MAX_ROADMAP_STAGES = 5
local SECTION_TITLES: { [string]: string } = {
	current = "STAGE %d SETLIST · FULL XP",
	done = "STAGE %d · 50%% XP",
	locked = "STAGE %d · LOCKED",
}

type Scope = Fusion.Scope<typeof(Fusion)>
type Snapshot = Values.Snapshot
type Summary = Values.Summary
-- The designer's look for one stage state, read from the authored node or card in that state.
type Look = {
	background: Color3,
	transparency: number,
	image: Color3?,
	stroke: Color3?,
	labels: { [string]: Color3 },
}
-- The challenger, with the snapshot it came in.
type Challenge = { challenger: any, snapshot: Snapshot }
-- A stage on the roadmap, with the stage before it.
type Stop = { stage: any, before: any }

export type Props = {
	OnCloseSongs: () -> (),
	OnNoticeClosed: () -> (),
	OnPlayPicked: () -> (),
	-- The link from an older stage's chart to the current setlist, where XP is full.
	OnFullXp: () -> (),
	OnFilter: (filter: string) -> (),
	OnDifficulty: (tabName: string) -> (),
	OnCloseRoadmap: () -> (),
	OnPlayGoal: () -> (),
	OnChallenge: () -> (),
	OnPrompt: (accepted: boolean) -> (),
	OnResultsChallenge: () -> (),
}

export type Nodes = {
	songs: GuiObject?,
	roadmap: GuiObject?,
	prompt: GuiObject?,
	results: GuiObject?,
	xpPanel: GuiObject?,
	list: GuiObject?,
	-- The browser list's authored rows by name (HeaderCurrent, Row, RowSelected, Row3, LockedRow).
	templates: { [string]: GuiObject },
}

local FusionTemplate = {}

local function lookOf(gui: GuiObject?): Look?
	if gui == nil then
		return nil
	end

	local labels: { [string]: Color3 } = {}

	for _, child in gui:GetChildren() do
		if child:IsA("TextLabel") then
			labels[child.Name] = child.TextColor3
		end
	end

	local stroke = gui:FindFirstChildOfClass("UIStroke")

	return {
		background = gui.BackgroundColor3,
		transparency = gui.BackgroundTransparency,
		image = if gui:IsA("ImageButton") or gui:IsA("ImageLabel") then gui.ImageColor3 else nil,
		stroke = if stroke ~= nil then stroke.Color else nil,
		labels = labels,
	}
end

local function previewLine(xp: any): string
	local sum = ("%d + %d"):format(xp.finish, xp.bonus)
	local text = if xp.payClass == "LOWER"
		then ("GRADE %s: (%s) × 50%%"):format(xp.grade, sum)
		else ("GRADE %s: %s"):format(xp.grade, sum)

	if xp.first > 0 then
		text ..= (" + NEW %d"):format(xp.first)
	end

	return ("%s = %d XP"):format(text, xp.total)
end

local function xpLine(snapshot: Snapshot): string
	return if snapshot.threshold ~= nil
		then ("%s / %s XP"):format(Format.commas(snapshot.xp), Format.commas(snapshot.threshold))
		else ("%s XP"):format(Format.commas(snapshot.xp))
end

local function nextStep(summary: Summary): string
	local outcome = summary.challenge
	local challenger = summary.stages.challenger

	if type(outcome) == "table" then
		local score, target = tonumber(outcome.score) or 0, tonumber(outcome.target) or 0

		return if outcome.beaten == true
			then ("%s BEATEN"):format(tostring(outcome.name))
			else ("BEST %s / %s · RETRY"):format(StageKit.scoreText(score), StageKit.scoreText(target))
	end

	if challenger == nil then
		return ""
	end

	return if challenger.state == "PRACTICE"
		then ("%s XP TO %s"):format(Format.commas(summary.stages.toChallenge), challenger.name)
		else "STAGE UP READY"
end

local function hide(scope: Scope, root: Instance?, names: { string })
	for _, name in names do
		Bind.props(scope, UiKit.authored(root, name, "GuiObject"), { Visible = false })
	end
end

local function press(scope: Scope, root: Instance?, path: string, callback: () -> ())
	Button.hydrate(scope, UiKit.authored(root, path, "GuiButton"), { OnActivated = callback })
end

local function challengeOf(scope: Scope, values: Values.Values): Fusion.Computed<Challenge?>
	return scope:Computed(function(use): Challenge?
		local snapshot = use(values.Snapshot)
		local challenger = if snapshot ~= nil then snapshot.challenger else nil

		return if challenger ~= nil then { challenger = challenger, snapshot = snapshot :: Snapshot } else nil
	end)
end

-- Draws gui in the designer's look for its stage's state.
local function bindLook(scope: Scope, gui: GuiObject?, looks: { [string]: Look? }, stop: Fusion.Computed<Stop?>)
	if gui == nil then
		return
	end

	local onLook = Bind.under(scope, gui, scope:Computed(function(use): Look?
		local current = use(stop)

		return if current ~= nil then looks[current.stage.state] else nil
	end))

	Bind.authored(scope, gui, "BackgroundColor3", onLook.from(function(look: Look)
		return look.background
	end))
	Bind.authored(scope, gui, "BackgroundTransparency", onLook.from(function(look: Look)
		return look.transparency
	end))
	Bind.authored(scope, gui:FindFirstChildOfClass("UIStroke"), "Color", onLook.from(function(look: Look)
		return look.stroke
	end))

	if gui:IsA("ImageButton") or gui:IsA("ImageLabel") then
		Bind.authored(scope, gui, "ImageColor3", onLook.from(function(look: Look)
			return look.image
		end))
	end

	for _, child in gui:GetChildren() do
		if child:IsA("TextLabel") then
			Bind.authored(scope, child, "TextColor3", onLook.from(function(look: Look)
				return look.labels[child.Name]
			end))
		end
	end
end

-- The picked chart beside the browser's list, when it is one the player can play.
local function bindSongDetail(scope: Scope, detail: GuiObject?, values: Values.Values, props: Props)
	local open = scope:Computed(function(use): Values.Pick?
		local pick = use(values.Pick)

		return if pick ~= nil and pick.stage.state ~= "locked" then pick else nil
	end)
	local shown = scope:Computed(function(use): boolean?
		return if use(values.Snapshot) ~= nil then use(open) ~= nil else nil
	end)
	local onPick = Bind.under(scope, detail, open)

	for _, name in { "XpBox", "SelectButton", "IndexLabel", "TitleLabel", "ArtistLabel", "Art" } do
		Bind.authored(scope, UiKit.authored(detail, name, "GuiObject"), "Visible", shown)
	end

	local graded = scope:Computed(function(use): boolean?
		local pick = use(open)

		return if use(values.Snapshot) ~= nil then pick ~= nil and pick.chart.grade ~= nil else nil
	end)

	Bind.authored(scope, UiKit.authored(detail, "BestLabel", "GuiObject"), "Visible", graded)
	onPick.text("IndexLabel", function(pick: Values.Pick)
		return ("%02d"):format(pick.stage.rank)
	end)
	onPick.text("TitleLabel", function(pick: Values.Pick)
		return tostring(pick.chart.songTitle)
	end)
	onPick.text("ArtistLabel", function(pick: Values.Pick)
		local chart = pick.chart

		return if chart.challenger ~= nil
			then ("%s · %s'S SONG"):format(chart.difficulty, chart.challenger)
			else chart.difficulty
	end)
	onPick.text("XpBox.Line1", function(pick: Values.Pick)
		local lower = pick.chart.xp.payClass == "LOWER"

		return ("STAGE %d CHART · %s"):format(pick.stage.rank, if lower then "50% XP" else "FULL XP")
	end)
	onPick.text("XpBox.Line2", function(pick: Values.Pick)
		return previewLine(pick.chart.xp)
	end)
	onPick.text("XpBox.Line3", function(pick: Values.Pick)
		return ("FIRST SONG TODAY ×2 = %d"):format(pick.chart.xp.total * 2)
	end)
	onPick.shows("XpBox.Line3", function(pick: Values.Pick)
		return pick.snapshot.dailyAvailable == true
	end)
	onPick.shows("XpBox.FullXpLink", function(pick: Values.Pick)
		return pick.chart.xp.payClass == "LOWER"
	end)
	onPick.text("XpBox.FullXpLink.Label", function(pick: Values.Pick)
		return ("FULL XP: STAGE %d SETLIST ›"):format(pick.snapshot.rank)
	end)
	onPick.text("BestLabel", function(pick: Values.Pick)
		return ("BEST: %s"):format(tostring(pick.chart.grade))
	end)
	press(scope, detail, "SelectButton", props.OnPlayPicked)
	press(scope, detail, "XpBox.FullXpLink", props.OnFullXp)
end

-- The song browser: filter and difficulty tabs over a list the browser lays out, and the pick's detail.
local function bindSongs(scope: Scope, songs: GuiObject?, values: Values.Values, props: Props): { [string]: GuiObject }
	local list = UiKit.authored(songs, "List", "GuiObject")
	local picked = UiKit.authored(songs, "Filters.AllTab", "GuiObject")
	local resting = UiKit.authored(songs, "Filters.StageTab", "GuiObject")
	local tabLooks: { [boolean]: UiKit.ImageState? } = {
		[true] = if picked ~= nil and picked:IsA("ImageButton") then UiKit.imageState(picked) else nil,
		[false] = if resting ~= nil and resting:IsA("ImageButton") then UiKit.imageState(resting) else nil,
	}
	local templates: { [string]: GuiObject } = {}
	local onSongs = Bind.under(scope, songs, values.Snapshot)

	for _, child in if list ~= nil then list:GetChildren() else {} do
		if child:IsA("GuiObject") then
			templates[child.Name] = child
			Bind.props(scope, child, { Visible = false })
		end
	end

	-- A tab in the designer's picked or resting art, by whether it is the one in use.
	local function tab(path: string, inUse: (use: Fusion.Use) -> boolean, onPress: () -> ())
		local button = UiKit.authored(songs, path, "GuiObject")
		local look = scope:Computed(function(use): UiKit.ImageState?
			return if use(values.Snapshot) ~= nil then tabLooks[inUse(use)] else nil
		end)

		if button ~= nil then
			scope:Observer(look):onBind(function()
				local current = Fusion.peek(look)

				if current ~= nil then
					UiKit.setImage(button, current)
				end
			end)
		end

		press(scope, songs, path, onPress)
	end

	for tabName, filter in Values.FilterTabs do
		tab("Filters." .. tabName, function(use)
			return use(values.Filter) == filter
		end, function()
			props.OnFilter(filter)
		end)
	end

	for tabName in Values.DifficultyTabs do
		tab("Difficulty." .. tabName, function(use)
			return use(values.Difficulty) == tabName
		end, function()
			props.OnDifficulty(tabName)
		end)
	end

	onSongs.text("Filters.StageTab.Label", function(snapshot: Snapshot)
		return ("STAGE %d"):format(snapshot.rank)
	end)
	Bind.authored(scope, UiKit.authored(songs, "Notice", "GuiObject"), "Visible", scope:Computed(function(use): boolean?
		local snapshot = use(values.Snapshot)

		return if snapshot ~= nil then snapshot.showNotice == true and not use(values.NoticeClosed) else nil
	end))
	onSongs.text("Notice.Label", function(snapshot: Snapshot)
		return tostring(snapshot.lowerNotice or "")
	end)
	hide(scope, songs, { "Filters.LeagueTab" })
	bindSongDetail(scope, UiKit.authored(songs, "Detail", "GuiObject"), values, props)
	press(scope, songs, "BackButton", props.OnCloseSongs)
	press(scope, songs, "Notice.CloseButton", props.OnNoticeClosed)

	return templates
end

-- The roadmap: the next challenger, the XP rules, the next goal, and the path of stages.
local function bindRoadmap(scope: Scope, roadmap: GuiObject?, values: Values.Values, props: Props)
	local hero = UiKit.authored(roadmap, "Hero", "GuiObject")
	local path = UiKit.authored(roadmap, "Path", "GuiObject")
	local goal = UiKit.authored(roadmap, "Goal", "GuiObject")
	local nodeLooks: { [string]: Look? } = {
		done = lookOf(UiKit.authored(path, "Node1", "GuiObject")),
		current = lookOf(UiKit.authored(path, "Node3", "GuiObject")),
		locked = lookOf(UiKit.authored(path, "Node4", "GuiObject")),
	}
	local cardLooks: { [string]: Look? } = {
		done = lookOf(UiKit.authored(roadmap, "Card1", "GuiObject")),
		current = lookOf(UiKit.authored(roadmap, "Card3", "GuiObject")),
		locked = lookOf(UiKit.authored(roadmap, "Card4", "GuiObject")),
	}
	local onRoad = Bind.under(scope, roadmap, values.Snapshot)
	local onHero = Bind.under(scope, hero, values.Snapshot)
	local onChallenger = Bind.under(scope, hero, challengeOf(scope, values))
	local onGoal = Bind.under(scope, goal, values.Snapshot)
	local rules = onRoad.from(function(snapshot: Snapshot)
		return if type(snapshot.xpRules) == "table" then snapshot.xpRules else nil
	end)
	local onRules = Bind.under(scope, UiKit.authored(roadmap, "XpRules", "GuiObject"), rules)

	onRoad.text("SubLabel", function(snapshot: Snapshot)
		local following = snapshot.stageList[snapshot.rank + 1]

		return if snapshot.threshold ~= nil and following ~= nil
			then ("%s TO %s"):format(xpLine(snapshot), tostring(following.name))
			else "TOP STAGE REACHED"
	end)
	onHero.text("TitleLabel", function(snapshot: Snapshot)
		return if snapshot.challenger ~= nil then string.upper(snapshot.challenger.songTitle) else "TOP STAGE"
	end)

	for _, name in { "ToGoLabel", "Line1", "NameTag", "XpBar", "RetryTag", "ChallengeButton" } do
		onHero.shows(name, function(snapshot: Snapshot)
			return snapshot.challenger ~= nil
		end)
	end

	StageKit.portrait(scope, UiKit.authored(hero, "Portrait", "ImageLabel"), onHero.from(function(snapshot: Snapshot)
		return if snapshot.challenger ~= nil then snapshot.challenger.name else nil
	end))
	local fill = onHero.from(function(snapshot: Snapshot)
		return UDim2.fromScale(Values.share(snapshot), 1)
	end)

	Bind.authored(scope, UiKit.authored(hero, "XpBar.Fill", "GuiObject"), "Size", fill)
	onChallenger.text("NameTag", function(current: Challenge)
		return ("%s · CHALLENGER"):format(current.challenger.name)
	end)
	onChallenger.text("Line1", function(current: Challenge)
		local challenger = current.challenger
		local target = StageKit.scoreText(challenger.target)

		return ("%s · GRADE %s · TARGET %s"):format(challenger.difficulty, challenger.needGrade, target)
	end)
	onChallenger.text("ToGoLabel", function(current: Challenge)
		local challenger, snapshot = current.challenger, current.snapshot

		local opens, toGo = Format.commas(snapshot.threshold or 0), Format.commas(snapshot.toChallenge)

		return if challenger.state ~= "PRACTICE"
			then ("%s IS READY"):format(challenger.name)
			else ("OPENS AT %s XP · %s TO GO"):format(opens, toGo)
	end)
	onChallenger.text("ChallengeButton.Label", function(current: Challenge)
		local challenger = current.challenger

		return if challenger.state ~= "PRACTICE" then ("CHALLENGE %s"):format(challenger.name) else "LOCKED"
	end)
	Button.hydrate(scope, UiKit.authored(hero, "ChallengeButton", "GuiButton"), {
		OnActivated = props.OnChallenge,
		Enabled = onChallenger.from(function(current: Challenge)
			return current.challenger.state ~= "PRACTICE"
		end),
	})
	onRules.text("Row1.Value", function(rules: any)
		return ("+%d"):format(rules.finish)
	end)
	onRules.text("Row2.Value", function(rules: any)
		local grades = rules.grades or {}

		return ("+%d · %d · %d · %d"):format(grades.S or 0, grades.A or 0, grades.B or 0, grades.C or 0)
	end)
	onRules.text("Row3.Value", function(rules: any)
		return ("+%d"):format(rules.first)
	end)
	onRules.text("Row4.Value", function(rules: any)
		return ("+%d"):format(rules.friend)
	end)
	onRules.text("Row5.Value", function(rules: any)
		return ("×%d"):format(rules.todayMultiplier)
	end)
	onGoal.text("Headline", function(snapshot: Snapshot)
		return if snapshot.nextGoal ~= nil then tostring(snapshot.nextGoal.headline) else "EVERY SONG AT S"
	end)
	onGoal.text("Detail", function(snapshot: Snapshot)
		return if snapshot.nextGoal ~= nil then tostring(snapshot.nextGoal.detail) else "NOTHING LEFT ON THIS STAGE"
	end)
	onGoal.text("Badge", function(snapshot: Snapshot)
		local nextGoal = snapshot.nextGoal

		return if nextGoal ~= nil and nextGoal.grade ~= nil then tostring(nextGoal.grade) else ""
	end)
	onGoal.shows("Badge", function(snapshot: Snapshot)
		return snapshot.nextGoal ~= nil and snapshot.nextGoal.grade ~= nil
	end)
	onGoal.shows("PlayButton", function(snapshot: Snapshot)
		return snapshot.nextGoal ~= nil
	end)

	local nodes: { GuiObject? } = {}

	for index = 1, MAX_ROADMAP_STAGES do
		nodes[index] = UiKit.authored(path, "Node" .. index, "GuiObject")
	end

	-- The track runs from the first stage to the last shown, and its done part to the player's stage.
	local first = nodes[1]

	local function span(bar: GuiObject?, toward: (snapshot: Snapshot, last: number) -> number)
		if bar == nil or first == nil then
			return
		end

		local height = bar.Size.Y

		Bind.authored(scope, bar, "Size", onRoad.from(function(snapshot: Snapshot)
			local last = math.min(#snapshot.stageList, MAX_ROADMAP_STAGES)
			local node = nodes[toward(snapshot, last)]

			return if node ~= nil
				then UDim2.new(node.Position.X.Scale - first.Position.X.Scale, 0, height.Scale, height.Offset)
				else nil
		end))
	end

	span(UiKit.authored(path, "Track", "GuiObject"), function(_snapshot, last)
		return last
	end)
	span(UiKit.authored(path, "Done", "GuiObject"), function(snapshot, last)
		return math.min(snapshot.rank, last)
	end)

	for index = 1, MAX_ROADMAP_STAGES do
		local node = nodes[index]
		local card = UiKit.authored(roadmap, "Card" .. index, "GuiObject")
		local stop = scope:Computed(function(use): Stop?
			local snapshot = use(values.Snapshot)
			local stage = if snapshot ~= nil then snapshot.stageList[index] else nil

			return if stage ~= nil then { stage = stage, before = (snapshot :: Snapshot).stageList[index - 1] } else nil
		end)
		local present = onRoad.from(function(snapshot: Snapshot)
			return snapshot.stageList[index] ~= nil
		end)
		local onNode = Bind.under(scope, node, stop)
		local onCard = Bind.under(scope, card, stop)

		Bind.authored(scope, node, "Visible", present)
		Bind.authored(scope, card, "Visible", present)
		bindLook(scope, node, nodeLooks, stop)
		bindLook(scope, card, cardLooks, stop)
		StageKit.portrait(scope, UiKit.authored(node, "Portrait", "ImageLabel"), onNode.from(function(current: Stop)
			return if current.before ~= nil then current.before.challenger else nil
		end))
		onNode.text("NameTag", function(current: Stop)
			local before = current.before

			return if before ~= nil and before.challenger ~= nil then before.challenger else "START"
		end)
		onNode.shows("Stamp", function(current: Stop)
			return current.stage.state ~= "locked" and current.before ~= nil
		end)
		onNode.shows("YouTag", function(current: Stop)
			return current.stage.state == "current"
		end)
		onNode.shows("LockTag", function(current: Stop)
			return current.stage.state == "locked"
		end)
		onNode.text("LockTag", function(current: Stop)
			return ("%s XP"):format(Format.commas(current.stage.xp))
		end)
		onCard.text("TitleLabel", function(current: Stop)
			return tostring(current.stage.name)
		end)
		onCard.text("SetHeader", function(current: Stop)
			return if current.stage.need ~= "" then tostring(current.stage.need) else "START"
		end)
		onCard.text("SetLabel", function(current: Stop)
			return table.concat(current.stage.opens, " · ")
		end)
	end

	press(scope, roadmap, "CloseButton", props.OnCloseRoadmap)
	press(scope, goal, "PlayButton", props.OnPlayGoal)
end

-- The card between pressing a challenger's chart and starting it.
local function bindPrompt(scope: Scope, prompt: GuiObject?, values: Values.Values, props: Props)
	local panel = UiKit.authored(prompt, "Panel", "GuiObject")
	local onPanel = Bind.under(scope, panel, challengeOf(scope, values))

	StageKit.portrait(scope, UiKit.authored(panel, "Portrait", "ImageLabel"), onPanel.from(function(current: Challenge)
		return current.challenger.name
	end))
	onPanel.text("NameTag", function(current: Challenge)
		return tostring(current.challenger.name)
	end)
	onPanel.text("SubLabel", function(current: Challenge)
		return ("%s · STAGE %d CHALLENGER"):format(current.challenger.name, current.snapshot.rank + 1)
	end)
	onPanel.text("Info.SongLabel", function(current: Challenge)
		return ("%s · %s"):format(current.challenger.songTitle, current.challenger.difficulty)
	end)
	onPanel.text("Info.NeedLabel", function(current: Challenge)
		return ("NEED GRADE %s OR BETTER"):format(current.challenger.needGrade)
	end)
	onPanel.text("Info.XpLabel", function(current: Challenge)
		local challenger, snapshot = current.challenger, current.snapshot
		local bar = ("%s / %s XP"):format(Format.commas(snapshot.xp), Format.commas(snapshot.threshold))

		return if challenger.state == "FAILED"
			then ("BEST %s · TRY %d"):format(StageKit.scoreText(challenger.bestScore), challenger.attempts + 1)
			else ("%s · READY"):format(bar)
	end)
	onPanel.text("Info.Target.Value", function(current: Challenge)
		return StageKit.scoreText(current.challenger.target)
	end)
	press(scope, prompt, "Dimmer", function()
		props.OnPrompt(false)
	end)
	press(scope, prompt, "Panel.NotNowButton", function()
		props.OnPrompt(false)
	end)
	press(scope, prompt, "Panel.ChallengeButton", function()
		props.OnPrompt(true)
	end)
end

-- A finished run's XP, line by line, beside the results.
local function bindResults(scope: Scope, results: GuiObject?, xpPanel: GuiObject?, values: Values.Values, props: Props)
	local onPanel = Bind.under(scope, xpPanel, values.Summary)
	local onLines = Bind.under(scope, UiKit.authored(xpPanel, "Lines", "GuiObject"), values.Summary)

	local function paid(summary: Summary): boolean
		return (tonumber(summary.xpGained) or 0) > 0
	end

	local function xpBefore(summary: Summary): number
		return if type(summary.rankBefore) == "table" then tonumber(summary.rankBefore.total) or 0 else 0
	end

	local function bar(read: (summary: Summary, whole: number) -> number)
		return onPanel.from(function(summary: Summary)
			local snapshot = summary.stages

			return UDim2.fromScale(math.clamp(read(summary, math.max(snapshot.threshold or snapshot.xp, 1)), 0, 1), 1)
		end)
	end

	onLines.shows("FinishLine", paid)
	onLines.shows("GradeLine", function(summary: Summary)
		return paid(summary) and summary.xpParts.grade > 0
	end)
	onLines.shows("LowerSetLine", function(summary: Summary)
		return paid(summary) and summary.xpParts.payClass == "LOWER"
	end)
	onLines.shows("NewSongLine", function(summary: Summary)
		return paid(summary) and summary.xpParts.first > 0
	end)
	onLines.shows("FriendLine", function(summary: Summary)
		return paid(summary) and summary.xpParts.friend > 0
	end)
	onLines.shows("DailyLine", function(summary: Summary)
		return paid(summary) and summary.xpParts.doubled == true
	end)
	onLines.text("FinishLine.Value", function(summary: Summary)
		return ("+%d"):format(summary.xpParts.finish)
	end)
	onLines.text("GradeLine.Label", function(summary: Summary)
		return ("GRADE %s"):format(tostring(summary.rank))
	end)
	onLines.text("GradeLine.Value", function(summary: Summary)
		return ("+%d"):format(summary.xpParts.grade)
	end)
	onLines.text("LowerSetLine.Label", function()
		return "OLDER STAGE: 50% XP"
	end)
	onLines.text("LowerSetLine.Value", function(summary: Summary)
		return ("+%d"):format(summary.xpParts.scaled)
	end)
	onLines.text("NewSongLine.Value", function(summary: Summary)
		return ("+%d"):format(summary.xpParts.first)
	end)
	onLines.text("FriendLine.Value", function(summary: Summary)
		return ("+%d"):format(summary.xpParts.friend)
	end)
	onPanel.text("TotalBar.Label", function(summary: Summary)
		return if paid(summary) then "TOTAL" else "NO XP"
	end)
	onPanel.text("TotalBar.Value", function(summary: Summary)
		return if paid(summary) then ("+%d XP"):format(summary.xpGained) else "UNDER 30%"
	end)
	onPanel.text("StageTag", function(summary: Summary)
		return ("STAGE %d"):format(summary.stages.rank)
	end)
	onPanel.text("XpBar.XpLabel", function(summary: Summary)
		return xpLine(summary.stages)
	end)
	onPanel.text("GainLabel", function(summary: Summary)
		return ("%s BEFORE · +%d THIS RUN"):format(Format.commas(xpBefore(summary)), tonumber(summary.xpGained) or 0)
	end)
	local nextName = onPanel.from(function(summary: Summary)
		local challenger = summary.stages.challenger

		return if challenger ~= nil then challenger.name else nil
	end)

	StageKit.portrait(scope, UiKit.authored(xpPanel, "NextStep.Portrait", "ImageLabel"), nextName)
	onPanel.text("NextStep.Label", nextStep)
	onPanel.shows("NextStep", function(summary: Summary)
		return summary.stages.challenger ~= nil or type(summary.challenge) == "table"
	end)
	onPanel.shows("NextGrade", function(summary: Summary)
		return type(summary.nextGoal) == "table"
	end)
	onPanel.text("NextGrade.Label", function(summary: Summary)
		local nextGoal = summary.nextGoal

		return if type(nextGoal) == "table"
			then ("%d MORE PERFECTS FOR %s"):format(nextGoal.perfects, tostring(nextGoal.grade))
			else nil
	end)
	onPanel.shows("ChallengeButton", function(summary: Summary)
		local challenger = summary.stages.challenger

		return challenger ~= nil and challenger.state ~= "PRACTICE" and summary.rankedUp ~= true
	end)
	onPanel.text("ChallengeButton.Label", function(summary: Summary)
		local challenger = summary.stages.challenger

		return if challenger ~= nil
			then ("%s %s"):format(if challenger.state == "FAILED" then "RETRY" else "CHALLENGE", challenger.name)
			else nil
	end)
	Bind.authored(scope, UiKit.authored(xpPanel, "XpBar.Fill", "GuiObject"), "Size", bar(function(summary, whole)
		return xpBefore(summary) / whole
	end))
	Bind.authored(scope, UiKit.authored(xpPanel, "XpBar.GainFill", "GuiObject"), "Size", bar(function(summary, whole)
		return summary.stages.xp / whole
	end))
	hide(scope, results, { "XpPanel.HubButton" })
	press(scope, xpPanel, "ChallengeButton", props.OnResultsChallenge)
end

-- Binds the rest of the Stages layer: the song browser with XP chips, the stages roadmap, the
-- challenge prompt and the results XP panel.
function FusionTemplate.Window(scope: Scope, gui: ScreenGui?, values: Values.Values, props: Props): Nodes
	local songs = UiKit.authored(gui, "SongSelect", "GuiObject")
	local roadmap = UiKit.authored(gui, "Roadmap", "GuiObject")
	local prompt = UiKit.authored(gui, "ChallengePrompt", "GuiObject")
	local results = UiKit.authored(gui, "Results", "GuiObject")
	local xpPanel = UiKit.authored(results, "XpPanel", "GuiObject")
	local templates = bindSongs(scope, songs, values, props)

	bindRoadmap(scope, roadmap, values, props)
	bindPrompt(scope, prompt, values, props)
	bindResults(scope, results, xpPanel, values, props)
	hide(scope, gui, { "ZoneGate", "WorldChallenger" })

	return {
		songs = songs,
		roadmap = roadmap,
		prompt = prompt,
		results = results,
		xpPanel = xpPanel,
		list = UiKit.authored(songs, "List", "GuiObject"),
		templates = templates,
	}
end

-- A stage's header in the song browser, saying what its charts pay.
function FusionTemplate.Header(scope: Scope, header: GuiObject, stage: any)
	local title = SECTION_TITLES[stage.state]:format(stage.rank)

	Bind.props(scope, UiKit.authored(header, "Label", "TextLabel"), {
		Text = if stage.state == "locked" then ("%s · %s"):format(title, stage.need) else title,
	})
end

-- One chart in the song browser. attempt is whether playing it is the challenge itself.
function FusionTemplate.Row(
	scope: Scope,
	row: GuiObject,
	chart: any,
	stage: any,
	number: number,
	attempt: boolean,
	onPick: () -> ()
)
	local function text(path: string, value: string)
		Bind.props(scope, UiKit.authored(row, path, "TextLabel"), { Text = value })
	end

	local function shows(path: string, visible: boolean)
		Bind.props(scope, UiKit.authored(row, path, "GuiObject"), { Visible = visible })
	end

	text("Number", ("%02d"):format(number))
	text("TitleLabel", ("%s · %s"):format(chart.songTitle, chart.difficulty))

	if stage.state == "locked" then
		text("LockLabel", stage.need)
	else
		shows("Difficulties", false)
		shows("GradeBox", chart.grade ~= nil)
		shows("NewChip", not chart.finished)
		shows("SolTag", chart.challenger ~= nil)
		text("SolTag.Label", if chart.challenger ~= nil then ("%s'S SONG"):format(chart.challenger) else "")
		local pays = if chart.xp.payClass == "LOWER" then "50% XP" else "FULL XP"

		text("XpChip.Label", if attempt then "CHALLENGE" else pays)

		if chart.grade ~= nil then
			text("GradeBox.Grade", chart.grade)
		end
	end

	if row:IsA("GuiButton") then
		Button.hydrate(scope, row, { OnActivated = onPick, Hover = false })
	end
end

return FusionTemplate
