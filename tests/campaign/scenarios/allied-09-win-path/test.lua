-- Plays the Allied 09 trigger chain to victory: the SEAL drop and objectives, the patrols, freeing the POWs and
-- the Grizzlies (Nighthawk with Engineers, the Soviet check patrol, the Flak Track patrol), the airport and
-- BadGuy3's Engineers, an Engineer capturing a pyramid (SEAL drops by difficulty), the base's response teams and
-- counter-attacks on captured factories, then the pyramids and the base gone.
-- Player units are invulnerable here (rules.yaml) so the test checks logic, not combat.

RVTest.Setup = function()
	RVTest.Expect(Pyramid1 ~= nil and Pyramid2 ~= nil and Pyramid1.Type == "mayan", "both pyramids found")
	RVTest.Expect(Airport ~= nil and Airport.Type == "caairp", "airport found")
	RVTest.Expect(Barracks and WarFactory and ConYard and SovietRadar, "the base's tagged buildings found")
	RVTest.Expect(#RA2.Tagged("Rescue POWs") == 4 and #RA2.Tagged("POW GI Freed") == 10, "POWs and their guards found")
	RVTest.Expect(RA2Data.Strings["mission:all09a"] ~= nil, "objective text exported")
	if RVTest.Done then return end

	Trigger.OnPlayerLost(Allies, function() RVTest.Fail("player lost") end)
	Trigger.OnPlayerWon(Allies, function() RVTest.Pass("mission won") end)

	RVTest.WaitFor("SEALs landed and objectives given", 60, function() return Landed and PyramidObjective ~= nil end, function()
		RVTest.Expect(#Utils.Where(SEALs, function(s) return s.IsInWorld end) == 5, "five SEALs on the ground")
		RVTest.After(2, Prisoners)
	end)
end

Prisoners = function()
	Utils.Do(RA2.Tagged("Rescue POWs"), function(a) a.Kill() end)
	RVTest.WaitFor("POWs join", 10, function() return POWsRescued and #Utils.Where(RA2.Tagged("POW GI Freed"), function(a) return a.Owner == Allies end) == 10 end, function()
		Utils.Do(RA2.Tagged("Rescue Vehicles"), function(a) a.Kill() end)
		RVTest.WaitFor("Grizzlies freed", 10, function() return VehiclesFreed and #Utils.Where(RA2.Tagged("POW Vehicles Freed"), function(a) return a.Owner == Allies end) == 2 end, function()
			RVTest.Expect(POWCheckSent, "the Soviets come to check on the camp")
			if Difficulty ~= "easy" then RVTest.Expect((FlakPatrols or 0) >= 1, "Flak Track patrol on Normal/Hard") end
			RVTest.WaitFor("Nighthawk drops five Engineers", 90, function()
				return HeliEngineerTeam and #Utils.Where(HeliEngineerTeam, function(e) return e.IsInWorld end) == 5
			end, AirportStep)
		end)
	end)
end

AirportStep = function()
	Airport.Owner = Allies
	RVTest.WaitFor("BadGuy3 sends Engineers to the airport", 10, function() return (AirportTeams or 0) >= 1 end, function()
		RVTest.After(1, function()
			local engineers = BadGuy3.GetActorsByType("engineer")
			RVTest.Expect(#engineers == 2, "two BadGuy3 Engineers (" .. #engineers .. ")")
			Utils.Do(engineers, function(e) e.Kill() end)
			RVTest.WaitFor("another pair after losses", 10, function() return AirportTeams >= 2 end, PyramidStep)
		end)
	end)
end

PyramidStep = function()
	local engineer = HeliEngineerTeam[1]
	RVTest.Expect(engineer.CanCapture(Pyramid1), "an Engineer can capture a pyramid")
	if RVTest.Done then return end
	-- The player has scouted the ruins (orders on targets under the shroud do nothing).
	Actor.Create("camera.10c0", true, { Owner = Allies, Location = Pyramid1.Location })
	engineer.Capture(Pyramid1)
	RA2.Every(10, function()
		if not engineer.IsDead then
			RVTest.Log("engineer at " .. engineer.Location.X .. "," .. engineer.Location.Y)
			if engineer.IsIdle then engineer.Capture(Pyramid1) end
		end
	end, function() return RVTest.Done or Pyramid1.Owner == Allies end)
	RVTest.WaitFor("pyramid 1 captured", 300, function() return Pyramid1.Owner == Allies end, function()
		local drops = ({ easy = 1, normal = 1, hard = 0 })[Difficulty]
		RVTest.After(5, function()
			RVTest.Expect((SEALDrops or 0) == drops, "SEAL drop by difficulty (" .. tostring(SEALDrops) .. ")")
			RVTest.Expect(Allies.IsObjectiveCompleted(PyramidObjective) == false, "objective 1 still open with one pyramid left")
			-- The second pyramid: another of the Nighthawk's Engineers takes it.
			local second = Utils.Where(HeliEngineerTeam, function(e) return not e.IsDead and e ~= engineer end)[1]
			Actor.Create("camera.10c0", true, { Owner = Allies, Location = Pyramid2.Location })
			second.Capture(Pyramid2)
			RA2.Every(10, function() if not second.IsDead and second.IsIdle then second.Capture(Pyramid2) end end,
				function() return RVTest.Done or Pyramid2.Owner == Allies end)
			RVTest.WaitFor("objective 1 done", 300, function() return PyramidsGone end, function()
				RVTest.Expect(Allies.IsObjectiveCompleted(PyramidObjective), "objective 1 marked completed")
				BaseStep()
			end)
		end)
	end)
end

BaseStep = function()
	local target = RA2.Tagged("BG1 Attk Response 1")[1]
	local tank = Actor.Create("mtnk", true, { Owner = Allies, Location = CPos.New(target.Location.X, target.Location.Y - 6) })
	tank.Attack(target, true, true)
	RVTest.WaitFor("base response teams", 60, function() return ResponseDone end, function()
		RVTest.Log("response units: " .. #ResponseUnits)
		RVTest.Expect(not AIStarted, "no AI teams (the map's AI triggers are disabled)")
		ConYard.Owner = Allies
		RVTest.After(3, Finale)
	end)
end

InBounds = function(c)
	local u, v = math.floor((c.X - c.Y) / 2), c.X + c.Y
	return u >= 5 and u < 5 + 77 and v >= 26 and v < 26 + 166
end

-- The base must be reachable and attackable by real units: every building is inside the map and a Grizzly can
-- target it, and a tank group really destroys some of it before the script clears the rest.
Finale = function()
	local base = Utils.Where(BadGuy1.GetActors(), IsBaseBuilding)
	local tanks = { }
	for i = 1, 6 do
		tanks[i] = Actor.Create("mtnk", true, { Owner = Allies, Location = CPos.New(RA2.WP(29).X - 3 + i, RA2.WP(29).Y) })
	end
	Utils.Do(base, function(a)
		RVTest.Expect(InBounds(a.Location), a.Type .. " at " .. a.Location.X .. "," .. a.Location.Y .. " is inside the map")
		RVTest.Expect(tanks[1].CanTarget(a), "a Grizzly can target " .. a.Type)
	end)
	if RVTest.Done then return end
	local byPlayer = 0
	Utils.Do(base, function(a)
		Trigger.OnKilled(a, function(self, killer) if killer and killer.Owner == Allies then byPlayer = byPlayer + 1 end end)
	end)
	-- Each tank works through the buildings nearest to the group.
	local start = RA2.WP(29)
	-- The player has scouted the base (orders on targets under the shroud do nothing).
	Utils.Do(base, function(a) Actor.Create("camera.6c0", true, { Owner = Allies, Location = a.Location }) end)
	local sorted = Utils.Where(base, function(a) return true end)
	table.sort(sorted, function(a, b)
		return math.abs(a.Location.X - start.X) + math.abs(a.Location.Y - start.Y) < math.abs(b.Location.X - start.X) + math.abs(b.Location.Y - start.Y)
	end)
	Utils.Do(tanks, function(t)
		for i = 1, math.min(5, #sorted) do t.Attack(sorted[i], true, true) end
		t.Hunt()
	end)
	RVTest.WaitFor("the player's own tanks destroy base buildings", 420, function() return byPlayer >= 3 end, function()
		RVTest.Log("player destroyed " .. byPlayer .. " buildings; clearing the rest")
		RA2.Every(2, function()
			Utils.Do(Utils.Where(BadGuy1.GetActors(), IsBaseBuilding), function(a) a.Kill() end)
		end, function() return RVTest.Done end)
		RVTest.After(60, function() RVTest.Fail("no victory 60 s after the base was destroyed") end)
	end)
end
