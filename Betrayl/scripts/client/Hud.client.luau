--!strict
-- Everything on screen except chat and the bag: the status line, vote numerals, the cursor of the armed, the dark, and the list of wins, which
-- Tab turns into a list of everybody who is here.
local Choice = require("@scripts/client/Choice.client")
local Msg = require("@scripts/shared/Net")
local State = require("@scripts/client/State.client")
local Type = require("@scripts/client/Type.client")
local View = require("@scripts/client/View.client")

type Label = Type.Label
type Line = {
	Text: Label,
	Count: Label,
	Ends: number,
	Digits: number,
	Fade: number,
	Goal: number,
	Wide: number, -- text and number together
	Rows: number,
}
type Tally = {
	Body: Entity,
	Head: Entity,
	Board: Entity,
	Text: Label,
	Kick: number, -- 1 when the number just changed, runs down to 0
	Show: number, -- how visible it is
	Lift: number, -- how much higher than usual it stands
}

local LINE_AT, LINE_SIZE = 0.14, 23 -- how far down the status line is, and how large
local CALM = 0.92 -- opacity of the brightest texts: readable on near-black, without glowing like a sign
local COVER_IN, COVER_OUT = 0.25, 0.7 -- seconds until night is black, and until it is gone
local THIN = 0.15 -- a black cover through which one sees well enough
local TOP, MOST = 5, 16 -- names on the list of wins, and on the one of everybody
local LONGEST = 140 -- of a name on that list, before it is cut
local OPEN, TIGHT = 26, 17 -- the ring of the cursor, idle and with the button held
local BARE = 6 -- its dot, when that is all there is: with shift lock and nothing in the hand

local NOTED = 10 -- seconds that a notice stays

local Hud = {
	Blind = true, -- this screen is black, or still nearly so
	Boxes = {} :: { { X: number, Y: number, Wide: number, Tall: number } }, -- what has its place on the screen in this frame: see Free
}

local Cover: Entity
local Dark = 1 -- how black the night is
local Drawn = 1 -- opacity of the cover: the night, or the blink when people change places

local function Towards(From: number, To: number, Step: number): number
	return if From < To then math.min(From + Step, To) else math.max(From - Step, To)
end

-- Status line ---------------------------------------------------------------------------------

local Lines: { Line } = {}
local Front = 1 -- the one that shows the current text; the other fades out
local Edge = math.huge -- where the list of wins begins, if it is there and as high up as the line
local Foot = 0 -- and how far down it reaches

-- What the number says right now, "" when there is none.
local function Clock(L: Line): string
	local Left = if L.Ends > 0 then math.ceil(L.Ends - World.Clock.ServerTime) else 0
	return if Left > 0 then tostring(Left) else ""
end

-- The number has its own place after the text, as wide as it was at the start, so nothing moves while it counts.
local function Arrange(L: Line)
	local Screen = World.Viewport.Size
	local Middle, Y = Screen.X / 2, Screen.Y * LINE_AT
	local Gap = if L.Digits > 0 then 13 * Type.Unit else 0
	L.Count:Set(string.rep("0", L.Digits))
	L.Text:SetWrap(math.min(Screen.X * 0.92, 2 * (Edge - Middle)) - Gap - L.Digits * LINE_SIZE * 0.6 * Type.Unit)
	L.Count:Match(L.Text)
	local Room = L.Count.Width
	L.Wide, L.Rows = L.Text.Width + Gap + Room, L.Text.Lines
	if L.Rows == 1 then
		L.Text:Place(Middle - (Gap + Room) / 2, Y)
		L.Count:Place(Middle + (L.Text.Width + Gap - Room) / 2, Y)
	else
		L.Text:Place(Middle, Y)
		L.Count:Place(Middle - Room / 2, Y + L.Text.Height)
	end
	L.Count:Set(Clock(L))
end

local function OnLine()
	local L, Text = Lines[Front], State.Line.Text
	if Text ~= L.Text.Text then
		L.Goal = 0
		Front = 3 - Front
		L = Lines[Front]
		L.Text:Set(Text)
		L.Goal, L.Fade = 1, -0.5 -- the old text is nearly gone when this one starts to show
	end
	L.Ends = State.Line.Ends
	L.Digits = #Clock(L)
	Arrange(L)
end

local function UpdateLines(Dt: number)
	for _, L in Lines do
		if L.Fade ~= L.Goal then
			L.Fade = Towards(L.Fade, L.Goal, Dt / (if L.Goal > 0 then 0.2 else 0.12))
			local Opacity = math.clamp(L.Fade, 0, 1) * CALM
			L.Text:SetOpacity(Opacity)
			L.Count:SetOpacity(Opacity * 0.75)
		end
		if L.Goal > 0 then
			L.Count:Set(Clock(L))
		end
	end
end

-- Votes over the heads ------------------------------------------------------------------------

local OVER, GAP = 0.7, 13 -- from the middle of a head to its top in units, and from there to the numeral in points
local Tallies: { [number]: Tally } = {}
local Waiting = false -- a head has not arrived on this client yet
local Boxes = Hud.Boxes -- the places on screen that are taken in this frame: X is the middle, Y the lower edge, 0 the middle of the screen

-- Only while a vote runs: in the dark a number would show where somebody is.
local function Counting(): boolean
	return State.Room.Phase == "Vote"
end

-- A billboard has a canvas of its own; the numeral stands on its lower edge.
local function ArrangeTally(T: Tally)
	local Canvas = T.Board.UIBillboard :: UIBillboard
	Canvas.Width, Canvas.Height = 120 * Type.Unit, 140 * Type.Unit
	T.Text:Place(60 * Type.Unit, (140 - GAP) * Type.Unit - T.Lift)
end

local function OnSeats()
	Waiting = false
	for Seat, T in Tallies do
		local S = State.Seats[Seat]
		if not S or not S.Alive or S.Body ~= T.Body then
			T.Text:Destroy()
			T.Board:Destroy()
			Tallies[Seat] = nil
		end
	end
	for Seat, S in State.Seats do
		if Counting() and S.Alive and S.Votes > 0 then
			local T = Tallies[Seat]
			if not T then
				local Body = S.Body
				local Head = Body and Body:Find("Head")
				if not Body or not Head then
					Waiting = true
					continue
				end
				local Board = World.Spawn({
					Name = "Votes",
					UIBillboard = { Target = Head, UnitsOffset = Vector3.new(0, OVER, 0), AnchorX = 0.5, AnchorY = 1, AlwaysOnTop = true },
				})
				-- The gallery is far from the table, and the heads are close together from there.
				local Size = if State.Me.Role == "Watching" then 25 else 32
				local Text = Type.Label(Board, { Size = Size, Align = "Center", Shadow = 0.9, Opacity = 0 })
				T = { Body = Body, Head = Head, Board = Board, Text = Text, Kick = 0, Show = 0, Lift = 0 }
				Tallies[Seat] = T
				ArrangeTally(T)
			end
			local Text = tostring(S.Votes)
			if T.Text.Text ~= Text then
				T.Text:Set(Text)
				T.Kick = 1
			end
		end
	end
end

-- Finds a free height for a numeral that is centred on X and stands on Y: where heads crowd together, "1" next to "12" would read
-- as 112.
local function Free(X: number, Y: number, Wide: number, Tall: number): number
	local Lift = 0
	for _ = 1, 9 do
		local Taken = false
		for _, B in Boxes do
			Taken = Taken or math.abs(X - B.X) < (Wide + B.Wide) / 2 and math.abs(Y - Lift - B.Y) < Tall
		end
		if not Taken then
			break
		end
		Lift += Tall / 3
	end
	table.insert(Boxes, { X = X, Y = Y - Lift, Wide = Wide, Tall = Tall + GAP * Type.Unit })
	return Lift
end

local function UpdateVotes(Dt: number)
	if Waiting then
		OnSeats()
	end
	local Camera = World.Viewport.Camera
	local Eye, Turn, Lens = Camera and Camera.Position, Camera and Camera.Rotation, Camera and Camera.CameraLens
	if not Eye or not Turn or not Lens then
		return
	end
	-- Where a head is on screen is worked out here; asking the engine is slow while the interface changes.
	local Right, Up, Ahead = Turn.Right, Turn.Up, Turn.Forward
	local Zoom = World.Viewport.Size.Y / 2 / math.tan(Lens.FovY / 2)
	table.clear(Boxes)
	-- Somebody who looks down at the table has the heads behind the status line.
	local Status = Lines[Front]
	for Row = 1, Status.Rows do
		local Y = World.Viewport.Size.Y * (LINE_AT - 0.5) + (Row - 1) * Status.Text.Height / Status.Rows + 18 * Type.Unit
		table.insert(Boxes, { X = 0, Y = Y, Wide = Status.Wide, Tall = (GAP + LINE_SIZE) * Type.Unit })
	end
	for Seat, T in Tallies do
		local S = State.Seats[Seat]
		local At = T.Head:IsAlive() and T.Head.Position
		local Goal = if At and Counting() and S and S.Votes > 0 then 1 else 0
		if At and Goal > 0 then
			local To = At + Up * OVER - Eye
			local Deep = To:Dot(Ahead)
			if Deep > 1 then
				local Size = T.Text.Style.Size * Type.Unit
				local Lift = Free(To:Dot(Right) / Deep * Zoom, -To:Dot(Up) / Deep * Zoom, T.Text.Width + Size * 0.2, Size * 0.9)
				if math.abs(Lift - T.Lift) > 0.5 then
					T.Lift += (Lift - T.Lift) * math.min(Dt * 14, 1)
					ArrangeTally(T)
				end
			end
		end
		if T.Show ~= Goal then
			T.Show = if At then Towards(T.Show, Goal, Dt / 0.12) else 0
			T.Text:SetOpacity(T.Show * CALM)
		end
		if T.Kick > 0 then
			T.Kick = math.max(T.Kick - Dt / 0.22, 0)
			local Scale = 1 + 0.25 * T.Kick * T.Kick
			T.Text.Root.UITransform = { Scale = Vector2.new(Scale, Scale) }
		end
	end
end

-- Cursor --------------------------------------------------------------------------------------

local Cursor: Entity
local Rings: { Entity } = {} -- a dark one that keeps the light one readable on a lit table, and the light one
local Dot: Entity
local Armed = false
local Bare = false
local Tight = 0
local Pop: Label
local PopAge = math.huge
local PopAt = Vector2.Zero

local function UpdateCursor(Dt: number)
	local Me, Device = State.Me, Input.PreferredInput
	-- A gamepad points with the middle of the screen, which nobody would know without the ring.
	local Points = Device == "Gamepad" and (Me.Point or Me.Pick)
	local Over = Choice.Over(View.Pointer() or Input.MousePosition) -- the words there are read and clicked like all others
	local Alone = Me.Weapon == "None" and not Points
	local Show = (State.Locked or not Alone) and Device ~= "Touch" and not State.Menu and not Over
	if Alone ~= Bare then
		Bare, Tight = Alone, 0.01 -- not a resting place: everything takes its size again
		Rings[2].UIHidden = Bare -- the dark one lies round the dot
	end
	if Show ~= Armed then
		Armed = Show
		Cursor.UIHidden = not Show
		Input.MouseCursor = if Show then "Hidden" else "Auto"
	end
	if not Show then
		return
	end
	local At = View.Pointer() or Input.MousePosition;
	(Cursor.UIRect :: UIRect).Position = UIVector.fromPoints(At.X, At.Y)
	local Goal = if Input.IsDown("MouseLeft") or Input.IsDown("RightTrigger") then 1 else 0
	if Tight ~= Goal then
		Tight = Towards(Tight, Goal, Dt / 0.12)
		local Size = if Bare then BARE + 1.5 else OPEN + (TIGHT - OPEN) * Tight * (2 - Tight)
		for I, Ring in Rings do
			local Wide = (Size + 3 - I * 1.5) * Type.Unit;
			(Ring.UIRect :: UIRect).Size = UIVector.fromPoints(Wide, Wide)
			Ring.UICorner = Wide / 2;
			(Ring.UIBorder :: UIBorder).Width = (if I == 1 then 3 else 1.5) * Type.Unit
		end
		local Point = (if Bare then BARE else 3) * Type.Unit
		Dot.UICorner = Point / 2;
		(Dot.UIRect :: UIRect).Size = UIVector.fromPoints(Point, Point)
	end
end

local function OnPop(Text: string)
	PopAt = View.Pointer() or World.Viewport.Size / 2
	PopAge = 0
	Pop:Set(Text)
end

local function UpdatePop(Dt: number)
	if PopAge < 1 then
		PopAge += Dt
		Pop:Place(PopAt.X + 24 * Type.Unit, PopAt.Y - (10 + 10 * math.min(PopAge / 0.5, 1)) * Type.Unit)
		Pop:SetOpacity(math.clamp((1 - PopAge) / 0.4, 0, 1) * CALM)
	end
end

-- What the owner wants everybody to read, over the status line --------------------------------------

local Notice: Label
local Noted = -math.huge -- when it came

local function ArrangeNotice()
	local Screen, Unit = World.Viewport.Size, Type.Unit
	Notice:SetWrap(Screen.X * 0.56) -- beside the list of wins
	Notice:Place(Screen.X / 2, Screen.Y * LINE_AT - 44 * Unit - Notice.Height * (1 - 1 / math.max(Notice.Lines, 1)))
end

local function OnNotice(Text: string)
	Noted = os.clock()
	Notice:Set(Text)
	ArrangeNotice()
end

local function UpdateNotice()
	local Age = os.clock() - Noted
	Notice:SetOpacity(math.clamp(math.min(Age / 0.3, (NOTED - Age) / 0.6), 0, 1) * CALM)
end

-- Who is here ---------------------------------------------------------------------------------

-- Whoever watches sees who has won most. Tab, for everybody and at any time: all who are on this server, until it is pressed again. That says
-- nothing about the game that is on.
local Corner: Entity
local Wins: Label
local Rows: { { Name: Label, Wins: Label } } = {}
local Idle = -1 -- how long somebody has been watching: hidden until 0, fully there at 1
local All = false

local function OnBoard()
	local Screen = World.Viewport.Size
	local Most = if All then MOST elseif State.Me.Role ~= "Watching" then 0 elseif Screen.X < Screen.Y then 3 else TOP -- a phone held upright has less room
	local Best = 0
	for I, R in Rows do
		local Row = if I <= Most then State.Board[I] else nil
		if Row and (All or Row.Wins > 0) then
			Best = math.max(Best, I)
			R.Name:Set(R.Name:Short(Row.Name, LONGEST))
			R.Wins:Set(tostring(Row.Wins))
		else
			R.Name:Set("")
			R.Wins:Set("")
		end
	end
	Wins:Set(if Best > 0 then "Wins" else "")
	local Right, Y = Screen.X - 30 * Type.Unit, 38 * Type.Unit
	local Column, Widest = 0, 0
	for _, R in Rows do
		Column = math.max(Column, R.Wins.Width)
	end
	Wins:Place(Right, Y)
	for I, R in Rows do
		local At = Y + I * 21 * Type.Unit
		R.Wins:Place(Right, At)
		R.Name:Place(Right - Column - 14 * Type.Unit, At)
		Widest = math.max(Widest, R.Name.Width)
	end
	-- On a small screen a long status line would run into the list.
	local Beside = Best > 0 and Y + (Best * 21 + LINE_SIZE) * Type.Unit > Screen.Y * LINE_AT
	Edge = if Beside then Right - Column - Widest - 30 * Type.Unit else math.huge
	Foot = if Beside then Y + (Best * 21 + 6) * Type.Unit else 0
	for _, L in Lines do
		Arrange(L)
	end
end

-- Not on the black of a blink, and not at once after it.
local function UpdateIdle(Dt: number)
	local Now = if State.Me.Role == "Watching" and View.Lid < 1 then math.min(Idle + Dt / 0.4, 1) else -1
	if Now ~= Idle then
		Idle = Now
		Corner.UIGroupOpacity = if All then 1 else math.max(Idle, 0)
	end
end

local function OnTab()
	All = not All
	Corner.UIGroupOpacity = if All then 1 else math.max(Idle, 0)
	OnBoard()
end

-- The upper edge of the place right below the status line, for something so wide. If the list of wins is in the way there, it is below that one, and
-- nowhere while the list has everybody on it.
function Hud.Below(Wide: number): number?
	local Screen, Status = World.Viewport.Size, Lines[Front]
	local Y = Screen.Y * LINE_AT + (if Status.Rows > 1 then Status.Text.Height else 0) + 20 * Type.Unit
	if Foot > Y and (Screen.X + Wide) / 2 > Edge then
		return if All then nil else Foot + 8 * Type.Unit
	end
	return Y
end

-- What stays of the engine's interface ----------------------------------------------------------

-- Volume and leaving are in the engine's own menu. Esc opens it; for a touch screen without a keyboard there is only the button in the
-- engine's top bar. Each client builds the inside of its panels itself, so they are tamed here and not on the server.
local Bar: Entity? = nil
local Keyboard = false -- a letter key was pressed, so there is one
local Sticks: { [string]: Entity } = {} -- what somebody on a touch screen walks and jumps with

local function OnDevice()
	if Bar then
		Bar.Visible = Input.PreferredInput == "Touch" and not Keyboard
	end
end

local function TakeBar()
	World.WaitFor("Platform/TopBar", 60) -- in steps: only the last part of a path is waited for
	Bar = World.WaitFor("Platform/TopBar/Bar", 60)
	OnDevice()
	local Others, Sheet = World.Find("Platform/TopBar/Bar/PanelSheet"), World.Find("Platform/TopBar/Bar/MenuSheet")
	local Icon = Sheet and Sheet:Find("Menu/Icon")
	if Others and Sheet and Icon then
		Others.Visible = false;
		(Sheet.UIPanel :: UIPanel).Opacity = 0
		local Look = Icon.UIImage :: UIImage
		Look.Color, Look.Opacity = Type.Bone, 0.45
	end
end

local function TakeSticks()
	World.WaitFor("Platform/TouchControls", 60)
	World.WaitFor("Platform/TouchControls/MoveStick", 60)
	for _, Name in { "MoveStick", "JumpButton" } do
		local Stick = World.Find("Platform/TouchControls/" .. Name)
		if Stick then
			Stick:Add(Component.UIGroupOpacity)
			Stick.UIGroupOpacity = 0.5
			Sticks[Name] = Stick
		end
	end
end

-- On a chair they are of no use, and at night they would be the brightest thing there is. In the lobby nobody jumps, and the purse is there.
local function UpdateSticks()
	local Duel = State.Me.Role == "Guest" and (State.Room.Phase == "Duel" or State.Room.Phase == "Turn")
	for Name, Stick in Sticks do
		local Show = Input.MoveCharacter and (Duel or Name == "MoveStick")
		if Stick.Visible ~= Show then
			Stick.Visible = Show
		end
	end
end

-- Night ---------------------------------------------------------------------------------------

-- Black only for those who sit in it. The betrayer sees, and so does everybody who only watches.
local function UpdateCover(Dt: number)
	local Me, Room = State.Me, State.Room
	local Goal = if Room.Dark and Me.Role == "Guest" and not Me.Sees then 1 else 0
	if Room.Phase == "" then
		Goal = 1 -- nothing heard from the server yet
	end
	if Dark ~= Goal then
		Dark = Towards(Dark, Goal, Dt / (if Goal > Dark then COVER_IN else COVER_OUT))
	end
	if Drawn ~= math.max(Dark, View.Lid) then
		Drawn = math.max(Dark, View.Lid);
		(Cover.UIPanel :: UIPanel).Opacity = Drawn
		Cover.UIHidden = Drawn <= 0
	end
	-- The breaker goes a moment before the night comes, and from then on the room is black by itself.
	Hud.Blind = math.max(Drawn, Goal) > THIN or (Me.Role == "Guest" and not Me.Sees and not Room.Power)
end

-- Everything ----------------------------------------------------------------------------------

local function Layout()
	for _, T in Tallies do
		ArrangeTally(T)
	end
	Tight = 0.01 -- not a resting place, so the ring takes its size again
	ArrangeNotice()
	OnBoard()
end

function Hud.Start()
	local Root = World.Spawn({ Name = "Hud", UIRoot = true, Parent = World.Viewport.Screen })
	Cover = World.Spawn({
		Name = "Night",
		Parent = Root,
		UIRect = { Size = UIVector.fromScale(1, 1) },
		UIOrder = { ZIndex = 0 },
		UIPanel = { Color = Color.Black, Opacity = Dark },
	})

	Corner = World.Spawn({
		Name = "Wins",
		Parent = Root,
		UIRect = { Size = UIVector.fromScale(1, 1) },
		UIOrder = { ZIndex = 1 },
		UIGroupOpacity = 0,
	})
	Wins = Type.Label(Corner, { Size = 14, Align = "Right", Shadow = 0.5, Opacity = 0.45 })
	for I = 1, MOST do
		Rows[I] = {
			Name = Type.Label(Corner, { Size = 15.5, Align = "Right", Shadow = 0.5, Opacity = 0.95, Quiet = 0.74 }),
			Wins = Type.Label(Corner, { Size = 15.5, Align = "Right", Shadow = 0.5, Opacity = 0.9 }),
		}
	end

	for I = 1, 2 do
		local Holder = World.Spawn({ Name = "Line", Parent = Root, UIRect = { Size = UIVector.fromScale(1, 1) }, UIOrder = { ZIndex = 2 } })
		Lines[I] = {
			Text = Type.Label(Holder, { Size = LINE_SIZE, Align = "Center", Shadow = 0.8, Opacity = 0, Small = 0.7 }),
			Count = Type.Label(Holder, { Size = LINE_SIZE, Shadow = 0.8, Opacity = 0 }),
			Ends = 0,
			Digits = 0,
			Fade = 0,
			Goal = 0,
			Wide = 0,
			Rows = 1,
		}
	end

	Cursor = World.Spawn({ Name = "Cursor", Parent = Root, UIRect = {}, UIOrder = { ZIndex = 3 }, UIHidden = true })
	local Middle = Vector2.new(0.5, 0.5)
	for I = 1, 2 do
		Rings[I] = World.Spawn({
			Parent = Cursor,
			UIRect = { AnchorPoint = Middle },
			UIOrder = { ZIndex = I },
			UIBorder = { Color = if I == 1 then Color.Black else Type.Bone, Opacity = if I == 1 then 0.25 else 0.95 },
		})
	end
	Dot = World.Spawn({
		Parent = Cursor,
		UIRect = { AnchorPoint = Middle },
		UIOrder = { ZIndex = 3 },
		UIPanel = { Color = Type.Bone, Opacity = 0.95 },
	})
	Pop = Type.Label(World.Spawn({ Name = "Pop", Parent = Root, UIRect = {}, UIOrder = { ZIndex = 3 } }), { Size = 17, Shadow = 0.8, Opacity = 0 })

	Notice = Type.Label(World.Spawn({ Name = "Notice", Parent = Root, UIRect = {}, UIOrder = { ZIndex = 2 } }), { Size = 20, Align = "Center", Shadow = 0.8, Opacity = 0 })

	State.LineChanged:Connect(OnLine)
	State.SeatsChanged:Connect(OnSeats)
	State.RoomChanged:Connect(OnSeats) -- the numerals may be shown from now on
	State.BoardChanged:Connect(OnBoard)
	State.MeChanged:Connect(OnBoard)
	Type.Resized:Connect(Layout)
	Net.On(Msg.Pop, function(Data)
		OnPop(Data.Text)
	end)
	Net.On(Msg.Notice, function(Data)
		if not Data.Own then
			OnNotice(buffer.tostring(Data.Text))
		end
	end)
	Input.PreferredInputChanged:Connect(OnDevice)
	Input.Pressed:Connect(function(Name: InputName, Processed: boolean)
		if Processed then
			return
		elseif Name == "Tab" then
			OnTab()
		elseif #Name == 1 and not Keyboard then
			Keyboard = true
			OnDevice()
		end
	end)
	task.spawn(TakeBar)
	task.spawn(TakeSticks)
	Layout()
end

function Hud.Update(Dt: number)
	UpdateCover(Dt)
	UpdateLines(Dt)
	UpdateVotes(Dt)
	UpdateCursor(Dt)
	UpdatePop(Dt)
	UpdateNotice()
	UpdateIdle(Dt)
	UpdateSticks()
end

return Hud
