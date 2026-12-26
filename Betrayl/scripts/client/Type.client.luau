--!strict
--!native
-- Our own lettering. Glyphs holds the shapes of the letters. This module draws the ones in use into a picture (the atlas), each at
-- the size it has on this very screen, and a line of text is one small piece of that picture per letter.
-- A string with a letter we have no shape for (another script, an emoji) becomes a plain engine label instead: unreadable is worse.
local Glyphs = require("@scripts/client/Glyphs.client")
local Names = require("@scripts/shared/Names")
local Signal = require("@luduvo/signal")
local Settings = Settings -- through a local name: read from the global, a setting stays what it was when the script loaded

type Align = "Left" | "Center" | "Right"
export type Style = {
	Size: number, -- letter height as in "24 pixels on a 1080 line screen"
	Opacity: number?,
	Align: Align?, -- which side of the text stays put; Left if not given
	Shadow: number?, -- strength of the soft dark edge, 0..1
	Wrap: number?, -- longest line in interface points
	Small: number?, -- a text that is too long gets smaller letters, down to this share of Size, before it takes a second line
	Quiet: number?, -- opacity of everything but the tag behind a name: a name may be dim, but the colour of its tag should be seen
	Tint: Color?, -- instead of the colour of all lettering
}
-- One letter of the font: how far the pen moves after it, its place in the kerning table, and the shapes it is made of.
-- Hue: where in the rainbow it begins. Rest: what else belongs to the same sign, see LoadTags.
type Letter = {
	Advance: number,
	Row: number,
	Col: number,
	Parts: { { Shape: number, X: number, Y: number, Size: number } },
	Color: Color?,
	Hue: number?,
	Rest: { Letter }?,
}
type Row = { First: number, Last: number, Width: number } -- a line of a wrapped text, by letter number; Width in ems
-- One letter in the atlas. X, Y, W, H are screen pixels from the pen and the baseline to the picture's corner, and its size.
type Piece = { Asset: string, At: Vector2, Size: Vector2, X: number, Y: number, W: number, H: number, Color: Color }
type Slot = { Entity: Entity, Piece: Piece?, X: number, Y: number, Opacity: number }
type Glow = { Image: Entity, Hue: number } -- a letter on the screen through which the rainbow runs
export type Stroke = { Grid: { number }, Wide: number, Tall: number, X: number, Y: number, Color: Color? } -- see Type.Trace

local FINE = 2 -- atlas pixels per screen pixel, so that text may sit on half pixels
local PAGE = 1024 -- atlas pages are this many pixels square (the engine's limit)
local INK = 0.85 -- below 1 thin strokes come out stronger; the interface blends in a way that makes white on black look thin
local SOFT = 14 -- a shadow is drawn this many pixels per em, whatever the size of the text, and blown up
local DEEP = 1.9 -- blurring leaves little of a thin stroke; this makes it dark enough again to carry a letter over a lit face
local DROP = 0.045 -- how far it falls, in ems
local LINE = 1.28 -- line height in ems
local TAG = 0.8 -- size of the letters in the tag behind a name
local APART, FLOW = 0.3, 0.25 -- in a tag with all colours: from one letter to the next, and in a second. 1 is the whole rainbow
local PLAIN = 0.9 -- size of the engine's letters, for the same height as ours
local GUESS = 0.55 -- how wide one of them is on average, in ems
local SPARE = 40 -- new letters drawn in one frame at most, the rest later: all at once on a 4K screen, and the engine stops the script
local SETTLE = 0.15 -- seconds between two new sizes while somebody drags the edge of the window
local PAGES = 8 -- with more atlas pages than this, start again with only the letters in use (it takes hundreds of rare letters)

local Type = {
	Unit = 1, -- interface points per unit of Style.Size
	Pixel = 1, -- interface points per screen pixel
	Bone = Color.fromRGB(235, 228, 214), -- the colour of all lettering: pure white glares in a room this dark
	Resized = Signal.new(), -- the window, the player's UI scale or an engine font changed; every label already has its new size
	Cleared = Signal.new(), -- the atlas starts again: whoever put a Picture there has to do it once more
}

-- Puts an element at a point of its parent, on whole pixels so that thin lines stay sharp. With Wide and Tall it gets that size.
function Type.Frame(E: Entity, X: number, Y: number, Wide: number?, Tall: number?)
	local Rect, Pixel = E.UIRect :: UIRect, Type.Pixel
	Rect.Position = UIVector.fromPoints(math.round(X / Pixel) * Pixel, math.round(Y / Pixel) * Pixel)
	if Wide and Tall then
		Rect.Size = UIVector.fromPoints(math.round(Wide / Pixel) * Pixel, math.round(Tall / Pixel) * Pixel)
	end
end

-- The font ------------------------------------------------------------------------------------

local Letters: { [number]: Letter } = {}
local ShapeAt: { number } = {} -- where each shape starts in Data
local KernAt = 0
local Data = buffer.create(0)
local Cursor = 0

local function Next(): number
	local Value, Shift = 0, 0
	while true do
		local Byte = buffer.readu8(Data, Cursor)
		Cursor += 1
		Value += bit32.lshift(bit32.band(Byte, 127), Shift)
		if Byte < 128 then
			return Value
		end
		Shift += 7
	end
end

local function Signed(Value: number): number
	return if Value % 2 == 0 then Value // 2 else -(Value + 1) // 2
end

local function Decode(Text: string): buffer
	local Value = table.create(256, 0)
	for I, From in { { 65, 90, 0 }, { 97, 122, 26 }, { 48, 57, 52 }, { 43, 43, 62 }, { 47, 47, 63 } } do
		for Byte = From[1], From[2] do
			Value[Byte] = From[3] + Byte - From[1]
		end
	end
	local In = buffer.fromstring((string.gsub(Text, "%s", "")))
	local Count = buffer.len(In) // 4
	local Out = buffer.create(Count * 3 + 1)
	for I = 0, Count - 1 do
		local Four = buffer.readu32(In, I * 4)
		local Bits = bit32.lshift(Value[bit32.extract(Four, 0, 8)], 26)
			+ bit32.lshift(Value[bit32.extract(Four, 8, 8)], 20)
			+ bit32.lshift(Value[bit32.extract(Four, 16, 8)], 14)
			+ bit32.lshift(Value[bit32.extract(Four, 24, 8)], 8)
		buffer.writeu32(Out, I * 3, bit32.byteswap(Bits))
	end
	return Out
end

local function Load()
	Data = Decode(Glyphs.Data)
	local Code = 0
	for _ = 1, Glyphs.Letters do
		Code += Next()
		local L: Letter = { Advance = Next() * Glyphs.Unit, Row = Next(), Col = Next(), Parts = {} }
		for I = 1, Next() do
			L.Parts[I] = { Shape = Next(), X = Signed(Next()), Y = Signed(Next()), Size = 1 }
		end
		Letters[Code] = L
	end
	KernAt = Cursor
	Cursor += Glyphs.KernRows * Glyphs.KernCols
	for I = 0, Glyphs.Shapes - 1 do
		local Length = Next()
		ShapeAt[I] = Cursor
		Cursor += Length
	end
end

local function Kern(A: Letter, B: Letter): number
	return buffer.readi8(Data, KernAt + A.Row * Glyphs.KernCols + B.Col) * Glyphs.KernStep
end

local function Rainbow(At: number): Color
	return Color.fromHSV(At % 1 * 360, 0.7, 1)
end

-- The tag behind a name is one letter too: a whole word, smaller and in its own colour, a little apart from the name. Everything in it stands
-- there twice, a hair's breadth apart, or its strokes would be thinner than those of the letters around it. One with all colours has a piece for
-- each of its letters: the first one, and the Rest of them behind it.
local function LoadTags()
	local Space = Letters[32]
	for _, T in Names.Tags do
		local Rest: { Letter } = {}
		local function New(): Letter
			local Hue = if T.Color then nil else (if Letters[utf8.codepoint(T.Letter)] then #Rest + 1 else 0) * APART
			return { Advance = 0, Row = Space.Row, Col = Space.Col, Parts = {}, Color = T.Color or Rainbow(Hue or 0), Hue = Hue }
		end
		local Tag = New()
		Tag.Advance = 0.22
		Letters[utf8.codepoint(T.Letter)] = Tag
		Tag.Rest = Rest
		local Apart = if string.upper(T.Word) == T.Word then 0.06 else 0.02 -- capitals need more air
		local Last = Space
		for _, Code in utf8.codes(T.Word) do
			local L = Letters[Code]
			if Tag.Hue and Last ~= Space then
				Tag = New()
				table.insert(Rest, Tag)
			end
			Tag.Advance += Kern(Last, L) * TAG
			for _, Part in L.Parts do
				for _, Aside in { 0, 0.025 } do
					table.insert(Tag.Parts, { Shape = Part.Shape, X = (Tag.Advance + Aside) / Glyphs.Unit + Part.X * TAG, Y = Part.Y * TAG, Size = TAG })
				end
			end
			Tag.Advance += L.Advance * TAG + Apart
			Last = L
		end
	end
end

-- Drawing a letter ----------------------------------------------------------------------------

-- How much of every pixel the letter covers, 0..1, at Em pixels to the em. The grid starts at pixel (X, Y) from the pen on the
-- baseline, y down, and has Rim empty pixels on every side.
local function Cover(L: Letter, Em: number, Rim: number): ({ number }, number, number, number, number)
	local K = Em * Glyphs.Unit
	local Xs, Ys, Ons, Ends = {} :: { number }, {} :: { number }, {} :: { boolean }, {} :: { number }
	local MinX, MinY, MaxX, MaxY = math.huge, math.huge, -math.huge, -math.huge
	for _, Part in L.Parts do
		Cursor = ShapeAt[Part.Shape]
		for _ = 1, Next() do
			local X, Y = 0, 0
			for _ = 1, Next() do
				local Step = Next()
				X += Signed(Step // 2)
				Y += Signed(Next())
				local Px, Py = (Part.X + X * Part.Size) * K, -(Part.Y + Y * Part.Size) * K
				MinX, MinY, MaxX, MaxY = math.min(MinX, Px), math.min(MinY, Py), math.max(MaxX, Px), math.max(MaxY, Py)
				table.insert(Xs, Px)
				table.insert(Ys, Py)
				table.insert(Ons, Step % 2 == 1)
			end
			table.insert(Ends, #Xs)
		end
	end
	local OriginX, OriginY = math.floor(MinX) - Rim, math.floor(MinY) - Rim
	local W, H = math.ceil(MaxX) + Rim - OriginX, math.ceil(MaxY) + Rim - OriginY
	local Grid = table.create((W + 1) * (H + 1), 0) -- one row and column more than the picture, for looking past its edge

	-- One straight edge. Each pixel it passes gets the change in cover to its right; adding these up along a row gives the area.
	local function Edge(X0: number, Y0: number, X1: number, Y1: number)
		if Y0 == Y1 then
			return
		end
		local Way = 1
		if Y0 > Y1 then
			X0, Y0, X1, Y1, Way = X1, Y1, X0, Y0, -1
		end
		local Slope = (X1 - X0) / (Y1 - Y0)
		local X = X0
		for Row = math.floor(Y0), math.ceil(Y1) - 1 do
			local Tall = math.min(Row + 1, Y1) - math.max(Row, Y0)
			local To = X + Slope * Tall
			local Left, Right = math.min(X, To), math.max(X, To)
			local First = math.floor(Left)
			for Col = First, math.max(First, math.ceil(Right) - 1) do
				local A, B = math.max(Left, Col), math.min(Right, Col + 1)
				local Share = Way * (if Right > Left then Tall * (B - A) / (Right - Left) else Tall)
				local Mid = (A + B) / 2 - Col
				local I = Row * W + Col + 1
				Grid[I] += Share * (1 - Mid)
				Grid[I + 1] += Share * Mid
			end
			X = To
		end
	end

	local First = 1
	for _, Last in Ends do
		-- Start on the curve, then walk round it. Two control points in a row have a hidden point of the curve halfway.
		local Px, Py = Xs[Last], Ys[Last]
		if not Ons[Last] then
			if Ons[First] then
				Px, Py = Xs[First], Ys[First]
			else
				Px, Py = (Px + Xs[First]) / 2, (Py + Ys[First]) / 2
			end
		end
		Px, Py = Px - OriginX, Py - OriginY
		local Cx, Cy, Bent = 0, 0, false
		local function To(X: number, Y: number)
			if Bent then
				local Parts = math.ceil(math.sqrt(math.abs(Px - 2 * Cx + X) + math.abs(Py - 2 * Cy + Y)) * 1.6 + 0.01)
				local Ax, Ay = Px, Py
				for I = 1, Parts do
					local T = I / Parts
					local U = 1 - T
					local Bx, By = U * U * Px + 2 * U * T * Cx + T * T * X, U * U * Py + 2 * U * T * Cy + T * T * Y
					Edge(Ax, Ay, Bx, By)
					Ax, Ay = Bx, By
				end
			else
				Edge(Px, Py, X, Y)
			end
			Px, Py, Bent = X, Y, false
		end
		local StartX, StartY = Px, Py
		for I = First, Last do
			local X, Y = Xs[I] - OriginX, Ys[I] - OriginY
			if Ons[I] then
				To(X, Y)
			else
				if Bent then
					To((Cx + X) / 2, (Cy + Y) / 2)
				end
				Cx, Cy, Bent = X, Y, true
			end
		end
		To(StartX, StartY)
		First = Last + 1
	end

	for Row = 0, H - 1 do
		local Sum = 0
		for I = Row * W + 1, Row * W + W do
			Sum += Grid[I]
			Grid[I] = math.min(math.abs(Sum), 1)
		end
	end
	return Grid, W, H, OriginX, OriginY
end

-- The atlas -----------------------------------------------------------------------------------

local Pages: { DynamicImage } = {}
local PageX, PageY, Shelf = PAGE, PAGE, 0
local Faces: { [number]: { [Letter]: Piece } } = {} -- by the height of a small x in screen pixels, which is always a whole number
local Shades: { [Letter]: Piece } = {}
local Spare = 0 -- how many more letters may be drawn in this frame

-- Puts a finished picture in colour on a page, for client/Coin: letters and coins are one picture and drawn in one go.
function Type.Picture(Pixels: buffer, W: number, H: number): (string, Vector2)
	if PageX + W > PAGE then
		PageX, PageY, Shelf = 0, PageY + Shelf + 1, 0
	end
	if PageY + H > PAGE then
		local Made, Image = pcall(DynamicImage.new, Vector2.new(PAGE, PAGE))
		if not Made then
			return "0", Vector2.Zero -- a test run without graphics: there is nothing to see, but everything else has to work
		end
		Image:Clear(Color.new(1, 1, 1, 0)) -- white even where it is see-through, or the edges of the letters turn grey
		table.insert(Pages, Image)
		PageX, PageY, Shelf = 0, 0, 0
	end
	local Page, At = Pages[#Pages], Vector2.new(PageX, PageY)
	Page:WritePixels(Pixels, { Position = At, Size = Vector2.new(W, H) })
	PageX, Shelf = PageX + W + 1, math.max(Shelf, H)
	return Page.Asset or "", At
end

-- Puts a finished letter on a page. With Mean every atlas pixel gets the average of a whole screen pixel, so that text looks the
-- same wherever it lands.
local function Store(Grid: { number }, W: number, H: number, Mean: boolean): (string, Vector2)
	local Pixels = buffer.create(W * H * 4)
	for I = 1, W * H do
		local A = Grid[I]
		if Mean then
			A = (A + Grid[I + 1] + Grid[I + W] + Grid[I + W + 1]) / 4
		end
		buffer.writeu32(Pixels, I * 4 - 4, if A > 0 then 0xFFFFFF + A ^ INK * 255 // 1 * 0x1000000 else 0xFFFFFF)
	end
	return Type.Picture(Pixels, W, H)
end

-- A letter for text whose small x is Tall screen pixels high. Nil when enough was drawn in this frame.
local function Ink(L: Letter, Tall: number): Piece?
	local Face = Faces[Tall]
	if not Face then
		Face = {}
		Faces[Tall] = Face
	end
	local Piece = Face[L]
	if not Piece and Spare > 0 then
		Spare -= 1
		local Grid, W, H, X, Y = Cover(L, Tall / Glyphs.XHeight * FINE, 2)
		local Asset, At = Store(Grid, W, H, true)
		local Shift = (FINE - 1) / 2
		Piece = {
			Asset = Asset,
			At = At,
			Size = Vector2.new(W, H),
			X = (X + Shift) / FINE,
			Y = (Y + Shift) / FINE,
			W = W / FINE,
			H = H / FINE,
			Color = L.Color or Type.Bone,
		}
		Face[L] = Piece
	end
	return Piece
end

-- The blurred letter behind it. X, Y, W and H are in ems here.
local function Shade(L: Letter): Piece?
	local Piece = Shades[L]
	if not Piece and Spare > 0 then
		Spare -= 1
		local Grid, W, H, X, Y = Cover(L, SOFT, 5)
		for _, Step in { 1, W, 1, W } do
			local From = table.clone(Grid)
			for I = 1 + 2 * Step, W * H - 2 * Step do
				Grid[I] = (From[I - 2 * Step] + From[I + 2 * Step]) / 16 + (From[I - Step] + From[I + Step]) / 4 + From[I] * 0.375
			end
		end
		for I = 1, W * H do
			Grid[I] = math.min(Grid[I] * DEEP, 1)
		end
		local Asset, At = Store(Grid, W, H, false)
		Piece = { Asset = Asset, At = At, Size = Vector2.new(W, H), X = X / SOFT, Y = Y / SOFT + DROP, W = W / SOFT, H = H / SOFT, Color = Color.Black }
		Shades[L] = Piece
	end
	return Piece
end

-- Labels --------------------------------------------------------------------------------------

local Label = {}
Label.__index = Label

export type Label = typeof(setmetatable(
	{} :: {
		Root: Entity, -- move it with Place
		Text: string,
		Width: number, -- of the longest line, in interface points
		Height: number,
		Lines: number,
		Style: Style,
		Opacity: number,
		Tall: number, -- height of a small x in screen pixels
		Word: { Letter }?, -- the text as letters, nil when it needs the engine's label
		Pens: { number }, -- where each letter starts in its line, in ems
		Rows: { Row },
		Ink: { Slot },
		Shade: { Slot },
		Plain: Entity?, -- the engine's own label
	},
	Label
))

local Live: { [Label]: true } = {}
local Late: { [Label]: true } = {} -- waiting for letters that were not drawn yet
local Foreign: { [Label]: number } = {} -- shown by the engine, and how wide that was when it was measured
local Runs: { [Label]: { Glow } } = {}

local function Add(Word: { Letter }, L: Letter)
	table.insert(Word, L)
	for _, More in L.Rest or {} do
		table.insert(Word, More)
	end
end

-- The letters of a string, or nil when one of them has no shape.
local function Spell(Text: string): { Letter }?
	if not utf8.len(Text) then
		return nil
	end
	local Out = {}
	for _, Code in utf8.codes(Text) do
		local L = Letters[Code]
		if not L then
			return nil
		end
		Add(Out, L)
	end
	return Out
end

-- Sets the letters in lines: breaks at a space if there is one, inside a word if there is not.
local function Compose(Word: { Letter }, Limit: number): ({ number }, { Row })
	local Pens, Rows = table.create(#Word, 0), {} :: { Row }
	local First, Pen, I = 1, 0, 1
	local Gap: number? = nil
	while I <= #Word do
		local L = Word[I]
		if I > First then
			Pen += Kern(Word[I - 1], L)
		end
		if L == Letters[32] then
			Gap = if I > First then I else nil
		elseif Pen + L.Advance > Limit and I > First then
			local Last = if Gap then Gap - 1 else I - 1
			table.insert(Rows, { First = First, Last = Last, Width = if Last >= First then Pens[Last] + Word[Last].Advance else 0 })
			First = Last + (if Gap then 2 else 1)
			Pen, I, Gap = 0, First, nil
			continue
		end
		Pens[I] = Pen
		Pen += L.Advance
		I += 1
	end
	table.insert(Rows, { First = First, Last = #Word, Width = Pen })
	return Pens, Rows
end

-- One line of text for a picture that somebody else paints (client/Boards). Letters we have no shape for are left out.
local function Line(Text: string): ({ Letter }, { number }, number)
	local Word: { Letter } = {}
	for _, Code in utf8.codes(Text) do
		local L = Letters[Code]
		if L then
			Add(Word, L)
		end
	end
	local Pens, Rows = Compose(Word, math.huge)
	return Word, Pens, Rows[1].Width
end

-- How wide it is, in ems.
function Type.Wide(Text: string): number
	return (select(3, Line(Text)))
end

-- Its letters at Em pixels to the em: how much of every pixel each one covers, and where the corner of that grid lies, seen from the start
-- of the baseline.
function Type.Trace(Text: string, Em: number): { Stroke }
	local Word, Pens = Line(Text)
	local Out = {}
	for I, L in Word do
		if #L.Parts > 0 then
			local Grid, Wide, Tall, X, Y = Cover(L, Em, 1)
			table.insert(Out, { Grid = Grid, Wide = Wide, Tall = Tall, X = X + math.round(Pens[I] * Em), Y = Y, Color = L.Color })
		end
	end
	return Out
end

-- Height of a small x in whole screen pixels, and what an em then measures in interface points.
local function TallOf(S: Style): number
	return math.max(1, math.round(S.Size * Type.Unit / Type.Pixel * Glyphs.XHeight))
end

local function EmOf(Tall: number): number
	return Tall / Glyphs.XHeight * Type.Pixel
end

-- How wide a label with letters of this Size is, in interface points. They are whole pixels high: in a small window that can be a good deal more.
function Type.Room(Text: string, Size: number): number
	return Type.Wide(Text) * EmOf(TallOf({ Size = Size }))
end

-- The colour a piece of this label is shown in.
local function Tone(self: Label, P: Piece): Color
	return if P.Color == Type.Bone then self.Style.Tint or P.Color else P.Color
end

-- Shows piece number I of a layer, touching only what changed.
local function Put(self: Label, Layer: { Slot }, I: number, P: Piece, X: number, Y: number, Scale: number, Opacity: number)
	local S = Layer[I]
	if not S then
		local New: Slot = {
			Entity = World.Spawn({
				Parent = self.Root,
				UIRect = {},
				UIOrder = { ZIndex = if Layer == self.Shade then 0 else 1 },
				UIImage = { Color = Tone(self, P), Opacity = Opacity },
				UIImageScale = {},
			}),
			Piece = nil,
			X = 0,
			Y = 0,
			Opacity = Opacity,
		}
		S, Layer[I] = New, New
	end
	local E, Old = S.Entity, S.Piece
	if Old ~= P then
		local Image = E.UIImage :: UIImage
		if not Old or Old.Asset ~= P.Asset then
			Image.Asset = P.Asset
		end
		if not Old or Old.Color ~= P.Color then
			Image.Color = Tone(self, P)
		end
		local Cut = E.UIImageScale :: UIImageScale
		Cut.RectOffset, Cut.RectSize = P.At, P.Size;
		(E.UIRect :: UIRect).Size = UIVector.fromPoints(P.W * Scale, P.H * Scale)
		if not Old then
			E.UIHidden = false
		end
	end
	if S.Opacity ~= Opacity then
		S.Opacity = Opacity;
		(E.UIImage :: UIImage).Opacity = Opacity
	end
	if Old ~= P or S.X ~= X or S.Y ~= Y then
		(E.UIRect :: UIRect).Position = UIVector.fromPoints(X + P.X * Scale, Y + P.Y * Scale)
	end
	S.Piece, S.X, S.Y = P, X, Y
end

local function Trim(Layer: { Slot }, Used: number)
	for I = Used + 1, #Layer do
		if Layer[I].Piece then
			Layer[I].Piece = nil
			Layer[I].Entity.UIHidden = true
		end
	end
end

-- Puts the letters on screen, unless some of them still have to be drawn; then the label stays hidden until they are.
local function Show(self: Label)
	local Word, Dark = self.Word or {}, self.Style.Shadow or 0
	local Inks, Shades = {} :: { Piece }, {} :: { Piece }
	for I, L in Word do
		if #L.Parts > 0 then
			local A = Ink(L, self.Tall)
			local B = if Dark > 0 then Shade(L) else A
			if not A or not B then
				if not Late[self] then
					Late[self] = true
					self.Root.UIHidden = true
				end
				return
			end
			Inks[I], Shades[I] = A, B
		end
	end
	if Late[self] then
		Late[self] = nil
		self.Root.UIHidden = false
	end
	local Em, Half, Side = EmOf(self.Tall), Type.Pixel / FINE, self.Style.Align
	local Used = 0
	local Run: { Glow } = {}
	for Number, Row in self.Rows do
		local Left = if Side == "Center" then -Row.Width * Em / 2 elseif Side == "Right" then -Row.Width * Em else 0
		local Y = math.round((Number - 1) * Em * LINE / Type.Pixel) * Type.Pixel
		for I = Row.First, Row.Last do
			if Inks[I] then
				local X = math.round((Left + self.Pens[I] * Em) / Half) * Half
				local Loud = if Word[I].Color then 1 else self.Style.Quiet or 1
				Used += 1
				Put(self, self.Ink, Used, Inks[I], X, Y, Type.Pixel, Loud)
				if Word[I].Hue then
					local New: Glow = { Image = self.Ink[Used].Entity, Hue = Word[I].Hue or 0 }
					table.insert(Run, New)
				end
				if Dark > 0 then
					Put(self, self.Shade, Used, Shades[I], X, Y, Em, Dark * Loud)
				end
			end
		end
	end
	Trim(self.Ink, Used)
	Trim(self.Shade, Used)
	if #Run > 0 then
		Runs[self] = Run
	else
		Runs[self] = nil
	end
end

-- A text with a tag, as the engine wants it.
local Signs = { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;", ["'"] = "&apos;" }
local function Coloured(Text: string): string
	Text = string.gsub(Text, "[&<>\"']", Signs)
	local function Paint(Word: string, C: Color): string
		return string.format('<font color="#%02x%02x%02x">%s</font>', C.R * 255 + 0.5, C.G * 255 + 0.5, C.B * 255 + 0.5, Word)
	end
	for _, T in Names.Tags do
		local Word = ""
		for I = 1, if T.Color then 0 else #T.Word do
			Word ..= Paint(string.sub(T.Word, I, I), Rainbow((I - 1) * APART))
		end
		Text = string.gsub(Text, T.Letter, " " .. (if T.Color then Paint(T.Word, T.Color) else Word))
	end
	return Text
end

-- Shows the text as a label of the engine, which knows how wide it is. Its fonts for other scripts may arrive later: see Update.
local function ShowPlain(self: Label, Limit: number, Shrink: (Long: number) -> number)
	local E = self.Plain
		or World.Spawn({
			Parent = self.Root,
			UIRect = {},
			UITextSource = {},
			UITextStyle = { FontFamily = "Merriweather", Italic = true, Color = Type.Bone, VAlign = "Top", OutlineColor = Color.Black, OutlineOpacity = 0.5, OutlineWidth = 1 },
		})
	self.Plain = E
	local Side = self.Style.Align or "Left"
	local Look, Box = E.UITextStyle :: UITextStyle, E.UIRect :: UIRect
	local Em, Loud, Tint = EmOf(self.Tall), self.Style.Quiet or 1, self.Style.Tint or Type.Bone
	Look.Size, Look.HAlign, Look.Color = Em * PLAIN, Side, Color.new(Tint.R * Loud, Tint.G * Loud, Tint.B * Loud);
	local Tagged = string.find(self.Text, Names.Tag) ~= nil
	E.UIRichText = Tagged;
	(E.UITextSource :: UITextSource).Text = if Tagged then Coloured(self.Text) else self.Text
	E.UITextWrapped = false
	Box.SizeModeX, Box.SizeModeY = "Fit", "Fit"
	local Wide = Box.ScreenSize.X
	if Wide == 0 then
		Wide = (utf8.len(self.Text) or #self.Text) * Em * GUESS -- hidden: nobody measures it
	end
	local Smaller = Shrink(Wide / Em)
	Wide *= Smaller / Em
	Em = Smaller
	Look.Size = Em * PLAIN
	self.Lines = 1
	if Wide > Limit then
		E.UITextWrapped = true
		Box.SizeModeX, Box.Size = "Fixed", UIVector.fromPoints(Limit, 0)
		self.Lines = math.max(math.round(Box.ScreenSize.Y / (Em * PLAIN * 1.25)), math.ceil(Wide / Limit))
	end
	self.Width = math.min(Wide, Limit)
	Box.AnchorPoint = Vector2.new(if Side == "Left" then 0 elseif Side == "Center" then 0.5 else 1, 0)
	Box.Position = UIVector.fromPoints(0, -Em)
	Foreign[self] = Box.ScreenSize.X
end

local function Draw(self: Label)
	local S = self.Style
	local Limit = S.Wrap or math.huge
	self.Tall = TallOf(S)
	local Em = EmOf(self.Tall)
	-- Takes smaller letters for a text of Long ems that is allowed to have them. Returns the new em.
	local function Shrink(Long: number): number
		if S.Small and Long * Em > Limit then
			local Fits = math.floor(Limit / Long * Glyphs.XHeight / Type.Pixel)
			self.Tall = math.clamp(Fits, math.ceil(self.Tall * S.Small), self.Tall)
			Em = EmOf(self.Tall)
		end
		return Em
	end
	self.Word = Spell(self.Text)
	if self.Word then
		if self.Plain then
			self.Plain:Destroy()
			self.Plain, Foreign[self] = nil, nil
		end
		self.Pens, self.Rows = Compose(self.Word, math.huge)
		local Long = self.Rows[1].Width
		if Long * Shrink(Long) > Limit then
			self.Pens, self.Rows = Compose(self.Word, Limit / Em)
		end
		self.Width = 0
		for _, Row in self.Rows do
			self.Width = math.max(self.Width, Row.Width * Em)
		end
		self.Lines = #self.Rows
	else
		self.Pens, self.Rows = {}, {}
		ShowPlain(self, Limit, Shrink)
	end
	self.Height = self.Lines * Em * LINE
	Show(self)
end

function Type.Label(Parent: Entity, S: Style): Label
	local self: Label = setmetatable({
		Root = World.Spawn({ Name = "Label", Parent = Parent, UIRect = {}, UIGroupOpacity = S.Opacity or 1 }),
		Text = "",
		Width = 0,
		Height = 0,
		Lines = 0,
		Style = S,
		Opacity = S.Opacity or 1,
		Tall = 0,
		Word = nil,
		Pens = {},
		Rows = {},
		Ink = {},
		Shade = {},
		Plain = nil,
	}, Label) :: any
	Live[self] = true
	return self
end

-- Changes the text.
function Label.Set(self: Label, Text: string)
	local _, Bad = utf8.len(Text)
	if Bad then
		Text = string.sub(Text, 1, Bad - 1) -- cut to length somewhere, in the middle of a letter
	end
	if Text ~= self.Text then
		self.Text = Text
		Draw(self)
	end
end

-- How wide a text would be in this label, on one line. A guess if the engine has to draw it.
function Label.Measure(self: Label, Text: string): number
	local Word, Wide = Spell(Text), 0
	if Word then
		local _, Rows = Compose(Word, math.huge)
		Wide = Rows[1].Width
	elseif utf8.len(Text) then
		for _, Code in utf8.codes(Text) do
			Wide += if Code >= 0x2600 then 1.2 else GUESS -- an emoji is wider than any letter
		end
	end
	return Wide * EmOf(TallOf(self.Style))
end

-- A name, or as much of it as there is room for. The tag behind it always stays.
function Label.Short(self: Label, Name: string, Most: number): string
	local Bare = string.gsub(Name, Names.Tag, "")
	local Letters, Wide = utf8.len(Bare) or 0, self:Measure(Bare)
	local Cut = if Wide > Most * Type.Unit then utf8.offset(Bare, math.floor(Letters * Most * Type.Unit / Wide)) else nil
	return (if Cut then string.sub(Bare, 1, Cut - 1) .. "…" else Bare) .. (string.match(Name, Names.Tag) or "")
end

-- Makes the letters as large as those of another label, which may have had to shrink.
function Label.Match(self: Label, Other: Label)
	local Size = Other.Tall * Type.Pixel / Glyphs.XHeight / Type.Unit
	if Size ~= self.Style.Size then
		self.Style.Size = Size
		Draw(self)
	end
end

-- Changes the longest line, in interface points.
function Label.SetSize(self: Label, Size: number)
	if Size ~= self.Style.Size then
		self.Style.Size = Size
		Draw(self)
	end
end

function Label.SetWrap(self: Label, Wrap: number)
	if Wrap ~= self.Style.Wrap then
		self.Style.Wrap = Wrap
		Draw(self)
	end
end

-- Another colour for all but the tags. Nil: that of all lettering.
function Label.SetTint(self: Label, Tint: Color?)
	if Tint ~= self.Style.Tint then
		self.Style.Tint = Tint
		for _, S in self.Ink do
			if S.Piece then
				(S.Entity.UIImage :: UIImage).Color = Tone(self, S.Piece)
			end
		end
		if self.Plain then
			(self.Plain.UITextStyle :: UITextStyle).Color = Tint or Type.Bone
		end
	end
end

-- Moves the start, middle or end of the first baseline (as Align says) to a point of the parent, on whole pixels.
function Label.Place(self: Label, X: number, Y: number)
	Type.Frame(self.Root, X, Y)
end

function Label.SetOpacity(self: Label, Opacity: number)
	if math.abs(Opacity - self.Opacity) > 0.004 or (Opacity ~= self.Opacity and (Opacity <= 0 or Opacity >= 1)) then
		self.Opacity = Opacity
		self.Root.UIGroupOpacity = Opacity
	end
end

-- Where the pen stands after the first N letters of a text on one line, in interface points from its start.
function Label.After(self: Label, N: number): number
	local Word = self.Word
	if not Word or N < 1 then
		return 0
	end
	N = math.min(N, #Word)
	return if N == 0 then 0 else (self.Pens[N] + Word[N].Advance) * EmOf(self.Tall)
end

function Label.Destroy(self: Label)
	Live[self], Late[self], Foreign[self], Runs[self] = nil, nil, nil, nil
	self.Root:Destroy()
end

-- Every frame: finishes texts that wait for letters, moves the rainbow, and sets every text again when the window or the player's UI scale changed.
local Size, Scale = Vector2.Zero, 0
local Again = 0 -- not before this moment
function Type.Update()
	Spare = SPARE
	local View, Ui, Now = World.Viewport.Size, Settings.UiScale, os.clock()
	if #Pages > PAGES then
		for _, Image in Pages do
			Image:Destroy()
		end
		table.clear(Pages)
		table.clear(Faces)
		table.clear(Shades)
		PageX, PageY, Shelf = PAGE, PAGE, 0
		Type.Cleared:Fire()
		for L in Live do
			Trim(L.Ink, 0)
			Trim(L.Shade, 0)
			Draw(L)
		end
	end
	if (View ~= Size or Ui ~= Scale) and Now >= Again then
		Size, Scale, Again = View, Ui, Now + SETTLE
		-- The interface measures in points, and a point is UiScale pixels. Text keeps its share of the picture on every screen, but
		-- never gets smaller than a phone can show, and still follows the scale the player asked for.
		Type.Pixel = 1 / Ui
		Type.Unit = math.clamp(View.Y * Ui / 1080, 0.78, 3)
		for L in Live do
			Draw(L)
		end
		Type.Resized:Fire()
	end
	local Moved = false
	for L, Wide in Foreign do
		if ((L.Plain :: Entity).UIRect :: UIRect).ScreenSize.X ~= Wide then
			Draw(L)
			Moved = true
		end
	end
	if Moved then
		Type.Resized:Fire()
	end
	for L in Late do
		Show(L)
	end
	for _, Run in Runs do
		for _, R in Run do
			(R.Image.UIImage :: UIImage).Color = Rainbow(R.Hue - Now * FLOW)
		end
	end
end

Load()
LoadTags()
Type.Update()

return Type
