--!strict
-- The cosmetics the player owns (cosmetics) and wears (equipped, item id by category).
local Cosmetics = {}

function Cosmetics.Owns(self: any, cosmeticId: string): boolean
	return self:Get({ "cosmetics", cosmeticId }) == true
end

-- True when it was not owned before.
function Cosmetics.Grant(self: any, cosmeticId: string): boolean
	if Cosmetics.Owns(self, cosmeticId) then
		return false
	end

	return self:Set({ "cosmetics", cosmeticId }, true)
end

function Cosmetics.Equipped(self: any, category: string): string?
	return self:Get({ "equipped", category })
end

function Cosmetics.Equip(self: any, category: string, cosmeticId: string): boolean
	return self:Set({ "equipped", category }, cosmeticId)
end

function Cosmetics.Unequip(self: any, category: string): boolean
	return self:Set({ "equipped", category }, nil)
end

return Cosmetics
