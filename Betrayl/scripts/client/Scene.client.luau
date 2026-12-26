--!strict
-- The small moving picture on a page of client/Guide: the table from above, drawn with nothing but dots and lines. What happens in it is a play
-- in client/Plays, a function that moves people about and waits, again and again. Red is whoever has a weapon or the present, a ring is somebody dead.
local Type = require("@scripts/client/Type.client")

type Person = {
	Dot: Entity,
	Arm: Entity,
	Angle: number, -- where they are: 0 is at the lower edge, and how far from the middle
	Far: number,
	From: Vector2, -- the way they are on, as angle and distance
	To: Vector2,
	Age: number,
	Time: number,
	Target: number?, -- whom their arm is on
	Way: number, -- the angle of the arm, in radians
	Reach: number, -- 0: it is down
	Armed: boolean,
	Red: number, -- 0..1, on its way to Armed
	Alive: boolean,
	Life: number, -- 0..1, on its way to Alive
}
-- Long: of a knife that flies; a shot is a whole line. Thick: of what is no line at all.
type Flash = { Line: Entity, From: Vector2, To: Vector2, Age: number, Time: number, Long: number?, Thick: number? }

local PEOPLE = 8
local TABLE, CHAIR, FLOOR = 0.5, 0.7, 0.93 -- how far out they are, as a share of half the picture
local DOT, ARM, THICK = 0.075, 0.17, 0.028
local RED = Color.fromRGB(214, 44, 32)
local LIT = 0.09 -- opacity of the table under the lamp
local DIM = 0.22 -- of people in the dark

local Scene = {}
Scene.__index = Scene
export type Scene = typeof(setmetatable(
	{} :: {
		Root: Entity,
		Table: Entity,
		Lamp: Entity,
		Ring: Entity, -- a click, or in red a beep
		Words: Type.Label, -- in the middle of the table
		People: { Person },
		Flashes: { Flash },
		Half: number, -- of the picture, in interface points
		Lit: boolean,
		Light: number, -- 0..1, on its way to Lit
		Clicked: number, -- how long ago
		Where: number, -- and on whom
		Beeps: boolean, -- it is no click
		Play: ((any) -> ())?,
		Thread: thread?,
		Left: number, -- seconds until the play goes on
		Show: number, -- 0..1: every round begins and ends out of nothing
		Ending: boolean,
	},
	Scene
))
Scene.Count, Scene.Floor = PEOPLE, FLOOR

local function Towards(From: number, To: number, Step: number): number
	return if From < To then math.min(From + Step, To) else math.max(From - Step, To)
end

local function Ease(T: number): number
	T = math.clamp(T, 0, 1)
	return T * T * (3 - 2 * T)
end

local function Home(N: number): number
	return (N - 1) / PEOPLE * 2 * math.pi
end

local function Spot(Angle: number, Far: number): Vector2
	return Vector2.new(math.sin(Angle), math.cos(Angle)) * Far
end

local function At(P: Person): Vector2
	return Spot(P.Angle, P.Far)
end

function Scene.New(Parent: Entity): Scene
	local Middle = Vector2.new(0.5, 0.5)
	local Root = World.Spawn({ Name = "Scene", Parent = Parent, UIRect = {}, UIGroupOpacity = 0 })
	local function Panel(Order: number): Entity
		return World.Spawn({ Parent = Root, UIRect = { AnchorPoint = Middle }, UIPanel = { Color = Type.Bone, Opacity = 0 }, UIOrder = { ZIndex = Order } })
	end
	local Table = Panel(0)
	Table:Add(Component.UIBorder)
	Table.UIBorder = { Width = 1, Color = Type.Bone, Opacity = 0.4 }
	local Ring = World.Spawn({ Parent = Root, UIRect = { AnchorPoint = Middle }, UIBorder = { Width = 1.5, Color = Type.Bone, Opacity = 0 }, UIOrder = { ZIndex = 4 } })
	local self: Scene = setmetatable({
		Root = Root,
		Table = Table,
		Lamp = Panel(1),
		Ring = Ring,
		Words = Type.Label(World.Spawn({ Parent = Root, UIRect = {}, UIOrder = { ZIndex = 1 } }), { Size = 19, Align = "Center", Opacity = 0.7 }),
		People = {},
		Flashes = {},
		Half = 0,
		Lit = true,
		Light = 1,
		Clicked = math.huge,
		Where = 0,
		Beeps = false,
		Play = nil,
		Thread = nil,
		Left = 0,
		Show = 0,
		Ending = false,
	}, Scene) :: any
	for N = 1, PEOPLE do
		local Arm, Dot = Panel(2), Panel(3)
		Dot:Add(Component.UIBorder)
		Dot.UIBorder = { Width = 1.5, Color = Type.Bone, Opacity = 0 }
		self.People[N] = {
			Dot = Dot,
			Arm = Arm,
			Angle = Home(N),
			Far = CHAIR,
			From = Vector2.Zero,
			To = Vector2.Zero,
			Age = 0,
			Time = 0,
			Target = nil,
			Way = 0,
			Reach = 0,
			Armed = false,
			Red = 0,
			Alive = true,
			Life = 1,
		}
	end
	return self
end

-- What a play can do ----------------------------------------------------------------------------

function Scene.Wait(_self: Scene, Seconds: number)
	coroutine.yield(Seconds)
end

-- The lamp goes on or off.
function Scene.Lamps(self: Scene, On: boolean)
	self.Lit = On
end

function Scene.Say(self: Scene, Text: string)
	self.Words:Set(Text)
end

-- Somebody's arm goes up, or down again.
function Scene.Point(self: Scene, N: number, Whom: number?)
	local P = self.People[N]
	if Whom and P.Reach == 0 then
		local Way = At(self.People[Whom]) - At(P)
		P.Way = math.atan2(Way.Y, Way.X)
	end
	P.Target = Whom
end

function Scene.Lower(self: Scene)
	for N in self.People do
		self:Point(N, nil)
	end
end

function Scene.Arm(self: Scene, N: number, On: boolean)
	self.People[N].Armed = On
end

-- Somebody walks: so many chairs further round the table, and to that distance from the middle.
function Scene.Walk(self: Scene, N: number, Chairs: number, Far: number, Seconds: number)
	local P = self.People[N]
	P.From, P.To = Vector2.new(P.Angle, P.Far), Vector2.new(P.Angle + Chairs / PEOPLE * 2 * math.pi, Far)
	P.Age, P.Time = 0, Seconds
end

function Scene.Rise(self: Scene, N: number)
	self:Walk(N, 0, FLOOR, 0.4)
end

-- Back to the own chair, on the shorter way.
function Scene.Sit(self: Scene, N: number)
	local P = self.People[N]
	local Turn = (Home(N) - P.Angle + math.pi) % (2 * math.pi) - math.pi
	P.From, P.To = Vector2.new(P.Angle, P.Far), Vector2.new(P.Angle + Turn, CHAIR)
	P.Age, P.Time = 0, 0.4 + math.abs(Turn) * 0.5
	P.Armed, P.Target = false, nil
end

function Scene.Click(self: Scene, N: number)
	self.Clicked, self.Where, self.Beeps = 0, N, false
end

-- The present beeps in somebody's hands.
function Scene.Beep(self: Scene, N: number)
	self.Clicked, self.Where, self.Beeps = 0, N, true
end

function Scene.Fall(self: Scene, N: number)
	local P = self.People[N]
	P.Alive, P.Armed, P.Target = false, false, nil
	P.Time = 0
end

local function Streak(self: Scene, From: Vector2, To: Vector2, Seconds: number, Long: number?, Thick: number?)
	local Line = World.Spawn({
		Parent = self.Root,
		UIRect = { AnchorPoint = Vector2.new(0.5, 0.5) },
		UIPanel = { Color = RED, Opacity = 0 },
		UIOrder = { ZIndex = 4 },
	})
	table.insert(self.Flashes, { Line = Line, From = From, To = To, Age = 0, Time = Seconds, Long = Long, Thick = Thick })
end

-- A shot. By 0 comes from outside, from behind the glass.
function Scene.Shoot(self: Scene, By: number, Whom: number)
	local To = At(self.People[Whom])
	Streak(self, if By > 0 then At(self.People[By]) else To * (1.45 / To.Magnitude), To, 0.35)
	self:Fall(Whom)
end

-- The knife is on its way for as long as the play waits here.
function Scene.Throw(self: Scene, By: number, Whom: number, Hits: boolean)
	local From, To = At(self.People[By]), At(self.People[Whom])
	Streak(self, From, if Hits then To else From + (To - From) * 1.25, 0.35, 0.16)
	self:Wait(0.35)
	if Hits then
		self:Fall(Whom)
	end
end

-- The present, for as long as the play waits here. By 0: out of the dark in the middle.
function Scene.Toss(self: Scene, By: number, Whom: number)
	if By > 0 then
		self:Arm(By, false)
	end
	Streak(self, if By > 0 then At(self.People[By]) else Vector2.Zero, At(self.People[Whom]), 0.4, 0.075, 0.075)
	self:Wait(0.4)
	self:Arm(Whom, true)
end

-- The rest ---------------------------------------------------------------------------------------

local function Clear(self: Scene)
	for _, F in self.Flashes do
		F.Line:Destroy()
	end
	table.clear(self.Flashes)
	for N, P in self.People do
		P.Angle, P.Far, P.Time = Home(N), CHAIR, 0
		P.Target, P.Reach = nil, 0
		P.Armed, P.Red = false, 0
		P.Alive, P.Life = true, 1
	end
	self.Lit, self.Light, self.Clicked = true, 1, math.huge
	self.Words:Set("")
end

local function Begin(self: Scene)
	local Play = self.Play
	Clear(self)
	self.Left, self.Ending = 0, false
	self.Thread = if Play
		then coroutine.create(function()
			Play(self)
		end)
		else nil
end

-- Nil: no picture.
function Scene.Set(self: Scene, Play: ((Scene) -> ())?)
	self.Play, self.Show = Play, 0
	self.Root.UIHidden = Play == nil
	Begin(self)
end

-- X and Y are the middle of it, Size is as wide as high.
function Scene.Place(self: Scene, X: number, Y: number, Size: number)
	self.Half = Size / 2
	Type.Frame(self.Root, X - Size / 2, Y - Size / 2, Size, Size)
	self.Words:Place(Size / 2, Size / 2 + 6 * Type.Unit)
end

local function Round(self: Scene, E: Entity, Where: Vector2, Far: number)
	local Half = self.Half
	local Rect = E.UIRect :: UIRect
	Rect.Position = UIVector.fromPoints(Half + Where.X * Half, Half + Where.Y * Half)
	Rect.Size = UIVector.fromPoints(2 * Far * Half, 2 * Far * Half)
	E.UICorner = Far * Half
end

local function Line(self: Scene, E: Entity, From: Vector2, To: Vector2, Thick: number)
	local Half, Way = self.Half, To - From
	local Middle = (From + To) / 2
	local Rect = E.UIRect :: UIRect
	Rect.Position = UIVector.fromPoints(Half + Middle.X * Half, Half + Middle.Y * Half)
	Rect.Size = UIVector.fromPoints(Way.Magnitude * Half, Thick * Half)
	E.UICorner = Thick * Half / 2
	E.UITransform = { Rotation = math.deg(math.atan2(Way.Y, Way.X)) }
end

local function Move(self: Scene, P: Person, Dt: number)
	if P.Time > 0 then
		P.Age = math.min(P.Age + Dt, P.Time)
		local Now = P.From:Lerp(P.To, Ease(P.Age / P.Time))
		P.Angle, P.Far = Now.X, Now.Y
	end
	P.Red = Towards(P.Red, if P.Armed then 1 else 0, Dt / 0.2)
	P.Life = Towards(P.Life, if P.Alive then 1 else 0, Dt / 0.25)
	P.Reach = Towards(P.Reach, if P.Target then 1 else 0, Dt / 0.2)
	local Here = At(P)
	if P.Target then
		local Way = At(self.People[P.Target]) - Here
		local Turn = (math.atan2(Way.Y, Way.X) - P.Way + math.pi) % (2 * math.pi) - math.pi
		P.Way += Turn * (1 - math.exp(-10 * Dt))
	end
	-- In the dark only whoever has the weapon is still easy to see.
	local Seen = math.max(DIM + (1 - DIM) * self.Light, P.Red)
	local Paint = Type.Bone:Lerp(RED, P.Red)
	Round(self, P.Dot, Here, DOT);
	(P.Dot.UIPanel :: UIPanel).Color, (P.Dot.UIPanel :: UIPanel).Opacity = Paint, 0.9 * Seen * P.Life;
	(P.Dot.UIBorder :: UIBorder).Opacity = 0.45 * Seen * (1 - P.Life)
	P.Arm.UIHidden = P.Reach <= 0
	if P.Reach > 0 then
		local Way = Vector2.new(math.cos(P.Way), math.sin(P.Way))
		Line(self, P.Arm, Here, Here + Way * (DOT + ARM * P.Reach), THICK);
		(P.Arm.UIPanel :: UIPanel).Color, (P.Arm.UIPanel :: UIPanel).Opacity = Paint, 0.9 * Seen
	end
end

local function Draw(self: Scene, Dt: number)
	self.Light = Towards(self.Light, if self.Lit then 1 else 0, Dt / 0.12)
	Round(self, self.Table, Vector2.Zero, TABLE);
	(self.Table.UIPanel :: UIPanel).Opacity = LIT * self.Light;
	(self.Table.UIBorder :: UIBorder).Opacity = 0.12 + 0.28 * self.Light
	Round(self, self.Lamp, Vector2.Zero, 0.03);
	(self.Lamp.UIPanel :: UIPanel).Opacity = if self.Words.Text == "" then 0.1 + 0.8 * self.Light else 0
	for _, P in self.People do
		Move(self, P, Dt)
	end
	self.Clicked += Dt
	local T = self.Clicked / 0.45
	self.Ring.UIHidden = T >= 1
	if T < 1 then
		Round(self, self.Ring, At(self.People[self.Where]), if self.Beeps then 0.08 + 0.12 * T else 0.22 - 0.09 * Ease(T * 2));
		(self.Ring.UIBorder :: UIBorder).Color = if self.Beeps then RED else Type.Bone;
		(self.Ring.UIBorder :: UIBorder).Opacity = if self.Beeps then 0.9 * (1 - T) else 0.9 * math.min(1, 3 * (1 - T))
	end
	for I = #self.Flashes, 1, -1 do
		local F = self.Flashes[I]
		F.Age += Dt
		if F.Age >= F.Time then
			F.Line:Destroy()
			table.remove(self.Flashes, I)
		elseif F.Long then
			local Way = F.To - F.From
			local Tip = F.From + Way * (F.Age / F.Time)
			Line(self, F.Line, Tip - Way * (F.Long / Way.Magnitude), Tip, F.Thick or 0.02);
			(F.Line.UIPanel :: UIPanel).Opacity = 0.95
		else
			Line(self, F.Line, F.From, F.To, 0.014);
			(F.Line.UIPanel :: UIPanel).Opacity = 0.95 * (1 - F.Age / F.Time)
		end
	end
end

function Scene.Update(self: Scene, Dt: number)
	local Thread = self.Thread
	if not Thread then
		return
	end
	self.Left -= Dt
	if self.Left <= 0 and coroutine.status(Thread) == "suspended" then
		local Ok, More = coroutine.resume(Thread)
		if not Ok then
			warn(More)
		end
		self.Left = if Ok and type(More) == "number" then self.Left + More else 0
		self.Ending = coroutine.status(Thread) == "dead"
	end
	self.Show = Towards(self.Show, if self.Ending then 0 else 1, Dt / 0.4)
	if self.Ending and self.Show <= 0 then
		Begin(self)
	end
	self.Root.UIGroupOpacity = self.Show
	Draw(self, math.min(Dt, 0.1))
end

return Scene
