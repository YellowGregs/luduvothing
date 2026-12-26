--!strict
-- The present of Pass The Present: between the hands of whoever has it, in the air, or where it fell. It is thrown like a knife, on the very curve the
-- server flies it on, and the own throw starts at once (client/Flight). It beeps, faster and faster, and a light in its bow goes with that. Every
-- client counts the beeps out of the server's clock (server/Present says since when it burns, and for how long), so everybody hears the same, without
-- a message for each.
local Arms = require("@scripts/client/Arms.client")
local Arsenal = require("@scripts/shared/Arsenal")
local Config = require("@scripts/shared/Config")
local Flight = require("@scripts/client/Flight.client")
local Msg = require("@scripts/shared/Net")
local Sfx = require("@scripts/client/Sfx.client")
local State = require("@scripts/client/State.client")
local View = require("@scripts/client/View.client")

local Present = {}

-- On its way into somebody's hands. High: of the arc, Turns: it makes on the way.
type Way = { From: Vector3, Rot: Rotation, Age: number, Time: number, Falls: boolean, High: number, Turns: number }
-- Thrown, and nobody has it yet.
type Throw = {
	By: number, -- the seat
	On: Flight.Course,
	Since: number, -- when this screen heard of it
	Rot: Rotation?, -- how it was turned when it left the hands; nil: it is still there
	Landed: Flight.End?, -- it has hit something, as seen from here
	Speed: Vector3, -- and tumbles down from there
	To: number, -- who has caught it, while it is still on its way there on this screen
}

local Slow, Fast = 1.05, 0.1 -- seconds from one beep to the next, when it has just begun and when it goes off
local Stray = 0.2 -- and by how much of that each present may be slower or quicker
local Size = Vector3.new(1.284, 1.049, 1.113)
local Knot = Vector3.new(0.01, 0.36, -0.006) -- of the bow, from the middle
local Above = Vector3.new(0, 9, 0) -- the first one falls out of the dark, right into their hands
local Lift = 36 -- degrees: so much higher the own hands are while the camera is behind them, or the own head would hide the present
local Snatch = 0.12 -- seconds from where it hits somebody into their hands
local Patience = 1 -- seconds: if the server has not said by then that the own throw counts, it does not
local Spin = 640 -- degrees a second, in the air
local Weight = 70 -- how fast it falls once it has hit something
local TableTop = 2.95
local Faint, Near, Bright = 6, 1.5, 26 -- its light between two beeps, or nobody could tell in the dark who has it; the same in the own hands; and with a beep

local Thing: Entity? = nil
local Bead: Entity? = nil -- the light in the bow
local Seat = 0 -- in whose hands it is, or will be in a moment. 0: in nobody's
local Way: Way? = nil
local Throw: Throw? = nil
local Told = -math.huge -- when the server last said whose it is: the list of the seats says the same a moment later
local Lit, Beeps = 0, 0 -- which one it is, by the time it was lit, and how often it has beeped
local Flash = 0 -- of the light, 1..0
local Scraps: { { Part: Entity, At: Vector3, Speed: Vector3, Turn: Vector3, Spin: Vector3, Age: number } } = {}

local function Spawn(At: Vector3, Rot: Rotation): Entity
	local T = Arsenal.Ghost({ Name = "Present", Mesh = "assets/present.glb", Size = Size, Material = "CrateChristmas", Color = Color.White, Anchored = true, Position = At, Rotation = Rot })
	Bead = Arsenal.Ghost({
		Name = "Bead",
		Parent = T,
		Shape = "Sphere",
		Size = Vector3.new(0.17, 0.17, 0.17),
		LocalPosition = Knot,
		Color = Color.fromRGB(150, 14, 9),
		Material = "Neon",
		Light = { LightColor = Color.new(1, 0.1, 0.06), Intensity = Faint, Range = 9 },
		LightShadowOff = true,
		ShadowOff = true,
	})
	return T
end

local function Remove()
	if Thing and Thing:IsAlive() then
		Thing:Destroy()
	end
	Thing, Bead, Way, Throw = nil, nil, nil, nil
	Seat, Arms.Holder, Arms.Fear = 0, 0, 0
end

-- Where it is in somebody's hands. Nil: they are gone. Whoever dies is behind the glass a moment before the server says so.
local function Place(Whose: number): (Vector3?, Rotation?)
	local Person = State.Seats[Whose]
	local Body = Person and Person.Body
	local Root = if Body and Body:IsAlive() then Body.Position else nil
	if Root and math.max(math.abs(Root.X), math.abs(Root.Z)) < Config.Room.Half + 0.5 then
		return Arms.Hands(Whose)
	end
	return nil, nil
end

-- Into the hands of whoever sits on To, from where it is. If there is none yet it falls out of the dark over their head.
local function Go(To: number, Time: number, High: number, Turns: number)
	local T = if Thing and Thing:IsAlive() then Thing else nil
	local At, Rot = Place(To)
	local From = T and T.Position or (At or Config.Behind(To) + Vector3.YAxis) + Above
	local Turn = T and T.Rotation or Rot or Config.Facing(To)
	Thing = T or Spawn(From, Turn)
	Way = { From = From, Rot = Turn, Age = 0, Time = Time, Falls = T == nil, High = High, Turns = Turns }
	Seat, Throw, Told = To, nil, os.clock()
	Arms.Await(To, Time)
end

local function Glide(T: Entity, W: Way, Dt: number)
	W.Age += Dt
	local Part = math.min(W.Age / W.Time, 1)
	local At, Rot = Place(Seat)
	if At and Rot and W.Falls then
		T.Position = At + Above * (1 - Part * Part)
		T.Rotation = Rot * Rotation.fromEuler(Vector3.new(0, 200 * (1 - Part), 0))
	elseif At and Rot then
		T.Position = W.From:Lerp(At, Part) + Vector3.YAxis * (4 * Part * (1 - Part) * W.High)
		T.Rotation = W.Rot:Lerp(Rot, Part) * Rotation.fromEuler(Vector3.new(-360 * W.Turns * Part, 0, 0))
	end
	if Part >= 1 then
		Way = nil
	end
end

-- Thrown --------------------------------------------------------------------------------------------

local function Leave(By: number, From: Vector3, Velocity: Vector3, Own: boolean): Throw
	local X: Throw = {
		By = By,
		On = Flight.Course(From, Velocity, nil, Own, Config.Present.Radius, Config.Present.Edge),
		Since = os.clock(),
		Rot = nil,
		Landed = nil,
		Speed = Vector3.Zero,
		To = 0,
	}
	Throw, Way, Seat = X, nil, 0
	return X
end

-- The own throw: seen at once, the server will hear of it later.
function Present.Throw(From: Vector3, Velocity: Vector3)
	Leave(State.Me.Seat, From, Velocity, true)
end

-- It has hit something. From somebody it goes into their hands as soon as the server says so, from anything else it falls.
local function Land(T: Entity, X: Throw, End: Flight.End)
	X.Landed, X.Speed = End, Vector3.Zero
	if X.To ~= 0 then
		Go(X.To, Snatch, 0, 0)
	elseif End.Hit ~= "Body" then
		local In = X.On.Velocity - Vector3.YAxis * (Config.Knife.Gravity * End.Time)
		local Out = (In - End.Normal * (In:Dot(End.Normal) * 1.6)) * 0.25
		X.Speed = if Out.Magnitude > 16 then Out.Unit * 16 else Out
		T.Position = End.At + End.Normal * Config.Present.Edge
	end
end

local function Fly(T: Entity, X: Throw, Dt: number)
	local To, Hit = Flight.Step(X.On, Dt)
	if not To then
		local At, Rot = Place(X.By) -- still in their hands
		if At and Rot then
			T.Position, T.Rotation = At, Rot
		end
		return
	end
	local Turn = X.Rot
	if not Turn then
		Turn = T.Rotation :: Rotation
		X.Rot, X.On.Off, X.On.Fresh = Turn, (T.Position :: Vector3) - X.On.From, 0
	end
	T.Position = To + Flight.Beside(X.On)
	T.Rotation = (Turn :: Rotation) * Rotation.fromEuler(Vector3.new(-Spin * X.On.Age, 0, 0))
	X.On.At = To
	if Hit then
		Land(T, X, Hit)
	end
end

-- Down to the floor, or onto the table, where it comes to rest on one of its sides.
local function Tumble(T: Entity, X: Throw, Dt: number)
	local Was, Side = T.Position :: Vector3, Config.Room.Half - 0.6
	X.Speed -= Vector3.YAxis * (Weight * Dt)
	local At = Was + X.Speed * Dt
	local Low = (if Config.Edge(At) > 0 and Was.Y > TableTop then TableTop else 0) + Size.Y / 2
	local Rests = At.Y <= Low
	if Rests then
		local Up = -0.35 * X.Speed.Y
		X.Speed = Vector3.new(0.5 * X.Speed.X, if Up > 2 then Up else 0, 0.5 * X.Speed.Z)
	end
	T.Position = Vector3.new(math.clamp(At.X, -Side, Side), math.max(At.Y, Low), math.clamp(At.Z, -Side, Side))
	local Rot = T.Rotation :: Rotation
	T.Rotation = if Rests or At.Y < Low + 0.2
		then Rot:Lerp(Rotation.fromEuler(Vector3.new(0, Rot:ToEuler().Y, 0)), 1 - math.exp(-16 * Dt))
		else Rot * Rotation.fromEuler(Vector3.new(-0.5 * Spin * Dt, 0, 0))
end

-- Beeps ---------------------------------------------------------------------------------------------

-- How often it has beeped after Since seconds. Lap: how much slower this one is than the others.
local function Count(Since: number, Burns: number, Lap: number): number
	local Grows = math.log(Slow / Fast)
	return Burns / (Slow * Lap * Grows) * (math.exp(Grows * math.clamp(Since / Burns, 0, 1.1)) - 1)
end

local function Tick(T: Entity)
	local Room = State.Room
	if Room.Lit == 0 then
		Arms.Fear = 0
		return
	end
	local Since = World.Clock.ServerTime - Room.Lit
	local Lap = 1 + Stray * (2 * (math.sin(Room.Lit * 12.9898) * 43758.5453 % 1) - 1)
	local N, Part = math.floor(Count(Since, Room.Burns, Lap)), math.clamp(Since / Room.Burns, 0, 1)
	Arms.Fear = Part
	if Lit ~= Room.Lit then
		Lit = Room.Lit
		Beeps = math.max(N - 1, 0) -- whoever joins in the middle does not hear all of them at once
	end
	if N > Beeps then
		Beeps = N
		Flash = 1
		Sfx.Play("beep", T.Position, 0.75 + 0.25 * Part, 1 + 0.14 * Part)
	end
end

-- Paper ---------------------------------------------------------------------------------------------

-- What is left of it: bits of paper that come down slowly.
local function Tear(At: Vector3)
	for I = 1, 14 do
		local Side = Rotation.fromEuler(Vector3.new(0, 360 * math.random(), 0)):Apply(Vector3.new(1, 0, 0))
		local Wide = 0.14 + 0.2 * math.random()
		table.insert(Scraps, {
			Part = Arsenal.Ghost({
				Name = "Scrap",
				Shape = "Box",
				Position = At,
				Size = Vector3.new(Wide, 0.012, Wide * (0.6 + 0.6 * math.random())),
				Color = if I % 3 == 0 then Color.fromRGB(196, 158, 70) elseif I % 3 == 1 then Color.fromRGB(132, 18, 16) else Color.fromRGB(28, 66, 34),
				Material = "SmoothPlastic",
				Anchored = true,
				ShadowOff = true,
			}),
			At = At,
			Speed = Side * (5 + 13 * math.random()) + Vector3.YAxis * (5 + 12 * math.random()),
			Turn = Vector3.new(360 * math.random(), 360 * math.random(), 0),
			Spin = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 900,
			Age = 0,
		})
	end
end

local function Float(Dt: number)
	for I = #Scraps, 1, -1 do
		local S = Scraps[I]
		local Ground = (if Config.Edge(S.At) > 0 then TableTop else 0) + 0.03
		S.Age += Dt
		if S.At.Y > Ground then
			S.Speed = S.Speed * math.exp(-3.2 * Dt) - Vector3.YAxis * (11 * Dt) -- paper hardly falls
			S.At += S.Speed * Dt
			S.Turn += S.Spin * Dt
			if S.At.Y <= Ground then
				S.At, S.Turn = Vector3.new(S.At.X, Ground, S.At.Z), Vector3.new(0, S.Turn.Y, 0)
			end
			S.Part.Position, S.Part.Rotation = S.At, Rotation.fromEuler(S.Turn)
		end
		if S.Age > 9 or State.Room.Phase == "Lobby" then
			table.remove(Scraps, I)
			S.Part:Destroy()
		end
	end
end

-- Every frame ---------------------------------------------------------------------------------------

function Present.Update(Dt: number)
	Float(Dt)
	if not State.Gift() or State.Room.Phase ~= "Turn" then
		Remove()
		return
	end
	if Throw and Throw.On.Own and Throw.On.Id == 0 and os.clock() - Throw.Since > Patience then
		Throw = nil -- the server never heard of it: it is still in the own hands
	end
	if not Way and not Throw and os.clock() - Told > 0.5 then
		for S, Person in State.Seats do
			if Person.Weapon == "Present" then
				Seat = S -- whoever joins in the middle finds it there
			end
		end
	end
	if Seat == 0 and not Throw then
		return
	end
	Arms.Holder, Arms.Lift = Seat, Lift * math.clamp(View.Away / 4, 0, 1)
	local At, Rot = Place(Seat)
	if not Thing and At and Rot then
		Thing = Spawn(At, Rot)
	end
	local T = Thing
	if not T or not T:IsAlive() then
		return
	elseif Throw and Throw.Landed then
		if Throw.Landed.Hit ~= "Body" then
			Tumble(T, Throw, Dt)
		end
	elseif Throw then
		Fly(T, Throw, Dt)
	elseif Way then
		Glide(T, Way, Dt)
	elseif At and Rot then
		T.Position, T.Rotation = At, Rot
	end
	Tick(T)
	Flash = math.max(Flash - Dt / 0.13, 0)
	if Bead then
		local Least = if Seat ~= 0 and Seat == State.Me.Seat then Near else Faint
		Bead.Color = Color.fromRGB(150, 14, 9):Lerp(Color.fromRGB(255, 40, 24), Flash);
		(Bead.Light :: Light).Intensity = Least + (Bright - Least) * Flash
	end
end

function Present.Start()
	Net.On(Msg.Fly, function(Data)
		if State.Gift() then
			local X = Throw
			local Own = X and X.On.Own and X.On.Id == 0 and Data.Seat == State.Me.Seat -- already on its way here
			Flight.Confirm((if X and Own then X else Leave(Data.Seat, Data.From, Data.Velocity, false)).On, Data)
		end
	end)
	Net.On(Msg.Stick, function(Data)
		local X = if State.Gift() then Throw else nil
		if X and X.On.Id == Data.Id then
			local End = Flight.Ended(X.On, Data)
			-- If it only seemed to have landed, on it flies. But if somebody has it after all it goes to them from where it is.
			if not X.Landed or (End.Hit ~= "Body" and not Flight.Same(X.Landed, End)) then
				X.On.End, X.Landed = End, nil
			end
		end
	end)
	Net.On(Msg.Revolver, function(Data)
		if Data.What == "Catch" and Throw and not Throw.Landed then
			Throw.To = Data.To
		elseif Data.What == "Catch" then
			Go(Data.To, Snatch, 0, 0)
		elseif Data.What == "Toss" and Data.Seat == Data.To then
			Go(Data.To, Config.Present.Back, 1.6, 1)
		elseif Data.What == "Toss" then
			Go(Data.To, Config.Time.Toss, 3, 1)
		end
	end)
	Net.On(Msg.Death, function(Data)
		if Data.Cause == "Blast" then
			local T = Thing
			local At = if T and T:IsAlive() and not Way then T.Position else nil
			Remove()
			Told = os.clock()
			Flight.Blast(At or Data.At)
			Tear(At or Data.At)
		end
	end)
end

return Present
