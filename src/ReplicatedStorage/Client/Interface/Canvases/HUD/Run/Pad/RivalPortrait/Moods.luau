--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local UiKit = require(Client.Interface.Utils.UiKit)

local Colors = UiKit.Colors

export type Mood = "idle" | "happy" | "smug" | "worried" | "shocked" | "cheer" | "impressed"
-- box picks the bubble's art: Light is good news for the player, Dark the rival's.
export type BubbleStyle = "Light" | "Dark"
export type MoodStyle = { word: string?, ring: Color3?, box: BubbleStyle?, face: { [string]: number } }

-- What each of the rival's moods shows: the bubble's word and art, the ring's colour, and the face.
local Moods = {}

Moods.Styles = {
	idle = { face = {} },
	happy = {
		word = "NICE!",
		ring = Colors.Yellow,
		box = "Dark",
		face = { LeftLipCornerPuller = 1, RightLipCornerPuller = 1, LeftCheekRaiser = 0.6, RightCheekRaiser = 0.6 },
	},
	smug = {
		word = "HEHE",
		box = "Dark",
		face = { LeftLipCornerPuller = 0.8, LeftOuterBrowRaiser = 0.8, RightBrowLowerer = 0.5 },
	},
	worried = {
		word = "UH OH",
		ring = Colors.Cyan,
		box = "Light",
		face = { LeftInnerBrowRaiser = 1, RightInnerBrowRaiser = 1, LeftLipCornerDown = 0.7, RightLipCornerDown = 0.7 },
	},
	shocked = {
		word = "OOPS!",
		ring = Colors.Red,
		box = "Light",
		face = { JawDrop = 0.8, LeftInnerBrowRaiser = 0.8, RightInnerBrowRaiser = 0.8, LeftOuterBrowRaiser = 0.8 },
	},
	impressed = {
		word = "WOW!",
		ring = Colors.Cyan,
		box = "Light",
		face = { JawDrop = 0.5, LeftInnerBrowRaiser = 1, RightInnerBrowRaiser = 1, LeftOuterBrowRaiser = 1 },
	},
	cheer = {
		word = "WOO!",
		ring = Colors.Fever,
		box = "Dark",
		face = {
			JawDrop = 0.5,
			LeftLipCornerPuller = 1,
			RightLipCornerPuller = 1,
			LeftEyeClosed = 0.7,
			RightEyeClosed = 0.7,
		},
	},
} :: { [Mood]: MoodStyle }

-- Every face control a mood may move, so a new mood also lets go of the last one's.
Moods.FaceKeys = {
	"JawDrop",
	"LeftLipCornerPuller",
	"RightLipCornerPuller",
	"LeftCheekRaiser",
	"RightCheekRaiser",
	"LeftOuterBrowRaiser",
	"RightBrowLowerer",
	"LeftInnerBrowRaiser",
	"RightInnerBrowRaiser",
	"LeftLipCornerDown",
	"RightLipCornerDown",
	"LeftEyeClosed",
	"RightEyeClosed",
}

return Moods
