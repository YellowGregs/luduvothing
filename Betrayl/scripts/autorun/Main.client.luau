--!strict
-- Starts every client module. Each module may have Start() and Update(dt).
local Modules = {
	require("@scripts/client/View.client"),
	require("@scripts/client/Lock.client"), -- before Hud, which hides the cursor: the engine draws a crosshair for a held mouse
	require("@scripts/client/Arms.client"),
	require("@scripts/client/Pointing.client"),
	require("@scripts/client/Weapons.client"),
	require("@scripts/client/Flight.client"),
	require("@scripts/client/Revolver.client"),
	require("@scripts/client/Present.client"),
	require("@scripts/client/Type.client"), -- before Hud, Talk, Boards and Bubbles, which write with it
	require("@scripts/client/Hud.client"),
	require("@scripts/client/Bag.client"),
	require("@scripts/client/Choice.client"),
	require("@scripts/client/Guide.client"),
	require("@scripts/client/Admin.client"),
	require("@scripts/client/Talk.client"),
	require("@scripts/client/Boards.client"),
	require("@scripts/client/Glass.client"),
	require("@scripts/client/Ballot.client"), -- after Hud, Bag, Guide, Admin and Talk, which say what is in the way
	require("@scripts/client/Bubbles.client"), -- after Hud, Talk and Glass, which say what is in the way and who can be seen
	require("@scripts/client/LampView.client"),
	require("@scripts/client/Halo.client"),
	require("@scripts/client/Sfx.client"),
	require("@scripts/client/State.client"), -- last: it asks for the first messages, and by then everybody listens
} :: { any }

function Update(Dt: number)
	for _, M in Modules do
		if M.Update then
			M.Update(Dt)
		end
	end
end

for _, M in Modules do
	if M.Start then
		M.Start()
	end
end
