--!strict
-- The revolver of Russian Roulette while nobody has it in their hand: it lies on the table, or slides over it to whoever gets it next. The rest is
-- in client/Arms.
local Arms = require("@scripts/client/Arms.client")
local Arsenal = require("@scripts/shared/Arsenal")
local Config = require("@scripts/shared/Config")
local Msg = require("@scripts/shared/Net")
local Skins = require("@scripts/shared/Skins")
local State = require("@scripts/client/State.client")

local Revolver = {}

local TURNS = 2 -- it spins on the way
local Thing: Entity? = nil -- only out of sight while somebody has it: what is made anew shows a moment too late
local Way: { From: Vector3, To: Vector3, Rot: Rotation, Angle: number, Age: number, Seat: number, Taken: number }? = nil

-- Where it lies: under the hand of whoever sits there, or in the middle of the table.
local function Spot(Seat: number): (Vector3, Rotation)
	local At, Rot = Arms.Spot(math.max(Seat, 1))
	return if Seat > 0 then At else Vector3.new(0, At.Y, 0), Rot
end

local function Put(At: Vector3, Rot: Rotation)
	local Look = Arsenal.Gun
	local T = Thing or Arsenal.Ghost({ Name = "Revolver", Mesh = Look.Mesh, Size = Look.Size, Material = Arsenal.Paint, Color = Color.White, Anchored = true, Position = At, Rotation = Rot })
	Thing = T
	T.Position, T.Rotation, T.Visible = At, Rot, true
end

-- It keeps the look it had in the hand of whoever sits there, until the next one has it. Nobody's, from the middle of the table, is the plain one,
-- and so is any in the dark: there it would glow.
local function Dye(Seat: number)
	local S = State.Seats[Seat]
	local Paint = if S and State.Room.Lamp then S.Gun else Arsenal.Paint
	if Thing and Thing.Material ~= Paint then
		Thing.Material, Thing.Mesh = Paint, Skins.Models[Paint] or Arsenal.Gun.Mesh
	end
end

function Revolver.Update(Dt: number)
	local W = Way
	if W then
		W.Age += Dt
		local Left = (1 - math.min(W.Age / Config.Time.Slide, 1)) ^ 2 -- fast at first, and it comes to rest
		Put(W.To:Lerp(W.From, Left), Rotation.fromEuler(Vector3.new(0, W.Angle * Left, 0)) * W.Rot)
		local S = State.Seats[W.Seat]
		W.Taken += if S and S.Weapon == "Revolver" then 1 else 0
		if W.Taken > 2 and Thing then -- the one in their hand can be seen by now
			Thing.Visible, Way = false, nil
			Dye(W.Seat) -- out of sight, so it is ready when they give it away
		end
	end
end

function Revolver.Start()
	Net.On(Msg.Revolver, function(Data)
		if Data.What == "Lie" then
			Way = nil
			Put(Spot(Data.Seat))
			Dye(Data.Seat)
		elseif Data.What == "Slide" then
			local From, Was = Spot(Data.Seat)
			local To, Rot = Spot(Data.To)
			local Turn = Was.Forward:Cross(Rot.Forward) -- both lie on the same side
			Put(From, Was)
			Dye(Data.Seat)
			Way = {
				From = From,
				To = To,
				Rot = Rot,
				Angle = 360 * TURNS - math.deg(math.atan2(Turn.Y, Was.Forward:Dot(Rot.Forward))),
				Age = 0,
				Seat = Data.To,
				Taken = 0,
			}
			Arms.Reach(Data.To)
		end
	end)
	State.RoomChanged:Connect(function()
		if State.Room.Mode ~= "Roulette" and Thing then
			Thing:Destroy()
			Thing, Way = nil, nil
		end
	end)
end

return Revolver
