--!strict
-- The first-join lesson and what follows it: the drills passed, whether the lesson is done and
-- its gift paid, and the OnboardingCatalog steps done (the timing check and each tip).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Catalogs = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Catalogs")
local OnboardingCatalog = require(Catalogs:WaitForChild("OnboardingCatalog"))

local ROOT = "onboarding"

local Onboarding = {}

-- The record, read-only, or nil on a profile without one.
function Onboarding.Get(self: any): any
	local onboarding = self:Get(ROOT)

	return if type(onboarding) == "table" then onboarding else nil
end

function Onboarding.MarkDrillPassed(self: any, drill: number): boolean
	return self:Set({ ROOT, "drillsPassed" }, drill)
end

function Onboarding.MarkTutorialDone(self: any): boolean
	return self:Set({ ROOT, "tutorialDone" }, true)
end

function Onboarding.MarkGiftPaid(self: any): boolean
	return self:Set({ ROOT, "giftPaid" }, true)
end

-- True when it was not done before.
function Onboarding.MarkDone(self: any, stepId: string): boolean
	if self:Get({ ROOT, "done", stepId }) == true then
		return false
	end

	return self:Set({ ROOT, "done", stepId }, true)
end

-- The lesson, the timing check and every tip, done at once; nothing is written when they are.
function Onboarding.SkipAll(self: any)
	self:Update(ROOT, function(onboarding: any)
		onboarding = if type(onboarding) == "table" then onboarding else {}
		onboarding.done = if type(onboarding.done) == "table" then onboarding.done else {}
		onboarding.tutorialDone = true
		onboarding.done[OnboardingCatalog.TimingCheck.id] = true

		for _, tip in OnboardingCatalog.Tips do
			onboarding.done[tip.id] = true
		end

		return onboarding
	end)
end

return Onboarding
