--!strict
-- The only place that plays sound. Messages that have a sound of their own are heard here directly, and so is all that makes
-- the room uneasy: the hum, the heart and the last seconds of a countdown. Dread comes from quiet, so there is always a little
-- less than one expects. What a client plays by itself is the same for everybody at the table: it must never say anything about
-- who did it.
local Arsenal = require("@scripts/shared/Arsenal")
local Config = require("@scripts/shared/Config")
local Msg = require("@scripts/shared/Net")
local Rooms = require("@scripts/shared/Rooms")
local State = require("@scripts/client/State.client")
local View = require("@scripts/client/View.client")

-- The mix, to be balanced by hand: 0 is silent, 1 is the file at its full level, 2 twice that. The names are the files in audio/.
local Volumes: { [string]: number } = {
	hum = 0.12, -- the room and its bulb, as long as that burns
	background = 0.3, -- a running game, only for those in the room
	ambience = 0.4, -- a running game, only for those who watch it from the lobby
	heart = 0.5, -- nights, votes and duels; this is the end of a countdown, it starts far softer
	tick = 0.4, -- the last five seconds of a countdown
	breaker = 0.65, -- the light goes off (and, softer, on)
	glass = 0.8, -- the bulb bursts
	gunshot = 1,
	swing = 0.22, -- a stab, whether it hits or not
	throw = 0.21, -- a knife leaves the hand
	stab = 0.8, -- a knife hits somebody
	thunk = 0.64, -- a knife sticks in wood
	toll = 0.75, -- a death
	coin = 0.3, -- the own coins become more, or less
	crate = 0.4, -- the own crate opens; the lid lands 0.52 s after the start, see client/Shelf
	spin = 0.5, -- the cylinder of the revolver
	cock = 0.5, -- its hammer goes back
	click = 0.6, -- and falls on an empty chamber
	slide = 0.22, -- the revolver on its way over the table; it stops with a knock, see Knock
	beep = 0.2, -- the present, faster and faster
	catch = 0.8, -- it lands in somebody's hands, or, deeper and softer, somewhere else
	blast = 1.3, -- and goes off
	draw = 0.3, -- knives are handed out
	headshot = 1.1, -- a thrown knife hits a head: instead of stab
	clang = 0.8, -- a knife hits stone, metal or glass: instead of thunk
	fall = 0.3, -- a body lands on the floor
	night = 0.05, -- the light is gone, and a man breathes out right behind you
	title = 0.9, -- the next mode
	verdict = 0.25, -- the vote has hit somebody
	win = 0.35, -- somebody has won
	tap = 0.13, -- a click in a menu
	wear = 0.15, -- the own skin is put on: instead of tap
	rare = 0.35, -- what jumps out of the own crate is rare: see Rare
	deal = 0.35, -- a trade is done
	house = 0.17, -- each room has a voice, see Voices: the Parlour
	cellar = 0.16, -- the Cellar
	butcher = 0.1, -- the Butcher
	den = 0.25, -- the Den
}

-- Near: up to this many units away a sound keeps its full level. Vary: how far its pitch may stray each time, and its level twice as far.
local Usual = { Near = 12, Vary = 0.05 }
local Nature: { [string]: typeof(Usual) } = {
	heart = { Near = 12, Vary = 0.012 },
	tick = { Near = 12, Vary = 0.012 },
	breaker = { Near = 22, Vary = 0.02 },
	glass = { Near = 22, Vary = 0.04 },
	gunshot = { Near = 34, Vary = 0.025 },
	toll = { Near = 34, Vary = 0.004 },
	crate = { Near = 12, Vary = 0 }, -- the same for every thing that can be in it
	rare = { Near = 12, Vary = 0 },
	slide = { Near = 12, Vary = 0.01 }, -- its knock has to come when the revolver stops
	beep = { Near = 16, Vary = 0 },
	blast = { Near = 34, Vary = 0.02 },
	night = { Near = 12, Vary = 0.03 },
	title = { Near = 22, Vary = 0.02 }, -- Near = 22: as loud for everybody at the table, softer for the lobby
	verdict = { Near = 22, Vary = 0.02 },
	win = { Near = 22, Vary = 0.004 },
	house = { Near = 30, Vary = 0 }, -- the rooms: as loud wherever somebody sits, and the same for all
	cellar = { Near = 30, Vary = 0 },
	butcher = { Near = 30, Vary = 0 },
	den = { Near = 30, Vary = 0 },
}
-- Past Near the level is Near / (Near + Fall * (distance - Near)): a stab on the far side of the table keeps six tenths, the
-- one farthest from a watcher in the gallery a third. Far lies behind the last corner of the gallery.
local Fall, Far = 0.7, 160
local Close = 3 -- what happens this close to the camera sounds in both ears: the own gun would otherwise be in the right one only
local Twin = 0.03 -- the same sound twice within this time is only one that is louder: the second waits a moment
local TollAfter = 0.9 -- the bell waits for the shot to die away
local TollLevel: { [string]: number } = { Duel = 0.45, Night = 0.4, Turn = 0.45 } -- 1 in every other phase
local FallAfter = { Up = 0.3, Seated = 0.55 } -- so long it takes until somebody lies on the floor: from their feet, or out of a chair
local TitleAfter = 0.4 -- the light is on by then, and its click is over
local Dies = { Off = 0.7, Break = 1.5 } -- so long the breaker and the glass can be heard: then comes the breath
local Knock = 0.37 -- the revolver stops: at that moment of audio/slide.ogg, and Config.Time.Slide after it was pushed
local Rare = 4 -- percent
local Middle = Vector3.new(0, 3, 0) -- of the table: where the table itself is heard
-- Phases with a heartbeat: how loud it is when a countdown starts, and when it runs out. It stays low at night: people listen for the shot.
local Fear: { [string]: { From: number, To: number } } = {
	Night = { From = 0.15, To = 0.4 },
	Vote = { From = 0.15, To = 1 },
	Duel = { From = 0.4, To = 1 },
	Turn = { From = 0.15, To = 0.6 },
}

local Sfx = {}
local Heard: { [string]: number } = {} -- when a sound last started
local Asked: { [string]: number } = {} -- when another module last asked for it
local Drone = { Body = nil :: Entity?, Level = 0, Speed = 1 }
-- What lies under a running game. Both run all the time and are only turned up and down, so that they do not begin with the same note each time.
local Beds: { [string]: { Inside: boolean, Level: number, Body: Entity? } } = {
	background = { Inside = true, Level = 0 },
	ambience = { Inside = false, Level = 0 }, -- for whoever died, came too late or sits out
}
local Comes, Goes = 5, 2.5 -- how many seconds that takes
local Bulb = { Body = nil :: Entity?, Usual = 0 }
local Beat = { Level = 0, Tempo = 1, Wait = 0 }
local Fright = 0 -- until then the heart races: the revolver points at this player. It also does while they have the present
local Clock = { Ends = 0, Length = 1, Second = 0 }
local Loaded, Patience = false, 20 -- whether the sounds have come, and how many seconds to wait for a sign of it
-- The voice of each room: now and then something is heard that nobody can see, just loud enough to look up. Out: how far from the middle, on all four
-- sides. High: over the floor. Walks: it does not stay there.
local Voices: { [string]: { Sound: string, Out: number, High: number, Walks: boolean? } } = {
	Parlour = { Sound = "house", Out = 13, High = 21, Walks = true }, -- somebody upstairs
	Cellar = { Sound = "cellar", Out = 26.5, High = 2 }, -- a radiator at the wall
	Butcher = { Sound = "butcher", Out = 32, High = 3 }, -- the cooling machine behind it
	Den = { Sound = "den", Out = 30, High = 8 }, -- somebody with a glass behind the mirrors
}
local Every, Stray = 77.5, 32.5 -- seconds from one to the next, and how many more or less that may be
local Early, Rest, Late = 15, 4, 8 -- none so soon after a game has begun, so soon after a shot or a death, and so shortly before a countdown ends
local Voice = { Began = math.huge, Second = 0, Heard = -1 } -- when this game began, the last second looked at, and which one came last
local Struck = -math.huge -- the last shot, death or broken bulb
local Before = { Phase = "", Text = "", Armed = nil :: { [number]: boolean }? } -- the last messages: the phase, the words, and who had a knife
local Unheard: { string } = {} -- files to fetch
local Hush = 0 -- until then the hum only drifts to where it belongs: the room is being put back into place, and nobody should hear it

local function File(Name: string): string
	return `audio/{Name}.ogg`
end

local function Since(When: number?): number
	return if When then os.clock() - When else math.huge
end

local function Between(Low: number, High: number): number
	return Low + (High - Low) * math.random()
end

local function Toward(From: number, To: number, Step: number): number
	return if From < To then math.min(To, From + Step) else math.max(To, From - Step)
end

-- A file is only fetched when it is first played, and that sound comes late. So each is played once, unheard, and once more when anything can be
-- heard: of what was asked for until then the engine keeps only 32. And a few in every frame, because it cannot take many more than that at once.
local function Ask()
	for Name in Volumes do
		table.insert(Unheard, Name)
	end
end

-- Whoever has just joined hears nothing until the files are there. The engine would save up what happens meanwhile and play all of it at once.
local function Listen(Dt: number)
	local Speaker, Was = Drone.Body and Drone.Body.Sound, Loaded
	Patience -= Dt
	Loaded = Loaded or Patience < 0 or (Speaker ~= nil and Speaker.Playing) -- it hums as soon as anything can be heard
	if Loaded and not Was then
		Ask()
	end
	for _ = 1, math.min(#Unheard, 4) do
		Audio.Play(File(table.remove(Unheard) :: string), { Volume = 0 })
	end
end

local function Play(Name: string, At: Vector3?, Volume: number?, Pitch: number?)
	if not Loaded then
		return
	end
	local Is = Nature[Name] or Usual
	if Since(Heard[Name]) < Twin then
		task.delay(Between(0.06, 0.15), Play, Name, At, Volume, Pitch)
		return
	end
	Heard[Name] = os.clock()
	local Level = Volumes[Name] * (Volume or 1) * Between(1 - Is.Vary * 2, 1 + Is.Vary * 2)
	local Speed = (Pitch or 1) * Between(1 - Is.Vary, 1 + Is.Vary)
	local Camera = World.Viewport.Camera
	local Ear = Camera and Camera.Position
	if At and Ear and (At - Ear).Magnitude > Close then
		Audio.PlayAt(File(Name), At, {
			Volume = Level,
			PlaybackSpeed = Speed,
			RollOffMinDistance = Is.Near,
			RollOffMaxDistance = Far,
			RollOffScale = Fall,
		})
	else
		Audio.Play(File(Name), { Volume = Level, PlaybackSpeed = Speed })
	end
end

-- The same a moment later, unless the room is being put back into place by then.
local function Soon(After: number, Name: string, At: Vector3?, Volume: number?)
	task.delay(After, function()
		if os.clock() > Hush then
			Play(Name, At, Volume)
		end
	end)
end

-- Something that walks while it is heard.
local function Wander(Name: string, From: Vector3, To: Vector3, Seconds: number)
	if Loaded then
		local Body = World.Spawn({
			Name = Name,
			Position = From,
			Lifetime = Seconds + 1,
			Sound = { SoundId = File(Name), Volume = Volumes[Name] },
			SoundAttenuation = { RollOffMinDistance = Nature[Name].Near, RollOffMaxDistance = Far, RollOffScale = Fall },
			SoundBus = { Bus = "SFX" },
		})
		assert(Body.Sound):Play()
		Tween.Play(Body, Component.Position, To, Seconds, { Transition = "Linear" })
	end
end

-- For what this player does: heard at once, the message about it comes later and is silent then. At a place in the world, or
-- everywhere when At is nil. Volume and Pitch are factors, 1 when left out.
function Sfx.Play(Name: string, At: Vector3?, Volume: number?, Pitch: number?)
	Asked[Name] = os.clock()
	Play(Name, At, Volume, Pitch)
end

-- A click on something in a menu, once it has been done: what has a sound of its own needs no other. The two words of whoever has the revolver
-- (client/Choice) are no menu.
function Sfx.Tap()
	if Since(Asked.wear) > Twin and Since(Asked.tap) > Twin and State.Me.Weapon ~= "Revolver" then
		Play("tap")
	end
end

-- The own crate opens. Chance: of what jumps out of it, in percent. Seen: how many seconds later one can see what it is.
function Sfx.Unpack(Chance: number, Seen: number)
	Play("crate")
	if Chance > 0 and Chance <= Rare then
		task.delay(Seen, function()
			if State.Bag then
				Play("rare")
			end
		end)
	end
end

-- True when the message only repeats what this player did and has already heard.
local function Echo(Name: string, Seat: number): boolean
	return Seat == State.Me.Seat and Since(Asked[Name]) < 1
end

-- How brightly the bulb burns on this screen, 0 to 1, stutters included. Measured against its own average of the last seconds,
-- because how bright a healthy bulb is belongs to the map.
local function Shine(Dt: number): number
	if not (Bulb.Body and Bulb.Body:IsAlive()) then
		Bulb.Body = World.Find("Map/Lamp/Bulb")
	end
	local Light = Bulb.Body and Bulb.Body.Light
	if not Light then
		return 1
	end
	local Now = Light.Intensity
	Bulb.Usual = if Bulb.Usual > 0 then Bulb.Usual + (Now - Bulb.Usual) * math.min(1, Dt / 3) else Now
	return if Bulb.Usual > 0 then math.min(1, Now / Bulb.Usual) else 1
end

-- The hum hangs on the light: it flutters and dips with the bulb, and winds down to nothing when that bursts or the power is cut.
-- In the dark every step counts. Only the gallery keeps a little of it: it has lamps of its own, and people wait there for long.
-- It also drifts all the time, so that the loop never quite settles.
local function Hum(Dt: number)
	local Now = os.clock()
	local Quiet = Now < Hush
	local Lit = State.Room.Lamp and (State.Room.Power or Quiet)
	local Level = if Lit then 0.1 + 0.9 * Shine(Dt) ^ 2 elseif State.Me.Role == "Watching" then 0.35 else 0
	Drone.Level = Toward(Drone.Level, Level * (1 + 0.5 * math.noise(Now * 0.07)), Dt * (if Quiet then 0.4 elseif Lit then 12 else 2.5))
	Drone.Speed = Toward(Drone.Speed, if Lit then 1 else 0.7, Dt * (if Quiet then 0.15 else 0.6))
	local Speaker = Drone.Body and Drone.Body.Sound
	if Speaker then
		Speaker.Volume = Volumes.hum * Drone.Level
		Speaker.PlaybackSpeed = Drone.Speed * (1 + 0.03 * math.noise(Now * 0.05, 7))
	end
end

-- Whoever sees the room hears the one, whoever sees the lobby the other, and nobody anything between two games.
local function Under(Dt: number)
	local Phase = State.Room.Phase
	local Runs = Phase ~= "Lobby" and Phase ~= ""
	for Name, Bed in Beds do
		local Here = Runs and View.Inside == Bed.Inside
		Bed.Level = Toward(Bed.Level, if Here then 1 else 0, Dt / (if Here then Comes else Goes))
		local Speaker = Bed.Body and Bed.Body.Sound
		if Speaker then
			Speaker.Volume = Volumes[Name] * Bed.Level ^ 2 -- to the ear that is even
		end
	end
end

local function Countdown(Left: number)
	local Second = math.ceil(Left)
	-- A last call in the middle of a countdown ends with it: that is no new one.
	if math.abs(Clock.Ends - State.Line.Ends) > 0.5 then
		-- Counting starts with the next full second, unless this one has only just begun.
		Clock.Ends, Clock.Length = State.Line.Ends, math.max(Left, 1)
		Clock.Second = if Second - Left < 0.3 then Second + 1 else Second
	end
	if Second < Clock.Second then
		Clock.Second = Second
		if Second >= 1 and Second <= 5 then
			Play("tick")
		end
	end
end

-- The heart grows while a countdown runs out, and races in its last ten seconds. Beats are started one by one instead of
-- looping the file, so that its voice does not climb with the tempo. It stops for whoever dies.
local function Heart(Dt: number, Left: number)
	local Calm = if State.Me.Role == "Guest" then Fear[State.Room.Phase] else nil
	local Counting = Clock.Ends > 0
	local Passed = if Counting then math.clamp(1 - Left / Clock.Length, 0, 1) else 0
	local Hurry = if Counting then math.clamp(1 - Left / 10, 0, 1) else 0
	if Calm and (os.clock() < Fright or State.Me.Weapon == "Present") then
		Beat.Level, Beat.Tempo, Hurry = 1, math.max(Beat.Tempo, 1.6), 1
	end
	Beat.Level = Toward(Beat.Level, if Calm then Calm.From + (Calm.To - Calm.From) * Passed ^ 2 else 0, Dt / 2)
	Beat.Tempo += (1 + 0.85 * Hurry - Beat.Tempo) * math.min(1, Dt * 1.5) -- follows a new countdown without a jump
	Beat.Wait -= Dt * Beat.Tempo
	if Beat.Level > 0 and Beat.Wait <= 0 then
		Beat.Wait = 1
		Play("heart", nil, Beat.Level, 0.8 + 0.2 * Beat.Tempo)
	end
end

local function BodyAt(Seat: number): Vector3
	local View = State.Seats[Seat]
	local Body = View and View.Body
	return Body and Body:IsAlive() and Body.Position or Config.Seat(Seat)
end

-- Whether a knife rings on this part of the room, or sticks in it. What the part wears says shared/rooms, and how heavy that stuff is the engine:
-- wood and cloth are lighter than water. Bricks as fine as a weave are cloth too, a smooth surface with metal in it is steel, and what one can see
-- through is glass. Whatever wears nothing is wood.
local function Hard(Part: Entity): boolean
	local C = Rooms.Of(Config.Place).Clothes[Rooms.Kind(Part)]
	if not C then
		return Part.Transparency ~= nil
	elseif C.Like == "SmoothPlastic" then
		return (C.Metal or 0) > 0.5
	end
	local Stuff = Materials.GetMaterial(C.Like)
	local Physics = Stuff and Stuff.Physics
	return Physics ~= nil and (Physics.Density or 0) > 1 and (C.Tile or math.huge) > 2
end

-- Somebody has reached the floor. At night nobody at the table may hear where that is.
local function Land(Corpse: Entity?, At: Vector3)
	local Blind = State.Room.Dark and State.Me.Role == "Guest"
	if os.clock() > Hush then
		Play("fall", if Blind then nil elseif Corpse and Corpse:IsAlive() then Corpse.Position or At else At)
	end
end

-- A man breathes out right behind whoever is at the table, once it has become quiet again.
local function Breathe(After: number)
	if State.Playing() then
		task.delay(After, function()
			if State.Playing() then
				Play("night")
			end
		end)
	end
end

-- Knives are handed out. The own one is close, of all the others only the two nearest are heard, one after the other: a whole table would be noise.
local function Draw()
	local Was, Now, Others = Before.Armed, {}, {} :: { Vector3 }
	local After = if Since(Heard.verdict) < 0.2 then 0.5 else 0 -- first the blow that says who has to fight, then the knives
	for Seat, Person in State.Seats do
		Now[Seat] = Person.Weapon == "Knife"
		if not Now[Seat] or not Was or Was[Seat] then
			continue
		elseif Seat == State.Me.Seat then
			Soon(After, "draw")
		else
			table.insert(Others, BodyAt(Seat))
		end
	end
	Before.Armed = Now
	local Camera = World.Viewport.Camera
	local Ear = Camera and Camera.Position or Middle
	table.sort(Others, function(A: Vector3, B: Vector3)
		return (A - Ear).Magnitude < (B - Ear).Magnitude
	end)
	for I = 1, math.min(#Others, 2) do
		Soon(After + I * Between(0.1, 0.16), "draw", Others[I], 0.6)
	end
end

-- Somebody was chosen, or has won: the words say so, to everybody in their own time (server/Say). Nobody is not somebody.
local function Read()
	local Text, Was = State.Line.Text, Before.Text
	Before.Text = Text
	if Text == Was or os.clock() < Hush then
		return
	end
	local Chosen, Winner = string.match(Text, "^(.+) was chosen$"), string.match(Text, "^(.+) wins?$")
	if Chosen and Chosen ~= "Nobody" then
		Play("verdict", Middle)
	elseif Winner and Winner ~= "Nobody" then
		Play("win", Middle)
	end
end

local function Go()
	local Was, Phase = Before.Phase, State.Room.Phase
	Before.Phase = Phase
	if Phase == Was or Was == "" then
		return
	elseif Phase == "Title" then
		Voice.Began, Hush = World.Clock.ServerTime, 0
		Soon(TitleAfter, "title", Middle)
	elseif Phase == "Win" or Phase == "Lobby" then
		Voice.Began = math.huge
	elseif Phase == "Duel" and Was == "Vote" then
		Play("verdict", Middle) -- the two who have to fight
	end
end

-- Chance that is the same for everybody in this room: from 0 to 1, for each N another one.
local function Lot(N: number, Salt: number): number
	return math.sin(N * 12.9898 + Salt * 78.233 + string.byte(Config.Place)) * 43758.5453 % 1
end

-- When the room may be heard for the Nth time.
local function Due(N: number): number
	return N * Every + Lot(N, 1) * Stray
end

-- A place on all four sides of the middle. Way: 0 to 1 goes once round.
local function Around(Way: number, Out: number, High: number): Vector3
	local X, Z = math.sin(2 * math.pi * Way), math.cos(2 * math.pi * Way)
	return Vector3.new(X, 0, Z) * (Out / math.max(math.abs(X), math.abs(Z))) + Vector3.YAxis * High
end

-- The voice of the room. Everybody at the table hears it at the same moment and from the same place, without a message: all of it is counted out of
-- the clock of the server. When it is due it waits for a quiet moment, but it never comes too close to the next. Each second has a lot of its own, or
-- it would always be heard as soon as a countdown begins.
local function Murmur()
	local Now = World.Clock.ServerTime
	local Second = math.floor(Now)
	if Second == Voice.Second then
		return
	end
	Voice.Second = Second
	local N, V = Second // Every, Voices[Config.Place]
	N -= if Due(N) > Second then 1 else 0
	local Quiet = State.Room.Power and State.Line.Ends - Now > Late and Since(Struck) > Rest
	if N == Voice.Heard or Due(N) < Voice.Began + Early or Second > Due(N + 1) - Every + Stray or not Quiet or Lot(Second, 2) > 1 / 3 then
		return
	end
	Voice.Heard = N
	local Way = N * 0.618 -- never twice from the same side
	if not V or State.Me.Role ~= "Guest" then
		return
	elseif V.Walks then
		Wander(V.Sound, Around(Way, V.Out, V.High), Around(Way + 0.12, V.Out, V.High), 3)
	else
		Play(V.Sound, Around(Way, V.Out, V.High))
	end
end

-- A sound that never ends and comes from everywhere. Nobody hears it before it is turned up.
local function Loop(Name: string): Entity
	local Body = World.Spawn({ Name = Name, Sound = { SoundId = File(Name), Looped = true, Volume = 0 }, SoundBus = { Bus = "SFX" } })
	Body:Remove(Component.Position) -- with one it would sound from the middle of the floor
	assert(Body.Sound):Play()
	return Body
end

function Sfx.Start()
	Ask()
	Drone.Body = Loop("hum")
	for Name, Bed in Beds do
		Bed.Body = Loop(Name)
	end

	Net.On(Msg.Bulb, function(Data)
		if Data.Quiet then
			Hush = os.clock() + 3
		elseif Data.What == "Break" then
			Struck = os.clock()
			Play("glass", Data.At :: Vector3)
			Breathe(Dies.Break)
		elseif Data.What == "Off" then
			Play("breaker", Config.Lamp.At)
			if State.Room.Lamp then -- a broken bulb does not go out once more
				Breathe(Dies.Off)
			end
		else
			Play("breaker", Config.Lamp.At, 0.5, 1.3)
		end
	end)
	Net.On(Msg.Shot, function(Data)
		Struck = os.clock()
		if not Echo("gunshot", Data.Seat) then
			Play("gunshot", Data.From :: Vector3)
		end
	end)
	Net.On(Msg.Revolver, function(Data)
		if Data.What == "Spin" or Data.What == "Cock" or Data.What == "Click" then
			Play(string.lower(Data.What), BodyAt(Data.Seat :: number))
		elseif Data.What == "Slide" then
			Soon(Config.Time.Slide - Knock, "slide", BodyAt(Data.To :: number))
		elseif Data.What == "Catch" then
			Play("catch", BodyAt(Data.To :: number))
		elseif Data.What == "Toss" then
			local To = Data.To :: number
			Soon(if Data.Seat == To then Config.Present.Back else Config.Time.Toss, "catch", BodyAt(To))
		end
		if Data.What == "Cock" and Data.To == State.Me.Seat then
			Fright = os.clock() + Config.Time.Cock
		end
	end)
	Net.On(Msg.Bang, function()
		Struck = os.clock()
		Play("gunshot") -- from everywhere: nobody at the table may hear who it was
	end)
	Net.On(Msg.Swing, function(Data)
		if not Echo("swing", Data.Seat) then
			Play("swing", BodyAt(Data.Seat))
		end
	end)
	Net.On(Msg.Fly, function(Data)
		if not Echo("throw", Data.Seat) then
			Play("throw", Data.From :: Vector3)
		end
	end)
	Net.On(Msg.Stick, function(Data)
		if State.Gift() then
			if Data.Hit == "World" then
				Play("catch", Data.At :: Vector3, 0.7, 0.8)
			end
		elseif Data.Hit == "World" then -- a Body is heard when the word of the death comes, together with this one
			local At, Dir, Bulb = Data.At :: Vector3, Data.Dir :: Vector3, World.Find("Map/Lamp/Bulb")
			local Hit = Arsenal.Solid(At - Dir * 0.5, Dir, Arsenal.Edge, if Bulb then { Bulb } else nil)
			Play(if Hit and Hard(Hit.Entity) then "clang" else "thunk", At)
		end
	end)
	Net.On(Msg.Death, function(Data)
		Struck = os.clock()
		if Data.Cause == "Knife" then
			Play(if Data.Head then "headshot" else "stab", Data.At :: Vector3)
		elseif Data.Cause == "Blast" then
			Play("blast", Data.At :: Vector3)
		end
		local Person = State.Seats[Data.Seat :: number]
		task.delay(if Person and Person.Up then FallAfter.Up else FallAfter.Seated, Land, Data.Corpse, Data.At :: Vector3)
		Soon(TollAfter, "toll", nil, TollLevel[State.Room.Phase])
	end)
	Net.On(Msg.Deal, function(Data)
		if Data.Done and not Data.With then
			Play("deal")
		end
	end)
	State.SeatsChanged:Connect(Draw)
	State.LineChanged:Connect(Read)
	State.RoomChanged:Connect(Go)
end

function Sfx.Update(Dt: number)
	Listen(Dt)
	local Left = if State.Line.Ends > 0 then State.Line.Ends - World.Clock.ServerTime else 0
	Countdown(Left)
	Heart(Dt, Left)
	Hum(Dt)
	Under(Dt)
	Murmur()
end

return Sfx
