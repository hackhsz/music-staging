--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local Signal = require(Shared.Utility.Signal)
local TickClock = require(Shared.Utility.TickClock)
local FusionTemplate = require(script.FusionTemplate)
local Values = require(script.Values)
local MenuScreen = require(Client.Interface.Canvases.MainFrames.MainMenu.MenuScreen)
local UiSound = require(Client.Interface.Utils.UiSound)

local WINDOW = "stagePass"
local TIERS_BEFORE_CURRENT = 2
-- The window's pop-in scales it for this long; the scroll waits so the canvas is measured at rest.
local OPEN_SETTLE_SECONDS = 0.35

type Scope = Fusion.Scope<typeof(Fusion)>

type Fields = {
	scope: Scope,
	menu: MenuScreen.MenuScreen,
	values: Values.Values,
	nodes: FusionTemplate.Nodes,
	columnScope: Scope?,
	lastTier: number,
	Claimed: Signal.Signal<number, string>,
	UnlockAsked: Signal.Signal<>,
}

-- The Stage Pass window: the season line and its weeks, the tier bar, a column per tier with
-- its free and pass reward, and a preview of the tapped reward with its claim button. Drawing
-- only; StagePassController feeds it the server's snapshot and sends the claims.
local StagePassPanel = {}
StagePassPanel.__index = StagePassPanel

export type StagePassPanel = typeof(setmetatable({} :: Fields, StagePassPanel))

function StagePassPanel.new(menu: MenuScreen.MenuScreen): StagePassPanel
	local scope = Fusion.scoped(Fusion)
	local values = Values.new(scope)
	local fields = {
		scope = scope,
		menu = menu,
		values = values,
		columnScope = nil,
		lastTier = -1,
		Claimed = Signal.new(),
		UnlockAsked = Signal.new(),
	}
	local self = setmetatable(fields :: any, StagePassPanel) :: StagePassPanel

	self.nodes = FusionTemplate.Window(scope, menu:window(WINDOW), values, {
		OnClaim = function()
			local entry = Fusion.peek(values.Picked)
			local row = Fusion.peek(values.PickedRow)

			if entry ~= nil and entry[row .. "State"] == "ready" then
				self.Claimed:Fire(entry.tier, row)
			else
				UiSound.play("uiDenied")
			end
		end,
		OnUnlock = function()
			local snapshot = Fusion.peek(values.Snapshot)
			local owned = snapshot ~= nil and snapshot.passOwned == true

			if Fusion.peek(values.UnlockOpen) and not owned then
				self.UnlockAsked:Fire()
			else
				UiSound.play("uiDenied")
			end
		end,
		OnClose = function()
			self:setVisible(false)
		end,
	})

	return self
end

function StagePassPanel.bindClaim(self: StagePassPanel, callback: (tier: number, row: string) -> ())
	self.Claimed:Connect(callback)
end

function StagePassPanel.bindUnlock(self: StagePassPanel, callback: () -> ())
	self.UnlockAsked:Connect(callback)
end

-- The unlock button's price and whether it can be pressed; the pass row's purchase.
function StagePassPanel.setUnlockOffer(self: StagePassPanel, robux: number, onSale: boolean)
	self.values.UnlockOpen:set(onSale)
	self.values.UnlockText:set(if onSale then ("UNLOCK PASS · R$ %d"):format(robux) else "UNLOCK PASS · COMING SOON")
end

function StagePassPanel.isVisible(self: StagePassPanel): boolean
	return self.menu:isOpen(WINDOW)
end

function StagePassPanel.setVisible(self: StagePassPanel, visible: boolean)
	if visible then
		self.menu:open(WINDOW)
		TickClock.Delay(OPEN_SETTLE_SECONDS, function()
			self:_scrollToCurrent()
		end)
	else
		self.menu:close(WINDOW)
	end
end

-- The preview opens on something worth claiming, else on the player's own tier.
local function firstPick(snapshot: any): (number, string)
	for _, entry in snapshot.tiers do
		for _, row in { "free", "pass" } do
			if entry[row .. "State"] == "ready" then
				return entry.tier, row
			end
		end
	end

	return math.max(snapshot.tier, 1), "free"
end

function StagePassPanel.update(self: StagePassPanel, snapshot: any)
	if type(snapshot) ~= "table" or type(snapshot.tiers) ~= "table" then
		return
	end

	local values = self.values

	if Fusion.peek(values.PickedTier) == nil then
		local tier, row = firstPick(snapshot)

		values.PickedTier:set(tier)
		values.PickedRow:set(row)
	end

	values.Snapshot:set(snapshot)

	if self.columnScope ~= nil then
		Fusion.doCleanup(self.columnScope)
	end

	local columnScope = self.scope:innerScope()

	self.columnScope = columnScope
	FusionTemplate.Columns(columnScope, self.nodes, snapshot, values, function(tier: number, row: string)
		values.PickedTier:set(tier)
		values.PickedRow:set(row)
	end)

	if snapshot.tier ~= self.lastTier then
		self.lastTier = snapshot.tier
		self:_scrollToCurrent()
	end
end

-- Keeps the player's tier in view with two earlier tiers beside it. Worked out as a share of
-- the canvas, so the window's open animation scaling it does not throw the position off.
function StagePassPanel._scrollToCurrent(self: StagePassPanel)
	local track = self.nodes.track
	local snapshot = Fusion.peek(self.values.Snapshot)
	local count = if snapshot ~= nil then #snapshot.tiers else 0

	if track == nil or count == 0 then
		return
	end

	local first = math.max(self.lastTier - TIERS_BEFORE_CURRENT, 1)
	local canvas = track.AbsoluteCanvasSize.X
	local most = math.max(canvas - track.AbsoluteWindowSize.X, 0)

	track.CanvasPosition = Vector2.new(math.clamp((first - 1) / count * canvas, 0, most), 0)
end

function StagePassPanel.Destroy(self: StagePassPanel)
	self.Claimed:Destroy()
	self.UnlockAsked:Destroy()
	Fusion.doCleanup(self.scope)
end

return StagePassPanel
