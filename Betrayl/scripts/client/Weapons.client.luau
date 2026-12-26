--!strict
-- The own knife: click, hold and release, and what has to happen at once on this screen. The server hears of it and decides. The present of Pass The
-- Present is thrown in the same way, and as it cannot stab, a click throws it as well. The gun is a matter of client/Pointing.
local Arms = require("@scripts/client/Arms.client")
local Arsenal = require("@scripts/shared/Arsenal")
local Config = require("@scripts/shared/Config")
local Flight = require("@scripts/client/Flight.client")
local Msg = require("@scripts/shared/Net")
local Present = require("@scripts/client/Present.client")
local Sfx = require("@scripts/client/Sfx.client")
local State = require("@scripts/client/State.client")
local Talk = require("@scripts/client/Talk.client")
local View = require("@scripts/client/View.client")

local Weapons = {}

local Patience = 0.25 -- a stab that comes this much too early is still made
local Still = 14 -- pixels: a finger that moves farther looks around instead

local Down: string? = nil -- the button, trigger or finger that strikes, while it is held
local Since = 0 -- when it went down
local Raised: number? = nil -- since when the arm is back
local Loose: number? = nil -- let go after this many seconds: Update throws it, with the aim of this very frame
local Wish = 0 -- until when a strike is still wanted
local Next = 0 -- no strike before
local Away: { Since: number, Left: boolean }? = nil -- the own knife is out; Left: the server knows
local Armed = 0 -- the own seat while there is a knife in the hand, or the present in both
local Finger: Touch? = nil
local Turned: { Yaw: number, Pitch: number, Time: number }? = nil -- where the player looked when the right mouse button went down

local function Ready(): boolean
	return State.Me.Shots > 0 and not Away and os.clock() >= Next
end

-- Freezes the view while a finger aims.
local Usual: number? = nil
local function Look(Free: boolean)
	local Cam = World.Viewport.Camera
	local Steer = Cam and Cam.SteerInput
	if Steer then
		local Scale = Usual or Steer.TouchScale
		Usual, Steer.TouchScale = if Free then nil else Scale, if Free then Scale else 0 -- the menu may change it in between
	end
end

-- The middle of a body. Whoever leaves takes theirs along in the middle of a frame, and a body that is gone may not be asked anything.
local function Middle(Body: Entity?): Vector3?
	return if Body and Body:IsAlive() then Body.Position else nil
end

-- Aiming ------------------------------------------------------------------------------------------

-- The point the player means: the person under the cursor, or whatever would stop the knife there (View counts a chair as a full box,
-- a knife only minds its wood). Somebody who leads a moving opponent has the cursor beside them, on a wall far behind. The hand is not
-- where the camera is, so a knife thrown at that wall would pass somewhere else: what counts is the cursor at the opponent's distance.
local function Target(Root: Vector3): Vector3
	local Aim = View.Aim()
	local Over = State.SeatOf(Aim.Hit)
	if Over and Over.Up then
		return Aim.At
	end
	local From = Aim.Origin + Aim.Dir * math.max((Root - Aim.Origin):Dot(Aim.Dir), 0) -- past the player's own back
	local Wall = Arsenal.Solid(From, Aim.Dir * 100, 0.01)
	local At = if Wall then Wall.Position else From + Aim.Dir * 100
	if Wall and Wall.Entity.Name == "Bulb" then
		return At
	end
	local Far, Best = (At - Aim.Origin).Magnitude, 8
	for Seat, Foe in State.Seats do
		local Body = if Foe.Up and Foe.Alive and Seat ~= Armed then Middle(Foe.Body) else nil
		local Depth = if Body then (Body - Aim.Origin):Dot(Aim.Dir) else 0
		if Body and Depth > 0 and Depth < Far then
			local Beside = Aim.Origin + Aim.Dir * Depth
			if (Beside - Body).Magnitude < Best then
				At, Best = Beside, (Beside - Body).Magnitude
			end
		end
	end
	return At
end

-- Striking ----------------------------------------------------------------------------------------

local function Lower()
	if Raised then
		Raised, Loose = nil, nil
		Arms.Raise(Armed, false)
		Look(true)
		Net.Send(Msg.Hold, { On = false })
	end
end

local function Cancel()
	Lower()
	Down, Finger, Wish = nil, nil, 0
end

local function Stab(Root: Vector3, At: Vector3)
	Next = os.clock() + Config.Knife.StabEvery
	Net.Send(Msg.Stab, { Dir = (At - Root).Unit })
	Arms.Swing(Armed)
	Sfx.Play("swing", Root)
end

local function Throw(Root: Vector3, At: Vector3, Held: number)
	local Power = math.clamp(Held / (Config.Knife.HoldFull - Config.Knife.HoldMin), 0, 1)
	local Gift = State.Me.Weapon == "Present"
	local From, Speed = if Gift then Arsenal.Over(Root, At - Root) else Arsenal.Shoulder(Root, At - Root), Arsenal.Speed(Power)
	local Dir = Arsenal.Lift(From, At, Speed)
	Away = { Since = os.clock(), Left = false }
	Raised, Loose = nil, nil
	Look(true)
	Net.Send(Msg.Throw, { From = From, Dir = Dir, Power = Power })
	Arms.Release(Armed)
	if Gift then
		Present.Throw(From, Dir * Speed)
	else
		Flight.Throw(From, Dir * Speed)
	end
	Sfx.Play("throw", From)
end

-- Input -------------------------------------------------------------------------------------------

local function Press(Name: string)
	if Armed ~= 0 and not Down then
		Down, Since = Name, os.clock()
	end
end

local function Release(Name: string)
	if Down ~= Name then
		return
	end
	Down, Finger = nil, nil
	local Now = os.clock()
	if Raised then
		Loose = Now - Raised
	else
		Wish = Now + Patience -- the arm is not back yet: a stab, however slow the click or the computer
	end
end

function Weapons.Update(_Dt: number)
	local Me, Now = State.Me, os.clock()
	local Seat = if Me.Weapon == "Knife" or Me.Weapon == "Present" then Me.Seat else 0
	if Seat ~= Armed then
		Cancel()
		if Armed ~= 0 then
			Arms.Aim(Armed, nil)
		end
		Armed, Away, Next = Seat, nil, 0
	end
	local Root = Middle(Players.Local and Players.Local.Avatar)
	if Armed == 0 or not Root then
		return
	end
	if Away then
		Away.Left = Away.Left or Me.Shots == 0
		if (Away.Left and Me.Shots > 0) or (not Away.Left and Now - Away.Since > 1) then
			Away = nil -- the knife is back, or it never went
		end
	end
	if State.Menu or Talk.Typing or (Raised and Me.Shots == 0) then
		Cancel()
	elseif Finger and not Raised and (Finger.Position - Finger.StartPosition).Magnitude > Still then
		Cancel()
	end
	local At = Target(Root)
	Arms.Aim(Armed, At)
	if not Ready() then
		return
	elseif Loose then
		Throw(Root, At, Loose)
	elseif Wish > Now then
		Wish = 0
		if Me.Weapon == "Present" then
			Throw(Root, At, 0)
		else
			Stab(Root, At)
		end
	elseif Down and not Raised and Now - Since >= Config.Knife.HoldMin then
		Raised = Now
		Arms.Raise(Armed, true)
		Look(false)
		Net.Send(Msg.Hold, { On = true })
	end
end

function Weapons.Start()
	Input.Pressed:Connect(function(Name: InputName, Processed: boolean)
		if Processed then
			return
		elseif Name == "MouseLeft" or Name == "RightTrigger" then
			Press(Name)
		elseif Name == "LeftTrigger" or Name == "ButtonB" or (Name == "MouseRight" and State.Locked) then
			Cancel() -- with shift lock the right button has nothing else to do
		elseif Name == "MouseRight" then
			Turned = { Yaw = View.Yaw, Pitch = View.Pitch, Time = os.clock() }
		end
	end)
	Input.Released:Connect(function(Name: InputName)
		if Name == "MouseRight" then
			-- Dragging with the right button looks around, and the pointer stands still meanwhile. Only a click with it puts the knife down.
			if Turned and os.clock() - Turned.Time < 0.25 and math.abs(View.Yaw - Turned.Yaw) + math.abs(View.Pitch - Turned.Pitch) < 0.05 then
				Cancel()
			end
			Turned = nil
		else
			Release(Name)
		end
	end)
	Input.TouchBegan:Connect(function(Began: Touch, Processed: boolean)
		if Processed then
			return
		elseif not Finger then
			Press("Finger")
			Finger = if Down == "Finger" then Began else nil
		elseif not Raised then
			Cancel() -- two fingers turn and zoom
		end
	end)
	Input.TouchMoved:Connect(function(Moved: Touch)
		if Finger and Moved.Id == Finger.Id then
			Finger = Moved
		end
	end)
	Input.TouchEnded:Connect(function(Ended: Touch)
		if Finger and Ended.Id == Finger.Id then
			Release("Finger")
		end
	end)
end

return Weapons
