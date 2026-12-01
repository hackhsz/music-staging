--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Values = require(script.Parent.Values)
local Button = require(Client.Interface.Master.Button)
local Bind = require(Client.Interface.Utils.Bind)
local Format = require(Client.Interface.Utils.Format)
local MenuAmbience = require(Client.Interface.Utils.MenuAmbience)
local StageKit = require(Client.Interface.Canvases.MainFrames.Stages.StageKit)
local UiKit = require(Client.Interface.Utils.UiKit)

local STAGE_MODE = Values.StageMode
local FREE_MODE = Values.FreeMode
local MODE_NAMES = { [STAGE_MODE] = "STAGE CHALLENGE", [FREE_MODE] = "FREE PLAY" }
local MODE_ICONS = { [STAGE_MODE] = "Stage_IconStages", [FREE_MODE] = "Stage_IconNote" }
local MODE_TILES: { [string]: string } = { StageChallengeTile = STAGE_MODE, FreePlayTile = FREE_MODE }
local FREE_PLAY_LINE = "ANY OPEN SONG"
local LOWER_SET_LINE = "OLDER STAGES PAY 50% XP"

type Scope = Fusion.Scope<typeof(Fusion)>
type Snapshot = Values.Snapshot
type PipStyle = { background: Color3, transparency: number, text: Color3, stroke: boolean }
type TileStyle = { image: UiKit.ImageState?, title: Color3, line: Color3, line2: Color3 }
-- A pip's look: whether its stage exists, and if so the designer's look for its state and its text.
type PipLook = { shown: boolean, style: PipStyle?, text: string? }
-- The challenger, with the snapshot it came in.
type Challenge = { challenger: any, snapshot: Snapshot }
-- The picked chart's row, with the snapshot it came in.
type Picked = { row: any, snapshot: Snapshot }

export type Props = {
	OnModeList: (open: boolean) -> (),
	OnPickMode: (modeId: string) -> (),
	-- The PLAY menu's own PLAY, which starts the picked mode.
	OnStart: () -> (),
	OnCloseSetlist: () -> (),
	OnNoticeClosed: () -> (),
	OnRoadmap: () -> (),
	OnAllSongs: () -> (),
	-- The board's PLAY, for the picked chart.
	OnPlayPicked: () -> (),
	OnPickChallenger: () -> (),
	OnStageUpTap: () -> (),
	OnStageUpSetlist: () -> (),
	OnStageUpPlay: () -> (),
}

export type Nodes = {
	lobby: GuiObject?,
	modeList: GuiObject?,
	setlist: GuiObject?,
	stageUp: GuiObject?,
	-- The PLAY menu's panel and dimmer, which its open motion moves.
	panel: GuiObject?,
	dimmer: GuiObject?,
	list: GuiObject?,
	rowTemplate: GuiObject?,
	selectedTemplate: GuiObject?,
	cardTemplate: GuiObject?,
	-- The lobby's PLAY, whose vinyl turns and card slides out under the pointer.
	playButton: GuiButton?,
	stageUpTitle: GuiObject?,
}

local FusionTemplate = {}

local function chartLine(row: any): string
	return ("%s %s"):format(tostring(row.songTitle), tostring(row.difficulty))
end

local function xpLine(snapshot: Snapshot): string
	return if snapshot.threshold ~= nil
		then ("%s / %s XP"):format(Format.commas(snapshot.xp), Format.commas(snapshot.threshold))
		else ("%s XP"):format(Format.commas(snapshot.xp))
end

local function progressLine(snapshot: Snapshot): string
	local challenger = snapshot.challenger

	if challenger == nil then
		return ("%s XP"):format(Format.commas(snapshot.xp))
	end

	local bar = ("%s / %s XP"):format(Format.commas(snapshot.xp), Format.commas(snapshot.threshold))

	return if challenger.state == "PRACTICE"
		then ("%s · %s XP TO %s"):format(bar, Format.commas(snapshot.toChallenge), challenger.name)
		else ("%s · %s READY"):format(bar, challenger.name)
end

local function previewLine(xp: any): string
	local text = ("XP AT GRADE %s: %d + %d"):format(xp.grade, xp.finish, xp.bonus)

	if xp.payClass == "LOWER" then
		text = ("XP AT GRADE %s: (%d + %d) × 50%%"):format(xp.grade, xp.finish, xp.bonus)
	end

	if xp.first > 0 then
		text ..= (" + NEW %d"):format(xp.first)
	end

	return ("%s = %d"):format(text, xp.total)
end

local function pipStyle(pip: GuiObject?): PipStyle?
	local label = UiKit.authored(pip, "Label", "TextLabel")

	if pip == nil or label == nil then
		return nil
	end

	local stroke = pip:FindFirstChildOfClass("UIStroke")

	return {
		background = pip.BackgroundColor3,
		transparency = pip.BackgroundTransparency,
		text = label.TextColor3,
		stroke = stroke ~= nil and stroke.Enabled,
	}
end

local function tileStyle(tile: GuiObject?): TileStyle?
	local title = UiKit.authored(tile, "TitleLabel", "TextLabel")
	local line = UiKit.authored(tile, "LineLabel", "TextLabel")
	local line2 = UiKit.authored(tile, "Line2Label", "TextLabel")

	if tile == nil or title == nil or line == nil or line2 == nil then
		return nil
	end

	return {
		image = if tile:IsA("ImageButton") then UiKit.imageState(tile) else nil,
		title = title.TextColor3,
		line = line.TextColor3,
		line2 = line2.TextColor3,
	}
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

-- The lobby's mode tile and PLAY.
local function bindLobby(scope: Scope, lobby: GuiObject?, values: Values.Values, props: Props)
	local tile = UiKit.authored(lobby, "ModeTile", "GuiObject")
	local icon = UiKit.authored(tile, "Icon", "ImageLabel")
	local onTile = Bind.under(scope, tile, values.Snapshot)
	local sprite = onTile.from(function(snapshot: Snapshot)
		return MODE_ICONS[snapshot.playMode] or MODE_ICONS[STAGE_MODE]
	end)

	if icon ~= nil then
		scope:Observer(sprite):onBind(function()
			local current = Fusion.peek(sprite)

			if current ~= nil then
				UiKit.setImage(icon, current)
			end
		end)
	end

	onTile.text("ModeLabel", function(snapshot: Snapshot)
		return MODE_NAMES[snapshot.playMode] or MODE_NAMES[STAGE_MODE]
	end)
	onTile.text("Line1", function(snapshot: Snapshot)
		return if snapshot.playMode == STAGE_MODE
			then ("STAGE %d · %d / %d CLEARED"):format(snapshot.rank, snapshot.cleared, #snapshot.rows)
			else FREE_PLAY_LINE
	end)
	onTile.text("Line2", function(snapshot: Snapshot)
		local challenger = snapshot.challenger
		local nextRow = Values.rowOf(snapshot, snapshot.nextChart)

		return if snapshot.playMode ~= STAGE_MODE
			then LOWER_SET_LINE
			elseif challenger ~= nil and challenger.state ~= "PRACTICE"
				then ("CHALLENGE %s · GRADE %s"):format(challenger.name, challenger.needGrade)
			elseif nextRow ~= nil then ("NEXT: %s"):format(chartLine(nextRow))
			else ""
	end)
	Bind.under(scope, lobby, values.Snapshot).text("PlayButton.Label", function(snapshot: Snapshot)
		local challenger = snapshot.challenger
		local challenging = snapshot.playMode == STAGE_MODE and challenger ~= nil and challenger.state ~= "PRACTICE"

		return if challenging then "CHALLENGE" else "PLAY"
	end)
	hide(scope, lobby, { "LeagueTile", "StageBadge", "StageCard", "StagesNotice", "DailyChip" })
	-- PLAY opens the mode list; picking a mode there starts it.
	press(scope, lobby, "ModeTile", function()
		props.OnModeList(true)
	end)
	press(scope, lobby, "PlayButton", function()
		props.OnModeList(true)
	end)
end

-- The PLAY menu: a cover per mode, the picked one in the designer's picked look, and its own PLAY.
local function bindModeList(scope: Scope, modeList: GuiObject?, values: Values.Values, props: Props)
	local tiles = UiKit.authored(modeList, "Panel.Tiles", "GuiObject")
	local styles: { [boolean]: TileStyle? } = {
		[true] = tileStyle(UiKit.authored(tiles, "StageChallengeTile", "GuiObject")),
		[false] = tileStyle(UiKit.authored(tiles, "FreePlayTile", "GuiObject")),
	}
	local onTiles = Bind.under(scope, tiles, values.Snapshot)

	onTiles.text("StageChallengeTile.LineLabel", function(snapshot: Snapshot)
		local challenger = snapshot.challenger
		local line = ("STAGE %d SETLIST · %d / %d"):format(snapshot.rank, snapshot.cleared, #snapshot.rows)

		if challenger ~= nil then
			line ..= if challenger.state == "PRACTICE"
				then (" · %s XP TO %s"):format(Format.commas(snapshot.toChallenge), challenger.name)
				else (" · CHALLENGE %s"):format(challenger.name)
		end

		return line
	end)
	onTiles.shows("StageChallengeTile.NewChip", function(snapshot: Snapshot)
		local challenger = snapshot.challenger

		return snapshot.cleared < #snapshot.rows or (challenger ~= nil and not challenger.finished)
	end)

	for tileName, modeId in MODE_TILES do
		local tile = UiKit.authored(tiles, tileName, "GuiObject")

		if tile == nil then
			continue
		end

		local picked = scope:Computed(function(use): boolean?
			return if use(values.Snapshot) ~= nil then use(values.Mode) == modeId else nil
		end)
		local look = Bind.under(scope, tile, scope:Computed(function(use): TileStyle?
			local isPicked = use(picked)

			return if isPicked ~= nil then styles[isPicked] else nil
		end))
		local image = look.from(function(style: TileStyle)
			return style.image
		end)

		scope:Observer(image):onBind(function()
			local current = Fusion.peek(image)

			if current ~= nil then
				UiKit.setImage(tile, current)
			end
		end)

		for labelName, key in { TitleLabel = "title", LineLabel = "line", Line2Label = "line2" } do
			local color = look.from(function(style: TileStyle)
				return (style :: any)[key]
			end)

			Bind.authored(scope, UiKit.authored(tile, labelName, "TextLabel"), "TextColor3", color)
		end

		Bind.authored(scope, UiKit.authored(tile, "SelectedTag", "GuiObject"), "Visible", picked)
		press(scope, tiles, tileName, function()
			props.OnPickMode(modeId)
		end)
	end

	hide(scope, tiles, { "WeeklyLeagueTile" })
	press(scope, modeList, "Dimmer", function()
		props.OnModeList(false)
	end)
	press(scope, modeList, "Panel.BackButton", function()
		props.OnModeList(false)
	end)
	press(scope, modeList, "Panel.PlayStart", props.OnStart)

	local backdrop = UiKit.authored(modeList, "Panel.Skin", "GuiObject")

	if backdrop ~= nil then
		MenuAmbience.attach(backdrop)
	end
end

-- The board's stage pips, each taking the designer's done, current or locked look.
local function bindPips(scope: Scope, pips: GuiObject?, values: Values.Values)
	if pips == nil then
		return
	end

	local styles: { [string]: PipStyle? } = {
		done = pipStyle(UiKit.authored(pips, "Pip1", "GuiObject")),
		current = pipStyle(UiKit.authored(pips, "Pip3", "GuiObject")),
		locked = pipStyle(UiKit.authored(pips, "Pip4", "GuiObject")),
	}

	for _, pip in pips:GetChildren() do
		local index = tonumber(string.match(pip.Name, "^Pip(%d+)$"))

		if index == nil or not pip:IsA("GuiObject") then
			continue
		end

		local look = scope:Computed(function(use): PipLook?
			local snapshot = use(values.Snapshot)
			local entry = if snapshot ~= nil then snapshot.ranks[index] else nil

			if snapshot == nil then
				return nil
			elseif entry == nil then
				return { shown = false }
			end

			local rank = snapshot.rank
			local state = if index < rank then "done" elseif index == rank then "current" else "locked"
			local text = if state == "done"
				then ("%d ✓"):format(index)
				elseif state == "current" then tostring(index)
				else ("%d · %s"):format(index, Format.commas(entry.xp))

			return { shown = true, style = styles[state], text = text }
		end)
		local onStyle = Bind.under(scope, pip, scope:Computed(function(use): PipLook?
			local current = use(look)

			return if current ~= nil and current.shown and current.style ~= nil then current else nil
		end))

		local function styled(read: (style: PipStyle) -> any): Fusion.Computed<any>
			return onStyle.from(function(current: PipLook)
				return read(current.style :: PipStyle)
			end)
		end

		Bind.authored(scope, pip, "Visible", Bind.under(scope, pip, look).from(function(current: PipLook)
			return current.shown
		end))
		Bind.authored(scope, pip, "BackgroundColor3", styled(function(style)
			return style.background
		end))
		Bind.authored(scope, pip, "BackgroundTransparency", styled(function(style)
			return style.transparency
		end))
		Bind.authored(scope, UiKit.authored(pip, "Label", "TextLabel"), "TextColor3", styled(function(style)
			return style.text
		end))
		onStyle.text("Label", function(current: PipLook)
			return current.text
		end)
		onStyle.shows("Sub", function()
			return false
		end)
		Bind.authored(scope, pip:FindFirstChildOfClass("UIStroke"), "Enabled", styled(function(style)
			return style.stroke
		end))
	end
end

-- The challenger's own row at the bottom of the board's list.
local function bindChallengerRow(scope: Scope, gui: GuiObject?, values: Values.Values, props: Props)
	if gui == nil then
		return
	end

	local challenge = challengeOf(scope, values)
	local onRow = Bind.under(scope, gui, challenge)

	Bind.props(scope, gui, {
		Visible = scope:Computed(function(use)
			return use(challenge) ~= nil
		end),
	})
	Bind.authored(scope, gui, "LayoutOrder", Bind.under(scope, gui, values.Snapshot).from(function(snapshot: Snapshot)
		return #snapshot.rows + 1
	end))
	onRow.text("Number", function(current: Challenge)
		return ("%02d"):format(#current.snapshot.rows + 1)
	end)
	StageKit.portrait(scope, UiKit.authored(gui, "Portrait", "ImageLabel"), onRow.from(function(current: Challenge)
		return current.challenger.name
	end))
	onRow.text("NameLabel", function(current: Challenge)
		return ("%s'S SONG"):format(current.challenger.name)
	end)
	onRow.text("ChartLabel", function(current: Challenge)
		return ("%s · %s"):format(current.challenger.songTitle, current.challenger.difficulty)
	end)
	onRow.text("StateTag.Label", function(current: Challenge)
		local challenger = current.challenger

		if challenger.state == "PRACTICE" then
			return ("PRACTISE · %s XP TO CHALLENGE"):format(Format.commas(current.snapshot.toChallenge))
		elseif challenger.state == "OPEN" then
			return ("CHALLENGE · GRADE %s"):format(challenger.needGrade)
		end

		local best, target = StageKit.scoreText(challenger.bestScore), StageKit.scoreText(challenger.target)

		return ("BEST %s / %s · RETRY"):format(best, target)
	end)
	local marked = scope:Computed(function(use): boolean?
		local current = use(challenge)

		return if current ~= nil then current.challenger.chartId == use(values.Selected) else nil
	end)

	Bind.authored(scope, UiKit.authored(gui, "SelectedMark", "GuiObject"), "Visible", marked)

	if gui:IsA("GuiButton") then
		Button.hydrate(scope, gui, { OnActivated = props.OnPickChallenger, Hover = false })
	end
end

-- The picked chart's detail beside the board, with the next challenger's strip.
local function bindDetail(scope: Scope, detail: GuiObject?, values: Values.Values, props: Props)
	local picked = scope:Computed(function(use): Picked?
		local snapshot, row = use(values.Snapshot), use(values.Row)

		return if snapshot ~= nil and row ~= nil then { row = row, snapshot = snapshot :: Snapshot } else nil
	end)
	local hasRow = scope:Computed(function(use): boolean?
		return if use(values.Snapshot) ~= nil then use(picked) ~= nil else nil
	end)
	local onPicked = Bind.under(scope, detail, picked)
	local strip = UiKit.authored(detail, "ChallengerStrip", "GuiObject")
	local onStrip = Bind.under(scope, strip, challengeOf(scope, values))

	Bind.authored(scope, UiKit.authored(detail, "PlayButton", "GuiObject"), "Visible", hasRow)
	Bind.authored(scope, UiKit.authored(detail, "XpPreview", "GuiObject"), "Visible", hasRow)
	Bind.under(scope, detail, values.Snapshot).shows("ChallengerStrip", function(snapshot: Snapshot)
		return snapshot.challenger ~= nil
	end)
	local stripName = onStrip.from(function(current: Challenge)
		return current.challenger.name
	end)

	StageKit.portrait(scope, UiKit.authored(detail, "ChallengerStrip.Portrait", "ImageLabel"), stripName)
	onStrip.text("HeaderLabel", function(current: Challenge)
		return ("NEXT CHALLENGER · %s"):format(current.challenger.name)
	end)
	onStrip.text("TargetLabel", function(current: Challenge)
		local challenger = current.challenger

		return ("GRADE %s · TARGET %s"):format(challenger.needGrade, StageKit.scoreText(challenger.target))
	end)
	onStrip.text("OpensLabel", function(current: Challenge)
		local snapshot = current.snapshot
		local opens = if #snapshot.nextOpens > 0 then tostring(snapshot.nextOpens[1]) else ""

		return ("BEAT %s → STAGE %d · %s"):format(current.challenger.name, snapshot.rank + 1, opens)
	end)
	onPicked.text("IndexLabel", function(current: Picked)
		local index = #current.snapshot.rows + 1

		for rowIndex, entry in current.snapshot.rows do
			if entry.chartId == current.row.chartId then
				index = rowIndex
			end
		end

		return ("%02d"):format(index)
	end)
	onPicked.text("TitleLabel", function(current: Picked)
		return tostring(current.row.songTitle)
	end)
	onPicked.text("ArtistLabel", function(current: Picked)
		return tostring(current.row.difficulty)
	end)
	onPicked.text("XpPreview.Line1", function(current: Picked)
		return previewLine(current.row.xp)
	end)
	onPicked.text("XpPreview.Line2", function(current: Picked)
		return ("FIRST SONG TODAY ×2 = %d"):format(current.row.xp.total * 2)
	end)
	onPicked.shows("XpPreview.Line2", function(current: Picked)
		return current.snapshot.dailyAvailable == true
	end)
	onPicked.text("PlayButton.Label", function(current: Picked)
		local challenger = current.snapshot.challenger
		local attempt = challenger ~= nil
			and challenger.chartId == current.row.chartId
			and challenger.state ~= "PRACTICE"

		return if attempt then "CHALLENGE" else "PLAY"
	end)
	hide(scope, detail, { "Difficulty" })
	press(scope, detail, "PlayButton", props.OnPlayPicked)
end

-- The setlist board: stage title, XP bar, pips, the list's challenger row and the picked chart's detail.
local function bindSetlist(scope: Scope, setlist: GuiObject?, values: Values.Values, props: Props)
	local list = UiKit.authored(setlist, "List", "GuiObject")
	local challengerRow = UiKit.authored(list, "ChallengerRow", "GuiObject")
	local onBoard = Bind.under(scope, setlist, values.Snapshot)

	-- The list's authored rows are templates; the board clones them.
	for _, child in if list ~= nil then list:GetChildren() else {} do
		if child:IsA("GuiObject") and child ~= challengerRow then
			Bind.props(scope, child, { Visible = false })
		end
	end

	onBoard.text("StageTitle.StageLabel", function(snapshot: Snapshot)
		return ("STAGE %d"):format(snapshot.rank)
	end)
	onBoard.text("StageTitle.RankLabel", function(snapshot: Snapshot)
		return ("%s · SETLIST"):format(tostring(snapshot.name))
	end)
	onBoard.text("ClearedLabel", function(snapshot: Snapshot)
		return ("%d / %d CLEARED"):format(snapshot.cleared, #snapshot.rows)
	end)
	onBoard.text("XpBar.XpLabel", progressLine)
	local fill = onBoard.from(function(snapshot: Snapshot)
		return UDim2.fromScale(Values.share(snapshot), 1)
	end)
	local notice = scope:Computed(function(use): boolean?
		local snapshot = use(values.Snapshot)

		return if snapshot ~= nil then snapshot.showNotice == true and not use(values.NoticeClosed) else nil
	end)

	Bind.authored(scope, UiKit.authored(setlist, "XpBar.Fill", "GuiObject"), "Size", fill)
	Bind.authored(scope, UiKit.authored(setlist, "Notice", "GuiObject"), "Visible", notice)
	onBoard.text("Notice.Label", function(snapshot: Snapshot)
		return tostring(snapshot.lowerNotice or "")
	end)
	onBoard.shows("ReplayNote", function(snapshot: Snapshot)
		local challenger = snapshot.challenger

		return challenger ~= nil
			and challenger.state == "PRACTICE"
			and snapshot.cleared >= #snapshot.rows
			and challenger.finished
	end)
	hide(scope, setlist, { "Friends", "Tabs.LeagueTab" })
	bindPips(scope, UiKit.authored(setlist, "Pips", "GuiObject"), values)
	bindChallengerRow(scope, challengerRow, values, props)
	bindDetail(scope, UiKit.authored(setlist, "Detail", "GuiObject"), values, props)
	press(scope, setlist, "CloseButton", props.OnCloseSetlist)
	press(scope, setlist, "Notice.CloseButton", props.OnNoticeClosed)
	press(scope, setlist, "Tabs.RoadmapTab", props.OnRoadmap)
	press(scope, setlist, "Tabs.AllSongsTab", props.OnAllSongs)
end

-- The stage-up reveal: the new stage, the challenger beaten, what opened, and the next setlist.
local function bindStageUp(scope: Scope, root: GuiObject?, values: Values.Values, props: Props)
	local cards = UiKit.authored(root, "Cards", "GuiObject")
	local onInfo = Bind.under(scope, root, values.StageUp)

	for _, child in if cards ~= nil then cards:GetChildren() else {} do
		if child:IsA("GuiObject") then
			Bind.props(scope, child, { Visible = false })
		end
	end

	onInfo.text("StageBadge.Body.Number", function(info: Values.StageUp)
		return tostring(info.rank)
	end)
	onInfo.text("Title.TitleLabel", function(info: Values.StageUp)
		return info.name
	end)
	onInfo.text("XpRow.StageTag", function(info: Values.StageUp)
		return ("STAGE %d"):format(info.rank)
	end)
	onInfo.text("XpRow.XpBar.XpLabel", function(info: Values.StageUp)
		return xpLine(info.stages)
	end)
	local fill = onInfo.from(function(info: Values.StageUp)
		return UDim2.fromScale(Values.share(info.stages), 1)
	end)

	Bind.authored(scope, UiKit.authored(root, "XpRow.XpBar.Fill", "GuiObject"), "Size", fill)
	onInfo.shows("NextChallenger", function(info: Values.StageUp)
		return info.stages.challenger ~= nil
	end)
	local nextName = onInfo.from(function(info: Values.StageUp)
		return if info.stages.challenger ~= nil then info.stages.challenger.name else nil
	end)

	StageKit.portrait(scope, UiKit.authored(root, "NextChallenger.Portrait", "ImageLabel"), nextName)
	onInfo.text("NextChallenger.Label", function(info: Values.StageUp)
		local challenger = info.stages.challenger

		return if challenger ~= nil
			then ("NEXT: %s · AT %s XP"):format(challenger.name, Format.commas(info.stages.threshold))
			else nil
	end)
	onInfo.shows("Beaten", function(info: Values.StageUp)
		return info.challenge ~= nil
	end)
	local beatenName = onInfo.from(function(info: Values.StageUp)
		return if info.challenge ~= nil then tostring(info.challenge.name) else nil
	end)

	StageKit.portrait(scope, UiKit.authored(root, "Beaten.Portrait", "ImageLabel"), beatenName)
	onInfo.text("Beaten.NameTag", function(info: Values.StageUp)
		return if info.challenge ~= nil then tostring(info.challenge.name) else nil
	end)
	onInfo.text("Beaten.LineLabel", function(info: Values.StageUp)
		local challenge = info.challenge

		if challenge == nil then
			return nil
		end

		local grade, score = tostring(challenge.grade), StageKit.scoreText(tonumber(challenge.score) or 0)

		return ("%s · %s · %s · %s"):format(tostring(challenge.songTitle), tostring(challenge.difficulty), grade, score)
	end)
	onInfo.shows("UnlockTag", function(info: Values.StageUp)
		return #info.opens > 0
	end)
	onInfo.text("UnlockTag.TitleLabel", function(info: Values.StageUp)
		return if #info.opens > 0 then ("%s UNLOCKED"):format(info.opens[1]) else nil
	end)
	onInfo.text("UnlockTag.LineLabel", function(info: Values.StageUp)
		return if #info.opens > 0 then table.concat(info.opens, " · ", 2) else nil
	end)
	onInfo.text("Footer.FooterLabel", function(info: Values.StageUp)
		local count = #info.stages.rows
		local challenger = info.stages.challenger
		local plus = if challenger ~= nil then " + " .. challenger.name else ""

		return ("STAGE %d SETLIST · %d CHART%s%s"):format(info.rank, count, if count == 1 then "" else "S", plus)
	end)
	onInfo.text("PlayButton.Label", function(info: Values.StageUp)
		local nextRow = Values.rowOf(info.stages, info.stages.nextChart)

		return if nextRow ~= nil then ("PLAY %s"):format(tostring(nextRow.songTitle)) else "PLAY"
	end)
	press(scope, root, "TapCatcher", props.OnStageUpTap)
	press(scope, root, "Footer.SetlistButton", props.OnStageUpSetlist)
	press(scope, root, "PlayButton", props.OnStageUpPlay)
end

-- Binds the Stages layer: the lobby's mode tile and PLAY, the PLAY menu, the setlist board and the
-- stage-up reveal, all from the server's stages snapshot.
function FusionTemplate.Window(scope: Scope, gui: ScreenGui?, values: Values.Values, props: Props): Nodes
	local lobby = UiKit.authored(gui, "Lobby", "GuiObject")
	local modeList = UiKit.authored(gui, "ModeList", "GuiObject")
	local setlist = UiKit.authored(gui, "Setlist", "GuiObject")
	local stageUp = UiKit.authored(gui, "StageUp", "GuiObject")
	local list = UiKit.authored(setlist, "List", "GuiObject")

	bindLobby(scope, lobby, values, props)
	bindModeList(scope, modeList, values, props)
	bindSetlist(scope, setlist, values, props)
	bindStageUp(scope, stageUp, values, props)

	return {
		lobby = lobby,
		modeList = modeList,
		setlist = setlist,
		stageUp = stageUp,
		panel = UiKit.authored(modeList, "Panel", "GuiObject"),
		dimmer = UiKit.authored(modeList, "Dimmer", "GuiObject"),
		list = list,
		rowTemplate = UiKit.authored(list, "Row1", "GuiObject"),
		selectedTemplate = UiKit.authored(list, "RowSelected", "GuiObject"),
		cardTemplate = UiKit.authored(stageUp, "Cards.Card1", "GuiObject"),
		playButton = UiKit.authored(lobby, "PlayButton", "GuiButton"),
		stageUpTitle = UiKit.authored(stageUp, "Title", "GuiObject"),
	}
end

-- One chart on the board; tapping it picks it.
function FusionTemplate.Row(scope: Scope, gui: GuiObject, row: any, index: number, onPick: () -> ())
	Bind.props(scope, UiKit.authored(gui, "Number", "TextLabel"), { Text = ("%02d"):format(index) })
	Bind.props(scope, UiKit.authored(gui, "TitleLabel", "TextLabel"), {
		Text = ("%s · %s"):format(row.songTitle, row.difficulty),
	})
	Bind.props(scope, UiKit.authored(gui, "GradeBox", "GuiObject"), { Visible = row.grade ~= nil })
	Bind.props(scope, UiKit.authored(gui, "NewChip", "GuiObject"), { Visible = not row.finished })

	if row.grade ~= nil then
		Bind.props(scope, UiKit.authored(gui, "GradeBox.Grade", "TextLabel"), { Text = row.grade })
	end

	if gui:IsA("GuiButton") then
		Button.hydrate(scope, gui, { OnActivated = onPick, Hover = false })
	end
end

-- A chart card in the stage-up reveal.
function FusionTemplate.Card(scope: Scope, card: GuiObject, chart: any)
	Bind.props(scope, UiKit.authored(card, "TitleLabel", "TextLabel"), { Text = tostring(chart.songTitle) })
	Bind.props(scope, UiKit.authored(card, "DifficultyLabel", "TextLabel"), { Text = tostring(chart.difficulty) })
	Bind.props(scope, UiKit.authored(card, "ArtistLabel", "TextLabel"), {
		Text = if chart.name ~= nil then ("%s'S SONG"):format(chart.name) else "",
	})
	Bind.props(scope, UiKit.authored(card, "NewChip", "GuiObject"), { Visible = not chart.finished })
end

return FusionTemplate
