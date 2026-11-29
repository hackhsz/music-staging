--!strict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local RemoteContract = require(Shared:WaitForChild("Network"):WaitForChild("RemoteContract"))

local KINDS = { string = true, number = true, boolean = true, table = true, any = true }

local function expect(actual: any, wanted: any, what: string)
	assert(actual == wanted, string.format("%s: expected %s, got %s", what, tostring(wanted), tostring(actual)))
end

return {
	["every event is named after its key and every ask has a rate limit and typed keys"] = function()
		for key, event in RemoteContract.Events :: { [string]: any } do
			expect(event.name, key, key .. " name")

			if event.direction == "client_to_server" then
				assert(type(event.rateLimitPerSecond) == "number" and event.rateLimitPerSecond > 0, key .. " has no rate limit")

				for field, spec in event.payload do
					assert(type(field) == "string", key .. " lists a key by position, not by name")
					assert(KINDS[(string.gsub(spec, "%?$", ""))], `{key}.{field} has an unknown type {spec}`)
				end
			else
				expect(event.direction, "server_to_client", key .. " direction")
			end
		end
	end,

	["a matching payload passes and extra keys are ignored"] = function()
		expect(RemoteContract.validate("RequestSong", { songId = "our-hearts", extra = 1 }), true, "song request")
		expect(RemoteContract.validate("ReportArrival", { x = 1, y = 2, t = 3.5 }), true, "optional keys left out")
		expect(RemoteContract.validate("SetPlayerSetting", { settingId = "music", value = false }), true, "any value")
	end,

	["a missing or wrongly typed key is refused, and says which"] = function()
		local ok, reason = RemoteContract.validate("RequestSong", {})
		expect(ok, false, "missing song")
		expect(reason, "missing_songId", "missing reason")

		ok, reason = RemoteContract.validate("RequestSong", { songId = 7 })
		expect(ok, false, "numeric song id")
		expect(reason, "bad_songId", "bad reason")

		expect((RemoteContract.validate("RequestPause", { paused = "yes" })), false, "optional key with the wrong type")
	end,

	["a number must be finite"] = function()
		local nan = 0 / 0

		expect((RemoteContract.validate("ClaimPassTier", { tier = nan, row = "free" })), false, "NaN tier")
		expect((RemoteContract.validate("ClaimPassTier", { tier = math.huge, row = "free" })), false, "infinite tier")
		expect((RemoteContract.validate("ReportArrival", { x = 1, y = 1, t = 1, p = -math.huge })), false, "infinite press")
		expect((RemoteContract.validate("ClaimPassTier", { tier = 3, row = "free" })), true, "finite tier")
	end,

	["a bare ask with no keys passes, anything that is not a table does not"] = function()
		expect((RemoteContract.validate("RequestRestart", nil)), true, "nil payload")
		expect((RemoteContract.validate("RequestParty", nil)), true, "all keys optional")
		expect((RemoteContract.validate("ReturnToHub", "go")), false, "string payload")
		expect((RemoteContract.validate("HitResult", {})), false, "a server_to_client event")
		expect((RemoteContract.validate("Nope", {})), false, "an unknown event")
	end,
}
