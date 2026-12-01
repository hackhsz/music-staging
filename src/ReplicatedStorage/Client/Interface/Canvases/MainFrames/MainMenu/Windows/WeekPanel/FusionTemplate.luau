--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Values = require(script.Parent.Values)
local Button = require(Client.Interface.Master.Button)
local Bind = require(Client.Interface.Utils.Bind)
local UiKit = require(Client.Interface.Utils.UiKit)

local LEAGUE_ROWS = 6
local LADDER_STEPS = 3
local UPCOMING_ROWS = 2
local DAILY_ROWS = 3
local STREAK_DOTS = 7
local TRACK_COLUMNS = 6
-- A lit tab, row or step can need different text; the authored instance says which in these.
local LIT_TEXT = "LitText"
local REST_TEXT = "RestText"

export type Props = {
	Views: { string },
	OnView: (view: string) -> (),
	OnShop: () -> (),
	OnPass: () -> (),
	OnQuests: () -> (),
	OnFollow: () -> (),
	OnSlide: (by: number) -> (),
	OnClose: () -> (),
}

export type Nodes = {
	cards: { [string]: GuiObject },
}

type Scope = Fusion.Scope<typeof(Fusion)>

-- Lights a part and recolours its words when the designer gave it colours for each look.
local function bindLit(scope: Scope, part: GuiObject?, lit: Fusion.Computed<boolean?>)
	if part == nil then
		return
	end

	scope:Observer(lit):onBind(function()
		local isLit = Fusion.peek(lit)

		if isLit == nil then
			return
		end

		Button.setLit(part, isLit)

		local color = part:GetAttribute(if isLit then LIT_TEXT else REST_TEXT)

		if typeof(color) ~= "Color3" then
			return
		end

		for _, child in part:GetChildren() do
			if child:IsA("TextLabel") then
				child.TextColor3 = color
			end
		end
	end)
end

-- Binds the Week window: the view tabs and their cards (Live, League, Pass, Daily, Shop).
return function(scope: Scope, window: GuiObject?, values: Values.Values, props: Props): Nodes
	local cards: { [string]: GuiObject } = {}

	local function from<T>(value: Fusion.UsedAs<T?>, read: (T) -> any)
		return scope:Computed(function(use)
			local current = use(value)

			return if current ~= nil then read(current) else nil
		end)
	end

	local function text<T>(root: Instance?, path: string, value: Fusion.UsedAs<T?>, read: (T) -> string?)
		Bind.text(scope, UiKit.authored(root, path, "TextLabel"), from(value, read))
	end

	local function image<T>(root: Instance?, path: string, value: Fusion.UsedAs<T?>, read: (T) -> string?)
		Bind.authored(scope, UiKit.authored(root, path, "ImageLabel"), "Image", from(value, read))
	end

	local function fill<T>(root: Instance?, path: string, value: Fusion.UsedAs<T?>, read: (T) -> number)
		Bind.authored(scope, UiKit.authored(root, path, "GuiObject"), "Size", from(value, function(current)
			return UDim2.fromScale(math.clamp(read(current), 0, 1), 1)
		end))
	end

	local function shown<T>(part: Instance?, value: Fusion.UsedAs<T?>, read: (T) -> boolean)
		Bind.authored(scope, part, "Visible", from(value, read))
	end

	local function press(root: Instance?, path: string, callback: () -> ())
		Button.hydrate(scope, UiKit.authored(root, path, "GuiButton"), { OnActivated = callback })
	end

	for index, view in props.Views do
		local card = UiKit.authored(window, view, "GuiObject")
		local picked = scope:Computed(function(use)
			return use(values.View) == view
		end)

		if card ~= nil then
			cards[view] = card
		end

		Bind.props(scope, card, { Visible = picked })
		bindLit(scope, UiKit.authored(window, "Views.Tab" .. index, "GuiButton"), picked)
		press(window, "Views.Tab" .. index, function()
			props.OnView(view)
		end)
	end

	press(window, "CloseButton", props.OnClose)
	press(window, "Live.Hero.FollowButton", props.OnFollow)
	press(window, "Pass.PassButton", props.OnPass)
	press(window, "Pass.Track.OpenButton", props.OnPass)
	press(window, "Pass.PrevButton", function()
		props.OnSlide(-1)
	end)
	press(window, "Pass.NextButton", function()
		props.OnSlide(1)
	end)
	press(window, "Daily.QuestsButton", props.OnQuests)
	press(window, "Shop.OpenButton", props.OnShop)
	press(window, "Shop.Hero.OpenButton", props.OnShop)

	local follow = UiKit.authored(window, "Live.Hero.FollowButton", "GuiObject")

	Bind.props(scope, follow, {
		Visible = scope:Computed(function(use)
			return use(values.Following) ~= nil
		end),
	})
	Bind.props(scope, UiKit.authored(follow, "Label", "TextLabel"), {
		Text = scope:Computed(function(use)
			return if use(values.Following) == true then "FOLLOWING" else "FOLLOW EVENT"
		end),
	})
	text(window, "WeekLabel", values.Week, function(week)
		return week
	end)

	local player = UiKit.authored(window, "Live.Player", "GuiObject")

	text(player, "NameLabel", values.Player, function(current)
		return current.name
	end)
	text(player, "RankLabel", values.Player, function(current)
		return current.rank
	end)
	text(player, "CoinLabel", values.Player, function(current)
		return current.coins
	end)
	text(player, "XpLabel", values.Player, function(current)
		return current.xp
	end)
	fill(player, "Bar.Fill", values.Player, function(current)
		return current.fill
	end)
	image(player, "Avatar", values.Avatar, function(avatar)
		return avatar
	end)

	local hero = UiKit.authored(window, "Live.Hero", "GuiObject")
	local sticker = UiKit.authored(hero, "SongArt.NewSticker", "GuiObject")

	for path, key in { TitleLabel = "title", DayLabel = "day", TimeLabel = "time", BlurbLabel = "blurb", ["StatusChip.Label"] = "status" } do
		text(hero, path, values.Hero, function(current)
			return (current :: any)[key]
		end)
	end

	shown(sticker, values.Hero, function(current)
		return current.sticker ~= nil
	end)
	text(sticker, "Label", values.Hero, function(current)
		return current.sticker or ""
	end)

	local upcoming = UiKit.authored(window, "Live.Upcoming", "GuiObject")

	for index = 1, UPCOMING_ROWS do
		local row = UiKit.child(upcoming, "Row" .. index, "GuiObject")
		local entry = from(values.Upcoming, function(rows)
			return rows[index] or false
		end)

		shown(row, values.Upcoming, function(rows)
			return rows[index] ~= nil
		end)
		text(row, "DayLabel", entry, function(current)
			return if current then current.day else nil
		end)
		text(row, "TitleLabel", entry, function(current)
			return if current then current.title else nil
		end)
	end

	local league = UiKit.authored(window, "League", "GuiObject")
	local summary = UiKit.authored(window, "Live.Summary", "GuiObject")

	text(summary, "TierChip.Label", values.League, function(current)
		return string.upper(current.tier)
	end)
	text(summary, "PlaceLabel", values.League, function(current)
		return if current.of ~= "" then current.place .. " " .. current.of else current.place
	end)
	text(summary, "GapLabel", values.League, function(current)
		return current.gap
	end)
	text(league, "TierChip.Label", values.League, function(current)
		return string.upper(current.tier)
	end)

	for path, key in {
		PlaceLabel = "place",
		OfLabel = "of",
		RuleLabel = "rule",
		GapLabel = "gap",
		ResetLabel = "resets",
		["EndsChip.Label"] = "ends",
		BestLabel = "best",
		["Payouts.Up.Label"] = "payUp",
		["Payouts.Stay.Label"] = "payStay",
		["Payouts.Down.Label"] = "payDown",
	} do
		text(league, path, values.League, function(current)
			return (current :: any)[key]
		end)
	end

	for index = 1, LADDER_STEPS do
		local step = UiKit.authored(league, "Ladder.Step" .. index, "GuiObject")

		shown(step, values.League, function(current)
			return current.ladder[index] ~= nil
		end)
		text(step, "Label", values.League, function(current)
			return string.upper(current.ladder[index] or "")
		end)
		bindLit(scope, step, from(values.League, function()
			return index == 1
		end))
	end

	local first = UiKit.authored(league, "Row1", "GuiObject")
	local second = UiKit.authored(league, "Row2", "GuiObject")
	local line = UiKit.authored(league, "PromotionLine", "GuiObject")

	shown(line, values.League, function(current)
		return current.lineAfter ~= nil and current.lineAfter < #current.rows
	end)

	if line ~= nil and first ~= nil and second ~= nil then
		local x = line.Position.X.Scale
		local step = second.Position.Y.Scale - first.Position.Y.Scale

		Bind.authored(scope, line, "Position", from(values.League, function(current)
			local after = current.lineAfter

			return if after ~= nil
				then UDim2.fromScale(x, first.Position.Y.Scale + step * after - (step - first.Size.Y.Scale) / 2)
				else nil
		end))
	end

	for index = 1, LEAGUE_ROWS do
		local row = UiKit.authored(league, "Row" .. index, "GuiObject")
		local entry = from(values.League, function(current)
			return current.rows[index] or false
		end)

		local function fromEntry(read: (Values.LeagueRow) -> any)
			return scope:Computed(function(use)
				local current = use(entry)

				return if current then read(current) else nil
			end)
		end

		shown(row, values.League, function(current)
			return current.rows[index] ~= nil
		end)
		Bind.text(scope, UiKit.authored(row, "RankLabel", "TextLabel"), fromEntry(function(current)
			return tostring(current.rank)
		end))
		Bind.text(scope, UiKit.authored(row, "NameLabel", "TextLabel"), fromEntry(function(current)
			return string.upper(current.name)
		end))
		Bind.text(scope, UiKit.authored(row, "ValueLabel", "TextLabel"), fromEntry(function(current)
			return tostring(current.value)
		end))
		bindLit(scope, row, fromEntry(function(current)
			return current.you
		end))
	end

	local pass = UiKit.authored(window, "Pass", "GuiObject")
	local track = UiKit.authored(pass, "Track", "GuiObject")

	for path, key in { Header = "header", TierLabel = "tier", PointsLabel = "points", NoteLabel = "note", ["PassButton.Label"] = "button" } do
		text(pass, path, values.Pass, function(current)
			return (current :: any)[key]
		end)
	end

	fill(pass, "Bar.Fill", values.Pass, function(current)
		return current.fill
	end)

	for column = 1, TRACK_COLUMNS do
		local slot = UiKit.authored(track, "Col" .. column, "GuiObject")
		local tier = scope:Computed(function(use)
			return use(values.TrackStart) + column - 1
		end)
		local entry = scope:Computed(function(use)
			local current = use(values.Pass)

			return if current ~= nil then { pass = current, tier = use(tier), entry = current.tiers[use(tier)] or false } else nil
		end)

		local function fromEntry(read: (any) -> any)
			return scope:Computed(function(use)
				local current = use(entry)

				return if current ~= nil and current.entry then read(current) else nil
			end)
		end

		shown(slot, entry, function(current)
			return current.entry ~= false
		end)
		Bind.text(scope, UiKit.authored(slot, "NumberLabel", "TextLabel"), fromEntry(function(current)
			return if current.tier == current.pass.current then ("%d · YOU"):format(current.tier) else tostring(current.tier)
		end))
		bindLit(scope, slot, fromEntry(function(current)
			return current.tier == current.pass.current
		end))

		for _, row in { "Free", "Pass" } do
			local cell = UiKit.authored(slot, row, "GuiObject")
			local key = string.lower(row)

			local function fromCell(read: (Values.PassCell) -> any)
				return fromEntry(function(current)
					local reward = current.entry[key]

					return if reward ~= nil then read(reward) else nil
				end)
			end

			Bind.authored(scope, cell, "Visible", fromEntry(function(current)
				return current.entry[key] ~= nil
			end))
			Bind.text(scope, UiKit.authored(cell, "NameLabel", "TextLabel"), fromCell(function(reward)
				return reward.name
			end))
			Bind.authored(scope, UiKit.authored(cell, "Icon", "ImageLabel"), "Image", fromCell(function(reward)
				return reward.icon
			end))

			for mark, state in { Check = "claimed", Claim = "ready", Lock = "pass" } do
				Bind.authored(scope, UiKit.authored(cell, mark, "GuiObject"), "Visible", fromCell(function(reward)
					return reward.state == state
				end))
			end
		end
	end

	local daily = UiKit.authored(window, "Daily", "GuiObject")
	local strip = UiKit.authored(window, "Live.Streak", "GuiObject")

	for _, root in { strip, daily } do
		text(root, "Bonus.ValueLabel", values.Daily, function(current)
			return current.bonus
		end)
		text(root, "Streak.ValueLabel", values.Daily, function(current)
			return current.streak
		end)
	end

	text(daily, "DoneLabel", values.Daily, function(current)
		return current.done
	end)
	text(daily, "ResetChip.Label", values.Reset, function(reset)
		return reset
	end)

	for index = 1, STREAK_DOTS do
		bindLit(scope, UiKit.authored(daily, "Streak.Dot" .. index, "GuiObject"), from(values.Daily, function(current)
			return index <= current.lit
		end))
	end

	for index = 1, DAILY_ROWS do
		local row = UiKit.authored(daily, "Row" .. index, "GuiObject")

		local function fromRow(read: (Values.DailyRow) -> any)
			return from(values.Daily, function(current)
				local entry = current.rows[index]

				return if entry ~= nil then read(entry) else nil
			end)
		end

		shown(row, values.Daily, function(current)
			return current.rows[index] ~= nil
		end)
		Bind.text(scope, UiKit.authored(row, "NameLabel", "TextLabel"), fromRow(function(entry)
			return string.upper(entry.name)
		end))
		Bind.text(scope, UiKit.authored(row, "ProgressLabel", "TextLabel"), fromRow(function(entry)
			return entry.progress
		end))
		Bind.text(scope, UiKit.authored(row, "RewardLabel", "TextLabel"), fromRow(function(entry)
			return entry.reward
		end))
		Bind.authored(scope, UiKit.authored(row, "Bar.Fill", "GuiObject"), "Size", fromRow(function(entry)
			return UDim2.fromScale(math.clamp(entry.fill, 0, 1), 1)
		end))
		Bind.authored(scope, UiKit.authored(row, "DoneMark", "GuiObject"), "Visible", fromRow(function(entry)
			return entry.done
		end))
	end

	local shop = UiKit.authored(window, "Shop", "GuiObject")
	local shopHero = UiKit.authored(shop, "Hero", "GuiObject")

	text(shopHero, "TitleLabel", values.Shop, function(current)
		return current.title
	end)
	text(shopHero, "CollectedLabel", values.Shop, function(current)
		return current.collected
	end)
	fill(shopHero, "Bar.Fill", values.Shop, function(current)
		return current.fill
	end)

	local index = 1

	while UiKit.child(shopHero, "Step" .. index, "GuiObject") ~= nil do
		local slot = UiKit.child(shopHero, "Step" .. index, "GuiObject")
		local stepIndex = index

		local function fromStep(read: (Values.ShopStep) -> any)
			return from(values.Shop, function(current)
				local step = current.steps[stepIndex]

				return if step ~= nil then read(step) else nil
			end)
		end

		Bind.authored(scope, UiKit.authored(slot, "Icon", "ImageLabel"), "Image", fromStep(function(step)
			return step.icon
		end))
		Bind.text(scope, UiKit.authored(slot, "PriceLabel", "TextLabel"), fromStep(function(step)
			return step.price
		end))
		Bind.authored(scope, UiKit.authored(slot, "Check", "GuiObject"), "Visible", fromStep(function(step)
			return step.state == "claimed"
		end))
		Bind.authored(scope, UiKit.authored(slot, "NextTag", "GuiObject"), "Visible", fromStep(function(step)
			return step.state == "next"
		end))
		bindLit(scope, slot, fromStep(function(step)
			return step.state == "next"
		end))
		index += 1
	end

	index = 1

	while UiKit.child(shop, "Card" .. index, "GuiObject") ~= nil do
		local slot = UiKit.child(shop, "Card" .. index, "GuiObject")
		local cardIndex = index

		local function fromCard(read: (Values.ShopCard) -> any)
			return from(values.Shop, function(current)
				local card = current.cards[cardIndex]

				return if card ~= nil then read(card) else nil
			end)
		end

		shown(slot, values.Shop, function(current)
			return current.cards[cardIndex] ~= nil
		end)
		Bind.authored(scope, UiKit.authored(slot, "Icon", "ImageLabel"), "Image", fromCard(function(card)
			return card.icon
		end))
		Bind.text(scope, UiKit.authored(slot, "NameLabel", "TextLabel"), fromCard(function(card)
			return card.name
		end))
		Bind.text(scope, UiKit.authored(slot, "BlurbLabel", "TextLabel"), fromCard(function(card)
			return card.blurb
		end))
		Bind.text(scope, UiKit.authored(slot, "Price.Label", "TextLabel"), fromCard(function(card)
			return card.price
		end))
		Bind.authored(scope, UiKit.authored(slot, "Sticker", "GuiObject"), "Visible", fromCard(function(card)
			return card.sticker ~= nil
		end))
		Bind.text(scope, UiKit.authored(slot, "Sticker.Label", "TextLabel"), fromCard(function(card)
			return card.sticker or ""
		end))
		index += 1
	end

	return { cards = cards }
end
