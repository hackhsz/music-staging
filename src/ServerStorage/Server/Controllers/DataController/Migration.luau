--!strict
-- Brings a loaded profile up to the current schema, and brings over a player's profile from the
-- store used before ProfileStore. Both run before the profile is replicated, so they write the
-- saved table directly; anything after that goes through the profile's methods.
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Server = ServerStorage:WaitForChild("Server")
local OnboardingCatalog = require(Shared:WaitForChild("Catalogs"):WaitForChild("OnboardingCatalog"))
local DataStoreRetry = require(Server.Services.DataStoreRetry)
local Template = require(script.Parent.Template)

-- Version 3 added onboarding; anyone who had played before it skips the lesson.
local ONBOARDING_SCHEMA_VERSION = 3
-- The store before ProfileStore held raw tables under the same keys.
local V1_STORE = "DanceDanceStepProfilesV1"
local MAX_RETRIES = 4
local RETRY_OPTIONS: DataStoreRetry.Options = {
	attempts = MAX_RETRIES,
	baseDelaySeconds = 0.5,
	waitAfterFinalFailure = true,
}

local Migration = {}

function Migration.DeepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end

	local copy = {}

	for key, child in value do
		copy[key] = Migration.DeepCopy(child)
	end

	return copy
end

local function mergeDefaults(profile: any, defaults: any)
	for key, value in defaults do
		if profile[key] == nil then
			profile[key] = Migration.DeepCopy(value)
		elseif type(value) == "table" and type(profile[key]) == "table" then
			mergeDefaults(profile[key], value)
		end
	end
end

function Migration.Migrate(profile: any)
	profile.schemaVersion = tonumber(profile.schemaVersion) or 0

	local played = type(profile.stats) == "table" and (tonumber(profile.stats.songsCompleted) or 0) > 0

	local onboarding = profile.onboarding
	-- An early cut of the onboarding saved walkthroughDone in place of the done list.
	local walkedThrough = type(onboarding) == "table" and onboarding.walkthroughDone == true

	if (profile.schemaVersion < ONBOARDING_SCHEMA_VERSION and onboarding == nil and played) or walkedThrough then
		local done = { [OnboardingCatalog.TimingCheck.id] = true }

		for _, tip in OnboardingCatalog.Tips do
			done[tip.id] = true
		end

		local logged = if type(onboarding) == "table" then onboarding.funnelLogged else nil

		profile.onboarding = { tutorialDone = true, drillsPassed = 0, giftPaid = true, done = done, funnelLogged = logged }
	elseif type(onboarding) == "table" then
		onboarding.walkthroughDone = nil
	end

	-- A profile from before stages has nothing to reveal for the ranks it already holds, but
	-- its older charts now pay half, so the notice for its rank still shows once.
	if profile.stageRevealSeen == nil then
		profile.stageRevealSeen = math.max(tonumber(profile.rank) or 1, 1)
		profile.stageNoticeSeen = profile.stageRevealSeen - 1
	end

	mergeDefaults(profile, Template.Default)

	-- The onboarding funnel's steps were logged in the onboarding record before analytics had one.
	if type(profile.onboarding.funnelLogged) == "table" then
		for step in profile.onboarding.funnelLogged do
			profile.analytics.onboarding[step] = profile.analytics.onboarding[step] or 0
		end
	end

	profile.onboarding.funnelLogged = nil
	profile.schemaVersion = Template.SchemaVersion
end

-- A table read from another DataStore: ok = false when the read failed, so an import waits for
-- the next join instead of being marked done with nothing in it.
function Migration.ReadStore(storeName: string, key: string): (boolean, any)
	local ok, result = DataStoreRetry.run(Enum.DataStoreRequestType.GetAsync, RETRY_OPTIONS, function()
		return DataStoreService:GetDataStore(storeName):GetAsync(key)
	end)

	if not ok then
		warn(("[DanceDanceStep] DataStore read failed after %d attempts: %s"):format(MAX_RETRIES, tostring(result)))
	end

	return ok, if ok and type(result) == "table" then result else nil
end

-- Replaces the session's data with the player's profile from the old store, once. A failed read
-- leaves the flag unset and the caller ends the session, so a later join tries again rather than
-- playing on and having the import overwrite that progress.
function Migration.ImportV1(player: Player, data: any): boolean
	if data.v1Imported == true then
		return true
	end

	local ok, result = Migration.ReadStore(V1_STORE, tostring(player.UserId))

	if not ok then
		return false
	end

	if result ~= nil then
		table.clear(data)

		for key, value in result do
			data[key] = value
		end
	end

	data.v1Imported = true

	return true
end

return Migration
