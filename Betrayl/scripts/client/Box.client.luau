--!strict
-- A box in the middle of the screen, and what stands in it: words, coins, fields and buttons, each under a key. client/Bag has one, client/Admin another.
-- A part of it is drawn by saying all of it again: what is there already only moves or gets another text, what was not said is taken away. So a
-- page is simply a list of what there is to see on it. All places are measured from the upper left corner of the box, in units of the box:
-- it is Wide x Tall of them on every screen.
local Coin = require("@scripts/client/Coin.client")
local Pill = require("@scripts/client/Pill.client")
local Sfx = require("@scripts/client/Sfx.client")
local Type = require("@scripts/client/Type.client")

type Align = "Left" | "Center" | "Right"
-- Most: a line that is wider than that gets smaller letters.
export type Style = { Size: number, Align: Align?, Opacity: number?, Wrap: number?, Most: number?, Tint: Color? }
-- Back lies under the things in 3D (client/Things), Front over them. Whatever a piece is, it can be destroyed.
type Part = { Back: Entity, Front: Entity, Pieces: { [string]: any } }
type Row = { Root: Entity, Text: Type.Label, On: boolean, Lit: boolean, Do: () -> (), Look: () -> (), Destroy: () -> () } -- see Box.Row

local Boxes = {}

local LINE = 0.14 -- how far down the status line is: see client/Hud
local ABOVE, BELOW, ASIDE = 44, 84, 16 -- room between that line and the box, under the box, and beside it
local CALM = 0.85 -- opacity of a text

function Boxes.New(As: string)
	local Box = {
		Wide = 1080,
		Tall = 620,
		Most = 1, -- so much larger than its letters it may get where there is room
		K = 1, -- interface points for each unit
		Left = 0, -- of the screen
		Top = 0,
		Low = 0,
		Parts = {} :: { [string]: Part },
	}
	local Root: Entity
	local Ground: Entity -- the dark around it, under the status line and the chat
	local Frame: Entity
	local Now: Part -- the one that is being drawn
	local Said: { [string]: true } = {}

	-- A point of the box on the screen.
	function Box.Spot(X: number, Y: number): (number, number)
		return Box.Left + X * Box.K, Box.Top + Y * Box.K
	end

	local function Piece(Key: string, New: () -> any): any
		Now.Pieces[Key] = Now.Pieces[Key] or New()
		Said[Key] = true
		return Now.Pieces[Key]
	end

	-- Y is the baseline.
	function Box.Text(Key: string, X: number, Y: number, Text: string, S: Style): Type.Label
		local L: Type.Label = Piece(Key, function()
			return Type.Label(Now.Front, { Size = S.Size, Align = S.Align })
		end)
		L:SetSize(S.Size)
		L:SetTint(S.Tint)
		if S.Wrap then
			L:SetWrap(S.Wrap * Box.K)
		end
		L:Set(Text)
		if S.Most and L.Width > S.Most * Box.K then
			L:SetSize(S.Size * S.Most * Box.K / L.Width)
		end
		L:SetOpacity(S.Opacity or CALM)
		L:Place(Box.Spot(X, Y))
		return L
	end

	-- Y is its middle, X the side that Align says. Returns how wide it is, in units.
	function Box.Button(Key: string, X: number, Y: number, W: Pill.Word, Side: Align?): number
		local P: Pill.Pill = Piece(Key, function()
			return Pill.new(Now.Front)
		end)
		P:Set(W)
		local At, Middle = Box.Spot(X, Y)
		P:Place(At + (if Side == "Right" then 0 elseif Side == "Center" then P.Wide / 2 else P.Wide), Middle + Pill.Tall / 2 * Type.Unit)
		return P.Wide / Box.K
	end

	-- Around its middle.
	function Box.Coins(Key: string, X: number, Y: number, Look: Coin.Look, Size: number)
		local S: Coin.Sign = Piece(Key, function()
			return Coin.New(Now.Front, Look, Size)
		end)
		local At, Middle = Box.Spot(X, Y)
		Type.Frame(S.Root, At - S.Width / 2, Middle - S.Height / 2)
	end

	-- What another module makes and lays out by itself: it needs Place(Left, Top, Wide, Tall, K) and Destroy().
	function Box.Other(Key: string, X: number, Y: number, Wide: number, Tall: number, New: (In: Entity) -> any)
		local P = Piece(Key, function()
			return New(Now.Front)
		end)
		local Left, Top = Box.Spot(X, Y)
		P:Place(Left, Top, Wide * Box.K, Tall * Box.K, Box.K)
	end

	-- A place where something belongs together: a little lighter than the box, never with a line around it.
	function Box.Field(Key: string, X: number, Y: number, Wide: number, Tall: number)
		local E: Entity = Piece(Key, function()
			return World.Spawn({ Name = "Field", Parent = Now.Back, UIRect = {}, UIPanel = { Color = Type.Bone, Opacity = 0.045 } })
		end)
		local Left, Top = Box.Spot(X, Y)
		Type.Frame(E, Left, Top, Wide * Box.K, Tall * Box.K)
		E.UICorner = 9 * Box.K
	end

	-- A line of a list, from its upper left corner. All of it can be clicked, up to the next one: a button of its own would reach into that.
	function Box.Row(Key: string, X: number, Y: number, Wide: number, Tall: number, Text: string, On: boolean, Do: () -> ())
		local R: Row = Piece(Key, function()
			local Panel = World.Spawn({
				Name = "Row",
				Parent = Now.Front,
				UIRect = {},
				UIPanel = { Color = Type.Bone, Opacity = 0 },
				UIButton = true,
				UISelectionRingOff = true,
				UICursor = { Shape = "Pointer" },
			})
			local Name = Type.Label(Panel, { Size = 16 })
			local New: Row
			New = {
				Root = Panel,
				Text = Name,
				On = false,
				Lit = false,
				Do = Do,
				Look = function()
					Name:SetOpacity(if New.On or New.Lit then 1 else 0.7);
					(Panel.UIPanel :: UIPanel).Opacity = if New.On then 0.16 elseif New.Lit then 0.07 else 0
				end,
				Destroy = function()
					Name:Destroy()
					Panel:Destroy()
				end,
			}
			Panel:On(Component.UIButton.Clicked, function()
				New.Do()
				Sfx.Tap()
			end)
			Panel:On(Component.UIButton.HoverChanged, function(Lit: boolean)
				New.Lit = Lit
				New.Look()
			end)
			return New
		end)
		R.On, R.Do = On, Do
		R.Text:Set(Text)
		R.Look()
		local Left, Top = Box.Spot(X, Y)
		Type.Frame(R.Root, Left, Top, Wide * Box.K, Tall * Box.K)
		R.Root.UICorner = 6 * Box.K
		R.Text:Place(12 * Box.K, Tall / 2 * Box.K + 5.4 * Type.Unit)
	end

	-- Draw says what there is in this part of the box now.
	function Box.Draw(Name: string, Draw: () -> ())
		local function Layer(As: string, Order: number): Entity
			return World.Spawn({ Name = As, Parent = Root, UIRect = { Size = UIVector.fromScale(1, 1) }, UIOrder = { ZIndex = Order } })
		end
		Now = Box.Parts[Name] or { Back = Layer(`{Name}Back`, 2), Front = Layer(Name, 4), Pieces = {} }
		Box.Parts[Name] = Now
		table.clear(Said)
		Draw()
		for Key, P in Now.Pieces do
			if not Said[Key] then
				P:Destroy()
				Now.Pieces[Key] = nil
			end
		end
	end

	-- Puts the box on the screen with only these of its parts, or takes it away if there are none.
	function Box.Show(Names: { string })
		local Screen, Unit = World.Viewport.Size, Type.Unit
		local Top = Screen.Y * LINE + ABOVE * Unit
		Box.K = math.min(Box.Most * Unit, (Screen.X - 2 * ASIDE * Unit) / Box.Wide, (Screen.Y - Top - BELOW * Unit) / Box.Tall)
		Box.Left, Box.Top = math.round((Screen.X - Box.Wide * Box.K) / 2), math.round(Top)
		Box.Low = Box.Top + Box.Tall * Box.K
		Type.Frame(Frame, Box.Left, Box.Top, Box.Wide * Box.K, Box.Tall * Box.K)
		Frame.UICorner = 14 * Box.K
		Ground.UIHidden, Frame.UIHidden = #Names == 0, #Names == 0
		for Name, P in Box.Parts do
			local On = table.find(Names, Name) ~= nil
			P.Back.UIHidden, P.Front.UIHidden = not On, not On
		end
	end

	-- Away: what a click beside the box does.
	function Box.Start(In: Entity, Away: () -> ())
		Root = In
		Ground = World.Spawn({ Name = `{As}Ground`, UIRoot = true, Parent = World.Viewport.Screen, UIOrder = { ZIndex = -1 }, UIHidden = true })
		local Dark = World.Spawn({
			Name = "Dark",
			Parent = Ground,
			UIRect = { Size = UIVector.fromScale(1, 1) },
			UIPanel = { Color = Color.Black, Opacity = 0.5 },
			UIButton = true,
			UISelectionRingOff = true,
		})
		Dark:On(Component.UIButton.Clicked, function()
			Away()
		end)
		Frame = World.Spawn({
			Name = "Frame",
			Parent = Root,
			UIRect = {},
			UIPanel = { Color = Color.fromRGB(11, 10, 9), Opacity = 0.97 },
			UIBorder = { Width = 1, Color = Type.Bone, Opacity = 0.16 },
			UIOrder = { ZIndex = 1 },
			UIButton = true, -- a click in the box is not one beside it
			UISelectionRingOff = true,
			UIHidden = true,
		})
	end

	return Box
end

export type Box = typeof(Boxes.New(""))

return Boxes
