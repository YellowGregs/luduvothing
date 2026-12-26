--!strict
-- Pointing at people with the mouse. In a vote the own arm follows it and the server hears whom it is on. At night there is a gun in that
-- hand, and a click shoots; with the revolver of Russian Roulette it pulls the trigger. Whoever chooses an opponent walks up to somebody and
-- clicks on them, and no arm goes up. The only sign of whom you have: the arm locks onto them and they turn their head to you.
local Arms = require("@scripts/client/Arms.client")
local Choice = require("@scripts/client/Choice.client")
local Config = require("@scripts/shared/Config")
local Flight = require("@scripts/client/Flight.client")
local Msg = require("@scripts/shared/Net")
local Sfx = require("@scripts/client/Sfx.client")
local State = require("@scripts/client/State.client")
local Types = require("@scripts/shared/Types")
local View = require("@scripts/client/View.client")

local Pointing = {}

local Rate = 1 / 15
local Since = 0
local Active = 0 -- the own seat while the arm is up
local Held = 0 -- whom the player has right now, by seat, 0 for nobody
local Clicked = false -- since the last frame
local Fired = -math.huge -- when the own gun went off
local Was: Vector3? = nil -- where the arm points
local Marks = { "Head", "Torso" }
local Middle = Vector3.new(0, 3, 0) -- of the table
local Nowhere = Vector3.new(0, 1000, 0) -- too far away for the server: that arm is down

local function Chest(Body: Entity): Vector3?
	local Torso = Body:Find("Torso")
	local At = Torso and Torso.Position
	return if At then At + Vector3.new(0, 0.4, 0) else nil
end

-- Whoever chooses has to stand beside somebody to have them: the server wants the same.
local function Beside(Seat: number): boolean
	local Own = Players.Local and Players.Local.Avatar
	local At = Own and Own.Position
	return At ~= nil and Config.Gap(At, Seat) < Config.Table().Near
end

local function Fits(Person: Types.SeatView?): boolean
	return Person ~= nil
		and Person.Alive
		and Person.Seat ~= State.Me.Seat
		and Person.Body ~= nil
		and Person.Body:IsAlive()
		and (not State.Me.Pick or Beside(Person.Seat))
end

-- How far a place is from the pointer on the screen. From 1 on the arm no longer locks onto it.
local function Off(At: Vector3, Pointer: Vector2): number
	local Spot, Visible = World.Viewport:WorldToScreen(At)
	return if Spot and Visible then (Spot - Pointer).Magnitude / (World.Viewport.Size.Y * 0.085) else math.huge
end

-- Whether a place is in front of whoever sits there.
local function Ahead(Seat: number, At: Vector3): boolean
	return (At - Config.Seat(Seat)):Dot(Config.Facing(Seat).Forward) > 1.5
end

-- The person under the pointer, or the nearest head or chest around it on the screen, nearer than Least.
local function Find(Hit: Entity?, Pointer: Vector2, Least: number): Types.SeatView?
	local Straight = State.SeatOf(Hit)
	if Fits(Straight) then
		return Straight
	end
	local Best: Types.SeatView? = nil
	for Seat, Person in State.Seats do
		if Fits(Person) then
			for _, Name in Marks do
				local Part = (Person.Body :: Entity):Find(Name)
				local At = Part and Part.Position
				if At then
					-- Whoever is held already is held a little longer, so that the arm does not flicker between two people.
					local Far = Off(At, Pointer) / (if Seat == Held then 1.35 else 1)
					if Far < Least then
						Best, Least = Person, Far
					end
				end
			end
		end
	end
	return Best
end

local function Stop()
	if Active ~= 0 then
		if State.Me.Weapon == "Revolver" then
			Arms.Leave(Active)
		else
			Arms.Aim(Active, nil)
		end
		Arms.Notice(0)
		Active, Held, Was = 0, 0, nil
	end
end

-- At somebody, or at the bulb with 0. All of it at once on this screen: what the server says about it comes later.
local function Fire(Seat: number, At: Vector3)
	Fired = os.clock()
	Net.Send(Msg.Fire, { Seat = Seat })
	Arms.Recoil(Active)
	Flight.Fire(Active, At, if Seat == 0 then "Bulb" else "Body")
	Sfx.Play("gunshot")
	View.Shake(0.8)
end

function Pointing.Update(Dt: number)
	local Me, Pointer, Click = State.Me, View.Pointer(), Clicked
	Clicked = false
	if Me.Role ~= "Guest" or not (Me.Point or Me.Pick) or not Pointer then
		Stop()
		return
	elseif State.Menu then
		return -- the mouse is busy there: the arm stays where it is
	elseif Active ~= Me.Seat then
		Stop()
		Active, Since = Me.Seat, Rate
	end
	local Aim = View.Aim()
	local Loaded = Me.Shots > 0 and os.clock() - Fired > 1 -- the server hears of a shot a little later
	local Bulb = if Loaded and Me.Weapon == "Gun" and State.Room.Lamp then math.min(Off(Config.Lamp.At, Pointer), 1) else 1
	local Person = Find(Aim.Hit, Pointer, Bulb)
	local Seat = if Person then Person.Seat else 0
	Held = Seat
	Arms.Notice(Seat)
	if Me.Pick then
		if Click and Seat ~= 0 then
			Net.Send(Msg.Choose, { Seat = Seat })
		end
		return
	end
	local At = Person and Person.Body and Chest(Person.Body) or if Bulb < 1 then Config.Lamp.At else Aim.At
	if not Person and not Ahead(Me.Seat, At) then -- somebody right beside the own chair is hardly ahead either
		At = Was or Middle -- the pointer is on the own back: nobody points at themselves
	end
	local Rests = Me.Weapon == "Revolver" and Choice.Rests(Pointer)
	Was = if Rests then nil else At
	Arms.Aim(Me.Seat, Was)
	if Click and Loaded and (Person or Bulb < 1) then
		if Me.Weapon == "Revolver" then
			Fired = os.clock()
			Net.Send(Msg.Fire, { Seat = Seat }) -- what comes of it only the server knows
		else
			Fire(Seat, At)
		end
	end
	Since += Dt
	if Since >= Rate then
		Since = math.min(Since - Rate, Rate)
		Net.Send(Msg.PointAt, { Seat = Seat, At = if Rests then Nowhere else At })
	end
end

function Pointing.Start()
	Input.Pressed:Connect(function(Name: InputName, Processed: boolean)
		if (Name == "MouseLeft" or Name == "RightTrigger") and not Processed then
			Clicked = true
		end
	end)
	Input.TouchEnded:Connect(function(Finger: Touch, Processed: boolean)
		-- A finger that moved was looking round.
		if not Processed and (Finger.Position - Finger.StartPosition).Magnitude < 14 then
			Clicked = true
		end
	end)
end

return Pointing
