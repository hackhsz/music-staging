-- Each player's input-latency offset: the calibration they set, clamped, saved and sent
-- back to them.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Server = ServerStorage:WaitForChild("Server")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Timing = require(Shared:WaitForChild("Core"):WaitForChild("Timing"))
local NetworkController = require(Server.Network.NetworkController)
local Context = require(script.Parent.Context)

local getBackend = Context.getBackend
local getProfile = Context.getProfile

local timingOffsets = {}

local function getTimingOffsetState(player: Player)
	local entry = timingOffsets[player]

	if entry == nil then
		entry = {
			offset = 0,
			calibrated = false,
			profileChecked = false,
		}
		timingOffsets[player] = entry
	end

	if not entry.profileChecked then
		local profile = getProfile(player)

		if profile ~= nil then
			entry.profileChecked = true

			local settings = type(profile.settings) == "table" and profile.settings or nil

			-- Restore a player-calibrated offset; never clobber an offset the
			-- player already set this session.
			if settings ~= nil and settings.timingOffsetCalibrated == true and not entry.calibrated then
				entry.offset = math.clamp(tonumber(settings.timingOffsetSeconds) or 0, -Timing.MaxTimingOffsetSeconds, Timing.MaxTimingOffsetSeconds)
				entry.calibrated = true
			end
		end
	end

	return entry
end

local function syncTimingOffset(player: Player)
	local entry = getTimingOffsetState(player)

	NetworkController.SendTo(player, "TimingOffsetSync", {
		offsetSeconds = entry.offset,
		calibrated = entry.calibrated,
	})
end

local function set(player: Player, payload: any)
	local offset = tonumber(payload.offsetSeconds)

	if offset == nil or offset ~= offset then
		return
	end

	offset = math.clamp(offset, -Timing.MaxTimingOffsetSeconds, Timing.MaxTimingOffsetSeconds)

	local entry = getTimingOffsetState(player)

	if payload.deviceDefault == true then
		-- Device defaults never override a saved or manual calibration.
		if not entry.calibrated then
			entry.offset = offset
		end
	else
		entry.offset = offset
		entry.calibrated = true

		local profile = getProfile(player)

		if profile ~= nil then
			if type(profile.settings) ~= "table" then
				profile.settings = {}
			end

			profile.settings.timingOffsetSeconds = entry.offset
			profile.settings.timingOffsetCalibrated = true
			getBackend().PlayerData:markDirty(player)
		end
	end

	syncTimingOffset(player)
end

local function clear(player: Player)
	timingOffsets[player] = nil
end

return {
	timingOffsets = timingOffsets,
	getTimingOffsetState = getTimingOffsetState,
	syncTimingOffset = syncTimingOffset,
	set = set,
	clear = clear,
}
