--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local HudBinder = require(script.Parent.HudBinder)
local Values = require(script.Parent.Values)
local Bind = require(Client.Interface.Utils.Bind)
local UiKit = require(Client.Interface.Utils.UiKit)

local OnEvent = Fusion.OnEvent

local RUN_FRAME = "HUD"
local ABILITY_FRAME = "HudFrame"
local CALLOUT_FRAME = "ComboCallout"
-- The ability cards (AbilityBar shows and hides them) and the combo's callout sit in the run
-- frame without being panels: they neither slide nor give way to the pad.
local NOT_PANELS = { [ABILITY_FRAME] = true, [CALLOUT_FRAME] = true }

type Scope = Fusion.Scope<typeof(Fusion)>

export type Props = {
	OnPause: () -> (),
}

export type Nodes = {
	runFrame: GuiObject?,
	-- The run frame's own panels, which slide, sway and give way to the pad.
	panels: { GuiObject },
	abilityFrame: GuiObject?,
	callout: GuiObject?,
	calloutTitle: TextLabel?,
	calloutDetail: TextLabel?,
	multiplier: TextLabel?,
	shield: TextLabel?,
	milestone: TextLabel?,
	flash: GuiObject?,
	-- How many tagged pause buttons the place has.
	pauseButtons: number,
}

local FusionTemplate = {}

local function shownBy(values: Values.Values): { [string]: Fusion.StateObject<boolean> }
	return {
		ScoreGroup = values.RunShown,
		LifeGroup = values.RunShown,
		ProgressGroup = values.ProgressShown,
		NewRecord = values.NewRecord,
		JudgementGroup = values.JudgementShown,
		ComboGroup = values.ComboShown,
		HighwayGroup = values.HighwayActive,
	}
end

local function textBy(values: Values.Values): { [string]: Fusion.StateObject<string?> }
	return {
		ScoreValue = values.ScoreText,
		ComboValue = values.ComboText,
		JudgementText = values.Judgement,
		TimingDelta = values.Timing,
		SongTitle = values.SongTitleText,
		SongArtist = values.SongArtist,
		SongDifficulty = values.SongDifficultyText,
	}
end

-- The Derail layer's run frame, HUD: every tagged role shown and filled from values, and the
-- combo's badges. The panels' moves and pops, the fills, the callout, the milestone and the
-- flash are the screen's own motion.
function FusionTemplate.Hud(
	scope: Scope,
	screen: ScreenGui?,
	binder: HudBinder.HudBinder,
	values: Values.Values,
	props: Props
): Nodes
	local runFrame = UiKit.authored(screen, RUN_FRAME, "GuiObject")
	local panels: { GuiObject } = {}

	if runFrame ~= nil then
		for _, child in runFrame:GetChildren() do
			if child:IsA("GuiObject") and not NOT_PANELS[child.Name] then
				table.insert(panels, child)
			end
		end
	end

	-- A panel can carry a role of its own, so every reason to hide a piece is gathered first.
	local hiders: { [GuiObject]: { Fusion.StateObject<boolean> } } = {}

	local function showWhen(instance: Instance, shown: Fusion.StateObject<boolean>)
		if instance:IsA("GuiObject") then
			local list = hiders[instance] or {}
			hiders[instance] = list
			table.insert(list, shown)
		end
	end

	for role, shown in shownBy(values) do
		for _, instance in binder.elements[role] or {} do
			showWhen(instance, shown)
		end
	end

	for _, panel in panels do
		showWhen(panel, values.PanelsShown)
	end

	if runFrame ~= nil then
		showWhen(runFrame, values.FrameShown)
	end

	for instance, list in hiders do
		Bind.props(scope, instance, {
			Visible = scope:Computed(function(use)
				for _, shown in list do
					if not use(shown) then
						return false
					end
				end

				return true
			end),
		})
	end

	for role, text in textBy(values) do
		for _, instance in binder.elements[role] or {} do
			if instance:IsA("TextLabel") or instance:IsA("TextButton") then
				Bind.text(scope, instance, text)
			end
		end
	end

	local pauseButtons = 0

	for _, instance in binder.elements.PauseButton or {} do
		if instance:IsA("TextButton") or instance:IsA("ImageButton") then
			pauseButtons += 1
			Bind.props(scope, instance, { [OnEvent("Activated")] = props.OnPause })
		end
	end

	local comboGroup = binder:get("ComboGroup")
	local multiplier = UiKit.authored(comboGroup, "ComboMultiplier", "TextLabel")
	local shield = UiKit.authored(comboGroup, "ComboShield", "TextLabel")
	local callout = UiKit.authored(runFrame, CALLOUT_FRAME, "GuiObject")

	Bind.props(scope, multiplier, { Text = values.MultiplierText, Visible = values.MultiplierShown })
	Bind.props(scope, shield, { Visible = values.ShieldReady })

	return {
		runFrame = runFrame,
		panels = panels,
		abilityFrame = UiKit.child(runFrame, ABILITY_FRAME, "GuiObject"),
		callout = callout,
		calloutTitle = UiKit.authored(callout, "Title", "TextLabel"),
		calloutDetail = UiKit.authored(callout, "Detail", "TextLabel"),
		multiplier = multiplier,
		shield = shield,
		milestone = UiKit.authored(screen, "ComboMilestone", "TextLabel"),
		flash = UiKit.authored(screen, "ScreenFlash", "GuiObject"),
		pauseButtons = pauseButtons,
	}
end

return FusionTemplate
