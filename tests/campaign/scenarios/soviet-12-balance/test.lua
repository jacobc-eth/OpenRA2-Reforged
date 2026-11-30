-- Balance check for the mission's two fights. RV's units are deadlier than RA2's, so:
--  1. The Soviet base must hold for 10 minutes once the Allies wake up early (the fleet sighted at 0:30):
--     the chronoshifted raids into the base (IFVs; on Normal/Hard Grizzlies, SEALs, a Carrier and more
--     Grizzlies) and the three Allied houses' AI teams. The player is modelled as the starting base plus what
--     the starting credits buy in the first minutes (power, refinery, War Factory, Sentry Guns, Tesla Coils,
--     Flak Cannons, 8 Rhinos, 10 Conscripts) and a War Factory's output of two Rhinos every 40 seconds;
--     idle units engage enemies that come near them (a player reacting).
--  2. Then an assault group (the reclaimed Kirovs and three more, 12 Rhinos, 4 V3s and 2 Apocalypses) must
--     destroy the Chronosphere within 6 minutes.

Base = {
	{ "napowr", -9, -6 }, { "napowr", -9, -2 }, { "narefn", 4, 6 }, { "naweap", -4, 8 }, { "natech", 8, 2 },
	{ "nalasr", -12, 4 }, { "nalasr", -12, 8 }, { "nalasr", 0, 12 }, { "tesla", -10, 10 }, { "tesla", 4, 12 },
	{ "naflak", -6, -8 }, { "naflak", 6, -6 }
}
Army = { "htnk", "htnk", "htnk", "htnk", "htnk", "htnk", "htnk", "htnk", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2" }
Assault = { "htnk", "htnk", "htnk", "htnk", "htnk", "htnk", "htnk", "htnk", "htnk", "htnk", "htnk", "htnk", "v3", "v3", "v3", "v3", "apoc", "apoc" }

RVTest.Setup = function()
	Trigger.OnPlayerLost(USSR, function() RVTest.Fail("mission lost (" .. Phase() .. ")") end)
	Trigger.OnPlayerWon(USSR, function()
		RVTest.Pass(string.format("base held 10 min (conyard %d%%, buildings lost %d, chrono raids %d, AI teams %d); Chronosphere destroyed %ds after the assault began",
			BaseHP, BuildingsLost, ChronoTeams or 0, AITeamsBuilt or 0, math.floor((DateTime.GameTime - AssaultStart) / 25)))
	end)

	Yard = USSR.GetActorsByType("nacnst")[1]
	local c = Yard.Location
	BuildingsLost = 0
	Utils.Do(USSR.GetActors(), function(a)
		if a.HasProperty("StartBuildingRepairs") then Trigger.OnKilled(a, function() BuildingsLost = BuildingsLost + 1 end) end
	end)
	Utils.Do(Base, function(b)
		local a = Actor.Create(b[1], true, { Owner = USSR, Location = c + CVec.New(b[2], b[3]) })
		Trigger.OnKilled(a, function() BuildingsLost = BuildingsLost + 1 end)
	end)
	for i, t in ipairs(Army) do
		Actor.Create(t, true, { Owner = USSR, Location = c + CVec.New(i % 6 - 8, 4 + math.floor(i / 6)) })
	end
	Defend()
	RA2.Every(40, function()
		Utils.Do({ "htnk", "htnk" }, function(t) Actor.Create(t, true, { Owner = USSR, Location = c + CVec.New(-4, 11) }) end)
	end, function() return RVTest.Done or Assaulting end)
	Log()

	-- A scout sights the Allied fleet early [First Contact].
	RVTest.After(30, function()
		Actor.Create("zep", true, { Owner = USSR, Location = RA2.Tagged("First Contact")[1].Location })
	end)

	RVTest.After(600, function()
		RVTest.Expect(not Yard.IsDead, "Construction Yard survived 10 minutes")
		if RVTest.Done then return end
		BaseHP = math.floor(Yard.Health * 100 / Yard.MaxHealth)
		RVTest.Log("base held: conyard " .. BaseHP .. "%, buildings lost " .. BuildingsLost)
		StartAssault()
	end)
end

Phase = function() return Assaulting and "assault" or "base defence" end

EnemyUnits = function()
	local list = { }
	Utils.Do({ Island, North, Allies, Navy, ChronoForce }, function(p)
		Utils.Do(p.GetActors(), function(a)
			if not a.IsDead and a.IsInWorld and a.HasProperty("Move") and a.HasProperty("Health") then list[#list + 1] = a end
		end)
	end)
	return list
end

Closest = function(actors, cell, range)
	local best, bestDistance
	Utils.Do(actors, function(a)
		local dx, dy = math.abs(a.Location.X - cell.X), math.abs(a.Location.Y - cell.Y)
		if dx > range or dy > range then return end
		if not best or dx + dy < bestDistance then best, bestDistance = a, dx + dy end
	end)
	return best
end

-- Idle units engage the closest enemy within 10 cells of themselves.
Defend = function()
	if RVTest.Done then return end
	local enemies = EnemyUnits()
	Utils.Do(USSR.GetActors(), function(d)
		if d.IsDead or not d.IsInWorld or not d.IsIdle or not d.HasProperty("Attack") or not d.HasProperty("Move") then return end
		if AssaultGroup and Utils.Any(AssaultGroup, function(a) return a == d end) then return end
		local target = Closest(Utils.Where(enemies, function(e) return d.CanTarget(e) end), d.Location, 10)
		if target then d.Attack(target) end
	end)
	Trigger.AfterDelay(DateTime.Seconds(2), Defend)
end

Log = function()
	if RVTest.Done then return end
	local count = function(p) return #Utils.Where(p.GetActors(), function(a) return a.HasProperty("Move") and not a.IsDead end) end
	RVTest.Log(string.format("%s: conyard %s, player units %d, buildings lost %d, enemies BG1 %d BG2 %d BG3 %d Other3 %d, AI teams %d, chrono raids %d, Chronosphere %s",
		Phase(), Yard.IsDead and "dead" or (math.floor(Yard.Health * 100 / Yard.MaxHealth) .. "%"), count(USSR), BuildingsLost,
		count(Island), count(North), count(Allies), count(ChronoForce), AITeamsBuilt or 0, ChronoTeams or 0,
		Chronosphere.IsDead and "destroyed" or (math.floor(Chronosphere.Health * 100 / Chronosphere.MaxHealth) .. "%")))
	Trigger.AfterDelay(DateTime.Seconds(30), Log)
end

StartAssault = function()
	Assaulting = true
	AssaultStart = DateTime.GameTime
	local spawn = RA2.WP(25)
	-- The player has scouted the base by now.
	Actor.Create("camera.10c0", true, { Owner = USSR, Location = Chronosphere.Location })
	AssaultGroup = { }
	for i, t in ipairs(Assault) do
		AssaultGroup[#AssaultGroup + 1] = Actor.Create(t, true, { Owner = USSR, Location = spawn + CVec.New(i % 5 - 2, math.floor(i / 5)) })
	end
	Utils.Do(CapturedKirovs, function(k)
		if k.IsDead then return end
		k.Owner = USSR
		AssaultGroup[#AssaultGroup + 1] = k
	end)
	for i = 1, 3 do
		AssaultGroup[#AssaultGroup + 1] = Reinforcements.Reinforce(USSR, { "zep" }, { spawn + CVec.New(i, -2) })[1]
	end
	RVTest.Screenshot("assault", Map.CenterOfCell(spawn))
	local push
	push = function()
		if RVTest.Done or Chronosphere.IsDead then return end
		local enemies = EnemyUnits()
		Utils.Do(RA2.Alive(AssaultGroup), function(u)
			if not u.IsIdle or u.Owner ~= USSR then return end
			local target = u.Type ~= "zep" and Closest(Utils.Where(enemies, function(e) return u.CanTarget(e) end), u.Location, 6) or nil
			u.Attack(target or Chronosphere, true, true)
		end)
		Trigger.AfterDelay(DateTime.Seconds(2), push)
	end
	push()
	RVTest.After(360, function()
		RVTest.Fail("Chronosphere still standing 6 minutes into the assault (" .. math.floor(Chronosphere.Health * 100 / Chronosphere.MaxHealth) .. "%, assault units left "
			.. #Utils.Where(RA2.Alive(AssaultGroup), function(a) return a.Owner == USSR end) .. ")")
	end)
end
