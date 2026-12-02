-- Plays the Allied 06 trigger chain to victory: the landing, the Prism Tower demonstration, taking command of
-- the Pentagon, both Soviet AIs, the flank attack, the northern base waking up when its outskirts are seen
-- (main attack, street patrols), the terror drone raid and its hint, a monument's crate, the civilian panic,
-- the park ambience, a base rebuilding a lost node, then fire sale + eviction of a garrisoned city building,
-- real player tanks destroying a Construction Yard, and the Soviets' destruction.
-- Player units are invulnerable here (rules.yaml) so the test checks logic, not combat.

Schedule.ServiceDepotHint = 20
TeamInterval = { easy = 15, normal = 15, hard = 15 }
BaseBuildRate = { easy = 1, normal = 1, hard = 1 }

RVTest.Setup = function()
	RVTest.Expect(RA2Data.Strings["mission:all06a1"] ~= nil, "objective text exported from ra2.csf")
	RVTest.Expect(RA2Data.Speech["mis_a6_evaterrorattacks"] ~= nil, "EVA lines exported from eva.ini")
	RVTest.Expect(#Pentagon == 26, "26 Pentagon actors tagged (got " .. #Pentagon .. ")")
	RVTest.Expect(#EvictionSites == 4, "the four buildings to evict found (got " .. #EvictionSites .. ")")
	RVTest.Expect(#Utils.Where(Monuments, function(m) return m.Actor ~= nil end) == 4, "four monuments found")
	if RVTest.Done then return end

	Trigger.OnPlayerLost(Allies, function() RVTest.Fail("player lost") end)
	Trigger.OnPlayerWon(Allies, function()
		RVTest.Expect(Allies.IsObjectiveCompleted(CommandObjective), "objective 1 completed")
		RVTest.Pass("mission won (fodder teams " .. tostring(FodderSent) .. ", AI teams " .. tostring(AITeamsBuilt) .. ": "
			.. table.concat(AITeamLog or { }, ", ") .. ")")
	end)

	RVTest.WaitFor("Prism Fodder5 and objective 1", 20, function() return FodderFiveGone and CommandObjective ~= nil end, function() end)
	RVTest.WaitFor("three landing craft unload", 150, function() return LandingsDone == 3 end, function()
		RVTest.WaitFor("reinforcements ready", 10, function() return ReinforcementsReady end, function() end)
	end)
	RVTest.WaitFor("player takes command at the Pentagon", 150, function() return CommandTaken end, function()
		RVTest.Expect(SovietObjective ~= nil and Allies.IsObjectiveCompleted(CommandObjective), "objective 2 given, objective 1 done")
		RVTest.WaitFor("southern base AI starts", 60, function() return AIStarted and AIStarted["BadGuy2"] end, function()
			RVTest.Log("fodder teams so far: " .. tostring(FodderSent))
		end)
	end)
	RVTest.WaitFor("flank attack", 100, function() return FlankAttack ~= nil end, function()
		RVTest.Expect(#FlankAttack == 8, "flank attack recruits 3 Rhinos and 5 Conscripts (got " .. #FlankAttack .. ")")
	end)

	RVTest.After(100, WakeBadGuy1)
end

WakeBadGuy1 = function()
	-- A GI by the refinery on the northern base's outskirts.
	local refinery = Map.NamedActor("Structure1033147")
	Actor.Create("e1", true, { Owner = Allies, Location = CPos.New(refinery.Location.X + 4, refinery.Location.Y + 3) })
	RVTest.WaitFor("northern base wakes up when seen", 15, function() return BadGuy1Started == "discovered" end, function()
		RVTest.Log("BG1 main attack: " .. #BG1MainAttack .. " units")
		RVTest.WaitFor("street patrols", 10, function() return StreetPatrols ~= nil and #StreetPatrols == 12 end, function() end)
		Rebuild()
	end)
end

-- A destroyed power plant of the southern base is rebuilt while its Construction Yard stands.
Rebuild = function()
	local power = BadGuy2.GetActorsByType("napowr")[1]
	power.Kill()
	RVTest.WaitFor("the southern base rebuilds a power plant", 60, function() return (BasesRebuilt or 0) >= 1 end, Extras)
end

Extras = function()
	-- A GI garrisons the bunker at BP (to be evicted later).
	Bunker = Utils.Where(EvictionSites, function(b) return b.Type == "cabunk01" end)[1]
	local gi = Actor.Create("e1", true, { Owner = Allies, Location = CPos.New(Bunker.Location.X + 3, Bunker.Location.Y + 3) })
	local enter
	enter = function()
		if gi.IsDead or not gi.IsInWorld or Bunker.GarrisonerCount > 0 then return end
		if gi.IsIdle then gi.EnterGarrisonable(Bunker) end
		Trigger.AfterDelay(DateTime.Seconds(3), enter)
	end
	Trigger.AfterDelay(DateTime.Seconds(1), enter)
	RVTest.After(40, function()
		RVTest.Log("bunker " .. Bunker.Type .. " at " .. tostring(Bunker.Location) .. " owner " .. Bunker.Owner.InternalName
			.. " garrisoners " .. Bunker.GarrisonerCount .. "; GI at " .. tostring(gi.Location) .. " idle " .. tostring(gi.IsIdle)
			.. " in world " .. tostring(gi.IsInWorld) .. "; AI teams " .. tostring(AITeamsBuilt))
	end)

	TerrorDronesCreated()
	local terrorDone = false
	RVTest.WaitFor("terror drones loosed", 30, function() return TerrorInbound ~= nil end, function()
		RVTest.Expect(#TerrorInbound == 5, "five terror drones")
		RVTest.WaitFor("service depot hint", 30, function() return ServiceDepotHinted end, function() terrorDone = true end)
	end)

	local lincoln = Monuments[1].Actor
	lincoln.Health = lincoln.MaxHealth
	RVTest.WaitFor("crate for the repaired Lincoln Memorial", 5, function() return CratesFound >= 1 end, function() end)

	RVTest.EnterCellTag("Civilian Panic-ers", BadGuy1, "e2")
	RVTest.WaitFor("civilians panic", 5, function() return CiviliansPanicked end, function()
		RVTest.Expect(#PanickedCivilians == 3, "three city civilians recruited (got " .. #PanickedCivilians .. ")")
	end)

	Actor.Create("e1", true, { Owner = Allies, Location = RA2.WP(60) })
	RVTest.WaitFor("park birds", 5, function() return ParkSounds end, function() end)

	RVTest.WaitFor("a GI garrisons the bunker at BP", 120, function() return Bunker.GarrisonerCount > 0 end, function()
		RVTest.WaitFor("AI teams built and the drone raid over", 200, function()
			return (AITeamsBuilt or 0) >= 3 and terrorDone
		end, Finale)
	end)
end

Finale = function()
	Utils.Do(BadGuy1.GetActorsByTypes({ "nacnst", "nahand", "naweap" }), function(a) a.Kill() end)
	RVTest.WaitFor("fire sale and eviction", 10, function() return (FireSales or 0) >= 1 and Evicted end, function()
		-- (Within the mission's eviction window: it re-orders the unload every 2 s for 30 s.)
		RVTest.After(10, function()
			if Bunker.IsDead then return end
			RVTest.Log("bunker after 10 s: garrisoners " .. Bunker.GarrisonerCount .. ", owner " .. Bunker.Owner.InternalName
				.. ", health " .. Bunker.Health .. "/" .. Bunker.MaxHealth)
		end)
		RVTest.WaitFor("the bunker emptied", 30, function() return Bunker.IsDead or Bunker.GarrisonerCount == 0 end, Assault)
	end)
end

-- Real player tanks can attack the southern base's Construction Yard (they damage it; a Soviet yard soaks a lot),
-- then the rest of the Soviets are removed.
Assault = function()
	local yard = BadGuy2.GetActorsByType("nacnst")[1]
	-- The player has scouted the base (units can only attack what their owner sees); the tanks stand on free
	-- ground a few cells from the yard.
	Actor.Create("camera.10c0", true, { Owner = Allies, Location = yard.Location })
	local tanks = { }
	for r = 4, 9 do
		for dx = -r, r do
			for _, dy in ipairs({ -r, r }) do
				local c = CPos.New(yard.Location.X + dx, yard.Location.Y + dy)
				local t = Map.TerrainType(c)
				if #tanks < 4 and (t == "Clear" or t == "Road" or t == "Rough") and #RA2.ActorsNear(c, 1, function(a) return not a.IsDead end) == 0 then
					tanks[#tanks + 1] = Actor.Create("mtnk", true, { Owner = Allies, Location = c })
				end
			end
		end
	end
	RVTest.Expect(#tanks > 0, "free ground near the Construction Yard")
	RVTest.After(60, function()
		Utils.Do(tanks, function(t)
			RVTest.Log("tank " .. (t.IsDead and "dead" or (tostring(t.Location) .. " idle " .. tostring(t.IsIdle))) .. "; yard "
				.. (yard.IsDead and "dead" or tostring(yard.Health)))
		end)
	end)
	local order
	local lastHP, still = nil, 0
	order = function()
		if RVTest.Done or yard.IsDead then return end
		-- No damage to the yard for 6 s (the tanks busy with the base's defenders, which the classic Grizzlies
		-- outlast but take long to kill): a player focuses them on the objective.
		still = (lastHP == yard.Health) and still + 1 or 0
		lastHP = yard.Health
		Utils.Do(tanks, function(t)
			if t.IsDead or not t.IsInWorld then return end
			if t.IsIdle then
				t.Attack(yard, true, true)
			elseif still >= 2 and still % 2 == 0 then
				t.Stop()
				t.Attack(yard, true, true)
			end
		end)
		Trigger.AfterDelay(DateTime.Seconds(3), order)
	end
	Trigger.AfterDelay(DateTime.Seconds(1), order)
	local full = yard.Health
	RVTest.WaitFor("Grizzlies damage the Construction Yard", 120, function() return yard.IsDead or yard.Health < full * 0.97 end, function()
		local sweep
		sweep = function()
			if RVTest.Done then return end
			Utils.Do({ BadGuy1, BadGuy2 }, function(p)
				Utils.Do(p.GetActors(), function(a)
					if not a.IsDead and a.HasProperty("Health") and string.sub(a.Type, 1, 2) ~= "ca" then a.Kill() end
				end)
			end)
			Trigger.AfterDelay(DateTime.Seconds(2), sweep)
		end
		sweep()
		RVTest.After(60, function() RVTest.Fail("no victory 60 s after wiping out the Soviets") end)
	end)
end
