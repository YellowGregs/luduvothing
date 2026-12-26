--!strict
-- Every arm and head at the table: pointing, stabbing, throwing, the gun, and the small life of people who just sit there.
-- The only module that turns limbs. It holds them once a tick, right after the engine has posed the bodies from their clips: the swing
-- of a walk cannot leak in, and a limb that is let go is back in its clip by itself.
-- (LimbPose would do the same from the inside, but on the own body the engine puts the server's value back every now and then, and the
-- arm drops for a moment.)
local Arsenal = require("@scripts/shared/Arsenal")
local Config = require("@scripts/shared/Config")
local Msg = require("@scripts/shared/Net")
local Skins = require("@scripts/shared/Skins")
local State = require("@scripts/client/State.client")

local Arms = {
	-- All from client/Present: in whose hands the present is or will be in a moment, by seat, 0 while nobody has it; how much they tremble, 0 to 1;
	-- and by how many degrees the own hands are higher than anybody else sees them.
	Holder = 0,
	Fear = 0,
	Lift = 0,
}

type Limb = {
	Part: Entity,
	Joint: Vector3, -- what it turns about, in the body's space
	Middle: Vector3, -- from there to the middle of the limb
	Want: Rotation, -- how it should be turned, in the body's space
	Weight: number, -- 0 the clip alone, 1 Want alone
}

type Spring = { Angle: number, Speed: number } -- degrees, and degrees a second: see Glide

type Figure = {
	Root: Vector3, -- where the body is and how it is turned, read once a tick
	Rot: Rotation,
	Facing: number, -- the same as a yaw in degrees
	Seat: number,
	Up: boolean,
	Weapon: string,
	Gone: boolean, -- no longer at the table: let go of the limbs, then forget
	Right: Limb,
	Left: Limb,
	Head: Limb,
	Gun: Entity?, -- in the right hand
	Lies: boolean, -- it is the revolver: laid down, it lies on the table at once
	Ahead: number, -- how far the right arm is pushed forward
	-- Pointing. Off is how far the arm still is from its target, in degrees: only a new target makes it glide, a walk does not.
	Pointed: boolean,
	UseLeft: boolean,
	At: Vector3,
	OffYaw: Spring,
	OffPitch: Spring,
	-- Looking, in degrees of the body.
	HeadYaw: Spring,
	HeadPitch: Spring,
	Glance: number, -- a seated person without anything to look at looks this way for a while
	Follow: number, -- or watches whoever walks about, by seat
	Bored: number, -- when they look for something new
	-- Times of the last stab, throw and shot, and since when the knife is held back.
	Struck: number,
	Threw: number,
	Fired: number,
	Clicked: number, -- pulled the trigger, and nothing happened
	Spun: number, -- spun the cylinder
	Reach: number, -- until when the hand waits on the table for the revolver
	Ready: number, -- until when both hands wait for the present
	Tossed: number, -- and when they threw it
	Held: number?,
}

local Figures: { [Entity]: Figure } = {}
local BySeat: { [number]: Figure } = {}
-- What each seat points at. Points from the server run out by themselves, the message that ends them may get lost.
local Aims: { [number]: { At: Vector3, Ends: number } } = {}
local Now = 0
local Mine = 0
local Noticed = 0

local Shoulder = Vector3.new(1.5, 0.5, 0) -- the right one, from the body's centre
local Eyes = Vector3.new(0, 1.5, 0)
local Long = -100 -- "a long time ago" for the times above

-- Degrees brought into -180..180.
local function Wrap(Angle: number): number
	return (Angle + 180) % 360 - 180
end

-- A critically damped spring: glides to Goal without overshoot.
local function Glide(S: Spring, Goal: number, Rate: number, Dt: number)
	local Off = S.Angle - Goal
	local Push = (S.Speed + Rate * Off) * Dt
	local Fade = math.exp(-Rate * Dt)
	S.Angle, S.Speed = Goal + (Off + Push) * Fade, (S.Speed - Rate * Push) * Fade
end

-- Yaw and pitch of a direction, in degrees. Yaw 0 is -Z, positive to the left.
local function Angles(Way: Vector3): (number, number)
	return math.deg(math.atan2(-Way.X, -Way.Z)), math.deg(math.atan2(Way.Y, math.sqrt(Way.X * Way.X + Way.Z * Way.Z)))
end

-- An arm held out straight in that direction.
local function Straight(Yaw: number, Pitch: number): Rotation
	return Rotation.fromEuler(Vector3.new(90 + Pitch, Yaw, 0))
end

-- Both hands round the present, in front of the chest: it hides neither the face of whoever has it nor, through the own eyes, the others.
local Grip, High = 24, -6 -- degrees: how far each hand turns in, and how far up
local Raised, Back = 92, 24 -- over the head, before it is thrown, and how much farther back they go the longer that takes
local Follows, Most = 0.45, 26 -- how much of the way to whom they mean both arms turn, and no further

-- The hand flat on the table, on the revolver.
local Rest = Straight(0, -8.5) * Rotation.fromEuler(Vector3.new(0, 90, 0))

-- Bodies --------------------------------------------------------------------------------------

local function Take(Body: Entity, Name: string, Joint: Vector3, Middle: Vector3): Limb?
	local Part = Body:Find(Name)
	return if Part then { Part = Part, Joint = Joint, Middle = Middle, Want = Rotation.Identity, Weight = 0 } else nil
end

-- The gun of whoever this is, in the paint they chose for it.
local function Own(F: Figure): Entity
	local View, Gun = State.Seats[F.Seat], Arsenal.Held(Arsenal.Gun, F.Right.Part)
	local Paint = if View then View.Gun else Arsenal.Paint
	Gun.Material, Gun.Mesh = Paint, Skins.Models[Paint] or Arsenal.Gun.Mesh
	return Gun
end

-- Nil until all limbs of a body that just arrived are there.
local function Meet(Body: Entity): Figure?
	local Right = Take(Body, "Right Arm", Shoulder, Vector3.new(0, -0.5, 0))
	local Left = Take(Body, "Left Arm", Vector3.new(-Shoulder.X, Shoulder.Y, 0), Vector3.new(0, -0.5, 0))
	local Head = Take(Body, "Head", Vector3.new(0, 1, 0), Vector3.new(0, 0.5, 0))
	if not Right or not Left or not Head then
		return nil
	end
	return {
		Root = Vector3.Zero,
		Rot = Rotation.Identity,
		Facing = 0,
		Seat = 0,
		Up = false,
		Weapon = "None",
		Gone = false,
		Right = Right,
		Left = Left,
		Head = Head,
		Ahead = 0,
		Pointed = false,
		UseLeft = false,
		At = Vector3.Zero,
		OffYaw = { Angle = 0, Speed = 0 },
		OffPitch = { Angle = 0, Speed = 0 },
		HeadYaw = { Angle = 0, Speed = 0 },
		HeadPitch = { Angle = 0, Speed = 0 },
		Glance = 0,
		Follow = 0,
		Bored = 0,
		Struck = Long,
		Threw = Long,
		Fired = Long,
		Clicked = Long,
		Spun = Long,
		Reach = Long,
		Ready = Long,
		Tossed = Long,
		Lies = false,
		Held = nil,
	}
end

-- Every frame: matches the figures to the people at the table. A body keeps its figure for as long as somebody alive sits or walks in it.
function Arms.Update(_Dt: number)
	if State.Me.Seat ~= Mine then
		Aims[Mine] = nil
		Mine = State.Me.Seat
	end
	table.clear(BySeat)
	for Seat, View in State.Seats do
		local Body = View.Body
		if Body and View.Alive and Body:IsAlive() then
			local F = Figures[Body] or Meet(Body)
			if F then
				Figures[Body] = F
				BySeat[Seat] = F
				if F.Weapon ~= View.Weapon then
					F.Pointed = false -- another way of holding the arm: start from where it is now
					Aims[Seat] = nil
				end
				F.Seat, F.Up, F.Weapon, F.Gone = Seat, View.Up, View.Weapon, false
			end
		end
	end
	for Body, F in Figures do
		if BySeat[F.Seat] ~= F then
			local View = State.Seats[F.Seat]
			if View and View.Body == Body then
				Figures[Body] = nil -- dead: a corpse belongs to the physics
			else
				F.Gone, F.Weapon = true, "None"
			end
		end
		-- A gun that the server put into the hand would be there for every client to find. So those who may know of it draw it themselves.
		if F.Weapon == "Gun" or F.Weapon == "Revolver" then
			F.Gun, F.Lies = F.Gun or Own(F), F.Weapon == "Revolver"
		elseif F.Gun and (F.Right.Weight == 0 or F.Lies) then
			F.Gun:Destroy() -- the arm is down
			F.Gun = nil
		end
	end
end

-- Arms ----------------------------------------------------------------------------------------

-- Moves a limb towards Goal, or back into its clip when there is none. Without a rate it is there at once.
local function Turn(L: Limb, Goal: Rotation?, Rate: number?, Dt: number)
	if Goal then
		L.Want = if Rate and L.Weight > 0 then L.Want:Lerp(Goal, 1 - math.exp(-Rate * Dt)) else Goal
		L.Weight = math.min(L.Weight + Dt / 0.25, 1)
	else
		L.Weight = math.max(L.Weight - Dt / 0.35, 0)
	end
end

-- Follows the point somebody aims at with one of the arms. Returns its direction in the body's space.
local function Follow(F: Figure, At: Vector3, Dt: number): (number, number)
	local Side = Wrap(Angles(At - F.Root) - F.Facing)
	local Left = false
	if F.Weapon == "None" then
		-- Further across the chest the right arm would sink into it. The gap in between keeps the arms from taking turns.
		Left = Side > (if not F.Pointed then 32 elseif F.UseLeft then 22 else 42)
	end
	local L = if Left then F.Left else F.Right
	local From = F.Root + F.Rot:Apply(L.Joint)
	local Yaw, Pitch = Angles(At - From)
	local OffYaw, OffPitch = F.OffYaw, F.OffPitch
	if not F.Pointed or Left ~= F.UseLeft then
		OffYaw.Angle, OffYaw.Speed, OffPitch.Angle, OffPitch.Speed = 0, 0, 0, 0
		if L.Weight > 0 then
			-- This arm was busy with something else: start from where it is.
			local WasYaw, WasPitch = Angles(L.Want:Apply(Vector3.new(0, -1, 0)))
			OffYaw.Angle, OffPitch.Angle = Wrap(WasYaw + F.Facing - Yaw), WasPitch - Pitch
		end
	elseif At ~= F.At then
		local WasYaw, WasPitch = Angles(F.At - From)
		OffYaw.Angle, OffPitch.Angle = Wrap(OffYaw.Angle + WasYaw - Yaw), OffPitch.Angle + WasPitch - Pitch
	end
	F.Pointed, F.UseLeft, F.At = true, Left, At
	-- The own arm sticks to the mouse. The others hear a new point 15 times a second and glide from one to the next.
	local Rate = if F.Seat == Mine then 42 else 13
	Glide(OffYaw, 0, Rate, Dt)
	Glide(OffPitch, 0, Rate, Dt)
	return Wrap(Yaw + OffYaw.Angle - F.Facing), math.clamp(Pitch + OffPitch.Angle, -65, 80)
end

-- The knife arm: how it should be held, how far it is pushed ahead, and how fast it gets there.
local function Knife(F: Figure, Yaw: number, Pitch: number): (Rotation, number, number)
	Yaw = math.clamp(Yaw, -70, 50)
	if Now - F.Struck < 0.13 then
		return Straight(Yaw + 4, Pitch + 2), 0.75, 48
	elseif Now - F.Threw < 0.2 then
		return Straight(Yaw + 14, Pitch - 32), 0.4, 24
	elseif F.Held then
		local Full = math.min((Now - F.Held) / Config.Knife.HoldFull, 1)
		-- Held as far back as it goes, the arm starts to tremble.
		local Tremble = if Full >= 1 then 2.4 * math.noise(Now * 17, F.Seat) else 0
		return Straight(Yaw - 6 + Tremble, 78 + 34 * Full + Pitch * 0.5 + Tremble), -0.25 * Full, 15
	end
	return Straight(Yaw * 0.3 + 5, -46 + 2 * math.sin(Now * 2.1 + F.Seat)), 0, 13
end

local function Gun(F: Figure, Yaw: number, Pitch: number): (Rotation, number)
	local Since = Now - F.Fired
	local Kick = math.exp(-Since / 0.11) * (1 - math.exp(-Since / 0.012)) + 0.12 * math.exp(-(Now - F.Clicked) / 0.05)
	-- At somebody on the left it lies across the chest, and a little ahead or it would sink into it.
	return Straight(math.clamp(Yaw, -125, 82), Pitch + 34 * Kick), 0.7 * math.clamp(Yaw / 40 - 1, 0, 1) - 0.45 * Kick
end

local function Carry(F: Figure, Yaw: number): (Rotation, Rotation)
	local Up, Turned = High + (if F.Seat == Mine then Arms.Lift else 0), math.clamp(Yaw * Follows, -Most, Most)
	local Shake = if F.Weapon == "Present" then Arms.Fear * Arms.Fear * 2.6 else 0
	Up += Shake * math.noise(Now * 14, F.Seat)
	Turned += Shake * math.noise(Now * 14, F.Seat + 0.5)
	return Straight(Turned + Grip, Up), Straight(Turned - Grip, Up)
end

-- With the present over the head, held back to throw it.
local function Heave(F: Figure, Yaw: number, Since: number): (Rotation, Rotation)
	local Full = math.min((Now - Since) / Config.Knife.HoldFull, 1)
	local Tremble = if Full >= 1 then 2.4 * math.noise(Now * 17, F.Seat) else 0 -- as with a knife
	local Up = Straight(0, Raised + Back * Full + Tremble)
	local Turned = Rotation.fromEuler(Vector3.new(0, math.clamp(Yaw * Follows, -Most, Most), 0))
	return Turned * Rotation.fromEuler(Vector3.new(0, 0, Grip)) * Up, Turned * Rotation.fromEuler(Vector3.new(0, 0, -Grip)) * Up
end

local function MoveArms(F: Figure, Dt: number)
	local Aim = if F.Gone then nil else Aims[F.Seat]
	if Aim and Now > Aim.Ends then
		Aims[F.Seat], Aim = nil, nil
	end
	local Yaw, Pitch = 0, 0
	if Aim then
		Yaw, Pitch = Follow(F, Aim.At, Dt)
	else
		F.Pointed = false
	end
	if F.Weapon ~= "Knife" and F.Weapon ~= "Present" then
		F.Held = nil
	end
	local Points = Aim ~= nil and F.Weapon == "None" -- at somebody. Whoever has just thrown the present swings their arms and runs
	local Right: Rotation?, Left: Rotation? = nil, nil
	local Ahead, Rate: number? = 0, nil
	if F.Weapon == "Knife" then
		Right, Ahead, Rate = Knife(F, Yaw, Pitch)
	elseif Now - F.Tossed < 0.28 then
		Right, Left, Rate = Straight(12, Pitch + 14), Straight(-12, Pitch + 14), 30
	elseif F.Held then
		Right, Left = Heave(F, Yaw, F.Held)
		Rate = 15
	elseif Now < F.Ready or F.Seat == Arms.Holder then
		Right, Left = Carry(F, Yaw)
		Rate = 16
	elseif F.Weapon == "Revolver" and Now - F.Spun < Config.Time.Twirl then
		Right, Rate = Straight(12, 40), 12
	elseif F.Weapon == "Gun" then
		Right, Ahead = Gun(F, Yaw, Pitch)
	elseif F.Weapon == "Revolver" and Aim then
		Right, Ahead = Gun(F, Yaw, Pitch)
		Rate = 25 -- up from the table
	elseif F.Weapon == "Revolver" or Now < F.Reach then
		Right, Rate = Rest, 12
	elseif Points and F.UseLeft then
		Left = Straight(math.clamp(Yaw, -50, 125), Pitch)
	elseif Points then
		Right = Straight(math.clamp(Yaw, -125, 50), Pitch)
	end
	Turn(F.Right, Right, Rate, Dt)
	Turn(F.Left, Left, Rate, Dt)
	F.Ahead += (Ahead - F.Ahead) * (1 - math.exp(-(Rate or 60) * Dt))
	-- The whole revolver twirls round the finger: from the other side of the table nobody could see the cylinder alone.
	local Part = (Now - F.Spun) / Config.Time.Twirl
	if F.Gun and F.Lies and Part < 1.2 then
		F.Gun.LocalRotation = Arsenal.Gun.Turn * Rotation.fromEuler(Vector3.new(-360 * 4 * (1 - (1 - math.min(Part, 1)) ^ 2), 0, 0))
	end
end

-- Heads ---------------------------------------------------------------------------------------

-- Where a head turns to, in degrees of the body, and how quickly. Seen: the seats of the people walking about.
local function Interest(F: Figure, Seen: { number }): (number, number, number)
	local Aim, Me, Walker = Aims[F.Seat], BySeat[Mine], BySeat[F.Follow]
	local Target: Vector3?, Share, Rate = nil, 1, 6
	if F.Seat == Noticed and Me and Me ~= F then
		Target, Rate = Me.Root, 9
	elseif Aim then
		Target, Share, Rate = Aim.At - Eyes, 0.6, 11
	elseif Walker and Walker ~= F and (Walker.Up or Walker.Weapon == "Revolver") and not F.Up and #Seen > 0 then
		Target = Walker.Root
	end
	if Target then
		local Yaw, Pitch = Angles(Target - F.Root)
		Yaw = Wrap(Yaw - F.Facing)
		if Aim or math.abs(Yaw) < 125 then -- nobody has eyes in the back of the head
			return math.clamp(Yaw * Share, -72, 72), math.clamp(Pitch * Share, -30, 35), Rate
		end
	end
	return if F.Up then 0 else F.Glance, if F.Up then 0 else -3, 5
end

local function MoveHead(F: Figure, Seen: { number }, Dt: number)
	if Now > F.Bored then
		-- Something new: mostly whoever is up, otherwise a face across the table or nothing in particular.
		local Busy = #Seen > 0 and not F.Up
		F.Follow = if Busy and math.random() < 0.85 then Seen[math.random(#Seen)] else 0
		F.Glance = if math.random() < 0.4 then 0 else math.random(-38, 38)
		F.Bored = Now + (if Busy then 1.2 + 2 * math.random() else 2 + 5 * math.random())
	end
	local Yaw, Pitch, Rate = Interest(F, Seen)
	Glide(F.HeadYaw, Yaw, Rate, Dt)
	Glide(F.HeadPitch, Pitch, Rate, Dt)
	Turn(F.Head, if F.Gone then nil else Rotation.fromEuler(Vector3.new(F.HeadPitch.Angle, F.HeadYaw.Angle, 0)), nil, Dt)
end

-- Every tick ----------------------------------------------------------------------------------

-- Right after the engine has posed the body, LocalRotation is what the clip wants.
local function Hold(L: Limb, Sway: number, Push: number)
	local Held: Rotation? = L.Want
	if L.Weight < 1 then
		Held = L.Part.LocalRotation
		if Held and L.Weight > 0 then
			Held = Held:Lerp(L.Want, L.Weight * L.Weight * (3 - 2 * L.Weight))
		elseif Sway == 0 then
			return
		end
	end
	if Held then
		if Sway ~= 0 then
			Held *= Rotation.fromEuler(Vector3.new(Sway, 0, 0))
		end
		L.Part.LocalRotation = Held
		L.Part.LocalPosition = L.Joint + Held:Apply(L.Middle) - Vector3.new(0, 0, Push)
	end
end

local function Tick(Dt: number)
	if Physics.Replaying then
		return
	end
	Now += Dt
	local Room, Seen = State.Room, {}
	local Light = Room.Lamp and Room.Power and not Room.Dark
	-- A body or a limb can vanish between two frames, and others may be looking at it: every body is read here, first of all, and nowhere
	-- else. Whoever lacks something is forgotten, and met again once they are whole.
	for Body, F in Figures do
		local Whole = Body:IsAlive() and F.Right.Part:IsAlive() and F.Left.Part:IsAlive() and F.Head.Part:IsAlive()
		local Root, Rot = if Whole then Body.Position else nil, if Whole then Body.Rotation else nil
		if Root and Rot then
			F.Root, F.Rot, F.Facing = Root, Rot, Rot:ToEuler().Y
			if (F.Up or F.Weapon == "Revolver") and Light and not F.Gone then
				table.insert(Seen, F.Seat)
			end
		else
			Figures[Body] = nil
		end
	end
	for Body, F in Figures do
		MoveArms(F, Dt)
		MoveHead(F, Seen, Dt)
		-- Breathing. Standing people have it in their idle clip already.
		local Breath = if F.Up or F.Gone then 0 else math.sin(Now * 1.5 + F.Seat * 1.7)
		Hold(F.Right, (1.3 - 0.8 * F.Right.Weight) * Breath, F.Ahead)
		Hold(F.Left, (1.3 - 0.8 * F.Left.Weight) * Breath, 0)
		Hold(F.Head, 0.9 * Breath, 0)
		if F.Gone and not F.Gun and F.Right.Weight + F.Left.Weight + F.Head.Weight == 0 then
			Figures[Body] = nil
		end
	end
end

-- Interface -----------------------------------------------------------------------------------
-- The local player's own moves are played at once through these calls; the same messages for their own seat are ignored later.

-- A stab.
function Arms.Swing(Seat: number)
	local F = BySeat[Seat]
	if F then
		F.Struck, F.Held = Now, nil
	end
end

-- The knife or the present held back, ready to throw.
function Arms.Raise(Seat: number, On: boolean)
	local F = BySeat[Seat]
	if F then
		F.Held = if On then F.Held or Now else nil
	end
end

-- The throw itself.
function Arms.Release(Seat: number)
	local F = BySeat[Seat]
	if F and State.Gift() then
		F.Tossed, F.Ready, F.Held = Now, Long, nil
	elseif F then
		F.Threw, F.Held = Now, nil
	end
end

-- A shot.
function Arms.Recoil(Seat: number)
	local F = BySeat[Seat]
	if F then
		F.Fired = Now
	end
end

-- The revolver comes sliding over the table: the hand is there before it.
function Arms.Reach(Seat: number)
	local F = BySeat[Seat]
	if F then
		F.Reach = Now + Config.Time.Slide + 0.4
	end
end

-- The present will be there after so many seconds: both hands wait for it.
function Arms.Await(Seat: number, Seconds: number)
	local F = BySeat[Seat]
	if F then
		F.Ready, F.Tossed = Now + Seconds + 0.4, Long
	end
end

-- Where the present is in somebody's hands, and how it is turned: ahead of the palms, and leaning back while it is over the head. Nil if they are
-- not there.
function Arms.Hands(Seat: number): (Vector3?, Rotation?)
	local F = BySeat[Seat]
	if not F or not (F.Right.Part:IsAlive() and F.Left.Part:IsAlive()) then
		return nil, nil
	end
	local Palm = Vector3.new(0, -1, 0) -- the end of an arm
	local Way = F.Right.Part:ToGlobalDirection(Palm) + F.Left.Part:ToGlobalDirection(Palm)
	local Along = if Way.Magnitude > 0.01 then Way.Unit else F.Rot.Forward
	local Over = math.clamp(Along.Y, 0, 1) -- 1: the arms point straight up
	local At = (F.Right.Part:ToGlobal(Palm) + F.Left.Part:ToGlobal(Palm)) / 2 + Along * (0.42 + 0.48 * Over) + Vector3.YAxis * (0.3 * (1 - Over))
	return At, F.Rot * Rotation.fromEuler(Vector3.new(40 * Over * Over, 0, 0))
end

-- Where the revolver lies in front of a chair: exactly where it is in the hand that rests on the table.
function Arms.Spot(Seat: number): (Vector3, Rotation)
	local Turn = Config.Facing(Seat)
	return Config.Seat(Seat) + Turn:Apply(Shoulder + Rest:Apply(Vector3.new(0, -0.5, 0) + Arsenal.Gun.At)), Turn * Rest * Arsenal.Gun.Turn
end

-- The trigger is pulled: the arm stays where it is, and from now on the server says where that is.
function Arms.Leave(Seat: number)
	local Aim = Aims[Seat]
	if Aim then
		Aim.Ends = Now + 0.5
	end
end

-- Holds the arm (or the gun in it) out towards a world point; nil lowers it. With a knife it only tells where a stab or throw goes.
function Arms.Aim(Seat: number, At: Vector3?)
	Aims[Seat] = if At then { At = At, Ends = math.huge } else nil
end

-- The person on this seat feels watched: they turn their head to the local player. 0 for nobody.
function Arms.Notice(Seat: number)
	Noticed = Seat
end

function Arms.Start()
	World.Query(Component.CharacterRig):System("Arms", function(_, Dt: number)
		Tick(Dt)
	end, "PostPhysics")
	Net.On(Msg.Aims, function(Data)
		-- The own arm is the player's own, but not once the trigger of the revolver is pulled, or while they hold it for somebody else.
		local Own = if State.Me.Weapon == "Revolver" and not State.Me.Point then 0 else Mine
		for Seat in Aims do
			if Seat ~= Own and not table.find(Data.Seat, Seat) then
				Aims[Seat] = nil
			end
		end
		for I, Seat in Data.Seat do
			if Seat ~= Own then
				Aims[Seat] = { At = Data.At[I], Ends = Now + 0.5 }
			end
		end
	end)
	Net.On(Msg.Swing, function(Data)
		if Data.Seat ~= Mine then
			Arms.Swing(Data.Seat)
		end
	end)
	Net.On(Msg.Raise, function(Data)
		if Data.Seat ~= Mine then
			Arms.Raise(Data.Seat, Data.On)
		end
	end)
	Net.On(Msg.Fly, function(Data)
		if Data.Seat ~= Mine then
			Arms.Release(Data.Seat)
		end
	end)
	Net.On(Msg.Revolver, function(Data)
		local F = BySeat[Data.Seat :: number]
		if F and F.Gun and Data.What == "Slide" then
			F.Gun.Visible = false -- from this moment on it is on the table: see client/Revolver
		elseif F and Data.What == "Spin" then
			F.Spun = Now
		elseif F and Data.What == "Click" then
			F.Clicked = Now
		end
	end)
	Net.On(Msg.Shot, function(Data)
		if Data.Seat ~= 0 and not State.Fired(Data.Seat) then
			Aims[Data.Seat] = { At = Data.To, Ends = Now + 0.8 }
			Arms.Recoil(Data.Seat)
		end
	end)
end

return Arms
