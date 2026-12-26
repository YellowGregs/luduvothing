--!strict
-- The lamp as this client sees it: a failing bulb that sways, dips, browns out when somebody dies, bursts and comes back.
-- The server only knows whether it is whole and has current, and tests knives against a bulb that hangs still, so the sway
-- stays small. Also what eyes make of the room without the bulb: black at first, then the people in it, barely.
local Arsenal = require("@scripts/shared/Arsenal")
local Config = require("@scripts/shared/Config")
local Msg = require("@scripts/shared/Net")
local Rooms = require("@scripts/shared/Rooms")
local Skins = require("@scripts/shared/Skins")
local State = require("./State.client")
local View = require("./View.client")
local Settings = Settings -- through a local name: read from the global, a setting stays what it was when the script loaded

local LampView = {}

type Sight = { People: number, Across: number, Room: number, Black: number, Adapt: number, Tint: Color }

-- HOW DARK THE DARK IS. Darker or lighter: change People and Across. They say how much a body stands out from the black around it,
-- of 255, ten units away and across the table; under 10 nobody finds it on an ordinary screen. Room is the light that is left on floor
-- and walls. After Black seconds of nothing at all the eyes take Adapt seconds to get used to it.
-- Whoever only watches is to see everything. At night the bulb burns on for them, with Low of its light. Once it is broken they have a
-- pale light from the ceiling instead, as strong as Moonlight. Nobody at the table has any of that.
local Sights: { [string]: Sight } = {
	Guest = { People = 17, Across = 14, Room = 0.012, Black = 0.8, Adapt = 4.5, Tint = Color.new(0.6, 0.66, 0.72) }, -- the bulb is broken
	Sees = { People = 24, Across = 22, Room = 0.055, Black = 0.3, Adapt = 1.8, Tint = Color.new(0.4, 0.54, 0.8) }, -- the betrayer at night
	Watching = { People = 0, Across = 0, Room = 0.15, Black = 0.3, Adapt = 1.5, Tint = Color.new(0.58, 0.71, 1) },
}
local Low, Moonlight = 0.4, 300
local Steel = 8 -- how much more a weapon stands out than the hand that holds it
local FaceRange = 6.5 -- farther away nobody has a face
local Relief: { [string]: number } = { Head = 2, ["Left Arm"] = 1, ["Right Arm"] = 1, Torso = -2, ["Left Leg"] = -4, ["Right Leg"] = -4 } -- a body, not a cut-out
local Shades = 40 -- server/Mood defines them, from 0
local Soot = Color.new(0.04, 0.04, 0.04)
local GlowLight, GlowAt = 0.14, Vector3.new(0, 2.4, -2.6) -- in front of the own face, so it finds what is ahead and not the floor
local GlintLight, GlintAt = 2.5, Vector3.new(0, 1.6, 0) -- over a weapon, for those who watch

type Hung = { Part: Entity, At: Vector3, Rot: Rotation, Place: string?, Here: boolean } -- Place: it only hangs in this room
type Change = { Kind: string, Step: number, Wear: (Step: number) -> (), Undo: () -> () }
type Bit = { Part: Entity, At: Vector3, Speed: Vector3, Spin: Vector3, Turn: Vector3, Age: number }

local Pivot = Vector3.new(0, 18, 0) -- where the cord leaves the ceiling
local Ember = Color.new(1, 0.42, 0.12)
local GlassHot, GlassOut = Color.fromRGB(255, 232, 186), Color.Black -- black: Neon would shine in any grey, also when the bulb is dead
local TableTop = 2.95
local DEEP = Vector3.new(0, 30, 0) -- so far under its place waits what belongs to another room: see server/Decor

local Hanging: { Hung } = {}
local Bulb: Entity? = nil
local Full, Reach, Tint, BulbAt = 300, 28, Color.White, Vector3.new(0, 11, 0)
local Fx: Entity, Halos: { Entity }, Sparks: Entity, Dust: Entity, Stub: Entity, Wire: Entity, Glow: Entity, Moon: Entity
local Shadows: { [string]: { Part: Entity, Color: Color, Wide: number } } = {} -- one for each size of table, as in the Parlour
local Bits: { Bit } = {}
local Glints: { Entity } = {} -- the lights over the weapons

local Heat = 1 -- of the filament, 0 cold to 1 full
local Flash, After = 0, 0 -- the burst itself, and the last glow of the torn filament
local LitSince, DeathAt, KickAt = -100, -100, -100
local WasLit = true
local Kick = Vector3.Zero
local DayTint, DayRoom = Color.White, 0
local InDark = 0 -- seconds since the bulb went out
local Eyes = 0 -- how far they have got used to it, 0 to 1
local Room, People, Across = 0, 0, 0 -- of the Sight in use, following it softly
local Queue: { Entity } = {} -- bodies whose turn is still to come
local NextLook = 0 -- not before, after the flash of a shot
local Changed: { [Entity]: Change } = {} -- everything that looks different in the dark
local Ids: { [number]: string } = {} -- of the shades
local Dusk = 0 -- the shade that lies under the glow of a knife
local Shot: Entity? = nil -- the flash of a shot (client/Flight)

local function Chance(Seed: number): number
	local V = math.sin(Seed * 12.9898) * 43758.5453
	return V - math.floor(V)
end

-- A part for the eyes only, without a shadow.
local function Spawn(Init: SpawnInit): Entity
	Init.ShadowOff = true
	return Arsenal.Ghost(Init)
end

local function Find()
	local Lamp = World.Find("Map/Lamp")
	local Found = Lamp and Lamp:Find("Bulb")
	if not Lamp or not Found then
		return
	end
	local function Hang(Folder: Entity?, Place: string?)
		for _, Part in if Folder then Folder:Descendants() else {} do
			local At, Rot = Part.Position, Part.Rotation
			if At and Rot then
				table.insert(Hanging, { Part = Part, At = if At.Y < 0 then At + DEEP else At, Rot = Rot, Place = Place, Here = false })
			end
		end
	end
	Hang(Lamp)
	for _, R in Rooms.All do
		Hang(World.Find(`Map/Rooms/{R.Key}/{R.Key}Lamp`), R.Key)
	end
	Bulb, BulbAt = Found, assert(Found.Position)
	if Found.Light then
		Full, Reach, Tint = Found.Light.Intensity, Found.Light.Range, Found.Light.LightColor
	end
end

-- Everything here exists only on this client.
local function Build()
	Fx = World.Spawn({ Name = "LampFx", Position = BulbAt, Size = Vector3.new(0.1, 0.1, 0.1) })
	Halos = {}
	for I, Size in { 1.7, 3.4 } do
		Halos[I] = World.Spawn({
			Name = "Halo",
			Parent = Fx,
			ParticleEmitter = { Capacity = 16, Space = "Local", Lifetime = NumberRange.new(1), Size = NumberRange.new(Size), Color = Vector3.new(1, 0.8, 0.45) },
			ParticleSpawnRate = { Rate = 8 },
			ParticleSprite = { Texture = "0", Blend = "Additive", Emissive = 0 },
			ParticleColorRamp = { Opacity = NumberCurve.new({ { Time = 0, Value = 0 }, { Time = 0.5, Value = 1 }, { Time = 1, Value = 0 } }) },
		})
	end
	Sparks = World.Spawn({
		Name = "Sparks",
		Parent = Fx,
		ParticleEmitter = { Capacity = 64, Lifetime = NumberRange.new(0.35, 0.95), Size = NumberRange.new(0.05, 0.1), Color = Vector3.new(6, 2.6, 0.7) },
		ParticleShapeSphere = { Radius = 0.2 },
		ParticleVelocityCone = { Angle = 180, Speed = NumberRange.new(4, 16) },
		ParticleGravity = { Scale = 4 },
		ParticleDrag = { Coefficient = 1.2 },
		ParticleStretch = { SpeedScale = 0.25, MaxRatio = 9 },
		ParticleSprite = { Texture = "0", Blend = "Additive", Emissive = 2, Facing = "VelocityRoll" },
	})
	local Under = World.Spawn({ Name = "DustFx", Position = BulbAt - Vector3.new(0, 3.5, 0), Size = Vector3.new(0.1, 0.1, 0.1) })
	Dust = World.Spawn({
		Name = "Dust",
		Parent = Under,
		ParticleEmitter = { Capacity = 80, Lifetime = NumberRange.new(7, 12), Size = NumberRange.new(0.05, 0.13), Color = Vector3.new(1, 0.86, 0.6) },
		ParticleSpawnRate = { Rate = 6 },
		ParticleShapeCylinder = { Radius = 3.2, Height = 6 },
		ParticleVelocityCone = { Angle = 180, Speed = NumberRange.new(0.05, 0.2) },
		ParticleCurlNoise = { Strength = 0.12, Frequency = 0.25, Scroll = Vector3.new(0.1, 0.05, 0) },
		ParticleDrag = { Coefficient = 0.4 },
		ParticleSprite = { Texture = "0", Blend = "Additive", Emissive = 0 },
		ParticleColorRamp = { Opacity = NumberCurve.new({ { Time = 0, Value = 0 }, { Time = 0.3, Value = 1 }, { Time = 0.7, Value = 1 }, { Time = 1, Value = 0 } }) },
	})

	-- what is left in the socket after a hit: a ring of glass teeth and the torn filament
	Stub = World.Spawn({ Name = "Stub", Parent = Fx, Position = BulbAt + Vector3.new(0, 0.42, 0) })
	for I = 1, 6 do
		local Turn = Rotation.fromEuler(Vector3.new(0, I * 60 + Chance(I) * 25, 0))
		local Long = 0.16 + Chance(I + 7) * 0.24
		Spawn({
			Name = "Tooth",
			Parent = Stub,
			Shape = "Wedge",
			Size = Vector3.new(0.03, Long, 0.2),
			LocalPosition = Turn:Apply(Vector3.new(0.22, -Long / 2, 0)),
			LocalRotation = Turn * Rotation.fromEuler(Vector3.new(180, 0, -14)),
			Color = Color.fromRGB(120, 122, 116),
			Material = "SmoothPlastic",
			Transparency = { Transparency = 0.35 },
		})
	end
	Wire = Spawn({
		Name = "Wire",
		Parent = Stub,
		Shape = "Cylinder",
		Size = Vector3.new(0.05, 0.3, 0.05),
		LocalPosition = Vector3.new(0.03, -0.12, 0),
		LocalRotation = Rotation.fromEuler(Vector3.new(0, 0, 24)),
		Color = Ember,
		Material = "Neon",
	})
	Stub.Visible = false

	Glow = World.Spawn({ Name = "OwnGlow", Position = BulbAt, Light = { LightColor = Color.new(0.8, 0.86, 1), Intensity = 0, Range = 8 }, LightShadowOff = true })
	Glow.Visible = false
	-- Straight down from between the beams: it meets neither them nor the glass, which would throw it back like a lamp.
	Moon = World.Spawn({
		Name = "Moon",
		Position = Vector3.new(0, 16.9, 0),
		Light = { LightColor = Sights.Watching.Tint, Intensity = 0, Range = 40 },
		SpotCone = { InnerAngle = 0.55, OuterAngle = 1 },
	})
	Moon.Visible = false
	DayTint, DayRoom = World.Ambient.Tint, World.Ambient.Intensity
	-- On the lowest graphics setting nothing throws a shadow, and the bulb lights the floor through table and chairs: then this lies on it.
	for _, S in {
		{ Key = "Small", Shape = "Box", Wide = 9, Color = Color.fromRGB(16, 14, 12) },
		{ Key = "Middle", Shape = "Cylinder", Wide = 19, Color = Color.fromRGB(36, 32, 28) },
		{ Key = "Big", Shape = "Cylinder", Wide = 33.9, Color = Color.fromRGB(60, 54, 48) },
	} :: { any } do
		local Part = Spawn({ Name = "Shadow", Shape = S.Shape, Position = Vector3.new(0, -0.004, 0), Material = "Shade0" })
		Shadows[S.Key] = { Part = Part, Color = S.Color, Wide = S.Wide }
	end
end

local function Shatter(At: Vector3)
	Flash, After = 1, 1
	local Away = BulbAt - At
	Away = Vector3.new(Away.X, 0, Away.Z)
	if Away.Magnitude < 0.05 then
		Away = Vector3.new(Chance(os.clock()) - 0.5, 0, 0.4)
	end
	Kick, KickAt = Away.Unit * 15, World.Clock.ServerTime
	local Emitter = Sparks.ParticleEmitter
	if Emitter then
		Emitter:Emit(34)
	end
	for I = 1, 16 do
		local Seed = os.clock() * 7 + I
		local Side = Rotation.fromEuler(Vector3.new(0, Chance(Seed) * 360, 0)):Apply(Vector3.new(1, 0, 0))
		local Part = Spawn({
			Name = "Glass",
			Shape = "Wedge",
			Position = BulbAt + Side * 0.35,
			Size = Vector3.new(0.03, 0.1 + Chance(Seed + 1) * 0.16, 0.08 + Chance(Seed + 2) * 0.2),
			Color = Color.fromRGB(205, 205, 196),
			Material = "SmoothPlastic",
			Transparency = { Transparency = 0.25 },
		})
		table.insert(Bits, {
			Part = Part,
			At = BulbAt + Side * 0.35 + Vector3.new(0, Chance(Seed + 3) - 0.5, 0),
			Speed = Side * (2 + Chance(Seed + 4) * 7) + Away.Unit * 3 + Vector3.new(0, Chance(Seed + 5) * 9 - 2, 0),
			Spin = Vector3.new(Chance(Seed + 6) - 0.5, Chance(Seed + 7) - 0.5, Chance(Seed + 8) - 0.5) * 1400,
			Turn = Vector3.Zero,
			Age = 0,
		})
	end
end

-- Glass falls, hops once or twice on table or floor, lies there and fades.
local function MoveBits(Dt: number)
	for I = #Bits, 1, -1 do
		local B = Bits[I]
		B.Age += Dt
		B.Speed += Vector3.new(0, -95 * Dt, 0)
		B.At += B.Speed * Dt
		B.Turn += B.Spin * Dt
		local Ground = if Config.Edge(B.At) > 0 and B.At.Y > TableTop - 1 then TableTop else 0
		if B.At.Y < Ground + 0.04 and B.Speed.Y < 0 then
			B.At = Vector3.new(B.At.X, Ground + 0.04, B.At.Z)
			B.Speed = Vector3.new(B.Speed.X * 0.45, -B.Speed.Y * 0.28, B.Speed.Z * 0.45)
			B.Spin *= 0.4
			B.Turn = Vector3.new(B.Turn.X, B.Turn.Y, 90)
		end
		if B.Age > 3 then
			B.Part:Destroy()
			table.remove(Bits, I)
		else
			B.Part.Position = B.At
			B.Part.Rotation = Rotation.fromEuler(B.Turn)
			local Fade = B.Part.Transparency
			if Fade then
				Fade.Transparency = math.clamp(0.25 + (B.Age - 1.6) / 1.4 * 0.75, 0.25, 1)
			end
		end
	end
end

local function Sway(Now: number): Rotation
	-- two slow swings per axis that never line up: at most 0.23 units at the bulb, enough to make the shadows creep
	local X = math.sin(Now * 1.13) * 0.85 + math.sin(Now * 0.71 + 1) * 0.5
	local Z = math.sin(Now * 0.97 + 2) * 0.85 + math.sin(Now * 0.59) * 0.5
	local Since = Now - KickAt
	if Since < 12 then
		local Swing = math.exp(-Since * 0.45) * math.sin(Since * 2.6)
		X -= Kick.Z * Swing
		Z += Kick.X * Swing
	end
	return Rotation.fromEuler(Vector3.new(X, 0, Z))
end

local function Dip(Since: number, Long: number): number
	return if Since > 0 and Since < Long then math.sin(Since / Long * math.pi) else 0
end

-- How strongly the bulb burns, about 1. It breathes; every half minute or so it dips once or twice; after a death it browns
-- out and struggles back. Everybody sees the same, and it never becomes a strobe.
local function Unrest(Now: number): number
	local Level = 0.96 + math.noise(Now * 0.6, 3) * 0.1 + math.noise(Now * 7, 9) * 0.03
	local Slot = Now // 19
	local In = Now - Slot * 19 - 2 - Chance(Slot) * 14
	local Kind = Chance(Slot + 0.5)
	if Kind < 0.4 then
		Level *= 1 - Dip(In, 0.34) * 0.5
	elseif Kind < 0.65 then
		Level *= 1 - math.max(Dip(In, 0.14), Dip(In - 0.27, 0.24)) * 0.62
	end
	local Since = Now - DeathAt
	if Since < 6.5 and State.Room.Power then -- not at night: those for whom it burns then want to see what happened
		local Sag = math.min(Since / 0.3, 1) * math.clamp((6.5 - Since) / 3, 0, 1)
		Level *= 1 - Sag * (0.66 + math.noise(Now * 2.7, 5) * 0.16)
	end
	return Level
end

-- In the dark everybody wears a shade: a material that glows a little by itself (server/Mood), so that a black coat is no harder to
-- find than a pale one, and a glowing hat no easier.

local function Bare(Thing: Entity)
	local Change = Changed[Thing]
	if Change then
		Changed[Thing] = nil
		Change.Undo()
	end
end

-- Whether the thing has no change of this kind yet. One of another kind is taken back first.
local function Fresh(Thing: Entity, Kind: string): boolean
	local Change = Changed[Thing]
	if Change and Change.Kind ~= Kind then
		Bare(Thing)
	end
	return Changed[Thing] == nil
end

local function Undress()
	for Thing in table.clone(Changed) do
		Bare(Thing)
	end
end

local function Shade(Thing: Entity, Level: number)
	local Change, Step = Changed[Thing], math.clamp(math.round(Level), 0, Shades)
	if Change and Change.Step ~= Step then
		Change.Step = Step
		Change.Wear(Step)
	end
end

-- Overrides, because they leave no trace: a material that is written into a limb cannot be taken off again, not even with "".
local function Dress(Thing: Entity, Level: number, Paint: Color?)
	if Fresh(Thing, "Dress") then
		Changed[Thing] = {
			Kind = "Dress",
			Step = -1,
			Wear = function(Step)
				Thing:Override(Component.SurfaceMaterial.Material, Ids[Step])
			end,
			Undo = function()
				if Thing:IsAlive() then
					Thing:ClearOverride(Component.SurfaceMaterial.Material)
					if Paint then
						Thing:ClearOverride(Component.Color)
					end
				end
			end,
		}
		if Paint then
			Thing:Override(Component.Color, Paint)
		end
	end
	Shade(Thing, Level)
end

-- What glows keeps its look in the dark, and its halo (client/Halo). Not at night in Who Did It for those at the table: there a glow would show
-- who sits where.
function LampView.Shines(Thing: Entity): boolean
	return Skins.Shines(Thing) and (State.Me.Role == "Watching" or not State.Room.Dark)
end

-- The shade of the other weapons, under the glow of those that keep their look: or they would be the harder ones to find.
local function Dim(Level: number)
	local Step = math.round(Level)
	if Step ~= Dusk and Ids[0] then
		Dusk = Step
		for _, Look in Skins.Shining do
			Materials.Override(Skins.Of("Knife", Look), "dusk", Step)
		end
		Materials.Override(Skins.Of("Laid", "Vip"), "dusk", if Step > 0 then 0.01 else 0) -- of the one on the table only the eyes stay
	end
end

-- Makes a part of a body see-through, 0 to 1. The own head is a matter of client/View, which hides it from the own eyes by the same means.
local function Thin(Part: Entity, Amount: number)
	local Body = Players.Local and Players.Local.Avatar
	local Head = Body and Body:Find("Head")
	if Head and (Part == Head or Part.Parent == Head) then
		View.Thin(Part, Amount)
	elseif Amount > 0 then
		Part:Override(Component.Transparency.Transparency, Amount)
	else
		Part:ClearOverride(Component.Transparency.Transparency)
	end
end

-- The bare shape of a part, on the limb it belongs to. Nil for sockets, flames and whatever cannot be seen anyway.
local function Copy(Part: Entity, Limb: Entity): Entity?
	local Clear = Part.Transparency
	if not (Part.Mesh or Part.Shape) or not Part.Visible or (Clear and Clear.Transparency > 0.6) then
		return nil
	end
	return Spawn({
		Name = "Shade",
		Parent = Limb,
		Mesh = Part.Mesh, -- not the shape that somebody may wear on a limb: where that cannot be loaded, a copy of it is nothing at all
		Shape = if Part.Mesh then nil else Part.Shape,
		Size = Part.Size,
		LocalPosition = Limb:ToLocal(Part.Position :: Vector3),
		LocalRotation = (Limb.Rotation :: Rotation):Inverse() * (Part.Rotation :: Rotation),
		Color = Soot,
	})
end

-- Skin, clothes, hair, hats and capes shine, burn, or are black, and their own textures beat every material. So the thing is hidden, with all
-- that belongs to it, and plain copies of its shapes take its place. Of a limb only the limb itself is hidden, not what hangs on it.
local function Veil(Thing: Entity, Limb: Entity, Level: number)
	local Alone = Thing == Limb
	if Fresh(Thing, "Veil") then
		if not Thing.Visible then
			return
		end
		local Copies, Parts = {}, if Alone then {} else Thing:Descendants()
		table.insert(Parts, Thing)
		for _, Part in Parts do
			local Fine, Plain = pcall(Copy, Part, Limb) -- players bring things that nobody here has ever seen
			if Fine and Plain then
				table.insert(Copies, Plain)
			end
		end
		if Alone then
			Thin(Thing, 1)
		else
			Thing.Visible = false
		end
		Changed[Thing] = {
			Kind = "Veil",
			Step = -1,
			Wear = function(Step)
				for _, Plain in Copies do
					if Plain:IsAlive() then
						Plain.Material = "Shade" .. Step
					end
				end
			end,
			Undo = function()
				for _, Plain in Copies do
					if Plain:IsAlive() then
						Plain:Destroy()
					end
				end
				if Alone and Thing:IsAlive() then
					Thin(Thing, 0)
				elseif Thing:IsAlive() then
					Thing.Visible = true
				end
			end,
		}
	end
	Shade(Thing, Level)
end

-- Takes a thing away, with whatever burns on it.
local function Hide(Thing: Entity)
	if Fresh(Thing, "Hide") and Thing.Visible then
		Thing.Visible = false
		Changed[Thing] = {
			Kind = "Hide",
			Step = -1,
			Wear = function() end,
			Undo = function()
				if Thing:IsAlive() then
					Thing.Visible = true
				end
			end,
		}
	end
end

-- The face lies on the copy of the head as well, black and thin. Some are a mask over all of the front: such a head is then as dark as the legs, and
-- not a hole.
local function Dull(Face: Entity)
	if Fresh(Face, "Dull") then
		Changed[Face] = {
			Kind = "Dull",
			Step = -1,
			Wear = function() end,
			Undo = function()
				if Face:IsAlive() then
					Face:ClearOverride(Component.Color)
					Thin(Face, 0)
				end
			end,
		}
		Face:Override(Component.Color, Soot)
		Thin(Face, 0.7)
	end
end

local function Cover(Body: Entity, Level: number, Eye: Vector3)
	local Mine = Players.Local ~= nil and Players.Local.Avatar == Body
	for _, Limb in Body:Children() do
		local At = Limb.Position
		if Limb.BodyPart and At then
			local Own = (Level + (Relief[Limb.Name] or 0)) * Eyes
			Veil(Limb, Limb, Own)
			-- Through the own eyes a hat is in the way, and its fire still lights the room.
			local Inside = Mine and Limb.Name == "Head" and (Eye - At).Magnitude < 3.5
			for _, Part in Limb:Children() do
				if not Part:IsAlive() then
					continue -- one of Veil's copies: Hide has just taken it away together with the hat before it
				elseif Part.Name == "Held" and string.find(Part.Material :: string, "^Gun") then
					Dress(Part, Own + Steel * Eyes) -- in a hand no gun shines, whatever it is made of
				elseif Part.Name == "Held" or Part.Name == "Thrown" then
					if LampView.Shines(Part) then
						Bare(Part)
					else
						Dress(Part, Own + Steel * Eyes)
					end
				elseif Part.Attachment then
					for _, Thing in Part:Children() do
						if Inside then
							Hide(Thing)
						else
							Veil(Thing, Limb, Own)
						end
					end
				end
			end
		end
	end
end

local function LookAt(Body: Entity, From: Vector3, Eye: Vector3)
	local At = Body.Position
	if not At or not Body.Visible then -- client/Glass hides whoever is behind it
		return
	end
	local Away = (At - From).Magnitude
	local Near = Away <= FaceRange
	Cover(Body, math.lerp(People, Across, math.clamp((Away - 10) / 14, -0.7, 1.7)), Eye)
	local Face = Body:Find("Head/face")
	if Face and Near then
		Dull(Face)
	elseif Face then
		Hide(Face)
	end
end

-- A chair shows only to somebody on foot, a few steps before they walk into it. The panes lose their polish, or the own glow would
-- come back from them like a star.
local function LookAround(From: Vector3)
	local Chairs, Panes, Laid = World.Find("Map/Chairs"), World.Find("Map/Glass"), World.Find("Laid")
	for _, Chair in if Chairs then Chairs:Children() else {} do
		local At = Chair.Position
		local Level = if At and State.Me.Up then math.min((9.5 - (At - From).Magnitude) * 2, 8) * Eyes else 0
		local Krampus = State.Room.Dark and Chair.Material == "ChairKrampus" -- only its eyes glow, but at night not even they may show
		if not LampView.Shines(Chair) and (Level >= 0.5 or Skins.Shines(Chair) or Krampus) then
			Dress(Chair, Level, Soot)
		else
			Bare(Chair)
		end
	end
	for _, Thing in if Laid then Laid:Children() else {} do
		if Skins.Shines(Thing) and not LampView.Shines(Thing) then
			Dress(Thing, 0, Soot)
		else
			Bare(Thing)
		end
	end
	for _, Pane in if Panes then Panes:Children() else {} do
		if not Pane.SurfaceView then
			Dress(Pane, 0)
		end
	end
	if State.Me.Weapon == "Gun" then
		Dress(Bulb :: Entity, 11 * Eyes) -- there is somebody who may shoot at it
	end
end

-- A few bodies each frame, round and round: to dress a full table at once takes longer than a frame may.
local function Look(From: Vector3, Eye: Vector3)
	if not Ids[Shades] then
		for _, M in Materials.GetMaterials() do
			local Step = tonumber(string.match(M.Name, "^Shade(%d+)$"))
			if Step then
				Ids[Step] = tostring(M.Id)
			end
		end
		if not Ids[0] or not Ids[Shades] then
			return -- not here yet
		end
	end
	if #Queue == 0 then
		for Body in World.Query(Component.Character) do
			table.insert(Queue, Body)
		end
		LookAround(From)
	end
	for _ = 1, math.min(#Queue, 3) do
		local Body = table.remove(Queue) :: Entity
		if Body:IsAlive() then
			LookAt(Body, From, Eye)
		end
	end
end

local function Shine(Body: Entity, Strength: number)
	if Body.Visible ~= (Strength > 0) then
		Body.Visible = Strength > 0
	end
	if Body.Light then
		Body.Light.Intensity = Strength
	end
end

-- Whoever watches is to see from across the room who has a weapon, and black steel is hard to find in the dark: there is a faint light over each.
local function Glint(Strength: number)
	local N = 0
	for _, Person in if Strength > 0 then State.Seats else {} do
		local Held = if Person.Weapon ~= "None" and Person.Body and Person.Body:IsAlive() then Person.Body:Find("Right Arm/Held") else nil
		local At = if Held and Held.Visible then Held.Position else nil
		if At then
			N += 1
			Glints[N] = Glints[N] or World.Spawn({
				Name = "WeaponLight",
				Position = At,
				Light = { LightColor = Color.new(0.8, 0.86, 1), Intensity = 0, Range = 6 },
				LightShadowOff = true,
			})
			Glints[N].Position = At + GlintAt
			Shine(Glints[N], Strength)
		end
	end
	for I = N + 1, #Glints do
		Shine(Glints[I], 0)
	end
end

-- Whether the light is off because the room, the table and the people change places. Nobody sees anything of it, not even those who only watch.
local function Turning(): boolean
	return not State.Room.Power and State.Idle()
end

-- Lit: the bulb burns on this screen. Day: how strongly it still does. Burst: the same with the flash of its end.
local function Dark(Dt: number, Lit: boolean, Day: number, Burst: number)
	local Me = State.Me
	local Now = World.Clock.ServerTime
	local Watches = Me.Role == "Watching"
	local Sight = Sights[if Watches then "Watching" elseif Me.Sees then "Sees" else "Guest"]
	if (Lit or Watches) and next(Changed) then
		Undress()
		table.clear(Queue)
	end
	if Lit or (Watches and Turning()) then
		InDark, Eyes = 0, 0
	else
		if InDark == 0 then
			Room, People, Across = Sight.Room, Sight.People, Sight.Across
		end
		InDark += Dt
		local T = math.clamp((InDark - Sight.Black) / Sight.Adapt, 0, 1)
		Eyes = T * T * (3 - 2 * T)
		local Follow = 1 - math.exp(-Dt * 3)
		Room, People, Across = math.lerp(Room, Sight.Room, Follow), math.lerp(People, Sight.People, Follow), math.lerp(Across, Sight.Across, Follow)
	end
	local Air = World.Ambient :: any -- the type definitions call it read-only, but every client may have its own
	Air.Tint = DayTint:Lerp(Sight.Tint, Eyes)
	Air.Intensity = if Lit then DayRoom else math.max(DayRoom * Day, Room * Eyes)
	Dim(if Lit or Watches then 0 else (math.max(People, Across) + Steel) * Eyes)

	local Body = Players.Local and Players.Local.Avatar
	local At, Turn = Body and Body.Position, Body and Body.Rotation
	local Own = not Lit and Me.Role == "Guest" and At ~= nil
	if Glow.Visible ~= Own then
		Glow.Visible = Own
	end
	if Own and At and Turn and Glow.Light then
		Glow.Position = At + Turn:Apply(GlowAt)
		Glow.Light.Intensity = GlowLight * Eyes
	end
	Shine(Moon, if Watches then Moonlight * Eyes else 0)

	Shot = Shot or World.Find("Flash")
	local Blaze = Shot and Shot.Light
	if Blaze and Blaze.Intensity > 1 and not Lit then
		Undress() -- for that moment everybody is there, with a face
		NextLook = Now + 0.12
	elseif not Lit and not Watches and Burst < 0.04 and Now >= NextLook then -- at once: a burning hat must not be the only light in the room
		local Camera = World.Viewport.Camera
		local Eye = Camera and Camera.Position or BulbAt
		Look(At or Eye, Eye)
	end
end

function LampView.Update(Dt: number)
	if not Bulb then
		Find()
		if not Bulb then
			return
		end
		Build()
	end
	local Now = World.Clock.ServerTime
	local Whole = State.Room.Lamp
	local Lit = Whole and State.Room.Power
	if Lit and not WasLit then
		LitSince = Now
	end
	WasLit = Lit
	local Its, Decor = Config.Table(), Rooms.Of(Config.Place)
	for Key, S in Shadows do
		if S.Part.Visible ~= (Key == Its.Key and Settings.Shadows == "Off") then
			S.Part.Visible = not S.Part.Visible
		end
		if S.Part.Visible then
			local Own = Decor.Tables[Key].Shadow or S
			S.Part.Color, S.Part.Size = Own.Color, Vector3.new(Own.Wide, 0.1, Own.Wide)
		end
	end

	local Lean = Sway(Now)
	for _, H in Hanging do
		local Cloth = Decor.Clothes[Rooms.Kind(H.Part)]
		local Here = if H.Place then H.Place == Config.Place else not (Cloth and Cloth.Gone)
		if Here then
			H.Part.Position = Pivot + Lean:Apply(H.At - Pivot)
			H.Part.Rotation = Lean * H.Rot
		elseif H.Here then
			H.Part.Position = H.At - DEEP -- the server has said so as well, but perhaps a moment before this client heard of the other room
		end
		H.Here = Here
	end
	Fx.Position = Pivot + Lean:Apply(BulbAt - Pivot)
	Fx.Rotation = Lean

	local Watches = State.Me.Role == "Watching"
	local Goal = if Lit then 1 elseif Whole and Watches and not Turning() then Low else 0 -- how much light it is to give
	Heat += (Goal ^ (1 / 3) - Heat) * (1 - math.exp(-Dt * (if Lit then 14 elseif not Whole then 40 elseif Turning() then 10 else 5)))
	Flash *= math.exp(-Dt * 22)
	After *= math.exp(-Dt * 3.2)
	local Level = Heat ^ 3
	if Goal > 0 then
		Level *= Unrest(Now)
	end
	if Lit and Now - LitSince < 0.45 then
		Level *= 0.55 + math.abs(math.noise(Now * 30, 1)) * 1.1
	end
	local Hot = Level + Flash * 3 + After * 0.02
	local Yellow = math.clamp(Level ^ 0.6 + Flash * 2, 0, 1) -- a weak filament is red
	local B = assert(Bulb)
	local L = B.Light
	if L then
		L.Intensity = if Hot < 0.002 then 0 else Full * Hot * Its.Weak * Decor.Lamp.Strong
		L.Range = Reach * Its.Short
		L.LightColor = Ember:Lerp(Decor.Lamp.Tint or Tint, Yellow)
	end
	B.Color = GlassOut:Lerp(GlassHot, math.clamp(Level * 1.3, 0, 1))
	local Material = if Heat > 0.05 then "Neon" else "SmoothPlastic"
	if B.Material ~= Material then
		B.Material = Material
	end
	if Stub.Visible == Whole then
		Stub.Visible = not Whole
		if Whole then
			B:ClearOverride(Component.Transparency.Transparency)
		else
			B:Override(Component.Transparency.Transparency, 1)
		end
	end
	if not Whole then
		Wire.Color = GlassOut:Lerp(Ember, math.clamp(After * 1.6, 0, 1))
	end
	for I, Strength in { 0.09, 0.018 } do
		local Sprite = Halos[I].ParticleSprite
		if Sprite then
			Sprite.Emissive = Strength * math.min(Hot, 3)
		end
	end
	local Motes = Dust.ParticleSprite
	if Motes then
		Motes.Emissive = 0.03 * math.min(Level, 1)
	end

	if #Bits > 0 then
		MoveBits(Dt)
	end
	Dark(Dt, Goal > 0, Level, Hot)
	Glint(if Lit or not Watches then 0 elseif Whole then GlintLight else GlintLight * Eyes)
end

function LampView.Start()
	Net.On(Msg.Bulb, function(Data)
		if Data.What == "Break" and Bulb then
			Shatter(Data.At)
		elseif Data.What == "Restore" then
			KickAt = -100
		end
	end)
	Net.On(Msg.Death, function()
		DeathAt = World.Clock.ServerTime
	end)
end

return LampView
