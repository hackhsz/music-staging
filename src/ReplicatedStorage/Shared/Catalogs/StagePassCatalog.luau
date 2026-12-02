--!strict
-- The season reward track (Stage Pass): finished songs earn points, points climb tiers, and
-- each tier has a free reward and a pass reward. Looks only; nothing here changes a score.
local StagePassCatalog = {}

export type Reward = { kind: string, amount: number?, cosmeticId: string? }
export type Tier = { free: Reward, pass: Reward }
export type State = { season: string, points: number, claimedFree: { [string]: boolean }, claimedPass: { [string]: boolean }, passOwned: boolean }
export type Season = { id: string, name: string, startUtc: number, weeks: number }
export type Current = { id: string, name: string, startUtc: number, endsUtc: number, weeks: number, cycle: number }

local WEEK_SECONDS = 7 * 86400

-- In start order. A season that ends before the next one starts runs again as a fresh season
-- of the same length and rewards (id "<id>-2", "-3"...), so the pass never stops between
-- seasons; points and claims start over each time.
StagePassCatalog.Seasons = {
	{ id = "blooming-sky", name = "BLOOMING SKY", startUtc = 1794787200, weeks = 4 },
} :: { Season }
StagePassCatalog.PointsPerSong = 20
StagePassCatalog.PointsPerTier = 200
StagePassCatalog.Rows = { free = true, pass = true } :: { [string]: boolean }

local function coins(amount: number): Reward
	return { kind = "coins", amount = amount }
end

local function cosmetic(id: string): Reward
	return { kind = "cosmetic", cosmeticId = id }
end

StagePassCatalog.Tiers = {
	{ free = coins(50), pass = cosmetic("mint-wand-001") },
	{ free = coins(50), pass = coins(150) },
	{ free = cosmetic("hype-dance-001"), pass = cosmetic("candy-hairpin-001") },
	{ free = coins(75), pass = cosmetic("petal-trail-001") },
	{ free = coins(75), pass = coins(200) },
	{ free = cosmetic("heart-pose-001"), pass = cosmetic("sunset-wand-001") },
	{ free = coins(100), pass = cosmetic("spin-emote-001") },
	{ free = coins(100), pass = coins(250) },
	{ free = cosmetic("star-entrance-001"), pass = cosmetic("midnight-wand-001") },
	{ free = coins(125), pass = cosmetic("crown-pose-001") },
	{ free = coins(125), pass = coins(300) },
	{ free = coins(150), pass = cosmetic("starlight-aura-001") },
	{ free = coins(150), pass = cosmetic("spotlight-entrance-001") },
	{ free = coins(175), pass = coins(400) },
	{ free = coins(200), pass = cosmetic("gold-wand-001") },
} :: { Tier }

-- The season on at now: the last one started, or its repeat. Before the first season starts,
-- the first one.
function StagePassCatalog.seasonAt(now: number): Current
	local seasons = StagePassCatalog.Seasons
	local index = 1

	for at, season in seasons do
		if season.startUtc <= now then
			index = at
		end
	end

	local season = seasons[index]
	local following = seasons[index + 1]
	local length = season.weeks * WEEK_SECONDS
	local cycle = math.max(0, math.floor((now - season.startUtc) / length))
	local startUtc = season.startUtc + cycle * length
	local endsUtc = startUtc + length

	if following ~= nil then
		endsUtc = math.min(endsUtc, following.startUtc)
	end

	return {
		id = if cycle == 0 then season.id else ("%s-%d"):format(season.id, cycle + 1),
		name = season.name,
		startUtc = startUtc,
		endsUtc = endsUtc,
		weeks = season.weeks,
		cycle = cycle,
	}
end

function StagePassCatalog.weekOf(now: number): number
	local season = StagePassCatalog.seasonAt(now)
	local week = math.floor((now - season.startUtc) / WEEK_SECONDS) + 1

	return math.clamp(week, 1, season.weeks)
end

function StagePassCatalog.endsUtc(now: number): number
	return StagePassCatalog.seasonAt(now).endsUtc
end

function StagePassCatalog.tierFor(points: number): number
	return math.clamp(math.floor(points / StagePassCatalog.PointsPerTier), 0, #StagePassCatalog.Tiers)
end

-- A profile's pass state for the season on at now; a state from an earlier season starts over.
function StagePassCatalog.fresh(now: number): State
	return { season = StagePassCatalog.seasonAt(now).id, points = 0, claimedFree = {}, claimedPass = {}, passOwned = false }
end

function StagePassCatalog.normalize(state: any, now: number): State
	if type(state) ~= "table" or state.season ~= StagePassCatalog.seasonAt(now).id then
		return StagePassCatalog.fresh(now)
	end

	state.points = math.max(tonumber(state.points) or 0, 0)
	state.claimedFree = if type(state.claimedFree) == "table" then state.claimedFree else {}
	state.claimedPass = if type(state.claimedPass) == "table" then state.claimedPass else {}
	state.passOwned = state.passOwned == true

	return state
end

-- Why a claim is refused, or nil when it may go ahead.
function StagePassCatalog.claimProblem(state: State, tier: number, row: string): string?
	if StagePassCatalog.Rows[row] ~= true or StagePassCatalog.Tiers[tier] == nil then
		return "unknown_tier"
	end

	if tier > StagePassCatalog.tierFor(state.points) then
		return "not_reached"
	end

	if row == "pass" and not state.passOwned then
		return "pass_locked"
	end

	local claimed = if row == "free" then state.claimedFree else state.claimedPass

	if claimed[tostring(tier)] then
		return "already_claimed"
	end

	return nil
end

-- What the client draws: the season line, progress and every tier with its two states.
function StagePassCatalog.snapshot(state: State, now: number): { [string]: any }
	local reached = StagePassCatalog.tierFor(state.points)
	local tiers = {}

	for index, tier in StagePassCatalog.Tiers do
		local key = tostring(index)

		table.insert(tiers, {
			tier = index,
			free = tier.free,
			pass = tier.pass,
			freeState = if state.claimedFree[key] then "claimed" elseif index <= reached then "ready" else "locked",
			passState = if state.claimedPass[key] then "claimed"
				elseif not state.passOwned then "pass"
				elseif index <= reached then "ready"
				else "locked",
		})
	end

	local season = StagePassCatalog.seasonAt(now)

	return {
		seasonName = season.name,
		week = StagePassCatalog.weekOf(now),
		weeks = season.weeks,
		endsUtc = season.endsUtc,
		points = state.points,
		tier = reached,
		pointsPerTier = StagePassCatalog.PointsPerTier,
		pointsPerSong = StagePassCatalog.PointsPerSong,
		passOwned = state.passOwned,
		tiers = tiers,
	}
end

return StagePassCatalog
