--!strict
-- How to play: a page for every mode and one for the controls, to click through. Only what somebody has to know, in as few words as there are.
-- It opens by itself for whoever has never seen it, and the word beside "Inventory" opens it again. This is the only place in the game that says
-- which key does what, apart from the tip of the chat (client/Talk).
-- A game never waits for it: the server gives newcomers no chair until they are through (server/Bags), or until that takes too long.
local Config = require("@scripts/shared/Config")
local Hud = require("@scripts/client/Hud.client")
local Msg = require("@scripts/shared/Net")
local Pill = require("@scripts/client/Pill.client")
local Plays = require("@scripts/client/Plays.client")
local Scene = require("@scripts/client/Scene.client")
local State = require("@scripts/client/State.client")
local Type = require("@scripts/client/Type.client")

type Key = { Key: string, Means: string }
type Page = { Title: string, Play: string?, Lines: { string }?, Keys: { Key }? }
type Row = { Box: Entity, Key: Type.Label, Means: Type.Label }

local Guide = {}

local Pages: { Page } = {
	{ Title = "Who Did It?", Play = "WhoDidIt", Lines = { "The betrayer shoots someone in the dark.", "Point to who you think did it." } },
	{ Title = "Duck Duck Stab", Play = "DuckDuckStab", Lines = { "If you're picked, walk up to someone and click them to fight.", "Last one alive wins." } },
	{ Title = "Duel Vote", Play = "DuelVote", Lines = { "Point to who should fight.", "Last one alive wins." } },
	{ Title = "Russian Roulette", Play = "Roulette", Lines = { "Click someone to shoot them. If it's empty, it's their turn.", "Last one alive wins." } },
	{ Title = "Free For All", Play = "FreeForAll", Lines = { "Everyone gets a knife.", "Last one alive wins." } },
	{
		Title = "Controls",
		Keys = {
			{ Key = "Mouse", Means = "Point" },
			{ Key = "Click", Means = "Shoot, stab" },
			{ Key = "Hold click", Means = "Throw" },
		},
	},
}

if Config.Runs("Present") then
	table.insert(Pages, #Pages, { Title = "Pass The Present", Play = "Present", Lines = { "Throw the present at someone before it explodes.", "Last one alive wins." } })
end

local MARGIN, FOOT, GAP = 30, 28, 10 -- the words are where those of the bag are: see client/Bag
local WIDE = 660 -- the longest line
local TITLE, PICTURE, TEXT = 0.25, 0.47, 0.71 -- how far down they are: the title, the middle of the picture, and the first line under it
local SIZE = 0.36 -- of the picture, as a share of the screen's height
local TALL, STEP, BESIDE = 34, 62, 22 -- a key: its height, from one to the next, and to what it does

local Ground: Entity -- the dark behind it, under the status line
local Root: Entity
local Sheet: Entity -- everything that changes with the page
local Title: Type.Label
local Lines: { Type.Label } = {}
local Rows: { Row } = {}
local Number: Type.Label
local Picture: Scene.Scene
local Back: Pill.Pill
local Next: Pill.Pill
local Skip: Pill.Pill

local At = 1 -- the page
local First = false -- they have never been through it
local Asked = false -- it has opened by itself, which happens once
local Shown, Turned = 0, 0 -- 0..1: how much there is to see of it, and of this page

local Arrange: () -> ()

local function Turn(To: number)
	At, Turned = To, 0
	local Page = Pages[At]
	Title:Set(Page.Title)
	for I, L in Lines do
		L:Set(if Page.Lines then Page.Lines[I] or "" else "")
	end
	Picture:Set(if Page.Play then Plays[Page.Play] else nil)
	Arrange()
end

local function Show(On: boolean)
	State.Reading = On
	State.ReadingChanged:Fire()
	if On then
		Turn(1)
		if Input.PreferredInput == "Gamepad" then
			Input.Selected = Next.Root
		end
	end
end

function Guide.Open()
	if not State.Reading and not State.Playing() then
		Show(true)
	end
end

-- Done: they have been through it, or do not want to.
local function Close(Done: boolean)
	if State.Reading then
		Show(false)
		if Done and First then
			First = false
			Net.Send(Msg.Learnt)
		end
	end
end

local function Leave()
	Close(true)
end

-- The keys under each other, and beside them what they do: all of it around a point.
local function ArrangeKeys(X: number, Y: number)
	local Unit = Type.Unit
	local Tall = math.round(TALL * Unit)
	local Keys, Words = 0, 0
	for _, R in Rows do
		Keys = math.max(Keys, R.Key.Width + 24 * Unit)
		Words = math.max(Words, R.Means.Width)
	end
	local Line = X + (Keys - BESIDE * Unit - Words) / 2 -- between the two
	for I, R in Rows do
		local Middle = Y + (I - (#Rows + 1) / 2) * STEP * Unit
		local Wide = math.round(R.Key.Width + 24 * Unit)
		Type.Frame(R.Box, Line - Wide, Middle - Tall / 2, Wide, Tall)
		R.Box.UICorner = 6 * Unit
		R.Key:Place(Wide / 2, Tall / 2 + 6 * Unit)
		R.Means:Place(Line + BESIDE * Unit, Middle + 6 * Unit)
	end
end

function Arrange()
	local Unit, Screen = Type.Unit, World.Viewport.Size
	local Middle, Wide = Screen.X / 2, math.min(WIDE * Unit, Screen.X - 2 * MARGIN * Unit)
	local Keys = Pages[At].Keys ~= nil
	Title:Place(Middle, Screen.Y * TITLE)
	Picture:Place(Middle, Screen.Y * PICTURE, Screen.Y * SIZE)
	local Y = Screen.Y * TEXT
	for _, L in Lines do
		L:SetWrap(Wide)
		L:Place(Middle, Y)
		Y += L.Height + 8 * Unit
	end
	for _, R in Rows do
		R.Means.Root.UIHidden, R.Box.UIHidden = not Keys, not Keys
	end
	if Keys then
		ArrangeKeys(Middle, Screen.Y * PICTURE)
	end
	-- "Next" never moves: whoever only wants to get through clicks again and again without looking for it.
	local Low, Last = Screen.Y - FOOT * Unit, At == #Pages
	Number:Set(`{At} / {#Pages}`)
	Number:Place(Middle, Low - 10.6 * Unit)
	Back:Set(if At > 1 then {
		Text = "Back",
		Do = function()
			Turn(At - 1)
		end,
	} else nil)
	Next:Set({
		Text = if Last then "Play" else "Next",
		Do = if Last
			then Leave
			else function()
				Turn(At + 1)
			end,
	})
	Skip:Set(if Last then nil else { Text = if First then "Skip" else "Close", Do = Leave })
	local Beside = 26 * Unit + GAP * Unit
	Back:Place(Middle - Beside, Low)
	Next:Place(Middle + Beside + Next.Wide, Low)
	Skip:Place(Screen.X - (MARGIN - Pill.Side) * Unit, Low)
end

local function OnOwn()
	if not State.Own.Taught and not Asked then
		Asked, First = true, true
		Guide.Open()
	end
end

function Guide.Update(Dt: number)
	local Goal = if State.Reading then 1 else 0
	if Shown ~= Goal then
		Shown = math.clamp(Shown + (if Goal > 0 then Dt else -Dt) / 0.25, 0, 1)
		Ground.UIHidden, Root.UIHidden = Shown <= 0, Shown <= 0;
		(Ground.UIPanel :: UIPanel).Opacity = 0.93 * Shown
		Root.UIGroupOpacity = Shown
	end
	if Shown > 0 then
		if Turned < 1 then
			Turned = math.min(Turned + Dt / 0.25, 1)
			Sheet.UIGroupOpacity = Turned
		end
		Picture:Update(Dt)
		local Screen = World.Viewport.Size
		table.insert(Hud.Boxes, { X = 0, Y = Screen.Y / 2, Wide = Screen.X, Tall = Screen.Y }) -- no bubble lies over it
	end
end

local function Layer(Name: string, Order: number): Entity
	return World.Spawn({
		Name = Name,
		UIRoot = true,
		Parent = World.Viewport.Screen,
		UIOrder = { ZIndex = Order },
		UIHidden = true,
	})
end

function Guide.Start()
	Ground, Root = Layer("GuideGround", -1), Layer("Guide", 1)
	Ground:Add(Component.UIPanel)
	Ground.UIPanel = { Color = Color.Black, Opacity = 0 }
	Root:Add(Component.UIGroupOpacity)
	local Whole = UIVector.fromScale(1, 1)
	Sheet = World.Spawn({ Name = "Page", Parent = Root, UIRect = { Size = Whole }, UIGroupOpacity = 0 })
	local Words = World.Spawn({ Name = "Words", Parent = Root, UIRect = { Size = Whole }, UISelectionGroup = true, UIOrder = { ZIndex = 1 } })
	Title = Type.Label(Sheet, { Size = 36, Align = "Center" })
	for I = 1, 2 do
		Lines[I] = Type.Label(Sheet, { Size = 19, Align = "Center", Opacity = 0.85 })
	end
	Picture = Scene.New(Sheet)
	for _, K in assert(Pages[#Pages].Keys) do
		local Box = World.Spawn({ Parent = Sheet, UIRect = {}, UIBorder = { Width = 1, Color = Type.Bone, Opacity = 0.5 } })
		local R: Row = {
			Box = Box,
			Key = Type.Label(Box, { Size = 18, Align = "Center", Opacity = 0.9 }),
			Means = Type.Label(Sheet, { Size = 19, Opacity = 0.85 }),
		}
		R.Key:Set(K.Key)
		R.Means:Set(K.Means)
		table.insert(Rows, R)
	end
	Back, Next, Skip = Pill.new(Words), Pill.new(Words), Pill.new(Words)
	Number = Type.Label(Words, { Size = 15, Align = "Center", Opacity = 0.5 })
	Arrange()
	Type.Resized:Connect(Arrange)
	State.OwnChanged:Connect(OnOwn)
	local function Away() -- they got a chair
		if State.Playing() then
			Close(false)
		end
	end
	State.MeChanged:Connect(Away)
	State.RoomChanged:Connect(Away)
	State.DealChanged:Connect(function()
		if State.Deal.With and State.Deal.Open then
			Close(true) -- somebody said yes to a trade they had asked for
		end
	end)
	Settings.MenuOpenChanged:Connect(function(On: boolean)
		if On then
			Leave() -- as with the bag: whoever wants to get out of it presses Esc
		end
	end)
end

return Guide
