--!strict
-- Everything there is to own, buy and swap, in one box with a page for each: Inventory, Shop and Trade. The last page is what every update brought.
-- While two people trade there is their table instead. The inventory has only what somebody owns, and the shop only what there is to get.
-- A page has three columns: on the left what there is to choose from, each with a picture, in the middle the cards, and on the right what one has on
-- or can get. The colour of the strip on a card says how rare the thing is. Nothing has a line around it, and what cannot be done now is dim.
-- Outside the box are only the words that open it, the coins, and whoever wants to trade.
local Boxes = require("@scripts/client/Box.client")
local Changes = require("@scripts/client/Changes.client")
local Coin = require("@scripts/client/Coin.client")
local Face = require("@scripts/client/Face.client")
local Guide = require("@scripts/client/Guide.client")
local Hud = require("@scripts/client/Hud.client")
local Msg = require("@scripts/shared/Net")
local Names = require("@scripts/shared/Names")
local Pill = require("@scripts/client/Pill.client")
local Search = require("@scripts/client/Search.client")
local Sfx = require("@scripts/client/Sfx.client")
local Shelf = require("@scripts/client/Shelf.client")
local Skins = require("@scripts/shared/Skins")
local State = require("@scripts/client/State.client")
local Talk = require("@scripts/client/Talk.client")
local Type = require("@scripts/client/Type.client")
local View = require("@scripts/client/View.client")

type Page = "Inventory" | "Shop" | "Trade" | "Changelog"
type Mode = "Shut" | Page | "Deal"
type Word = Pill.Word
type Pack = { Product: number, N: number, Look: Coin.Look, Size: number } -- so many coins, and the heap that lies on its card
type Rooms = { [Shelf.Place]: Shelf.Room }

local Bag = {}
local Box = Boxes.New("Bag")
Box.Wide, Box.Tall, Box.Most = 1240, 660, 1.2 -- as high as a window with 720 lines has room for

-- Outside the box.
local MARGIN, FOOT = 30, 28 -- from the edges of the screen to the words
local ROW, GAP = 46, 10 -- from one line of words to the next, and between two words
local APART = 50 -- at least, between the words in the middle and the corner
-- Inside, in its own units.
local EDGE = 18 -- room at its sides
local HEAD = 56 -- the line with the names of the pages
local FIRST = HEAD + 8 -- where a page begins
local DEEP = Box.Tall - EDGE - FIRST -- and how high it is
local BETWEEN = 12 -- two cards or fields
local APIECE = 16 -- two columns
local TILES, SIDE = 116, 224 -- how wide the left column is, and the right one
local MAIN, ASIDE = EDGE + TILES + APIECE, Box.Wide - EDGE - SIDE -- where the middle one begins, and the right one
local WIDE = ASIDE - APIECE - MAIN -- the middle one
local TILE = (DEEP - 5 * BETWEEN) / 6 -- how high a tile is: six have room
local LEFT: Shelf.Room = { X = EDGE, Y = FIRST, Wide = TILES, Tall = DEEP }
local RIGHT: Shelf.Room = { X = ASIDE, Y = FIRST, Wide = SIDE, Tall = DEEP }
-- In the right column of the shop: the name, the thing, and at the foot of it the price, the button and what is missing.
local TITLE, STAND, PRICE, PRESS, LACK = FIRST + 36, FIRST + 306, FIRST + 466, FIRST + 515, FIRST + 556
local LEAST = 150 -- how wide that button is

-- The strip on a card: at this chance and above it has that colour. The last one is for what only a VIP has.
local RARE: { { Least: number, Tint: Color } } = {
	{ Least = 9, Tint = Color.fromRGB(64, 58, 50) },
	{ Least = 6, Tint = Color.fromRGB(50, 70, 48) },
	{ Least = 3, Tint = Color.fromRGB(38, 66, 96) },
	{ Least = 2, Tint = Color.fromRGB(94, 42, 90) },
	{ Least = 1, Tint = Color.fromRGB(134, 28, 24) },
	{ Least = 0, Tint = Color.fromRGB(138, 100, 30) },
}
local PLAIN = RARE[1].Tint
local GREEN = Color.fromRGB(62, 160, 84) -- Christmas: its word and its crate
-- The heaps from the smallest pack to the largest.
local HEAPS: { { Look: Coin.Look, Size: number } } = {
	{ Look = "Star", Size = 74 },
	{ Look = "Heap", Size = 42 },
	{ Look = "Heap", Size = 52 },
	{ Look = "Pile", Size = 45 },
	{ Look = "Hill", Size = 46 },
	{ Look = "Hoard", Size = 48 },
}
local HEAD_STYLE: Boxes.Style, SMALL: Boxes.Style = { Size = 22, Opacity = 0.95 }, { Size = 16, Opacity = 0.65 }

local LONGEST = 150 -- of a name; a longer one is cut
local ASKING, REST = 20, 120 -- seconds a question stands, and nobody who got a "No" can ask again
local PATIENCE = 10 -- seconds to wait for the server, which may have to wait for the store
local LAST = 5 -- seconds before a game: Luduvo's window would lie over it, and no script can close that

local Root: Entity
local Group: Entity
local Gain: Type.Label -- the coins that came in
local Lefts: { Pill.Pill } = {} -- the words in the middle
local Rights: { Pill.Pill } = {} -- and in the corner

local Mode: Mode = "Shut"
local Set = "Knife" -- which things of the inventory are in the middle, and which crate in the shop
local Stall: "Crate" | "Coins" | "VIP" = "Crate" -- what the shop shows
local Query = "" -- what somebody is looking for, in small letters
local Fresh: { [number]: boolean } = {} -- what has come in since somebody last looked
local Prize = 0 -- the thing that has just come out of the crate
local Seen = 0 -- when somebody can see what it is: not before that does the box say it
local Known: { number }? = nil -- how many of each there were in the last message
local Opening = false -- a crate, and the server has not answered yet
local Swapped = false -- a trade is done, and nothing has come in since
local Waiting = 0 -- until when nothing can be asked for, because the server has not answered yet
local Coins = 0
local Gained = 0 -- until when it says how many came in
local Partner = "" -- the name of whoever trades
local Off = false -- the last trade came to nothing
local By: Entity? = nil -- who wants to trade
local Ends = 0 -- until when that question stands
local Asked: { [Entity]: number } = {} -- until when the own ones stand
local Refused: { [Entity]: number } = {}
local Next = 0 -- when to look at all of it again: some of the words depend on the time

local Arrange: () -> ()

local function Forget()
	Query = ""
	Search.Clear()
end

local function Go(To: Mode)
	if Mode == "Inventory" and To ~= "Inventory" then
		table.clear(Fresh)
	end
	if To ~= Mode then
		Prize, Off, Stall = 0, false, "Crate"
		Forget()
		for I in if To == "Inventory" then Fresh else {} do
			Set = Skins.Things[I].Group -- where there is something new to see
		end
	end
	if To == "Shut" and Mode ~= "Shut" then
		Shelf.Close()
	end
	Mode = To
	State.Bag = To ~= "Shut"
	Arrange()
end

local function To(Where: Mode): () -> ()
	return function()
		Go(Where)
	end
end

local function NameOf(Player: Entity): string
	return Gain:Short(Names.Of(Player), LONGEST)
end

local function Send(What: any, Data: any): () -> ()
	return function()
		Net.Send(What, Data)
	end
end

-- What all pages are made of ---------------------------------------------------------------------------

local function Sold(Group: string): boolean
	return table.find(Skins.Sold, Group) ~= nil
end

-- Whether that is knives, guns and chairs, like Christmas, and not only one of them.
local function Mixed(Group: string): boolean
	return table.find(Skins.Kinds, Group :: Skins.Kind) == nil
end

-- What the shop sells is on the pages, and what is not sold any more only for people who have some of it. A page of the shop has only what it sells.
local function Groups(): { Skins.Group }
	local Out = {}
	for _, G in Skins.Groups do
		local Here = Sold(G.Key)
		for I, T in if Here or Mode == "Shop" then {} else Skins.Things do
			Here = Here or (T.Group == G.Key and (State.Own.Have[I] or 0) > 0)
		end
		if Here then
			table.insert(Out, G)
		end
	end
	return Out
end

local function TintOf(Group: string): Color?
	return if Group == "Christmas" then GREEN else nil
end

local function Rare(T: Skins.Thing): Color
	for _, R in RARE do
		if T.Chance >= R.Least then
			return R.Tint
		end
	end
	return PLAIN
end

-- The left column: what there is to choose from. The open one is the light one.
type Tile = {
	Key: string,
	Word: string,
	Kind: Skins.Kind | "Crate" | nil,
	Look: string?,
	Heap: { Look: Coin.Look, Size: number }?,
	Tint: Color?,
	Open: boolean,
	New: boolean?,
	Do: () -> (),
}
local function Column(Cards: { Shelf.Card }, Tiles: { Tile }): Shelf.Room
	for I, T in Tiles do
		table.insert(Cards, {
			Key = `Tile{T.Key}`,
			In = "Left" :: Shelf.Place,
			Kind = T.Kind,
			Look = T.Look,
			Heap = T.Heap,
			X = EDGE,
			Y = FIRST + (I - 1) * (TILE + BETWEEN),
			Wide = TILES,
			Tall = TILE,
			High = if T.Kind == "Crate" then 37 else 50, -- what lies on a lid has to have room too
			Size = 15,
			Name = T.Word,
			Tint = T.Tint,
			Left = if T.New then "New" else nil,
			Lit = T.Open,
			Click = function()
				Forget()
				T.Do()
				Arrange()
			end,
		})
	end
	local Room = table.clone(LEFT)
	Room.Deep = #Tiles * (TILE + BETWEEN) - BETWEEN
	return Room
end

-- Knives, Guns, Chairs and Christmas. If something new lies on one that is not open, it says so.
local function Kinds(Cards: { Shelf.Card }): Shelf.Room
	local Tiles: { Tile } = {}
	for _, G in Groups() do
		local Open, New = Set == G.Key and Query == "", false
		for I in if Open or Mode ~= "Inventory" then {} else Fresh do
			New = New or Skins.Things[I].Group == G.Key
		end
		local Whole = Mixed(G.Key)
		table.insert(Tiles, {
			Key = G.Key,
			Word = G.Word,
			Kind = (if Whole then "Crate" else G.Key) :: Skins.Kind | "Crate",
			Look = if Whole then G.Key else "",
			Tint = TintOf(G.Key),
			Open = Open,
			New = New,
			Do = function()
				Set = G.Key
			end,
		})
	end
	return Column(Cards, Tiles)
end

-- So many cards side by side in a column that begins at X and is so wide, and so many rows in sight. What has no room can be scrolled to.
type Grid = { X: number, Across: number, Wide: number, Tall: number }
local function GridOf(X: number, Wide: number, Across: number, Down: number): Grid
	return { X = X, Across = Across, Wide = (Wide - (Across - 1) * BETWEEN) / Across, Tall = (DEEP - (Down - 1) * BETWEEN) / Down }
end

-- The upper left corner of card number I.
local function Place(G: Grid, I: number): (number, number)
	return G.X + (I - 1) % G.Across * (G.Wide + BETWEEN), FIRST + (I - 1) // G.Across * (G.Tall + BETWEEN)
end

local function RoomOf(G: Grid, Count: number, Page: string): Shelf.Room
	return {
		X = G.X,
		Y = FIRST,
		Wide = G.Across * (G.Wide + BETWEEN) - BETWEEN,
		Tall = DEEP,
		Deep = math.ceil(Count / G.Across) * (G.Tall + BETWEEN) - BETWEEN,
		Page = `{Mode} {Page}`,
	}
end

-- The things to show, by their numbers: those of the open tile, or all that have every word in them that somebody is looking for.
local function Found(Has: (number) -> boolean): { number }
	local Out: { number }, Here: { [string]: string } = {}, {}
	for _, G in Groups() do
		Here[G.Key] = G.Crate
	end
	for I, T in Skins.Things do
		local In = T.Group == Set
		if Query ~= "" then
			In = Here[T.Group] ~= nil
			local All = string.lower(`{T.Name} {T.Kind} {Here[T.Group]}`)
			for Word in string.gmatch(Query, "%S+") do
				In = In and string.find(All, Word, 1, true) ~= nil
			end
		end
		if In and Has(I) then
			table.insert(Out, I)
		end
	end
	return Out
end

-- In a column without anything in it.
local function Nothing(X: number, Wide: number, Text: string)
	Box.Text("Nothing", X + Wide / 2, FIRST + DEEP / 2, Text, { Size = 19, Align = "Center", Opacity = 0.65 })
end

-- Inventory --------------------------------------------------------------------------------------------

-- Puts a thing on, or takes it off if it is on.
local function Wear(I: number)
	local Own, Kind = State.Own :: any, Skins.Things[I].Kind
	Own[Kind] = if Own[Kind] == I then 0 else I
	Net.Send(Msg.Wear, { Thing = I })
	Sfx.Play(if Own[Kind] == I then "wear" else "tap")
	Arrange()
end

-- Number I of the things, or the plain one of this kind for 0: everybody has that. One click puts it on.
local function Mine(I: number, Kind: Skins.Kind): Shelf.Card
	local Own = State.Own
	local T: Skins.Thing? = Skins.Things[I]
	local Now, N = (Own :: any)[Kind] :: number, Own.Have[I] or 0
	local On = Now == I
	return {
		Key = if T then tostring(I) else `Plain{Kind}`,
		Kind = Kind,
		Look = if T then T.Look else "",
		X = 0,
		Y = 0,
		Wide = 0,
		Tall = 0,
		High = 122,
		Size = 16,
		Name = if T then T.Name else `Default {string.lower(Kind)}`,
		Strip = if T then Rare(T) else PLAIN,
		Point = if not On then "Equip" elseif T then "Unequip" else nil,
		Left = if Fresh[I] then "New" elseif N > 1 then `x{N}` else nil,
		Lit = On,
		Click = if On and not T
			then nil
			else function()
				Fresh[I] = nil
				Wear(if T then I else Now) -- nothing on is the plain one
			end,
	}
end

local function InventoryPage(): ({ Shelf.Card }, Rooms)
	local Own, Cards = State.Own, {} :: { Shelf.Card }
	local Left = Kinds(Cards)
	local All: { Shelf.Card } = if Mixed(Set) or Query ~= "" then {} else { Mine(0, Set :: Skins.Kind) }
	local List = Found(function(I)
		return (Own.Have[I] or 0) > 0
	end)
	for _, I in List do
		table.insert(All, Mine(I, Skins.Things[I].Kind))
	end
	local G = GridOf(MAIN, WIDE, 6, 3)
	for At, C in All do
		C.X, C.Y = Place(G, At)
		C.Wide, C.Tall = G.Wide, G.Tall
		table.insert(Cards, C)
	end
	if #All == 0 then
		Nothing(MAIN, WIDE, if Query == "" then "Nothing here yet" else "Nothing found")
	end
	-- On the right is what one has on. A click takes a skin off.
	local Tall = (DEEP - 2 * BETWEEN) / 3
	for N, Kind in Skins.Kinds do
		local C = Mine((Own :: any)[Kind], Kind)
		C.Key = `Worn{Kind}{(Own :: any)[Kind]}`
		C.In = "Right"
		C.X, C.Y = ASIDE, FIRST + (N - 1) * (Tall + BETWEEN)
		C.Wide, C.Tall = SIDE, Tall
		C.Lit, C.Left = nil, nil
		table.insert(Cards, C)
	end
	return Cards, { Left = Left, Middle = RoomOf(G, #All, Set .. Query), Right = RIGHT }
end

-- Shop -------------------------------------------------------------------------------------------------

local function PriceOf(Product: number): string
	local Lunes = Skins.Prices[Product]
	return if Lunes then `{Lunes} Lunes` else "Buy"
end

-- Luduvo's own window: it shows the price and asks. Only a click on one of these opens it, and not in the last moments before a game.
local function Shut(): boolean
	local Line = State.Line
	return State.Room.Phase == "Lobby" and not State.Me.SitOut and Line.Ends ~= 0 and Line.Ends - World.Clock.ServerTime <= LAST
end

local function Buy(Product: number, Money: boolean): () -> ()
	return function()
		State.Menu = true -- the mouse belongs to that window
		Marketplace.PromptPurchase(assert(Players.Local), Product, if Money then "Consumable" else "Durable")
	end
end

local function OpenCrate()
	Net.Send(Msg.Crate, { Group = Set })
	Waiting, Opening, Prize = os.clock() + PATIENCE, true, 0
	Arrange()
end

local MIDDLE: Boxes.Style, NOTE: Boxes.Style = { Size = 21, Align = "Center", Opacity = 0.95, Most = SIDE - 16 }, { Size = 14, Align = "Center", Opacity = 0.65 }

-- What can be had, and how likely each of it is: before anybody opens the crate. On the right the crate, what it costs, and what comes out of it.
local function CratePage(Cards: { Shelf.Card }): Rooms
	local Title, List = "", {} :: { number }
	for _, G in Skins.Groups do
		Title = if G.Key == Set then G.Crate else Title
	end
	for I, T in Skins.Things do
		if T.Group == Set and T.Chance > 0 then
			table.insert(List, I)
		end
	end
	local G = GridOf(MAIN, WIDE, if Mixed(Set) then 5 else 6, 3)
	for At, I in List do
		local T = Skins.Things[I]
		local X, Y = Place(G, At)
		table.insert(Cards, {
			Key = `In{I}`,
			Kind = T.Kind,
			Look = T.Look,
			X = X,
			Y = Y,
			Wide = G.Wide,
			Tall = G.Tall,
			High = 122,
			Size = 16,
			Name = T.Name,
			Strip = Rare(T),
			Left = `{T.Chance}%`,
			Lit = Prize == I and os.clock() >= Seen,
		})
	end

	local Middle, Short = ASIDE + SIDE / 2, Skins.Crate - State.Own.Coins
	local Out = Prize > 0 or (Opening and os.clock() < Waiting) -- it moves down for what is going to come out
	local function Stand(Key: string, Kind: Skins.Kind | "Crate", Look: string, Foot: number, High: number)
		table.insert(Cards, {
			Key = Key,
			In = "Right" :: Shelf.Place,
			Kind = Kind,
			Look = Look,
			X = Middle - 0.7 * High,
			Y = Foot - High,
			Wide = 1.4 * High,
			Tall = High,
			High = High,
			Size = 1,
			Name = "",
			Bare = true,
		})
	end
	Box.Field("CrateTile", ASIDE, FIRST, SIDE, DEEP)
	Stand("Crate", "Crate", Set, if Out then STAND + 112 else STAND, if Out then 88 else 118)
	local Said = Title
	if Prize > 0 then
		local T = Skins.Things[Prize]
		Stand(`Prize{Prize}`, T.Kind, T.Look, STAND - 48, 168)
		Said = if os.clock() < Seen then "" else Skins.Called(T)
	end
	MIDDLE.Tint = if Prize > 0 then nil else TintOf(Set)
	Box.Text("Title", Middle, TITLE, Said, MIDDLE)
	Box.Button("Price", Middle, PRICE, { Text = tostring(Skins.Crate), Coins = true }, "Center")
	if Short > 0 then
		Box.Button("Open", Middle, PRESS, {
			Text = "Get coins",
			Main = true,
			Least = LEAST,
			Do = function()
				Stall, Prize = "Coins", 0
				Arrange()
			end,
		}, "Center")
		Box.Text("Short", Middle, LACK, `Need {Short} more coins`, NOTE)
	else
		Box.Button("Open", Middle, PRESS, { Text = "Open", Main = true, Least = LEAST, Off = os.clock() < Waiting, Do = OpenCrate }, "Center")
	end
	return { Middle = RoomOf(G, #List, Set), Right = RIGHT }
end

-- All packs of coins, the smallest first, each with a larger heap than the one before.
local function Packs(): { Pack }
	local All: { Pack } = {}
	for Product, N in Skins.Packs do
		local P: Pack = { Product = Product, N = N, Look = "Star", Size = 0 }
		table.insert(All, P)
	end
	table.sort(All, function(A: Pack, B: Pack)
		return A.N < B.N
	end)
	for I, P in All do
		local H = HEAPS[math.min(I, #HEAPS)]
		P.Look, P.Size = H.Look, H.Size * Box.K / Type.Unit
	end
	return All
end

local function CoinsPage(Cards: { Shelf.Card }): Rooms
	local All, G = Packs(), GridOf(MAIN, Box.Wide - EDGE - MAIN, 3, 2)
	for I, P in All do
		local X, Y = Place(G, I)
		table.insert(Cards, {
			Key = `Pack{I} {P.Look}{P.Size}`,
			Heap = { Look = P.Look, Size = P.Size },
			X = X,
			Y = Y,
			Wide = G.Wide,
			Tall = G.Tall,
			High = 0,
			Size = 18,
			Name = PriceOf(P.Product),
			Point = "Buy",
			Strip = PLAIN,
			Line = `{P.N} coins`,
			Dim = Shut(),
			Click = if Shut() then nil else Buy(P.Product, true),
		})
	end
	return { Middle = RoomOf(G, #All, "Coins") }
end

local function VipPage(Cards: { Shelf.Card }): Rooms
	local Middle, Have, G = ASIDE + SIDE / 2, false, GridOf(MAIN, WIDE, 3, 3)
	G.Tall = 2 * G.Tall + BETWEEN - 8
	local N = 0
	for I, T in Skins.Things do
		if T.Chance == 0 then
			N += 1
			Have = Have or (State.Own.Have[I] or 0) > 0
			local X, Y = Place(G, N)
			table.insert(Cards, {
				Key = T.Id,
				Kind = T.Kind,
				Look = T.Look,
				X = X,
				Y = Y,
				Wide = G.Wide,
				Tall = G.Tall,
				High = 250,
				Size = 18,
				Name = Skins.Called(T),
				Strip = Rare(T),
			})
		end
	end
	local Under = FIRST + G.Tall + BETWEEN
	local Tall = FIRST + DEEP - Under
	Box.Field("Perks", MAIN, Under, WIDE, Tall)
	for I, Text in {
		`{Skins.Welcome} coins`,
		`+{math.round((Skins.More - 1) * 100)}% coins per game`,
		"Your skins on the table",
		"VIP tag",
	} do
		Box.Text(`Perk{I}`, MAIN + WIDE * (if I % 2 == 1 then 0.25 else 0.75), Under + Tall * (if I < 3 then 0.36 else 0.72) + 6, Text, { Size = 18, Align = "Center" })
	end
	Box.Field("VipTile", ASIDE, FIRST, SIDE, DEEP)
	Box.Text("Vip", Middle - 4, FIRST + 0.42 * DEEP, Names.Letter("VIP"), { Size = 50, Align = "Center", Opacity = 1 }) -- a tag has some room before it
	if Have then
		Box.Text("Owned", Middle, PRESS + 6, "Owned", { Size = 18, Align = "Center", Opacity = 0.65 })
	else
		Box.Text("Cost", Middle, PRICE + 6, PriceOf(Skins.Vip), { Size = 18, Align = "Center" })
		Box.Button("Buy", Middle, PRESS, { Text = "Buy", Main = true, Least = LEAST, Off = Shut(), Do = Buy(Skins.Vip, false) }, "Center")
	end
	return { Middle = RoomOf(G, N, "VIP"), Right = RIGHT }
end

-- Every crate there is, coins and VIP.
local function ShopPage(): ({ Shelf.Card }, Rooms)
	local Cards: { Shelf.Card }, Tiles: { Tile } = {}, {}
	for _, G in Groups() do
		table.insert(Tiles, {
			Key = `Crate{G.Key}`,
			Word = G.Word,
			Kind = "Crate" :: "Crate",
			Look = G.Key,
			Tint = TintOf(G.Key),
			Open = Stall == "Crate" and Set == G.Key,
			Do = function()
				Stall, Set, Prize = "Crate", G.Key, 0
			end,
		})
	end
	table.insert(Tiles, {
		Key = `Coins{Box.K / Type.Unit}`,
		Word = "Coins",
		Heap = { Look = "Heap" :: Coin.Look, Size = 19 * Box.K / Type.Unit },
		Open = Stall == "Coins",
		Do = function()
			Stall, Prize = "Coins", 0
		end,
	})
	table.insert(Tiles, {
		Key = "VIP",
		Word = "VIP",
		Kind = "Chair" :: Skins.Kind,
		Look = "Vip",
		Open = Stall == "VIP",
		Do = function()
			Stall, Prize = "VIP", 0
		end,
	})
	local Left = Column(Cards, Tiles)
	local Rest = if Stall == "Coins" then CoinsPage(Cards) elseif Stall == "VIP" then VipPage(Cards) else CratePage(Cards)
	Rest.Left = Left
	return Cards, Rest
end

-- Trade ------------------------------------------------------------------------------------------------

-- Everybody but oneself and those who are playing, which is no secret: they sit at the table, alive.
local function TradePage(): ({ Shelf.Card }, Rooms)
	local Across, Tall, Now = 3, 64, os.clock()
	local Wide = (Box.Wide - 2 * EDGE - (Across - 1) * BETWEEN) / Across
	local Here = {}
	for _, Player in Players.All() do
		if Player ~= Players.Local and not State.SeatOf(Player.Avatar) and Players.FriendStatus(Player) ~= "Blocked" then
			table.insert(Here, Player)
		end
	end
	for I, Player in Here do
		local X = EDGE + (I - 1) % Across * (Wide + BETWEEN)
		local Y = FIRST + 36 + (I - 1) // Across * (Tall + BETWEEN)
		local Wait = (Asked[Player] or 0) > Now
		local User = Player.User
		Box.Field(`Row{I}`, X, Y, Wide, Tall)
		Box.Other(`Face{if User then User.Id else I}`, X + 8, Y + 8, Tall - 16, Tall - 16, function(In: Entity)
			return Face.New(In, Player)
		end)
		Box.Text(`Name{I}`, X + Tall + 6, Y + Tall / 2 + 6, NameOf(Player), { Size = 17 })
		Box.Button(`Ask{I}`, X + Wide - 14, Y + Tall / 2, {
			Text = if Wait then "Asked" else "Ask",
			Off = Wait,
			Do = function()
				Refused[Player] = nil
				Asked[Player] = os.clock() + ASKING
				Net.Send(Msg.Trade, { With = Player })
				Arrange()
			end,
		}, "Right")
	end
	if #Here > 0 then
		Box.Text("With", EDGE + 2, FIRST + 18, "Trade with", SMALL)
	else
		Nothing(EDGE, Box.Wide - 2 * EDGE, "No other players")
	end
	if Off then
		Box.Text("Off", Box.Wide - EDGE, FIRST + 18, "Trade cancelled", { Size = 16, Align = "Right", Opacity = 0.65 })
	end
	return {}, {}
end

-- The right side of an open trade: how wide it is, and how high the line under both sides. How things lie on a side: the more of them there are, the
-- smaller they get, each line is for what has no room in the one before. Nothing there can be scrolled: everybody has to see all of it.
local OFFER, AGREE = 600, 62
local OFFERS = Box.Wide - EDGE - OFFER
type Sort = { Key: string, Across: number, Down: number, Size: number }
local SORTS: { Sort } = {
	{ Key = "", Across = 6, Down = 2, Size = 13 },
	{ Key = "s", Across = 9, Down = 3, Size = 10 },
	{ Key = "t", Across = 11, Down = 4, Size = 8 },
	{ Key = "u", Across = 12, Down = 5, Size = 7 },
}

-- A thing that changes hands, or could, with how rare it is, so that nobody can be told anything else. Where they are small, that only shows while
-- somebody points at one. N: how many. Of the last one only its place stays, or the next one would move under the pointer and a double click would
-- give that away too.
type Give = (Thing: number) -> ()
local function Goods(Of: string, I: number, N: number, Do: Give?): Shelf.Card
	local T = Skins.Things[I]
	return {
		Key = `{Of}{I}`,
		Kind = T.Kind,
		Look = T.Look,
		X = 0,
		Y = 0,
		Wide = 0,
		Tall = 0,
		High = 90,
		Size = 13,
		Name = T.Name,
		Strip = Rare(T),
		Left = if N > 1 then `x{N}` else nil,
		Right = `{T.Chance}%`,
		Gone = N == 0,
		Click = if Do
			then function()
				Do(I)
			end
			else nil,
	}
end

local function Offer(Cards: { Shelf.Card }, Of: string, Y: number, Tall: number, List: { number }, Do: Give?)
	local Count, Sort, At = 0, SORTS[1], 0
	for I in Skins.Things do
		Count += if (List[I] or 0) > 0 then 1 else 0
	end
	for _, Less in SORTS do
		Sort = if Count > Sort.Across * Sort.Down then Less else Sort
	end
	local Across, Tiny = math.max(Sort.Across, math.ceil(Count / Sort.Down)), Sort.Down > 2
	local Wide, High, Gap = (OFFER - 16) / Across, (Tall - 44) / Sort.Down, if Sort.Down > 4 then 3 else 6
	for I in Skins.Things do
		if (List[I] or 0) > 0 then
			local C = Goods(Of, I, List[I], Do)
			C.From = {} -- the same side with other sizes, or the own things
			for _, Less in SORTS do
				table.insert(C.From :: { string }, `{Of}{I}{Less.Key}`)
			end
			table.insert(C.From :: { string }, if Of == "Mine" then `Rest{I}` else "")
			C.Key ..= Sort.Key -- letters never change their size under one key
			C.In = "Right"
			C.X, C.Y = OFFERS + 8 + At % Across * Wide + Gap / 2, Y + 36 + At // Across * High + Gap / 2
			C.Wide, C.Tall, C.Size = Wide - Gap, High - Gap, Sort.Size
			if Tiny then
				C.Point, C.Right = `{Skins.Things[I].Chance}%`, nil
			end
			table.insert(Cards, C)
			At += 1
		end
	end
end

-- On the left the own things, on the right what both give. A click on a thing moves it over, and back.
local function DealPage(): ({ Shelf.Card }, Rooms)
	local D, Cards = State.Deal, {} :: { Shelf.Card }
	local Left = Kinds(Cards)
	local function Give(More: boolean): Give
		return function(I: number)
			Net.Send(Msg.Give, { Thing = I, More = More })
		end
	end
	local G = GridOf(MAIN, OFFERS - APIECE - MAIN, 4, 4)
	local List = Found(function(I)
		return (D.Rest[I] or 0) > 0 or (D.Mine[I] or 0) > 0
	end)
	for At, I in List do
		local C = Goods("Rest", I, D.Rest[I] or 0, Give(true))
		C.X, C.Y = Place(G, At)
		C.Wide, C.Tall = G.Wide, G.Tall
		table.insert(Cards, C)
	end
	if #List == 0 then
		Nothing(MAIN, OFFERS - APIECE - MAIN, if Query == "" then "Nothing to give" else "Nothing found")
	end

	local Tall = (DEEP - BETWEEN - AGREE) / 2
	local Second = FIRST + Tall + BETWEEN
	Box.Field("Mine", OFFERS, FIRST, OFFER, Tall)
	Box.Field("Theirs", OFFERS, Second, OFFER, Tall)
	Box.Text("You", OFFERS + 14, FIRST + 25, "You give", SMALL)
	Box.Text("They", OFFERS + 14, Second + 25, `{Partner} gives`, SMALL)
	Offer(Cards, "Mine", FIRST, Tall, D.Mine, Give(false))
	Offer(Cards, "Theirs", Second, Tall, D.Theirs)
	local Both = false -- whether anything lies there
	for I = 1, #Skins.Things do
		Both = Both or (D.Mine[I] or 0) > 0 or (D.Theirs[I] or 0) > 0
	end
	local Wait = math.ceil(D.Ready - World.Clock.ServerTime)
	local Text = if D.MineOk
		then `Waiting for {Partner}`
		elseif D.TheirsOk then `{Partner} agrees`
		elseif Both and not D.Fair then "Both players must give something"
		else ""
	Box.Text("Says", OFFERS + 14, FIRST + DEEP - 14, Text, { Size = 16 })
	Box.Button("Agree", OFFERS + OFFER, FIRST + DEEP - 20, {
		Text = if D.MineOk then "Agreed" elseif D.Fair and Wait > 0 then `Agree {Wait}` else "Agree",
		Main = true,
		Least = LEAST,
		Off = D.MineOk or not D.Fair or Wait > 0,
		Do = Send(Msg.Agree, { Turn = D.Turn }),
	}, "Right")
	return Cards, { Left = Left, Middle = RoomOf(G, #List, Set .. Query), Right = { X = OFFERS, Y = FIRST, Wide = OFFER, Tall = DEEP } }
end

-- All of it --------------------------------------------------------------------------------------------

local function ChangesPage(): ({ Shelf.Card }, Rooms)
	Box.Other("Changes", EDGE, FIRST, Box.Wide - 2 * EDGE, DEEP, Changes.New)
	return {}, {}
end

local Pages: { [string]: () -> ({ Shelf.Card }, Rooms) } = {
	Inventory = InventoryPage,
	Shop = ShopPage,
	Trade = TradePage,
	Changelog = ChangesPage,
	Deal = DealPage,
}

local function Look(Text: string)
	Query = string.lower(Text)
	Arrange()
end

-- The upper line of the box: on the left the pages, on the right the search, the coins and the way out.
local function Head()
	local Middle, Deal = HEAD / 2 + 2, Mode == "Deal"
	if Deal then
		Box.Text("With", EDGE + 2, Middle + 7, `Trade with {Partner}`, HEAD_STYLE)
	else
		local X = EDGE - 8
		for _, Name in { "Inventory", "Shop", "Trade", "Changelog" } :: { Page } do
			X += Box.Button(Name, X, Middle, { Text = Name, Tab = if Mode == Name then "Open" else "Other", Do = To(Name) }) + 6
		end
	end
	local X = Box.Wide - EDGE
	local Out: Word = if Deal then { Text = "Leave", Do = Send(Msg.Trade, { With = nil }) } else { Text = "Close", Do = To("Shut") }
	X -= Box.Button("Close", X, Middle, Out, "Right") + 8
	X -= Box.Button("Purse", X, Middle, { Text = tostring(State.Own.Coins), Coins = true }, "Right")
	if Deal or Mode == "Inventory" then
		local Wide, Tall = 240, 36
		Box.Other("Search", X - 14 - Wide, Middle - Tall / 2, Wide, Tall, function(In: Entity)
			return Search.New(In, Look)
		end)
		X -= Wide + 24
	end
	Gain:Place(Box.Spot(X, Middle + 5.4))
end

local function Answer(Yes: boolean): () -> ()
	return function()
		if By and Yes then
			Net.Send(Msg.Trade, { With = By })
		elseif By then
			Refused[By] = os.clock() + REST
		end
		By = nil
		Arrange()
	end
end

-- Under the box, or where it would be: a question, or whether somebody wants to play.
local function Middle(): { Word }
	if By then
		return { { Text = `{if By:IsAlive() then NameOf(By) else "?"} wants to trade` }, { Text = "Yes", Do = Answer(true) }, { Text = "No", Do = Answer(false) } }
	elseif Mode ~= "Shut" or State.Me.Role ~= "Watching" then
		return {}
	end
	return { {
		Text = if State.Me.SitOut then "Join in" else "Sit out",
		Do = function()
			Net.Send(Msg.SitOut, { On = not State.Me.SitOut })
		end,
	} }
end

-- From the right.
local function Corner(): { Word }
	return if Mode ~= "Shut"
		then {}
		else {
			{
				Text = tostring(State.Own.Coins),
				Coins = true,
				Do = function()
					Go("Shop")
					Stall = "Coins"
					Arrange()
				end,
			},
			{ Text = "Shop", Do = To("Shop") },
			{ Text = "Inventory", Do = To("Inventory") },
			{ Text = "How to play", Do = Guide.Open },
		}
end

local function Fill(Row: { Pill.Pill }, Words: { Word })
	for I = 1, math.max(#Row, #Words) do
		Row[I] = Row[I] or Pill.new(Group)
		Row[I]:Set(Words[I]) -- without a word it is hidden
	end
end

-- Puts the words outside the box in their places. The ones in the middle take as many lines as they need, and stand above the corner where there
-- is no room beside it. There they keep clear of the chat's messages, if the window is wide enough for that.
local function Words()
	local Unit, Screen = Type.Unit, World.Viewport.Size
	local Edge, Low = Screen.X - (MARGIN - Pill.Side) * Unit, Screen.Y - FOOT * Unit
	Fill(Rights, Corner())
	Fill(Lefts, Middle())
	local X = Edge
	for _, P in Rights do
		P:Place(X, Low)
		X -= if P.Wide > 0 then P.Wide + GAP * Unit else 0
	end
	Gain:Place(Edge - Pill.Side * Unit, Low - ROW * Unit)
	local First = X
	local Lines: { { Pills: { Pill.Pill }, Wide: number } } = { { Pills = {}, Wide = 0 } }
	for _, P in Lefts do
		local Line = Lines[#Lines]
		if Line.Wide + P.Wide > Screen.X - 2 * MARGIN * Unit then
			Line = { Pills = {}, Wide = 0 }
			table.insert(Lines, Line)
		end
		if P.Wide > 0 then
			table.insert(Line.Pills, P)
			Line.Wide += P.Wide + (if Line.Wide > 0 then GAP * Unit else 0)
		end
	end
	local Free = 0 -- where the messages end
	if #Lines > 1 or (Screen.X + Lines[1].Wide) / 2 > X - APART * Unit then
		Low -= ROW * Unit
		Free = Talk.Edge() + GAP * Unit
	end
	for N = #Lines, 1, -1 do
		local At = (Screen.X - Lines[N].Wide) / 2
		if Free + Lines[N].Wide < Screen.X - MARGIN * Unit then
			At = math.max(At, Free)
		end
		First = if Lines[N].Wide > 0 then math.min(First, At) else First
		for _, P in Lines[N].Pills do
			P:Place(At + P.Wide, Low)
			At += P.Wide + GAP * Unit
		end
		Low -= ROW * Unit
	end
	Talk.Before(if Root.UIHidden then math.huge else First)
end

function Arrange()
	Next = os.clock() + 0.25
	Words()
	if Mode == "Shut" then
		Box.Show({})
		Talk.Keep("Bag", 0)
		return
	end
	local All, Open = Groups(), false
	for _, G in All do
		Open = Open or G.Key == Set
	end
	if All[1] and not Open then
		Set, Prize = All[1].Key, 0 -- what is not sold any more is not in the shop, and nowhere once the last thing of it is gone
	end
	local Cards: { Shelf.Card }, Rooms: Rooms = {}, {}
	Box.Show({ "Head", Mode })
	Box.Draw("Head", Head)
	Box.Draw(Mode, function()
		Cards, Rooms = Pages[Mode]()
	end)
	Shelf.Show(Cards, Rooms)
	Talk.Keep("Bag", Box.Low + 12 * Type.Unit)
end

-- What the server says --------------------------------------------------------------------------------

-- Whatever there is more of has come in: out of the crate, or from a shop or a trade.
local function OnOwn()
	local Own, Before = State.Own, Known
	Waiting = 0
	if not Before then
		Shelf.Warm()
		Box.Show({}) -- so that it knows how large it is going to be
		for _, P in Packs() do
			Coin.New(Root, P.Look, P.Size):Destroy() -- its picture takes some frames too, and stays
		end
	else
		for I, N in Own.Have do
			if N == 0 then
				Fresh[I] = nil -- given away again before anybody looked
			elseif N > (Before[I] or 0) then
				Fresh[I] = true
				if Swapped then
					Set, Swapped = Skins.Things[I].Group, false
				end
				if Opening and Mode == "Shop" and Stall == "Crate" then
					Prize, Set, Seen = I, Skins.Things[I].Group, os.clock() + 0.7
					Shelf.Unpack(`Prize{I}`)
					Sfx.Unpack(Skins.Things[I].Chance, Seen - os.clock())
				end
			end
		end
		if Own.Coins > Coins then -- they only go for a crate, and that has a sound of its own
			Sfx.Play("coin")
			Gain:Set(`+{Own.Coins - Coins}`)
			Gained = os.clock() + 6
		end
	end
	Opening = false
	Known, Coins = table.clone(Own.Have), Own.Coins
	Arrange()
end

local function OnDeal()
	local D = State.Deal
	local With = D.With
	if With and D.Open then
		Partner = NameOf(With)
		By = nil
		table.clear(Asked)
		Go("Deal")
	elseif With then
		if os.clock() > (Refused[With] or 0) and Players.FriendStatus(With) ~= "Blocked" then
			By, Ends = With, os.clock() + ASKING
		end
		Arrange()
	elseif Mode ~= "Shut" then
		Go(if D.Done then "Inventory" else "Trade")
		Off, Swapped = not D.Done, D.Done
		Arrange()
	end
end

local function OnRoom()
	local On = State.Playing() or State.Reading
	Root.UIHidden = On
	if On then
		By = nil
		if Mode ~= "Shut" then
			Go("Shut")
		end
	end
	Arrange()
end

function Bag.Update(Dt: number)
	local Now = os.clock()
	if Mode ~= "Shut" then
		Search.Update(Dt)
		Shelf.Update(Dt)
		local Screen = World.Viewport.Size
		table.insert(Hud.Boxes, { X = 0, Y = Box.Low - Screen.Y / 2, Wide = Box.Wide * Box.K, Tall = Box.Tall * Box.K }) -- no bubble lies over it
	end
	Gain:SetOpacity(math.clamp(Gained - Now, 0, 0.8))
	Group.UIGroupOpacity = 1 - View.Lid -- not on the black in which people change places
	if By and (Now > Ends or not By:IsAlive()) then
		By = nil
	end
	if Now > Next and not Root.UIHidden then
		Arrange()
	end
end

function Bag.Start()
	Root = World.Spawn({ Name = "Bag", UIRoot = true, Parent = World.Viewport.Screen, UIOrder = { ZIndex = 1 }, UIHidden = true })
	Box.Start(Root, function()
		if Mode ~= "Deal" then
			Go("Shut")
		end
	end)
	Shelf.Start(Root, Box)
	Group = World.Spawn({ Name = "Group", Parent = Root, UIRect = { Size = UIVector.fromScale(1, 1) }, UISelectionGroup = true, UIOrder = { ZIndex = 5 } })
	Gain = Type.Label(Group, { Size = 16, Align = "Right", Shadow = 0.6, Opacity = 0 })
	State.OwnChanged:Connect(OnOwn)
	State.DealChanged:Connect(OnDeal)
	State.RoomChanged:Connect(OnRoom)
	State.MeChanged:Connect(OnRoom)
	State.ReadingChanged:Connect(OnRoom)
	Type.Resized:Connect(function()
		Arrange()
	end)
	Settings.MenuOpenChanged:Connect(function(On: boolean)
		if On and Mode ~= "Shut" and Mode ~= "Deal" then
			Go("Shut") -- whoever wants to close it presses Esc
		end
	end)
	Marketplace.PurchaseFinished:Connect(function()
		State.Menu = false
	end)
	-- The cross of a gamepad finds the words.
	Input.Pressed:Connect(function(Name: InputName, Processed: boolean)
		if not Processed and string.sub(Name, 1, 4) == "DPad" and not Input.Selected and not Root.UIHidden and Mode == "Shut" then
			Input.Selected = Rights[2].Root
		end
	end)
	OnRoom()
end

return Bag
