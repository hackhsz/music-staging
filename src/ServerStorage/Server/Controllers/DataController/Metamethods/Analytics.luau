--!strict
-- What Core/Analytics has reported, kept private: when this player first came (0 for players from
-- before the funnels shipped), the one-time funnel steps Roblox has taken (onboarding, once), the
-- funnels opened for the first time (firsts), and the seconds played across every visit.
local ROOT = "analytics"
local GROUPS = { "onboarding", "once", "firsts" }

local Analytics = {}

-- The record, made whole and read-only.
function Analytics.Record(self: any): any
	if type(self:GetPrivate(ROOT)) ~= "table" then
		self:SetPrivate(ROOT, {})
	end

	for _, group in GROUPS do
		if type(self:GetPrivate({ ROOT, group })) ~= "table" then
			self:SetPrivate({ ROOT, group }, {})
		end
	end

	for _, key in { "since", "playedSeconds" } do
		local value = self:GetPrivate({ ROOT, key })

		if type(value) ~= "number" then
			self:SetPrivate({ ROOT, key }, tonumber(value) or 0)
		end
	end

	return self:GetPrivate(ROOT)
end

-- A step or funnel reported: group is "onboarding", "once" or "firsts".
function Analytics.Stamp(self: any, group: string, key: string, at: number)
	Analytics.Record(self)
	self:SetPrivate({ ROOT, group, key }, at)
end

function Analytics.SetSince(self: any, at: number)
	Analytics.Record(self)
	self:SetPrivate({ ROOT, "since" }, at)
end

function Analytics.SetPlayedSeconds(self: any, seconds: number)
	Analytics.Record(self)
	self:SetPrivate({ ROOT, "playedSeconds" }, seconds)
end

return Analytics
