--!strict
-- The room as the map has it: dark walnut and brass.
local Blocks = require("@scripts/shared/Blocks")
local Types = require("@scripts/shared/Types")

local Parlour: Types.Room = {
	Key = "Parlour",
	Clothes = {},
	Tables = {
		Small = {
			Part = "Map/Square",
			Wood = {
				Blocks.Box(Vector3.new(-3.3, 1.175, -3.3), Vector3.new(3.3, 1.475, 3.3)), -- top
				Blocks.Box(Vector3.new(-2.87, 0.83, -2.87), Vector3.new(2.87, 1.175, 2.87)), -- frame
				Blocks.Legs(2.9, 0.6, 0.83),
			},
		},
		Middle = {
			Part = "Map/Rooms/Parlour/Middle",
			Wood = {
				Blocks.Disc(5.5, 1.175, 1.475), -- top
				Blocks.Disc(2.85, 0.88, 1.175), -- frame
				Blocks.Disc(1.15, -1.475, 0.88), -- column
				Blocks.Disc(1.75, -1.055, -0.725), -- foot, and its four ends
				Blocks.Legs(2.6, 1.2, -0.725),
			},
		},
		Big = { Part = "Map/Table", Wood = { Blocks.Disc(10.25, 1.175, 1.475), Blocks.Disc(5.6, 0.9, 1.175), Blocks.Disc(2.1, -1.475, 0.9) } },
	},
	Lamp = { Strong = 1 },
}

return Parlour
