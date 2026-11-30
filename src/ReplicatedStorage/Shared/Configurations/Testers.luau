--!strict
-- Who may run Cmdr commands in a live server: an allowlisted UserId. The server's CmdrInit
-- stamps the Tester attribute on join; the Permissions hook checks it on the server, and
-- the client's CmdrInit opens the F2 panel only for a tester. Studio always may.
local Testers = {}

Testers.Attribute = "Tester"

Testers.Users = table.freeze({
	[11172188277] = true, -- Fr_Goop
} :: { [number]: boolean })

function Testers.IsTester(player: Player): boolean
	return Testers.Users[player.UserId] == true
end

return Testers
