--!strict
-- What somebody writes also stands over their head for a moment, so that everybody sees who said it. It has no name in it, and a long one
-- ends with dots: all of it is in client/Talk.
-- There are none on a screen that the night has blackened, and what was written in the dark does not turn up when the light returns.
local Hud = require("@scripts/client/Hud.client")
local Names = require("@scripts/shared/Names")
local Type = require("@scripts/client/Type.client")

type Bubble = {
	Body: Entity,
	Head: Entity,
	At: Vector3, -- where the head was in the last frame
	Board: Entity, -- hangs on the head
	Plate: Entity, -- moves on the board
	Text: Type.Label,
	Rows: number, -- as many lines as there is room for
	Wide: number, -- of the plate, in interface points
	Tall: number,
	Left: number, -- seconds until it goes
	Show: number, -- how visible it is
	Aside: number, -- how far it stands from its usual place right over the head
	Lift: number,
}

local SIZE = 17 -- the same as in client/Talk: those letters are drawn already
local WIDE, ROWS = 180, 3 -- the longest line, and how many there are at most
local CALM = 0.92
local PADX, PADY, ROUND = 9, 4, 7 -- from the plate's edges to the words, and its corners
local OVER, GAP = 0.7, 8 -- from the middle of a head to its top in units, and from there to the plate
local STEP, FAR = 26, 110 -- how far it goes aside for a neighbour, and how far up or down: further, and its words would seem to be another's
local MARGIN = 8 -- to the edge of the screen
local LEAST, MOST, SPEED = 3, 8, 12 -- seconds it stays, and letters somebody reads in one

local Bubbles = {
	List = {} :: { Bubble }, -- oldest first: these keep their places, and newer ones look for room around them
}
local List = Bubbles.List
local Spare: { Bubble } = {} -- hidden, for the next ones who speak

-- The canvas is as large as the plate. An anchor outside of it moves it away from the head.
local function Arrange(B: Bubble)
	local Canvas = B.Board.UIBillboard :: UIBillboard
	Canvas.Width, Canvas.Height = B.Wide, B.Tall
	Canvas.AnchorX, Canvas.AnchorY = 0.5 - B.Aside / B.Wide, 1 + B.Lift / B.Tall
end

-- The first letters of a text and dots.
local function Cut(Text: string, Count: number): string
	return string.match(string.sub(Text, 1, utf8.offset(Text, Count + 1) :: number - 1), "^(.-)[ ,.]*$") :: string .. "…"
end

-- Sets the words in as few lines as they need, all of them about as long.
local function Write(B: Bubble, Text: string)
	local L, Rows, Most = B.Text, B.Rows, WIDE * Type.Unit
	L:SetWrap(Most)
	local Fits = Rows * Most / L:Measure(Text)
	local Count = math.floor((utf8.len(Text) or 0) * math.min(Fits, 1))
	L:Set(if Fits < 1 then Cut(Text, Count) else Text)
	while L.Lines > Rows do
		local Row = L.Rows[Rows] -- none in a text that the engine has to draw
		Count = math.min(Count - 1, if Row then Row.Last else Count * Rows // L.Lines)
		L:Set(Cut(Text, Count))
	end
	local Lines, Wide = L.Lines, L:Measure(L.Text) / L.Lines
	repeat
		Wide = math.min(Wide * 1.1, Most)
		L:SetWrap(Wide)
	until L.Lines <= Lines
	B.Wide, B.Tall = L.Width + 2 * PADX * Type.Unit, L.Height + 2 * PADY * Type.Unit
	B.Plate.UICorner = ROUND * Type.Unit
	L:Place(B.Wide / 2, PADY * Type.Unit + L.Height / L.Lines * 0.69)
	Arrange(B)
end

local function Drop(B: Bubble)
	table.remove(List, table.find(List, B) :: number)
	table.insert(Spare, B)
	B.Plate.UIHidden = true
end

local function Make(): Bubble
	local Board = World.Spawn({
		Name = "Bubble",
		UIBillboard = { UnitsOffset = Vector3.new(0, OVER, 0), AlwaysOnTop = true },
	})
	local Plate = World.Spawn({
		Parent = Board,
		UIRect = { Size = UIVector.fromScale(1, 1) },
		UIPanel = { Color = Color.Black, Opacity = 0.55 },
		UIClips = true, -- the engine's own letters may be taller than ours
		UIGroupOpacity = 0,
	})
	return {
		Body = Board,
		Head = Board,
		At = Vector3.Zero,
		Board = Board,
		Plate = Plate,
		Text = Type.Label(Plate, { Size = SIZE, Align = "Center" }),
		Rows = 0,
		Wide = 0,
		Tall = 0,
		Left = 0,
		Show = 0,
		Aside = 0,
		Lift = 0,
	}
end

-- A message on one line. Only dots for the scripts the engine has no letters for: it would draw a row of question marks.
local function Clean(Text: string): string
	local _, Bad = utf8.len(Text)
	if Bad then
		Text = string.sub(Text, 1, Bad - 1) .. "…" -- cut to length somewhere, in the middle of a letter
	end
	local Missing = 0
	for _, Code in utf8.codes(Text) do
		if (Code >= 0x300 and Code < 0x370) or (Code >= 0x530 and Code < 0x1E00) or (Code >= 0x2E80 and Code < 0x1F000 and Code ~= 0xFE0F) then
			Missing += 1
		end
	end
	Text = string.gsub(Text, Names.Tag, "") -- nobody writes a tag over their own head
	return if Missing > 2 then "…" else string.match(string.gsub(Text, "[%s%c]+", " "), "^ ?(.-) ?$") :: string
end

local function Hear(Player: Entity, Text: string)
	local Body = if Player:IsAlive() and Player ~= Players.Local then Player.Avatar else nil
	local Head = Body and Body:Find("Head")
	Text = Clean(Text)
	if not Body or not Head or Text == "" then
		return
	end
	for _, B in List do
		if B.Body == Body then
			Drop(B)
			break
		end
	end
	local B = table.remove(Spare) or Make()
	table.insert(List, B)
	B.Body, B.Head, B.At, B.Show, B.Rows = Body, Head, Head.Position :: Vector3, 0, ROWS
	B.Left = math.clamp(1 + (utf8.len(Text) or 0) / SPEED, LEAST, MOST);
	(B.Board.UIBillboard :: UIBillboard).Target = Head
	Write(B, Text)
end

-- Finds a free place for the plate of somebody whose head is at X and Y on the screen, seen from its middle: right over the head or a
-- step aside, else higher, else lower, in front of the head. Returns its middle and its lower edge, or nil when there is no room nearby.
local function Place(B: Bubble, X: number, Y: number, Half: Vector2): (number?, number)
	local Unit = Type.Unit
	local Top, Bottom = MARGIN * Unit + B.Tall - Half.Y, Half.Y - MARGIN * Unit
	local Edge = math.max(Half.X - MARGIN * Unit - B.Wide / 2, 0)
	local Gap, Now = 4 * Unit, if B.Show > 0 then Y - B.Lift else math.huge
	local At, Foot = math.clamp(X, -Edge, Edge), math.max(Y - GAP * Unit, Top) -- where it would like to stand
	for Way = -1, 1, 2 do
		local Low = Foot
		while Low >= Top and Low <= Bottom and math.abs(Low - Foot) < FAR * Unit do
			-- Where it stands already it may touch a neighbour, or it would jump with every breath of theirs.
			local Slack = if math.abs(Low - Now) < Gap then Gap else 0
			local Left, Right, Next = math.max(At - STEP * Unit, -Edge), math.min(At + STEP * Unit, Edge), Way * math.huge
			for _, T in Hud.Boxes do
				if Low - B.Tall + Slack < T.Y and T.Y - T.Tall + Slack < Low then
					local Off = (B.Wide + T.Wide) / 2 + Gap
					if T.X < At then
						Left = math.max(Left, T.X + Off)
					else
						Right = math.min(Right, T.X - Off)
					end
					Next = if Way < 0 then math.max(Next, T.Y - T.Tall - Gap) else math.min(Next, T.Y + B.Tall + Gap)
				end
			end
			if Left <= Right + Slack then
				return math.max(Left, math.min(At, Right)), Low
			end
			Low = Next
		end
	end
	return nil, 0
end

function Bubbles.Update(Dt: number)
	local Camera = World.Viewport.Camera
	local Eye, Turn, Lens = Camera and Camera.Position, Camera and Camera.Rotation, Camera and Camera.CameraLens
	for I = #List, 1, -1 do
		local B = List[I]
		local At = if B.Head:IsAlive() then B.Head.Position else nil
		B.Left -= Dt
		-- Whoever dies or gets a chair is put somewhere else from one frame to the next. Their words do not come along.
		if Hud.Blind or not At or (At - B.At).Magnitude > 5 or (B.Left <= 0 and B.Show <= 0) then
			Drop(B)
		else
			B.At = At
		end
	end
	if #List == 0 or not Eye or not Turn or not Lens then
		return
	end
	local Right, Up, Ahead = Turn.Right, Turn.Up, Turn.Forward
	local Half = World.Viewport.Size / 2
	local Zoom = Half.Y / math.tan(Lens.FovY / 2)
	for _, B in List do
		local To = B.At + Up * OVER - Eye
		local Deep = To:Dot(Ahead)
		local X, Y = To:Dot(Right) / Deep * Zoom, -To:Dot(Up) / Deep * Zoom
		local Middle: number?, Low = nil, 0
		if B.Body.Visible and Deep > 1 and math.abs(X) < Half.X and math.abs(Y) < Half.Y then
			Middle, Low = Place(B, X, Y, Half)
			if not Middle and B.Show == 0 and B.Text.Lines > 1 then
				B.Rows = B.Text.Lines - 1 -- shorter, there may be room for that in the next frame
				Write(B, B.Text.Text)
			end
		end
		if Middle then
			table.insert(Hud.Boxes, { X = Middle, Y = Low, Wide = B.Wide, Tall = B.Tall })
			local Aside, Lift = Middle - X, Y - Low
			if B.Show == 0 then
				B.Aside, B.Lift = Aside, Lift
				Arrange(B)
			elseif math.abs(Aside - B.Aside) > 0.5 or math.abs(Lift - B.Lift) > 0.5 then
				local Part = math.min(Dt * 14, 1)
				B.Aside, B.Lift = B.Aside + (Aside - B.Aside) * Part, B.Lift + (Lift - B.Lift) * Part
				Arrange(B)
			end
		end
		local Goal = if Middle and B.Left > 0 then 1 else 0
		if B.Show ~= Goal then
			B.Show = math.clamp(B.Show + (if Goal > 0 then Dt / 0.15 elseif Middle then -Dt / 0.6 else -Dt / 0.12), 0, 1)
			B.Plate.UIGroupOpacity = B.Show * CALM
			B.Plate.UIHidden = B.Show <= 0
		end
	end
end

function Bubbles.Start()
	Chat.MessageSent:Connect(Hear)
	Type.Resized:Connect(function()
		for _, B in List do
			Write(B, B.Text.Text)
		end
	end)
end

return Bubbles
