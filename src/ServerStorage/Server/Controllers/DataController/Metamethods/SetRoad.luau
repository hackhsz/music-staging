--!strict
-- The Set Road: how far the player has gone this season and whether its free step was taken.
-- Read through Current, which starts a new season's road when the season turns.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Catalogs = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Catalogs")
local ShopCatalog = require(Catalogs:WaitForChild("ShopCatalog"))

local ROOT = "setRoad"

local SetRoad = {}

-- This season's road, read-only.
function SetRoad.Current(self: any): { season: string, step: number, freeClaimed: boolean }
	return self:Update(ROOT, function(road: any)
		if type(road) ~= "table" or road.season ~= ShopCatalog.SetRoad.season then
			return { season = ShopCatalog.SetRoad.season, step = 0, freeClaimed = false }
		end

		return road
	end)
end

function SetRoad.Advance(self: any, step: number)
	local road = SetRoad.Current(self)

	if step > road.step then
		self:Set({ ROOT, "step" }, step)
	end
end

function SetRoad.MarkFreeClaimed(self: any): boolean
	SetRoad.Current(self)

	return self:Set({ ROOT, "freeClaimed" }, true)
end

return SetRoad
