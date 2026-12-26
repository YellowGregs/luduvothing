--!strict
-- The cards in the box of client/Bag: on each a thing in 3D or a heap of coins, and its name on a strip along its foot, in the colour of how rare it is.
-- In the upper corners is room for something short. The card that somebody points at gets a little lighter, and the thing on it grows and turns.
-- They stand in three areas side by side. Each is cut off at its edges, and what has no room in one can be scrolled.
-- Whoever draws a page says which cards there are now. The same card keeps its key; what is new grows out of its place, or comes from the card it was
-- taken from.
local Boxes = require("@scripts/client/Box.client")
local Coin = require("@scripts/client/Coin.client")
local Sfx = require("@scripts/client/Sfx.client")
local Skins = require("@scripts/shared/Skins")
local Things = require("@scripts/client/Things.client")
local Type = require("@scripts/client/Type.client")

export type Place = "Left" | "Middle" | "Right"
-- One of the three areas on this page, in units of the box. Deep: how high all of it is, if that is more than Tall. With another Page it begins at the
-- top again.
export type Room = { X: number, Y: number, Wide: number, Tall: number, Deep: number?, Page: string? }
export type Card = {
	Key: string,
	From: { string }?, -- keys: the first of these cards that is there is the one its thing was taken from
	In: Place?, -- in the middle, if nothing is said
	Kind: Things.Kind?, -- of the thing on it
	Look: string?,
	Heap: { Look: Coin.Look, Size: number }?, -- or coins. They never change under one key either
	X: number, -- the upper left corner and the size of the card, in units of the box, as if nothing was scrolled
	Y: number,
	Wide: number,
	Tall: number,
	High: number, -- of the thing. It gets smaller where there is no room for that
	Size: number, -- of the letters: always the same under one key
	Name: string,
	Tint: Color?, -- of the name, if it is not that of all lettering
	Strip: Color?, -- without one the name stands on the card itself
	Point: string?, -- what stands there instead of the name while somebody points at the card
	Line: string?, -- larger letters over the strip
	Left: string?, -- in the upper corners
	Right: string?,
	Lit: boolean?, -- lighter than the others
	Bare: boolean?, -- no card, only the thing
	Dim: boolean?, -- in less light, unless somebody points at it
	Gone: boolean?, -- only its place is left
	Click: (() -> ())?,
}
-- Root cuts off what reaches over the edges. In it lie the grounds of the cards, over them the picture with the things, and over that the words.
type Area = { Root: Entity, Back: Entity, Front: Entity, Picture: Things.Picture, Room: Room, At: number, Left: number, Top: number }
type Cell = {
	Card: Card,
	Area: Area,
	Piece: Things.Piece?,
	Coins: Coin.Sign?,
	Panel: Entity,
	Strip: Entity,
	Button: Entity,
	Name: Type.Label,
	Line: Type.Label,
	Left: Type.Label,
	Right: Type.Label,
	X: number, -- where the thing is going, seen from the corner of its area
	Y: number,
	Tall: number,
}

local STRIP, NAME = 2, 1.45 -- how high the strip is, and the room for a name without one, in letters
local FLOOR, ROOF = 0.05, 0.035 -- from there to the foot of the thing, and over its head, in cards
local LARGE = 5 -- so much larger are the letters of the line over the strip
local SIDE = 8 -- how far an area reaches over its cards, in units of the box: things that turn need that
local MORE = 40 -- how far its picture reaches over that while it can be scrolled: the picture follows a moment later
local DIM = 0.85 -- how much light is left on what is Dim: every skin has to look like itself
local LID = 0.52 -- seconds until the lid is open: that is when it lands in audio/crate.ogg
local POINTED = 1.2 -- how much larger a thing is that somebody points at
local CREST = 1.45 -- how much taller a crate is with what lies on its lid
local TURN = 70 -- degrees a second, for that and for what has just come out of the crate
local EARLY, WARM, FAINT = 20, 700, 0.005 -- see Shelf.Warm: seconds, size, opacity

local Shelf = {}

local Box: Boxes.Box -- that of the bag
local Areas: { [Place]: Area } = {}
local Faint: Things.Picture -- see Shelf.Warm
local Cells: { [string]: Cell } = {}
local Over: Cell? = nil -- the pointer or the gamepad is on it
local Prize: { Key: string, Age: number }? = nil -- it has come out of the crate, whose lid is open meanwhile
local First: { Things.Piece } = {} -- see Shelf.Warm

-- A point of the box in an area, in interface points from its corner.
local function Spot(A: Area, X: number, Y: number): (number, number)
	return (X - A.Room.X + SIDE) * Box.K, (Y - A.Room.Y + SIDE) * Box.K
end

-- The words of one card, how light it is, and the light on its thing.
local function Write(C: Cell)
	local T, On, K = C.Card, Over == C and not C.Card.Gone, Box.K
	local Left, Top = Spot(C.Area, T.X, T.Y)
	local Wide, Tall, Size = T.Wide * K, T.Tall * K, T.Size * Type.Unit
	local Bright = On or not T.Dim
	local Foot = Top + Tall - (if T.Strip then STRIP / 2 - 0.34 else 0.6) * Size -- of the name
	local P, Coins = C.Piece, C.Coins
	if P and T.Look then
		Things.Paint(P, T.Look, if T.Gone then nil elseif Bright then 1 else DIM)
	end
	if Coins then
		Type.Frame(Coins.Root, C.X - Coins.Width / 2, C.Y - Coins.Height)
	end
	local function Say(L: Type.Label, Text: string?, Loud: number)
		L:Set(if T.Gone or T.Bare then "" else Text or "")
		L:SetOpacity(if Bright then Loud else 0.6 * Loud)
	end
	C.Name:SetTint(T.Tint)
	C.Name:SetWrap(Wide - 0.7 * Size) -- a long name on a small card gets smaller letters
	Say(C.Name, if On and T.Point then T.Point else T.Name, 0.95)
	C.Name:Place(Left + Wide / 2, Foot)
	Say(C.Line, T.Line, 0.95)
	C.Line:Place(Left + Wide / 2, Top + Tall - (STRIP + 0.75) * Size)
	Say(C.Left, T.Left, 0.85)
	C.Left:Place(Left + 0.55 * Size, Top + 1.3 * Size)
	Say(C.Right, T.Right, 0.6)
	C.Right:Place(Left + Wide - 0.55 * Size, Top + 1.3 * Size)

	Type.Frame(C.Panel, Left, Top, Wide, Tall)
	Type.Frame(C.Button, Left, Top, Wide, Tall)
	C.Panel.UICorner = 9 * K
	C.Panel.UIHidden = T.Bare == true;
	(C.Panel.UIPanel :: UIPanel).Opacity = if T.Lit then 0.15 elseif On and T.Click then 0.1 elseif T.Gone then 0.02 else 0.05
	C.Button.UIHidden = T.Bare == true;
	(C.Button.UICursor :: UICursor).Shape = if T.Click and not T.Gone then "Pointer" else "Auto"
	local Strip = T.Strip
	C.Strip.UIHidden = not Strip or T.Gone == true
	if Strip then
		local Ground = C.Strip.UIPanel :: UIPanel
		Type.Frame(C.Strip, Left, Top + Tall - STRIP * Size, Wide, STRIP * Size)
		C.Strip.UICornerRadii = { Radii = Insets.new(0, 0, 9 * K, 9 * K) }
		Ground.Color = if On and T.Click then Strip:Lerp(Type.Bone, 0.22) else Strip
		Ground.Opacity = if Bright then 1 else 0.45
	end
end

local function New(T: Card, A: Area): Cell
	local function Text(Size: number, Align: "Left" | "Center" | "Right"): Type.Label
		return Type.Label(A.Front, { Size = Size, Align = Align, Shadow = 0.6, Small = if Align == "Center" then 0.5 else nil })
	end
	local C: Cell = {
		Card = T,
		Area = A,
		Piece = if T.Kind then Things.New(T.Kind, T.Look or "", A.Picture) else nil,
		Coins = if T.Heap then Coin.New(A.Front, T.Heap.Look, T.Heap.Size) else nil,
		Panel = World.Spawn({ Name = "Card", Parent = A.Back, UIRect = {}, UIPanel = { Color = Type.Bone } }),
		Strip = World.Spawn({ Name = "Strip", Parent = A.Back, UIRect = {}, UIPanel = {}, UIOrder = { ZIndex = 1 } }),
		Button = World.Spawn({
			Name = T.Key,
			Parent = A.Front,
			UIRect = {},
			UIButton = true,
			UISelectionRingOff = true,
			UICursor = { Shape = "Pointer" },
		}),
		Name = Text(T.Size, "Center"),
		Line = Text(T.Size + LARGE, "Center"),
		Left = Text(T.Size - 1, "Left"),
		Right = Text(T.Size - 1, "Right"),
		X = 0,
		Y = 0,
		Tall = 0,
	}
	C.Button:On(Component.UIButton.Clicked, function()
		if C.Card.Click and not C.Card.Gone then
			C.Card.Click()
			Sfx.Tap()
		end
	end)
	local function Point(On: boolean)
		local Was = Over
		Over = if On then C elseif Was == C then nil else Was
		if Was and Was ~= C then
			Write(Was)
		end
		Write(C)
	end
	C.Button:On(Component.UIButton.HoverChanged, function(On: boolean)
		Point(On and Input.PreferredInput ~= "Touch") -- a finger that has gone still counts, and the thing would turn for ever
	end)
	C.Button:On(Component.UIRect.SelectionChanged, Point)
	return C
end

local function Remove(C: Cell)
	Over = if Over == C then nil else Over
	Cells[C.Card.Key] = nil
	if C.Piece then
		Things.Remove(C.Piece)
	end
	if C.Coins then
		C.Coins:Destroy()
	end
	for _, E in { C.Panel, C.Strip, C.Button } do
		E:Destroy()
	end
	for _, L in { C.Name, C.Line, C.Left, C.Right } do
		L:Destroy()
	end
end

-- The engine loads a model only when it has to draw it, and it makes the pattern of a skin only when that has been seen for two or three seconds.
-- Until then a card would be empty, or its thing would have a single colour. So before anybody opens the box everything there is is drawn once,
-- as large as in the box and so faint that nobody can see it. The engine leaves out what is fainter still, tiny, or over the edge of the screen.
function Shelf.Warm()
	local Size, Row = WARM * Type.Unit, math.ceil(math.sqrt(#Skins.Sold + #Skins.Kinds + #Skins.Things))
	Things.Open()
	Things.Look(Faint, 0, 0, Size, Size);
	(Faint.View.UIViewport :: UIViewport).Opacity = FAINT
	local function Draw(Kind: Things.Kind, Look: string)
		local P, Room = Things.New(Kind, Look, Faint), Size / Row
		P.X, P.Y, P.Tall = (#First % Row + 0.5) * Room, (#First // Row + 0.9) * Room, 0.8 * Room
		Things.Paint(P, Look, 1)
		Things.Place(P)
		table.insert(First, P)
	end
	for _, Group in Skins.Sold do
		Draw("Crate", Group)
	end
	for _, Kind in Skins.Kinds do
		Draw(Kind, "") -- the ordinary ones
	end
	for _, T in Skins.Things do
		Draw(T.Kind, T.Look)
	end
	task.delay(EARLY, function()
		for _, P in First do
			Things.Remove(P)
		end
		table.clear(First)
		Things.Hide(Faint)
		if not next(Cells) then
			Things.Close()
		end
	end)
end

-- How far an area can be scrolled, in interface points.
local function Reach(A: Area): number
	return math.max((A.Room.Deep or 0) - A.Room.Tall, 0) * Box.K
end

-- Puts the picture where the area is scrolled to.
local function Follow(A: Area)
	local K, R, Extra = Box.K, A.Room, if Reach(A) > 0 then MORE else 0
	Things.Look(A.Picture, 0, A.At - Extra * K, (R.Wide + 2 * SIDE) * K, (R.Tall + 2 * SIDE + 2 * Extra) * K)
end

local function Open(A: Area, R: Room)
	local K, Frame = Box.K, A.Root.UIScrollFrame :: UIScrollFrame
	local Was = A.Room.Page
	A.Room = R
	A.Left, A.Top = Box.Spot(R.X - SIDE, R.Y - SIDE)
	Type.Frame(A.Root, A.Left, A.Top, (R.Wide + 2 * SIDE) * K, (R.Tall + 2 * SIDE) * K)
	local Far = Reach(A)
	Frame.CanvasSize = UIVector.fromPoints(0, if Far > 0 then ((R.Deep or 0) + 2 * SIDE) * K else 0)
	A.At = if Was ~= R.Page then 0 else math.clamp(Frame.CanvasPosition.Y, 0, Far)
	if Frame.CanvasPosition.Y ~= A.At then
		Frame.CanvasPosition = Vector2.new(0, A.At)
	end
	A.Root.UIHidden = false
	Follow(A)
end

-- These areas with these cards, and no others. The box has to be on the screen.
function Shelf.Show(Cards: { Card }, Rooms: { [Place]: Room })
	Things.Open()
	for Name, A in Areas do
		local R = Rooms[Name]
		if R then
			Open(A, R)
		else
			A.Root.UIHidden = true
			Things.Hide(A.Picture)
		end
	end
	local Old = table.clone(Cells)
	for _, T in Cards do
		local A, Known, From = Areas[T.In or "Middle" :: Place], Old[T.Key], nil :: Cell?
		for _, Key in if Known then {} else T.From or {} do
			From = From or Cells[Key]
		end
		local C = Known or New(T, A)
		local Was, Kind, Look = C.Piece, T.Kind, T.Look or ""
		if Was and Kind and Was.Model ~= Things.Model(Kind, Look) then -- another crate, where the last one stands
			local P = Things.New(Kind, Look, A.Picture)
			P.X, P.Y, P.Tall, P.Spin, P.Open = Was.X, Was.Y, Was.Tall, Was.Spin, Was.Open
			Things.Remove(Was)
			C.Piece = P
		end
		Cells[T.Key], Old[T.Key], C.Card = C, nil, T
		-- Over the foot of a card is what stands under the thing, all in letters.
		local Under = if T.Bare then 0 else (if T.Strip then STRIP else NAME) + (if T.Line then 1.9 else 0)
		local X, Y = Spot(A, T.X + T.Wide / 2, T.Y + T.Tall)
		local Tall = T.Tall * Box.K
		C.X, C.Y = X, Y - Under * T.Size * Type.Unit - (if T.Bare then 0 else FLOOR * Tall)
		local Free = Tall - (Y - C.Y) - ROOF * Tall
		-- Less than High in a small window: the letters are larger there than the rest.
		C.Tall = math.min(T.High * Box.K, if T.Bare then T.High * Box.K else Free / POINTED / (if Kind == "Crate" then CREST else 1))
		if C.Coins then
			C.Y -= math.max(Free - C.Coins.Height, 0) / 2 -- a heap lies in the middle of its room
		end
		local P = C.Piece
		if P and not Known then
			local Start = From and From.Piece
			if From and Start then -- it may have been in another area
				P.X = Start.X + From.Area.Left - A.Left
				P.Y = Start.Y + From.Area.Top - From.Area.At - A.Top + A.At
				P.Tall = Start.Tall
			else
				P.X, P.Y, P.Tall = C.X, C.Y, 0.7 * C.Tall
			end
		end
		Write(C)
		if C.Piece then
			Things.Place(C.Piece)
		end
	end
	for _, C in Old do
		Remove(C)
	end
	if Prize and not Cells[Prize.Key] then
		Prize = nil
	end
end

function Shelf.Close()
	for _, C in table.clone(Cells) do
		Remove(C)
	end
	for _, A in Areas do
		A.Root.UIHidden = true
		A.Room.Page = nil
		Things.Hide(A.Picture)
	end
	Prize = nil
	if #First == 0 then
		Things.Close()
	end
end

-- The lid of the crate opens, and the thing with that key, which is on the next page to be shown, jumps out of it to its place.
function Shelf.Unpack(Key: string)
	Prize = { Key = Key, Age = 0 }
end

-- Every frame ---------------------------------------------------------------------------------

local function Towards(From: number, To: number, Dt: number): number
	local Way = To - From
	return if math.abs(Way) < 0.05 then To else From + Way * (1 - math.exp(-14 * Dt))
end

local function Ease(T: number): number
	T = math.clamp(T, 0, 1)
	return T * T * (3 - 2 * T)
end

-- Moves a thing closer to its place. Again: its picture has moved, so it has to be placed in any case.
local function Glide(C: Cell, P: Things.Piece, Dt: number, Again: boolean)
	local On = Over == C and not C.Card.Bare
	local Tall = C.Tall * (if On then POINTED else 1)
	local Spin = if On then (P.Spin + TURN * Dt + 180) % 360 - 180 else Towards(P.Spin, 0, Dt)
	local Open = if Prize and C.Card.Key == "Crate" then Ease(Prize.Age / LID) else Towards(P.Open * 100, 0, Dt) / 100
	if Again or P.X ~= C.X or P.Y ~= C.Y or P.Spin ~= Spin or P.Tall ~= Tall or P.Open ~= Open then
		P.X, P.Y, P.Tall, P.Spin, P.Open = Towards(P.X, C.X, Dt), Towards(P.Y, C.Y, Dt), Towards(P.Tall, Tall, Dt), Spin, Open
		Things.Place(P)
	end
end

function Shelf.Update(Dt: number)
	local Moved: { [Area]: boolean } = {}
	for _, A in Areas do
		local At = (A.Root.UIScrollFrame :: UIScrollFrame).CanvasPosition.Y
		if not A.Root.UIHidden and At ~= A.At then
			A.At = At
			Follow(A)
			Moved[A] = true
		end
	end
	local Q, Crate = Prize, Cells.Crate
	local Out = if Crate then Crate.Piece else nil
	if Q then
		Q.Age += Dt
	end
	for _, C in Cells do
		local P = C.Piece
		if P and Q and Out and C.Card.Key == Q.Key then
			local Rise = Ease((Q.Age - 0.3) / 0.8)
			local Y = Out.Y - 0.1 * Out.Tall
			P.X, P.Y = Out.X + (C.X - Out.X) * Rise, Y + (C.Y - Y) * Rise - 0.4 * C.Tall * math.sin(math.pi * Rise) -- in a jump
			local Turn = if P.Kind == "Gun" then -TURN else TURN -- it points the other way than a knife, and so both show their side first
			P.Tall, P.Spin = C.Tall * (0.4 + 0.6 * Rise), (Q.Age * Turn + 180) % 360 - 180
			Things.Place(P)
		elseif P then
			Glide(C, P, Dt, Moved[C.Area] == true)
		end
	end
end

function Shelf.Start(Root: Entity, In: Boxes.Box)
	Box = In
	for _, Name in { "Left", "Middle", "Right" } :: { Place } do
		local Frame = World.Spawn({
			Name = `Shelf{Name}`,
			Parent = Root,
			UIRect = {},
			UIClips = true,
			UIScrollFrame = {},
			UIScrollBarThickness = { Thickness = 4 },
			UIOrder = { ZIndex = 3 },
			UIHidden = true,
		})
		local function Layer(As: string, Order: number): Entity
			return World.Spawn({ Name = As, Parent = Frame, UIRect = { Size = UIVector.fromScale(1, 1) }, UIOrder = { ZIndex = Order } })
		end
		Areas[Name] = {
			Root = Frame,
			Back = Layer("Back", 1),
			Front = Layer("Front", 3),
			Picture = Things.Picture(Frame, 2),
			Room = { X = 0, Y = 0, Wide = 0, Tall = 0 },
			At = 0,
			Left = 0,
			Top = 0,
		}
	end
	local Under = World.Spawn({ Name = "Warm", UIRoot = true, Parent = World.Viewport.Screen, UIOrder = { ZIndex = -9 } }) -- under everything else
	Faint = Things.Picture(Under, 0)
end

return Shelf
