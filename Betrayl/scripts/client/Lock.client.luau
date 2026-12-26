--!strict
-- Shift lock, for whoever has switched it on in Luduvo's own settings: the left Shift key holds the mouse in the middle of the screen, where it turns
-- the view without a button, and lets it go again. Only on the own feet. What it looks like is in client/View and client/Hud.
-- While something else needs the mouse it gets it, and then it is held again. But whoever comes back behind the glass, dead or because the game is
-- over, has it free until the next press of the key: there are words to click on.
local State = require("@scripts/client/State.client")
local Talk = require("@scripts/client/Talk.client")
local View = require("@scripts/client/View.client")
local Settings = Settings -- through a local name: see client/Glass

local Lock = {}

local Wanted = false -- how the player left it
local Role = State.Me.Role

-- Something is open that needs the mouse. Whatever else does has to be in here.
local function Busy(): boolean
	return State.Menu or State.Bag or State.Reading or Talk.Typing
end

local function OnKey(Name: InputName, Processed: boolean)
	if Name == "LeftShift" and not Processed and View.Walks and not Busy() then
		Wanted = not Wanted
	end
end

function Lock.Update(_Dt: number)
	local Left = Role == "Guest" and State.Me.Role ~= Role
	Role = State.Me.Role
	Wanted = Wanted and Settings.ShiftLock and not Left
	State.Shift = Wanted and View.Walks
	local On = State.Shift and not Busy()
	if On ~= State.Locked then
		State.Locked = On
		Input.MouseBehavior = if On then "LockCenter" else "Default"
	end
end

function Lock.Start()
	Input.Pressed:Connect(OnKey)
end

return Lock
