--!strict
-- Owned and worn cosmetics, read.
local Cosmetics = {}

function Cosmetics.Owns(self: any, cosmeticId: string): boolean
	return self:Get({ "cosmetics", cosmeticId }) == true
end

function Cosmetics.Equipped(self: any, category: string): string?
	return self:Get({ "equipped", category })
end

return Cosmetics
