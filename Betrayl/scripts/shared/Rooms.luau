--!strict
-- The rooms a game can be in. The walls, the glass and the gallery are always the same, and so is where people sit: in each room they only wear
-- something else, other things stand around, and there are three tables of its own. The files are in shared/rooms, the parts in the folder Rooms of the
-- map: what is not needed waits 30 units under its place.
local Config = require("@scripts/shared/Config")
local Types = require("@scripts/shared/Types")

local Rooms = {
	All = {
		require("./rooms/Parlour"),
		require("./rooms/Cellar"),
		require("./rooms/Butcher"),
		require("./rooms/Den"),
	} :: { Types.Room },
}

function Rooms.Of(Key: string): Types.Room
	for _, R in Rooms.All do
		if R.Key == Key then
			return R
		end
	end
	return Rooms.All[1]
end

-- The table that is in the room, and its wood for a knife.
function Rooms.Table(): (Entity?, { Types.Block })
	local T = Rooms.Of(Config.Place).Tables[Config.Table().Key]
	return World.Find(T.Part), T.Wood
end

-- What a part of the map is, whichever side of the room it is on: "PostN3" is a Post.
function Rooms.Kind(Part: Entity): string
	return string.match(Part.Name, "^(%a-)[NWSE]?%d*$") or Part.Name
end

return Rooms
