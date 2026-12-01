-- Balance check for the mission's two fights (RV's units are deadlier than RA2's):
--  1. The base must hold for BaseHold seconds (10 minutes) against the three Yuri-controlled houses' AI teams
--     (BadGuy2 joins at 4:40, Iron Curtained tanks) and the Kirov armadas a Nuclear Missile Silo draws from
--     5:00 on. The player is modelled as a modest base with Flak Cannons and Tesla Coils (four more Flak
--     Cannons round the silo when Sofia's hint asks for them), the starting army
--     plus the 7:30 reinforcements, and a War Factory's output of two Rhinos every 40 seconds; idle units
--     engage enemies that come near them (a player reacting).
--  2. Then the Kremlin must fall within AssaultTime seconds to what the player can field by then (one Nuclear
--     Missile, 12 Rhinos, 4 Apocalypses, 6 Attack Dogs, 4 V3s and the two Kirovs). Before the YuriCap tuning
--     (mission script) Yuri's guard grew to 120-190 Yuris and this failed with the Kremlin untouched.
--     The player has scouted the Kremlin before the V3s and Kirovs are ordered at it (orders at a building the
--     player never saw are dropped: a Hard run failed with the Kremlin untouched for 480 s when the tanks were
--     mind-controlled before they came within sight of it).
Base = {
	{ "napowr", -8, -6 }, { "napowr", -8, -2 }, { "nanrct", -8, 2 }, { "nahand", 5, -6 }, { "narefn", 5, -1 },
	{ "naweap", 5, 4 }, { "naradr", -4, 6 }, { "natech", 0, 7 },
	{ "naflak", -3, -8 }, { "naflak", 3, -8 }, { "naflak", -10, 6 }, { "naflak", 10, 6 }, { "naflak", -10, -8 }, { "naflak", 10, -8 },
	{ "tesla", -2, -10 }, { "tesla", 2, -10 }
}
BaseHold = 600
SiloAt = 300
AssaultTime = 480

RVTest.Setup = function()
	Trigger.OnPlayerLost(USSR, function() RVTest.Fail("mission lost (" .. Phase() .. ")") end)
	Trigger.OnPlayerWon(USSR, function()
		RVTest.Pass(string.format("base held " .. BaseHold .. " s (conyard %d%%, buildings lost %d, Kirov waves %d, AI teams %d, Iron Curtains %d); Kremlin destroyed %ds after the assault began",
			BaseHP, BuildingsLost, KirovWavesSent, AITeamsBuilt or 0, IronCurtainsUsed or 0, math.floor((DateTime.GameTime - AssaultStart) / 25)))
	end)

	RVTest.WaitFor("MCV deployed", 40, function() return #USSR.GetActorsByType("nacnst") > 0 end, function()
		Yard = USSR.GetActorsByType("nacnst")[1]
		local c = Yard.Location
		BuildingsLost = 0
		Utils.Do(Base, function(b)
			local a = Actor.Create(b[1], true, { Owner = USSR, Location = c + CVec.New(b[2], b[3]) })
			Trigger.OnKilled(a, function() BuildingsLost = BuildingsLost + 1 end)
		end)
		Trigger.OnKilled(Yard, function() BuildingsLost = BuildingsLost + 1 end)
		Defend()
		RA2.Every(40, function()
			Utils.Do({ "htnk", "htnk" }, function(t) Actor.Create(t, true, { Owner = USSR, Location = c + CVec.New(5, 8) }) end)
		end, function() return RVTest.Done or Assaulting end)
		Log()
	end)

	RVTest.After(SiloAt, function()
		Silo = Actor.Create("namisl", true, { Owner = USSR, Location = Yard.Location + CVec.New(0, -5) })
		Trigger.OnKilled(Silo, function() BuildingsLost = BuildingsLost + 1 end)
	end)

	-- The player heeds Sofia's hint ("build lots of Flak Cannons", 20 s after the silo): four more round it.
	RVTest.After(SiloAt + 20, function()
		Utils.Do({ { -3, -7 }, { 3, -7 }, { -4, -3 }, { 4, -3 } }, function(o)
			local a = Actor.Create("naflak", true, { Owner = USSR, Location = Yard.Location + CVec.New(o[1], o[2]) })
			Trigger.OnKilled(a, function() BuildingsLost = BuildingsLost + 1 end)
		end)
	end)

	RVTest.After(BaseHold, function()
		RVTest.Expect(not Yard.IsDead, "Construction Yard survived " .. BaseHold .. " s")
		RVTest.Expect(not Silo.IsDead, "silo survived the Kirov armadas (" .. KirovWavesSent .. " waves)")
		if RVTest.Done then return end
		BaseHP = math.floor(Yard.Health * 100 / Yard.MaxHealth)
		RVTest.Log("base held: conyard " .. BaseHP .. "%, buildings lost " .. BuildingsLost)
		StartAssault()
	end)
end

Phase = function() return Assaulting and "assault" or "base defence" end

-- Idle units engage the closest enemy within 10 cells of themselves.
EnemyHouses = function() return { Occupied1, Occupied2, YuriHouse } end

EnemyUnits = function()
	local list = { }
	Utils.Do(EnemyHouses(), function(p)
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
	RVTest.Log(string.format("%s: conyard %s, player units %d, buildings lost %d, enemies BG1 %d BG2 %d Yuri %d, AI teams %d, Kirov waves %d, Kremlin %s",
		Phase(), Yard.IsDead and "dead" or (math.floor(Yard.Health * 100 / Yard.MaxHealth) .. "%"), count(USSR), BuildingsLost,
		count(Occupied1), count(Occupied2), count(YuriHouse), AITeamsBuilt or 0, KirovWavesSent,
		Kremlin.IsDead and "destroyed" or (math.floor(Kremlin.Health * 100 / Kremlin.MaxHealth) .. "%")))
	Trigger.AfterDelay(DateTime.Seconds(30), Log)
end

-- The assault, the way the mission is won: a Nuclear Missile on the thickest knot of Yuri's guard, then a
-- strike group from beyond the Kremlin walls. Rhinos, Apocalypses and Attack Dogs go for the Yuris near them
-- (dogs and tank treads make short work of infantry), V3s and the two Kirovs go for the Kremlin, and the tanks
-- push on to the Kremlin once no enemy is near them.
Assault = { "htnk", "htnk", "htnk", "htnk", "htnk", "htnk", "htnk", "htnk", "htnk", "htnk", "htnk", "htnk",
	"apoc", "apoc", "apoc", "apoc", "dog", "dog", "dog", "dog", "dog", "dog", "v3", "v3", "v3", "v3" }

StartAssault = function()
	Assaulting = true
	AssaultStart = DateTime.GameTime
	local enemies = EnemyUnits()
	local count = function(cell, range)
		return #Utils.Where(enemies, function(e) return math.abs(e.Location.X - cell.X) <= range and math.abs(e.Location.Y - cell.Y) <= range end)
	end
	local yuris = Utils.Where(enemies, function(e) return e.Type == "yuri" end)
	RVTest.Log("Yuri's house has " .. #YuriHouse.GetActorsByType("yuri") .. " Yuris (clones made " .. tostring(YuriClones)
		.. ", capped " .. tostring(YuriClonesCapped) .. ")")
	local bestNuke, bestCount
	Utils.Do(yuris, function(y)
		local n = count(y.Location, 3)
		if not bestNuke or n > bestCount then bestNuke, bestCount = y.Location, n end
	end)
	if bestNuke then
		RVTest.Log("nuke on " .. tostring(bestNuke) .. " (" .. bestCount .. " units within 3 cells)")
		local nuke = Actor.Create("rvtest.nuke", true, { Owner = USSR, Location = bestNuke })
		Trigger.AfterDelay(1, function() nuke.Kill() end)
	end
	local guns, fewest
	Utils.Do({ CPos.New(70, -8), CPos.New(70, 0), CPos.New(66, 6), CPos.New(58, 9), CPos.New(48, 8), CPos.New(38, -6) }, function(c)
		local n = count(c, 9)
		if not guns or n < fewest then guns, fewest = c, n end
	end)
	RVTest.Log("staging at " .. tostring(guns) .. " (" .. fewest .. " enemies within 9 cells)")
	-- The player knows where the Kremlin is (the mission pings it every 3 minutes) and has had it in sight
	-- before ordering artillery at it: a scouting run, modelled as a short look. Without it the V3s and Kirovs,
	-- which can only be ordered at a building the player has seen, could only fire once the tanks had come
	-- within sight of the Kremlin (one Hard run, tanks mind-controlled on the way: Kremlin untouched for 480 s).
	local look = Actor.Create("camera.6c0", true, { Owner = USSR, Location = Kremlin.Location })
	Trigger.AfterDelay(DateTime.Seconds(3), function() look.Destroy() end)
	AssaultGroup = { }
	for i, t in ipairs(Assault) do
		AssaultGroup[#AssaultGroup + 1] = Actor.Create(t, true, { Owner = USSR, Location = guns + CVec.New(i % 5 - 2, math.floor(i / 5) - 2) })
	end
	Utils.Do(USSR.GetActorsByType("zep"), function(k) AssaultGroup[#AssaultGroup + 1] = k end)
	-- What a failed assault lost its units to, and what hit the Kremlin.
	AssaultLosses, KremlinDamage = { }, { }
	Utils.Do(AssaultGroup, function(u)
		Trigger.OnKilled(u, function(self, killer)
			local k = self.Type .. "<" .. (killer and killer.Type or "?")
			AssaultLosses[k] = (AssaultLosses[k] or 0) + 1
		end)
	end)
	local kremlinHP = Kremlin.Health
	Trigger.OnDamaged(Kremlin, function(self, attacker)
		local t = attacker and (attacker.Type .. "@" .. attacker.Owner.Name) or "?"
		KremlinDamage[t] = (KremlinDamage[t] or 0) + (kremlinHP - self.Health)
		kremlinHP = self.Health
	end)
	local report
	report = function()
		if RVTest.Done or Kremlin.IsDead then return end
		local mine, taken = { }, 0
		Utils.Do(RA2.Alive(AssaultGroup), function(a)
			if a.Owner == USSR then mine[a.Type] = (mine[a.Type] or 0) + 1 else taken = taken + 1 end
		end)
		local fmt = function(t) local p = { } for k, v in pairs(t) do p[#p + 1] = k .. "=" .. v end return table.concat(p, " ") end
		local idleV3 = #Utils.Where(RA2.Alive(AssaultGroup), function(a) return a.Owner == USSR and (a.Type == "v3" or a.Type == "zep") and a.IsIdle end)
		RVTest.Log("assault group: " .. fmt(mine) .. " (idle V3s/Kirovs " .. idleV3 .. "); mind-controlled " .. taken .. "; killed " .. fmt(AssaultLosses)
			.. "; Kremlin damage " .. fmt(KremlinDamage))
		Trigger.AfterDelay(DateTime.Seconds(30), report)
	end
	Trigger.AfterDelay(DateTime.Seconds(15), report)
	RVTest.Screenshot("assault", Map.CenterOfCell(guns))
	local push
	push = function()
		if RVTest.Done or Kremlin.IsDead then return end
		local enemies = EnemyUnits()
		local k = Kremlin.Location
		Utils.Do(RA2.Alive(AssaultGroup), function(u)
			if not u.IsIdle or u.Owner ~= USSR or not u.IsInWorld then return end
			if u.Type == "v3" or u.Type == "zep" then
				u.Attack(Kremlin, true, true)
				return
			end
			local target = Closest(Utils.Where(enemies, function(e) return u.CanTarget(e) end), u.Location, 8)
			if target then
				u.Attack(target)
			elseif math.abs(u.Location.X - k.X) + math.abs(u.Location.Y - k.Y) <= 8 then
				u.Attack(Kremlin, true, true)
			else
				u.AttackMove(k, 5)
			end
		end)
		Trigger.AfterDelay(DateTime.Seconds(2), push)
	end
	push()
	RVTest.After(AssaultTime, function()
		RVTest.Fail("Kremlin still standing " .. AssaultTime .. "s into the assault (" .. math.floor(Kremlin.Health * 100 / Kremlin.MaxHealth) .. "%, assault units left "
			.. #Utils.Where(RA2.Alive(AssaultGroup), function(a) return a.Owner == USSR end) .. ", Yuris " .. #YuriHouse.GetActorsByType("yuri") .. ")")
	end)
end
