--!strict
-- The owner's menu. This script is on every computer, but the server tells nobody else that there is anything to show, and takes orders from nobody
-- else (server/Admin). It opens at any time, also in the middle of a game. A page is drawn anew every quarter of a second: what cannot be done
-- right now is dim.
local Boxes = require("@scripts/client/Box.client")
local Config = require("@scripts/shared/Config")
local Hud = require("@scripts/client/Hud.client")
local Msg = require("@scripts/shared/Net")
local Names = require("@scripts/shared/Names")
local Pill = require("@scripts/client/Pill.client")
local Skins = require("@scripts/shared/Skins")
local State = require("@scripts/client/State.client")
local Talk = require("@scripts/client/Talk.client")
local Type = require("@scripts/client/Type.client")
local View = require("@scripts/client/View.client")

type Word = Pill.Word
type Page = "Players" | "Game" | "Banned"

local Admin = {}
local Box = Boxes.New("Admin")
Box.Tall = 660 -- like client/Bag

local MARGIN = 30 -- from the corner of the screen to the word that opens it
-- In units of the box.
local EDGE, HEAD = 24, 60 -- room at its sides, and the line with the names of the pages
local FIRST = HEAD + 18 -- where a page begins
local LIST, LINE = 270, 31 -- how wide the names on the left are, and from one to the next
local LEFT = EDGE + LIST + 30 -- where the rest of that page begins
local ROOM, STEP, GAP = 104, 50, 10 -- for the name of a row of words, from one row to the next, and between two words
local END = 1036 -- no line of skins goes further to the right
local TITLE: Boxes.Style, SMALL: Boxes.Style = { Size = 22, Opacity = 0.95 }, { Size = 16, Opacity = 0.65 }
local SURE, SAYS = 3, 8 -- seconds to click again, and that the answer stands

local Modes = {
	{ Key = "", Name = "Any" },
	{ Key = "WhoDidIt", Name = "Who Did It?" },
	{ Key = "DuckDuckStab", Name = "Duck Duck Stab" },
	{ Key = "DuelVote", Name = "Duel Vote" },
	{ Key = "Roulette", Name = "Russian Roulette" },
	{ Key = "FreeForAll", Name = "Free For All" },
}
if Config.Runs("Present") then
	table.insert(Modes, { Key = "Present", Name = "Pass The Present" })
end

local Root: Entity
local Corner: Entity
local Opener: Pill.Pill
local Data: any = nil -- what the server said last: nothing for anybody but the owner
local Bans: any = { Name = {}, Key = {}, Page = 1, Pages = 1 }
local Now: Page? = nil -- the page that is open
local Last: Page = "Players" -- and the one that was
local Whom: Entity? = nil -- whom it is about
local Others = false -- everybody else
local List: { What: string, Kind: Skins.Kind }? = nil -- skins are there to choose from, to give or to take
local Asks, Until = "", 0 -- the word that wants a second click, and until when
local Reply, Said = "", 0 -- what came of the last order, and when
local Next = 0 -- when to draw it again

local Arrange: () -> ()

local function Go(To: Page?)
	Now, Last = To, To or Last
	Asks, List, Reply = "", nil, ""
	State.Menu = To ~= nil -- the mouse belongs to it: no arm follows it, and no click strikes
	Arrange()
end

local function Order(What: string, N: number?, Key: string?, Text: string?)
	Net.Send(Msg.Order, {
		What = What,
		Who = if Others then nil else Whom,
		Others = Others,
		N = N or 0,
		Key = Key or "",
		Text = buffer.fromstring(Text or ""),
	})
end

-- Words --------------------------------------------------------------------------------------------

-- As wide as the widest of these, so that nothing moves when one takes the place of another.
local function Room(A: string, B: string): number
	return math.max(Opener.Text:Measure(A), Opener.Text:Measure(B)) / Type.Unit + 2 * Pill.Side
end

local function Give(Text: string, What: string, Off: boolean?, N: number?): Word
	return {
		Text = Text,
		Off = Off,
		Do = function()
			Order(What, N)
		end,
	}
end

-- Two orders that take each other back: the one that is possible now.
local function Turn(Is: boolean, On: string, DoOn: string, Off: string, DoOff: string): Word
	local W = if Is then Give(Off, DoOff) else Give(On, DoOn)
	W.Least = Room(On, Off)
	return W
end

-- What cannot be taken back wants two clicks.
local function Careful(Text: string, What: string, Off: boolean?): Word
	local Sure = Asks == Text and os.clock() < Until and not Off
	return {
		Text = if Sure then "Sure?" else Text,
		Off = Off,
		Main = Sure,
		Least = Room(Text, "Sure?"),
		Do = function()
			if Sure then
				Asks = ""
				Order(What)
			else
				Asks, Until = Text, os.clock() + SURE
			end
			Arrange()
		end,
	}
end

-- End: what would go further to the right begins a new line. Indent: room for the name, if there is less of it than usual.
local function Row(Left: number, Y: number, Name: string, Words: { Word }, End: number?, Indent: number?)
	Box.Text(Name, Left, Y + 6, Name, SMALL)
	local X = Left + (Indent or ROOM)
	for I, W in Words do
		if End and X + Room(W.Text, "") * Type.Unit / Box.K > End then
			X, Y = Left + ROOM, Y + STEP
		end
		X += Box.Button(`{Name}{I}`, X, Y, W) + GAP
	end
end

-- Pages --------------------------------------------------------------------------------------------

local function Pick(Player: Entity?): () -> ()
	return function()
		Whom, Others, Asks = Player, Player == nil, ""
		Arrange()
	end
end

-- All knives, guns or chairs, only what can be in a crate.
local function SkinRows(Y: number, What: string, Kind: Skins.Kind)
	local Words = {}
	for I, T in Skins.Things do
		if T.Kind == Kind and T.Chance > 0 then
			table.insert(Words, Give(T.Name, What, false, I))
		end
	end
	Row(LEFT, Y, Kind, Words, END)
end

local function PlayersPage()
	local Here: { Entity }, Mine = Data.Who, Players.Local
	Box.Row("Others", EDGE, FIRST, LIST, LINE - 2, "Everyone else", Others, Pick(nil))
	for I, Player in Here do
		Box.Row(`Who{I}`, EDGE, FIRST + I * LINE, LIST, LINE - 2, Opener.Text:Short(Names.Of(Player), LIST - 30), Player == Whom and not Others, Pick(Player))
	end
	local At = if Whom then table.find(Here, Whom) else nil
	if not At and not Others then
		Box.Text("Pick", LEFT, FIRST + 22, "Pick a player", SMALL)
		return
	end
	-- Whether that is so for whoever it is about: for everybody else only if it is so for all of them.
	local function Is(Flags: { boolean }): boolean
		local All = #Here > 1
		for I, Player in Here do
			All = All and (Player == Mine or Flags[I])
		end
		return if Others then All else Flags[At or 0]
	end
	local Me = table.find(Here, Mine :: Entity)
	local Busy = Me ~= nil and Data.Plays[Me] -- nobody can be brought to somebody at the table
	local Self, Plays = not Others and Whom == Mine, not Others and Is(Data.Plays)
	Box.Text("Name", LEFT, FIRST + 22, if Others then "Everyone else" else Opener.Text:Short(Names.Of(Whom :: Entity), 440), TITLE)
	if At and not Others then
		Box.Text("About", LEFT, FIRST + 50, `{if Plays then "Playing" else "In the lobby"}, {Data.Coins[At]} coins`, SMALL)
	end
	local Y = FIRST + 96
	Row(LEFT, Y, "Player", {
		Careful("Kick", "Kick", Others or Self),
		Careful("Ban", "Ban", Others or Self),
		Turn(Is(Data.Muted), "Mute", "Mute", "Unmute", "Unmute"),
		Turn(Is(Data.Frozen), "Freeze", "Freeze", "Unfreeze", "Unfreeze"),
		Careful("Kill", "Kill", not Plays),
	})
	Row(LEFT, Y + STEP, "Lobby", {
		Give("Bring", "Bring", Self or Busy or Plays),
		Give("Go to", "Goto", Others or Self or Busy or Plays),
		Give("Respawn", "Respawn", Plays),
		Turn(Is(Data.Out), "Sit out", "Out", "Join in", "In"),
	})
	Row(LEFT, Y + 2 * STEP, "Coins", { Give("+100", "Coins", false, 100), Give("+1000", "Coins", false, 1000), Give("-100", "Coins", false, -100) })
	local function Kinds(What: string, Off: boolean?): { Word }
		local Words: { Word }, Shown = {}, List
		for I, Kind in Skins.Kinds do
			local Open = Shown ~= nil and Shown.What == What and Shown.Kind == Kind
			Words[I] = {
				Text = Kind,
				Off = Off,
				Main = Open,
				Do = function()
					List = if Open then nil else { What = What, Kind = Kind }
					Arrange()
				end,
			}
		end
		return Words
	end
	Row(LEFT, Y + 3 * STEP, "Give", Kinds("Give"))
	Row(LEFT + 384, Y + 3 * STEP, "Take", Kinds("Take", Others), nil, 52)
	local It = Data.Betrayer ~= nil and Data.Betrayer == Whom and not Others
	local Betrayer = if It then Give("Random betrayer", "Chance") else Give("Next betrayer", "Betrayer", Others)
	Betrayer.Least = Room("Random betrayer", "Next betrayer")
	Row(LEFT, Y + 4 * STEP, "More", { Careful("Give VIP", "Vip", Others or Is(Data.Vip)), Betrayer })
	if List and not (Others and List.What == "Take") then
		SkinRows(Y + 5 * STEP + 8, List.What, List.Kind)
	end
end

local function GamePage()
	local Phase, Y = State.Room.Phase, FIRST + 34
	local Lobby = Phase == "Lobby"
	local On = not Lobby and Phase ~= "Win" -- a game
	local Words = {}
	for _, M in Modes do
		table.insert(Words, {
			Text = M.Name,
			Tab = if Data.Mode == M.Key then "Open" else "Other",
			Do = function()
				Order("Mode", 0, M.Key)
			end,
		} :: Word)
	end
	Row(EDGE, Y, "Next game", Words)
	Row(EDGE, Y + STEP, "Round", {
		Give("Start now", "Start", not Lobby),
		Turn(Data.Paused, "Pause", "Pause", "Resume", "Resume"),
		Give("Skip time", "Skip", not Data.Timer),
		Careful("End game", "End", not On),
	})
	Row(EDGE, Y + 2 * STEP, "Light", { Give("Break", "Break", not State.Room.Lamp or not State.Room.Power), Give("Fix", "Fix", State.Room.Lamp or not State.Room.Power) })
	Row(EDGE, Y + 3 * STEP, "Coins", { Turn(Data.Double, "Double", "Double", "Normal", "Single") })
	Row(EDGE, Y + 4 * STEP, "Server", {
		Turn(Data.Locked, "Lock", "Lock", "Unlock", "Unlock"),
		{
			Text = "Announce",
			Do = function()
				Talk.Ask(function(Text: string)
					Order("Notice", 0, "", Text)
				end)
			end,
		},
	})
end

local function BannedPage()
	local Wide, Tall = (Box.Wide - 2 * EDGE - 12) / 2, 44
	for I, Name in Bans.Name do
		local X, Y = EDGE + (I - 1) % 2 * (Wide + 12), FIRST + (I - 1) // 2 * (Tall + 5)
		Box.Field(`Row{I}`, X, Y, Wide, Tall)
		Box.Text(`Name{I}`, X + 18, Y + Tall / 2 + 6, Name, { Size = 17 })
		Box.Button(`Free{I}`, X + Wide - 10, Y + Tall / 2, {
			Text = "Unban",
			Do = function()
				Order("Unban", 0, Bans.Key[I])
			end,
		}, "Right")
	end
	if #Bans.Name == 0 then
		Box.Text("Nobody", Box.Wide / 2, Box.Tall / 2 + HEAD / 2, "Nobody is banned", { Size = 19, Align = "Center", Opacity = 0.65 })
	elseif Bans.Pages > 1 then
		Box.Button("More", Box.Wide - EDGE, Box.Tall - 26, Give(`Page {Bans.Page} of {Bans.Pages}`, "Bans", false, Bans.Page + 1), "Right")
	end
end

local Pages: { [string]: () -> () } = { Players = PlayersPage, Game = GamePage, Banned = BannedPage }

local function Head()
	local Middle, X = HEAD / 2, EDGE - 8
	for _, Name in { "Players", "Game", "Banned" } :: { Page } do
		X += Box.Button(Name, X, Middle, {
			Text = Name,
			Tab = if Now == Name then "Open" else "Other",
			Do = function()
				Go(Name)
			end,
		}) + 6
	end
	Box.Button("Close", Box.Wide - EDGE + 6, Middle, {
		Text = "Close",
		Do = function()
			Go(nil)
		end,
	}, "Right")
	Box.Text("Reply", if Now == "Players" then LEFT else EDGE, Box.Tall - 21, if os.clock() < Said + SAYS then Reply else "", { Size = 16, Opacity = 0.95 })
end

-- All of it ----------------------------------------------------------------------------------------

function Arrange()
	Next = os.clock() + 0.25
	local Edge = (MARGIN - Pill.Side) * Type.Unit
	Opener:Set(if Data and not State.Bag and not State.Reading then {
		Text = "Admin",
		Do = function()
			Go(if Now then nil else Last)
		end,
	} else nil)
	Opener:Place(Edge + Opener.Wide, Edge + Pill.Tall * Type.Unit)
	if not Now then
		Box.Show({})
		Talk.Keep("Admin", 0)
		return
	end
	Box.Show({ "Head", Now })
	Box.Draw("Head", Head)
	Box.Draw(Now, Pages[Now])
	Talk.Keep("Admin", Box.Low + 12 * Type.Unit)
end

function Admin.Update(_Dt: number)
	if not Data then
		return
	end
	if Now then
		if State.Bag or State.Reading then
			Go(nil) -- a trade began, or how to play was opened
		else
			table.insert(Hud.Boxes, { X = 0, Y = Box.Low - World.Viewport.Size.Y / 2, Wide = Box.Wide * Box.K, Tall = Box.Tall * Box.K }) -- no bubble lies over it
		end
	end
	Corner.UIGroupOpacity = if Now or Opener.Lit then 1 else 0.6 * (1 - View.Lid)
	if os.clock() > Next then
		Arrange()
	end
end

function Admin.Start()
	Root = World.Spawn({ Name = "Admin", UIRoot = true, Parent = World.Viewport.Screen, UIOrder = { ZIndex = 1 } })
	Box.Start(Root, function()
		Go(nil)
	end)
	Corner = World.Spawn({ Name = "Corner", Parent = Root, UIRect = { Size = UIVector.fromScale(1, 1) }, UIOrder = { ZIndex = 5 }, UIGroupOpacity = 0 })
	Opener = Pill.new(Corner)
	Box.Show({})
	Net.On(Msg.Admin, function(New)
		local Fresh = not Data
		Data = New
		if Now or Fresh then
			Arrange()
		end
	end)
	Net.On(Msg.Bans, function(New)
		Bans = New
		if Now then
			Arrange()
		end
	end)
	Net.On(Msg.Notice, function(New)
		if not New.Own then
			return
		end
		Reply, Said = buffer.tostring(New.Text), os.clock()
		if Now then
			Arrange()
		end
	end)
	Type.Resized:Connect(function()
		Arrange()
	end)
	Settings.MenuOpenChanged:Connect(function(On: boolean)
		if On and Now then
			Go(nil) -- whoever wants to close it presses Esc
			State.Menu = true
		end
	end)
end

return Admin
