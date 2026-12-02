--!strict
-- The achievements the player has unlocked, by id. What an achievement pays is RewardService's.
local Achievements = {}

function Achievements.Has(self: any, achievementId: string): boolean
	return self:Get({ "achievements", achievementId }) == true
end

-- True when it was not unlocked before.
function Achievements.Unlock(self: any, achievementId: string): boolean
	if Achievements.Has(self, achievementId) then
		return false
	end

	return self:Set({ "achievements", achievementId }, true)
end

return Achievements
