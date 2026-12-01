--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Values = require(script.Parent.Values)
local Button = require(Client.Interface.Master.Button)
local Bind = require(Client.Interface.Utils.Bind)
local UiKit = require(Client.Interface.Utils.UiKit)

local OnEvent = Fusion.OnEvent
local OK_COLOR = Color3.fromRGB(120, 235, 150)
local FAIL_COLOR = Color3.fromRGB(255, 110, 130)
local CLAIMED_DIM = 0.55

export type GiftSpec = { id: string, timeText: string, glyph: string, icon: string? }

export type WindowProps = {
	OnRedeem: () -> (),
	OnClose: () -> (),
}

export type TileProps = {
	OnClaim: () -> (),
	OnTouch: () -> (),
}

export type Nodes = {
	gifts: GuiObject?,
	tileTemplate: GuiObject?,
	codeBox: TextBox?,
}

type Scope = Fusion.Scope<typeof(Fusion)>

local FusionTemplate = {}

-- Binds the Rewards window: the play-time counter, the code box and its result.
function FusionTemplate.Window(scope: Scope, window: GuiObject?, values: Values.Values, props: WindowProps): Nodes
	local codeBox = UiKit.authored(window, "CodeField.CodeBox", "TextBox")
	local codeResult = UiKit.authored(window, "CodeResult", "TextLabel")

	Bind.text(scope, UiKit.authored(window, "PlayedChip.Label", "TextLabel"), values.Played)
	Bind.text(scope, codeResult, scope:Computed(function(use)
		local result = use(values.CodeResult)

		return if result ~= nil then result.text else nil
	end))
	Bind.authored(scope, codeResult, "TextColor3", scope:Computed(function(use)
		local result = use(values.CodeResult)

		return if result == nil then nil elseif result.ok then OK_COLOR else FAIL_COLOR
	end))
	Bind.props(scope, codeBox, {
		[Fusion.OnEvent("FocusLost")] = function(enterPressed: boolean)
			if enterPressed then
				props.OnRedeem()
			end
		end,
	})
	Button.hydrate(scope, UiKit.authored(window, "RedeemButton", "GuiButton"), { OnActivated = props.OnRedeem })
	Button.hydrate(scope, UiKit.authored(window, "CloseButton", "GuiButton"), { OnActivated = props.OnClose })

	return {
		gifts = UiKit.authored(window, "Gifts", "GuiObject"),
		tileTemplate = UiKit.authored(window, "Templates.GiftTile", "GuiObject"),
		codeBox = codeBox,
	}
end

-- One gift's tile: the one authored in Gifts under its id, or a copy of Templates.GiftTile.
function FusionTemplate.GiftTile(scope: Scope, nodes: Nodes, spec: GiftSpec, order: number, values: Values.Values, props: TileProps)
	local gifts = nodes.gifts

	if gifts == nil then
		return
	end

	local authored = gifts:FindFirstChild(spec.id)
	local frame: GuiObject? = if authored ~= nil and authored:IsA("GuiObject") then authored else nil

	if frame == nil and nodes.tileTemplate ~= nil then
		frame = scope:Hydrate(nodes.tileTemplate:Clone())({
			Name = spec.id,
			LayoutOrder = order,
			Visible = true,
			Parent = gifts,
		}) :: GuiObject
	end

	if frame == nil then
		return
	end

	local tile = frame
	local claim = UiKit.child(tile, "ClaimButton", "GuiButton")
	local gift = scope:Computed(function(use)
		return use(values.Gifts)[spec.id]
	end)
	local prize = scope:Computed(function(use)
		return use(values.Prizes)[spec.id]
	end)
	local state = scope:Computed(function(use)
		local current = use(gift)

		return if current ~= nil then current.state else nil
	end)

	local function when(test: (Values.GiftState) -> any)
		return scope:Computed(function(use)
			local current = use(state)

			return if current ~= nil then test(current) else nil
		end)
	end

	local ready = when(function(current)
		return current == "ready"
	end)

	Bind.props(scope, UiKit.child(tile, "TimeLabel", "TextLabel"), { Text = spec.timeText })
	UiKit.setIcon(UiKit.child(UiKit.child(tile, "IconTile", "GuiObject"), "Glyph", "TextLabel"), spec.glyph, spec.icon)
	Button.hydrate(scope, claim, { OnActivated = props.OnClaim, Lit = ready })
	Bind.text(scope, UiKit.child(claim, "ClaimLabel", "TextLabel"), scope:Computed(function(use)
		local current = use(gift)

		return if current ~= nil then current.label else nil
	end))
	-- The pill is small on a phone, so a tap anywhere on a ready tile claims it.
	scope:Hydrate(tile)({
		[OnEvent("InputBegan")] = function(input: InputObject)
			if input.UserInputType == Enum.UserInputType.Touch then
				props.OnTouch()
			end
		end,
	})
	scope:Observer(ready):onBind(function()
		local isReady = Fusion.peek(ready)

		if isReady ~= nil then
			Button.setLit(tile, isReady)
		end
	end)
	Bind.authored(scope, UiKit.child(tile, "Tick", "GuiObject"), "Visible", when(function(current)
		return current == "claimed"
	end))
	Bind.authored(scope, UiKit.child(tile, "Lock", "GuiObject"), "Visible", when(function(current)
		return current == "waiting"
	end))
	Bind.authored(scope, UiKit.child(tile, "Art", "ImageLabel"), "ImageTransparency", when(function(current)
		return if current == "claimed" then CLAIMED_DIM else 0
	end))

	local rewardLabel = UiKit.child(tile, "RewardLabel", "TextLabel")

	Bind.text(scope, rewardLabel, scope:Computed(function(use)
		local current = use(prize)

		return if current ~= nil then current.text else nil
	end))
	Bind.authored(scope, rewardLabel, "TextColor3", scope:Computed(function(use)
		local current = use(prize)

		return if current ~= nil then current.color else nil
	end))
	Bind.authored(scope, UiKit.child(tile, "CoinIcon", "GuiObject"), "Visible", scope:Computed(function(use)
		local current = use(prize)

		return if current ~= nil then current.coins else nil
	end))
end

return FusionTemplate
