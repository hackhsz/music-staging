--!strict
-- One-time rewards taken (claimedRewards) and when each repeatable one may be taken again
-- (rewardCooldowns), both by reward id.
local Claims = {}

function Claims.IsClaimed(self: any, rewardId: string): boolean
	return self:Get({ "claimedRewards", rewardId }) == true
end

function Claims.MarkClaimed(self: any, rewardId: string): boolean
	return self:Set({ "claimedRewards", rewardId }, true)
end

-- Unix seconds, 0 when it was never taken.
function Claims.CooldownUntil(self: any, rewardId: string): number
	return tonumber(self:Get({ "rewardCooldowns", rewardId })) or 0
end

function Claims.SetCooldown(self: any, rewardId: string, untilTime: number): boolean
	return self:Set({ "rewardCooldowns", rewardId }, untilTime)
end

return Claims
