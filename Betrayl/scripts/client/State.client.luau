--!strict
-- What the server last told this client. Other client modules read the tables and listen to the signals.
local Signal = require("@luduvo/signal")
local Config = require("@scripts/shared/Config")
local Msg = require("@scripts/shared/Net")
local Types = require("@scripts/shared/Types")

local State = {
	Me = { Role = "Watching", Seat = 0, Up = false, Weapon = "None", Shots = 0, Point = false, Pick = false, Spin = false, Sees = false, SitOut = false },
	Room = { Phase = "", Mode = "", Dark = false, Lamp = true, Power = true, Size = 3, Place = "Parlour", Lit = 0, Burns = 0 }, -- no phase: nothing heard yet
	Line = { Text = "", Ends = 0 },
	Seats = {} :: { [number]: Types.SeatView },
	Board = {} :: { { Name: string, Wins: number } }, -- everybody on this server
	Own = { Coins = 0, Have = {} :: { number }, Knife = 0, Gun = 0, Chair = 0, Taught = true }, -- the own bag
	Deal = { With = nil :: Entity?, Open = false, Rest = {} :: { number }, Mine = {} :: { number }, Theirs = {} :: { number }, Turn = 0, Ready = 0, Fair = false, MineOk = false, TheirsOk = false, Done = false },
	Bag = false, -- the bag is open: nobody walks meanwhile
	Reading = false, -- how to play is (client/Guide), the same
	Menu = false, -- the engine's menu is open. Only its signal tells: Settings.MenuOpen stays false.
	Shift = false, -- shift lock is on: the camera looks over the right shoulder, and the body faces the same way (client/Lock)
	Locked = false, -- and the mouse is held in the middle of the screen: not while something else needs it
	MeChanged = Signal.new(), -- each fires with no arguments after its table changed
	RoomChanged = Signal.new(),
	LineChanged = Signal.new(),
	SeatsChanged = Signal.new(),
	BoardChanged = Signal.new(),
	OwnChanged = Signal.new(),
	DealChanged = Signal.new(),
	ReadingChanged = Signal.new(),
}

local function Take(Into: any, From: any)
	for Key, Value in From do
		Into[Key] = Value
	end
end

function State.Start()
	Net.On(Msg.Me, function(Data)
		Take(State.Me, Data)
		State.MeChanged:Fire()
	end)
	Net.On(Msg.Room, function(Data)
		Take(State.Room, Data)
		State.Room.Dark = Data.Phase == "Night"
		Config.Size, Config.Place = Data.Size, Data.Place
		State.RoomChanged:Fire()
	end)
	Net.On(Msg.Line, function(Data)
		State.Line.Text, State.Line.Ends = buffer.tostring(Data.Text), Data.Ends
		State.LineChanged:Fire()
	end)
	Net.On(Msg.Seats, function(Data)
		table.clear(State.Seats)
		for I = 1, #Data.Seat do
			State.Seats[Data.Seat[I]] = {
				Seat = Data.Seat[I],
				Body = Data.Body[I],
				Alive = Data.Alive[I],
				Up = Data.Up[I],
				Weapon = Data.Weapon[I],
				Gun = Data.Gun[I],
				Votes = Data.Votes[I],
			}
		end
		State.SeatsChanged:Fire()
	end)
	Net.On(Msg.Board, function(Data)
		State.Board = {}
		for I = 1, #Data.Name do
			State.Board[I] = { Name = Data.Name[I], Wins = Data.Wins[I] }
		end
		State.BoardChanged:Fire()
	end)
	Net.On(Msg.Bag, function(Data)
		Take(State.Own, Data)
		State.OwnChanged:Fire()
	end)
	Net.On(Msg.Deal, function(Data)
		State.Deal.With = nil -- a message without somebody has no such key
		Take(State.Deal, Data)
		State.DealChanged:Fire()
	end)
	Settings.MenuOpenChanged:Connect(function(Open: boolean)
		State.Menu = Open
	end)
	Net.Send(Msg.Hello)
end

-- Somebody in the middle of a game has no bag and nothing to read. The server asks the same: server/Public.Playing.
function State.Playing(): boolean
	return State.Room.Phase == "" or (State.Me.Role == "Guest" and State.Room.Phase ~= "Win")
end

-- The time between two games, when people change places, and the room with its table becomes another one: always in the dark.
function State.Idle(): boolean
	local Phase = State.Room.Phase
	return Phase == "Lobby" or Phase == "Title" or Phase == "Win"
end

-- Whether what is thrown in this game is the present, and not a knife: it is held back, flies and lands with the same messages.
function State.Gift(): boolean
	return State.Room.Mode == "Present"
end

-- Whether a shot from this seat is one that the player has seen and heard already, when they clicked. Not so with the revolver: only the server
-- knows whether it goes off.
function State.Fired(Seat: number): boolean
	return Seat == State.Me.Seat and State.Me.Weapon ~= "Revolver"
end

-- The seat whose character this entity belongs to, or nil.
function State.SeatOf(Part: Entity?): Types.SeatView?
	if not Part then
		return nil
	end
	for _, View in State.Seats do
		local Body = View.Body
		if Body and (Part == Body or Part:IsDescendantOf(Body)) then
			return View
		end
	end
	return nil
end

return State
