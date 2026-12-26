--!strict
-- The vote for the mode of the next game: a word for each, right below the status line, for whoever is going to play. The server says what there is
-- to choose from and how many want it (server/Ballot); the own choice is the light one. Whenever something else lies there the words are gone.
local Hud = require("@scripts/client/Hud.client")
local Msg = require("@scripts/shared/Net")
local Pill = require("@scripts/client/Pill.client")
local Type = require("@scripts/client/Type.client")
local View = require("@scripts/client/View.client")

local Ballot = {}

local MARGIN, GAP = 30, 10 -- to the edges of the screen, and between two words: as in client/Bag
local STEP = Pill.Tall + GAP -- from one line of words to the next
local MOST = "  16" -- votes: there is always room for so many behind a word, and nothing moves while people vote

local Root: Entity
local Group: Entity
local Words: { Pill.Pill } = {}
local Keys: { string }, Titles: { string }, Votes: { number } = {}, {}, {} -- what the server said last. Nothing: there is no vote
local Mine = "" -- the own choice
local Wide, Tall = 0, 0 -- all of it, in interface points
local At = 0 -- its upper edge
local Shown, Drawn = 0, 0 -- 0..1: how much there is to see of it, and what is left of that while the screen blinks

local Arrange: () -> ()

local function Choose(Key: string): () -> ()
	return function()
		if table.find(Keys, Key) then
			Mine = if Mine == Key then "" else Key
			Net.Send(Msg.Wish, { Key = Mine })
			Arrange()
		end
	end
end

-- How long a line with these words is.
local function Length(First: number, Last: number): number
	local Sum = 0
	for I = First, Last do
		Sum += Words[I].Wide + (if I > First then GAP * Type.Unit else 0)
	end
	return Sum
end

function Arrange()
	local Unit, Screen, Count = Type.Unit, World.Viewport.Size, #Keys
	for I = 1, math.max(#Words, Count) do
		local P = Words[I] or Pill.new(Group)
		Words[I] = P
		P:Set(if I <= Count then {
			Text = Titles[I],
			Count = Votes[I],
			Least = P.Text:Measure(Titles[I] .. MOST) / Unit + 2 * Pill.Side,
			Main = Keys[I] == Mine,
			Do = Choose(Keys[I]),
		} else nil)
	end
	-- One line. In a narrow window as many as it takes, with the same number of words in each.
	local Rows, Each = 0, Count
	repeat
		Rows += 1
		Each = math.ceil(Count / Rows)
		Wide = 0
		for First = 1, Count, Each do
			Wide = math.max(Wide, Length(First, math.min(First + Each - 1, Count)))
		end
	until Wide <= Screen.X - 2 * MARGIN * Unit or Each == 1
	Tall = (Rows * STEP - GAP) * Unit
	for First = 1, Count, Each do
		local Last = math.min(First + Each - 1, Count)
		local X, Low = (Screen.X - Length(First, Last)) / 2, ((First - 1) // Each * STEP + Pill.Tall) * Unit
		for I = First, Last do
			Words[I]:Place(X + Words[I].Wide, Low)
			X += Words[I].Wide + GAP * Unit
		end
	end
end

-- Whether something else is where the words belong. Low: their lower edge, from the middle of the screen.
local function Covered(Low: number): boolean
	for _, B in Hud.Boxes do
		if math.abs(B.X) < (B.Wide + Wide) / 2 and B.Y > Low - Tall and B.Y - B.Tall < Low then
			return true
		end
	end
	return false
end

function Ballot.Update(Dt: number)
	local Top = if Shown > 0 or #Keys > 0 then Hud.Below(Wide) else nil
	local Low = if Top then Top + Tall - World.Viewport.Size.Y / 2 else 0
	if not Top or Covered(Low) then
		Shown = 0
	else
		Shown = math.clamp(Shown + (if #Keys > 0 then Dt / 0.2 else -Dt / 0.12), 0, 1)
		table.insert(Hud.Boxes, { X = 0, Y = Low, Wide = Wide, Tall = Tall }) -- no bubble lies over it
		if At ~= Top then
			At = Top
			Type.Frame(Group, 0, Top)
		end
	end
	if Drawn ~= Shown * (1 - View.Lid) then
		Drawn = Shown * (1 - View.Lid)
		Group.UIGroupOpacity = Drawn
		Root.UIHidden = Drawn == 0
	end
end

function Ballot.Start()
	Root = World.Spawn({ Name = "Ballot", UIRoot = true, Parent = World.Viewport.Screen, UIOrder = { ZIndex = 1 }, UIHidden = true })
	Group = World.Spawn({ Name = "Group", Parent = Root, UIRect = { Size = UIVector.fromScale(1, 1) }, UIGroupOpacity = 0, UISelectionGroup = true })
	Net.On(Msg.Ballot, function(Data)
		Keys, Titles, Votes = Data.Key, Data.Title, Data.Votes
		if not table.find(Keys, Mine) then
			Mine = "" -- the server has forgotten it too
		end
		if #Keys > 0 then
			Arrange()
		end
	end)
	Type.Resized:Connect(function()
		if #Keys > 0 then
			Arrange()
		end
	end)
end

return Ballot
