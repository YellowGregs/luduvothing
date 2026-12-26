--!strict
-- Every message between server and clients. A weapon is "None", "Knife", "Gun", "Revolver" or "Present".
local Msg = {}

-- Server to clients ---------------------------------------------------------------------------

-- What this one player is and may do. Role "Guest" sits at the table and is alive; "Watching" is in the gallery.
Msg.Me = Net.ToClients("Me", {
	Role = Field.Enum({ "Watching", "Guest" }, "Watching"),
	Seat = 0,
	Up = false,
	Weapon = "None",
	Shots = 0,
	Point = false, -- pointing the mouse counts now
	Pick = false, -- a click on somebody chooses them now
	Spin = false, -- may spin the cylinder of the revolver
	Sees = false, -- sees in the dark (the betrayer at night)
	SitOut = false,
})

-- The room as everybody may know it.
Msg.Room = Net.ToClients("Room", {
	Phase = Field.Enum({ "Lobby", "Title", "Play", "Vote", "Night", "Duel", "Turn", "Win" }, "Lobby"), -- Turn: the revolver or the present goes round
	Mode = "",
	Lamp = true, -- the bulb is whole
	Power = true, -- the bulb has current
	Size = 3, -- of the table that stands in the room: see Config.Tables
	Place = "Parlour", -- which room it is: see shared/Rooms
	Lit = 0, -- Pass The Present: since when the present beeps, as a World.Clock.ServerTime, 0 if none does
	Burns = 0, -- and how many seconds it takes
})
-- Before a game: which modes can be voted for, by Key and as they are called, and how many want each. Nothing in it: there is no vote.
Msg.Ballot = Net.ToClients("Ballot", { Key = Field.List(""), Title = Field.List(""), Votes = Field.List(0) })

-- One entry per taken chair, in parallel lists (a list field holds plain values only). client/State turns them into State.Seats.
Msg.Seats = Net.ToClients("Seats", {
	Seat = Field.List(0),
	Body = Field.List(Field.Entity()),
	Alive = Field.List(false),
	Up = Field.List(false),
	Weapon = Field.List(""),
	Gun = Field.List(""),
	Votes = Field.List(0),
})

-- The status line. Ends is a World.Clock.ServerTime, 0 for no countdown. A plain string field holds 64 bytes at most, so the
-- text travels as a buffer; client/State turns it back into State.Line.Text.
Msg.Line = Net.ToClients("Line", { Text = Field.Buffer(240), Ends = 0 })

-- Where everybody is pointing, about 15 times a second. Seats that are missing are not pointing.
Msg.Aims = Net.ToClients("Aims", { Seat = Field.List(0), At = Field.List(Vector3.Zero) }, { Reliable = false })

Msg.Swing = Net.ToClients("Swing", { Seat = 0 }) -- a stab
Msg.Raise = Net.ToClients("Raise", { Seat = 0, On = false }) -- knife held back, ready to throw
Msg.Fly = Net.ToClients("Fly", { Id = 0, Seat = 0, From = Vector3.Zero, Velocity = Vector3.Zero, Time = 0 }) -- a thrown knife left the hand at server time Time
Msg.Stick = Net.ToClients("Stick", { Id = 0, At = Vector3.Zero, Dir = Vector3.Zero, Normal = Vector3.Zero, Hit = Field.Enum({ "World", "Body", "Bulb", "None" }, "World") })
Msg.Gone = Net.ToClients("Gone", { Id = 0 }) -- the stuck knife is back in the hand
-- A shot, for those who may know where it came from (Public.Knowing). Seat 0: from behind the glass, which everybody may see.
Msg.Shot = Net.ToClients("Shot", { Seat = 0, From = Vector3.Zero, To = Vector3.Zero, Hit = Field.Enum({ "Body", "Bulb" }, "Body") })
Msg.Bang = Net.ToClients("Bang") -- the same for everybody else: there was one, and that is all they are told
-- The revolver of Russian Roulette. Lie: it lies in front of Seat, 0 for the middle of the table. Slide: from there to the seat To. The rest is what
-- whoever sits on Seat does with it; Cock: with To in front of it. And the present of Pass The Present, there are no more than 64 messages: Toss: it
-- comes into the hands of To, out of the dark over their head if Seat is 0. If Seat is To as well it has hit nobody, and comes back from where it
-- lies. Catch: Seat has hit To with it. How it is thrown and where it lands say Raise, Fly and Stick, as of a knife.
Msg.Revolver = Net.ToClients("Revolver", { What = Field.Enum({ "Lie", "Slide", "Spin", "Cock", "Click", "Toss", "Catch" }, "Lie"), Seat = 0, To = 0 })
Msg.Death = Net.ToClients("Death", { Seat = 0, Corpse = Field.Entity(), At = Vector3.Zero, Push = Vector3.Zero, Cause = "", Head = false }) -- Head: by a thrown knife, right there
Msg.Bulb = Net.ToClients("Bulb", { What = Field.Enum({ "Break", "Restore", "Off", "On" }, "On"), At = Vector3.Zero, Quiet = false }) -- Quiet: nobody hears it
Msg.Pop = Net.ToClients("Pop", { Text = "" }) -- one small word by the cursor
Msg.Board = Net.ToClients("Board", { Name = Field.List(""), Wins = Field.List(0) }) -- everybody here, most wins first
-- One of the lists on the walls of the gallery: the ten best of all time, best first.
Msg.Top = Net.ToClients("Top", { List = Field.Enum({ "Coins", "Wins", "Kills" }, "Wins"), Name = Field.List(""), N = Field.List(0) })

-- Only for the one it is about, and never while they play. A thing is a number in Skins.Things, a list says how many there are of each.
-- Taught: they have been through client/Guide.
Msg.Bag = Net.ToClients("Bag", { Coins = 0, Have = Field.List(0), Knife = 0, Gun = 0, Chair = 0, Taught = true })
-- A trade. With nobody it is over, and Done says whether they swapped; not Open: somebody asks for one. Rest: what could still be given.
-- Fair: they may agree to it as it is.
Msg.Deal = Net.ToClients("Deal", { With = Field.Entity(), Open = false, Rest = Field.List(0), Mine = Field.List(0), Theirs = Field.List(0), Turn = 0, Ready = 0, Fair = false, MineOk = false, TheirsOk = false, Done = false })

-- The owner's menu (client/Admin), for nobody else. First everybody who is here, in parallel lists, then what is set for this server.
Msg.Admin = Net.ToClients("AdminMenu", { -- "Admin" is a name of the engine
	Who = Field.List(Field.Entity()),
	Coins = Field.List(0),
	Plays = Field.List(false), -- at the table and alive
	Muted = Field.List(false),
	Frozen = Field.List(false),
	Out = Field.List(false), -- sits out
	Vip = Field.List(false),
	Mode = "", -- the next one, if it was chosen
	Betrayer = Field.Entity(), -- the next one, if it was chosen
	Paused = false,
	Double = false,
	Locked = false,
	Timer = false, -- there is a time that can be cut short
})
Msg.Bans = Net.ToClients("Bans", { Name = Field.List(""), Key = Field.List(""), Page = 1, Pages = 1 }) -- the newest first
Msg.Notice = Net.ToClients("Notice", { Text = Field.Buffer(240), Own = false }) -- what the owner wants everybody to read. Own: what came of their order

-- Clients to server ---------------------------------------------------------------------------

Msg.Hello = Net.ToServer("Hello") -- this client is ready for the full state
Msg.PointAt = Net.ToServer("PointAt", { Seat = 0, At = Vector3.Zero }, { Reliable = false })
Msg.Choose = Net.ToServer("Choose", { Seat = 0 })
Msg.Stab = Net.ToServer("Stab", { Dir = Vector3.Zero }, { Timing = "Input" })
Msg.Hold = Net.ToServer("Hold", { On = false })
Msg.Throw = Net.ToServer("Throw", { From = Vector3.Zero, Dir = Vector3.Zero, Power = 0 }, { Timing = "Input" })
Msg.Fire = Net.ToServer("Fire", { Seat = 0 }) -- the gun, at whoever sits there; 0: at the bulb. The own seat: take the risk with the revolver
Msg.Spin = Net.ToServer("Spin") -- its cylinder
Msg.SitOut = Net.ToServer("SitOut", { On = false })
Msg.Wish = Net.ToServer("Wish", { Key = "" }) -- the vote for the next mode: a Key of Msg.Ballot, "" takes it back
Msg.Learnt = Net.ToServer("Learnt") -- through with client/Guide, for the first time
Msg.Wear = Net.ToServer("Wear", { Thing = 0 }) -- put it on, or take it off
Msg.Crate = Net.ToServer("Crate", { Group = "" }) -- pay for the one with these things and open it
Msg.Trade = Net.ToServer("Trade", { With = Field.Entity() }) -- ask somebody, or say yes; nobody: stop
Msg.Give = Net.ToServer("Give", { Thing = 0, More = false }) -- one more of it, or one less
Msg.Agree = Net.ToServer("Agree", { Turn = 0 }) -- to what was on the screen then
-- An order of the owner: see server/Admin. Others: it is for everybody but the owner, not for Who.
Msg.Order = Net.ToServer("Order", { What = "", Who = Field.Entity(), Others = false, N = 0, Key = "", Text = Field.Buffer(240) })

return Msg
