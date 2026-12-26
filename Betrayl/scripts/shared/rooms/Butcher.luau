--!strict
-- Where meat was cut: dirty white tiles, steel and hooks.
local Blocks = require("@scripts/shared/Blocks")
local Types = require("@scripts/shared/Types")

local Butcher: Types.Room = {
	Key = "Butcher",
	Clothes = {
		-- the wet floor, in one piece
		Floor = { Like = "Slate", Color = Color.fromRGB(140, 144, 141), Tile = 9, Rough = 0.45, Relief = 1.6 },
		FieldOuter = { Like = "Slate", Color = Color.Black, Gone = true },
		FieldInner = { Like = "Slate", Color = Color.Black, Gone = true },
		RingDark = { Like = "Slate", Color = Color.Black, Gone = true },
		RingBrass = { Like = "Slate", Color = Color.Black, Gone = true },
		Kerb = { Like = "Slate", Color = Color.fromRGB(170, 174, 168), Rough = 0.6 },
		Water = { Like = "Slate", Color = Color.fromRGB(76, 80, 78), Tile = 9, Rough = 0.1, Relief = 0.12 },
		Gutter = { Like = "Slate", Color = Color.fromRGB(58, 61, 60), Rough = 0.35, Relief = 0.6 },
		-- tiles below and above the glass, and steel that holds it
		Wainscot = { Like = "Marble", Color = Color.fromRGB(115, 118, 111), Tile = 4, Rough = 0.35, Relief = 0.5 },
		Head = { Like = "Marble", Color = Color.fromRGB(62, 64, 60), Tile = 4, Rough = 0.35, Relief = 0.5 }, -- it hangs right before the eyes of whoever watches
		Corner = { Like = "Marble", Color = Color.fromRGB(115, 118, 111), Tile = 4, Rough = 0.35, Relief = 0.5 },
		Sill = { Like = "Metal", Color = Color.fromRGB(120, 124, 122), Metal = 0.5 },
		Skirting = { Like = "Concrete", Color = Color.fromRGB(60, 62, 60) },
		Post = { Like = "Metal", Color = Color.fromRGB(74, 77, 78), Metal = 0.6 },
		Foot = { Like = "Metal", Color = Color.fromRGB(74, 77, 78), Metal = 0.6 },
		Cap = { Like = "Metal", Color = Color.fromRGB(74, 77, 78), Metal = 0.6 },
		Lintel = { Like = "Metal", Color = Color.fromRGB(120, 124, 122), Metal = 0.5 },
		Crown = { Like = "Metal", Color = Color.fromRGB(74, 77, 78), Metal = 0.6 },
		Panel = { Like = "Metal", Color = Color.Black, Gone = true },
		Dado = { Like = "Metal", Color = Color.Black, Gone = true },
		FilletLow = { Like = "Metal", Color = Color.Black, Gone = true },
		FilletHigh = { Like = "Metal", Color = Color.Black, Gone = true },
		BeamA = { Like = "Rust", Color = Color.fromRGB(46, 48, 48), Rough = 4, Metal = 0 },
		BeamB = { Like = "Rust", Color = Color.fromRGB(46, 48, 48), Rough = 4, Metal = 0 },
		Rose = { Like = "Metal", Color = Color.fromRGB(30, 31, 32) },
		RoseCap = { Like = "Metal", Color = Color.fromRGB(30, 31, 32) },
		Shade = { Like = "SmoothPlastic", Color = Color.fromRGB(4, 6, 5), Metal = 0.8 },
		ShadeRim = { Like = "SmoothPlastic", Color = Color.fromRGB(4, 6, 5), Metal = 0.8 },
		ShadeNeck = { Like = "SmoothPlastic", Color = Color.fromRGB(8, 9, 9) },
		-- the tables: steel, zinc, and what lies under both
		Middle = { Like = "SmoothPlastic", Color = Color.fromRGB(85, 81, 96), Rough = 0.62, Metal = 0.85 },
		Big = { Like = "Slate", Color = Color.fromRGB(66, 63, 75), Tile = 14, Rough = 0.6, Metal = 0.7, Relief = 0.25 },
		Hoop = { Like = "Concrete", Color = Color.fromRGB(22, 23, 24), Rough = 0.7, Metal = 0.5 },
		Stain = { Like = "Rust", Color = Color.fromRGB(50, 40, 36), Tile = 3, Rough = 2, Metal = 0, Relief = 0.4 },
		Drain = { Like = "SmoothPlastic", Color = Color.fromRGB(2, 2, 2) },
		Trough = { Like = "Marble", Color = Color.fromRGB(110, 113, 107), Rough = 0.6 },
		Basin = { Like = "SmoothPlastic", Color = Color.fromRGB(5, 6, 6), Rough = 0.4 },
		Bin = { Like = "Metal", Color = Color.fromRGB(66, 70, 71), Metal = 0.4 },
		Lid = { Like = "Metal", Color = Color.fromRGB(104, 108, 108), Metal = 0.4 },
		Bench = { Like = "Wood", Color = Color.fromRGB(74, 58, 44) },
		Trestle = { Like = "Wood", Color = Color.fromRGB(58, 45, 34) },
		Stump = { Like = "Wood", Color = Color.fromRGB(96, 74, 55) },
		Leg = { Like = "Metal", Color = Color.fromRGB(30, 31, 32) },
	},
	Tables = {
		Small = {
			Part = "Map/Rooms/Butcher/Small",
			Wood = {
				Blocks.Box(Vector3.new(-3.12, 1.05, -3.12), Vector3.new(3.12, 1.475, 3.12)), -- the block, as far as it is flat
				Blocks.Box(Vector3.new(-3.3, 1.05, -3.02), Vector3.new(3.3, 1.36, 3.02)), -- its worn edge with the iron around it, without the corners
				Blocks.Box(Vector3.new(-3.02, 1.05, -3.3), Vector3.new(3.02, 1.36, 3.3)),
				Blocks.Box(Vector3.new(-2.9, 0.105, -2.9), Vector3.new(2.9, 1.05, 2.9)), -- and below the iron
				Blocks.Legs(2.88, 0.72, 0.145),
			},
			Shadow = { Color = Color.fromRGB(13, 15, 14), Wide = 9 }, -- the stone is grey, not brown
		},
		Middle = { -- the plate with its rim, what holds it, the column and the foot
			Part = "Map/Rooms/Butcher/Middle",
			Wood = { Blocks.Disc(5.5, 1.165, 1.475), Blocks.Disc(1.2, 0.885, 1.165), Blocks.Disc(0.7, -0.675, 0.885), Blocks.Disc(2.4, -1.475, -1.145) },
			Shadow = { Color = Color.fromRGB(28, 31, 30), Wide = 17.4 },
		},
		Big = { -- the hoop with its sheets, and the drum
			Part = "Map/Rooms/Butcher/Big",
			Wood = { Blocks.Disc(10.25, 1.095, 1.475), Blocks.Disc(3.06, -1.475, 1.095) },
			Shadow = { Color = Color.fromRGB(38, 42, 41), Wide = 31 }, -- it ends before the gutters
		},
	},
	Lamp = { Tint = Color.new(0.9, 0.97, 0.86), Strong = 1 },
}

return Butcher
