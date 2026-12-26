--!strict
-- Under the house: brick, damp concrete and old iron.
local Blocks = require("@scripts/shared/Blocks")
local Types = require("@scripts/shared/Types")

local Cellar: Types.Room = {
	Key = "Cellar",
	Clothes = {
		Floor = { Like = "Marble", Color = Color.fromRGB(102, 96, 94), Tile = 12, Relief = 2.4, Dull = 0.6 },
		Wet = { Like = "Slate", Color = Color.fromRGB(20, 18, 16), Tile = 10, Rough = 0.3, Relief = 0.5 },
		Rim = { Like = "Rust", Color = Color.fromRGB(8, 7, 6) },
		Lid = { Like = "Rust", Color = Color.fromRGB(130, 118, 110) },
		FieldOuter = { Like = "Marble", Color = Color.Black, Gone = true },
		FieldInner = { Like = "Marble", Color = Color.Black, Gone = true },
		RingDark = { Like = "Marble", Color = Color.Black, Gone = true },
		RingBrass = { Like = "Marble", Color = Color.Black, Gone = true },
		Wainscot = { Like = "Brick", Color = Color.fromRGB(168, 104, 84) },
		Head = { Like = "Brick", Color = Color.fromRGB(168, 104, 84) },
		Corner = { Like = "Concrete", Color = Color.fromRGB(66, 62, 58) },
		Panel = { Like = "Brick", Color = Color.Black, Gone = true },
		Crown = { Like = "Brick", Color = Color.Black, Gone = true },
		Skirting = { Like = "Concrete", Color = Color.fromRGB(128, 122, 114) },
		Dado = { Like = "Concrete", Color = Color.fromRGB(150, 142, 133) },
		Post = { Like = "Rust", Color = Color.fromRGB(176, 156, 138), Tile = 8, Metal = 0, Relief = 0.8 },
		Foot = { Like = "Rust", Color = Color.fromRGB(176, 156, 138), Tile = 8, Metal = 0, Relief = 0.8 },
		Cap = { Like = "Rust", Color = Color.fromRGB(176, 156, 138), Tile = 8, Metal = 0, Relief = 0.8 },
		Lintel = { Like = "Rust", Color = Color.fromRGB(176, 156, 138), Tile = 8, Metal = 0, Relief = 0.8 },
		FilletLow = { Like = "Rust", Color = Color.fromRGB(176, 156, 138), Tile = 8, Metal = 0, Relief = 0.8 },
		FilletHigh = { Like = "Rust", Color = Color.fromRGB(176, 156, 138), Tile = 8, Metal = 0, Relief = 0.8 },
		BeamA = { Like = "WoodPlanks", Color = Color.fromRGB(66, 47, 31), Tile = 7, Metal = 1, Relief = 2, Dull = 0.75 },
		BeamB = { Like = "Wood", Color = Color.Black, Gone = true },
		Rose = { Like = "Rust", Color = Color.fromRGB(16, 14, 13) },
		RoseCap = { Like = "Rust", Color = Color.fromRGB(16, 14, 13) },
		Hoop = { Like = "Rust", Color = Color.fromRGB(62, 58, 56) },
		Strap = { Like = "Rust", Color = Color.fromRGB(62, 58, 56) },
		Plate = { Like = "Rust", Color = Color.fromRGB(46, 43, 42) },
		Iron = { Like = "Rust", Color = Color.fromRGB(62, 58, 56) },
		Cage = { Like = "Rust", Color = Color.fromRGB(12, 10, 8), Metal = 0 },
		Pipe = { Like = "Rust", Color = Color.fromRGB(50, 47, 46) },
		Bend = { Like = "Rust", Color = Color.fromRGB(50, 47, 46) },
		Joint = { Like = "Rust", Color = Color.fromRGB(42, 39, 38) },
		Tank = { Like = "Rust", Color = Color.fromRGB(44, 42, 42) },
		End = { Like = "Rust", Color = Color.fromRGB(44, 42, 42) },
		Hatch = { Like = "Rust", Color = Color.fromRGB(50, 47, 46) },
		Hanger = { Like = "Rust", Color = Color.fromRGB(42, 39, 38) },
		Valve = { Like = "Rust", Color = Color.fromRGB(42, 39, 38) },
		Flange = { Like = "Rust", Color = Color.fromRGB(50, 47, 46) },
		Stem = { Like = "Rust", Color = Color.fromRGB(50, 47, 46) },
		Handle = { Like = "Rust", Color = Color.fromRGB(50, 40, 37) },
	},
	Tables = {
		Small = { -- a workbench: planks on a frame and legs of iron
			Part = "Map/Rooms/Cellar/Small",
			Wood = {
				Blocks.Box(Vector3.new(-3.3, 1.175, -3.3), Vector3.new(3.3, 1.475, 3.3)),
				Blocks.Box(Vector3.new(-2.86, 0.745, 2.6), Vector3.new(2.86, 1.175, 2.86)),
				Blocks.Box(Vector3.new(-2.86, 0.745, -2.86), Vector3.new(2.86, 1.175, -2.6)),
				Blocks.Box(Vector3.new(2.6, 0.745, -2.6), Vector3.new(2.86, 1.175, 2.6)),
				Blocks.Box(Vector3.new(-2.86, 0.745, -2.6), Vector3.new(-2.6, 1.175, 2.6)),
				-- the plates in its corners, two at every leg
				Blocks.Box(Vector3.new(1.85, 0.33, 2.77), Vector3.new(2.44, 0.745, 2.86)),
				Blocks.Box(Vector3.new(2.77, 0.33, 1.85), Vector3.new(2.86, 0.745, 2.44)),
				Blocks.Box(Vector3.new(-2.44, 0.33, 2.77), Vector3.new(-1.85, 0.745, 2.86)),
				Blocks.Box(Vector3.new(-2.86, 0.33, 1.85), Vector3.new(-2.77, 0.745, 2.44)),
				Blocks.Box(Vector3.new(1.85, 0.33, -2.86), Vector3.new(2.44, 0.745, -2.77)),
				Blocks.Box(Vector3.new(2.77, 0.33, -2.44), Vector3.new(2.86, 0.745, -1.85)),
				Blocks.Box(Vector3.new(-2.44, 0.33, -2.86), Vector3.new(-1.85, 0.745, -2.77)),
				Blocks.Box(Vector3.new(-2.86, 0.33, -2.44), Vector3.new(-2.77, 0.745, -1.85)),
				Blocks.Legs(2.86, 0.42, 0.745),
			},
		},
		Middle = { -- a cable drum: its upper end, the drum with a few turns of cable, its lower end
			Part = "Map/Rooms/Cellar/Middle",
			Wood = { Blocks.Disc(5.5, 1.085, 1.475), Blocks.Disc(2.55, -1.075, 1.085), Blocks.Disc(5.2, -1.475, -1.075) },
			Shadow = { Color = Color.fromRGB(32, 30, 29), Wide = 17.4 }, -- it ends before the drain
		},
		Big = { -- planks in a hoop, two beams under them, and under each beam two barrels
			Part = "Map/Rooms/Cellar/Big",
			Wood = {
				Blocks.Disc(10.25, 1.015, 1.475),
				Blocks.Box(Vector3.new(-5.32, 0.555, -8.2), Vector3.new(-4.48, 1.015, 8.2)),
				Blocks.Box(Vector3.new(4.48, 0.555, -8.2), Vector3.new(5.32, 1.015, 8.2)),
				Blocks.Box(Vector3.new(-5.77, -1.475, 4.13), Vector3.new(-4.03, 0.555, 5.87)),
				Blocks.Box(Vector3.new(4.03, -1.475, 4.13), Vector3.new(5.77, 0.555, 5.87)),
				Blocks.Box(Vector3.new(-5.77, -1.475, -5.87), Vector3.new(-4.03, 0.555, -4.13)),
				Blocks.Box(Vector3.new(4.03, -1.475, -5.87), Vector3.new(5.77, 0.555, -4.13)),
			},
			Shadow = { Color = Color.fromRGB(42, 39, 38), Wide = 31 },
		},
	},
	Lamp = { Strong = 1 },
}

return Cellar
