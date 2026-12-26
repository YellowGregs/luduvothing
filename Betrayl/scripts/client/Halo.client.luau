--!strict
-- What a glowing chair does to the dark around it: a soft halo in its own colour, a few sparks, and a little light on the floor, on the table's
-- edge and on whoever sits there. All of it hangs on the chair: it falls over with it and disappears with it.
-- The engine's bloom comes on top, on screens that have it on, and only close around the brightest spots (shaders/skin.slang).
local LampView = require("./LampView.client")

local Halo = {}

-- Air: the colour, red, green and blue. Haze, Sparks, Light: how strong these are. Rise: how the sparks move, up or down. Eyes: only they glow.
type Look = { Air: Vector3, Haze: number, Sparks: number, Rise: number, Light: number, Eyes: boolean? }

local Looks: { [string]: Look } = {
	ChairCrystal = { Air = Vector3.new(0.05, 0.25, 1), Haze = 0.032, Sparks = 0.5, Rise = -0.04, Light = 0.7 },
	ChairLava = { Air = Vector3.new(1, 0.24, 0.03), Haze = 0.034, Sparks = 1, Rise = 0.25, Light = 0.5 },
	ChairToxic = { Air = Vector3.new(0.3, 1, 0.05), Haze = 0.026, Sparks = 0.35, Rise = 0.12, Light = 0.35 },
	ChairGalaxy = { Air = Vector3.new(0.45, 0.16, 1), Haze = 0.03, Sparks = 0.8, Rise = 0, Light = 0.65 },
	ChairLights = { Air = Vector3.new(1, 0.5, 0.16), Haze = 0.015, Sparks = 0, Rise = 0, Light = 0.25 },
	ChairVip = { Air = Vector3.new(1, 0.36, 0.06), Haze = 0.028, Sparks = 0, Rise = 0, Light = 0, Eyes = true },
}
-- Where the haze is: behind the back, or it would lie on the face of whoever sits there. And at the two heads at the top of the Gentleman's chair.
local Back = { Vector3.new(0, 1.9, 1.2), Vector3.new(0, 0.6, 1.2) }
local Eyes = { Vector3.new(-0.872, 1.87, 0.89), Vector3.new(0.872, 1.87, 0.89) }

local All: { [Entity]: { Look: Look, Lies: boolean, Parts: { Entity } } } = {}

-- Four dots at a time that come and go in the same place: together they are always equally bright, and only stir a little.
local function Haze(Chair: Entity, L: Look, At: Vector3, Size: number): Entity
	return World.Spawn({
		Name = "Haze",
		Parent = Chair,
		ParticleEmitter = { Capacity = 8, Space = "Local", Lifetime = NumberRange.new(2), Size = NumberRange.new(Size * 0.9, Size * 1.1), Color = L.Air },
		ParticleSpawnRate = { Rate = 2 },
		ParticleShapeBox = { Offset = At, Size = Vector3.Zero },
		ParticleSprite = { Texture = "0", Blend = "Additive", Emissive = L.Haze },
		ParticleColorRamp = { Opacity = NumberCurve.new({ { Time = 0, Value = 0 }, { Time = 0.5, Value = 1 }, { Time = 1, Value = 0 } }) },
	})
end

local function Build(Chair: Entity, L: Look, Lies: boolean): { Entity }
	if L.Eyes then
		return { Haze(Chair, L, Eyes[1], 0.8), Haze(Chair, L, Eyes[2], 0.8) }
	end
	local Move = Vector3.new(0, 0, if Lies then -1.2 else 0) -- behind the back of a chair that was knocked over is the floor
	return {
		Haze(Chair, L, Back[1] + Move, 4),
		Haze(Chair, L, Back[2] + Move, 4),
		World.Spawn({
			Name = "Sparks",
			Parent = Chair,
			ParticleEmitter = { Capacity = 24, Lifetime = NumberRange.new(2, 4), Size = NumberRange.new(0.035, 0.08), Color = L.Air },
			ParticleSpawnRate = { Rate = 4 },
			ParticleShapeBox = { Offset = Vector3.new(0, 0.4, 0.8) + Move, Size = Vector3.new(3, 4, 1.4) },
			ParticleVelocityCone = { Angle = 180, Speed = NumberRange.new(0.02, 0.12) },
			ParticleGravity = { Scale = 0, Acceleration = Vector3.new(0, L.Rise, 0) },
			ParticleSprite = { Texture = "0", Blend = "Additive", Emissive = L.Sparks },
			ParticleColorRamp = { Opacity = NumberCurve.new({ { Time = 0, Value = 0 }, { Time = 0.3, Value = 1 }, { Time = 1, Value = 0 } }) },
		}),
		World.Spawn({
			Name = "Shine",
			Parent = Chair,
			LocalPosition = Vector3.new(0, -0.7, 1.5) + Move, -- from below: a face stays in the dark
			Light = { LightColor = Color.new(L.Air.X, L.Air.Y, L.Air.Z):Lerp(Color.White, 0.15), Intensity = L.Light, Range = 6 },
			LightShadowOff = true,
		}),
	}
end

function Halo.Update()
	local Chairs = World.Find("Map/Chairs")
	for _, Chair in if Chairs then Chairs:Children() else {} do
		local L = if LampView.Shines(Chair) then Looks[Chair.Material or ""] else nil
		local Turn, Has = Chair.Rotation, All[Chair]
		local Lies = Turn ~= nil and Turn.Up.Y < 0.7
		if (Has and Has.Look) ~= L or Has and Has.Lies ~= Lies then
			for _, Part in if Has then Has.Parts else {} do
				Part:Destroy()
			end
			All[Chair] = if L then { Look = L, Lies = Lies, Parts = Build(Chair, L, Lies) } else nil
		end
	end
end

return Halo
