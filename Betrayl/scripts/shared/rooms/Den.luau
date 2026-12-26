--!strict
-- A back room for gambling: red leather on the walls, worn green felt, brass.
local Blocks = require("@scripts/shared/Blocks")
local Types = require("@scripts/shared/Types")

local Den: Types.Room = {
	Key = "Den",
	Clothes = {
		Floor = { Like = "WoodPlanks", Color = Color.fromRGB(140, 105, 82), Rough = 1.6, Metal = 0, Relief = 1.3 },
		FieldOuter = { Like = "WoodPlanks", Color = Color.Black, Gone = true },
		FieldInner = { Like = "WoodPlanks", Color = Color.Black, Gone = true },
		RingDark = { Like = "Wood", Color = Color.Black, Gone = true },
		RingBrass = { Like = "Metal", Color = Color.Black, Gone = true },
		-- The shade lets no light up there.
		BeamA = { Like = "Wood", Color = Color.Black, Gone = true },
		BeamB = { Like = "Wood", Color = Color.Black, Gone = true },
		Rose = { Like = "Wood", Color = Color.Black, Gone = true },
		RoseCap = { Like = "Metal", Color = Color.Black, Gone = true },
		-- red leather on the walls, between mahogany
		Wainscot = { Like = "Wood", Color = Color.fromRGB(110, 12, 12), Rough = 1.7, Metal = 0, Relief = 1.4 },
		Head = { Like = "Brick", Color = Color.fromRGB(120, 12, 14), Tile = 1, Rough = 2, Metal = 0 },
		Panel = { Like = "Pebble", Color = Color.fromRGB(150, 14, 16), Tile = 0.6, Metal = 0, Relief = 0.4 },
		Post = { Like = "Wood", Color = Color.fromRGB(84, 40, 30), Rough = 1.7, Metal = 0, Relief = 1.4 },
		Corner = { Like = "Wood", Color = Color.fromRGB(48, 23, 17), Rough = 1.7, Metal = 0, Relief = 1.4 },
		Dado = { Like = "Wood", Color = Color.fromRGB(64, 31, 24), Rough = 1.7, Metal = 0, Relief = 1.4 },
		Lintel = { Like = "Wood", Color = Color.fromRGB(64, 31, 24), Rough = 1.7, Metal = 0, Relief = 1.4 },
		Cap = { Like = "Wood", Color = Color.fromRGB(64, 31, 24), Rough = 1.7, Metal = 0, Relief = 1.4 },
		Crown = { Like = "Wood", Color = Color.fromRGB(54, 26, 20), Rough = 1.7, Metal = 0, Relief = 1.4 },
		Foot = { Like = "Wood", Color = Color.fromRGB(54, 26, 20), Rough = 1.7, Metal = 0, Relief = 1.4 },
		Skirting = { Like = "Wood", Color = Color.fromRGB(44, 20, 15), Rough = 1.7, Metal = 0, Relief = 1.4 },
		Sill = { Like = "Wood", Color = Color.fromRGB(28, 13, 10), Rough = 1.7, Metal = 0, Relief = 1.4 },
		-- the tables
		Felt = { Like = "Brick", Color = Color.fromRGB(0, 54, 34), Tile = 0.28, Rough = 2, Metal = 0, Relief = 0.5 },
		Leather = { Like = "Pebble", Color = Color.fromRGB(34, 5, 6), Tile = 0.35, Metal = 0, Relief = 0.3 },
		Rug = { Like = "Brick", Color = Color.fromRGB(222, 70, 60), Tile = 0.4, Rough = 2, Metal = 0, Relief = 0.6 },
	},
	Tables = {
		Small = {
			Part = "Map/Rooms/Den/Small",
			Shadow = { Color = Color.fromRGB(38, 5, 4), Wide = 9 }, -- they stand on red carpets, and the borders of those stay in the light
			Wood = {
				{ Min = Vector3.new(-3.3, 1.18, -3.3), Max = Vector3.new(3.3, 1.475, 3.3), Rake = 0, Round = 4.36 }, -- the top with its round corners
				Blocks.Box(Vector3.new(-2.66, 0.837, 2.52), Vector3.new(2.66, 1.18, 2.66)), -- the frame under it
				Blocks.Box(Vector3.new(-2.66, 0.837, -2.66), Vector3.new(2.66, 1.18, -2.52)),
				Blocks.Box(Vector3.new(2.52, 0.837, -2.52), Vector3.new(2.66, 1.18, 2.52)),
				Blocks.Box(Vector3.new(-2.66, 0.837, -2.52), Vector3.new(-2.52, 1.18, 2.52)),
				Blocks.Box(Vector3.new(2.2, 0.2, 2.2), Vector3.new(2.77, 1.18, 2.77)), -- the knees of the legs
				Blocks.Box(Vector3.new(-2.77, 0.2, 2.2), Vector3.new(-2.2, 1.18, 2.77)),
				Blocks.Box(Vector3.new(2.2, 0.2, -2.77), Vector3.new(2.77, 1.18, -2.2)),
				Blocks.Box(Vector3.new(-2.77, 0.2, -2.77), Vector3.new(-2.2, 1.18, -2.2)),
				Blocks.Legs(2.5, 0.27, 0.2),
			},
		},
		Middle = {
			Part = "Map/Rooms/Den/Middle",
			Shadow = { Color = Color.fromRGB(73, 17, 13), Wide = 19 },
			Wood = {
				Blocks.Disc(5.23, 1.09, 1.475), -- the top, the bulge of the leather, what carries both
				Blocks.Disc(5.5, 1.09, 1.34),
				Blocks.Disc(4.6, 0.77, 1.09),
				Blocks.Disc(0.82, -0.4, 0.77), -- the column and its foot
				Blocks.Disc(1.05, -1.235, -0.4),
				Blocks.Box(Vector3.new(-1.95, -1.08, -0.24), Vector3.new(1.95, -0.62, 0.24)), -- the four legs
				Blocks.Box(Vector3.new(-0.24, -1.08, -1.95), Vector3.new(0.24, -0.62, 1.95)),
				Blocks.Box(Vector3.new(-2.6, -1.28, -0.2), Vector3.new(2.6, -0.94, 0.2)),
				Blocks.Box(Vector3.new(-0.2, -1.28, -2.6), Vector3.new(0.2, -0.94, 2.6)),
				Blocks.Box(Vector3.new(2.35, -1.475, -0.19), Vector3.new(3.42, -1.21, 0.19)),
				Blocks.Box(Vector3.new(-3.42, -1.475, -0.19), Vector3.new(-2.35, -1.21, 0.19)),
				Blocks.Box(Vector3.new(-0.19, -1.475, 2.35), Vector3.new(0.19, -1.21, 3.42)),
				Blocks.Box(Vector3.new(-0.19, -1.475, -3.42), Vector3.new(0.19, -1.21, -2.35)),
			},
		},
		Big = {
			Part = "Map/Rooms/Den/Big",
			Shadow = { Color = Color.fromRGB(101, 27, 22), Wide = 28 },
			Wood = {
				Blocks.Disc(9.98, 1.09, 1.475), -- the top, the bulge of the leather, what carries both
				Blocks.Disc(10.25, 1.09, 1.34),
				Blocks.Disc(6, 0.77, 1.09),
				Blocks.Disc(2.65, 0.42, 0.77), -- the drum and its foot
				Blocks.Disc(2.28, -1.06, 0.42),
				Blocks.Disc(3.13, -1.475, -1.06),
			},
		},
	},
	Lamp = { Tint = Color.new(1, 0.92, 0.76), Strong = 1 },
}

return Den
