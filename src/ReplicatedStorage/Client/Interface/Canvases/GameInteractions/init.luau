--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Client = ReplicatedStorage:WaitForChild("Client")
local UILoader = require(Client.Interface.UILoader)
local ProgressPopups = require(script.Progress.ProgressPopups)
local ResultsScreen = require(script.Results.ResultsScreen)
local TransitionScreen = require(script.Transition.TransitionScreen)
local TutorialOverlay = require(script.Lesson.TutorialOverlay)

export type GameInteractions = {
	results: ResultsScreen.ResultsScreen,
	popups: ProgressPopups.ProgressPopups,
	transition: TransitionScreen.TransitionScreen,
	tutorial: TutorialOverlay.TutorialOverlay,
}

local GameInteractions = {}

function GameInteractions.build(): GameInteractions
	return {
		results = ResultsScreen.new(UILoader.Layer("Derail")),
		popups = ProgressPopups.new(UILoader.Layer("Progress")),
		transition = TransitionScreen.new(UILoader.Layer("Transition")),
		tutorial = TutorialOverlay.new(UILoader.Layer("Lesson")),
	}
end

return GameInteractions
