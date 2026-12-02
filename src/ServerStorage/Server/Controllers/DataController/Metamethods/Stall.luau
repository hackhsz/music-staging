--!strict
-- The player's market stall: the Marketplace asset ids they list on it (ugcListings) and how many
-- sold through it (ugcSales).
local ROOT = "ugcListings"

local Stall = {}

-- The list, read-only.
function Stall.Listings(self: any): { number }
	local listings = self:Get(ROOT)

	return if type(listings) == "table" then listings else {}
end

function Stall.AddListing(self: any, assetId: number)
	self:Update(ROOT, function(listings: any)
		listings = if type(listings) == "table" then listings else {}
		table.insert(listings, assetId)

		return listings
	end)
end

-- False when it was not listed.
function Stall.RemoveListing(self: any, assetId: number): boolean
	if table.find(Stall.Listings(self), assetId) == nil then
		return false
	end

	self:Update(ROOT, function(listings: any)
		table.remove(listings, table.find(listings, assetId) :: number)

		return listings
	end)

	return true
end

function Stall.AddSale(self: any)
	self:Set("ugcSales", (tonumber(self:Get("ugcSales")) or 0) + 1)
end

return Stall
