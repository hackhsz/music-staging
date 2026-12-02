--!strict
-- The Stage Pass record, read: points, the tiers taken and whether the pass is owned. It is the
-- record as last written: a season that has turned since resets on the server's next write.
local StagePass = {}

function StagePass.Get(self: any): any
	return self:Get("stagePass")
end

return StagePass
