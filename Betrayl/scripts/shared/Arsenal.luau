--!strict
-- The knife and the gun as the server and the clients both need them: shape and grip, how a thrown knife flies, and what stops it. The present
-- flies in the same way.
local Config = require("@scripts/shared/Config")
local Rooms = require("@scripts/shared/Rooms")
local Types = require("@scripts/shared/Types")

export type Look = { Mesh: string, Size: Vector3, Tip: Vector3, At: Vector3, Turn: Rotation }
export type Hit = { Entity: Entity, Position: Vector3, Normal: Vector3, Distance: number }
export type Edge = { At: Vector3, Pitch: number, Long: number } -- of a blade: its middle, how steeply it runs in degrees, and how long it is
type Block = Types.Block

local Arsenal = {
	Edge = 0.08, -- half the thickness of a knife where it meets a wall
	Paint = "Parlour", -- the material of everything with our own textures; server/Mood defines it
	Faint = 0.97, -- how see-through the light on the edge of a blade is
	-- Seconds a thrown knife may already have flown when the server hears of it: what a client on a good line looks back. It can be dodged,
	-- so nobody may throw one that arrives at once, however slow their line is or claims to be.
	Flown = 0.15,
}

-- Both meshes point along -Z. Tip is the point or the muzzle. At and Turn: how it sits in the hand, in the space of the right arm.
Arsenal.Knife = {
	Mesh = "assets/knife.glb",
	Size = Vector3.new(0.24, 0.52, 2.3),
	Tip = Vector3.new(0, -0.042, -1.15),
	At = Vector3.new(0, -1.58, -0.2),
	Turn = Rotation.fromEuler(Vector3.new(-72, 0, 90)), -- on its side: seen from the front a raised blade shows its flat, not its edge
} :: Look
Arsenal.Gun = {
	Mesh = "assets/revolver.glb",
	Size = Vector3.new(0.39, 1.24, 1.9),
	Tip = Vector3.new(0, 0.378, -0.95),
	At = Vector3.new(0, -1.66, -0.39),
	Turn = Rotation.fromEuler(Vector3.new(-90, 0, 0)),
} :: Look

-- Spawns something that is only seen: nobody bumps into it and no ray finds it.
function Arsenal.Ghost(Init: SpawnInit): Entity
	(Init :: any).Collider = { Enabled = false } -- the type definitions for clients leave this field out
	return World.Spawn(Init)
end

-- Puts a weapon in a right hand.
function Arsenal.Held(Look: Look, Arm: Entity): Entity
	return Arsenal.Ghost({
		Name = "Held",
		Parent = Arm,
		Mesh = Look.Mesh,
		Size = Look.Size,
		Material = Arsenal.Paint,
		Color = Color.White,
		LocalPosition = Look.At,
		LocalRotation = Look.Turn,
	})
end

-- Steel is black in a dark room. A thin line of light along the edge shows where the blade is; in good light nobody notices it.
-- Edge: where that is on a knife with a shape of its own. Long = 0 is for a blade without such a light.
local Straight: Edge = { At = Vector3.new(0, -0.124, -0.35), Pitch = -1.2, Long = 1 }
function Arsenal.Glint(Knife: Entity, Edge: Edge?): Entity?
	local E = Edge or Straight
	return if E.Long == 0 then nil else Arsenal.Ghost({
		Name = "Glint",
		Parent = Knife,
		Shape = "Box",
		Size = Vector3.new(0.025, 0.025, E.Long),
		LocalPosition = E.At,
		LocalRotation = Rotation.fromEuler(Vector3.new(E.Pitch, 0, 0)),
		Material = "Neon",
		Color = Color.new(1, 0.96, 0.88),
		Transparency = { Transparency = Arsenal.Faint },
		ShadowOff = true,
	})
end

-- Throwing --------------------------------------------------------------------------------------

function Arsenal.Speed(Power: number): number
	return Config.Knife.SpeedMin + (Config.Knife.SpeedMax - Config.Knife.SpeedMin) * Power
end

-- Where a knife is T seconds after it left the hand.
function Arsenal.Place(From: Vector3, Velocity: Vector3, T: number): Vector3
	return From + Velocity * T - Vector3.YAxis * (0.5 * Config.Knife.Gravity * T * T)
end

-- The direction to throw in so that the knife comes down on At: aimed a little higher the farther it flies.
function Arsenal.Lift(From: Vector3, At: Vector3, Speed: number): Vector3
	local Way = At - From
	local Flat = Vector3.new(Way.X, 0, Way.Z)
	local D, G, V2 = Flat.Magnitude, Config.Knife.Gravity, Speed * Speed
	if D < 0.5 then
		return if Way.Magnitude > 0.01 then Way.Unit else -Vector3.YAxis
	end
	local Root = V2 * V2 - G * (G * D * D + 2 * Way.Y * V2)
	local Slope = (V2 - math.sqrt(math.max(Root, 0))) / (G * D)
	return (Flat.Unit + Vector3.YAxis * Slope).Unit
end

-- Where throws start: the right shoulder of somebody whose centre is Chest and who turns towards Dir.
function Arsenal.Shoulder(Chest: Vector3, Dir: Vector3): Vector3
	local Side = Vector3.new(-Dir.Z, 0, Dir.X)
	local Right = if Side.Magnitude > 0.01 then Side.Unit else Vector3.XAxis
	return Arsenal.Free(Chest, Chest + Right * 1.3 + Vector3.YAxis * 1.1)
end

-- The same for the present, which takes both hands: over the head, and a little ahead of it.
function Arsenal.Over(Chest: Vector3, Dir: Vector3): Vector3
	local Flat = Vector3.new(Dir.X, 0, Dir.Z)
	local Ahead = if Flat.Magnitude > 0.01 then Flat.Unit else Vector3.Zero
	return Arsenal.Free(Chest, Chest + Ahead * 0.9 + Vector3.YAxis * 2, Config.Present.Edge)
end

-- What stops a knife ----------------------------------------------------------------------------

-- Chairs and the table collide as plain blocks. A knife only minds their wood, so what it hits of them is looked up: of the chair here, of the tables in
-- shared/rooms.
local ChairWood: { Block } = {
	{ Min = Vector3.new(-1.1, -1.05, -1.1), Max = Vector3.new(1.1, -0.85, 0.95), Rake = 0 }, -- seat
	{ Min = Vector3.new(-1.05, -0.95, 0.73), Max = Vector3.new(1.05, 2.35, 0.87), Rake = 0.105 }, -- back rest
}

-- Nil for what stops a knife just as it collides. Of the tables only one is in the room.
local function WoodOf(Part: Entity): { Block }?
	if string.find(Part.Name, "^Chair%d+$") then
		return ChairWood
	end
	local Table, Wood = Rooms.Table()
	return if Part == Table then Wood else nil
end

-- Where a line enters a block: how far along it, and the side. Nil when it passes by.
local function Enter(P: Vector3, D: Vector3, B: Block): (number?, Vector3)
	local Near, Far, Side = 0, math.huge, -D
	P -= Vector3.ZAxis * (B.Rake * P.Y)
	D -= Vector3.ZAxis * (B.Rake * D.Y)
	for _, A in {
		{ P.X, D.X, B.Min.X, B.Max.X, Vector3.XAxis },
		{ P.Y, D.Y, B.Min.Y, B.Max.Y, Vector3.YAxis },
		{ P.Z, D.Z, B.Min.Z, B.Max.Z, Vector3.ZAxis },
	} :: { { any } } do
		local Start, Way, Low, High = A[1], A[2], A[3], A[4]
		if math.abs(Way) < 1e-6 then
			if Start < Low or Start > High then
				return nil, Side
			end
		else
			local T0, T1 = (Low - Start) / Way, (High - Start) / Way
			if math.min(T0, T1) > Near then
				Near, Side = math.min(T0, T1), A[5] * -math.sign(Way)
			end
			Far = math.min(Far, math.max(T0, T1))
		end
	end
	if B.Round then
		-- The same once more for the upright tube around it.
		local A, H, C = D.X * D.X + D.Z * D.Z, P.X * D.X + P.Z * D.Z, P.X * P.X + P.Z * P.Z - B.Round * B.Round
		local Root = H * H - A * C
		if A > 1e-9 and Root >= 0 then
			local In, Out = (-H - math.sqrt(Root)) / A, (-H + math.sqrt(Root)) / A
			if In > Near then
				Near, Side = In, Vector3.new(P.X + D.X * In, 0, P.Z + D.Z * In).Unit
			end
			Far = math.min(Far, Out)
		elseif C > 0 then
			return nil, Side
		end
	end
	return if Near <= Far then Near else nil, Side
end

-- The first solid thing on the way from From to From + Way: walls, floor, bulb, and the real wood of furniture. People do not count.
function Arsenal.Solid(From: Vector3, Way: Vector3, Radius: number, Skip: { Entity }?): Hit?
	local Map, Reach = World.Find("Map"), Way.Magnitude
	if not Map or Reach < 1e-4 then
		return nil
	end
	local Dir = Way.Unit
	local Passed = if Skip then table.clone(Skip) else {}
	local Wood: Hit? = nil
	while true do
		local Found = Physics.Spherecast(From, Radius, Dir, Reach, { Include = { Map }, Exclude = Passed })
		if not Found or not Found.Entity or (Wood and Wood.Distance <= Found.Distance) then
			return Wood
		end
		local Part = Found.Entity
		local Blocks = WoodOf(Part)
		if not Blocks then
			return { Entity = Part, Position = Found.Position, Normal = Found.Normal, Distance = Found.Distance }
		end
		local P, D = Part:ToLocal(From), Part:ToLocalDirection(Dir)
		for _, B in Blocks do
			local At, Side = Enter(P, D, B)
			if At and At <= Reach and (not Wood or At < Wood.Distance) then
				Wood = { Entity = Part, Position = From + Dir * At, Normal = Part:ToGlobalDirection(Side), Distance = At }
			end
		end
		table.insert(Passed, Part)
	end
end

-- From, or the last free place on the way there: a shoulder pressed against a wall must not throw from inside it.
function Arsenal.Free(Chest: Vector3, From: Vector3, Edge: number?): Vector3
	local Way = From - Chest
	if Way.Magnitude < 0.05 then
		return From
	end
	local Hit = Arsenal.Solid(Chest, Way + Way.Unit * 0.3, Edge or Arsenal.Edge)
	return if Hit then Chest + Way.Unit * math.max(Hit.Distance - 0.3, 0) else From
end

return Arsenal
