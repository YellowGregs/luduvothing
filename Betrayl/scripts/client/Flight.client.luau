--!strict
-- What a fight leaves in the air and in the wood: thrown and stuck knives, the line and the flash of a shot, dust, the stain under a death.
-- The server decides what is hit. A knife is drawn on the very curve the server flies it on. The own one starts at once; where it seems
-- to land it waits for the server's word. The present flies on such a curve as well: client/Present draws it.
local Arsenal = require("@scripts/shared/Arsenal")
local Config = require("@scripts/shared/Config")
local Msg = require("@scripts/shared/Net")
local Rooms = require("@scripts/shared/Rooms")
local Skins = require("@scripts/shared/Skins")
local State = require("@scripts/client/State.client")

local Flight = {}

-- How a flight ends. Time counts from the hand.
export type End = { Time: number, At: Vector3, Dir: Vector3, Normal: Vector3, Hit: string }

-- A knife that sticks: where the blade goes in. In a body both At and Rot are in the space of the limb that carries it along.
type Limb = { Seat: number, Name: string }
type Rest = {
	End: End,
	Age: number,
	At: Vector3,
	Rot: Rotation,
	Limb: Limb?,
	Speed: number?, -- falling: it hit the bulb
}

-- The way of something that was thrown.
export type Course = {
	Id: number, -- 0: the own throw, not confirmed yet
	Own: boolean, -- thrown on this screen
	From: Vector3,
	Velocity: Vector3,
	Start: number, -- server time
	Age: number, -- how long it has flown on this screen
	At: Vector3, -- on the curve, last frame
	Off: Vector3, -- from the curve to the hand it left; fades away
	Fresh: number, -- how long ago Off was set
	Wide: number, -- as close to somebody as that it hits them
	Edge: number, -- half its thickness, where it meets a wall
	End: End?,
}
type Knife = Course & {
	Shape: Entity,
	Glint: Entity?, -- on its edge
	Lands: number, -- when it probably lands: it turns over so that the point is ahead then
	Rest: Rest?,
}

local Knives: { Knife } = {}
local Corpses: { [number]: Entity } = {} -- by seat
local Dead: { [number]: boolean } = {}
local Struck = -math.huge -- when a thrown knife last hit somebody

local Deep = 0.3 -- how much of the blade goes in
local Entry = Arsenal.Knife.Tip + Vector3.ZAxis * Deep -- the point of the knife that ends up at the surface
local Roll = Rotation.fromEuler(Vector3.new(0, 0, 60)) -- whoever it flies at sees more of the flat of the blade than of its edge
local Settle = 0.1 -- seconds until a knife has left the hand and follows its curve
local Limbs = { "Torso", "Head", "Right Arm", "Left Arm", "Right Leg", "Left Leg" }

-- Dust and light ----------------------------------------------------------------------------------

-- One emitter for each kind, moved to wherever it is needed.
local function Emitter(Name: string, Init: SpawnInit): Entity
	Init.Name = "Emitter"
	local Holder = World.Spawn({ Name = Name, Position = Vector3.new(0, -50, 0), Children = { Init } })
	return assert(Holder:Find("Emitter"))
end

local function Dusty(Name: string, Tint: Vector3): Entity
	return Emitter(Name, {
		ParticleEmitter = { Capacity = 64, Space = "World", Lifetime = NumberRange.new(0.35, 0.9), Size = NumberRange.new(0.3, 0.7), Color = Tint },
		ParticleSprite = { Texture = Particles.Textures.SmokePuff, Facing = "Camera", Blend = "AlphaByDepth", Emissive = 0 },
		ParticleFlipbook = {}, -- the texture is a sheet of 8 by 8 frames
		ParticleLit = { Influence = 1 },
		ParticleShapeSphere = { Radius = 0.08 },
		ParticleVelocityCone = { Direction = Vector3.YAxis, Angle = 38, Speed = NumberRange.new(1.5, 7) },
		ParticleDrag = { Coefficient = 5 },
		ParticleRotation = { Angle = NumberRange.new(0, 360), Spin = NumberRange.new(-50, 50) },
		ParticleColorRamp = { Opacity = NumberCurve.new({ { Time = 0, Value = 0.55 }, { Time = 0.3, Value = 0.35 }, { Time = 1, Value = 0 } }) },
	})
end

local Dust: Entity, Blood: Entity, Sparks: Entity, Muzzle: Entity
local Blaze: Entity -- the light of a shot
local Bright = 0 -- what is left of the last one, 1..0
local Force = 1 -- of the last one: a blast burns longer than a shot
local SHOT, FIRE = Color.new(1, 0.8, 0.5), Color.new(1, 0.47, 0.17) -- the light of each
local Fire: Entity, Embers: Entity, Smoke: Entity -- of a blast

local function Emit(From: Entity, At: Vector3, Dir: Vector3, Count: number)
	local Holder, Cone, Source = From.Parent :: Entity, From.ParticleVelocityCone, From.ParticleEmitter
	if Cone and Source then
		Holder.Position = At
		Cone.Direction = Dir * 0.99 -- a hair more than 1 is refused
		Source:Emit(Count)
	end
end

local function Flash(At: Vector3, Dir: Vector3)
	Blaze.Position = At + Dir * 0.3;
	(Blaze.Light :: Light).LightColor = SHOT
	Bright, Force = 1, 1
	Emit(Muzzle, At + Dir * 0.25, Dir, 3)
	Emit(Sparks, At, Dir, 10)
	Emit(Dust, At + Dir * 0.4, Dir, 4)
end

-- Bodies ------------------------------------------------------------------------------------------

local function HeldBy(Seat: number): Entity?
	local View = State.Seats[Seat]
	local Body = View and View.Body
	return if Body and Body:IsAlive() then Body:Find("Right Arm/Held") else nil
end

-- What is left of somebody. A player's own body goes on to the gallery, so a dead one only counts as a corpse when no player owns it.
local function BodyOf(Seat: number): Entity?
	local Corpse, View = Corpses[Seat], State.Seats[Seat]
	if Corpse and Corpse:IsAlive() then
		return Corpse
	end
	local Body = View and View.Body
	return if Body and Body:IsAlive() and not (Dead[Seat] and Players.Of(Body)) then Body else nil
end

-- Everybody the own throw may hit, as far as this client can tell.
local function Foes(): { Entity }
	local Out = {}
	for Seat, View in State.Seats do
		if View.Alive and Seat ~= State.Me.Seat and View.Body and View.Up then
			table.insert(Out, View.Body)
		end
	end
	return Out
end

-- The limb closest to a point, and point and rotation in its space, pulled into the limb if it lies beside it.
local function Pierced(At: Vector3, Rot: Rotation): (Limb?, Vector3, Rotation)
	local Best: Limb?, Least, Point, Turned = nil, 3, At, Rot
	for Seat in State.Seats do
		local Body = if Seat ~= State.Me.Seat then BodyOf(Seat) else nil
		for _, Name in if Body then Limbs else {} do
			local Part = (Body :: Entity):Find(Name)
			local Turn, Size = Part and Part.Rotation, Part and Part.Size
			if Part and Turn and Size then
				local Local, Half = Part:ToLocal(At), Size * 0.5
				local In = Vector3.new(math.clamp(Local.X, -Half.X, Half.X), math.clamp(Local.Y, -Half.Y, Half.Y), math.clamp(Local.Z, -Half.Z, Half.Z))
				if (Local - In).Magnitude < Least then
					Best, Least, Point, Turned = { Seat = Seat, Name = Name }, (Local - In).Magnitude, In, Turn:Inverse() * Rot
				end
			end
		end
	end
	return Best, Point, Turned
end

-- On the curve ------------------------------------------------------------------------------------

local function Burst(): { Entity }
	local Bulb = World.Find("Map/Lamp/Bulb")
	return if Bulb and not State.Room.Lamp then { Bulb } else {}
end

-- The first thing between two points of the curve, as this client sees the world.
local function Obstacle(C: Course, From: Vector3, To: Vector3, Time: number): End?
	local Way = To - From
	if Way.Magnitude < 1e-3 then
		return nil
	end
	local Bodies = if C.Own then Foes() else {} -- what somebody else has thrown is drawn after the server has decided
	local Body = if #Bodies > 0 then Physics.Spherecast(From, C.Wide, Way.Unit, Way.Magnitude, { Include = Bodies }) else nil
	local Wall = Arsenal.Solid(From, Way, C.Edge, Burst())
	if Body and (not Wall or Body.Distance < Wall.Distance) then
		return { Time = Time, At = Body.Position, Dir = Way.Unit, Normal = Body.Normal, Hit = "Body" }
	elseif Wall then
		return { Time = Time, At = Wall.Position, Dir = Way.Unit, Normal = Wall.Normal, Hit = if Wall.Entity.Name == "Bulb" then "Bulb" else "World" }
	end
	return nil
end

-- On a slow line the server lets it leave later than it was thrown here (Arsenal.Flown). The own one waits in the hand as long:
-- so it meets the same people here as there. What this screen shows is about 0.1 s old even without any way to the server.
local function Wait(): number
	local User = Players.Local and Players.Local.User
	return math.max(0.1 + (if User then User.RoundTrip / 1000 else 0) - Arsenal.Flown, 0)
end

-- Hand: where it is now. Own: thrown on this screen this moment, and the server will hear of it later.
function Flight.Course(From: Vector3, Velocity: Vector3, Hand: Vector3?, Own: boolean, Wide: number, Edge: number): Course
	return {
		Id = 0,
		Own = Own,
		From = From,
		Velocity = Velocity,
		Start = 0,
		Age = if Own then -Wait() else 0,
		At = From,
		Off = if Hand and (Hand - From).Magnitude < 4 then Hand - From else Vector3.Zero,
		Fresh = 0,
		Wide = Wide,
		Edge = Edge,
	}
end

-- Moves it on. Nil: it is still in the hand. Else the next place on the curve, and what it has hit on the way there.
function Flight.Step(C: Course, Dt: number): (Vector3?, End?)
	-- Somebody else's is already on its way when the news arrives: it starts in their hand all the same and catches up.
	local Behind = if C.Own then 0 else World.Clock.ServerTime - C.Start - C.Age - Dt
	C.Age += Dt + math.max(Behind, 0) * math.min(14 * Dt, 1)
	if C.Age < 0 then
		return nil, nil
	end
	C.Fresh += Dt
	local End = C.End
	local To = Arsenal.Place(C.From, C.Velocity, if End then math.min(C.Age, End.Time) else C.Age)
	return To, if End then (if C.Age >= End.Time then End else nil) else Obstacle(C, C.At, To, C.Age)
end

-- How far from the curve it is drawn: it comes out of a hand.
function Flight.Beside(C: Course): Vector3
	return C.Off * math.max(1 - C.Fresh / Settle, 0)
end

-- The same throw as the server has it. Should the own one differ, it slides over instead of jumping.
function Flight.Confirm(C: Course, Data: { Id: number, From: Vector3, Velocity: Vector3, Time: number })
	if C.Own then
		C.Age = math.max(C.Age, 0)
		local Off, Was = Flight.Beside(C), Arsenal.Place(C.From, C.Velocity, C.Age)
		C.From, C.Velocity = Data.From, Data.Velocity
		C.At = Arsenal.Place(C.From, C.Velocity, C.Age)
		C.Off, C.Fresh = Off + Was - C.At, 0
	end
	C.Id, C.Start = Data.Id, Data.Time
end

-- When the curve comes closest to a point.
local function TimeAt(C: Course, At: Vector3): number
	local T = 0
	for _ = 1, 4 do
		local V = C.Velocity - Vector3.YAxis * (Config.Knife.Gravity * T)
		T += (At - Arsenal.Place(C.From, C.Velocity, T)):Dot(V) / V:Dot(V)
	end
	return math.max(T, 0)
end

-- Where it has landed, says the server.
function Flight.Ended(C: Course, Data: { At: Vector3, Dir: Vector3, Normal: Vector3, Hit: string }): End
	return { Time = TimeAt(C, Data.At), At = Data.At, Dir = Data.Dir, Normal = Data.Normal, Hit = Data.Hit }
end

-- Whether both say the same, or it only seemed to have landed.
function Flight.Same(Seemed: End, End: End): boolean
	return Seemed.Hit == End.Hit and (Seemed.At - End.At).Magnitude <= 1.2
end

-- Knives ------------------------------------------------------------------------------------------

local function Remove(K: Knife)
	table.remove(Knives, table.find(Knives, K) :: number)
	if K.Shape:IsAlive() then -- else it went away with the corpse it stuck in
		K.Shape:Destroy()
	end
end

-- How much light the edge catches, 0..1.
local function Shine(K: Knife, Part: number)
	local Clear = K.Glint and K.Glint.Transparency
	if Clear then
		Clear.Transparency = Arsenal.Faint * (1 - Part)
	end
end

-- When it will probably land, if it meets nobody.
local function Foresee(K: Knife): number
	local At = K.From
	for Step = 1, Config.Knife.Life * 30 do
		local To = Arsenal.Place(K.From, K.Velocity, Step / 30)
		if Arsenal.Solid(At, To - At, K.Edge, Burst()) then
			return (Step - 0.5) / 30
		end
		At = To
	end
	return Config.Knife.Life
end

local function New(Seat: number, From: Vector3, Velocity: Vector3, Own: boolean): Knife
	local Hand = HeldBy(Seat)
	local Paint = Hand and Hand.Material or Arsenal.Paint -- the skin of the one that left the hand
	local Shape = Arsenal.Ghost({
		Name = "Thrown",
		Mesh = Skins.Models[Paint] or Arsenal.Knife.Mesh,
		Size = Arsenal.Knife.Size,
		Material = Paint,
		Color = Color.White,
		Anchored = true,
	})
	local K = Flight.Course(From, Velocity, Hand and Hand.Position, Own, Config.Knife.Radius, Arsenal.Edge) :: Knife
	K.Shape, K.Glint = Shape, Arsenal.Glint(Shape, Skins.Edges[Paint])
	K.Lands = Foresee(K)
	Shape.Visible = false -- until it has a place
	table.insert(Knives, K)
	return K
end

-- Sticks it into whatever it hit, or seems to have hit as seen from here.
local function Land(K: Knife, End: End)
	if End.Hit == "None" then
		Remove(K)
		return
	end
	local Dir, Steep = End.Dir, -End.Dir:Dot(End.Normal)
	if End.Hit == "World" and Steep < 0.45 then
		local Along = End.Dir + End.Normal * Steep -- it only grazed: still it goes in, not flat along the wall
		Dir = (if Along.Magnitude > 0.01 then Along.Unit * 0.89 else Vector3.Zero) - End.Normal * 0.45
	end
	local Limb: Limb?, At, Rot = nil, End.At, Rotation.lookAt(Dir.Unit) * Roll
	if End.Hit == "Body" then
		Limb, At, Rot = Pierced(At, Rot)
	end
	K.Rest = { End = End, Age = 0, At = At, Rot = Rot, Limb = Limb, Speed = if End.Hit == "Bulb" then 0 else nil }
	Shine(K, 0)
	if End.Hit == "World" then
		Emit(Dust, End.At, End.Normal, 5)
	elseif End.Hit == "Body" then
		Emit(Blood, End.At, End.Normal, 6)
	end
end

-- The own knife goes out of the hand, wherever the arm has carried it by now.
local function Leave(K: Knife)
	local Hand = HeldBy(State.Me.Seat)
	local At = Hand and Hand.Position
	if Hand and At then
		Hand.Visible = false
		K.Off, K.Fresh = At - K.From, 0
	end
end

local function Fly(K: Knife, Dt: number)
	local To, Hit = Flight.Step(K, Dt)
	if not To then
		return -- still in the hand
	elseif K.Own and not K.Shape.Visible then
		Leave(K)
	end
	local Way = To - K.At
	if Way.Magnitude > 1e-3 then
		local Ahead = Rotation.lookAt(Way.Unit)
		local Turned = 360 * math.max(math.round(K.Lands * 4.5), 1) * math.max(1 - K.Age / K.Lands, 0)
		local Rot = Ahead * Rotation.fromEuler(Vector3.new(Turned, 0, 0)) * Roll
		local Middle = To - (Ahead * Roll):Apply(Entry) + Flight.Beside(K)
		if K.Shape.Visible then
			Trails.Add(K.Shape.Position :: Vector3, Middle, 0.1, Color.new(0.07, 0.066, 0.058), 0.1)
		end
		K.Shape.Position = Middle
		K.Shape.Rotation = Rot
		K.Shape.Visible = true
		-- The edge catches some light whenever the blade is across its way. In a dark room that is all one sees coming.
		Shine(K, math.abs(math.sin(math.rad(Turned))) ^ 3)
		K.At = To
	end
	if Hit then
		Land(K, Hit)
	elseif K.Age > Config.Knife.Life + 1 then
		Remove(K)
	end
end

local function Stay(K: Knife, R: Rest, Dt: number)
	R.Age += Dt
	local Shape, Limb = K.Shape, R.Limb
	if Limb then
		local Body = BodyOf(Limb.Seat)
		local Part = Body and Body:Find(Limb.Name)
		if not Part then
			return
		elseif Shape.Parent ~= Part then
			Shape.Parent = Part -- again when a corpse takes the place of the body: a player keeps theirs
			R.Age = math.min(R.Age, 0.5)
		end
	end
	if R.Speed then
		-- The bulb is gone: the knife drops onto the table and stays there, point down.
		R.Speed += 120 * Dt
		local Way = Vector3.YAxis * (-R.Speed * Dt)
		local Under = Arsenal.Solid(R.At, Way, Arsenal.Edge, { World.Find("Map/Lamp/Bulb") :: Entity })
		R.Rot = R.Rot:Lerp(Rotation.lookAt(Vector3.new(0.2, -1, 0.1).Unit) * Roll, math.min(9 * Dt, 1))
		R.At = if Under then Under.Position else R.At + Way
		if Under then
			R.Speed, R.Age = nil, 0
			Emit(Dust, R.At, Vector3.YAxis, 4)
		end
	elseif R.Age - Dt > 0.7 then
		return -- hangs still
	end
	-- It quivers for a moment, around the place where it went in.
	local Swing = 9 * math.exp(-R.Age * 8) * math.sin(R.Age * 85)
	local Rot = R.Rot * Rotation.fromEuler(Vector3.new(0, Swing, 0))
	local At = R.At - Rot:Apply(Entry)
	if Limb then
		Shape.LocalPosition, Shape.LocalRotation = At, Rot
	else
		Shape.Position, Shape.Rotation = At, Rot
	end
	Shape.Visible = true
end

local function Find(Id: number): Knife?
	for _, K in Knives do
		if K.Id == Id then
			return K
		end
	end
	return nil
end

-- The own knife, thrown this moment: the server will hear of it later.
function Flight.Throw(From: Vector3, Velocity: Vector3)
	New(State.Me.Seat, From, Velocity, true)
end

-- A throw the server never confirmed did not happen: the knife is still in the hand.
local function Forget(K: Knife)
	Remove(K)
	local Hand = HeldBy(State.Me.Seat)
	if Hand then
		Hand.Visible = true
	end
end

-- Shots -------------------------------------------------------------------------------------------

local function Shoot(From: Vector3, To: Vector3, Hit: string)
	local Dir = (To - From).Unit
	Flash(From, Dir)
	Trails.Add(From, To, 0.07, Color.new(1, 0.86, 0.62), 0.07)
	if Hit == "Body" then
		Emit(Blood, To, -Dir, 10)
	end
end

-- Out of the gun in somebody's hand.
function Flight.Fire(Seat: number, To: Vector3, Hit: string)
	local Gun = HeldBy(Seat)
	Shoot(if Gun and Gun.Position then Gun:ToGlobal(Skins.Tips[Gun.Material :: string] or Arsenal.Gun.Tip) else Config.Seat(Seat), To, Hit)
end

-- What was in the present goes off.
function Flight.Blast(At: Vector3)
	Blaze.Position = At + Vector3.YAxis * 0.4;
	(Blaze.Light :: Light).LightColor = FIRE
	Bright, Force = 1, 6
	Emit(Fire, At, Vector3.YAxis, 26)
	Emit(Embers, At, Vector3.YAxis, 60)
	Emit(Smoke, At, Vector3.YAxis, 26)
	Emit(Blood, At, Vector3.YAxis, 12)
end

-- The dead ----------------------------------------------------------------------------------------

type Stain = { Spots: { Entity }, Fits: { number }, Age: number, Wide: number, Left: number }
local Stains: { Stain } = {}
local Clean = true -- a new game: what is on the floor fades

-- A dark pool on whatever the body came to lie on: three discs, so that the edge is not a circle. They are sunk into the floor
-- and thick enough to show on it everywhere: its rings are only drawn, and up to 0.04 higher than what a ray finds.
local function Spill(Seat: number)
	local Body = BodyOf(Seat)
	local Torso = Body and Body:Find("Torso")
	local At = Torso and Torso.Position
	local Chairs = World.Find("Map/Chairs")
	local Under = if At and Chairs then Arsenal.Solid(At, Vector3.YAxis * -8, 0.05, { Chairs }) else nil
	if not Under or Clean then
		return
	end
	local S: Stain = { Spots = {}, Fits = {}, Age = 0, Wide = 4.2 + math.random() * 0.8, Left = 1 } -- wider than the body that lies on it
	local Wood = Under.Entity == Rooms.Table() -- no farther than its edge
	for I = 1, 3 do
		local Angle = math.random() * math.pi * 2
		local Out = S.Wide * (if I == 1 then 0.12 else 0.36)
		local Spot = Under.Position + Vector3.new(math.cos(Angle) * Out, 0.004 * I, math.sin(Angle) * Out)
		S.Fits[I] = if Wood then math.max(2 * Config.Edge(Spot), 0.01) else S.Wide
		S.Spots[I] = Arsenal.Ghost({
			Name = "Stain",
			Shape = "Cylinder",
			Position = Spot,
			Anchored = true,
			ShadowOff = true,
			Color = Color.fromRGB(92, 14, 12),
			Material = "SmoothPlastic",
			Transparency = { Transparency = 1 },
		})
	end
	table.insert(Stains, S)
end

local function Spread(S: Stain, Dt: number)
	S.Age += Dt
	if Clean then
		S.Left -= Dt / 1.5
	end
	if S.Age > 4 + Dt and S.Left == 1 then
		return -- dry
	end
	local Part = 1 - (1 - math.min(S.Age / 4, 1)) ^ 3
	for I, Spot in S.Spots do
		local Wide = math.min(S.Wide * (if I == 1 then 1 else 0.9 - 0.15 * I), S.Fits[I]) * (0.15 + 0.85 * Part)
		Spot.Size = Vector3.new(Wide, 0.1, Wide);
		(Spot.Transparency :: Transparency).Transparency = 1 - 0.88 * math.clamp(S.Left, 0, 1)
	end
	if S.Left <= 0 then
		table.remove(Stains, table.find(Stains, S) :: number)
		for _, Spot in S.Spots do
			Spot:Destroy()
		end
	end
end

-- Running -----------------------------------------------------------------------------------------

function Flight.Update(Dt: number)
	for _, K in table.clone(Knives) do
		if not K.Shape:IsAlive() then
			Remove(K)
		elseif K.Own and K.Id == 0 and K.Age + (if K.Rest then K.Rest.Age else 0) > 1 then
			Forget(K)
		elseif K.Rest then
			Stay(K, K.Rest, Dt)
		else
			Fly(K, Dt)
		end
	end
	for _, S in table.clone(Stains) do
		Spread(S, Dt)
	end
	if Bright > 0 then
		Bright = math.max(Bright - Dt / (0.09 * Force), 0);
		(Blaze.Light :: Light).Intensity = 1300 / math.sqrt(Force) * Bright * Bright
	end
end

function Flight.Start()
	Dust, Blood = Dusty("Dust", Vector3.new(0.4, 0.32, 0.24)), Dusty("Blood", Vector3.new(0.16, 0.03, 0.025))
	Sparks = Emitter("Sparks", {
		ParticleEmitter = { Capacity = 48, Space = "World", Lifetime = NumberRange.new(0.06, 0.2), Size = NumberRange.new(0.05, 0.1), Color = Vector3.new(1, 0.72, 0.38) },
		ParticleSprite = { Texture = Particles.Textures.Spark, Facing = "Camera", Blend = "Additive", Emissive = 8 },
		ParticleVelocityCone = { Direction = Vector3.YAxis, Angle = 32, Speed = NumberRange.new(8, 30) },
		ParticleGravity = { Scale = 1 },
	})
	Muzzle = Emitter("Muzzle", {
		ParticleEmitter = { Capacity = 12, Space = "World", Lifetime = NumberRange.new(0.04, 0.07), Size = NumberRange.new(0.8, 1.7), Color = Vector3.new(1, 0.78, 0.45) },
		ParticleSprite = { Texture = Particles.Textures.Spark, Facing = "Camera", Blend = "Additive", Emissive = 12 },
		ParticleVelocityCone = { Direction = Vector3.YAxis, Angle = 8, Speed = NumberRange.new(2, 12) },
		ParticleRotation = { Angle = NumberRange.new(0, 360), Spin = NumberRange.new(0, 0) },
	})
	Fire = Emitter("Fire", {
		ParticleEmitter = { Capacity = 40, Space = "World", Lifetime = NumberRange.new(0.18, 0.5), Size = NumberRange.new(1.4, 3.6), Color = Vector3.new(1, 0.4, 0.12) },
		ParticleSprite = { Texture = Particles.Textures.FireLoop, Facing = "Camera", Blend = "Additive", Emissive = 1.6 },
		ParticleFlipbook = {},
		ParticleShapeSphere = { Radius = 0.7 },
		ParticleVelocityCone = { Direction = Vector3.YAxis, Angle = 180, Speed = NumberRange.new(4, 17) },
		ParticleDrag = { Coefficient = 6 },
		ParticleRotation = { Angle = NumberRange.new(0, 360), Spin = NumberRange.new(-120, 120) },
		ParticleColorRamp = { Opacity = NumberCurve.new({ { Time = 0, Value = 1 }, { Time = 0.35, Value = 0.7 }, { Time = 1, Value = 0 } }) },
	})
	Embers = Emitter("Embers", {
		ParticleEmitter = { Capacity = 80, Space = "World", Lifetime = NumberRange.new(0.25, 1.1), Size = NumberRange.new(0.05, 0.16), Color = Vector3.new(1, 0.6, 0.25) },
		ParticleSprite = { Texture = Particles.Textures.Spark, Facing = "Camera", Blend = "Additive", Emissive = 9 },
		ParticleVelocityCone = { Direction = Vector3.YAxis, Angle = 180, Speed = NumberRange.new(8, 42) },
		ParticleGravity = { Scale = 1 },
		ParticleDrag = { Coefficient = 1.5 },
	})
	Smoke = Emitter("Smoke", {
		ParticleEmitter = { Capacity = 40, Space = "World", Lifetime = NumberRange.new(0.9, 2.6), Size = NumberRange.new(1.6, 3.8), Color = Vector3.new(0.2, 0.185, 0.17) },
		ParticleSprite = { Texture = Particles.Textures.SmokePuff, Facing = "Camera", Blend = "AlphaByDepth", Emissive = 0 },
		ParticleFlipbook = {},
		ParticleLit = { Influence = 1 },
		ParticleShapeSphere = { Radius = 0.8 },
		ParticleVelocityCone = { Direction = Vector3.YAxis, Angle = 180, Speed = NumberRange.new(2, 11) },
		ParticleDrag = { Coefficient = 3.4 },
		ParticleRotation = { Angle = NumberRange.new(0, 360), Spin = NumberRange.new(-40, 40) },
		ParticleColorRamp = { Opacity = NumberCurve.new({ { Time = 0, Value = 0 }, { Time = 0.08, Value = 0.6 }, { Time = 0.4, Value = 0.4 }, { Time = 1, Value = 0 } }) },
	})
	Blaze = World.Spawn({ Name = "Flash", Position = Vector3.new(0, -50, 0), Light = { LightColor = SHOT, Intensity = 0, Range = 45 } })

	Net.On(Msg.Fly, function(Data)
		if not State.Gift() then
			local Own = if Data.Seat == State.Me.Seat then Find(0) else nil
			Flight.Confirm(Own or New(Data.Seat, Data.From, Data.Velocity, false), Data)
		end
	end)
	Net.On(Msg.Stick, function(Data)
		local K = Find(Data.Id)
		if not K then
			return
		elseif not K.Shape:IsAlive() then
			Remove(K) -- it seemed to stick in somebody who has just left
			return
		end
		if Data.Hit == "Body" then
			Struck = os.clock()
		end
		local End, Rest = Flight.Ended(K, Data), K.Rest
		if not Rest or not Flight.Same(Rest.End, End) then
			K.End, K.Rest = End, nil -- if it only seemed to have landed, on it flies
			K.Shape.Parent = World
		end
	end)
	Net.On(Msg.Gone, function(Data)
		local K = Find(Data.Id)
		if K then
			Remove(K)
		end
	end)
	Net.On(Msg.Shot, function(Data)
		if Data.Seat == 0 then
			Shoot(Data.From, Data.To, Data.Hit) -- from behind the glass
		elseif not State.Fired(Data.Seat) then
			Flight.Fire(Data.Seat, Data.To, Data.Hit)
		end
	end)
	Net.On(Msg.Death, function(Data)
		Dead[Data.Seat], Corpses[Data.Seat] = true, Data.Corpse :: Entity
		if Data.Cause == "Knife" and os.clock() - Struck > 0.1 then -- a stab
			local Push = Data.Push :: Vector3
			Emit(Blood, Data.At, Vector3.new(-Push.X, 4, -Push.Z).Unit, 8)
		end
		task.delay(1.1, Spill, Data.Seat) -- it lies still by then
	end)
	local Place = Config.Place
	State.RoomChanged:Connect(function()
		Clean = State.Room.Phase == "Lobby"
		if Clean then
			table.clear(Dead)
			table.clear(Corpses)
		end
		if Place ~= Config.Place then
			Place = Config.Place
			for _, S in Stains do
				S.Left = 0 -- they belong to the other room
			end
		end
	end)
end

return Flight
