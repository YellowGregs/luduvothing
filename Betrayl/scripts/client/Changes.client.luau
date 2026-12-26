--!strict
-- The list of what every update brought (shared/Changes), the newest on top: a page of the box in client/Bag that one can scroll. It is made once, and
-- only laid out again when the box has another size.
local Changes = require("@scripts/shared/Changes")
local Type = require("@scripts/client/Type.client")

local List = {}
List.__index = List

type Update = { Tile: Entity, Name: Type.Label, Lines: { Type.Label } }
export type List = typeof(setmetatable({} :: { Root: Entity, Updates: { Update }, Wide: number, Tall: number, Unit: number }, List))

local LINE, PAD, BETWEEN = 27, 17, 12 -- in units of the box: from one line to the next, above the first and under the last one, and between two updates
local NAME, TEXT, BESIDE = 20, 190, 26 -- from the left edge to "Update 8" and to what it brought, and room for the bar on the right

function List.New(Parent: Entity): List
	local Root = World.Spawn({
		Name = "Changes",
		Parent = Parent,
		UIRect = {},
		UIClips = true,
		UIScrollFrame = {},
		UIScrollBarThickness = { Thickness = 4 },
	})
	local self: List = setmetatable({ Root = Root, Updates = {}, Wide = 0, Tall = 0, Unit = 0 }, List)
	for I, Lines in Changes do
		local U: Update = {
			Tile = World.Spawn({ Name = "Update", Parent = Root, UIRect = {}, UIPanel = { Color = Type.Bone, Opacity = 0.045 } }),
			Name = Type.Label(Root, { Size = 17, Opacity = 0.95 }),
			Lines = {},
		}
		U.Name:Set(`Update {#Changes - I + 1}`)
		for J, Text in Lines do
			U.Lines[J] = Type.Label(Root, { Size = 17, Opacity = 0.75 })
			U.Lines[J]:Set(Text)
		end
		self.Updates[I] = U
	end
	return self
end

-- Left, Top, Wide and Tall in interface points, K of them to a unit of the box.
function List.Place(self: List, Left: number, Top: number, Wide: number, Tall: number, K: number)
	Type.Frame(self.Root, Left, Top, Wide, Tall)
	if Wide == self.Wide and Tall == self.Tall and Type.Unit == self.Unit then
		return
	end
	self.Wide, self.Tall, self.Unit = Wide, Tall, Type.Unit
	local Line = math.max(LINE * K, 21 * Type.Unit) -- in a small window the letters shrink less than the box
	local Y = 0
	for _, U in self.Updates do
		local High = #U.Lines * Line + 2 * PAD * K
		Type.Frame(U.Tile, 0, Y, Wide - BESIDE * K, High)
		U.Tile.UICorner = 9 * K
		for J, L in U.Lines do
			local Base = Y + PAD * K + (J - 0.5) * Line + 5.6 * Type.Unit
			L:SetWrap(Wide - (TEXT + BESIDE + 10) * K)
			L:Place(TEXT * K, Base)
			if J == 1 then
				U.Name:Place(NAME * K, Base)
			end
		end
		Y += High + BETWEEN * K
	end
	(self.Root.UIScrollFrame :: UIScrollFrame).CanvasSize = UIVector.fromPoints(0, Y - BETWEEN * K)
end

function List.Destroy(self: List)
	for _, U in self.Updates do
		U.Name:Destroy()
		for _, L in U.Lines do
			L:Destroy()
		end
	end
	self.Root:Destroy()
end

return List
