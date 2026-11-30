-- Balance check for Soviet 08's two fights. The player is modelled as reacting: the starting army plus a base built
-- by the test (Construction Yard, four power plants, barracks, refinery, War Factory, radar, three Tesla Coils, two
-- Sentry Guns, a Flak Cannon) and an economy of one Rhino and one Conscript per minute and an Apocalypse tank every
-- two minutes; idle units attack enemies within 18 cells of the Construction Yard.
--  1. Hold: the paratrooper drops, the scouts and both AI bases' teams until 15:00 (a third of the original's par
--     time on Normal); the Construction Yard must stand.
--  2. Assault: at 15:00 an army of about 30000 credits (8 Apocalypse tanks, 8 Rhinos, 6 V3 Launchers, 6 Desolators)
--     pushes through Vladimir's northern base to the White House with an Engineer, which captures it once the army
--     is there; three minutes later about 10000 credits of reinforcements follow (4 Apocalypse tanks, 4 Rhinos), and
--     the tanks of the economy keep joining. At Vladimir's northern base the V3s and Apocalypse tanks first destroy its
--     Construction Yard (which rebuilds the base) and factories, as a player would; the army then holds at the
--     White House while the Engineer goes in.
--     The White House must be taken (mission won) within 15 minutes, i.e. by 30:00 (the original's Hard par time).

Base = { { "napowr", 4, -4 }, { "napowr", 7, -4 }, { "napowr", 10, -4 }, { "napowr", 13, -4 }, { "nahand", -4, -4 },
	{ "narefn", -6, 3 }, { "naweap", 5, 2 }, { "naradr", 10, 1 }, { "tesla", -2, -8 }, { "tesla", 8, -8 }, { "tesla", -8, -2 },
	{ "nalasr", 2, -9 }, { "nalasr", -7, 6 }, { "naflak", 0, 6 } }
Assault = { "apoc", "apoc", "apoc", "apoc", "apoc", "apoc", "apoc", "apoc", "htnk", "htnk", "htnk", "htnk", "htnk", "htnk",
	"htnk", "htnk", "v3", "v3", "v3", "v3", "v3", "v3", "deso", "deso", "deso", "deso", "deso", "deso" }
SecondWave = { "apoc", "apoc", "apoc", "apoc", "htnk", "htnk", "htnk", "htnk" }
AssaultAt = 900
-- From the player's base up through Vladimir's northern base to the White House.
Route = { 33, 31, 28, 15, 21 }

Defenders = { }
Reinforced = 0

RVTest.Setup = function()
	Trigger.OnPlayerLost(USSR, function() RVTest.Fail("player lost everything at " .. Elapsed() .. " s") end)
	Trigger.OnPlayerWon(USSR, function()
		RVTest.Pass(string.format("White House taken %d s into the assault; assault force left %d/%d, defenders left %d/%d, AI teams %d",
			Elapsed() - AssaultAt, #RA2.Alive(AssaultForce or { }), #(AssaultForce or { }), #RA2.Alive(Defenders), #Defenders, TeamsBuilt))
	end)

	local mcv = USSR.GetActorsByType("smcv")[1]
	Home = mcv.Location
	mcv.Destroy()
	ConYard = Actor.Create("nacnst", true, { Owner = USSR, Location = Home })
	Utils.Do(Base, function(b) Actor.Create(b[1], true, { Owner = USSR, Location = Home + CVec.New(b[2], b[3]) }) end)
	Utils.Do(USSR.GetActors(), function(a)
		if a.HasProperty("Move") and a.HasProperty("Health") then Defenders[#Defenders + 1] = a end
	end)
	Trigger.OnKilled(ConYard, function()
		if not AssaultStarted then RVTest.Fail("Construction Yard lost at " .. Elapsed() .. " s") end
	end)

	Defend()
	Log()
	local economy
	economy = function()
		if RVTest.Done then return end
		Reinforced = Reinforced + 1
		local types = Reinforced % 2 == 0 and { "htnk", "e2", "apoc" } or { "htnk", "e2" }
		Utils.Do(types, function(t)
			local u = Actor.Create(t, true, { Owner = USSR, Location = Home + CVec.New(6, 6) })
			if AssaultStarted and t ~= "e2" then
				-- During the assault the new tanks follow the army.
				AssaultForce[#AssaultForce + 1] = u
				Trigger.AfterDelay(1, function() SendAssault({ u }) end)
			else
				Defenders[#Defenders + 1] = u
			end
		end)
		Trigger.AfterDelay(DateTime.Seconds(60), economy)
	end
	Trigger.AfterDelay(DateTime.Seconds(60), economy)

	RVTest.After(AssaultAt, StartAssault)
end

-- Idle defenders attack the closest enemy within 18 cells of the base; with nothing around they return to it.
Defend = function()
	if RVTest.Done then return end
	local enemies = RA2.ActorsNear(Home, 18, function(a)
		return (a.Owner == Vlad1 or a.Owner == Vlad2) and a.HasProperty("Health") and a.HasProperty("Move") and a.IsInWorld
	end)
	Utils.Do(RA2.Alive(Defenders), function(d)
		if not d.IsInWorld or not d.IsIdle or not d.HasProperty("Attack") or not d.HasProperty("Move") then return end
		local best, bestDistance
		Utils.Do(enemies, function(e)
			if e.IsDead or not d.CanTarget(e) then return end
			local dist = math.abs(e.Location.X - d.Location.X) + math.abs(e.Location.Y - d.Location.Y)
			if not best or dist < bestDistance then best, bestDistance = e, dist end
		end)
		if best then
			d.Attack(best)
		elseif math.abs(d.Location.X - Home.X) + math.abs(d.Location.Y - Home.Y) > 14 then
			d.Move(Home + CVec.New(3, 5), 4)
		end
	end)
	Trigger.AfterDelay(DateTime.Seconds(2), Defend)
end

SendAssault = function(units)
	Utils.Do(units, function(u)
		if u.IsDead then return end
		Utils.Do(Route, function(n) u.AttackMove(RA2.WP(n), 3) end)
		-- Then hold next to the White House for the Engineer (a player keeps the army there, not hunting).
		u.AttackMove(WhiteHouse.Location + CVec.New(2, 6), 4)
	end)
end

-- Like a player would: once the army reaches Vladimir's northern base, its heavy guns take out the Construction
-- Yard (which rebuilds the base) and the factories, then everyone carries on to the White House.
SiegeTargets = { "Structure1029694", "Structure1029832", "Structure1029831" }
SiegeConYard = function()
	if RVTest.Done then return end
	local target
	for _, name in ipairs(SiegeTargets) do
		local b = Map.NamedActor(name)
		if b and not b.IsDead and b.Owner == Vlad2 then
			target = b
			break
		end
	end
	-- (Lua hands out a new wrapper per call for the same actor: compare by name.)
	local key = target and tostring(target) or nil
	if key ~= SiegeKey then
		if SiegeKey then
			RVTest.Log("Vladimir's " .. SiegeType .. " destroyed at " .. Elapsed() .. " s")
			SiegeOrdered = { }
			if not target then SendAssault(RA2.Alive(AssaultForce)) end
		end
		SiegeKey, SiegeType = key, target and target.Type
	end
	if not target then return end
	local near = Utils.Any(RA2.Alive(AssaultForce), function(u)
		return math.abs(u.Location.X - target.Location.X) + math.abs(u.Location.Y - target.Location.Y) <= 14
	end)
	if near then
		SiegeOrdered = SiegeOrdered or { }
		Utils.Do(RA2.Alive(AssaultForce), function(u)
			local key = tostring(u)
			if (u.Type == "v3" or u.Type == "apoc") and (not SiegeOrdered[key] or u.IsIdle) and u.CanTarget(target) then
				SiegeOrdered[key] = true
				u.Stop()
				u.Attack(target)
			end
		end)
	end
	Trigger.AfterDelay(DateTime.Seconds(5), SiegeConYard)
end

StartAssault = function()
	AssaultStarted = true
	RVTest.Log("assault starts: defenders " .. #RA2.Alive(Defenders) .. "/" .. #Defenders .. ", AI teams built " .. TeamsBuilt)
	AssaultForce = { }
	for i, t in ipairs(Assault) do
		AssaultForce[#AssaultForce + 1] = Actor.Create(t, true, { Owner = USSR, Location = Home + CVec.New(i % 6 - 2, 8 + math.floor(i / 6)) })
	end
	Engineer = Actor.Create("engineer", true, { Owner = USSR, Location = Home + CVec.New(0, 12) })
	local send = SendAssault
	Trigger.AfterDelay(1, function()
		send(AssaultForce)
		Engineer.Move(RA2.WP(33), 2)
		SiegeConYard()
	end)
	RVTest.After(180, function()
		local wave = { }
		for i, t in ipairs(SecondWave) do
			local u = Actor.Create(t, true, { Owner = USSR, Location = Home + CVec.New(i % 4 - 2, 8 + math.floor(i / 4)) })
			wave[#wave + 1] = u
			AssaultForce[#AssaultForce + 1] = u
		end
		Trigger.AfterDelay(1, function() send(wave) end)
	end)

	-- The Engineer follows the army and captures the White House once the army is near it.
	local follow
	follow = function()
		if RVTest.Done then return end
		if Engineer.IsDead then
			Engineer = Actor.Create("engineer", true, { Owner = USSR, Location = Home + CVec.New(0, 12) })
			EngineersUsed = (EngineersUsed or 1) + 1
		end
		local army = RA2.Alive(AssaultForce)
		local near = Utils.Any(army, function(u) return math.abs(u.Location.X - WhiteHouse.Location.X) + math.abs(u.Location.Y - WhiteHouse.Location.Y) <= 10 end)
		if near then
			if Engineer.IsIdle or not CaptureOrdered then
				CaptureOrdered = true
				Engineer.Stop()
				Engineer.Capture(WhiteHouse)
			end
		elseif #army > 0 and Engineer.IsIdle then
			local lead = army[1]
			Engineer.Move(lead.Location + CVec.New(2, 3), 3)
		end
		Trigger.AfterDelay(DateTime.Seconds(3), follow)
	end
	follow()
	RVTest.After(900, function()
		RVTest.Fail("White House not taken 15 minutes into the assault (army left " .. #RA2.Alive(AssaultForce) .. ")")
	end)
end

Log = function()
	if RVTest.Done then return end
	RVTest.Log(string.format("credits Vlad1 %d Vlad2 %d, spent Vlad1 %d Vlad2 %d", Vlad1.Cash + Vlad1.Resources, Vlad2.Cash + Vlad2.Resources,
		(Spent or { })["Vlad1"] or 0, (Spent or { })["Vlad2"] or 0))
	local army = RA2.Alive(AssaultForce or { })
	if #army > 0 then
		local x, y = 0, 0
		Utils.Do(army, function(u) x = x + u.Location.X y = y + u.Location.Y end)
		RVTest.Log(string.format("assault centre %d,%d (White House %d,%d), engineer %s", math.floor(x / #army), math.floor(y / #army),
			WhiteHouse.Location.X, WhiteHouse.Location.Y, Engineer and not Engineer.IsDead and tostring(Engineer.Location) or "dead"))
	end
	RVTest.Log(string.format("t=%d defenders %d/%d, assault %d/%d, conyard %s, enemies Vlad1 %d Vlad2 %d, AI teams %d", Elapsed(),
		#RA2.Alive(Defenders), #Defenders, #RA2.Alive(AssaultForce or { }), #(AssaultForce or { }), tostring(not ConYard.IsDead),
		#Utils.Where(Vlad1.GetActors(), function(a) return a.HasProperty("Move") and not a.IsDead end),
		#Utils.Where(Vlad2.GetActors(), function(a) return a.HasProperty("Move") and not a.IsDead end), TeamsBuilt))
	Trigger.AfterDelay(DateTime.Seconds(30), Log)
end
