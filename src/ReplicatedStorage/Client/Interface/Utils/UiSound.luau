--!strict
local UiSound = {}

local soundPlayer: ((name: string) -> ())? = nil

-- Main hands the UI its sound player, so a screen can sound a cue by name
-- without knowing about the audio code.
function UiSound.setPlayer(player: (name: string) -> ())
	soundPlayer = player
end

function UiSound.play(name: string)
	if soundPlayer ~= nil then
		soundPlayer(name)
	end
end

return UiSound
