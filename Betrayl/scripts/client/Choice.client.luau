--!strict
-- What whoever has the revolver can do besides shooting at somebody else: two words at the lower edge of the screen.
local Msg = require("@scripts/shared/Net")
local Pill = require("@scripts/client/Pill.client")
local State = require("@scripts/client/State.client")
local Type = require("@scripts/client/Type.client")

local Choice = {}

local FOOT, GAP = 28, 10 -- from the lower edge, and between the two: as in client/Bag
local Root: Entity
local Words: { Pill.Pill } = {}
local Left, Right, Top = 0, 0, math.huge -- where the words are on the screen
local Risked = -math.huge -- when they chose the risk

local function Arrange()
	local Me, Unit, Screen = State.Me, Type.Unit, World.Viewport.Size
	local Mine = Me.Weapon == "Revolver" and Me.Shots > 0
	Root.UIHidden = not Mine
	Words[1]:Set(if Mine and Me.Spin then {
		Text = "Spin",
		Do = function()
			Net.Send(Msg.Spin)
		end,
	} else nil)
	Words[2]:Set(if Mine then {
		Text = "Risk it yourself",
		Do = function()
			Risked = os.clock()
			Net.Send(Msg.Fire, { Seat = State.Me.Seat })
		end,
	} else nil)
	local Wide = 0
	for _, P in Words do
		Wide += P.Wide + (if Wide > 0 then GAP * Unit else 0)
	end
	local X = (Screen.X - Wide) / 2
	Left, Right, Top = X - 20 * Unit, X + Wide + 20 * Unit, if Mine then Screen.Y - (FOOT + 12) * Unit - Pill.Tall * Unit else math.huge
	for _, P in Words do
		P:Place(X + P.Wide, Screen.Y - FOOT * Unit)
		X += if P.Wide > 0 then P.Wide + GAP * Unit else 0
	end
end

-- Whether the pointer is down at the words.
function Choice.Over(Pointer: Vector2): boolean
	return Pointer.Y > Top and Pointer.X > Left and Pointer.X < Right
end

-- Then, and once the risk is chosen, the hand with the revolver lies on the table and follows nothing.
function Choice.Rests(Pointer: Vector2): boolean
	return Choice.Over(Pointer) or os.clock() < Risked + 1
end

function Choice.Start()
	Root = World.Spawn({ Name = "Choice", UIRoot = true, Parent = World.Viewport.Screen, UIOrder = { ZIndex = 1 }, UIHidden = true })
	Words = { Pill.new(Root), Pill.new(Root) }
	State.MeChanged:Connect(Arrange)
	Type.Resized:Connect(Arrange)
end

return Choice
