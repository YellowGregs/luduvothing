--!strict
-- What a table is made of for a knife, as a few plain blocks, measured from the middle of its part: the floor is at -1.475, the top at 1.475.
local Types = require("@scripts/shared/Types")

local Blocks = {}

function Blocks.Box(Min: Vector3, Max: Vector3): Types.Block
	return { Min = Min, Max = Max, Rake = 0 }
end

function Blocks.Disc(Radius: number, Low: number, High: number): Types.Block
	return { Min = Vector3.new(-Radius, Low, -Radius), Max = Vector3.new(Radius, High, Radius), Rake = 0, Round = Radius }
end

-- Four legs, so thick, whose outer sides are Out from the middle.
function Blocks.Legs(Out: number, Thick: number, High: number): (Types.Block, Types.Block, Types.Block, Types.Block)
	local function Leg(X: number, Z: number): Types.Block
		local At, Half = Vector3.new(X, 0, Z) * (Out - Thick / 2), Vector3.new(Thick / 2, 0, Thick / 2)
		return Blocks.Box(At - Half - Vector3.YAxis * 1.475, At + Half + Vector3.YAxis * High)
	end
	return Leg(-1, -1), Leg(-1, 1), Leg(1, -1), Leg(1, 1)
end

return Blocks
