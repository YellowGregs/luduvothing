--!strict
-- The camera, the movement lock, and what the player is aiming at.
-- The engine's orbit camera is off, it would bump into chair backs and glass. Its look controls (right mouse button, finger, stick) keep
-- working without it: they add up in the camera's SteerInput, which also says where "forward" is for somebody who walks.
local Config = require("@scripts/shared/Config")
local Msg = require("@scripts/shared/Net")
local State = require("@scripts/client/State.client")

local View = {
	Yaw = 0, -- where the player looks, in radians
	Pitch = 0,
	Inside = false, -- the camera is in the room, not in the gallery
	Walks = false, -- the player is on their own feet: not in a chair, and not looking at their corpse
	Lid = 1, -- how far the eyes are shut while this player changes places, 0 to 1: client/Hud draws it
	Away = 0, -- how far the camera is from the own eyes, 0 through them
}

export type Aim = { Origin: Vector3, Dir: Vector3, At: Vector3, Hit: Entity? }
type Pose = { At: Vector3, Yaw: number, Pitch: number } -- radians
type Kind = "Seat" | "Walk" | "Watch" | "Corpse"

-- Distance the player zoomed to (0 is through the own eyes) and the farthest one, and the pitch each view starts with. The first three are for a chair at
-- a table of that size.
local Rigs: { [string]: { Zoom: number, Most: number, Pitch: number } } = {
	Small = { Zoom = 8.5, Most = 13, Pitch = -0.27 },
	Middle = { Zoom = 9, Most = 13, Pitch = -0.27 },
	Big = { Zoom = 9.5, Most = 13, Pitch = -0.27 },
	Walk = { Zoom = 7.5, Most = 11, Pitch = -0.24 },
	Watch = { Zoom = 6.5, Most = 11, Pitch = -0.2 },
}
-- The camera behind a chair at a smaller table looks down so much more. Otherwise the own head hides the table, and the bulb is behind the line of text.
local Steep: { [string]: number } = { Small = 0.23, Middle = 0.23 }
local Near = 3 -- closer than this the camera goes all the way into the head
local Eyes = Vector3.new(0, 1.6, 0) -- from the body's centre
local Over = Vector3.new(0, 2.9, 0) -- what the camera circles from further away: a little above the head
local High = Vector3.new(0, 4.2, 0) -- the same for watchers, who want to see the whole table over their own head
local Clear = 5.3 -- height over the floor that is above every chair back and every head
local Shoulder = 2.25 -- how far to the right the camera goes with shift lock: just past an arm that is raised to throw
local Slide = 0.2 -- seconds it takes
local SeatTurn = math.rad(112) -- how far a seated person can look round

local Now = 0
local Kindly: Kind = "Watch"
local Subject: Entity? = nil -- the body the view belongs to
local Shown: Pose = { At = Vector3.new(0, 11.5, 37.5), Yaw = 0, Pitch = -0.2 }
local Focus = Vector3.Zero -- what the camera circled last frame, to notice when that was put somewhere else
local Changed = 0 -- when it last became another view
local Cut = false -- whether that was a cut
local Rose = -1 -- when the player last got up from the chair
local Distance = Rigs.Watch.Zoom -- glides after the zoom
local Lean = 0 -- how far the camera is over the shoulder, 0 to 1
local Tremble = 0
local Finger: number? = nil -- the one that points
local LastTouch: Vector2? = nil
local Pair: { Middle: Vector2, Gap: number }? = nil -- two fingers, last frame
local Aimed: Aim? = nil -- what the pointer is over, once somebody asked in this frame

-- One calm move from one view to the next.
local Trip: { From: Pose, Age: number, Time: number, Round: boolean, Turn: number }? = nil

-- The own corpse, for a moment.
local Last = { Until = 0, Since = 0, Body = nil :: Entity?, At = Vector3.Zero, Yaw = 0 }

-- Small maths ---------------------------------------------------------------------------------

local function Wrap(Angle: number): number
	return (Angle + math.pi) % (2 * math.pi) - math.pi
end

-- Starts and stops gently.
local function Ease(T: number): number
	T = math.clamp(T, 0, 1)
	return T * T * (3 - 2 * T)
end

local function Forward(Yaw: number, Pitch: number): Vector3
	return Vector3.new(-math.sin(Yaw) * math.cos(Pitch), math.sin(Pitch), -math.cos(Yaw) * math.cos(Pitch))
end

-- How far out a place is, measured in squares with round corners: the same everywhere along a wall.
local function Ring(X: number, Z: number): number
	return (X ^ 8 + Z ^ 8) ^ (1 / 8)
end

-- Direction from the middle of the room, and how far out. A chair at this angle faces the table with a yaw of the same angle.
local function Polar(At: Vector3): (number, number)
	return math.atan2(At.X, At.Z), Ring(At.X, At.Z)
end

local function FromPolar(Angle: number, Far: number, Height: number): Vector3
	local X, Z = math.sin(Angle), math.cos(Angle)
	local Size = Far / Ring(X, Z)
	return Vector3.new(X * Size, Height, Z * Size)
end

local function InRoom(At: Vector3): boolean
	return math.max(math.abs(At.X), math.abs(At.Z)) < Config.Room.Half + 0.5
end

-- The camera stays in the room, or in the gallery ----------------------------------------------

local Half = Config.Room.Half - 1.3 -- inside the posts and cornices
local Inner = Config.Room.GalleryInner + 0.5
local Outer = Config.Room.GalleryOuter - 0.6

-- The nearest place that is not further out than Side.
local function Keep(At: Vector3, Side: number): Vector3
	return Vector3.new(math.clamp(At.X, -Side, Side), At.Y, math.clamp(At.Z, -Side, Side))
end

-- How much of the way from A to B stays within Side of the middle. A does.
local function Reach(A: number, B: number, Side: number): number
	return if B > Side then (Side - A) / (B - A) elseif B < -Side then (Side + A) / (A - B) else 1
end

-- Which part of the way from A to B lies between the two walls on one axis.
local function Slab(A: number, B: number): (number, number)
	local Way = B - A
	if math.abs(Way) < 1e-5 then
		Way = 1e-5
	end
	local One, Two = (-Inner - A) / Way, (Inner - A) / Way
	return math.min(One, Two), math.max(One, Two)
end

-- How much of the way from A to B stays outside the square room.
local function Outside(A: Vector3, B: Vector3): number
	local EnterX, LeaveX = Slab(A.X, B.X)
	local EnterZ, LeaveZ = Slab(A.Z, B.Z)
	local Enter, Leave = math.max(EnterX, EnterZ, 0), math.min(LeaveX, LeaveZ, 1)
	return if Enter < Leave then Enter else 1
end

-- How much of the way from A to B leads through no wall.
local function Open(A: Vector3, B: Vector3, Watching: boolean): number
	local Side = if Watching then Outer else Half
	local Part = math.min(Reach(A.X, B.X, Side), Reach(A.Z, B.Z, Side))
	return if Watching then math.min(Part, Outside(A, B)) else Part
end

-- How far a place is from the middle of the room, as the walls run.
local function Out(At: Vector3): number
	return math.max(math.abs(At.X), math.abs(At.Z))
end

-- A step to the side takes no watcher through the glass: where they get to is as far out as where they come from, or as Least.
local function Past(At: Vector3, From: Vector3, Least: number): Vector3
	local Push = math.max(math.min(Out(From), Least) / Out(At), 1)
	return Vector3.new(At.X * Push, At.Y, At.Z * Push)
end

-- From above the head to above the right shoulder, as far as the walls leave room there.
local function Beside(Top: Vector3, Watching: boolean): Vector3
	local To = Keep(Top + Forward(View.Yaw - math.pi / 2, 0) * (Shoulder * Ease(Lean)), (if Watching then Outer else Half) - 1)
	return if Watching then Past(To, Top, Inner + 1) else To
end

-- The camera that circles a body. Close to the body the view sinks from above the head into the eyes. Returns how close it got as well.
-- Down: how much more than it is steered it looks down, except through the eyes.
local function Orbit(Body: Vector3, Watching: boolean, Down: number): (Pose, number)
	local Pitch = View.Pitch - Down * Ease(Distance / Near)
	local Back, Side = Forward(View.Yaw, Pitch) * -Distance, if Watching then Outer else Half
	-- A step off the walls: right at one, a hair's breadth of turning would decide between the whole distance and none.
	local Top = Keep(Body + (if Watching then High else Over), Side - 1)
	if Lean > 0 then
		Top = Beside(Top, Watching)
	end
	local Part = Open(Top, Top + Back, Watching)
	local At, Floor = Top + Back * Part, if Watching then Config.Room.GalleryFloor else 0
	At = Vector3.new(At.X, math.clamp(At.Y, Floor + Clear, Config.Room.Ceiling - 1.4), At.Z)
	local Eye = Keep(Body + Eyes + Forward(View.Yaw, 0) * 0.3, Side + 0.5)
	At = Eye:Lerp(At, Ease(Distance * Part / Near))
	return { At = if Watching then Past(At, Eye, Inner) else At, Yaw = View.Yaw, Pitch = Pitch }, Distance * Part
end

-- Moving from one view to the next --------------------------------------------------------------

local function Go(To: Pose, Fast: boolean)
	local AngleA, FarA = Polar(Shown.At)
	local AngleB, FarB = Polar(To.At)
	local Turn = Wrap(AngleB - AngleA)
	-- A long way leads round the table, never across it, and takes its time.
	local Round = math.abs(Turn) > 0.7 and FarA > 7 and FarB > 7
	local Way = if Round then math.abs(Turn) * (FarA + FarB) / 2 + math.abs(FarB - FarA) else (To.At - Shown.At).Magnitude
	-- Turning takes time as well, or whoever looked away from the table is spun round.
	local Twist = math.abs(Wrap(To.Yaw - Shown.Yaw - (if Round then Turn else 0)))
	-- Whoever gets up has to be there before the fight begins, and whoever sits down again before the others have voted.
	local Time = if Fast then 0.4 else math.min(0.7 + Way / 20 + 0.4 * Twist, 2.5)
	Trip = { From = Shown, Age = 0, Time = Time, Round = Round, Turn = Turn }
end

local function Between(Way: typeof(assert(Trip)), To: Pose): Pose
	-- Quick to start, because the body is there already, and slow to arrive.
	local Even, From = Ease(1 - (1 - math.min(Way.Age / Way.Time, 1)) ^ 1.5), Way.From
	if not Way.Round then
		return { At = From.At:Lerp(To.At, Even), Yaw = From.Yaw + Wrap(To.Yaw - From.Yaw) * Even, Pitch = math.lerp(From.Pitch, To.Pitch, Even) }
	end
	local AngleA, FarA = Polar(From.At)
	local AngleB, FarB = Polar(To.At)
	local Angle = AngleA + (Way.Turn + Wrap(AngleB - AngleA - Way.Turn)) * Even
	local At = FromPolar(Angle, math.lerp(FarA, FarB, Even), math.lerp(From.At.Y, To.At.Y, Even))
	local Off = Wrap(From.Yaw - AngleA) -- what it looks at, seen from facing the table
	return { At = At, Yaw = Angle + Off + Wrap(To.Yaw - AngleB - Off) * Even, Pitch = math.lerp(From.Pitch, To.Pitch, Even) }
end

-- Which view ------------------------------------------------------------------------------------

local function KindNow(): Kind
	local Me = State.Me
	-- Right after the death the server still has to say that they are out. Later on, "Guest" means they sit at the table again. A game that is over
	-- takes the bodies with it.
	if Now < Last.Until and State.Room.Phase ~= "Lobby" and (Me.Role ~= "Guest" or Now < Last.Since + 0.5) then
		return "Corpse"
	elseif Me.Role == "Guest" then
		return if Me.Up then "Walk" else "Seat"
	end
	return "Watch"
end

-- Where the opponent of somebody who fights is, if that is close by. Nobody when there are several: in Free For All.
local function Rival(At: Vector3): Vector3?
	local Found: Vector3? = nil
	for Seat, S in if State.Me.Weapon == "Knife" then State.Seats else {} do
		local Body = if Seat ~= State.Me.Seat and S.Alive and S.Up and S.Weapon == "Knife" then S.Body else nil
		local Place = if Body and Body:IsAlive() then Body.Position else nil
		if Place and Found then
			return nil
		end
		Found = Place or Found
	end
	return if Found and (Found - At).Magnitude < 16 then Found else nil
end

-- Two fingers turn the view by moving, and zoom by spreading. Returns the turn in radians and the zoom in wheel steps.
local function TwoFingers(): (number, number, number)
	local Fingers, Was = Input.Touches(), Pair
	Pair = nil
	if #Fingers ~= 2 then
		return 0, 0, 0
	end
	local One, Two = Fingers[1].Position, Fingers[2].Position
	local Is = { Middle = (One + Two) * 0.5, Gap = math.max((One - Two).Magnitude, 1) }
	Pair = Is
	if not Was then
		return 0, 0, 0
	end
	local Moved = Is.Middle - Was.Middle
	return -0.008 * Moved.X, -0.008 * Moved.Y, math.log(Is.Gap / Was.Gap) / 0.15
end

local function Zoom(Rig: { Zoom: number, Most: number }, Steps: number)
	if Steps == 0 then
		return
	elseif Rig.Zoom == 0 then
		Rig.Zoom = if Steps < 0 then Near else 0
	else
		local Want = Rig.Zoom * math.exp(-0.15 * Steps)
		Rig.Zoom = if Want < Near then (if Rig.Zoom > Near then Near else 0) else math.min(Want, Rig.Most)
	end
end

-- The own head must not be in the way of the own eyes.
local Gone = 0 -- how much of it is gone, 0 to 1
local Thinned: { [Entity]: number } = {} -- the same for single parts of it, wherever the camera is

local function FadeHead()
	local Body = Players.Local and Players.Local.Avatar
	local Head = Body and Body:Find("Head")
	if not Head then
		return
	end
	local Parts = Head:Descendants()
	table.insert(Parts, Head)
	for _, Part in Parts do
		local Amount = 1 - (1 - Gone) * (1 - (Thinned[Part] or 0))
		if Amount > 0 then
			Part:Override(Component.Transparency.Transparency, Amount)
		else
			Part:ClearOverride(Component.Transparency.Transparency)
		end
	end
end

-- So much of this part of the own head is gone in any case, 0 to 1. In the dark a copy stands in for the head (client/LampView), and it is the
-- copy that makes room for the eyes then.
function View.Thin(Part: Entity, Amount: number)
	Thinned[Part] = if Amount > 0 then Amount else nil
	FadeHead()
end

local function HideHead(Amount: number)
	Amount = math.floor(Amount * 20 + 0.5) / 20
	if Amount > 0 or Gone > 0 then -- every time: a hat may arrive late, and a lost body is replaced
		Gone = Amount
		FadeHead()
	end
end

-- From above and a little behind, slowly moving away and round. Against a wall it stays closer.
local function CorpseView(): Pose
	local Torso = Last.Body and Last.Body:IsAlive() and Last.Body:Find("Torso")
	Last.At = Torso and Torso.Position or Last.At
	local Age = Now - Last.Since
	local Yaw = Last.Yaw + 0.1 * Age
	local From, Back = Keep(Last.At, Half - 1), Forward(Yaw, 0) * -(6.1 + 0.6 * Age)
	From = Vector3.new(From.X, math.max(From.Y + 5.6, 6.5), From.Z)
	return { At = From + Back * Open(From, From + Back, false), Yaw = Yaw, Pitch = -0.5 }
end

-- The blink -------------------------------------------------------------------------------------

local Shuts, Opens = 0.12, 0.25 -- seconds it takes
local Arrival = 3 -- seconds: whoever has just joined sees white blocks until the models and pictures have come
local Reason = 0 -- when there last was something that nobody may see
local Settled = 0 -- when somebody was last seen on their way

-- Whether somebody is not where the server says: on their chair, or behind the glass.
local function Astray(): boolean
	for Body in World.Query(Component.Character) do
		local At, S = Body.Position, State.SeatOf(Body)
		if At and (InRoom(At) ~= (S ~= nil) or (S and S.Alive and not S.Up and (At - Config.Seat(S.Seat)).Magnitude > 1)) then
			return true
		end
	end
	return false
end

-- Whether the light is off because this player is about to get a chair, or to leave it, or the body they are looking at. Whoever sits out, trades or
-- still learns how to play stays behind the glass (server/Roster), and so does everybody who is out when a game ends.
local function Moves(): boolean
	local Me = State.Me
	local Stays = Me.SitOut or State.Deal.Open or (State.Reading and not State.Own.Taught)
	return not State.Room.Power and State.Idle() and (Me.Role == "Guest" or Kindly == "Corpse" or (State.Room.Phase == "Lobby" and not Stays))
end

-- They do it while the light is off, and see nothing of it: not the bodies on their way, not the glass turning into mirrors, not the camera
-- going through it. Lost: right now the picture would be wrong.
local function Blink(Dt: number, Lost: boolean)
	if Lost or Now < Arrival or Moves() or (Kindly == "Corpse" and Last.Until - Now < Shuts) then
		Reason, Settled = Now, Now
	elseif View.Lid == 1 and Now < Reason + 1.5 and Astray() then -- not for ever: one who never gets there must not keep it dark
		Settled = Now
	end
	if Lost or (View.Lid < 1 and Moves() and Astray()) then -- on a bad line the word about the chairs comes together with that about the light
		View.Lid = 1
	elseif Now < Settled + 0.12 then
		View.Lid = math.min(View.Lid + Dt / Shuts, 1)
	else
		View.Lid = math.max(View.Lid - Dt / Opens, 0)
	end
end

-- Every frame -----------------------------------------------------------------------------------

-- Moves the camera. Returns whether it has nothing to show yet, or was put somewhere else without a way there.
local function Follow(Dt: number): boolean
	local Cam = World.Viewport.Camera
	local Steer = Cam and Cam.SteerInput
	if not Cam or not Steer then
		return true
	end
	local Turning = Cam.CameraOrbit
	if Turning and Turning.Active then
		Turning.Active = false
	end
	local Me = State.Me
	local Body = Players.Local and Players.Local.Avatar
	local Root = Body and Body.Position
	local Kind = KindNow()
	-- The body and the word that it sits at the table, or no longer does, come in different packets: the view waits for both. In the middle
	-- of a game it means that somebody just died, and they have to see that.
	if not Root or (Kind ~= "Corpse" and InRoom(Root) == (Kind == "Watch")) then
		return not Root or State.Idle()
	end
	local At = if Kind == "Seat" then Config.Seat(Me.Seat) else Root -- what the camera circles
	local Inward = Polar(At) -- towards the table

	-- The finger that points does not turn the view as well.
	if Me.Point and Input.PreferredInput == "Touch" then
		Steer.Yaw, Steer.Pitch = View.Yaw, View.Pitch
	end
	local Aside, Upward, Spread = TwoFingers()
	Steer.Yaw += Aside
	Steer.Pitch += Upward

	-- A new view, a new body, or the body was put somewhere else.
	local Far = (At - Focus).Magnitude
	local Jumped = false
	if Kind ~= Kindly or Body ~= Subject or (Kind ~= "Corpse" and Far > 2 + 30 * Dt) then
		Changed = Now
		Jumped = if Kind == "Watch" then View.Inside or Far > 5 else not View.Inside
		-- The camera glides there. It cuts for whoever is put across the table and has no time to lose: the one who chose somebody, back
		-- behind their own chair for the duel.
		Cut = Jumped or (Far > 5 and (At - Config.Behind(Me.Seat)).Magnitude < 2)
		Rose = if Kind == "Walk" and Kindly == "Seat" then Now else Rose
	end
	-- After a cut it takes the body a few frames to come to rest, and the look has to be right after that.
	local Rig = if Kind == "Seat" then Rigs[Config.Table().Key] elseif Kind == "Walk" then Rigs.Walk else Rigs.Watch
	-- Somebody walked up to this player and chose them. They come from behind, and the fight has begun: the first look is at them.
	local Foe = if Kind == "Walk" and Now < Rose + 0.25 then Rival(At) else nil
	if Foe then
		Steer.Yaw, Steer.Pitch = math.atan2(At.X - Foe.X, At.Z - Foe.Z), Rig.Pitch
	elseif (Now == Changed and (Kind == "Seat" or Kind == "Watch")) or (Cut and Now < Changed + 0.25) then
		Steer.Yaw, Steer.Pitch = Inward, Rig.Pitch
	end
	Kindly, Subject, Focus = Kind, Body, At

	Steer.Pitch = math.clamp(Steer.Pitch, -1.25, 1.1)
	if Kind == "Seat" then
		Steer.Yaw = Inward + math.clamp(Wrap(Steer.Yaw - Inward), -SeatTurn, SeatTurn)
	end
	View.Yaw, View.Pitch = Steer.Yaw, Steer.Pitch

	Lean = math.clamp(Lean + (if State.Shift then Dt else -Dt) / Slide, 0, 1)
	local To: Pose
	local Away = Near
	if Kind == "Corpse" then
		To = CorpseView()
	else
		Zoom(Rig, Input.Scroll + Spread)
		Distance += (Rig.Zoom - Distance) * (if Cut and Now == Changed then 1 else 1 - math.exp(-12 * Dt))
		To, Away = Orbit(At, Kind == "Watch", if Kind == "Seat" then Steep[Config.Table().Key] or 0 else 0)
	end
	if To.At ~= To.At then
		return false -- not a number: never let it in, every later place would be worked out from it
	end
	if Cut then
		Trip = nil
	elseif Now == Changed then
		Go(To, Foe ~= nil)
	end
	if Trip then
		Trip.Age += Dt
		if Trip.Age >= Trip.Time then
			Trip = nil
		end
	end
	Shown = if Trip then Between(Trip, To) else To
	View.Inside, View.Away = InRoom(Shown.At), Away

	-- On the way from one view to the next it is the camera itself that comes closer, or leaves.
	HideHead(math.clamp((2.4 - (if Trip then (Shown.At - Root - Eyes).Magnitude else Away)) / 1.2, 0, 1))
	local Free = Kind == "Walk" or Kind == "Watch"
	View.Walks = Free
	Input.MoveCharacter = Free and not State.Bag and not State.Reading
	-- Armed, just put somewhere, seen through the own eyes, or with shift lock, the body faces where the player looks. Otherwise it turns the
	-- way it walks: nobody can tell whom somebody looks at who is choosing.
	Input.RotationType = if Free and (Me.Weapon ~= "None" or Away < 1 or Trip or State.Shift) then "CameraRelative" else "MovementRelative"

	Tremble = math.max(Tremble - 1.7 * Dt, 0)
	local Force = Tremble * Tremble
	Cam.Position = Shown.At
	Cam.Rotation = Rotation.fromEuler(Vector3.new(
		math.deg(Shown.Pitch) + 5 * Force * math.noise(Now * 15, 0.5),
		math.deg(Shown.Yaw) + 5 * Force * math.noise(Now * 15, 7.5),
		4 * Force * math.noise(Now * 13, 3.5)
	))
	return Jumped
end

function View.Update(Dt: number)
	Now += Dt
	Aimed = nil
	Blink(Dt, Follow(Dt))
end

-- Aiming ----------------------------------------------------------------------------------------

-- Where on the screen the player points: the mouse, the last touch, or the middle on a gamepad and with shift lock. Nil before the first touch.
function View.Pointer(): Vector2?
	local Device = Input.PreferredInput
	if Device == "Touch" then
		return LastTouch
	elseif Device == "Gamepad" or State.Locked then
		return World.Viewport.Size * 0.5
	end
	return Input.MousePosition
end

-- What the pointer is over: the ray, and the first thing it hits that is not the player.
local function Cast(): Aim
	local Start, Way = World.Viewport:ScreenToRay(View.Pointer() or World.Viewport.Size * 0.5)
	local Origin, Dir = Start or Shown.At, Way or Forward(Shown.Yaw, Shown.Pitch) -- a window without a size has no rays
	local Body = Players.Local and Players.Local.Avatar
	local Root = Body and Body.Position
	-- Furniture between the camera and the player is behind the player's back and in nobody's way.
	local Behind = if Root then (Root + Eyes - Origin):Dot(Dir) else 0
	local Skip: { Entity } = {}
	local Glass, Chairs = World.Find("Map/Glass"), World.Find("Map/Chairs")
	if Body then
		table.insert(Skip, Body)
	end
	if Glass then
		table.insert(Skip, Glass)
	end
	local Chair: RaycastHit? = nil
	local Found: RaycastHit? = nil
	for _, Hit in Physics.RaycastAll(Origin, Dir, 250, { Exclude = Skip }) do
		local Part = Hit.Entity
		local Glassy = Part and Part.Transparency
		if not Part or (Glassy and Glassy.Transparency > 0.95) then
			continue
		elseif State.SeatOf(Part) then
			-- The collider of a chair is a box around whoever sits in it: a person in a chair counts before the chair.
			Found = Hit
			break
		elseif Hit.Distance > Behind then
			if Part.Parent ~= Chairs then
				Found = Chair or Hit
				break
			end
			Chair = Chair or Hit
		end
	end
	local Hit = Found or Chair
	return { Origin = Origin, Dir = Dir, At = if Hit then Hit.Position else Origin + Dir * 100, Hit = Hit and Hit.Entity }
end

-- The same for everybody who asks in one frame.
function View.Aim(): Aim
	local Got = Aimed or Cast()
	Aimed = Got
	return Got
end

-- A short camera kick, 0..1. Several at once do not add up.
function View.Shake(Strength: number)
	Tremble = math.max(Tremble, math.clamp(Strength, 0, 1))
end

function View.Start()
	Input.TouchBegan:Connect(function(Began: Touch, Processed: boolean)
		if not Processed and not Finger then
			Finger, LastTouch = Began.Id, Began.Position
		end
	end)
	Input.TouchMoved:Connect(function(Moved: Touch)
		if Moved.Id == Finger and not Pair then
			LastTouch = Moved.Position
		end
	end)
	Input.TouchEnded:Connect(function(Ended: Touch)
		if Ended.Id == Finger then
			Finger = nil
		end
	end)
	Net.On(Msg.Shot, function(Data)
		View.Shake(math.clamp(0.9 - ((Data.From :: Vector3) - Shown.At).Magnitude / 60, 0.3, 0.8))
	end)
	Net.On(Msg.Death, function(Data)
		-- This message comes before the one that takes the seat away.
		if State.Me.Role == "Guest" and Data.Seat == State.Me.Seat then
			Last = { Until = Now + Config.Time.Corpse, Since = Now, Body = Data.Corpse, At = Data.At, Yaw = Shown.Yaw }
			View.Shake(1)
		else
			local Far = ((Data.At :: Vector3) - Shown.At).Magnitude
			View.Shake(if Data.Cause == "Blast" then math.clamp(1.1 - Far / 60, 0.4, 0.95) else math.clamp(0.6 - Far / 80, 0.15, 0.5))
		end
	end)
end

return View
