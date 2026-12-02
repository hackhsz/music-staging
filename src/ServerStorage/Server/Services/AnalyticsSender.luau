--!strict
-- The one way to Roblox Analytics: every funnel step, economy, progression and custom event goes
-- out here, inside one budget (AB Testing Place's FunnelService budget and recorder, shared).
--
-- THE BUDGET. Roblox allows 120 + 20 x CCU events a minute across every kind. This server spends
-- at most Budget.ServerShare of it, bursting to half a minute's worth, and each player's own
-- recurring events at most PlayerPerMinute. Take answers whether a send fits; Later queues a
-- send that must not be lost and drains the queue once a second.
--
-- NOT IN STUDIO. A Studio session sends nothing. With the Workspace attribute AnalyticsInStudio
-- set before a playtest, everything runs against a recorder instead: each call is printed and
-- kept in Recorded, and Roblox is never called.
local AnalyticsService = game:GetService("AnalyticsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local TickClock = require(ReplicatedStorage:WaitForChild("Shared").Utility.TickClock)

local STUDIO_ATTRIBUTE = "AnalyticsInStudio"
local MAX_FIELD = 50
local MAX_RECORDED = 500
local FIELD_KEYS = {
	Enum.AnalyticsCustomFieldKeys.CustomField01.Name,
	Enum.AnalyticsCustomFieldKeys.CustomField02.Name,
	Enum.AnalyticsCustomFieldKeys.CustomField03.Name,
}

type Bucket = { tokens: number, at: number }
type Pending = { player: Player, id: string, run: () -> () }
type Fields = {
	serverBucket: Bucket,
	playerBuckets: { [Player]: Bucket },
	queue: { Pending },
	queued: { [Player]: { [string]: boolean } },
	draining: any?,
	dropped: { [string]: number },
	summary: any?,
	stats: { sent: number, failed: number, dropped: number },
	Recorded: { { method: string, line: string, at: number } },
}

local AnalyticsSender = {}
AnalyticsSender.__index = AnalyticsSender

AnalyticsSender.Budget = {
	-- The part of Roblox's 120 + 20 x CCU a minute this server may spend.
	ServerShare = 0.5,
	-- Recurring events one player may send a minute, and the most at once.
	PlayerPerMinute = 10,
	PlayerBurst = 10,
	-- Seconds between the summary lines of dropped events.
	SummaryEvery = 30,
}

export type AnalyticsSender = typeof(setmetatable({} :: Fields, AnalyticsSender))

function AnalyticsSender.new(): AnalyticsSender
	return setmetatable({
		serverBucket = { tokens = -1, at = 0 },
		playerBuckets = {},
		queue = {},
		queued = {},
		draining = nil,
		dropped = {},
		summary = nil,
		stats = { sent = 0, failed = 0, dropped = 0 },
		Recorded = {},
	} :: Fields, AnalyticsSender)
end

function AnalyticsSender.Testing(): boolean
	return RunService:IsStudio() and Workspace:GetAttribute(STUDIO_ATTRIBUTE) == true
end

-- Whether this server sends: always live, in Studio only under the recorder.
function AnalyticsSender.Active(): boolean
	return not RunService:IsStudio() or AnalyticsSender.Testing()
end

-- { "a", "b" } becomes { CustomField01 = "a", CustomField02 = "b" }; nil for none.
function AnalyticsSender.Fields(values: { any }?): { [string]: string }?
	if type(values) ~= "table" then
		return nil
	end

	local fields = nil

	for index, key in FIELD_KEYS do
		local value = values[index]

		if value ~= nil and value ~= "" then
			fields = fields or {}
			fields[key] = string.sub(tostring(value), 1, MAX_FIELD)
		end
	end

	return fields
end

local function describe(method: string, args: any): string
	local parts = { method }

	for index = 1, args.n or #args do
		local value = args[index]

		if typeof(value) == "Instance" then
			table.insert(parts, value.Name)
		elseif typeof(value) == "EnumItem" then
			table.insert(parts, value.Name)
		elseif type(value) == "table" then
			local fields = {}

			for _, key in FIELD_KEYS do
				if value[key] ~= nil then
					table.insert(fields, value[key])
				end
			end

			table.insert(parts, "[" .. table.concat(fields, ", ") .. "]")
		elseif value ~= nil then
			table.insert(parts, tostring(value))
		end
	end

	return table.concat(parts, " ")
end

-- AnalyticsService[method](...). True when Roblox took it, or the recorder did.
function AnalyticsSender.Send(self: AnalyticsSender, method: string, ...: any): boolean
	if RunService:IsStudio() then
		if not AnalyticsSender.Testing() then
			return false
		end

		local line = describe(method, table.pack(...))

		table.insert(self.Recorded, { method = method, line = line, at = os.clock() })

		if #self.Recorded > MAX_RECORDED then
			table.remove(self.Recorded, 1)
		end

		self.stats.sent += 1
		print("[DanceDanceStep][Analytics] " .. line)

		return true
	end

	local ok, err = pcall((AnalyticsService :: any)[method], AnalyticsService, ...)

	if ok then
		self.stats.sent += 1
	else
		self.stats.failed += 1
		warn(("[DanceDanceStep] %s failed: %s"):format(method, tostring(err)))
	end

	return ok
end

local function serverPerMinute(): number
	return (120 + 20 * #Players:GetPlayers()) * AnalyticsSender.Budget.ServerShare
end

-- Topped up to now; full the first time it is seen.
local function refill(bucket: Bucket, perMinute: number, burst: number, now: number)
	if bucket.tokens < 0 then
		bucket.tokens = burst
	else
		bucket.tokens = math.min(burst, bucket.tokens + (now - bucket.at) * perMinute / 60)
	end

	bucket.at = now
end

-- A token from the server's share, and from the player's own when one is given; both or
-- neither. reserve tokens are left in each bucket, so a lower-priority send never takes the
-- last ones a funnel step needs.
function AnalyticsSender.Take(self: AnalyticsSender, player: Player?, reserve: number?): boolean
	local budget = AnalyticsSender.Budget
	local now = os.clock()
	local perMinute = serverPerMinute()

	refill(self.serverBucket, perMinute, perMinute / 2, now)

	local own: Bucket? = nil

	if player ~= nil then
		own = self.playerBuckets[player]

		if own == nil then
			own = { tokens = -1, at = 0 }
			self.playerBuckets[player] = own
		end

		refill(own :: Bucket, budget.PlayerPerMinute, budget.PlayerBurst, now)
	end

	local floor = 1 + (reserve or 0)

	if self.serverBucket.tokens < floor or (own ~= nil and own.tokens < floor) then
		return false
	end

	self.serverBucket.tokens -= 1

	if own ~= nil then
		own.tokens -= 1
	end

	return true
end

-- Counts a send the budget had no room for; one summary line every SummaryEvery seconds.
function AnalyticsSender.Drop(self: AnalyticsSender, what: string)
	self.stats.dropped += 1
	self.dropped[what] = (self.dropped[what] or 0) + 1

	if self.summary ~= nil then
		return
	end

	self.summary = TickClock.Delay(AnalyticsSender.Budget.SummaryEvery, function()
		self.summary = nil

		local parts = {}

		for each, count in self.dropped do
			table.insert(parts, ("%s x%d"):format(each, count))
		end

		table.clear(self.dropped)
		table.sort(parts)
		warn("[DanceDanceStep] Analytics over budget, dropped: " .. table.concat(parts, ", "))
	end)
end

function AnalyticsSender._drain(self: AnalyticsSender)
	while #self.queue > 0 do
		local entry = self.queue[1]

		if entry.player.Parent ~= Players then
			table.remove(self.queue, 1)
		elseif self:Take(nil) then
			table.remove(self.queue, 1)

			local marks = self.queued[entry.player]

			if marks ~= nil then
				marks[entry.id] = nil
			end

			entry.run()
		else
			return
		end
	end

	if self.draining ~= nil then
		TickClock.Cancel(self.draining)
		self.draining = nil
	end
end

-- Runs run now when the server's share has room and nothing waits, or queues it behind the
-- others, drained once a second. A send already queued under id is not queued twice.
function AnalyticsSender.Later(self: AnalyticsSender, player: Player, id: string, run: () -> ())
	local marks = self.queued[player]

	if marks ~= nil and marks[id] then
		return
	end

	if #self.queue == 0 and self:Take(nil) then
		run()
		return
	end

	self.queued[player] = marks or {}
	self.queued[player][id] = true
	table.insert(self.queue, { player = player, id = id, run = run })

	if self.draining == nil then
		self.draining = TickClock.Every(1, function()
			self:_drain()
		end)
	end
end

function AnalyticsSender.Clear(self: AnalyticsSender, player: Player)
	self.playerBuckets[player] = nil
	self.queued[player] = nil
end

-- What this server has sent, failed, dropped and queued, for the console or a test.
function AnalyticsSender.GetStats(self: AnalyticsSender): { [string]: any }
	return {
		sent = self.stats.sent,
		failed = self.stats.failed,
		dropped = self.stats.dropped,
		queued = #self.queue,
		serverTokens = self.serverBucket.tokens,
		serverPerMinute = serverPerMinute(),
	}
end

return AnalyticsSender
