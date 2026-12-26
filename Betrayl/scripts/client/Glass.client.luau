--!strict
-- The one-way glass. A guest sees mirrors behind smoked panes; a watcher looks straight through. Only this client's picture
-- changes.
local Config = require("@scripts/shared/Config")
local View = require("./View.client")
local Settings = Settings -- through a local name: read from the global, a setting stays what it was when the script loaded

local Glass = {}

type Mirror = { Part: Entity, Points: { Vector3 }, Ahead: number }

local Clear = 0.94 -- how see-through a pane is for a watcher
local Cone = math.cos(math.rad(62)) -- a little wider than a screen, so a mirror is awake before it comes into view
local Slow = 1 / 40 -- frames longer than this on average mean that the mirrors are too much for this computer

local Mirrors: { Mirror } = {}
local Inside = false -- what the glass was last set for: somebody in the room, or in the gallery
local Known = 0 -- panes, mirrors and gallery found so far
local Spare = 4 -- mirrors this computer has shown it can draw
local Frames, Time, Good = 0, 0, 0
local NextGuard = 0

local function Found(): number
	local Panes = World.Find("Map/Glass")
	return (if Panes then #Panes:Children() else 0) + (if World.Find("Map/Gallery") then 1 else 0)
end

local function Apply()
	local Panes, Gallery = World.Find("Map/Glass"), World.Find("Map/Gallery")
	Inside, Known, Mirrors = View.Inside, Found(), {}
	if Gallery then
		Gallery.Visible = not Inside -- takes the gallery's lights with it
	end
	for _, Part in if Panes then Panes:Children() else {} do
		local At, Turn, Size = Part.Position, Part.Rotation, Part.Size
		if Part.SurfaceView and At and Turn and Size then
			Part.Visible = false -- Update wakes the ones in view
			local Points = {}
			for X = -3, 3 do
				for Y = -1, 1, 2 do
					table.insert(Points, At + Turn:Apply(Vector3.new(X / 6 * Size.X, Y / 2 * Size.Y, 0)))
				end
			end
			table.insert(Mirrors, { Part = Part, Points = Points, Ahead = -1 })
		elseif Inside then
			Part:ClearOverride(Component.Transparency.Transparency)
		else
			Part:Override(Component.Transparency.Transparency, Clear)
		end
	end
end

-- Nobody in the room may guess who stands behind the glass, whatever burns on their hats: for a guest those bodies are not drawn at all.
local function Guard()
	for Body in World.Query(Component.Character) do
		local At = Body.Position
		local Behind = At ~= nil and math.max(math.abs(At.X), math.abs(At.Z)) > Config.Room.Half + 0.5
		local Seen = not (Inside and Behind)
		if Body.Visible ~= Seen then
			Body.Visible = Seen
		end
	end
end

-- One mirror less after four slow seconds, one more after two good minutes.
local function Pace(Dt: number)
	Frames += 1
	Time += Dt
	if Time < 4 then
		return
	end
	local Limit = Settings.FrameLimit -- somebody who asked for 30 frames is not slow at 30
	if Time / Frames > (if Limit then math.max(Slow, 1.25 / Limit) else Slow) then
		Spare, Good = math.max(Spare - 1, 0), 0
	else
		Good += 1
		if Good >= 30 then
			Spare, Good = math.min(Spare + 1, 4), 0
		end
	end
	Frames, Time = 0, 0
end

-- Every mirror draws the whole room once more, so only those in view are awake, the one straight ahead first.
function Glass.Update(Dt: number)
	Pace(Dt)
	if Inside ~= View.Inside then
		Apply()
		NextGuard = 0
	end
	if os.clock() >= NextGuard then
		NextGuard = os.clock() + 0.1
		if Found() ~= Known then
			Apply() -- the place is still on its way to somebody who just joined
		end
		Guard()
	end
	local Camera = World.Viewport.Camera
	local Eye, Look = Camera and Camera.Position, Camera and Camera.Rotation
	if not Inside or not Eye or not Look then
		return
	end
	for _, M in Mirrors do
		M.Ahead = -1
		for _, P in M.Points do
			M.Ahead = math.max(M.Ahead, (P - Eye).Unit:Dot(Look.Forward))
		end
		if M.Part.Visible then
			M.Ahead += 0.02 -- or two mirrors equally far ahead take turns, and flicker
		end
	end
	table.sort(Mirrors, function(A: Mirror, B: Mirror): boolean
		return A.Ahead > B.Ahead
	end)
	local Preset = Settings.GraphicsPreset
	local Most = math.min(Spare, if Preset == "Low" then 0 elseif Preset == "Medium" then 1 else 4)
	for I, M in Mirrors do
		local Awake = I <= Most and M.Ahead > Cone
		if M.Part.Visible ~= Awake then
			M.Part.Visible = Awake
		end
		local Sheet = M.Part.SurfaceView
		if Awake and Sheet then
			-- Drawn for this eye only: seen in another mirror it would cost the whole room once more, for a speck.
			Sheet.ViewDistance = ((M.Part.Position :: Vector3) - Eye).Magnitude + 1
		end
	end
end

return Glass
