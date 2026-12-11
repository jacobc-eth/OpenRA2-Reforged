-- Plays the Allied 11 trigger chain to victory: the Squid grabs the cruise ship and the Dolphin hint follows,
-- control comes online with the Soviet patrols, the first landings and paratroopers arrive, the player's Battle
-- Lab, War Factory and oil derrick bring their Soviet answers, the Soviets repair a destroyed bridge, then the
-- Chronosphere wakes Cuba up (silos armed, objective 2, Romanov, AI production, a nuke), and destroying the three
-- silos wins. The player's yard and Chronosphere are invulnerable here (rules.yaml): logic, not combat.

Schedule.SquidAttack = 3
Schedule.ControlOnline = 20
Schedule.ObjectiveReminders = 10
Schedule.ObjectiveInterval = 30
Schedule.Invader1 = 25
Schedule.Invader2 = 25
Schedule.Para1 = 30
Schedule.Para23 = 40
Schedule.Invader3Delay = 3
Schedule.RecurInvader1 = 60
Schedule.RecurInvader2a = 70
Schedule.RecurInvader2b = 80
Schedule.SeaAttack = 90
Schedule.Para4 = 50
Schedule.Para5 = 55
Schedule.ChronoHint = 20
Schedule.CubaTeams = 30
Schedule.FirstNuke = 40
Schedule.NukeInterval = 600
Schedule.Cuba = { easy = 3000, normal = 3000, hard = 3000 }
TeamDelay = { easy = 10, normal = 10, hard = 10 }

RVTest.Setup = function()
	-- Keep the camera on a quiet corner: software rendering of the battles slows the run down a lot.
	RA2.Every(3, function() Camera.Position = RA2.WPos(86) end)
	RVTest.Expect(#NukeSilos == 3, "three nuke silos tagged")
	RVTest.Expect(CruiseShip ~= nil and CruiseShip.Type == "cruise", "cruise ship found")
	RVTest.Expect(Squid ~= nil and Squid.Type == "sqd", "the Giant Squid found")
	RVTest.Expect(#Bridges == 2 and Bridges[1].Hut ~= nil and Bridges[2].Hut ~= nil, "both bridges and their huts found")
	RVTest.Expect(RA2Data.Strings["mission:all11d"] ~= nil, "objective text exported from ra2.csf")
	if RVTest.Done then return end

	Trigger.OnPlayerLost(Allies, function() RVTest.Fail("player lost") end)
	Trigger.OnPlayerWon(Allies, function()
		RVTest.Expect(Allies.IsObjectiveCompleted(ChronoObjective), "Chronosphere objective completed")
		RVTest.Pass("mission won")
	end)

	-- The Squid's grab, or a hit standing in for it.
	RVTest.After(15, function()
		if not SquidExplained and CruiseShip and not CruiseShip.IsDead then CruiseShip.Health = CruiseShip.Health - 100 end
	end)
	RVTest.WaitFor("Squid radar clip", 30, function() return SquidExplained end, function()
		RVTest.WaitFor("Dolphin hint", 30, function() return DolphinsExplained end, function() end)
	end)
	RVTest.WaitFor("battle control online", 40, function() return ControlOnline end, function()
		RVTest.Expect(#InitialPatrols[1] == 3 and #InitialPatrols[2] == 4, "the squid and sub patrols set out")
	end)
	RVTest.WaitFor("first landing ashore", 200, function() return (LandingsLanded or 0) >= 1 end, function() end)
	RVTest.WaitFor("paratroopers", 60, function() return Paradrops >= 1 end, function() end)

	RVTest.After(35, function()
		local cell = RA2.WP(98)
		if Difficulty ~= "easy" then
			Actor.Create("gatech", true, { Owner = Allies, Location = CPos.New(cell.X - 8, cell.Y - 6) })
			Actor.Create("gaweap", true, { Owner = Allies, Location = CPos.New(cell.X + 8, cell.Y - 8) })
			local derrick = Player.GetPlayer("Other2").GetActorsByType("caoild")[1]
			derrick.Owner = Allies
			RVTest.WaitFor("Invader 3 after the Battle Lab", 30, function() return Invader3Sent end, function() end)
			RVTest.WaitFor("Seaborn attack after the War Factory", 30, function() return SeabornAttack ~= nil end, function() end)
			RVTest.WaitFor("Anti-Oil teams after the derrick", 30, function() return AntiOilSent end, function() end)
		end
		TestBridge()
	end)
end

TestBridge = function()
	local bridge = Bridges[1]
	local section = Utils.Where(bridge.Sections(), function(a) return a.Location.X == bridge.Cell.X and a.Location.Y == bridge.Cell.Y end)[1] or bridge.Sections()[1]
	RVTest.Expect(section ~= nil, "a mainland bridge section")
	if RVTest.Done then return end
	section.Kill()
	RVTest.WaitFor("Soviet bridge Engineers sent", 20, function() return (BridgeEngineersSent or 0) >= 1 end, function()
		RVTest.WaitFor("bridge repaired by the Soviets", 240, function() return (BridgeRepairs or 0) >= 1 end, function()
			RVTest.After(1, function()
				RVTest.Expect(#bridge.Dead() == 0, "no destroyed section left")
				TestCuba()
			end)
		end)
	end)
end

TestCuba = function()
	local cell = RA2.WP(98)
	Actor.Create("gacsph", true, { Owner = Allies, Location = CPos.New(cell.X - 6, cell.Y + 6) })
	RVTest.WaitFor("Chronosphere objective", 10, function() return ChronosphereUp end, function()
		RVTest.Expect(CubaUp, "Cuba wakes up")
		RVTest.After(2, function()
			RVTest.Expect(Utils.All(NukeSilos, function(s) return s.Owner == Soviets end), "the silos are BadGuy2's")
			RVTest.Expect(#Player.GetPlayer("BadGuy3").GetActors() <= 1, "the reactor island went over to BadGuy2")
		end)
		RVTest.WaitFor("Romanov's radar clip", 20, function() return RomanovMovie end, function() end)
		RVTest.WaitFor("Soviet production", 20, function() return SovietProduction end, function() end)
		RVTest.WaitFor("a nuke launch", 90, function() return (NukeLaunches or 0) >= 1 end, function()
			RVTest.WaitFor("an AI team", 300, function() return AITeamsSent >= 1 end, AttackSilos)
		end)
	end)
end

-- The silos are inside the playable area and real player units can destroy them: Prism Tanks moved in next to
-- each silo are ordered to attack it; once all three are hit, the rest of the job is scripted.
AttackSilos = function()
	local hits = { }
	Utils.Do(NukeSilos, function(s)
		if s.IsDead then return end
		local c = s.Location
		hits[#hits + 1] = { Silo = s, Health = s.Health }
		local tanks = Reinforcements.Reinforce(Allies, { "sref", "sref", "sref" }, { CPos.New(c.X - 4, c.Y + 4) }, 5)
		Utils.Do(tanks, function(t) t.Attack(s, true, true) end)
	end)
	RVTest.WaitFor("player Prism Tanks hit every silo", 90, function()
		return Utils.All(hits, function(h) return h.Silo.IsDead or h.Silo.Health < h.Health end)
	end, function()
		Utils.Do(NukeSilos, function(s) if not s.IsDead then s.Kill() end end)
		RVTest.After(60, function() RVTest.Fail("no victory 60 s after the silos fell") end)
	end)
end
