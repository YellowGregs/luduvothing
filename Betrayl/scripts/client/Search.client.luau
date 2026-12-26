--!strict
-- The field in the upper line of client/Bag where one writes what to look for. A piece of a box, see Box.Other.
local Entry = require("@scripts/client/Entry.client")
local Type = require("@scripts/client/Type.client")

local Search = {}
Search.__index = Search

export type Search = typeof(setmetatable(
	{} :: {
		Root: Entity,
		Line: Entry.Entry,
		Ring: Entity, -- a magnifying glass: this and its handle
		Stick: Entity,
		Text: string, -- what was said last
		On: boolean, -- somebody is writing
		Lit: boolean,
		Do: (string) -> (),
	},
	Search
))

local SIZE, MOST = 16, 24 -- of the letters, and so many of them
local SIDE, GLASS = 12, 15 -- from the ends to what is in it, and how large the glass is, both in units of Type.Unit
local Now: Search? = nil -- there is only one

local function Look(self: Search)
	(self.Root.UIPanel :: UIPanel).Opacity = if self.On then 0.16 elseif self.Lit then 0.12 else 0.07
end

function Search.New(Parent: Entity, Do: (string) -> ()): Search
	local Root = World.Spawn({
		Name = "Search",
		Parent = Parent,
		UIRect = {},
		UIPanel = { Color = Type.Bone },
		UIButton = true,
		UISelectionRingOff = true,
		UICursor = { Shape = "Text" },
	})
	local self: Search = setmetatable({
		Root = Root,
		Line = Entry.New(Root, SIZE, MOST, 0, 1),
		Ring = World.Spawn({ Name = "Ring", Parent = Root, UIRect = {}, UIBorder = { Color = Type.Bone, Opacity = 0.5 } }),
		Stick = World.Spawn({ Name = "Stick", Parent = Root, UIRect = {}, UIPanel = { Color = Type.Bone, Opacity = 0.5 }, UITransform = { Rotation = 45 } }),
		Text = "",
		On = false,
		Lit = false,
		Do = Do,
	}, Search) :: any
	self.Line.Hint:Set("Search")
	local Box = self.Line.Box
	Root:On(Component.UIButton.Clicked, function()
		(Box.UITextInput :: UITextInput):Focus()
	end)
	Root:On(Component.UIButton.HoverChanged, function(On: boolean)
		self.Lit = On
		Look(self)
	end)
	Box:On(Component.UITextInput.Focused, function()
		self.On = true
		Look(self)
	end)
	Box:On(Component.UITextInput.FocusLost, function()
		self.On = false
		Look(self)
	end)
	Look(self)
	Now = self
	return self
end

function Search.Place(self: Search, Left: number, Top: number, Wide: number, Tall: number, K: number)
	local Unit = Type.Unit
	local Side, Glass = SIDE * Unit, GLASS * Unit
	Type.Frame(self.Root, Left, Top, Wide, Tall)
	self.Root.UICorner = 8 * K
	self.Line:Place(Side, 0, Wide - 3 * Side - Glass, Tall, Tall / 2 + 5.4 * Unit)
	-- The ring takes the upper left three quarters of the glass, and the handle begins at its edge.
	local X, Y, Round = Wide - Side - Glass, (Tall - Glass) / 2, 0.76 * Glass
	Type.Frame(self.Ring, X, Y, Round, Round)
	self.Ring.UICorner = Round / 2;
	(self.Ring.UIBorder :: UIBorder).Width = math.max(1.6 * Unit, Type.Pixel)
	local Long, Thick = 0.42 * Glass, math.max(2 * Unit, Type.Pixel)
	local At = 0.85 * Glass -- the middle of the handle
	Type.Frame(self.Stick, X + At - Long / 2, Y + At - Thick / 2, Long, Thick)
end

-- Nothing is looked for any more. Does not say so: whoever does this knows.
function Search.Clear()
	local self = Now
	if self then
		self.Line:Clear()
		self.Text = ""
		if self.On then
			(self.Line.Box.UITextInput :: UITextInput):ReleaseFocus()
		end
	end
end

function Search.Update(Dt: number)
	local self = Now
	if self then
		self.Line:Draw(Dt, self.On)
		local Text = self.Line:Text()
		if Text ~= self.Text then
			self.Text = Text
			self.Do(Text)
		end
	end
end

function Search.Destroy(self: Search)
	Now = if Now == self then nil else Now
	self.Line:Destroy()
	self.Root:Destroy()
end

return Search
