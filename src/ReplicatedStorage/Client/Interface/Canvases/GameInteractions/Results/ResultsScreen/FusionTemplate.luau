--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Values = require(script.Parent.Values)
local Button = require(Client.Interface.Master.Button)
local Bind = require(Client.Interface.Utils.Bind)
local Format = require(Client.Interface.Utils.Format)
local UiKit = require(Client.Interface.Utils.UiKit)

local ROOT_NAME = "Result"
local SCORE_PANEL = "ResultPanel.ResultpanelPanel."
local NO_XP_TEXT = "FINISH WITH 30% OR MORE FOR XP"

type Scope = Fusion.Scope<typeof(Fusion)>
type Summary = Values.Summary

export type Props = {
	OnBack: () -> (),
	OnReplay: () -> (),
	OnNext: () -> (),
	-- The pointer came onto or left Next, whose idle pulse drives the same Pop scale.
	OnNextHover: (hovered: boolean) -> (),
}

export type Nodes = {
	root: GuiObject?,
	slash: GuiObject?,
	banner: GuiObject?,
	scoreLabel: TextLabel?,
	rankTag: TextLabel?,
	rankBadge: GuiObject?,
	counts: GuiObject?,
	comboPanel: GuiObject?,
	accuracyPanel: GuiObject?,
	gainPanel: GuiObject?,
	xpFrame: GuiObject?,
	levelMask: UIGradient?,
	nextButton: GuiButton?,
	-- Back, Retry and Next, in the order they rise.
	buttons: { GuiButton },
	-- What lets go of each button's hover, for a screen that closes under a touch.
	releases: { () -> () },
}

-- Found by name; a missing piece is skipped rather than breaking the screen.
local function find(root: Instance?, path: string, className: string): any
	local node: Instance? = root

	for _, name in string.split(path, ".") do
		node = if node ~= nil then node:FindFirstChild(name) else nil
	end

	return if node ~= nil and node:IsA(className) then node else nil
end

local function accuracyOf(summary: Summary): number
	return math.floor((summary.accuracy or 0) * 1000 + 0.5) / 10
end

local function rankOf(summary: Summary): string
	return tostring(summary.rank or "?")
end

local function xpBreakdownText(summary: Summary): string
	local parts = summary.xpParts

	if parts == nil or parts.finish == 0 then
		return NO_XP_TEXT
	end

	local text = ("BASE %d"):format(parts.finish)

	if parts.grade > 0 then
		text ..= ("  %s +%d"):format(rankOf(summary), parts.grade)
	end

	if parts.payClass == "LOWER" then
		text ..= ("  OLDER STAGE 50%% = %d"):format(parts.scaled or 0)
	end

	if parts.first > 0 then
		text ..= ("  FIRST +%d"):format(parts.first)
	end

	if parts.friend > 0 then
		text ..= ("  FRIEND +%d"):format(parts.friend)
	end

	return if parts.doubled then text .. "  X2 TODAY" else text
end

local function goalText(summary: Summary): string
	local goal = summary.nextGoal

	if goal ~= nil then
		local article = if goal.grade == "A" or goal.grade == "S" then "AN" else "A"
		local plural = if goal.perfects == 1 then "" else "S"

		return ("%d MORE PERFECT%s FOR %s %s"):format(goal.perfects, plural, article, goal.grade)
	end

	local after = summary.rankAfter

	if after == nil or after.maxed == true then
		return ""
	end

	local challenger = if after.rankUp ~= nil then tostring(after.rankUp.challenger) else tostring(after.nextName)
	local challenge = summary.challenge

	if challenge ~= nil and challenge.beaten ~= true then
		local score, target = tonumber(challenge.score) or 0, tonumber(challenge.target) or 0

		return ("BEST %.2f / %.2f - RETRY %s"):format(score, target, challenger)
	end

	if after.ready == true then
		return ("CHALLENGE %s READY"):format(challenger)
	end

	return ("%d XP TO %s"):format((after.need or 0) - (after.into or 0), challenger)
end

-- Binds the run's results in the Derail layer: score, rank, grade counts, XP and the ways on.
local function FusionTemplate(scope: Scope, screen: ScreenGui?, values: Values.Values, props: Props): Nodes
	local root = UiKit.authored(screen, ROOT_NAME, "GuiObject")
	local back = find(root, "HubButton", "GuiButton")
	local replay = find(root, "RetryButton", "GuiButton")
	local nextButton = find(root, "NextSongButton", "GuiButton")
	local buttons: { GuiButton } = {}
	local releases: { () -> () } = {}

	local function fromSummary(read: (summary: Summary) -> any)
		return scope:Computed(function(use)
			local summary = use(values.Summary)

			return if summary ~= nil then read(summary) else nil
		end)
	end

	local function text(path: string, read: (summary: Summary) -> string)
		Bind.text(scope, find(root, path, "TextLabel"), fromSummary(read))
	end

	Bind.props(scope, root, { Visible = values.OnScreen })
	-- The old game's crates are not part of this one.
	Bind.props(scope, find(root, "ResultCrateButton", "GuiObject"), { Visible = false })
	text("ResultPanel.FullGrovePanel.FullGroveLabel", function(summary)
		return if summary.cleared == false
			then "STAGE FAILED"
			elseif (summary.misses or 0) == 0 then "FULL GROOVE"
			else "STAGE CLEAR"
	end)
	text(SCORE_PANEL .. "SLabel", rankOf)
	text("ResultPanel2.SFrame.SLabel", rankOf)
	text(SCORE_PANEL .. "AssistedRunLabel", function(summary)
		local assisted = (summary.abilitiesUsed or 0) > 0

		return ("%s%.1f%% ACCURACY"):format(if assisted then "ASSISTED RUN  " else "", accuracyOf(summary))
	end)
	text("PerfectPanel.PerfectLabel", function(summary)
		return ("PERFECT %d"):format(summary.perfects or 0)
	end)
	text("PerfectPanel.GoodLabel", function(summary)
		return ("GOOD %d"):format((summary.greats or 0) + (summary.goods or 0) + (summary.bads or 0))
	end)
	text("PerfectPanel.MissLabel", function(summary)
		return ("MISS %d"):format(summary.misses or 0)
	end)
	text("ResultPanel3.StatLabel", function(summary)
		return tostring(summary.maxCombo or 0)
	end)
	text("ResultPanel4.StatLabel", function(summary)
		return ("%.1f%%"):format(accuracyOf(summary))
	end)
	text("XpFrame.XpLabel", function(summary)
		return ("+%d XP"):format(tonumber(summary.xpGained) or 0)
	end)
	text("XpFrame.BaseRankSLabel", xpBreakdownText)
	Bind.text(scope, find(root, "XpFrame.XpframePanel.LvPanel.LvLabel", "TextLabel"), values.LevelName)
	Bind.authored(scope, find(root, "GainPanel.NewBest", "GuiObject"), "Visible", fromSummary(function(summary)
		return summary.newBest == true
	end))
	text("GainPanel.NewBest.NewBestLabel", function(summary)
		local previous = tonumber(summary.previousBest)

		return if previous ~= nil then ("NEW BEST  WAS %s"):format(Format.commas(previous)) else "NEW BEST"
	end)
	Bind.authored(scope, find(root, "GainPanel.Coins", "GuiObject"), "Visible", fromSummary(function(summary)
		return (tonumber(summary.coinsGained) or 0) > 0
	end))
	text("GainPanel.Coins.CoinsLabel", function(summary)
		return ("+%s"):format(Format.commas(tonumber(summary.coinsGained) or 0))
	end)
	text("GainPanel.GoalLabel", goalText)
	Bind.props(scope, back, { Visible = values.BackBound })
	Bind.text(scope, find(root, "HubButton.HubLabel", "TextLabel"), values.BackLabel)

	local function hydrate(button: GuiButton?, onActivated: () -> (), onHover: ((hovered: boolean) -> ())?)
		if button == nil then
			return
		end

		local release = Button.hydrate(scope, button, { OnActivated = onActivated, OnHover = onHover })

		table.insert(buttons, button)

		if release ~= nil then
			table.insert(releases, release)
		end
	end

	hydrate(back, props.OnBack)
	hydrate(replay, props.OnReplay)
	hydrate(nextButton, props.OnNext, props.OnNextHover)

	return {
		root = root,
		slash = find(root, "ResultPanel", "GuiObject"),
		banner = find(root, "ResultPanel.FullGrovePanel", "GuiObject"),
		scoreLabel = find(root, SCORE_PANEL .. "ResultpanelpanelLabel", "TextLabel"),
		rankTag = find(root, SCORE_PANEL .. "SLabel", "TextLabel"),
		rankBadge = find(root, "ResultPanel2", "GuiObject"),
		counts = find(root, "PerfectPanel", "GuiObject"),
		comboPanel = find(root, "ResultPanel3", "GuiObject"),
		accuracyPanel = find(root, "ResultPanel4", "GuiObject"),
		gainPanel = find(root, "GainPanel", "GuiObject"),
		xpFrame = find(root, "XpFrame", "GuiObject"),
		levelMask = find(root, "XpFrame.XpframePanel.LvPanel.UIGradient", "UIGradient"),
		nextButton = nextButton,
		buttons = buttons,
		releases = releases,
	}
end

return FusionTemplate
