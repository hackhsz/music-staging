local RunService = game:GetService("RunService")
local Util = require(script.Shared:WaitForChild("Util"))

if RunService:IsServer() == false then
	error("Cmdr server module is somehow running on a client!")
end

local Cmdr do
	Cmdr = setmetatable({
		ReplicatedRoot = nil;
		RemoteFunction = nil;
		RemoteEvent = nil;
		Util = Util;
		DefaultCommandsFolder = script.BuiltInCommands;
	}, {
		__index = function (self, k)
			local r = self.Registry[k]
			if r and type(r) == "function" then
				return function (_, ...)
					return r(self.Registry, ...)
				end
			end
		end
	})

	Cmdr.Registry = require(script.Shared.Registry)(Cmdr)
	Cmdr.Dispatcher = require(script.Shared.Dispatcher)(Cmdr)

	require(script.Initialize)(Cmdr)
end

-- A budget per player on command invocations, checked BEFORE the text is
-- parsed: parsing runs ahead of the permission check, so without this any
-- player could make the server parse 100k characters as often as they liked
-- (anime-bosses 2026-11-01). Studio is not limited.
local INVOKE_RATE = 2 -- per second
local INVOKE_BURST = 5
local InvokeBuckets = {}

game:GetService("Players").PlayerRemoving:Connect(function(player)
	InvokeBuckets[player] = nil
end)

local function AllowInvoke(player)
	if RunService:IsStudio() then
		return true
	end

	local now = os.clock()
	local bucket = InvokeBuckets[player]

	if bucket == nil then
		bucket = {Tokens = INVOKE_BURST, At = now}
		InvokeBuckets[player] = bucket
	else
		bucket.Tokens = math.min(INVOKE_BURST, bucket.Tokens + (now - bucket.At) * INVOKE_RATE)
		bucket.At = now
	end

	if bucket.Tokens < 1 then
		return false
	end

	bucket.Tokens -= 1

	return true
end

-- Handle command invocations from the clients.
Cmdr.RemoteFunction.OnServerInvoke = function (player, text, options)
	if type(text) ~= "string" then
		return "Invalid input"
	end

	if #text > 100_000 then
		return "Input too long"
	end

	if not AllowInvoke(player) then
		return "Slow down."
	end

	return Cmdr.Dispatcher:EvaluateAndRun(text, player, options)
end

return Cmdr