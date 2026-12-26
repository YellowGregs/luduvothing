--!strict
-- What a player is called on the screen. The engine draws Latin, Greek and Cyrillic letters and emoji; everything else comes out as question
-- marks, in every font. Somebody with such a display name goes by the name of their account.
local Vip = World.DefineComponent("Vip") -- on a player who is one; server/Bags puts it there
local Rank = World.DefineComponent("Rank", { Word = "" }) -- on somebody of server/Team, with their word; server/Wins puts it there

-- Without a colour a tag has all of them: the rainbow runs through its letters.
type Tag = { Word: string, Letter: string, Color: Color? }

local Names = {
	Vip = Vip,
	Rank = Rank,
	-- What stands behind a name, in its own colour. Whoever has several of these shows only the first: the owner is a VIP too. On its way to the
	-- screen a tag is one letter that nobody can type, see client/Type. The words of server/Team are among them; server/Wins puts those on.
	Tags = {
		{ Word = "Owner", Letter = "\u{E000}", Color = Color.fromRGB(240, 72, 60) }, -- red
		{ Word = "Playtester", Letter = "\u{E001}", Color = Color.fromRGB(149, 222, 255) }, -- baby blue: 137, 207, 240 once it is on the screen
		{ Word = "CEO", Letter = "\u{E003}" }, -- rainbow
		{ Word = "VIP", Letter = "\u{E002}", Color = Color.fromRGB(255, 196, 62) }, -- gold
	} :: { Tag },
	Tag = "\xEE\x80[\x80-\x8F]", -- a pattern that finds any of these letters
}

-- First and last code. What lies between them cannot be seen or comes out as a question mark too.
local Drawn = {
	{ 0x20, 0x7E }, { 0xA1, 0xAC }, { 0xAE, 0x24F }, { 0x370, 0x52F }, { 0x1EA0, 0x1EF9 }, -- letters
	{ 0x2010, 0x2027 }, { 0x2030, 0x205E }, { 0x20A0, 0x20BF }, { 0x2100, 0x214F }, -- dashes, quotes, money
	{ 0x26A1, 0x26A1 }, { 0x2728, 0x2728 }, { 0x2764, 0x2764 }, { 0x2B50, 0x2B50 }, { 0xFE0F, 0xFE0F }, { 0x1F1E6, 0x1F1FF }, -- emoji
	{ 0x1F300, 0x1F64F }, { 0x1F680, 0x1F6FF }, { 0x1F7E0, 0x1F7EB }, { 0x1F90C, 0x1F9FF }, { 0x1FA70, 0x1FAFF },
}

-- What there is to see of a name: not the blanks, nor the sign that only says how an emoji is drawn.
local function Look(Name: string): string
	Name = string.gsub(Name, "\u{FE0F}", "")
	return (string.gsub(Name, " ", ""))
end

local function Readable(Text: string): boolean
	-- A message carries 64 bytes, and a tag takes 3. The name of an account is never longer.
	if Look(Text) == "" or #Text > 61 or not utf8.len(Text) then
		return false
	end
	for _, Code in utf8.codes(Text) do
		local Known = false
		for _, Range in Drawn do
			Known = Known or (Code >= Range[1] and Code <= Range[2])
		end
		if not Known then
			return false
		end
	end
	return true
end

-- The letter for a word, or nothing if there is no such tag.
function Names.Letter(Word: string?): string
	for _, T in Names.Tags do
		if T.Word == Word then
			return T.Letter
		end
	end
	return ""
end

function Names.Of(Player: Entity): string
	local User = Player.User
	local Name = if User and Readable(User.DisplayName) then User.DisplayName else Player.Name
	local Rank = (Player :: any).Rank
	local Tag = Names.Letter(if Rank then Rank.Word elseif Player:Has(Vip) then "VIP" else nil)
	-- When two names look the same, each goes by the name of their account, or one of them could speak as the other.
	local Mine = Look(Name)
	for _, Other in Players.All() do
		if Other ~= Player and Other.User and (Look(Other.User.DisplayName) == Mine or Other.Name == Mine) then
			return Player.Name .. Tag
		end
	end
	return Name .. Tag
end

return Names
