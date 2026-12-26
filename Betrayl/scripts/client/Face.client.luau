--!strict
-- The portrait of a player, over the outline of somebody until Luduvo has sent it. A piece of a box, see Box.Other.
local Type = require("@scripts/client/Type.client")

local Face = {}
Face.__index = Face

export type Face = typeof(setmetatable({} :: { Root: Entity, Head: Entity, Body: Entity, Image: Entity }, Face))

function Face.New(Parent: Entity, Player: Entity): Face
	local Root = World.Spawn({ Name = "Face", Parent = Parent, UIRect = {}, UIPanel = { Color = Type.Bone, Opacity = 0.08 }, UIClips = true })
	local function Part(As: string): Entity
		return World.Spawn({ Name = As, Parent = Root, UIRect = {}, UIPanel = { Color = Type.Bone, Opacity = 0.16 } })
	end
	return setmetatable({
		Root = Root,
		Head = Part("Head"),
		Body = Part("Body"),
		Image = World.Spawn({
			Name = "Image",
			Parent = Root,
			UIRect = { Size = UIVector.fromScale(1, 1) },
			UIImage = { Asset = Content.Headshot(Player) or "" },
			UIOrder = { ZIndex = 1 },
		}),
	}, Face)
end

function Face.Place(self: Face, Left: number, Top: number, Wide: number, Tall: number, K: number)
	Type.Frame(self.Root, Left, Top, Wide, Tall)
	self.Root.UICorner = 8 * K
	self.Image.UICorner = 8 * K
	Type.Frame(self.Head, 0.31 * Wide, 0.18 * Tall, 0.38 * Wide, 0.38 * Tall)
	self.Head.UICorner = 0.19 * Wide
	Type.Frame(self.Body, 0.14 * Wide, 0.64 * Tall, 0.72 * Wide, 0.5 * Tall)
	self.Body.UICorner = 0.2 * Wide
end

function Face.Destroy(self: Face)
	self.Root:Destroy()
end

return Face
