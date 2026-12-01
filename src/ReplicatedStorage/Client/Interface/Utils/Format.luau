--!strict
local Format = {}

function Format.commas(value: number): string
	local whole = math.floor(value + 0.5)
	local grouped = string.reverse(tostring(math.abs(whole))):gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")

	return if whole < 0 then "-" .. grouped else grouped
end

return Format
