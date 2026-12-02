--!strict
-- The promo codes the player has redeemed (redeemedCodes), by normalised code.
local Codes = {}

function Codes.Has(self: any, code: string): boolean
	return self:Get({ "redeemedCodes", code }) == true
end

function Codes.Mark(self: any, code: string): boolean
	return self:Set({ "redeemedCodes", code }, true)
end

return Codes
