-- Balance check for the mission's two fights (Classic RA2 ruleset):
--  1. The base must hold for BaseHold seconds (10 minutes) against the three Yuri-controlled houses' AI teams
--     (BadGuy2 joins at 4:40, Iron Curtained tanks) and the Kirov armadas a Nuclear Missile Silo draws from
--     5:00 on. The player is modelled as a modest base with Flak Cannons and Tesla Coils (four more Flak
--     Cannons round the silo when Sofia's hint asks for them), the starting army
--     plus the 7:30 reinforcements, and a War Factory's output of two Rhinos every 40 seconds; idle units
--     engage enemies that come near them (a player reacting).
--  2. Then the Kremlin must fall within AssaultTime seconds to what the player can field by then (one Nuclear
--     Missile, 12 Rhinos, 4 Apocalypses, 6 Attack Dogs, 4 V3s and the two Kirovs); see StartAssault. Yuri's
--     Cloning Vats copy every Yuri his house trains; the log reports how many he has when the assault starts.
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

-- (Repair drones fly hidden: orders at them are dropped.)
EnemyUnits = function()
	local list = { }
	Utils.Do(EnemyHouses(), function(p)
		Utils.Do(p.GetActors(), function(a)
			if not a.IsDead and a.IsInWorld and a.HasProperty("Move") and a.HasProperty("Health") and a.Type ~= "repdron" then list[#list + 1] = a end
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
-- strike group from beyond the Kremlin walls. The Kremlin's Flak Cannons shoot down V3 rockets and Kirovs
-- (one clean V3 hit takes 27000 of its 120000 HP; rockets the flak hits do ~500), so the player knocks them
-- out first: the V3s shell the flak round the Kremlin from beyond the Tesla Coils' reach, then the Kremlin;
-- the Kirovs come up to the staging area and bomb the Kremlin once its flak is down. Rhinos, Apocalypses and
-- Attack Dogs guard the artillery against whatever comes near (tank treads and dogs make short work of
-- Yuris); if the V3s are all lost, they take out the flak and push on to the Kremlin themselves. After
-- AllInAfter seconds the player commits everything to the Kremlin.
AllInAfter = 240
Assault = { "htnk", "htnk", "htnk", "htnk", "htnk", "htnk", "htnk", "htnk", "htnk", "htnk", "htnk", "htnk",
	"apoc", "apoc", "apoc", "apoc", "dog", "dog", "dog", "dog", "dog", "dog", "v3", "v3", "v3", "v3" }

-- The defences round the Kremlin that stop the artillery and the Kirovs.
KremlinFlak = function()
	local k = Kremlin.Location
	local list = { }
	Utils.Do(EnemyHouses(), function(p)
		Utils.Do(p.GetActorsByType("naflak"), function(f)
			if not f.IsDead and math.abs(f.Location.X - k.X) <= 10 and math.abs(f.Location.Y - k.Y) <= 10 then list[#list + 1] = f end
		end)
	end)
	return list
end

StartAssault = function()
	Assaulting = true
	AssaultStart = DateTime.GameTime
	local enemies = EnemyUnits()
	local count = function(cell, range)
		return #Utils.Where(enemies, function(e) return math.abs(e.Location.X - cell.X) <= range and math.abs(e.Location.Y - cell.Y) <= range end)
	end
	RVTest.Log("Yuri's house has " .. #YuriHouse.GetActorsByType("yuri") .. " Yuris (clones made " .. tostring(YuriClones) .. ")")
	-- The Nuclear Missile goes on the thickest knot of Yuri's guard (a nuke on the Kremlin's own defences was
	-- tried: it leaves the Yuri swarm intact, and it overruns the assault).
	local yuris = Utils.Where(enemies, function(e) return e.Type == "yuri" end)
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
	-- Staging west of the Kremlin, 16 cells out: in V3 range of its flak, 15+ cells from every Tesla Coil (the
	-- earlier staging spots east and south of it lay within reach of the coils at 65,-6 and 53,2).
	local guns = CPos.New(38, -6)
	Staging = guns
	RVTest.Log("staging at " .. tostring(guns) .. " (" .. count(guns, 9) .. " enemies within 9 cells); flak round the Kremlin: " .. #KremlinFlak())
	-- The player knows where the Kremlin is (the mission pings it every 3 minutes) and has scouted it and its
	-- defences before ordering artillery at them: a short look. (Orders at a building the player never saw
	-- are dropped.)
	local look = Actor.Create("camera.10c0", true, { Owner = USSR, Location = Kremlin.Location })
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
		local idleV3 = #Utils.Where(RA2.Alive(AssaultGroup), function(a) return a.Owner == USSR and a.Type == "v3" and a.IsIdle end)
		RVTest.Log("assault group: " .. fmt(mine) .. " (idle V3s " .. idleV3 .. "); flak left " .. #KremlinFlak() .. "; mind-controlled " .. taken
			.. "; killed " .. fmt(AssaultLosses) .. "; Kremlin damage " .. fmt(KremlinDamage))
		Trigger.AfterDelay(DateTime.Seconds(30), report)
	end
	Trigger.AfterDelay(DateTime.Seconds(15), report)
	RVTest.Screenshot("assault", Map.CenterOfCell(guns))
	local mine = function(t) return Utils.Where(RA2.Alive(AssaultGroup), function(a) return a.Type == t and a.Owner == USSR and a.IsInWorld end) end
	-- The Kirovs (airborne aircraft never report idle, so they get explicit orders every 10 s) wait where they are,
	-- out of the flak's reach, and fly at the Kremlin once its flak is down (their straight route from the
	-- player's side passes no other Flak Cannon within 13 cells).
	local bomb
	bomb = function()
		if RVTest.Done or Kremlin.IsDead then return end
		local clear = #KremlinFlak() == 0 or DateTime.GameTime - AssaultStart >= DateTime.Seconds(AllInAfter)
		Utils.Do(mine("zep"), function(k)
			if clear then
				if not KirovsSent then
					KirovsSent = true
					RVTest.Log("Kirovs sent at the Kremlin " .. math.floor((DateTime.GameTime - AssaultStart) / 25) .. "s into the assault")
				end
				k.Attack(Kremlin, true, true)
			end
		end)
		Trigger.AfterDelay(DateTime.Seconds(10), bomb)
	end
	Trigger.AfterDelay(DateTime.Seconds(1), bomb)
	local push
	push = function()
		if RVTest.Done or Kremlin.IsDead then return end
		local enemies = EnemyUnits()
		local k = Kremlin.Location
		local flak = KremlinFlak()
		Pushes = (Pushes or 0) + 1
		local reaim = Pushes % 8 == 0
		local v3s = #mine("v3") > 0 and DateTime.GameTime - AssaultStart < DateTime.Seconds(AllInAfter)
		Utils.Do(RA2.Alive(AssaultGroup), function(u)
			if u.Owner ~= USSR or not u.IsInWorld or u.Type == "zep" then return end
			if u.Type == "v3" then
				-- Re-aimed every 16 s, busy or not (a V3 keeps firing at a target whose flak downs its rockets).
				if u.IsIdle or reaim then
					local target = #flak > 0 and Closest(flak, u.Location, 40) or Kremlin
					u.Attack(target, true, true)
				end
				return
			end
			if not u.IsIdle then return end
			local target = Closest(Utils.Where(enemies, function(e) return u.CanTarget(e) end), u.Location, 8)
			if target then
				u.Attack(target)
			elseif v3s then
				if math.abs(u.Location.X - Staging.X) + math.abs(u.Location.Y - Staging.Y) > 6 then u.Move(Staging, 3) end
			elseif #flak > 0 and u.CanTarget(flak[1]) then
				-- The artillery is gone: the tanks knock out the flak themselves.
				u.Attack(Closest(flak, u.Location, 60), true, true)
			elseif math.abs(u.Location.X - k.X) + math.abs(u.Location.Y - k.Y) <= 8 then
				u.Attack(Kremlin, true, true)
			else
				u.AttackMove(k, 5)
			end
		end)
		Trigger.AfterDelay(DateTime.Seconds(2), push)
	end
	Trigger.AfterDelay(DateTime.Seconds(1), push)
	RVTest.After(AssaultTime, function()
		RVTest.Fail("Kremlin still standing " .. AssaultTime .. "s into the assault (" .. math.floor(Kremlin.Health * 100 / Kremlin.MaxHealth) .. "%, assault units left "
			.. #Utils.Where(RA2.Alive(AssaultGroup), function(a) return a.Owner == USSR end) .. ", Yuris " .. #YuriHouse.GetActorsByType("yuri") .. ")")
	end)
end
