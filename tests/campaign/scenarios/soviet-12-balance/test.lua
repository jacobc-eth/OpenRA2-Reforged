-- Balance check for the mission's two fights (Classic RA2 ruleset):
--  1. The Soviet base must hold for 10 minutes once the Allies wake up early (the fleet sighted at 0:30):
--     the chronoshifted raids into the base (IFVs; on Normal/Hard Grizzlies, SEALs, a Carrier and more
--     Grizzlies) and the three Allied houses' AI teams. The player is modelled as the starting base plus what
--     the starting credits buy in the first minutes (power, refinery, War Factory, Sentry Guns, Tesla Coils,
--     Flak Cannons, 8 Rhinos, 10 Conscripts) and a War Factory's output of two Rhinos every 40 seconds;
--     idle units engage enemies that come near them (a player reacting).
--  2. Then an assault group (a Nuclear Missile with RA2's payload, the reclaimed Kirovs and three more, 12
--     Rhinos, 4 V3s and 2 Apocalypses, and the tanks of the base defence but six) must destroy the Chronosphere
--     within 6 minutes; see StartAssault.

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

-- (Repair drones fly hidden: orders at them are dropped.)
EnemyUnits = function()
	local list = { }
	Utils.Do({ Island, North, Allies, Navy, ChronoForce }, function(p)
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

-- The Chronosphere's ring of defences (Prism Towers, Pillboxes, Patriots that shoot down V3 rockets and
-- Kirovs) within `range` cells of it.
ChronoDefences = function(range, types)
	local c = Chronosphere.Location
	local list = { }
	Utils.Do({ Island, North, Allies }, function(p)
		Utils.Do(p.GetActorsByTypes(types or { "atesla", "gapill", "nasam" }), function(a)
			if not a.IsDead and math.abs(a.Location.X - c.X) <= range and math.abs(a.Location.Y - c.Y) <= range then list[#list + 1] = a end
		end)
	end)
	return list
end

-- The assault, with what a tech level 10 Soviet player brings: a Nuclear Missile on the thickest knot of the
-- Chronosphere's defences, then 12 Rhinos, 4 V3s and 2 Apocalypses moved up to a spot out of reach of the
-- Prism Towers that survived it (8 cells) and the Pillboxes, plus the reclaimed Kirovs and three more. The
-- player's tanks that held the base come along too (all but HomeGuard Rhinos: the landing craft that carry them
-- to the island aren't part of this test, so they land with the group at the staging point, with the damage they
-- took). RA2's nuke is far weaker than RV's (8% vs concrete: it barely scratches the Chronosphere and its Prism
-- Towers), so the army does the work. The V3s (range 18) shell the remaining Prism Towers, then the Patriots,
-- then the Chronosphere; the tanks guard them and go for the Chronosphere once no Prism Tower covers it or the
-- army is big enough to take the towers' fire (BigArmy tanks); the Kirovs (airborne aircraft never report idle,
-- so they get explicit orders) hold back until no Patriot within 12 cells of it is left. After AllInAfter
-- seconds the player commits everything to the Chronosphere.
AllInAfter = 120
HomeGuard = 6
BigArmy = 20
InBounds = function(c)
	local u, v = math.floor((c.X - c.Y) / 2), c.X + c.Y
	return u >= 4 and u <= 74 and v >= 30 and v <= 248
end

PickStaging = function()
	local c = Chronosphere.Location
	local towers = ChronoDefences(16, { "atesla" })
	local boxes = ChronoDefences(16, { "gapill" })
	local spawn = RA2.WP(25)
	local best, bestScore
	for dx = -17, 17 do
		for dy = -17, 17 do
			local d = math.sqrt(dx * dx + dy * dy)
			local cell = CPos.New(c.X + dx, c.Y + dy)
			if d >= 11 and d <= 16 and InBounds(cell) then
				local ok, terrain = pcall(function() return Map.TerrainType(cell) end)
				if ok and (terrain == "Clear" or terrain == "Rough" or terrain == "Road" or terrain == "DirtRoad" or terrain == "Ore" or terrain == "Gems") then
					local score = 99
					Utils.Do(towers, function(t) score = math.min(score, math.sqrt((t.Location.X - cell.X) ^ 2 + (t.Location.Y - cell.Y) ^ 2) - 8) end)
					Utils.Do(boxes, function(t) score = math.min(score, math.sqrt((t.Location.X - cell.X) ^ 2 + (t.Location.Y - cell.Y) ^ 2) - 5) end)
					score = score - math.sqrt((spawn.X - cell.X) ^ 2 + (spawn.Y - cell.Y) ^ 2) / 100
					if not best or score > bestScore then best, bestScore = cell, score end
				end
			end
		end
	end
	return best or spawn, bestScore or 0
end

StartAssault = function()
	Assaulting = true
	AssaultStart = DateTime.GameTime
	-- The player has scouted the base by now.
	Actor.Create("camera.10c0", true, { Owner = USSR, Location = Chronosphere.Location })
	-- The nuke goes where it takes out the most of what stops tanks and artillery: Prism Towers count 3,
	-- Patriots 2, Pillboxes 1.
	local defences = ChronoDefences(8)
	local weight = { atesla = 3, nasam = 2, gapill = 1 }
	local bestNuke, bestCount
	Utils.Do(defences, function(d)
		local n = 0
		Utils.Do(defences, function(e)
			if math.abs(e.Location.X - d.Location.X) <= 3 and math.abs(e.Location.Y - d.Location.Y) <= 3 then n = n + (weight[e.Type] or 1) end
		end)
		if not bestNuke or n > bestCount then bestNuke, bestCount = d.Location, n end
	end)
	RVTest.Log("defences within 8 cells of the Chronosphere: " .. #defences)
	if bestNuke then
		RVTest.Log("nuke on " .. tostring(bestNuke) .. " (defence weight " .. bestCount .. " within 3 cells)")
		local nuke = Actor.Create("rvtest.nuke", true, { Owner = USSR, Location = bestNuke })
		Trigger.AfterDelay(1, function() nuke.Kill() end)
	end
	Trigger.AfterDelay(DateTime.Seconds(4), MoveUp)
end

MoveUp = function()
	local staging, margin = PickStaging()
	Staging = staging
	RVTest.Log(string.format("after the nuke: defences within 8 cells %d (Prism Towers within 16: %d), Chronosphere %d%%; staging at %s (%.1f cells beyond the nearest tower/pillbox reach)",
		#ChronoDefences(8), #ChronoDefences(16, { "atesla" }), math.floor(Chronosphere.Health * 100 / Chronosphere.MaxHealth), tostring(staging), margin))
	AssaultGroup = { }
	for i, t in ipairs(Assault) do
		AssaultGroup[#AssaultGroup + 1] = Actor.Create(t, true, { Owner = USSR, Location = staging + CVec.New(i % 5 - 2, math.floor(i / 5) - 2) })
	end
	-- The base defence's tanks (all but HomeGuard Rhinos, the most damaged stay) join the landing.
	local home = Utils.Where(USSR.GetActors(), function(a)
		return not a.IsDead and a.IsInWorld and (a.Type == "htnk" or a.Type == "apoc") and not Utils.Any(AssaultGroup, function(g) return g == a end)
	end)
	table.sort(home, function(a, b) return a.Health * b.MaxHealth > b.Health * a.MaxHealth end)
	local joined = 0
	for i = 1, #home - HomeGuard do
		local old = home[i]
		local hp = old.Health
		local u = Actor.Create(old.Type, true, { Owner = USSR, Location = staging + CVec.New(i % 6 - 3, math.floor(i / 6) + 2) })
		old.Destroy()
		pcall(function() u.Health = math.min(u.MaxHealth, hp) end)
		AssaultGroup[#AssaultGroup + 1] = u
		joined = joined + 1
	end
	RVTest.Log("base defence tanks joining the assault: " .. joined .. " of " .. #home)
	local spawn = RA2.WP(25)
	Utils.Do(CapturedKirovs, function(k)
		if k.IsDead then return end
		k.Owner = USSR
		AssaultGroup[#AssaultGroup + 1] = k
	end)
	for i = 1, 3 do
		AssaultGroup[#AssaultGroup + 1] = Reinforcements.Reinforce(USSR, { "zep" }, { spawn + CVec.New(i, -2) })[1]
	end
	AssaultLosses, ChronoDamage = { }, { }
	Utils.Do(AssaultGroup, function(u)
		Trigger.OnKilled(u, function(self, killer)
			local k = self.Type .. "<" .. (killer and killer.Type or "?")
			AssaultLosses[k] = (AssaultLosses[k] or 0) + 1
		end)
	end)
	local chronoHP = Chronosphere.Health
	Trigger.OnDamaged(Chronosphere, function(self, attacker)
		local t = attacker and attacker.Type or "?"
		ChronoDamage[t] = (ChronoDamage[t] or 0) + (chronoHP - self.Health)
		chronoHP = self.Health
	end)
	local report
	report = function()
		if RVTest.Done or Chronosphere.IsDead then return end
		local mine = { }
		Utils.Do(RA2.Alive(AssaultGroup), function(a) if a.Owner == USSR then mine[a.Type] = (mine[a.Type] or 0) + 1 end end)
		local fmt = function(t) local p = { } for k, v in pairs(t) do p[#p + 1] = k .. "=" .. v end return table.concat(p, " ") end
		RVTest.Log("assault group: " .. fmt(mine) .. "; Prism Towers within 9 cells " .. #ChronoDefences(9, { "atesla" }) .. ", Patriots within 12 "
			.. #ChronoDefences(12, { "nasam" }) .. "; killed " .. fmt(AssaultLosses) .. "; Chronosphere damage " .. fmt(ChronoDamage))
		Trigger.AfterDelay(DateTime.Seconds(30), report)
	end
	Trigger.AfterDelay(DateTime.Seconds(15), report)
	RVTest.Screenshot("assault", Map.CenterOfCell(staging))
	local bomb
	bomb = function()
		if RVTest.Done or Chronosphere.IsDead then return end
		local allIn = DateTime.GameTime - AssaultStart >= DateTime.Seconds(AllInAfter)
		if allIn or #ChronoDefences(12, { "nasam" }) == 0 then
			if not KirovsSent then
				KirovsSent = true
				RVTest.Log("Kirovs sent " .. math.floor((DateTime.GameTime - AssaultStart) / 25) .. "s into the assault")
			end
			Utils.Do(Utils.Where(RA2.Alive(AssaultGroup), function(a) return a.Type == "zep" and a.Owner == USSR end), function(k)
				k.Attack(Chronosphere, true, true)
			end)
		end
		Trigger.AfterDelay(DateTime.Seconds(10), bomb)
	end
	Trigger.AfterDelay(DateTime.Seconds(1), bomb)
	local push
	push = function()
		if RVTest.Done or Chronosphere.IsDead then return end
		local enemies = EnemyUnits()
		local towers = ChronoDefences(16, { "atesla" })
		local tanks = #Utils.Where(RA2.Alive(AssaultGroup), function(a) return a.Owner == USSR and (a.Type == "htnk" or a.Type == "apoc") end)
		local covered = #ChronoDefences(9, { "atesla" }) > 0 and DateTime.GameTime - AssaultStart < DateTime.Seconds(AllInAfter) and tanks < BigArmy
		local patriots = ChronoDefences(12, { "nasam" })
		Utils.Do(RA2.Alive(AssaultGroup), function(u)
			if not u.IsIdle or u.Owner ~= USSR or u.Type == "zep" then return end
			if u.Type == "v3" then
				local target = (#towers > 0 and Closest(towers, u.Location, 60)) or (#patriots > 0 and Closest(patriots, u.Location, 60)) or Chronosphere
				u.Attack(target, true, true)
				return
			end
			local target = Closest(Utils.Where(enemies, function(e) return u.CanTarget(e) end), u.Location, 8)
			if target then
				u.Attack(target)
			elseif not covered then
				u.Attack(Chronosphere, true, true)
			elseif math.abs(u.Location.X - Staging.X) + math.abs(u.Location.Y - Staging.Y) > 6 then
				u.Move(Staging, 3)
			end
		end)
		Trigger.AfterDelay(DateTime.Seconds(2), push)
	end
	Trigger.AfterDelay(DateTime.Seconds(1), push)
	RVTest.After(360, function()
		RVTest.Fail("Chronosphere still standing 6 minutes into the assault (" .. math.floor(Chronosphere.Health * 100 / Chronosphere.MaxHealth) .. "%, assault units left "
			.. #Utils.Where(RA2.Alive(AssaultGroup), function(a) return a.Owner == USSR end) .. ")")
	end)
end
