--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)
local UiKit = require(Client.Interface.Utils.UiKit)

local DEFAULT_STATUS = "SOLO / WAITING FOR PLAYER 2"

-- The match status RunController passes on; nil outside a match.
export type Status = {
	modeLabel: string?,
	playerSlot: number?,
	playerCount: number?,
	leaderName: string?,
	leaderScore: number?,
	rivalName: string?,
	rivalScore: number?,
	rivalCombo: number?,
	teamHype: number?,
	syncBonus: number?,
	result: string?,
	rematchRequestedByYou: boolean?,
	rematchRequestedByRival: boolean?,
	partyCode: string?,
}

export type Values = {
	Status: Fusion.Value<Status?>,
	-- The mode button's label: the last match's mode, kept once the match ends.
	ModeText: Fusion.Value<string?>,
	-- Whether the screen around it wants the status shown at all.
	Wanted: Fusion.Value<boolean>,
	-- The run HUD is up, so the status moves to the free gap on the left.
	StageLayout: Fusion.Value<boolean>,
	-- Whether the mode button belongs on screen; nil keeps the designer's choice.
	ModeWanted: Fusion.Value<boolean?>,
	-- A full-screen stage panel is over the lobby; the button would show through it.
	Covered: Fusion.Value<boolean>,
	-- The status only earns space in a real match; solo it would just say there is nobody else.
	InMatch: Fusion.Computed<boolean>,
}

local Values = {}

function Values.modeText(status: Status): string
	return string.upper((string.gsub(status.modeLabel or DEFAULT_STATUS, " / WAITING", "")))
end

function Values.statusText(status: Status?): string
	if status == nil then
		return DEFAULT_STATUS
	end

	local mode = status.modeLabel or DEFAULT_STATUS
	local slot = status.playerSlot or 1
	local leader = status.leaderName or "-"
	local leaderScore = status.leaderScore or 0
	local teamHype = status.teamHype or 0
	local rival = status.rivalName
	local text

	if rival ~= nil and rival ~= "" then
		text = ("%s  P%d\nRIVAL %s %d/%d\nTEAM HYPE %d  SYNC +%d\nLEADER %s %d"):format(
			mode,
			slot,
			rival,
			status.rivalScore or 0,
			status.rivalCombo or 0,
			teamHype,
			status.syncBonus or 0,
			leader,
			leaderScore
		)
	else
		text = ("%s  P%d\nTEAM HYPE %d\nLEADER %s %d"):format(mode, slot, teamHype, leader, leaderScore)
	end

	if status.result ~= nil then
		text ..= ("\n%s"):format(status.result)

		if status.rematchRequestedByYou then
			text ..= if status.rematchRequestedByRival then "\nREMATCH STARTING..." else "\nWAITING FOR RIVAL REMATCH"
		else
			text ..= if status.rematchRequestedByRival
				then "\nRIVAL WANTS A REMATCH" .. UiKit.keyHint(" - Y")
				else UiKit.keyHint("\nY REMATCH")
		end
	end

	if status.partyCode ~= nil and status.partyCode ~= "" then
		text ..= ("\nPARTY CODE %s (friend joins with it)"):format(status.partyCode)
	end

	return text
end

function Values.new(scope: Fusion.Scope<typeof(Fusion)>): Values
	local status = scope:Value(nil :: Status?)

	return {
		Status = status,
		ModeText = scope:Value(nil :: string?),
		Wanted = scope:Value(true),
		StageLayout = scope:Value(false),
		ModeWanted = scope:Value(nil :: boolean?),
		Covered = scope:Value(false),
		InMatch = scope:Computed(function(use): boolean
			local current = use(status)

			if current == nil then
				return false
			end

			return (tonumber(current.playerCount) or 1) > 1 or (current.rivalName ~= nil and current.rivalName ~= "")
		end),
	}
end

return Values
