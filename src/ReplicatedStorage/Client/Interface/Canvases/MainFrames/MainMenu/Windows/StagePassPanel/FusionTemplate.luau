--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local CosmeticsCatalog = require(Shared:WaitForChild("Catalogs"):WaitForChild("CosmeticsCatalog"))
local Values = require(script.Parent.Values)
local Button = require(Client.Interface.Master.Button)
local Bind = require(Client.Interface.Utils.Bind)
local Format = require(Client.Interface.Utils.Format)
local UiKit = require(Client.Interface.Utils.UiKit)

local COIN_ICON = "rbxassetid://90381087302472"
local DIM_TRANSPARENCY = 0.55
local CLAIMED_TRANSPARENCY = 0.35
local MAX_WEEKS = 6
local ROW_NAMES = { free = "FREE", pass = "PASS" }
-- What the preview's button says for a reward that cannot be claimed yet.
local STATE_TEXT = { claimed = "CLAIMED", pass = "NEEDS THE PASS" }
local MONTHS = { "JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC" }
local WEEKDAYS = { "SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT" }

export type WindowProps = {
	OnClaim: () -> (),
	OnUnlock: () -> (),
	OnClose: () -> (),
}

export type Nodes = {
	track: ScrollingFrame?,
	columnTemplate: GuiObject?,
}

type Scope = Fusion.Scope<typeof(Fusion)>

local FusionTemplate = {}

local function rewardLook(reward: any): (string, string)
	if reward.kind == "coins" then
		return COIN_ICON, ("+%s COINS"):format(Format.commas(reward.amount or 0))
	end

	local item = CosmeticsCatalog.getItem(reward.cosmeticId)

	if item == nil then
		return "", "REWARD"
	end

	return item.icon or "", string.upper(item.displayName)
end

local function fromSnapshot(scope: Scope, values: Values.Values, read: (snapshot: any) -> any)
	return scope:Computed(function(use)
		local snapshot = use(values.Snapshot)

		return if snapshot ~= nil then read(snapshot) else nil
	end)
end

-- Binds the Stage Pass window: the season line and its weeks, the tier card and bar, the
-- unlock button and the preview of the picked reward. The columns are built by Columns.
function FusionTemplate.Window(scope: Scope, window: GuiObject?, values: Values.Values, props: WindowProps): Nodes
	local track = UiKit.authored(window, "Track", "ScrollingFrame")
	local columnTemplate = UiKit.authored(track, "ColumnTemplate", "GuiObject")
	local weeks = UiKit.authored(window, "Weeks", "GuiObject")
	local preview = UiKit.authored(window, "Preview", "GuiObject")
	local unlock = UiKit.authored(window, "UnlockButton", "ImageButton")

	local function text(path: string, read: (snapshot: any) -> string)
		Bind.text(scope, UiKit.authored(window, path, "TextLabel"), fromSnapshot(scope, values, read))
	end

	Bind.props(scope, columnTemplate, { Visible = false })
	text("SeasonLabel", function(snapshot)
		local ends = os.date("!*t", snapshot.endsUtc) :: any

		return ("%s · ENDS %s %d %s"):format(snapshot.seasonName, WEEKDAYS[ends.wday], ends.day, MONTHS[ends.month])
	end)
	text("TierCard.TierLabel", function(snapshot)
		return ("TIER %d"):format(snapshot.tier)
	end)
	text("TierCard.OfLabel", function(snapshot)
		return ("OF %d"):format(#snapshot.tiers)
	end)
	text("TierCard.FinalLabel", function(snapshot)
		local last = snapshot.tiers[#snapshot.tiers]
		local _, name = rewardLook(last.pass)

		return ("TIER %d · %s"):format(last.tier, name)
	end)
	text("SummaryLabel", function(snapshot)
		local looks, coins = 0, 0

		for _, entry in snapshot.tiers do
			if entry.pass.kind == "coins" then
				coins += entry.pass.amount or 0
			else
				looks += 1
			end
		end

		return ("PASS ROW: %d LOOKS + %s COINS"):format(looks, Format.commas(coins))
	end)
	text("TierCard.PointsLabel", function(snapshot)
		if snapshot.tier >= #snapshot.tiers then
			return "EVERY TIER REACHED"
		end

		local intoTier = snapshot.points - snapshot.tier * snapshot.pointsPerTier
		local nextTier = math.min(snapshot.tier + 1, #snapshot.tiers)

		return ("%s / %s POINTS TO TIER %d"):format(Format.commas(intoTier), Format.commas(snapshot.pointsPerTier), nextTier)
	end)
	text("TierCard.RuleLabel", function(snapshot)
		return ("+%d points for every finished song."):format(snapshot.pointsPerSong)
	end)
	Bind.authored(scope, UiKit.authored(window, "TierCard.FinalIcon", "ImageLabel"), "Image", fromSnapshot(scope, values, function(snapshot)
		local last = snapshot.tiers[#snapshot.tiers]
		local icon = if last ~= nil then rewardLook(last.pass) else nil

		return icon
	end))
	Bind.authored(scope, UiKit.authored(window, "TierCard.Bar.Fill", "GuiObject"), "Size", fromSnapshot(scope, values, function(snapshot)
		local maxed = snapshot.tier >= #snapshot.tiers
		local intoTier = snapshot.points - snapshot.tier * snapshot.pointsPerTier

		return UDim2.fromScale(if maxed then 1 else math.clamp(intoTier / snapshot.pointsPerTier, 0, 1), 1)
	end))
	Bind.text(scope, UiKit.authored(window, "UnlockButton.Label", "TextLabel"), scope:Computed(function(use)
		local snapshot = use(values.Snapshot)
		local offer = use(values.UnlockText)

		return if snapshot == nil then nil elseif snapshot.passOwned then "PASS UNLOCKED" else offer
	end))
	Button.hydrate(scope, unlock, {
		OnActivated = props.OnUnlock,
		Enabled = scope:Computed(function(use)
			local snapshot = use(values.Snapshot)
			local open = use(values.UnlockOpen)

			return if snapshot == nil then nil else open and not snapshot.passOwned
		end),
	})

	for week = 1, MAX_WEEKS do
		local marker = UiKit.child(weeks, "Week" .. week, "GuiObject")

		Bind.authored(scope, marker, "Visible", fromSnapshot(scope, values, function(snapshot)
			return week <= snapshot.weeks
		end))
		Button.bindLit(scope, marker, fromSnapshot(scope, values, function(snapshot)
			return week == snapshot.week
		end))
	end

	local function fromPicked(read: (entry: any, row: string) -> any)
		return scope:Computed(function(use)
			local entry = use(values.Picked)
			local row = use(values.PickedRow)

			return if entry ~= nil then read(entry, row) else nil
		end)
	end

	local claim = UiKit.authored(preview, "ClaimButton", "GuiButton")

	Bind.authored(scope, UiKit.authored(preview, "Icon", "ImageLabel"), "Image", fromPicked(function(entry, row)
		local icon = rewardLook(entry[row])

		return icon
	end))
	Bind.text(scope, UiKit.authored(preview, "NameLabel", "TextLabel"), fromPicked(function(entry, row)
		local _, name = rewardLook(entry[row])

		return name
	end))
	Bind.text(scope, UiKit.authored(preview, "RowChip.Label", "TextLabel"), fromPicked(function(entry, row)
		return ("%s · TIER %d"):format(ROW_NAMES[row] or "", entry.tier)
	end))
	Bind.text(scope, UiKit.authored(claim, "Label", "TextLabel"), fromPicked(function(entry, row)
		local state = entry[row .. "State"]

		return if state == "ready" then "CLAIM" else STATE_TEXT[state] or ("REACH TIER %d"):format(entry.tier)
	end))
	Button.hydrate(scope, claim, {
		OnActivated = props.OnClaim,
		Lit = fromPicked(function(entry, row)
			return entry[row .. "State"] == "ready"
		end),
	})
	Button.hydrate(scope, UiKit.authored(window, "CloseButton", "GuiButton"), { OnActivated = props.OnClose })

	return { track = track, columnTemplate = columnTemplate }
end

local function card(scope: Scope, button: GuiButton?, entry: any, row: string, values: Values.Values, onPick: () -> ())
	if button == nil then
		return
	end

	local reward, state = entry[row], entry[row .. "State"]
	local icon, name = rewardLook(reward)
	local ready = state == "ready"

	Bind.props(scope, UiKit.authored(button, "Icon", "ImageLabel"), {
		Image = icon,
		ImageTransparency = if state == "claimed" then CLAIMED_TRANSPARENCY elseif ready then 0 else DIM_TRANSPARENCY,
	})
	Bind.props(scope, UiKit.authored(button, "NameLabel", "TextLabel"), { Text = name })
	Bind.props(scope, UiKit.authored(button, "Claim", "GuiObject"), { Visible = ready })
	Bind.props(scope, UiKit.authored(button, "Tick", "GuiObject"), { Visible = state == "claimed" })
	Bind.props(scope, UiKit.authored(button, "Lock", "GuiObject"), { Visible = state == "locked" or state == "pass" })
	Bind.props(scope, UiKit.child(button, "Pick", "GuiObject"), {
		Visible = scope:Computed(function(use)
			return use(values.PickedTier) == entry.tier and use(values.PickedRow) == row
		end),
	})
	Button.hydrate(scope, button, { OnActivated = onPick, Lit = ready })
end

-- A column per tier with its free and pass reward, built into scope so the next snapshot
-- can clean the columns away.
function FusionTemplate.Columns(scope: Scope, nodes: Nodes, snapshot: any, values: Values.Values, onPick: (tier: number, row: string) -> ())
	local track, template = nodes.track, nodes.columnTemplate

	if track == nil or template == nil then
		return
	end

	for _, entry in snapshot.tiers do
		local current = entry.tier == math.max(snapshot.tier, 1)
		local column = scope:Hydrate(template:Clone())({
			Name = "Tier" .. entry.tier,
			LayoutOrder = entry.tier,
			Visible = true,
		}) :: GuiObject

		Bind.props(scope, UiKit.authored(column, "TierNumber", "TextLabel"), {
			Text = if current then ("%d · YOU"):format(entry.tier) else tostring(entry.tier),
		})
		Bind.props(scope, UiKit.authored(column, "CurrentGlow", "GuiObject"), { Visible = current })

		for row, name in { free = "Free", pass = "Pass" } do
			card(scope, UiKit.authored(column, name, "GuiButton"), entry, row, values, function()
				onPick(entry.tier, row)
			end)
		end

		column.Parent = track
	end
end

return FusionTemplate
