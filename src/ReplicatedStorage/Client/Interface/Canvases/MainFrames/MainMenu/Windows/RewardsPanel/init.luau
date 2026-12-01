--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Signal = require(Shared.Utility.Signal)
local FusionTemplate = require(script.FusionTemplate)
local Values = require(script.Values)
local MenuScreen = require(Client.Interface.Canvases.MainFrames.MainMenu.MenuScreen)
local UiSound = require(Client.Interface.Utils.UiSound)

local WINDOW = "rewards"

export type GiftState = Values.GiftState
export type GiftSpec = FusionTemplate.GiftSpec
export type GiftPrize = Values.GiftPrize

type Fields = {
	scope: Fusion.Scope<typeof(Fusion)>,
	menu: MenuScreen.MenuScreen,
	values: Values.Values,
	nodes: FusionTemplate.Nodes,
	-- Gifts asked for and not yet redrawn, so a second tap does not ask again.
	claiming: { [string]: boolean },
	Redeemed: Signal.Signal<string>,
	Claimed: Signal.Signal<string>,
}

-- The Rewards window: the play-time gifts (one tile per gift) and the code box. Drawing
-- and taps only; RewardsController asks the server for each claim.
local RewardsPanel = {}
RewardsPanel.__index = RewardsPanel

export type RewardsPanel = typeof(setmetatable({} :: Fields, RewardsPanel))

function RewardsPanel.new(menu: MenuScreen.MenuScreen): RewardsPanel
	local scope = Fusion.scoped(Fusion)
	local values = Values.new(scope)
	local fields = {
		scope = scope,
		menu = menu,
		values = values,
		claiming = {},
		Redeemed = Signal.new(),
		Claimed = Signal.new(),
	}
	local self = setmetatable(fields :: any, RewardsPanel) :: RewardsPanel

	self.nodes = FusionTemplate.Window(scope, menu:window(WINDOW), values, {
		OnRedeem = function()
			local box = self.nodes.codeBox

			if box ~= nil and box.Text ~= "" then
				self.Redeemed:Fire(box.Text)
			end
		end,
		OnClose = function()
			menu:close(WINDOW)
		end,
	})
	self:setCodeResult("", true)

	return self
end

function RewardsPanel.isVisible(self: RewardsPanel): boolean
	return self.menu:isOpen(WINDOW)
end

function RewardsPanel.setVisible(self: RewardsPanel, visible: boolean)
	if visible then
		self.menu:open(WINDOW)
	else
		self.menu:close(WINDOW)
	end
end

function RewardsPanel.bindRedeem(self: RewardsPanel, callback: (code: string) -> ())
	self.Redeemed:Connect(callback)
end

function RewardsPanel.bindClaim(self: RewardsPanel, callback: (giftId: string) -> ())
	self.Claimed:Connect(callback)
end

-- How long this visit has run, which is what the gifts count from.
function RewardsPanel.setPlayed(self: RewardsPanel, text: string)
	self.values.Played:set(text)
end

function RewardsPanel.setCodeResult(self: RewardsPanel, text: string, ok: boolean)
	self.values.CodeResult:set({ text = text, ok = ok })

	local box = self.nodes.codeBox

	if ok and text ~= "" and box ~= nil then
		box.Text = ""
	end
end

function RewardsPanel._state(self: RewardsPanel, id: string): GiftState
	local gift = Fusion.peek(self.values.Gifts)[id]

	return if gift ~= nil then gift.state else "waiting"
end

function RewardsPanel._tryClaim(self: RewardsPanel, id: string)
	local state = self:_state(id)

	if self.claiming[id] then
		return
	elseif state == "waiting" then
		UiSound.play("uiDenied")
	elseif state == "ready" then
		-- Until the server answers; the next redraw puts it back if the claim failed.
		self.claiming[id] = true
		self.Claimed:Fire(id)
	end
end

-- One tile per gift, in order; called once with the catalog.
function RewardsPanel.setGifts(self: RewardsPanel, specs: { GiftSpec })
	for order, spec in specs do
		FusionTemplate.GiftTile(self.scope, self.nodes, spec, order, self.values, {
			OnClaim = function()
				self:_tryClaim(spec.id)
			end,
			OnTouch = function()
				if self:_state(spec.id) == "ready" then
					self:_tryClaim(spec.id)
				end
			end,
		})
	end
end

function RewardsPanel.setGiftPrize(self: RewardsPanel, id: string, prize: GiftPrize)
	local prizes = Fusion.peek(self.values.Prizes)

	prizes[id] = prize
	self.values.Prizes:set(prizes)
end

-- label is the countdown while waiting; ready shows CLAIM and claimed DONE.
function RewardsPanel.setGiftState(self: RewardsPanel, id: string, state: GiftState, label: string)
	local gifts = Fusion.peek(self.values.Gifts)

	self.claiming[id] = nil
	gifts[id] = { state = state, label = label }
	self.values.Gifts:set(gifts)
end

function RewardsPanel.Destroy(self: RewardsPanel)
	self.Redeemed:Destroy()
	self.Claimed:Destroy()
	Fusion.doCleanup(self.scope)
end

return RewardsPanel
