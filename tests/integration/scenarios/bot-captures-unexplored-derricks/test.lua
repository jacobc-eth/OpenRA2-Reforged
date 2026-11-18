-- #79: bots only considered oil derricks they could currently see, so with Megawealth the engineers
-- walked to a visible derrick across the map (next to the enemy) instead of the unexplored ones
-- next to their own base. Neutral tech buildings are static map features; the bot should know them.
local neutral
local near = {}
local far

local function ownerName(a)
	if a.IsDead then return "dead" end
	return a.Owner.InternalName
end

function RVTest.Setup()
	neutral = Player.GetPlayer("Neutral")

	-- Bot base (MCV deploys -> base center) with two engineers.
	Actor.Create("smcv", true, { Owner = RVTest.EnemyAI, Location = CPos.New(57, -21) })
	Actor.Create("engineer", true, { Owner = RVTest.EnemyAI, Location = CPos.New(57, -19) })
	Actor.Create("engineer", true, { Owner = RVTest.EnemyAI, Location = CPos.New(56, -20) })

	-- Two derricks 13-20 cells from the base: outside every bot unit's sight (yard 6c0, engineer 5c0).
	near[1] = Actor.Create("caoild", true, { Owner = neutral, Location = CPos.New(48, -10) })
	near[2] = Actor.Create("caoild", true, { Owner = neutral, Location = CPos.New(74, -32) })

	-- One derrick ~60 cells away that the bot can see.
	far = Actor.Create("caoild", true, { Owner = neutral, Location = CPos.New(116, -11) })
	Actor.Create("camera.10c0", true, { Owner = RVTest.EnemyAI, Location = CPos.New(116, -11) })
end

function RVTest.OnTick(t)
	if t < 5 then return end

	for i, d in ipairs(near) do
		if ownerName(d) == "EnemyAI" then
			RVTest.Pass("bot captured the unexplored near derrick #" .. i .. " first")
			return
		end
	end

	if ownerName(far) == "EnemyAI" then
		RVTest.Fail("bot captured the far visible derrick before the unexplored near ones")
	elseif t >= 4000 then
		RVTest.Fail("no derrick captured in 4000 ticks (near: " .. ownerName(near[1]) .. ", " .. ownerName(near[2]) .. "; far: " .. ownerName(far) .. ")")
	elseif t % 1000 == 0 then
		RVTest.Log("near: " .. ownerName(near[1]) .. ", " .. ownerName(near[2]) .. "; far: " .. ownerName(far))
	end
end
