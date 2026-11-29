--!strict
--  ReplicatedStorage.Game.Shared.Network.ObjectScope.Log
--
--  Every diagnostic ObjectScope raises goes through here so misuse reads the
--  same way wherever it surfaces. Messages name the offending address/field
--  and say what to do instead -- they are read by whoever wired the object up,
--  not by whoever wrote the framework.

----------------------------------------------------------

local PREFIX = "[ObjectScope]"

local Log = {}

Log.Verbose = false

----------------------------------------------------------

local function Compose(Message: string, ...: any): string
	if select("#", ...) == 0 then
		return `{PREFIX} {Message}`
	end

	return `{PREFIX} {string.format(Message, ...)}`
end

----------------------------------------------------------

--  Level 3 so the traceback points at the caller's call site rather than at
--  the ObjectScope method that raised it.
function Log.Error(Message: string, ...: any)
	error(Compose(Message, ...), 3)
end

function Log.Warn(Message: string, ...: any)
	warn(Compose(Message, ...))
end

function Log.Assert(Condition: any, Message: string, ...: any)
	if not Condition then
		error(Compose(Message, ...), 3)
	end
end

function Log.Print(Message: string, ...: any)
	if Log.Verbose then
		print(Compose(Message, ...))
	end
end

----------------------------------------------------------

return Log
