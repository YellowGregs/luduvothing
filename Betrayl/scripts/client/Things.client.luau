--!strict
-- Knives, guns, chairs and the crates on the screen, as real things in 3D. They stand far above the place, where none of the game's cameras looks
-- and none of its lamps shines. Cameras of their own draw them into see-through pictures that lie on the screen. What stands at the edge of such a
-- picture is cut off there, and so it can scroll.
-- Everything is measured in interface points from the upper left corner of whatever the picture lies in.
local Arsenal = require("@scripts/shared/Arsenal")
local Config = require("@scripts/shared/Config")
local Skins = require("@scripts/shared/Skins")
local Type = require("@scripts/client/Type.client")

export type Kind = Skins.Kind | "Crate"
export type Piece = {
	Body: Entity,
	Lid: Entity?, -- of a crate
	Crests: { [string]: Entity }, -- what stands on that: one for each of the crates
	Kind: Kind,
	Look: string, -- a skin, or which of the crates it is
	Model: string,
	Frame: Frame,
	In: Picture, -- which picture it is seen in
	X: number, -- where its foot stands
	Y: number,
	Tall: number,
	Spin: number, -- degrees away from the way it usually faces
	Open: number, -- the lid, 0..1
}
-- One of the pictures: where its things are in the world, the camera that draws them, and where the middle of it lies.
export type Picture = { Far: Vector3, Eye: Entity?, View: Entity, X: number, Y: number }
type Shape = { Mesh: string, Size: Vector3, Stand: Rotation }
type Frame = { Tall: number, Foot: number, Aside: number }
type Crest = { Mesh: string, Size: Vector3, At: Vector3, Turn: Rotation }
type Crate = { Dye: Color, Crest: Crest?, Body: string?, Lid: string?, Paint: string? }

local Things = {}

local FAR = Vector3.new(0, 600, 0) -- from one picture to the next: further than their lamps shine
local BACK = 400 -- how far away the camera is: from there a long lens draws nearly without perspective, also at the ends of a wide picture
local SCALE = 0.05 -- world units for a point: a chair is then about as large as in the room
local LAMP = 130 -- how far away the lamps are: one that is close would light only the middle
local SKIN, STEEL = 0.36, 0.8 -- in a light that is right for our dark wood the skins would be white, but not the thin steel of a chair
local FINE = 1.5 -- pixels of a picture for each one on the screen: the engine smooths no edges in it
local MOST = 2048 -- pixels a picture can have on a side. With more the engine says nothing and squeezes it

local function Turned(X: number, Y: number, Z: number): Rotation
	return Rotation.fromEuler(Vector3.new(X, Y, Z))
end

-- How each kind stands.
local Shapes: { [Kind]: Shape } = {
	Knife = { Mesh = Arsenal.Knife.Mesh, Size = Arsenal.Knife.Size, Stand = Turned(0, 0, -34) * Turned(0, 74, 0) * Turned(90, 0, 0) },
	Gun = { Mesh = Arsenal.Gun.Mesh, Size = Arsenal.Gun.Size, Stand = Turned(0, -74, 0) * Turned(50, 0, 0) },
	Chair = { Mesh = "assets/chair.glb", Size = Config.Chair.Size, Stand = Turned(14, 0, 0) * Turned(0, 148, 0) },
	Crate = { Mesh = "assets/crate.glb", Size = Vector3.new(3, 1.46, 2.1), Stand = Turned(18, 0, 0) * Turned(0, 154, 0) },
}
-- What there is to see of each model then, in its own units: how tall it is, how far its lower end is below the point where it is held, and how far
-- its middle is to the right of that. source/skins/frame.py measures the models and writes these lines. A wide one counts as taller, or it would
-- reach over its card.
local Frames: { [string]: Frame } = {
	["assets/knife.glb"] = { Tall = 1.95, Foot = 0.97, Aside = -0.03 },
	["assets/revolver.glb"] = { Tall = 2.05, Foot = 1.03, Aside = -0.25 },
	["assets/chair.glb"] = { Tall = 5.18, Foot = 2.63, Aside = 0.05 },
	["assets/crate.glb"] = { Tall = 2.16, Foot = 1.07, Aside = 0.00 },
	["assets/gent_knife.glb"] = { Tall = 2.00, Foot = 0.99, Aside = -0.07 },
	["assets/gent_chair.glb"] = { Tall = 5.25, Foot = 2.63, Aside = 0.01 },
	["assets/cleaver.glb"] = { Tall = 2.28, Foot = 0.99, Aside = -0.01 },
	["assets/razor.glb"] = { Tall = 2.09, Foot = 0.91, Aside = -0.06 },
	["assets/dagger.glb"] = { Tall = 1.99, Foot = 0.98, Aside = -0.04 },
	["assets/karambit.glb"] = { Tall = 2.05, Foot = 0.94, Aside = -0.10 },
	["assets/snubnose.glb"] = { Tall = 1.42, Foot = 0.77, Aside = -0.33 },
	["assets/cowboy.glb"] = { Tall = 2.08, Foot = 0.99, Aside = -0.24 },
	["assets/magnum.glb"] = { Tall = 2.11, Foot = 1.00, Aside = -0.22 },
	["assets/golden.glb"] = { Tall = 2.01, Foot = 0.99, Aside = -0.25 },
	["assets/icicle.glb"] = { Tall = 1.96, Foot = 0.98, Aside = -0.04 },
	["assets/nutcracker.glb"] = { Tall = 2.02, Foot = 1.00, Aside = -0.25 },
	["assets/krampus.glb"] = { Tall = 6.26, Foot = 2.59, Aside = 0.07 },
	["assets/xmas_crate.glb"] = { Tall = 2.18, Foot = 1.08, Aside = 0.01 },
}
-- The lid of the crate: its size, the hinge seen from the middle of the crate, and its middle seen from the hinge.
local LID, HINGE, OVER = Vector3.new(3.2, 0.8, 2.26), Vector3.new(0, 0.685, 1), Vector3.new(0, 0.075, -1)
local SWING = 104 -- degrees the lid opens; beyond 108 its iron bands would run into each other
-- What tells the crates apart: the colour of the wood, and on the lid one of the things that are in it. At is seen from the middle of the lid, whose
-- flat top is 0.36 above that. The Christmas crate has a box and a lid of its own, with the same measures and the same hinge.
local Crates: { [string]: Crate } = {
	Knife = {
		Dye = Color.White,
		Crest = {
			Mesh = Arsenal.Knife.Mesh,
			Size = Arsenal.Knife.Size * 0.62,
			At = Vector3.new(0.2, 0.84, -0.1),
			Turn = Turned(0, 96, 0) * Turned(-68, 0, 0),
		},
	},
	Gun = {
		Dye = Color.new(0.35, 0.6, 1),
		Crest = {
			Mesh = Arsenal.Gun.Mesh,
			Size = Arsenal.Gun.Size * 0.95,
			At = Vector3.new(0, 0.54, -0.1),
			Turn = Turned(0, 90, 0) * Turned(0, 0, 90),
		},
	},
	Chair = {
		Dye = Color.new(0.85, 0.33, 0.28),
		Crest = {
			Mesh = "assets/chair.glb",
			Size = Config.Chair.Size * 0.26,
			At = Vector3.new(0.1, 0.97, -0.1),
			Turn = Turned(0, 8, 0),
		},
	},
	Christmas = { Dye = Color.White, Body = "assets/xmas_crate.glb", Lid = "assets/xmas_lid.glb", Paint = "CrateChristmas" },
}

local Holder: Entity? = nil -- everything in the world; nil while nothing is shown
local Pictures: { Picture } = {}
local Spare: { [string]: { Piece } } = {} -- by model, out of sight: what is made anew, or gets another model, shows a moment too late

-- Puts a piece where its fields say it is.
function Things.Place(P: Piece)
	local Shape, Frame, V = Shapes[P.Kind], P.Frame, P.In
	local Near = 3 * P.Tall * SCALE -- a larger one stands nearer, in front of its neighbours
	local Less = 1 - Near / BACK -- so that it looks no larger for it, and no further out
	local Scale = P.Tall * SCALE / Frame.Tall * Less
	local Spin = Turned(0, P.Spin, 0)
	local Turn = Spin * Shape.Stand
	local Middle = V.Far + Vector3.new((P.X - V.X) * SCALE * Less, (V.Y - P.Y) * SCALE * Less + Frame.Foot * Scale, Near)
	Middle -= Spin:Apply(Vector3.XAxis * (Frame.Aside * Scale)) -- it turns round the middle of what there is to see
	P.Body.Position, P.Body.Rotation, P.Body.Size = Middle, Turn, Shape.Size * Scale
	local Lid = P.Lid
	if Lid then
		local C, Crest, Swing = Crates[P.Look].Crest, P.Crests[P.Look], Turn * Turned(SWING * P.Open, 0, 0)
		local Over = Middle + Turn:Apply(HINGE * Scale) + Swing:Apply(OVER * Scale)
		Lid.Position, Lid.Rotation, Lid.Size = Over, Swing, LID * Scale
		if C and Crest then
			Crest.Position, Crest.Rotation, Crest.Size = Over + Swing:Apply(C.At * Scale), Swing * C.Turn, C.Size * Scale
		end
	end
end

local function Spawn(Mesh: string): Entity
	return Arsenal.Ghost({
		Name = "Thing",
		Parent = assert(Holder),
		Mesh = Mesh,
		Size = Vector3.One,
		Position = FAR,
		Rotation = Rotation.Identity,
		Material = Arsenal.Paint,
		Color = Color.White,
		Anchored = true,
		ShadowOff = true,
	})
end

-- The file with the shape of a thing in this look, or of this crate.
function Things.Model(Kind: Kind, Look: string): string
	return (if Kind == "Crate" then Crates[Look].Body else Skins.Models[Skins.Of(Kind, Look)]) or Shapes[Kind].Mesh
end

-- Only after Things.Open. Nothing is seen of it before it is painted, so do that before you place it. It keeps its model: another look needs the
-- same one.
function Things.New(Kind: Kind, Look: string, In: Picture): Piece
	local Common, Model = Shapes[Kind].Mesh, Things.Model(Kind, Look)
	local Old = Spare[Model] and table.remove(Spare[Model])
	if Old then
		Old.In = In
		return Old
	end
	local Crests = {}
	for Name, C in if Kind == "Crate" and Model == Common then Crates else {} do
		if C.Crest then
			Crests[Name] = Spawn(C.Crest.Mesh)
		end
	end
	return {
		Body = Spawn(Model),
		Lid = if Kind == "Crate" then Spawn(Crates[Look].Lid or "assets/lid.glb") else nil,
		Crests = Crests,
		Kind = Kind,
		Look = Look,
		Model = Model,
		Frame = Frames[Model] or Frames[Common],
		In = In,
		X = 0,
		Y = 0,
		Tall = 1,
		Spin = 0,
		Open = 0,
	}
end

-- Bright: 1 as in a good light. Without it there is nothing to be seen.
function Things.Paint(P: Piece, Look: string, Bright: number?)
	P.Look = Look
	local Lid = P.Lid
	if Lid then
		local C = Crates[Look]
		for _, Part in { P.Body, Lid } do
			Part.Visible, Part.Material, Part.Color = true, C.Paint or Arsenal.Paint, C.Dye
		end
		for Name, Crest in P.Crests do
			Crest.Visible = Name == Look
		end
		return
	end
	local Paint = Skins.Of(P.Kind :: Skins.Kind, Look)
	-- The Gentleman's chair is as dark as our wood. Nearly so is what has a shape of its own, and all that lies on the pictures of Christmas.
	local Dark = Paint == Arsenal.Paint or Paint == "ChairVip"
	local Thin = Paint == "ChairMetal" or Skins.Own[Look] ~= nil or (Skins.Names[Look] or 0) > 16
	local Tint = (Bright or 0) * (if Dark then 1 elseif Thin then STEEL else SKIN)
	if Paint == Arsenal.Paint and P.Kind == "Chair" then
		Paint = "Shown" -- see server/Mood
	end
	P.Body.Visible, P.Body.Material, P.Body.Color = Bright ~= nil, Paint, Color.new(Tint, Tint, Tint)
end

function Things.Remove(P: Piece)
	P.Body.Visible = false
	if P.Lid then
		P.Lid.Visible = false
	end
	for _, Crest in P.Crests do
		Crest.Visible = false
	end
	P.Spin, P.Open = 0, 0
	Spare[P.Model] = Spare[P.Model] or {}
	table.insert(Spare[P.Model], P)
end

-- What a picture covers of its parent. Whatever changes there: place every piece in it again.
function Things.Look(V: Picture, Left: number, Top: number, Wide: number, Tall: number)
	local Eye = V.Eye
	if Eye then
		local Fine = math.min(FINE / Type.Pixel, MOST / math.max(Wide, Tall))
		local Lens, Target = Eye.CameraLens :: CameraLens, Eye.CameraTarget :: CameraTarget
		V.X, V.Y = Left + Wide / 2, Top + Tall / 2
		Target.Width, Target.Height = math.round(Wide * Fine), math.round(Tall * Fine)
		Lens.FovY = 2 * math.atan(Tall * SCALE / 2 / BACK)
		Type.Frame(V.View, Left, Top, Wide, Tall);
		(V.View.UIViewport :: UIViewport).Camera = Eye
		V.View.UIHidden = false
	end
end

-- Nothing is seen in it for now, and so it costs nothing.
function Things.Hide(V: Picture)
	V.View.UIHidden = true;
	(V.View.UIViewport :: UIViewport).Camera = nil
end

-- The cameras and their lamps, before anything else.
function Things.Open()
	if Holder then
		return
	end
	local New = World.Spawn({ Name = "Things" })
	Holder = New
	for _, V in Pictures do
		-- One lamp from the upper left like the bulb, and a colder one from behind that draws the edges.
		for _, L in {
			{ Way = Vector3.new(-0.45, 0.6, 0.66), Tint = Color.new(1, 0.93, 0.8), Bright = 9 },
			{ Way = Vector3.new(0.65, 0.45, -0.6), Tint = Color.new(0.75, 0.86, 1), Bright = 7 },
		} do
			World.Spawn({
				Name = "Lamp",
				Parent = New,
				Position = V.Far + L.Way * LAMP,
				Light = { LightColor = L.Tint, Intensity = L.Bright * LAMP * LAMP, Range = LAMP * 3 },
				LightShadowOff = true,
			})
		end
		V.Eye = World.Spawn({
			Name = "Eye",
			Parent = New,
			CameraLens = { NearZ = BACK - 100, FarZ = BACK + 100 },
			Position = V.Far + Vector3.new(0, 0, BACK),
			Rotation = Rotation.Identity, -- a camera without one draws nothing
			CameraTarget = { Transparent = true },
		})
	end
end

-- Takes everything away, so that it costs nothing while nobody looks.
function Things.Close()
	for _, V in Pictures do
		Things.Hide(V)
		V.Eye = nil
	end
	if Holder then
		Holder:Destroy()
		Holder = nil
	end
	table.clear(Spare)
end

-- A picture in this part of the interface. Order: over which of the others in there it lies.
function Things.Picture(Parent: Entity, Order: number): Picture
	local View = World.Spawn({ Name = "Things", Parent = Parent, UIRect = {}, UIViewport = {}, UIHidden = true, UIOrder = { ZIndex = Order } })
	local V: Picture = { Far = FAR * (#Pictures + 1), Eye = nil, View = View, X = 0, Y = 0 }
	table.insert(Pictures, V)
	return V
end

return Things
