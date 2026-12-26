--!strict
-- A word on a lighter ground: the only kind of button there is. The names of the pages of a box are the same without that ground: the page that is
-- open is the bright one.
local Coin = require("@scripts/client/Coin.client")
local Sfx = require("@scripts/client/Sfx.client")
local Type = require("@scripts/client/Type.client")

local Pill = {}
Pill.__index = Pill

export type Word = {
	Text: string,
	Do: (() -> ())?, -- without it this is a word like any other
	Off: boolean?, -- not possible now
	Coins: boolean?, -- with a coin before it
	Least: number?, -- at least so wide, in units
	Count: number?, -- so many behind it, if there are any. When that changes it is still the same word
	Tab: ("Open" | "Other")?, -- the name of a page
	Main: boolean?, -- lighter than the others
}
export type Pill = typeof(setmetatable(
	{} :: {
		Root: Entity,
		Text: Type.Label,
		Sign: Coin.Sign?, -- a coin before the word
		Wide: number, -- in interface points
		Word: Word,
		Lit: boolean, -- the pointer or the gamepad is on it
		Since: number, -- when its word became another one, or possible again
	},
	Pill
))

local TALL, SIDE, SIZE = 32, 18, 16
local SETTLE = 0.3 -- seconds a new word, or one that was Off, takes no click: it may be meant for what was there before ("No" can turn into "Buy")
local NONE: Word = { Text = "" }
Pill.Side = SIDE -- from its ends to the word
Pill.Tall = TALL
Pill.Ground, Pill.Lit = 0.15, 0.3 -- how light it is, and while somebody points at it

local function Look(self: Pill)
	local W = self.Word
	local Lit = self.Lit and W.Do ~= nil and not W.Off
	local Ground = (if Lit then Pill.Lit else Pill.Ground) + (if W.Main then 0.1 else 0)
	self.Text:SetOpacity(if W.Off then 0.3 elseif Lit or W.Tab == "Open" then 1 elseif W.Tab then 0.45 else 0.8);
	(self.Root.UIPanel :: UIPanel).Opacity = if W.Tab or not W.Do then 0 elseif W.Off then 0.05 else Ground
end

function Pill.new(Parent: Entity): Pill
	local Root = World.Spawn({
		Name = "Pill",
		Parent = Parent,
		UIRect = {},
		UIPanel = { Color = Type.Bone, Opacity = 0 },
		UIButton = true,
		UIHitSlop = { Left = 8, Right = 8, Top = 10, Bottom = 10 },
		UISelectionRingOff = true,
		UICursor = { Shape = "Pointer" },
		UIHidden = true,
	})
	local self: Pill = setmetatable({ Root = Root, Text = Type.Label(Root, { Size = SIZE, Align = "Center", Shadow = 0.5 }), Wide = 0, Word = NONE, Lit = false, Since = 0 }, Pill) :: any
	Root:On(Component.UIButton.Clicked, function()
		local W = self.Word
		if W.Do and not W.Off and os.clock() - self.Since > SETTLE then
			W.Do()
			Sfx.Tap()
		end
	end)
	local function Light(On: boolean)
		self.Lit = On
		Look(self)
	end
	Root:On(Component.UIButton.HoverChanged, function(On: boolean)
		Light(On and Input.PreferredInput ~= "Touch") -- a finger that has gone still counts
	end)
	Root:On(Component.UIRect.SelectionChanged, Light)
	return self
end

-- Nil hides it.
function Pill.Set(self: Pill, New: Word?)
	local W, Was = New or NONE, self.Word
	local Same = W.Text == Was.Text or (W.Coins and Was.Coins) -- a number that counts is the same word
	self.Since = if Same or Was.Off then self.Since else os.clock() -- one that was dim and can now be clicked stood here all the time
	self.Word = W
	self.Text:Set(if (W.Count or 0) > 0 then `{W.Text}  {W.Count}` else W.Text)
	self.Root.UIHidden = W.Text == ""
	if W.Coins and not self.Sign then
		self.Sign = Coin.New(self.Root, "Star", SIZE)
	elseif self.Sign and not W.Coins then
		self.Sign:Destroy()
		self.Sign = nil
	end
	local Sign: Coin.Sign? = self.Sign
	local Wide = self.Text.Width + (if Sign then Sign.Width + 5 * Type.Unit else 0) + 2 * SIDE * Type.Unit
	self.Wide = if W.Text == "" then 0 else math.round(math.max(Wide, (W.Least or 0) * Type.Unit))
	Look(self)
end

function Pill.Destroy(self: Pill)
	self:Set(nil) -- takes the coin away
	self.Text:Destroy()
	self.Root:Destroy()
end

-- X is its right end, Y its lower edge.
function Pill.Place(self: Pill, X: number, Y: number)
	local Unit = Type.Unit
	local Tall = math.round(TALL * Unit)
	local Base = Tall / 2 + 5.4 * Unit
	Type.Frame(self.Root, X - self.Wide, Y - Tall, self.Wide, Tall)
	self.Root.UICorner = Tall / 2
	local Sign: Coin.Sign? = self.Sign
	local Room = if Sign then Sign.Width + 5 * Unit else 0
	local Start = (self.Wide - Room - self.Text.Width) / 2
	self.Text:Place(Start + Room + self.Text.Width / 2, Base)
	if Sign then
		Sign:Place(Start, Base)
	end
end

return Pill
