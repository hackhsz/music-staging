--!strict
-- Today's challenges (daily: the day, its progress and the challenges paid) and the streak of
-- days with a finished song. Which challenges a day rolls and what they pay are RewardService's.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Catalogs = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Catalogs")
local DailyChallenges = require(Catalogs:WaitForChild("DailyChallenges"))

local Daily = {}

function Daily.Get(self: any): any
	return self:Get("daily")
end

function Daily.Reset(self: any, dayKey: number): boolean
	return self:Set("daily", { key = dayKey, progress = DailyChallenges.emptyProgress(), rewarded = {} })
end

function Daily.Advance(self: any, summary: any)
	self:Update({ "daily", "progress" }, function(progress: any)
		return DailyChallenges.advance(if type(progress) == "table" then progress else nil, summary)
	end)
end

function Daily.MarkRewarded(self: any, challengeId: string): boolean
	return self:Set({ "daily", "rewarded", challengeId }, true)
end

-- Today joins the streak: one more day if yesterday was in it, a fresh streak of one if not.
function Daily.ExtendStreak(self: any, today: number)
	self:Update("streak", function(streak: any)
		streak = if type(streak) == "table" then streak else { lastDay = -1, days = 0 }

		if streak.lastDay ~= today then
			streak.days = if streak.lastDay == today - 1 then streak.days + 1 else 1
			streak.lastDay = today
		end

		return streak
	end)
end

return Daily
