--!strict
-- Numbers worth tuning, after those that only describe the room (source/map/build_map.py has the same ones: change both or neither).
-- Distances are in units, times in seconds.
local Config = {
	Seats = 16,

	-- Modes that are only here for a while. To take one out of the game delete its word: then nobody can vote for it, chance never picks it, and the
	-- tutorial and the owner's menu do not know it.
	Limited = { "Present" } :: { string },

	Room = { Half = 26, Ceiling = 18, GalleryFloor = 5, GalleryInner = 27, GalleryOuter = 39 },
	Chair = { Ring = 12, Behind = 3.6, Size = Vector3.new(2.3, 4.7, 2.3) },
	-- The tables. A game takes the first one with a chair for everybody: Most is how many it has, and only each Every'th of the sixteen stands at it, the
	-- others are out of the room. Half: from its middle to its edge, along its sides or, if it is Round, all around. Ring: to the chairs. Near: from
	-- there somebody can be chosen in Duck Duck Stab, as nobody chooses across the table. At a smaller one everybody sits closer to the bulb: it
	-- gives Weak times its light there, and that reaches Short times as far.
	Tables = {
		{ Key = "Small", Most = 4, Every = 4, Round = false, Half = 3.3, Ring = 5.05, Near = 4.5, Weak = 0.52, Short = 0.8 },
		{ Key = "Middle", Most = 8, Every = 2, Round = true, Half = 5.5, Ring = 7.25, Near = 5.5, Weak = 0.6, Short = 0.87 },
		{ Key = "Big", Most = 16, Every = 1, Round = true, Half = 10.25, Ring = 12, Near = 8, Weak = 1, Short = 1 },
	},
	-- Which of them is in the room now, and which room that is: a Key of shared/Rooms. The server decides it while nobody can see it (server/Furniture,
	-- server/Decor), clients hear of it (client/State).
	Size = 3,
	Place = "Parlour",
	RootHeight = 3, -- a character's centre above the floor it stands or sits on
	Lamp = { At = Vector3.new(0, 11, 0) },

	Time = {
		Lobby = 15, -- gathering before a game
		Learn = 120, -- how to play, for newcomers: that long the games begin without them. 0: nobody is shown it
		Blink = 0.35, -- the light is off before people change places: their screens have to be black by then, also on a slow line
		Title = 4, -- the mode's name and rule
		Win = 6,
		Dusk = 1, -- black screens before the gun comes up
		Night = 12,
		NightReturn = 1, -- the gun is gone, the screens are still black
		Reveal = 3,
		Vote = 14,
		DuelVote = 10,
		Pick = 15, -- long enough to walk twice round the table
		DuelReady = 3,
		Draw = 1, -- the same when one has just walked up to the other: the fight begins right there
		Duel = 40,
		Brawl = 90, -- Free For All: after that somebody is shot every few seconds
		Pull = 10, -- Russian Roulette: to choose whom to shoot at
		Slide = 0.6, -- the revolver on its way over the table
		Twirl = 1, -- the cylinder spins
		Cock = 1.2, -- from the click of the hammer until everybody knows
		Toss = 0.6, -- a present falls into somebody's hands
		FuseLeast = 9, -- Pass The Present: after so long it goes off, or later
		FuseMost = 18, -- and not after more than that
		After = 2, -- a breath between two steps
		Corpse = 2.5, -- how long the dead watch their own body
	},

	Walk = 16,
	Jump = 50,

	Knife = {
		StabRange = 5,
		StabAngle = 60, -- degrees either side of the aim
		StabEvery = 0.55,
		HoldMin = 0.18, -- a shorter press is a stab, a longer one a throw
		HoldFull = 0.6, -- throw power is full from here on
		SpeedMin = 60,
		SpeedMax = 105,
		Gravity = 40,
		Radius = 0.35,
		Life = 3,
		Return = 1.8, -- a thrown knife is back in the hand after this
	},

	-- The present of Pass The Present is thrown like the knife: held back as long, and as fast. Only this is different.
	Present = {
		Radius = 0.8, -- as close to somebody as that, and they have it
		Edge = 0.5, -- half its thickness, where it meets a wall
		Lies = 0.5, -- if it has hit nobody it lies there for so long
		Back = 0.4, -- and then takes so long back into the hands that threw it
		Catch = 0.3, -- whoever has caught it cannot throw it sooner than that
	},
}

-- Whether a mode that is only here for a while still is.
function Config.Runs(Key: string): boolean
	return table.find(Config.Limited, Key) ~= nil
end

-- Both at a chair and behind it people face the centre.
function Config.Facing(Seat: number): Rotation
	return Rotation.fromEuler(Vector3.new(0, (Seat - 1) / Config.Seats * 360, 0))
end

-- The table that is in the room.
function Config.Table()
	return Config.Tables[Config.Size]
end

-- Which table so many people sit at.
function Config.Fit(People: number): number
	for Size, T in Config.Tables do
		if People <= T.Most then
			return Size
		end
	end
	return #Config.Tables
end

-- Whether chair 1..16 stands at the table that is in the room.
function Config.Stands(Seat: number): boolean
	return (Seat - 1) % Config.Table().Every == 0
end

-- How far it is from there to the edge of the table that is in the room, seen from above. Below 0 it is beside the table.
function Config.Edge(At: Vector3): number
	local T = Config.Table()
	return T.Half - (if T.Round then Vector3.new(At.X, 0, At.Z).Magnitude else math.max(math.abs(At.X), math.abs(At.Z)))
end

-- Root position of somebody sitting on chair 1..16.
function Config.Seat(Seat: number): Vector3
	return Config.Facing(Seat):Apply(Vector3.new(0, 0, Config.Table().Ring)) + Vector3.new(0, Config.RootHeight, 0)
end

-- How far it is from a place to somebody on chair 1..16, on the floor.
function Config.Gap(At: Vector3, Seat: number): number
	return ((At - Config.Seat(Seat)) * Vector3.new(1, 0, 1)).Magnitude
end

-- Where somebody stands after getting up: just behind the chair.
function Config.Behind(Seat: number): Vector3
	return Config.Facing(Seat):Apply(Vector3.new(0, 0, Config.Table().Ring + Config.Chair.Behind)) + Vector3.new(0, Config.RootHeight, 0)
end

return Config
