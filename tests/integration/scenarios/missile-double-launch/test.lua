-- #131 (second trace): a missile spawner whose Attacking() runs twice in one tick handed out the same
-- not-yet-invalidated missile twice, so World.Add ran twice for one actor ("duplicate shroud source" /
-- duplicate actor id). Two armaments on the same V3 fire on the same tick.
local launched = {}
local launchCount = 0
local launchers = {}
local targets = {}

local function onMap(cell)
	return Map.CenterOfCell(cell) ~= nil
end

function RVTest.Setup()
	-- Fixed land cells next to two oil derricks on the base map (~13 cells apart; V3 range is 5c0..18c0).
	-- Map.RandomCell() is reseeded every game and can land in water or on cliffs.
	local launchSpots = { CPos.New(57, -22), CPos.New(56, -21), CPos.New(57, -20) }
	local targetSpots = { CPos.New(49, -12), CPos.New(50, -11), CPos.New(48, -11), CPos.New(49, -10) }
	for i, c in ipairs(launchSpots) do
		launchers[i] = Actor.Create("v3", true, { Owner = RVTest.Enemy, Location = c })
	end
	for i, c in ipairs(targetSpots) do
		targets[i] = Actor.Create("mtnk", true, { Owner = RVTest.Human, Location = c })
	end
	-- The V3 can't see that far itself; reveal the targets to the launchers' owner.
	Actor.Create("camera.10c0", true, { Owner = RVTest.Enemy, Location = CPos.New(49, -11) })
end

function RVTest.OnTick(t)
	if t % 25 == 1 then
		for _, l in ipairs(launchers) do
			if not l.IsDead then
				for _, tg in ipairs(targets) do
					if not tg.IsDead then
						l.Attack(tg, false, true)
						break
					end
				end
			end
		end
	end

	-- Lua hands out a fresh wrapper per call, so key by tostring(actor), which includes the actor id.
	for _, r in ipairs(RVTest.ActorsOfType("v3rocket")) do
		local id = tostring(r)
		if not launched[id] then
			launched[id] = true
			launchCount = launchCount + 1
		end
	end

	if t == 100 or t == 600 then
		RVTest.Log(launchCount .. " rockets so far; v3 alive=" .. #RVTest.ActorsOfType("v3") .. " targets alive=" .. #RVTest.ActorsOfType("mtnk"))
		for i, l in ipairs(launchers) do
			if not l.IsDead then
				local d = (targets[1] and not targets[1].IsDead) and tostring(l.CenterPosition - targets[1].CenterPosition) or -1
				RVTest.Log("  v3#" .. i .. " at " .. tostring(l.Location) .. " idle=" .. tostring(l.IsIdle) .. " dist-to-target=" .. d)
			end
		end
	end

	if launchCount >= 12 then
		RVTest.Pass(launchCount .. " rockets launched from double-armament V3s without a crash")
	elseif t >= 3000 then
		RVTest.Fail("only " .. launchCount .. " rockets launched in 3000 ticks (scenario did not exercise the bug)")
	end
end
