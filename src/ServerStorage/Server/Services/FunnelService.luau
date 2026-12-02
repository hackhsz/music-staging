--!strict
-- Every funnel step goes through here (AB Testing Place's Server.Analytics.FunnelService, ported).
-- Shared/Analytics/Funnels says what the funnels are; this decides when a step counts and sends it
-- through AnalyticsSender, inside its budget.
--
-- ONE-TIME steps (Onboarding and Once funnels) are for new players only. A step is stamped on the
-- profile (analytics.onboarding, analytics.once) once Roblox has taken it, never before, and each
-- join catches up what the profile shows reached but unsent, so a step lost to a full budget or a
-- failed call arrives late, not never.
--
-- RECURRING funnels run in sessions kept per player: an opens step starts one (unless the open one
-- has not moved past it), any other step lands only in an open session, a requires step only once
-- that session logged the step it names, each step once; the last step closes it, and a session
-- idle past its funnel's life is gone. A caller with a lasting id (a run) passes it as sessionId.
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Funnels = require(Shared.Analytics.Funnels)
local TutorialChart = require(Shared.Music.TutorialChart)
local OnboardingCatalog = require(Shared.Catalogs.OnboardingCatalog)
local TickClock = require(Shared.Utility.TickClock)
local AnalyticsSender = require(script.Parent.AnalyticsSender)

-- Recurring steps never held to the player's own budget: real purchases.
local UNTHROTTLED = { purchased = true }
local PLAYTIME = "Playtime"

type Session = { id: string, lastAt: number, furthest: number, logged: { [string]: boolean } }
type Visit = { joinedAt: number, baseSeconds: number, timer: any? }
type Fields = {
	playerData: any,
	sender: AnalyticsSender.AnalyticsSender,
	sessions: { [Player]: { [string]: Session } },
	visits: { [Player]: Visit },
}

local FunnelService = {}
FunnelService.__index = FunnelService

export type FunnelService = typeof(setmetatable({} :: Fields, FunnelService))

local warned: { [string]: boolean } = {}

local function studioWarn(message: string)
	if RunService:IsStudio() and not warned[message] then
		warned[message] = true
		warn("[DanceDanceStep] FunnelService: " .. message)
	end
end

-- The profile's analytics record, made whole and read-only.
local function analyticsOf(profile: any): any
	return profile.Methods.Analytics:Record()
end

local function isNew(profile: any): boolean
	return analyticsOf(profile).since > 0
end

-- A one-time stamp lands only on a profile still here: a send queued behind the budget can
-- finish after its player has left.
local function stamp(profile: any, group: string, key: string)
	if profile:IsActive() then
		profile.Methods.Analytics:Stamp(group, key, os.time())
	end
end

-- Nothing played and the lesson not begun: a first visit since the funnels shipped.
local function looksFresh(data: any): boolean
	local onboarding = data.onboarding
	local stats = data.stats

	return (tonumber(data.xp) or 0) == 0
		and (type(stats) ~= "table" or (tonumber(stats.songsCompleted) or 0) == 0)
		and (type(onboarding) ~= "table" or (onboarding.tutorialDone ~= true and (tonumber(onboarding.drillsPassed) or 0) == 0))
end

local function tipStep(tipId: string): string
	return "tip_" .. tipId
end

-- Whether the profile shows an onboarding step reached. A client's step never does: only the
-- client could say, and a later step marks it done on the dashboard anyway.
local function reached(data: any, key: string): boolean
	local onboarding = if type(data.onboarding) == "table" then data.onboarding else {}
	local done = if type(onboarding.done) == "table" then onboarding.done else {}
	local drills = tonumber(onboarding.drillsPassed) or 0
	local cleared = type(data.stats) == "table" and (tonumber(data.stats.songsCompleted) or 0) > 0

	if key == "joined" then
		return true
	elseif key == "tutorial_started" then
		return drills > 0 or onboarding.tutorialDone == true
	elseif key == "tutorial_done" then
		return onboarding.tutorialDone == true
	elseif key == "timing_checked" then
		return done[OnboardingCatalog.TimingCheck.id] == true
	elseif key == "first_song_started" or key == "first_song_cleared" then
		return cleared
	end

	for index, drill in TutorialChart.Drills do
		if drill.funnelStep == key then
			return drills >= index
		end
	end

	for _, tip in OnboardingCatalog.Tips do
		if tipStep(tip.id) == key then
			return done[tip.id] == true
		end
	end

	return false
end

function FunnelService.new(playerData: any, sender: AnalyticsSender.AnalyticsSender): FunnelService
	return setmetatable({
		playerData = playerData,
		sender = sender,
		sessions = {},
		visits = {},
	} :: Fields, FunnelService)
end

function FunnelService._profileOf(self: FunnelService, player: Player): any
	return self.playerData:Get(player)
end

-- A one-time send: now, or queued behind the others when the server's share is spent. stamp runs
-- only once Roblox has taken it.
function FunnelService._oneTime(self: FunnelService, player: Player, id: string, call: () -> boolean, stamp: () -> ()): boolean
	if not AnalyticsSender.Active() then
		return false
	end

	self.sender:Later(player, id, function()
		if call() then
			stamp()
		end
	end)

	return true
end

-- An onboarding step, once per new player, ever.
function FunnelService.Onboard(self: FunnelService, player: Player, key: string, values: { any }?): boolean
	local number, step = Funnels.StepOf("Onboarding", key)
	local profile = self:_profileOf(player)

	if number == nil or step == nil then
		studioWarn(("unknown onboarding step %q"):format(tostring(key)))
		return false
	end

	if profile == nil or not isNew(profile) or analyticsOf(profile).onboarding[key] ~= nil then
		return false
	end

	local stepName = step.name

	return self:_oneTime(player, "Onboarding/" .. key, function()
		return self.sender:Send("LogOnboardingFunnelStepEvent", player, number, stepName, AnalyticsSender.Fields(values))
	end, function()
		stamp(profile, "onboarding", key)
	end)
end

-- A Once funnel's step, once per new player; the player's UserId is its only session.
function FunnelService._once(self: FunnelService, player: Player, name: string, key: string): boolean
	local number, step = Funnels.StepOf(name, key)
	local profile = self:_profileOf(player)
	local id = name .. "/" .. key

	if number == nil or step == nil or profile == nil or not isNew(profile) or analyticsOf(profile).once[id] ~= nil then
		return false
	end

	local stepName = step.name

	return self:_oneTime(player, id, function()
		return self.sender:Send("LogFunnelStepEvent", player, name, tostring(player.UserId), number, stepName)
	end, function()
		stamp(profile, "once", id)
	end)
end

-- The live session, or nil; one left past its funnel's life is dropped here.
function FunnelService._openOf(self: FunnelService, player: Player, name: string): Session?
	local held = self.sessions[player]
	local session = if held ~= nil then held[name] else nil

	if session ~= nil and os.clock() - session.lastAt > Funnels.LifeOf(name) then
		(held :: any)[name] = nil
		session = nil
	end

	return session
end

function FunnelService.Close(self: FunnelService, player: Player, name: string)
	local held = self.sessions[player]

	if held ~= nil then
		held[name] = nil
	end
end

function FunnelService.IsOpen(self: FunnelService, player: Player, name: string): boolean
	return self:_openOf(player, name) ~= nil
end

function FunnelService._recurring(self: FunnelService, player: Player, name: string, key: string, values: { any }?, sessionId: string?): boolean
	local number, step = Funnels.StepOf(name, key)

	if number == nil or step == nil then
		studioWarn(("unknown step %s/%s"):format(tostring(name), tostring(key)))
		return false
	end

	local session = self:_openOf(player, name)
	local fresh = false

	if sessionId ~= nil then
		fresh = session == nil or session.id ~= sessionId
	elseif step.opens then
		-- A fresh attempt, unless the open one has gone nowhere past this step.
		fresh = session == nil or session.furthest > number
	elseif session == nil then
		return false
	end

	if fresh then
		if step.requires ~= nil then
			return false
		end
	elseif session ~= nil and (session.logged[key] or (step.requires ~= nil and not session.logged[step.requires])) then
		return false
	end

	local profile = nil
	local first = false

	if step.firstTag then
		profile = self:_profileOf(player)
		first = profile ~= nil and isNew(profile) and analyticsOf(profile).firsts[name] == nil
		values = { if first then "First" else "Repeat", values and values[1], values and values[2] }
	end

	if AnalyticsSender.Active() and not self.sender:Take(if UNTHROTTLED[key] then nil else player) then
		self.sender:Drop(name .. "/" .. key)
		return false
	end

	if fresh or session == nil then
		session = { id = sessionId or HttpService:GenerateGUID(false), lastAt = 0, furthest = 0, logged = {} }
		self.sessions[player] = self.sessions[player] or {}
		self.sessions[player][name] = session :: Session
	end

	local open = session :: Session

	open.lastAt = os.clock()
	open.logged[key] = true
	open.furthest = math.max(open.furthest, number)

	local ok = self.sender:Send("LogFunnelStepEvent", player, name, open.id, number, step.name, AnalyticsSender.Fields(values))

	if ok and first then
		stamp(profile, "firsts", name)
	end

	local definition = Funnels.Get(name)

	if definition ~= nil and number == #definition.steps then
		self:Close(player, name)
	end

	return ok
end

-- Any funnel's step, by the funnel's kind. values are custom fields 1 to 3.
function FunnelService.Step(self: FunnelService, player: Player, name: string, key: string, values: { any }?, sessionId: string?): boolean
	local kind = Funnels.KindOf(name)

	if kind == "Onboarding" then
		return self:Onboard(player, key, values)
	elseif kind == "Once" then
		return self:_once(player, name, key)
	elseif kind == nil then
		studioWarn(("unknown funnel %q"):format(tostring(name)))
		return false
	end

	return self:_recurring(player, name, key, values, sessionId)
end

-- "Payer" once the player has bought anything with Robux, "Non-payer" before.
local function payerOf(profile: any): string?
	if profile == nil then
		return nil
	end

	return if profile.Methods.Purchases:HasPaid() then "Payer" else "Non-payer"
end

-- A step the client reports (ReportFunnelStep). Refused unless the funnel marks it client.
function FunnelService.ClientStep(self: FunnelService, player: Player, name: string, key: string): boolean
	if not Funnels.IsClientStep(name, key) then
		return false
	end

	local values = if name == "Shop" and key == "opened" then { payerOf(self:_profileOf(player)) } else nil

	return self:Step(player, name, key, values)
end

function FunnelService._played(self: FunnelService, player: Player): number
	local visit = self.visits[player]

	return if visit ~= nil then visit.baseSeconds + (os.clock() - visit.joinedAt) else 0
end

-- Writes the time played so far back to the profile; ProfileStore saves it with the session.
function FunnelService.SavePlaytime(self: FunnelService, player: Player)
	local profile = self:_profileOf(player)

	if profile ~= nil and profile:IsActive() and self.visits[player] ~= nil then
		profile.Methods.Analytics:SetPlayedSeconds(math.floor(self:_played(player)))
	end
end

-- Every Playtime step the player's total has passed, then a timer for the next.
function FunnelService._playtime(self: FunnelService, player: Player)
	local visit = self.visits[player]
	local profile = self:_profileOf(player)
	local definition = Funnels.Get(PLAYTIME)

	if visit == nil or profile == nil or definition == nil or not isNew(profile) or player.Parent ~= Players then
		return
	end

	visit.timer = nil

	local played = self:_played(player) / 60

	for _, step in definition.steps do
		if analyticsOf(profile).once[PLAYTIME .. "/" .. step.key] ~= nil then
			continue
		end

		local minutes = step.minutes or 0

		if played < minutes then
			visit.timer = TickClock.Delay((minutes - played) * 60 + 1, function()
				self:_playtime(player)
			end)

			return
		end

		self:_once(player, PLAYTIME, step.key)
	end
end

-- Every one-time step the profile shows reached but not yet sent, in order, then the playtime
-- timer. Runs on each join; safe to run again at any time.
function FunnelService.CatchUp(self: FunnelService, player: Player)
	local profile = self:_profileOf(player)
	local definition = Funnels.Get("Onboarding")

	if profile == nil or definition == nil or not isNew(profile) then
		return
	end

	for _, step in definition.steps do
		if analyticsOf(profile).onboarding[step.key] == nil and reached(profile.Data, step.key) then
			self:Onboard(player, step.key)
		end
	end

	local visit = self.visits[player]

	if visit ~= nil and visit.timer ~= nil then
		TickClock.Cancel(visit.timer)
		visit.timer = nil
	end

	self:_playtime(player)
end

-- A profile loaded: a fresh one is given its ticket, the visit's clock starts, and a new
-- player's steps catch up.
function FunnelService.Arrived(self: FunnelService, player: Player, profile: any)
	local record = analyticsOf(profile)

	if AnalyticsSender.Active() and record.since == 0 and looksFresh(profile.Data) then
		profile.Methods.Analytics:SetSince(os.time())
	end

	self.visits[player] = { joinedAt = os.clock(), baseSeconds = record.playedSeconds, timer = nil }
	self:CatchUp(player)
end

function FunnelService.Clear(self: FunnelService, player: Player)
	local visit = self.visits[player]

	if visit ~= nil and visit.timer ~= nil then
		TickClock.Cancel(visit.timer)
	end

	self:SavePlaytime(player)
	self.visits[player] = nil
	self.sessions[player] = nil
	self.sender:Clear(player)
end

function FunnelService.Each(self: FunnelService): { Player }
	local players = {}

	for player in self.visits do
		table.insert(players, player)
	end

	return players
end

return FunnelService
