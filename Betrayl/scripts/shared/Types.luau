--!strict
-- The gun of Who Did It is a secret, the revolver of Russian Roulette is not, and neither is the present.
export type Weapon = "None" | "Knife" | "Gun" | "Revolver" | "Present"
export type Cause = "Knife" | "Gun" | "Vote" | "Time" | "Lost" | "Left" | "Blast"

-- Server: one person at the table for the length of a game.
export type Guest = {
	Seat: number, -- 1..16, fixed for the game
	Name: string,
	Player: Entity?, -- nil once they have left
	Body: Entity, -- the character
	Alive: boolean,
	Up: boolean, -- out of the chair and free to walk
	Weapon: Weapon,
	Knife: string, -- the material of their knife
	Gun: string, -- and of the gun, whenever they have one in the hand
	Heads: number, -- how many they have killed by a headshot
	Kills: number, -- and in any way
	Target: number, -- seat they point at while a vote runs, 0 = nobody
	Aim: Vector3?, -- the world point they point at
	-- What this person may do right now; server/Public tells their client.
	-- Bullets left; with a knife or the present 1 while it is in the hand and may be used, else 0; with the revolver 1 while they may pull the trigger.
	Shots: number,
	Point: boolean, -- pointing counts
	Pick: boolean, -- a click on somebody chooses them
	Spin: boolean, -- may spin the cylinder first
	Sees: boolean, -- sees in the dark
}

export type Death = {
	Cause: Cause,
	Killer: Guest?,
	At: Vector3, -- where it hit
	Push: Vector3, -- direction and strength the body is thrown
	Head: boolean?, -- a thrown knife hit the head
}

-- What a mode gives back and what the round loop needs to know about it.
export type Mode = {
	Key: string,
	Title: string, -- "Duel Vote"
	Rule: string, -- a few words, shown in brackets behind the title
	Least: number, -- people needed
	Limited: boolean?, -- only here for a while: see Config.Limited
	Run: () -> { Guest }, -- yields until somebody has won; returns the winners (may be empty)
}

-- A block of what a knife hits of a table: in the space of the part, measured from its middle. Rake leans it back (z per y), Round is the radius of a
-- round one.
export type Block = { Min: Vector3, Max: Vector3, Rake: number, Round: number? }

-- What parts of a room wear: the surface of one of the engine's materials, in a colour of our own. Tile: units across one repeat of it. Rough, Metal
-- and Relief are factors, 1 is as the engine has it, and above 1 Rough does nothing: what is to shine less has Dull instead, from 0 for a mirror to 1
-- for chalk, the same all over. Then Metal is 0 if nothing is said; 1 keeps something dark from looking dusty in the light. Gone: it is not in this
-- room at all.
export type Cloth = { Like: string, Color: Color, Tile: number?, Rough: number?, Metal: number?, Relief: number?, Dull: number?, Gone: boolean? }

-- One of the rooms a game can be in: shared/Rooms.
export type Room = {
	Key: string,
	-- By what a part is called, without its side and its number: Wainscot, Post, Floor. The walls, floor, beams and lamp that all rooms share, and what
	-- only this one has. What is not in here looks as in the map.
	Clothes: { [string]: Cloth },
	-- Small, Middle and Big: which part of the map each table is, and its wood. Their measures are in shared/Config. Shadow: what lies under it on the
	-- lowest graphics setting, this floor in the shade and so wide; nil for planks as in the Parlour.
	Tables: { [string]: { Part: string, Wood: { Block }, Shadow: { Color: Color, Wide: number }? } },
	Lamp: { Tint: Color?, Strong: number }, -- the light of its bulb: nil for the colour in the map, 1 for as strong as there
}

-- Client: one chair as everybody may see it.
export type SeatView = {
	Seat: number,
	Body: Entity?,
	Alive: boolean,
	Up: boolean,
	Weapon: string,
	Gun: string, -- the material of a gun in this hand. It says nothing about who has one
	Votes: number,
}

return nil
