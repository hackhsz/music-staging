--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)

-- state: "progress", "claim" (finished, reward waiting) or "done" (reward paid).
export type DailyQuest = {
	id: string,
	name: string,
	icon: string,
	progress: string,
	fraction: number,
	reward: string,
	state: string,
}
export type Today = { done: string, coins: string, streak: string, lit: number, bonus: string }
-- state: "earned", "progress" or "locked".
export type Achievement = {
	id: string,
	name: string,
	goal: string,
	progress: string,
	fraction: number,
	reward: string,
	rewardIcon: string?,
	badge: string,
	state: string,
}
export type Level = { level: number, name: string, maxed: boolean, into: number, need: number }

-- nil until the controller sends it, so the designer's window shows as authored.
export type Values = {
	Tab: Fusion.Value<number>,
	Daily: Fusion.Value<{ DailyQuest }?>,
	Achievements: Fusion.Value<{ Achievement }?>,
	Today: Fusion.Value<Today?>,
	Level: Fusion.Value<Level?>,
	ResetText: Fusion.Value<string?>,
	Picked: Fusion.Value<string?>,
	-- The achievement in the detail card: the picked one, else the closest to done, else the last.
	Shown: Fusion.Computed<Achievement?>,
}

local Values = {}

local function nextUp(achievements: { Achievement }): Achievement?
	local best: Achievement? = nil

	for _, achievement in achievements do
		if achievement.state ~= "earned" and (best == nil or achievement.fraction > best.fraction) then
			best = achievement
		end
	end

	return best or achievements[#achievements]
end

function Values.new(scope: Fusion.Scope<typeof(Fusion)>): Values
	local achievements = scope:Value(nil :: { Achievement }?)
	local picked = scope:Value(nil :: string?)

	return {
		Tab = scope:Value(1),
		Daily = scope:Value(nil :: { DailyQuest }?),
		Achievements = achievements,
		Today = scope:Value(nil :: Today?),
		Level = scope:Value(nil :: Level?),
		ResetText = scope:Value(nil :: string?),
		Picked = picked,
		Shown = scope:Computed(function(use): Achievement?
			local list = use(achievements)

			if list == nil then
				return nil
			end

			local id = use(picked)

			for _, achievement in list do
				if achievement.id == id then
					return achievement
				end
			end

			return nextUp(list)
		end),
	}
end

return Values
