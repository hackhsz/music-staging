--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fusion = require(Shared.Packages.Fusion)

export type Hero = { title: string, sticker: string?, day: string, time: string, status: string, blurb: string }
export type UpcomingRow = { day: string, title: string }
export type Player = { name: string, rank: string, coins: string, xp: string, fill: number }
export type LeagueRow = { rank: number, name: string, value: number, you: boolean }
export type League = {
	tier: string,
	place: string,
	of: string,
	rule: string,
	rows: { LeagueRow },
	lineAfter: number?,
	gap: string,
	resets: string,
	ends: string,
	best: string,
	ladder: { string },
	payUp: string,
	payStay: string,
	payDown: string,
}
export type PassCell = { name: string, icon: string, state: string }
export type PassTier = { free: PassCell, pass: PassCell }
export type Pass = {
	header: string,
	tier: string,
	points: string,
	note: string,
	fill: number,
	current: number,
	tiers: { PassTier },
	button: string,
}
export type DailyRow = { name: string, progress: string, fill: number, reward: string, done: boolean }
export type Daily = { rows: { DailyRow }, done: string, streak: string, lit: number, bonus: string }
export type ShopStep = { icon: string, price: string, state: string }
export type ShopCard = { name: string, blurb: string, price: string, icon: string, sticker: string? }
export type Shop = { title: string, steps: { ShopStep }, collected: string, fill: number, cards: { ShopCard } }

-- Each card's data is nil until the controller sends it, so the designer's card shows first.
export type Values = {
	View: Fusion.Value<string>,
	-- nil hides FOLLOW EVENT; true reads FOLLOWING.
	Following: Fusion.Value<boolean?>,
	Week: Fusion.Value<string?>,
	Player: Fusion.Value<Player?>,
	Avatar: Fusion.Value<string?>,
	Hero: Fusion.Value<Hero?>,
	Upcoming: Fusion.Value<{ UpcomingRow }?>,
	League: Fusion.Value<League?>,
	Pass: Fusion.Value<Pass?>,
	-- The first tier the pass track shows.
	TrackStart: Fusion.Value<number>,
	Daily: Fusion.Value<Daily?>,
	Reset: Fusion.Value<string?>,
	Shop: Fusion.Value<Shop?>,
}

local Values = {}

function Values.new(scope: Fusion.Scope<typeof(Fusion)>, view: string): Values
	return {
		View = scope:Value(view),
		Following = scope:Value(nil :: boolean?),
		Week = scope:Value(nil :: string?),
		Player = scope:Value(nil :: Player?),
		Avatar = scope:Value(nil :: string?),
		Hero = scope:Value(nil :: Hero?),
		Upcoming = scope:Value(nil :: { UpcomingRow }?),
		League = scope:Value(nil :: League?),
		Pass = scope:Value(nil :: Pass?),
		TrackStart = scope:Value(1),
		Daily = scope:Value(nil :: Daily?),
		Reset = scope:Value(nil :: string?),
		Shop = scope:Value(nil :: Shop?),
	}
end

return Values
