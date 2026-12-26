--!strict
-- Everything there is to own, what it is called and how likely it is in its crate. And what a crate costs. Every number of all that stands here,
-- once: the server draws with the chances that the screen shows.
local Arsenal = require("@scripts/shared/Arsenal")

export type Kind = "Knife" | "Gun" | "Chair"
-- Id: the name in the saved bags, never change it. Name: on the screen. Group: with which others it stands together, see Groups. Chance in percent, in
-- the crate of its group; 0 is what only a VIP has, and is never traded.
export type Thing = { Id: string, Kind: Kind, Look: string, Name: string, Group: string, Chance: number }
export type Group = { Key: string, Word: string, Crate: string }
type Row = { Look: string?, Name: string, Knife: number?, Gun: number?, Chair: number? }

-- One column for each crate, and each has to give 100. Where there is no number, there is no such thing.
local Looks: { Row } = {
	{ Name = "Brick", Knife = 11, Gun = 11, Chair = 14 },
	{ Name = "Grass", Knife = 11, Gun = 11, Chair = 14 },
	{ Name = "Sand", Knife = 11, Gun = 11, Chair = 14 },
	{ Name = "Snow", Knife = 10, Gun = 10, Chair = 12 },
	{ Name = "Rust", Knife = 10, Gun = 10, Chair = 12 },
	{ Name = "Metal", Knife = 9, Gun = 9, Chair = 10 },
	{ Name = "Marble", Knife = 8, Gun = 8, Chair = 8 },
	{ Name = "Bone", Knife = 6, Gun = 6, Chair = 6 },
	{ Name = "Cleaver", Knife = 5 },
	{ Name = "Snubnose", Gun = 5 },
	{ Name = "Crystal", Knife = 4, Gun = 4, Chair = 4 },
	{ Name = "Razor", Knife = 4 },
	{ Name = "Cowboy", Gun = 4 },
	{ Name = "Toxic", Knife = 3, Gun = 3, Chair = 2 },
	{ Name = "Dagger", Knife = 3 },
	{ Name = "Magnum", Gun = 3 },
	{ Name = "Lava", Knife = 2, Gun = 2, Chair = 2 },
	{ Name = "Galaxy", Knife = 2, Gun = 2, Chair = 2 },
	{ Name = "Karambit", Knife = 1 },
	{ Name = "Golden", Gun = 1 },
	{ Look = "Vip", Name = "Gentleman", Knife = 0, Gun = 0, Chair = 0 },
}
-- Christmas 2026: one crate for all three kinds, so everything here together has to give 100.
local Christmas: { Row } = {
	{ Look = "Candy", Name = "Candy Cane", Knife = 11, Gun = 11, Chair = 11 },
	{ Look = "Ginger", Name = "Gingerbread", Knife = 10, Gun = 10, Chair = 10 },
	{ Name = "Wrapped", Knife = 7, Gun = 7, Chair = 7 },
	{ Name = "Lights", Knife = 3, Gun = 3, Chair = 3 },
	{ Name = "Icicle", Knife = 3 },
	{ Name = "Nutcracker", Gun = 2 },
	{ Name = "Krampus", Chair = 2 },
}

local Skins = {
	-- By number, as they stand on the shelf: first all knives, then all guns, then all chairs. A message names a thing by its number, and a list of as
	-- many numbers says how many of each.
	Things = {} :: { Thing },
	Kinds = { "Knife", "Gun", "Chair" } :: { Kind },
	-- What stands together on the pages, and the crate it comes out of. The first three are the kinds.
	Groups = {
		{ Key = "Knife", Word = "Knives", Crate = "Knife crate" },
		{ Key = "Gun", Word = "Guns", Crate = "Gun crate" },
		{ Key = "Chair", Word = "Chairs", Crate = "Chair crate" },
		{ Key = "Christmas", Word = "Christmas", Crate = "Christmas 2026" },
	} :: { Group },
	-- The crates that the shop has. Take one out, and it is not sold any more: what people have from it stays theirs, to wear and to swap.
	Sold = { "Knife", "Gun", "Chair", "Christmas" },
	Crate = 100, -- coins for any of them, and nothing else can be had for coins
	-- For a finished game everybody gets Game coins and one more for each person at the table, winners Won times that: about five games for a crate.
	-- And Head more for every kill by a headshot, which only a thrown knife can do: a shot of the gun always hits the body.
	Game = 10,
	Won = 2,
	Head = 10,
	-- What Luduvo's website sells, by the number of the product: packs of so many coins, and VIP.
	Packs = { [7252] = 50, [7253] = 100, [7353] = 200, [7508] = 250, [7507] = 500, [7509] = 1000 } :: { [number]: number },
	Vip = 7254,
	-- What the buttons say these cost, in Lunes. No script can ask Luduvo for that, so a price that changes there has to be changed here too. Nobody
	-- pays what stands here: before anything is bought, Luduvo's own window shows the real price.
	Prices = { [7252] = 20, [7253] = 40, [7353] = 80, [7508] = 100, [7507] = 200, [7509] = 400, [7254] = 150 } :: { [number]: number },
	Welcome = 300, -- coins that come with VIP, once
	More = 1.5, -- a VIP's coins for a game
	-- The cell of the skin pictures with the pattern of a look, counted row by row: every eight are on a pair of pictures of their own.
	Names = {
		Brick = 1,
		Crystal = 2,
		Grass = 3,
		Lava = 4,
		Metal = 5,
		Sand = 6,
		Snow = 7,
		Vip = 8,
		Rust = 9,
		Marble = 10,
		Bone = 11,
		Toxic = 12,
		Galaxy = 13,
		Candy = 17,
		Ginger = 18,
		Wrapped = 19,
		Lights = 20,
	} :: { [string]: number },
	-- These cells are no patterns: there lie the pictures of what has a shape of its own.
	Own = {
		Cleaver = 14,
		Razor = 14,
		Dagger = 14,
		Karambit = 14,
		Snubnose = 15,
		Cowboy = 15,
		Magnum = 15,
		Golden = 15,
		Icicle = 21,
		Nutcracker = 21,
		Krampus = 22,
	} :: { [string]: number },
	Wrap = 23, -- and here that of the Christmas crate
	Shining = { "Crystal", "Lava", "Toxic", "Galaxy", "Vip", "Lights" }, -- seen by their own light
	-- By material: what has a model of its own. It is held the same way as the ordinary one and its point or muzzle is at the same place.
	Models = {
		KnifeVip = "assets/gent_knife.glb",
		LaidVip = "assets/gent_knife.glb",
		ChairVip = "assets/gent_chair.glb",
		KnifeCleaver = "assets/cleaver.glb",
		KnifeRazor = "assets/razor.glb",
		KnifeDagger = "assets/dagger.glb",
		KnifeKarambit = "assets/karambit.glb",
		GunSnubnose = "assets/snubnose.glb",
		GunCowboy = "assets/cowboy.glb",
		GunMagnum = "assets/magnum.glb",
		GunGolden = "assets/golden.glb",
		KnifeIcicle = "assets/icicle.glb",
		GunNutcracker = "assets/nutcracker.glb",
		ChairKrampus = "assets/krampus.glb",
	} :: { [string]: string },
	-- And where something is on them that the game has to know, if that is not where it is on the ordinary one: the muzzle of a gun, and the edge of a
	-- blade with the thin light on it (its middle, how steeply it runs in degrees, and how long it is).
	Tips = {
		GunSnubnose = Vector3.new(0, 0.378, -0.378),
		GunCowboy = Vector3.new(0, 0.378, -1.044),
		GunMagnum = Vector3.new(0, 0.378, -1.016),
	} :: { [string]: Vector3 },
	Edges = {
		KnifeCleaver = { At = Vector3.new(0, -0.462, -0.55), Pitch = -1.2, Long = 0.86 },
		KnifeRazor = { At = Vector3.new(0, -0.251, -0.71), Pitch = -0.5, Long = 0.7 },
		KnifeDagger = { At = Vector3.new(0, -0.082, -0.36), Pitch = 2.6, Long = 0.96 },
		KnifeKarambit = { At = Vector3.new(0, -0.012, -0.56), Pitch = 0, Long = 0.46 },
		KnifeIcicle = { At = Vector3.new(-0.003, -0.07, -0.64), Pitch = 4.4, Long = 0.6 },
	} :: { [string]: { At: Vector3, Pitch: number, Long: number } },
}

for _, Group in Skins.Groups do
	local Sum, Whole = 0, Group.Key == "Christmas"
	for _, Kind in if Whole then Skins.Kinds else { Group.Key :: Kind } do
		for _, L in if Whole then Christmas else Looks do
			local Look, Chance = L.Look or L.Name, (L :: any)[Kind]
			if Chance then
				table.insert(Skins.Things, { Id = Look .. Kind, Kind = Kind, Look = Look, Name = L.Name, Group = Group.Key, Chance = Chance })
				Sum += Chance
			end
		end
	end
	assert(Sum == 100, `the chances in the {Group.Crate} add up to {Sum}, not to 100`)
end

-- What somebody gets for coins that they earn in a game.
function Skins.Worth(Coins: number, Vip: boolean?): number
	return if Vip then math.ceil(Coins * Skins.More) else Coins
end

-- What is in the crate of this group. Roll is math.random(100), drawn on the server.
function Skins.Draw(Group: string, Roll: number): Thing
	for _, T in Skins.Things do
		if T.Group == Group then
			Roll -= T.Chance
			if Roll <= 0 then
				return T
			end
		end
	end
	error("a roll goes from 1 to 100")
end

-- The material of a thing in this look, made by server/Finish. Without a look it is the plain wood and steel of the room. Laid is a knife on the
-- table: in the dark client/LampView makes the ones in a hand greyer.
function Skins.Of(Kind: Kind | "Laid", Look: string?): string
	if not Look or not (Skins.Names[Look] or Skins.Own[Look]) then
		return Arsenal.Paint
	end
	return (if Kind == "Laid" and not table.find(Skins.Shining, Look) then "Knife" else Kind) .. Look
end

-- What a thing is called in a sentence: "Lava knife", but only "Cleaver".
function Skins.Called(T: Thing): string
	return if Skins.Own[T.Look] and T.Kind == "Knife" then T.Name else `{T.Name} {string.lower(T.Kind)}`
end

function Skins.Shines(Part: Entity): boolean
	local Name = Part.Material
	for _, Look in Skins.Shining do
		if Name and string.sub(Name, -#Look) == Look then
			return true
		end
	end
	return false
end

return Skins
