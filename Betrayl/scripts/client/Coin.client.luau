--!strict
--!native
-- The coin: old, thick, dark gold; the star of the table on one side, the man in the hat on the other. There is no file for it. Like our
-- letters it is worked out here, point by point, at exactly the size it has on this screen, and lies on the same atlas page.
local Type = require("@scripts/client/Type.client")

export type Look = "Star" | "Man" | "Heap" | "Pile" | "Hill" | "Hoard" -- the last four from few coins to many
-- One coin of a picture: where its middle is (radii, y up), which side it shows, and how it is turned, in degrees.
type Piece = { X: number, Y: number, Man: boolean, Turn: number, Tilt: number }
-- The same with everything worked out that is the same for all its points: the eye's right, up and back, and the light, as the coin sees them.
type Posed = { X: number, Y: number, Man: boolean, A: Vector3, B: Vector3, Eye: Vector3, Lamp: Vector3, Gleam: Vector3 }
type Scene = { Pieces: { Posed }, MinX: number, MinY: number, MaxX: number, MaxY: number }
-- A look at one size. Bits is nil until it is drawn, Asset and At say where on the atlas it is then.
type Picture = { Bits: buffer?, Asset: string, At: Vector2, Wide: number, Tall: number }

local FINE = 3 -- points per pixel, across and down
local THICK = 0.15 -- half of it, in radii
local EDGE = 0.8 -- where the raised rim begins
local SLICE = 0.003 -- seconds of drawing in one frame
local LAMP = Vector3.new(-0.52, 0.66, 0.62).Unit
local GLEAM = (LAMP + Vector3.new(0, 0, 1)).Unit
local Dark, Gold, Bright = Vector3.new(0.13, 0.08, 0.028), Vector3.new(0.66, 0.47, 0.185), Vector3.new(1, 0.9, 0.62)

-- Many coins: rings of them, each narrower and higher than the one under it, as { how many, how far from the middle, how high }. Every coin lies a
-- little askew, always in the same way, and in front leans the one that leans on the small heap too.
local function Mound(Rings: { { number } }): { Piece }
	local Out: { Piece }, Before = {}, {} :: { [Piece]: number }
	for Level, Ring in Rings do
		for I = 1, Ring[1] do
			local function Any(N: number): number -- between -1 and 1
				return math.sin(Level * 12.9 + I * 78.2 + N * 37.7 + 3.3) * 43758.5 % 2 - 1
			end
			local Way = (I + Level * 0.37 + Any(1) * 0.12) / Ring[1] * 2 * math.pi
			local Far, Lean = Ring[2] * (1 + Any(2) * 0.08), if Ring[2] > 0 then 10 else 4
			local New = {
				X = math.sin(Way) * Far,
				Y = 0.88 * Ring[3] - 0.47 * math.cos(Way) * Far, -- seen from above, as steeply as a coin that lies flat
				Man = Any(3) > 0,
				Turn = math.sin(Way) * Lean * 1.5 + Any(4) * 9,
				Tilt = math.cos(Way) * Lean + Any(5) * 5 - 62,
			}
			Before[New] = 0.88 * math.cos(Way) * Far + 0.47 * Ring[3]
			table.insert(Out, New)
		end
	end
	table.sort(Out, function(A, B)
		return Before[A] > Before[B]
	end)
	table.insert(Out, 1, { X = 2.15, Y = -1.05, Man = true, Turn = -30, Tilt = -30 })
	return Out
end

-- The nearest ones first.
local Looks: { [Look]: { Piece } } = {
	Star = { { X = 0, Y = 0, Man = false, Turn = 22, Tilt = -20 } },
	Man = { { X = 0, Y = 0, Man = true, Turn = 22, Tilt = -20 } },
	Heap = {
		{ X = 1.72, Y = -0.4, Man = true, Turn = -30, Tilt = -30 },
		{ X = -1.96, Y = -0.2, Man = false, Turn = -30, Tilt = -63 },
		{ X = 0.04, Y = 1.16, Man = true, Turn = 4, Tilt = -64 },
		{ X = 0.72, Y = 0.6, Man = false, Turn = 16, Tilt = -61 },
		{ X = -0.68, Y = 0.66, Man = true, Turn = -8, Tilt = -63 },
		{ X = 0, Y = 0.04, Man = false, Turn = 30, Tilt = -62 },
		{ X = 1.24, Y = 0.12, Man = true, Turn = -18, Tilt = -62 },
		{ X = -1.24, Y = 0.2, Man = false, Turn = 10, Tilt = -62 },
	},
	Pile = Mound({ { 11, 2.25, 0 }, { 8, 1.5, 0.6 }, { 4, 0.75, 1.2 }, { 1, 0, 1.7 } }),
	Hill = Mound({ { 11, 2.3, 0 }, { 9, 1.75, 0.65 }, { 7, 1.2, 1.3 }, { 4, 0.65, 1.95 }, { 1, 0, 2.45 } }),
	Hoard = Mound({ { 11, 2.35, 0 }, { 10, 1.95, 0.65 }, { 9, 1.55, 1.3 }, { 7, 1.1, 1.95 }, { 4, 0.6, 2.6 }, { 1, 0, 3.15 } }),
}

local Coin = {}

local function Step(A: number, B: number, X: number): number
	local T = math.clamp((X - A) / (B - A), 0, 1)
	return T * T * (3 - 2 * T)
end

-- The relief ----------------------------------------------------------------------------------

-- How far inside the star a point of the coin's face lies; below 0 it is outside. Four long points, four short ones.
local function Star(X: number, Y: number): number
	local R, Point = math.sqrt(X * X + Y * Y), math.atan2(Y, X) / (math.pi / 4)
	local Near = math.round(Point)
	local Off = math.abs(Point - Near) * math.pi / 4
	local Tip = if Near % 2 == 0 then 0.8 else 0.5
	return (Tip - R * math.cos(Off)) / (Tip - 0.277) * 0.115 - R * math.sin(Off)
end

-- The same for the man, and for his eyes.
local function Man(X: number, Y: number): (number, number)
	Y += 0.06
	local Side = math.abs(X - 0.06 * Y) -- he leans a little
	local Crown = math.min(0.228 + 0.16 * Y - Side, Y - 0.16, 0.7 - 0.1 * X - Y)
	local Brim = math.min(0.58 - Side, 0.052 - math.abs(Y - 0.17 - 0.22 * Side * Side))
	local Head = math.min(0.2 + 0.1 * math.min(Y, 0) - Side, 0.2 - Y, Y + 0.34)
	local Coat = math.min(-0.24 - 0.42 * math.max(math.abs(X) - 0.16, 0) ^ 1.3 - Y, 0.7 - math.abs(X))
	local Eyes = math.min(0.03 - math.abs(Y - 0.015 - 0.28 * (Side - 0.1)), 0.065 - math.abs(Side - 0.105))
	return math.max(Crown, Brim, Head, Coat), Eyes
end

-- How far a point of the face stands out: the rim, which was hit here and there, the figure, and two cuts from people who wanted to know
-- whether it is gold all through.
local function Height(X: number, Y: number, IsMan: boolean): number
	local R = math.sqrt(X * X + Y * Y)
	local H = 0
	if R > EDGE then
		local Hit = Step(0.05, 0.45, math.noise(X / R * 2.2, Y / R * 2.2, 5.3))
		H = 0.1 * Step(EDGE, 0.86, R) * (1 - 0.6 * Step(0.94, 1, R)) * (1 - 0.4 * Hit)
	elseif IsMan then
		local In, Eyes = Man(X, Y)
		H = 0.07 * Step(0, 0.05, In) - 0.06 * Step(0, 0.02, Eyes)
	elseif R < 0.18 then
		H = if R < 0.135 then 0.11 else 0.03
	else
		H = math.max(Star(X, Y), 0) * 0.75
	end
	local One, Two = math.abs(0.8 * X + 0.6 * Y - 0.47), math.abs(0.28 * X - 0.96 * Y + 0.3)
	return H - 0.035 * math.max(1 - One / 0.012, 0) - 0.035 * math.max(1 - Two / 0.01, 0) * Step(0.25, -0.4, X)
end

-- How bright a point of the face is, from 0 to 1. Soft is the width of a pixel.
local function Face(X: number, Y: number, P: Posed, Soft: number): number
	local H, E = Height(X, Y, P.Man), math.max(Soft, 0.02)
	local Normal = Vector3.new((H - Height(X + E, Y, P.Man)) / E * 1.6, (H - Height(X, Y + E, P.Man)) / E * 1.6, 1).Unit
	local R, Tone = math.sqrt(X * X + Y * Y), 0
	if P.Man then
		local In, Eyes = Man(X, Y)
		Tone = 0.98 - 0.66 * Step(-Soft / 2, Soft / 2, In) * (1 - Step(-Soft / 3, Soft / 3, Eyes))
	else
		Tone = if R < 0.15 then 1.16 else 0.5 + 0.66 * Step(-1.2 * Soft, 0, Star(X, Y)) -- half a pixel stout, or small coins lose the thin points
	end
	Tone += (1.08 - Tone) * Step(EDGE - 0.02, EDGE + 0.04, R)
	Tone *= 1 + 0.3 * math.noise(X * 3.1, Y * 3.1, 1.7) + 0.16 * math.noise(X * 8, Y * 8, 4.1)
	local Shine = math.max(P.Gleam:Dot(Normal), 0) ^ 26 * (0.5 + 5 * math.clamp(H, 0, 0.1))
	return Tone * (0.16 + 0.56 * math.max(P.Lamp:Dot(Normal), 0)) + 0.4 * Shine * math.min(Tone, 1.1)
end

-- Drawing -------------------------------------------------------------------------------------

-- What somebody sees of a coin along the line of sight U, V radii from its middle: how bright it is, or nil when the line misses it.
local function Sight(P: Posed, U: number, V: number, Soft: number): number?
	local From, Eye = P.A * U + P.B * V, P.Eye
	local At = From + Eye * ((THICK - From.Z) / Eye.Z)
	if At.X * At.X + At.Y * At.Y <= 1 then
		return Face(At.X, At.Y, P, Soft)
	end
	local A, B = Eye.X * Eye.X + Eye.Y * Eye.Y, From.X * Eye.X + From.Y * Eye.Y
	local D = B * B - A * (From.X * From.X + From.Y * From.Y - 1)
	if D < 0 then
		return nil
	end
	At = From + Eye * ((math.sqrt(D) - B) / A)
	if math.abs(At.Z) > THICK then
		return nil
	end
	local Groove = math.sin(math.atan2(At.Y, At.X) * 44) * 0.45 -- the milled edge
	local Normal = Vector3.new(At.X - At.Y * Groove, At.Y + At.X * Groove, 0).Unit
	return 0.12 + 0.41 * math.max(P.Lamp:Dot(Normal), 0) + 0.22 * math.max(P.Gleam:Dot(Normal), 0) ^ 26
end

-- How far a coin reaches from its middle in a direction, if its face looks N of the way there.
local function Reach(N: number): number
	return math.sqrt(1 - N * N) + THICK * math.abs(N)
end

local Scenes: { [Look]: Scene } = {}

-- A look with everything worked out that is the same at every size, and how far it reaches, in radii.
local function Pose(Name: Look): Scene
	if not Scenes[Name] then
		local S: Scene = { Pieces = {}, MinX = math.huge, MinY = math.huge, MaxX = -math.huge, MaxY = -math.huge }
		for I, P in Looks[Name] do
			local Turned = Rotation.fromEuler(Vector3.new(P.Tilt, P.Turn, 0))
			local Back, Out = Turned:Inverse(), Turned:Apply(Vector3.new(0, 0, 1))
			S.Pieces[I] = {
				X = P.X,
				Y = P.Y,
				Man = P.Man,
				A = Back:Apply(Vector3.new(1, 0, 0)),
				B = Back:Apply(Vector3.new(0, 1, 0)),
				Eye = Back:Apply(Vector3.new(0, 0, 1)),
				Lamp = Back:Apply(LAMP),
				Gleam = Back:Apply(GLEAM),
			}
			local Across, Up = Reach(Out.X), Reach(Out.Y)
			S.MinX = math.min(S.MinX, P.X - Across)
			S.MinY = math.min(S.MinY, P.Y - Up)
			S.MaxX = math.max(S.MaxX, P.X + Across)
			S.MaxY = math.max(S.MaxY, P.Y + Up)
		end
		Scenes[Name] = S
	end
	return Scenes[Name]
end

local Pictures: { [string]: Picture } = {}
local Jobs: { () -> () } = {}
local Busy = false

-- One picture after the other, a little in every frame.
local function Work()
	while Jobs[1] do
		task.wait()
		local Job = table.remove(Jobs, 1) :: () -> ()
		Job()
	end
	Busy = false
end

local DressAll: () -> ()

-- Orders a look with coins of so many pixels; everybody who shows it is dressed again when it is there.
local function Order(Key: string, Name: Look, Pixels: number): Picture
	local S, Radius = Pose(Name), Pixels / 2
	local Wide, Tall = math.ceil((S.MaxX - S.MinX) * Radius), math.ceil((S.MaxY - S.MinY) * Radius)
	local New: Picture = { Bits = nil, Asset = "0", At = Vector2.Zero, Wide = Wide, Tall = Tall }
	Pictures[Key] = New
	table.insert(Jobs, function()
		local Bits, Began = buffer.create(Wide * Tall * 4), os.clock()
		for Row = 0, Tall - 1 do
			for Col = 0, Wide - 1 do
				local Sum, Hits = Vector3.Zero, 0
				for N = 0, FINE * FINE - 1 do
					local X = S.MinX + (Col + (N % FINE + 0.5) / FINE) / Radius
					local Y = S.MaxY - (Row + (N // FINE + 0.5) / FINE) / Radius
					for _, P in S.Pieces do
						local U, V = X - P.X, Y - P.Y
						local Light = if U * U + V * V < 1.1 then Sight(P, U, V, 1.6 / Pixels) else nil
						if Light then
							Light = math.clamp(Light, 0, 1)
							Sum += if Light < 0.55 then Dark + (Gold - Dark) * (Light / 0.55) else Gold + (Bright - Gold) * ((Light - 0.55) / 0.45)
							Hits += 1
							break
						end
					end
				end
				if Hits > 0 then
					local C, At = Sum * (255 / Hits), (Row * Wide + Col) * 4
					buffer.writeu8(Bits, At, C.X // 1)
					buffer.writeu8(Bits, At + 1, C.Y // 1)
					buffer.writeu8(Bits, At + 2, C.Z // 1)
					buffer.writeu8(Bits, At + 3, Hits * 255 // (FINE * FINE))
				end
			end
			if os.clock() - Began > SLICE then
				task.wait()
				Began = os.clock()
			end
			if Pictures[Key] ~= New then
				return -- nobody needs it any more: the window has another size by now
			end
		end
		New.Bits = Bits
		New.Asset, New.At = Type.Picture(Bits, Wide, Tall)
		DressAll()
	end)
	if not Busy then
		Busy = true
		task.spawn(Work)
	end
	return New
end

-- On screen -----------------------------------------------------------------------------------

local LEAST = 8 -- pixels
local Sign = {}
Sign.__index = Sign

export type Sign = typeof(setmetatable(
	{} :: {
		Root: Entity,
		Look: Look,
		Size: number,
		Width: number, -- in interface points
		Height: number,
		Shown: Picture?, -- the last finished one
	},
	Sign
))

local Live: { [Sign]: true } = {}

local function KeyOf(self: Sign): (string, number)
	local Pixels = math.max(math.round(self.Size * Type.Unit / Type.Pixel), LEAST)
	return self.Look .. Pixels, Pixels
end

local function Dress(self: Sign)
	local Key, Pixels = KeyOf(self)
	local New, E = Pictures[Key] or Order(Key, self.Look, Pixels), self.Root
	if New.Bits then
		self.Shown = New
	end
	local P = self.Shown or New -- until the new one is drawn the old one stays, or coins flicker while somebody pulls at the window
	self.Width, self.Height = New.Wide * Type.Pixel, New.Tall * Type.Pixel;
	(E.UIRect :: UIRect).Size = UIVector.fromPoints(self.Width, self.Height)
	E.UIHidden = P.Bits == nil;
	(E.UIImage :: UIImage).Asset = P.Asset
	E.UIImageScale = { RectOffset = P.At, RectSize = Vector2.new(P.Wide, P.Tall) }
end

function DressAll()
	for S in Live do
		Dress(S)
	end
end

-- A coin, or a heap of them, for a label with letters of this Size; the coin is a little higher than the numbers.
function Coin.New(Parent: Entity, Name: Look, Size: number): Sign
	local self: Sign = setmetatable({
		Root = World.Spawn({ Name = "Coin", Parent = Parent, UIRect = {}, UIImage = {} }),
		Look = Name,
		Size = Size,
		Width = 0,
		Height = 0,
	}, Sign) :: any
	Live[self] = true
	Dress(self)
	return self
end

-- However little room there is, no coin is drawn smaller than this size.
function Coin.Least(): number
	return LEAST * Type.Pixel / Type.Unit
end

-- The largest size at which a look is not wider and not higher than there is room.
function Coin.Fit(Name: Look, Wide: number, Tall: number): number
	local S = Pose(Name)
	return 2 * math.min(Wide / (S.MaxX - S.MinX), Tall / (S.MaxY - S.MinY))
end

-- X is its left side and Y the baseline of the number beside it, as in Label.Place.
function Sign.Place(self: Sign, X: number, Y: number)
	Type.Frame(self.Root, X, Y - 0.33 * self.Size * Type.Unit - self.Height / 2)
end

function Sign.Destroy(self: Sign)
	Live[self] = nil
	self.Root:Destroy()
end

-- Another window or another UI scale: other pictures. Whoever placed a sign places it again, as with every label.
Type.Resized:Connect(function()
	local Old = Pictures
	Pictures = {}
	for S in Live do
		local Key = KeyOf(S)
		Pictures[Key] = Pictures[Key] or Old[Key]
	end
	DressAll()
end)

Type.Cleared:Connect(function()
	local Needed: { [Picture]: true } = {}
	for _, P in Pictures do
		Needed[P] = true
	end
	for S in Live do
		if S.Shown then
			Needed[S.Shown] = true
		end
	end
	for P in Needed do
		if P.Bits then
			P.Asset, P.At = Type.Picture(P.Bits, P.Wide, P.Tall)
		end
	end
	DressAll()
end)

return Coin
