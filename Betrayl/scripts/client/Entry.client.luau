--!strict
-- A line to write on, in our own letters. The engine's text box does the work, the keys, input methods and the clipboard, but it is cut off completely:
-- what it holds is drawn once more, on Paper. Only a text with a letter that we have no shape for is left to the box itself.
local Type = require("@scripts/client/Type.client")

local Entry = {}
Entry.__index = Entry

export type Entry = typeof(setmetatable(
	{} :: {
		Box: Entity, -- the engine's text box: its events are for whoever made this
		Slot: Entity, -- cuts it off
		Paper: Entity, -- hide it to hide everything
		Written: Type.Label,
		Hint: Type.Label, -- while there is no text
		Dim: number, -- opacity of that
		Caret: Entity,
		Mark: Entity, -- what is selected
		X: number, -- all in interface points, from the corner of what it lies in
		Y: number,
		Wide: number,
		Tall: number,
		Base: number, -- where the letters stand, from the upper edge
		Last: string, -- what the paper shows: text, caret and selection
		Beat: number,
	},
	Entry
))

local BLINK = 0.5

-- Size: of the letters. Shadow and Order: as for everything else there.
function Entry.New(Parent: Entity, Size: number, Most: number, Shadow: number, Order: number): Entry
	local Slot = World.Spawn({ Name = "Slot", Parent = Parent, UIRect = {}, UIClips = true, UIOrder = { ZIndex = Order } })
	local Box = World.Spawn({
		Name = "Box",
		Parent = Slot,
		UIRect = {},
		UITextInput = { MaxLength = Most, CursorColor = Type.Bone },
		UITextSource = {},
		UITextStyle = { FontFamily = "Merriweather", Italic = true, Color = Type.Bone, HAlign = "Left", VAlign = "Center" },
	})
	local Paper = World.Spawn({ Name = "Paper", Parent = Parent, UIRect = {}, UIClips = true, UIOrder = { ZIndex = Order } })
	local function Layer(At: number): Entity
		return World.Spawn({ Parent = Paper, UIRect = {}, UIOrder = { ZIndex = At } })
	end
	return setmetatable({
		Box = Box,
		Slot = Slot,
		Paper = Paper,
		Mark = World.Spawn({ Parent = Paper, UIRect = {}, UIPanel = { Color = Type.Bone, Opacity = 0.25 }, UIHidden = true, UIOrder = { ZIndex = 0 } }),
		Written = Type.Label(Layer(1), { Size = Size, Shadow = Shadow }),
		Hint = Type.Label(Layer(1), { Size = Size, Shadow = Shadow, Opacity = 0.45 }),
		Dim = 0.45,
		Caret = World.Spawn({ Parent = Paper, UIRect = {}, UIPanel = { Color = Type.Bone }, UIOrder = { ZIndex = 2 } }),
		X = 0,
		Y = 0,
		Wide = 0,
		Tall = 0,
		Base = 0,
		Last = "",
		Beat = 0,
	}, Entry) :: any
end

function Entry.Place(self: Entry, X: number, Y: number, Wide: number, Tall: number, Base: number)
	self.X, self.Y, self.Wide, self.Tall, self.Base = X, Y, Wide, Tall, Base
	Type.Frame(self.Paper, X, Y, Wide, Tall)
	Type.Frame(self.Box, 0, 0, Wide, Tall);
	(self.Box.UITextStyle :: UITextStyle).Size = self.Written.Style.Size * Type.Unit;
	(self.Caret.UIRect :: UIRect).Size = UIVector.fromPoints(math.max(1.5 * Type.Unit, Type.Pixel), 18 * Type.Unit) -- it stays where it is until Draw
	self.Hint:Place(0, Base)
	self.Last = ""
end

function Entry.Text(self: Entry): string
	return (self.Box.UITextSource :: UITextSource).Text
end

function Entry.Clear(self: Entry)
	(self.Box.UITextSource :: UITextSource).Text = ""
end

-- Every frame while it is seen. On: whether somebody is writing, so that there is a caret.
function Entry.Draw(self: Entry, Dt: number, On: boolean)
	local Field, Text = self.Box.UITextInput :: UITextInput, self:Text()
	local At, From = Field.CursorPosition or 1, Field.SelectionStart
	local Now = `{Text}|{At}|{From}|{On}`
	self.Beat += Dt
	if Now ~= self.Last then
		self.Last, self.Beat = Now, 0
		self.Written:Set(Text)
		self.Hint:SetOpacity(if Text == "" then self.Dim else 0)
		local Foreign = self.Written.Plain ~= nil
		Type.Frame(self.Slot, self.X, self.Y, if Foreign then self.Wide else 0, self.Tall)
		self.Written:SetOpacity(if Foreign then 0 else 1)
		local function Pen(Byte: number): number
			return self.Written:After(utf8.len(string.sub(Text, 1, Byte - 1)) or 0)
		end
		local X, Unit = Pen(At), Type.Unit
		local Slide = math.min(self.Wide - 12 * Unit - X, 0) -- a long text moves left, so that the caret stays in view
		self.Written:Place(Slide, self.Base)
		Type.Frame(self.Caret, Slide + X, self.Base - 14 * Unit)
		local Start = if From then Pen(From) else X
		local Left, Right = math.min(Start, X), math.max(Start, X)
		Type.Frame(self.Mark, Slide + Left, self.Base - 15 * Unit, Right - Left, 20 * Unit)
		self.Caret.UIHidden = Foreign or not On
		self.Mark.UIHidden = Foreign or not On or Right <= Left
	end
	(self.Caret.UIPanel :: UIPanel).Opacity = if self.Beat % (2 * BLINK) < BLINK then 0.95 else 0
end

function Entry.Destroy(self: Entry)
	self.Written:Destroy()
	self.Hint:Destroy()
	self.Slot:Destroy()
	self.Paper:Destroy()
end

return Entry
