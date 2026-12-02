--!strict
-- Reports every gain and spend of coins to Roblox's Economy analytics, and what each player holds
-- when they join (AB Testing Place's Server.Analytics.EconomyService, ported). Data/Wallet
-- announces each change with its reason (Economy.OnCoinsChanged); this files it under its
-- category from Shared/Analytics/Economy.
--
-- SENDING. A change is added to the player's pending event for the same direction, category,
-- reason and fields, so a run of the same thing is one event carrying the total. Most go out
-- within a second; the frequent reasons (bundle) wait for the player's next BundleEvery mark.
-- Whatever is left goes when the player leaves. Each send takes a token from AnalyticsSender's
-- budget and leaves Reserve tokens for funnel steps; an event that finds none waits and keeps
-- adding up, so the totals stay exact and only the timing moves. Tester commands and imports are
-- never sent.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Economy = require(Shared.Analytics.Economy)
local RankCatalog = require(Shared.Catalogs.RankCatalog)
local AnalyticsSender = require(script.Parent.AnalyticsSender)

local COINS = Economy.Resources.Coins

type Entry = {
	flow: string,
	resource: string,
	category: string,
	reason: string,
	fields: { any },
	amount: number,
	balance: number,
	bundle: boolean,
}
type Snapshot = { name: string, balance: number, fields: { any } }
type State = { pending: { [string]: Entry }, snapshots: { Snapshot }, nextBundle: number, flushing: boolean }
type Fields = {
	playerData: any,
	sender: AnalyticsSender.AnalyticsSender,
	watched: { [Player]: State },
}

local EconomyService = {}
EconomyService.__index = EconomyService

EconomyService.Settings = {
	-- Seconds between a player's sends of the frequent reasons.
	BundleEvery = 300,
	-- Tokens an economy send leaves in the budget's buckets, for funnel steps.
	Reserve = 3,
}

export type EconomyService = typeof(setmetatable({} :: Fields, EconomyService))

local FLOWS = {
	Source = Enum.AnalyticsEconomyFlowType.Source,
	Sink = Enum.AnalyticsEconomyFlowType.Sink,
}

local warned: { [string]: boolean } = {}

local function studioWarn(message: string)
	if RunService:IsStudio() and not warned[message] then
		warned[message] = true
		warn("[DanceDanceStep] EconomyService: " .. message)
	end
end

function EconomyService.new(playerData: any, sender: AnalyticsSender.AnalyticsSender): EconomyService
	return setmetatable({
		playerData = playerData,
		sender = sender,
		watched = {},
	} :: Fields, EconomyService)
end

-- "Stage 2": how far the player has climbed, so a flow can be read by stage.
function EconomyService._stageOf(self: EconomyService, player: Player): string?
	local profile = self.playerData:GetData(player)

	return if profile ~= nil then "Stage " .. RankCatalog.clampRank(profile.rank) else nil
end

function EconomyService._send(self: EconomyService, player: Player, entry: Entry): boolean
	return self.sender:Send(
		"LogEconomyEvent",
		player,
		FLOWS[entry.flow],
		entry.resource,
		entry.amount,
		entry.balance,
		entry.category,
		entry.reason,
		AnalyticsSender.Fields(entry.fields)
	)
end

-- Sends what is due, economy events before the snapshot, while the budget lasts. Leaving sends
-- everything, against the server's share only.
function EconomyService._drain(self: EconomyService, player: Player, state: State, leaving: boolean)
	local reserve = if leaving then 0 else EconomyService.Settings.Reserve
	local own = if leaving then nil else player

	for key, entry in state.pending do
		if leaving or state.flushing or not entry.bundle then
			if not self.sender:Take(own, reserve) then
				return
			end

			state.pending[key] = nil
			self:_send(player, entry)
		end
	end

	while #state.snapshots > 0 do
		if not self.sender:Take(own, reserve) then
			return
		end

		local snapshot = table.remove(state.snapshots, 1) :: Snapshot

		self.sender:Send("LogCustomEvent", player, snapshot.name, snapshot.balance, AnalyticsSender.Fields(snapshot.fields))
	end
end

local function hasBundled(state: State): boolean
	for _, entry in state.pending do
		if entry.bundle then
			return true
		end
	end

	return false
end

-- Once a second: each player's due sends, and their bundle mark when it comes round.
function EconomyService.Tick(self: EconomyService)
	local now = os.clock()

	for player, state in self.watched do
		if player.Parent ~= Players then
			continue
		end

		if not state.flushing and now >= state.nextBundle then
			state.flushing = true
		end

		self:_drain(player, state, false)

		if state.flushing and not hasBundled(state) then
			state.flushing = false
			state.nextBundle = now + EconomyService.Settings.BundleEvery
		end
	end
end

-- A profile loaded: the watch on its coins starts, with the join snapshot.
function EconomyService.Arrived(self: EconomyService, player: Player, profile: any)
	if not AnalyticsSender.Active() or self.watched[player] ~= nil then
		return
	end

	local balance = math.max(tonumber(profile.softCurrency) or 0, 0)

	self.watched[player] = {
		pending = {},
		snapshots = {
			{
				name = Economy.SnapshotPrefix .. COINS,
				balance = balance,
				fields = { self:_stageOf(player), Economy.BracketOf(balance) },
			},
		},
		nextBundle = os.clock() + EconomyService.Settings.BundleEvery,
		flushing = false,
	}
end

-- One change to the player's coins (Economy.OnCoinsChanged): added to their pending event.
function EconomyService.Moved(self: EconomyService, player: Player, delta: number, balance: number, reason: string, detail: string?)
	local state = self.watched[player]

	if state == nil or delta == 0 or Economy.Excluded[reason] then
		return
	end

	local rule = Economy.Reasons[reason]

	if rule == nil then
		studioWarn(("reason %q is not in Economy.Reasons; filed under Other"):format(reason))
	end

	local flow = if delta > 0 then "Source" else "Sink"
	local category = if rule ~= nil then rule.category else "Other"
	local fields = { self:_stageOf(player), detail }
	local key = table.concat({ flow, category, reason, fields[1] or "", fields[2] or "" }, "|")
	local entry = state.pending[key]

	if entry == nil then
		entry = {
			flow = flow,
			resource = COINS,
			category = category,
			reason = reason,
			fields = fields,
			amount = 0,
			balance = 0,
			bundle = rule ~= nil and rule.bundle == true,
		}
		state.pending[key] = entry
	end

	local pending = entry :: Entry

	pending.amount += math.abs(delta)
	pending.balance = math.max(balance, 0)
end

-- The player left: everything pending sent, as far as the server's share allows.
function EconomyService.Left(self: EconomyService, player: Player)
	local state = self.watched[player]

	if state == nil then
		return
	end

	self.watched[player] = nil
	self:_drain(player, state, true)

	local lost = #state.snapshots

	for _ in state.pending do
		lost += 1
	end

	if lost > 0 then
		for _ = 1, lost do
			self.sender:Drop("Economy")
		end
	end
end

function EconomyService.LeaveAll(self: EconomyService)
	for player in self.watched do
		self:Left(player)
	end
end

return EconomyService
