--!strict
-- Chat without a window: the last few messages at the lower left, and one thin line to write on. A key opens that line, and so does a click on the
-- chat's place, but only while no click means anything in the game. A tip says which key it is, until this player has written something.
local Entry = require("@scripts/client/Entry.client")
local Hud = require("@scripts/client/Hud.client")
local Names = require("@scripts/shared/Names")
local State = require("@scripts/client/State.client")
local Type = require("@scripts/client/Type.client")
local View = require("@scripts/client/View.client")

type Message = { Name: string, Text: string }
type Entry = { Name: Type.Label, Label: Type.Label, Age: number, Low: number, Over: boolean } -- Low: its lower edge. Over: there is no room left for it

local KEEP = 7 -- messages on screen
local STAY, FADE = 9, 1.5 -- seconds a message is there, and takes to go
local CALM = 0.85 -- opacity of a message: quieter than the status line
local SIZE = 17
local WIDE = 430 -- of the messages and of the line, in units of Type.Unit
local MARGIN = 30
local FOOT = 38.6 -- how high the line stands with a mouse: its letters are in one row with the words at the right, see client/Bag
local GAP = 9 -- between a name and what it says
local HIGH, BASE = 34, 24 -- height of the line, and where the letters stand in it
local TALL, APART = 44, 24 -- how far the chat's place reaches above the line when there are no messages, and how far it keeps from other words
local REST = 0.5 -- seconds after the game has wanted clicks: one that comes late is still not for the chat
local TIP, LIT = 0.4, 0.8 -- opacity of the tip, and while the pointer is on the chat's place
local WORD, NIGHT = 0.6, 0.15 -- opacity of the word to tap, by day and in the dark
local OVER = 51 -- the layer of the chat: the engine's stick has 50 and takes every finger in the lower left of the screen, where that word is

local Talk = {
	Typing = false, -- the player is writing; keys and clicks belong to the chat
}

local Root: Entity
local Entries: { Entry } = {} -- oldest first
local Queue: { Message } = {}
local Shield: Entity -- behind the line while writing, so that no click reaches the game
local Field: Entry.Entry
local Rule: Entity
local Tap: Entity -- a word to tap on a screen without keys. With a mouse it is the tip, and no button
local TapText: Type.Label
local Key: Type.Label -- the key in the tip once more, over itself: that is what somebody has to find, so it is lighter than the words around it
local Walks = false -- the engine's stick may be on the screen
local Roof = 0 -- the messages stay below this height: above it is a box
local Roofs: { [string]: number } = {} -- for each box
local Reader: ((string) -> ())? = nil -- who gets what is being written, if it is not for the chat
local Low, Top, Wide = 0, 0, 0 -- the line for writing, how far up the messages may reach, and how long a line may be
local Right, Upper = 0, 0 -- the edges of the chat's place; the others are those of the screen
local First = math.huge -- where the words at the lower edge begin: see Talk.Before
local Quiet = 0 -- how long no click has meant anything in the game
local Began = false -- the mouse button went down on the chat's place
local Stays = false -- it went down there while the line was open: that does not close it, except for whoever has somebody to click on
local Strikes = false -- a click of this player does something in the game: a weapon is in the hand, or they choose somebody
local Wrote = false -- they have written something: no tip any more
local Shown = 0 -- 0..1: how much there is to see of the tip

local function Touch(): boolean
	return Input.PreferredInput == "Touch"
end

-- Where the chat is: never over the heads around the table and their vote numbers. On a touch screen it makes room for the stick of
-- somebody who walks, and for the keyboard.
local function Measure()
	local Screen, Unit = World.Viewport.Size, Type.Unit
	local Upright = Screen.X < Screen.Y
	Wide = math.min(WIDE * Unit, Screen.X - 2 * MARGIN * Unit)
	Low, Top = Screen.Y - (if Touch() then MARGIN else FOOT) * Unit, Screen.Y * (if Upright then 0.57 else 0.5)
	if Touch() and (Talk.Typing or Walks) then
		Low = if Talk.Typing then Screen.Y * 0.36 else Screen.Y - 200 * Unit
		if Talk.Typing or not Upright then
			Top = Screen.Y * 0.14 + 14 * Unit -- up to the status line
		end
		if not Upright then
			Wide = math.min(Wide, Screen.X / 2 - Screen.Y * 0.27 - (MARGIN + 10) * Unit)
		end
	end
	Top = math.min(math.max(Top, Roof), Low - 90 * Unit)
end

-- Messages ------------------------------------------------------------------------------------

-- The words stand beside the name: a second line of them begins under the first, never where the next speaker's name would be.
local function Beside(E: Entry): number
	return if E.Name.Text == "" then 0 else E.Name.Width + GAP * Type.Unit
end

-- The newest message stands just above the line, older ones above it.
local function Stack()
	local X, Y = MARGIN * Type.Unit, Low - 32 * Type.Unit
	for I = #Entries, 1, -1 do
		local L = Entries[I].Label
		local Row = if L.Lines > 0 then L.Height / L.Lines else 0
		Entries[I].Low = Y + 4 * Type.Unit
		Y -= L.Height
		Entries[I].Over = Y < Top
		Entries[I].Name:Place(X, Y + Row)
		L:Place(X + Beside(Entries[I]), Y + Row)
		Y -= 3 * Type.Unit
	end
end

local function Show(M: Message)
	local E: Entry
	if #Entries < KEEP then
		E = {
			Name = Type.Label(Root, { Size = SIZE, Shadow = 0.8, Quiet = 0.6 }),
			Label = Type.Label(Root, { Size = SIZE, Shadow = 0.8, Wrap = Wide }),
			Age = 0,
			Low = 0,
			Over = false,
		}
	else
		E = table.remove(Entries, 1) :: Entry
	end
	table.insert(Entries, E)
	E.Age = 0
	E.Name:Set(M.Name)
	E.Label:SetWrap(Wide - Beside(E))
	E.Label:Set(M.Text)
end

-- More messages than fit are dropped here, before they cost anything.
local function Hear(Text: string, Name: string?)
	Text = string.gsub(string.gsub(Text, "%c", " "), Names.Tag, "") -- nobody writes a tag themselves
	table.insert(Queue, { Name = Name or "", Text = Text })
	if #Queue > KEEP then
		table.remove(Queue, 1)
	end
end

-- The bubbles over the heads keep clear of what stands here: words over words can be read by nobody.
local function Clear(Long: number, Foot: number, Tall: number)
	local Screen = World.Viewport.Size
	table.insert(Hud.Boxes, { X = MARGIN * Type.Unit + (Long - Screen.X) / 2, Y = Foot - Screen.Y / 2, Wide = Long, Tall = Tall })
end

local function UpdateMessages(Dt: number)
	if #Queue > 0 then
		Show(table.remove(Queue, 1) :: Message)
		Stack()
	end
	Upper = Low - TALL * Type.Unit
	for _, E in Entries do
		E.Age += Dt
		local Show = if E.Over then 0 elseif Talk.Typing then 1 else math.clamp((STAY + FADE - E.Age) / FADE, 0, 1)
		E.Name:SetOpacity(CALM * Show)
		E.Label:SetOpacity(CALM * Show)
		if Show > 0 then
			Clear(Beside(E) + E.Label.Width, E.Low, E.Label.Height)
			Upper = math.min(Upper, E.Low - E.Label.Height)
		end
	end
end

-- The line ------------------------------------------------------------------------------------

local function Layout()
	Measure()
	local Unit = Type.Unit
	local X, Y = MARGIN * Unit, Low - BASE * Unit
	Field:Place(X, Y, Wide, HIGH * Unit, BASE * Unit)
	Type.Frame(Rule, 0, (HIGH - 2) * Unit, Wide, Type.Pixel)
	local Name = Settings.KeybindLabel("Chat") or "Enter"
	TapText:Set(if Touch() then "Chat" else `Press {Name} to chat`)
	TapText:Place(0, BASE * Unit)
	Key:Set(if Touch() or TapText.Plain then "" else Name) -- not over letters of the engine: they stand somewhere else
	Key:Place(TapText:After(#"Press "), BASE * Unit)
	Type.Frame(Tap, X, Y, TapText.Width, HIGH * Unit)
	Tap.UIButton, Tap.UIHidden = Touch(), Talk.Typing
	for _, E in Entries do
		E.Label:SetWrap(Wide - Beside(E))
	end
	Stack()
end

local function Open()
	if Talk.Typing then
		return
	end
	Field.Hint:Set(if Reader then "For everyone" else "Say something")
	Talk.Typing = true
	Shield.UIHidden, Field.Paper.UIHidden = false, false
	Layout();
	(Field.Box.UITextInput :: UITextInput):Focus()
end

local function Close(Send: boolean)
	local Text, To = Field:Text(), Reader or Chat.Send
	Field:Clear()
	Talk.Typing, Reader = false, nil
	Shield.UIHidden, Field.Paper.UIHidden = true, true
	Layout()
	if Send and string.find(Text, "%S") then
		Wrote = Wrote or To == Chat.Send
		To(Text)
	end
end

-- The place and the tip -------------------------------------------------------------------------

-- Whether it is dark on this screen: nothing here may light it up.
local function Dark(): boolean
	return Hud.Blind or (State.Room.Dark and State.Me.Role == "Guest")
end

-- Whether a click belongs to the game now, or to something that lies over all of this.
local function Taken(): boolean
	return Strikes or State.Me.Point or State.Shift or State.Menu or State.Bag or State.Reading or Dark()
end

-- Whether the pointer is on the chat's place: the messages, the line under them, and from there the corner of the screen. There is no element for
-- it: one that takes clicks would also keep looking round from the game, and what has a pointer of its own shows it only when it takes clicks.
local function Pointed(): boolean
	local At = Input.MousePosition
	return At.X < Right and At.Y > Upper
end

-- Whether a click there opens the line now.
local function Free(): boolean
	return Quiet > REST and not Talk.Typing and not Taken() and Input.PreferredInput == "KeyboardAndMouse"
end

-- Whoever has to fight or to choose from now on loses no click and no step to a line with nothing on it.
local function OnMe()
	local Me, Before = State.Me, Strikes
	Strikes = Me.Pick or Me.Weapon ~= "None"
	if Strikes and not Before and Talk.Typing and Field:Text() == "" then
		(Field.Box.UITextInput :: UITextInput):ReleaseFocus()
	end
end

local function UpdatePlace(Dt: number)
	local Unit = Type.Unit
	Quiet = if Taken() then 0 else Quiet + Dt
	Right = math.min(MARGIN * Unit + Wide, First - APART * Unit)
	local On = Free()
	local Hand = On and Pointed()
	-- The hand says that a click does something here. Only this puts it there; whatever client/Hud does with the pointer stays.
	if Hand and Input.MouseCursor == "Auto" then
		Input.MouseCursor = "Pointer"
	elseif not Hand and Input.MouseCursor == "Pointer" then
		Input.MouseCursor = "Auto"
	end
	if Touch() then
		TapText:SetOpacity((if Dark() then NIGHT else WORD) * (1 - View.Lid))
		return
	end
	local Room = MARGIN * Unit + TapText.Width < Right
	Shown = if Dark() then 0 else math.clamp(Shown + (if On and Room and not Wrote then Dt / 0.4 else -Dt / 0.12), 0, 1)
	local Seen = Shown * (1 - View.Lid)
	TapText:SetOpacity((if Hand then LIT else TIP) * Seen)
	Key:SetOpacity(LIT * Seen)
	if Shown > 0 then
		Clear(TapText.Width, Low + 6 * Unit, 22 * Unit)
	end
end

-- How far to the right the messages may reach.
function Talk.Edge(): number
	return MARGIN * Type.Unit + Wide
end

-- The words at the lower edge of the screen begin here: the chat's place ends before them.
function Talk.Before(X: number)
	First = X
end

-- From now on the chat stays below this height of the screen, until the same box says something else.
function Talk.Keep(Box: string, Height: number)
	Roofs[Box] = Height
	local Most = 0
	for _, One in Roofs do
		Most = math.max(Most, One)
	end
	if Most ~= Roof then
		Roof = Most
		Layout()
	end
end

-- The same line, but what is written there goes to Do and not into the chat.
function Talk.Ask(Do: (string) -> ())
	if not Talk.Typing then
		Reader = Do
		Open()
	end
end

function Talk.Start()
	Root = World.Spawn({ Name = "Talk", UIRoot = true, Parent = World.Viewport.Screen, UIOrder = { ZIndex = OVER } })
	Shield = World.Spawn({
		Name = "Shield",
		Parent = Root,
		UIRect = { Size = UIVector.fromScale(1, 1) },
		UIOrder = { ZIndex = 2 },
		UIButton = true,
		UIHidden = true,
	})
	Field = Entry.New(Root, SIZE, Chat.MaxLength, 0.8, 3)
	Field.Paper.UIHidden = true
	Field.Hint:Set("Say something")
	Rule = World.Spawn({ Parent = Field.Paper, UIRect = {}, UIPanel = { Color = Type.Bone, Opacity = 0.5 } })
	Tap = World.Spawn({
		Name = "Tap",
		Parent = Root,
		UIRect = {},
		UIButton = true,
		UIHitSlop = { Left = 16, Right = 24, Top = 10, Bottom = 14 },
		UIHidden = true,
	})
	TapText = Type.Label(Tap, { Size = SIZE, Shadow = 0.8, Opacity = 0 })
	Key = Type.Label(Tap, { Size = SIZE, Opacity = 0 })
	Layout()

	Tap:On(Component.UIButton.Clicked, Open)
	Shield:On(Component.UIButton.Pressed, function()
		Stays = not Touch() and Pointed() and not Strikes
	end)
	Field.Box:On(Component.UITextInput.FocusLost, function(Submitted: boolean)
		if Stays and not Submitted then
			(Field.Box.UITextInput :: UITextInput):Focus()
		else
			Close(Submitted)
		end
	end)
	Input.Pressed:Connect(function(Name: InputName, Processed: boolean)
		if Name == "MouseLeft" then
			Began = not Processed and Free() and Pointed()
		elseif not Processed and (Name == "Enter" or Name == Settings.Keybind("Chat")) then
			Open()
		end
	end)
	Input.Released:Connect(function(Name: InputName)
		if Name == "MouseLeft" and Began and Free() and Pointed() then
			Open()
		end
	end)
	Input.PreferredInputChanged:Connect(Layout)
	Settings.KeybindChanged:Connect(Layout)
	Type.Resized:Connect(Layout)
	State.MeChanged:Connect(OnMe)
	Chat.MessageSent:Connect(function(Player: Entity, Text: string)
		Hear(Text, if Player:IsAlive() then Names.Of(Player) else "?")
	end)
	Chat.Announced:Connect(function(Text: string)
		Hear(Text)
	end)
end

function Talk.Update(Dt: number)
	if Walks ~= Input.MoveCharacter then
		Walks = not Walks
		Layout()
	end
	UpdateMessages(Dt)
	UpdatePlace(Dt)
	Stays = false
	if Talk.Typing then
		Field:Draw(Dt, true)
	end
end

return Talk
