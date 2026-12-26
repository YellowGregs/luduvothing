--!strict
--!native
-- The boards in the gallery: the most coins, wins and kills of all time. Each list is painted into one picture, which its four boards
-- share: an element for every letter would be more than a thousand of them.
local Config = require("@scripts/shared/Config")
local Msg = require("@scripts/shared/Net")
local Names = require("@scripts/shared/Names")
local Type = require("@scripts/client/Type.client")
local View = require("@scripts/client/View.client")

type Rows = { Name: { string }, N: { number } } -- the best first
type Board = { Title: string, Image: DynamicImage, Rows: Rows, Fresh: { [number]: boolean } } -- Fresh: what has to be painted, 0 is the title
type Text = { Text: string, Em: number, X: number, Side: number } -- begins at X with Side 0, has its middle there with 0.5, ends there with 1

-- In pixels of the picture, which has the shape of the boards in map/build_map.py.
local WIDE, TALL = 720, 798
local HEAD, ROW = 138, 64 -- height of the title and of a row
local ROWS = 10
local EM = 50
local LEFT, RIGHT = 110, 684 -- where the names begin and the numbers end
local GOLD = { 238, 200, 130 }
local Titles: { [string]: string } = { Coins = "Most coins", Wins = "Most wins", Kills = "Most kills" }
local Ways: { [string]: Vector3 } = { N = Vector3.new(0, 0, -1), W = Vector3.new(-1, 0, 0), S = Vector3.new(0, 0, 1), E = Vector3.new(1, 0, 0) } -- out of the room

local Boards = {}
local Lists: { [string]: Board } = {}
local Outer: { [string]: Entity } = {} -- by side: the board on the outer wall, with its frame and its lamp

-- Paints one row of the picture anew. The texts stand on a line that is Base below its top.
local function Paint(Image: DynamicImage, Top: number, Tall: number, Base: number, Texts: { Text })
	local Pixels = buffer.fromstring(string.rep(string.char(GOLD[1], GOLD[2], GOLD[3], 0), WIDE * Tall))
	for _, T in Texts do
		local Left = math.round(T.X - T.Side * Type.Wide(T.Text) * T.Em)
		for _, L in Type.Trace(T.Text, T.Em) do
			local Own = L.Color
			local Paint = if Own then { Own.R * 255, Own.G * 255, Own.B * 255 } else GOLD
			for Y = math.max(0, -Base - L.Y), math.min(L.Tall, Tall - Base - L.Y) - 1 do
				local At = ((Base + L.Y + Y) * WIDE + Left + L.X) * 4
				for I = Y * L.Wide + 1, (Y + 1) * L.Wide do
					local Ink, Under = L.Grid[I] * 255 // 1, buffer.readu8(Pixels, At + 3)
					-- Letters lean over each other, and the faint edge of one must not cut into the next.
					if Ink > Under then
						-- They are carved: the lamp is above, so it is their lower edges that shine.
						local Light = 0.86 + 0.4 * (L.Grid[I - L.Wide] - L.Grid[I + L.Wide])
						for C = 1, 3 do
							buffer.writeu8(Pixels, At + C - 1, math.min(Paint[C] * Light, 255))
						end
						buffer.writeu8(Pixels, At + 3, Ink)
					elseif Own and Under == 0 then
						-- Around a letter in its own colour even what cannot be seen has that colour, or the letter would get a golden edge.
						for C = 1, 3 do
							buffer.writeu8(Pixels, At + C - 1, Paint[C])
						end
					end
					At += 4
				end
			end
		end
	end
	Image:WritePixels(Pixels, { Position = Vector2.new(0, Top), Size = Vector2.new(WIDE, Tall) })
end

local function Title(B: Board)
	Paint(B.Image, 0, HEAD, 90, { { Text = B.Title, Em = 84, X = WIDE / 2, Side = 0.5 } })
	B.Image:FillRect(Vector2.new(WIDE / 2 - 90, 118), Vector2.new(180, 3), Color.fromRGB(GOLD[1], GOLD[2], GOLD[3]))
end

local function Line(B: Board, Place: number)
	local Full, N = B.Rows.Name[Place], B.Rows.N[Place]
	local Texts: { Text } = {}
	if Full then
		local Number, More = `{N}`, 1
		while More > 0 do
			Number, More = string.gsub(Number, "^(%d+)(%d%d%d)", "%1,%2")
		end
		local Name, Tag, Small = string.gsub(Full, Names.Tag, ""), string.match(Full, Names.Tag) or "", EM * 0.75
		-- A long name gets smaller letters, and then fewer of them.
		local Room = RIGHT - LEFT - 40 - Type.Wide(Number) * EM - Type.Wide(Tag) * Small
		local Short, Em = Name, math.clamp(Room / Type.Wide(Name), EM * 0.7, EM)
		while Type.Wide(Short) * Em > Room do
			Name = string.sub(Name, 1, utf8.offset(Name, -1) :: number - 1)
			Short = Name .. "…"
		end
		Texts = {
			{ Text = `{Place}`, Em = EM, X = LEFT - 26, Side = 1 },
			{ Text = Short, Em = Em, X = LEFT, Side = 0 },
			{ Text = Tag, Em = Small, X = LEFT + Type.Wide(Short) * Em, Side = 0 },
			{ Text = Number, Em = EM, X = RIGHT, Side = 1 },
		}
	end
	Paint(B.Image, HEAD + (Place - 1) * ROW, ROW, 52, Texts)
end

local function Take(B: Board, New: Rows)
	for I = 1, ROWS do
		if New.Name[I] ~= B.Rows.Name[I] or New.N[I] ~= B.Rows.N[I] then
			B.Fresh[I] = true
		end
	end
	B.Rows = New
end

-- Puts the picture of a list on its board on one side, as soon as that has arrived. The kills hang on the outer wall and look the other way.
local function Hang(Name: string, Side: string, Asset: string?)
	local Out = Name == "Kills"
	local Path = `Map/Gallery/{Name}{Side}` .. (if Out then "/Board" else "")
	while not World.Find(Path) do
		task.wait(0.2)
	end
	if Out then
		Outer[Side] = World.Find(`Map/Gallery/{Name}{Side}`) :: Entity
	end
	local Canvas = World.Spawn({
		Parent = World.Find(Path),
		-- Some of the light is its own, or nobody could read the last rows. With this MaxDistance it never takes the pointer from somebody
		-- who looks around.
		UISurface = { CanvasSizeX = WIDE, CanvasSizeY = TALL, PixelsPerUnit = 0, Face = if Out then "Back" else "Front", LightInfluence = 200, MaxDistance = 0.01 },
	})
	World.Spawn({ Parent = Canvas, UIRect = { Size = UIVector.fromScale(1, 1) }, UIImage = { Asset = Asset } })
end

-- Across the room, through both panes, a board on the outer wall would shine in the dark behind the table. So everybody sees only the one in the
-- corridor they are in.
local function Hide()
	local Camera = World.Viewport.Camera
	local At = Camera and Camera.Position
	for Side, Board in Outer do
		local Here = At ~= nil and At:Dot(Ways[Side]) > Config.Room.Half
		if Board.Visible ~= Here then
			Board.Visible = Here
		end
	end
end

-- One row a frame, and none at all for somebody at the table, who cannot see the boards.
function Boards.Update()
	if View.Inside then
		return
	end
	Hide()
	for _, B in Lists do
		for Place in B.Fresh do
			B.Fresh[Place] = nil
			if Place == 0 then
				Title(B)
			else
				Line(B, Place)
			end
			return
		end
	end
end

function Boards.Start()
	for Name, Words in Titles do
		local Made, Image = pcall(DynamicImage.new, Vector2.new(WIDE, TALL))
		if not Made then
			return -- a test run without graphics
		end
		Lists[Name] = { Title = Words, Image = Image, Rows = { Name = {}, N = {} }, Fresh = { [0] = true } }
		for Side in Ways do
			task.spawn(Hang, Name, Side, Image.Asset)
		end
	end
	Net.On(Msg.Top, function(Data)
		Take(Lists[Data.List :: string], { Name = Data.Name, N = Data.N })
	end)
end

return Boards
