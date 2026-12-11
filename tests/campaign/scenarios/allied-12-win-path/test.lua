-- Plays the Allied 12 trigger chain to victory: the SEAL drop, the reactor (objective 1), the chronoshifted
-- MCV and IFVs, objective 2 with the Construction Yard, the freed prisoners, the Soviet AI, the Grizzly and
-- Prism waves, the hints, then the Black Guard falls, the Soviets surrender and Tanya takes the Kremlin.
-- Player units are invulnerable here (rules.yaml) so the test checks logic, not combat, but the objectives are
-- taken by real player orders: a SEAL destroys the reactor, the MCV drives off and deploys, and the chrono
-- reinforcements attack the Black Guard tanks and defences next to the Kremlin.

Schedule.GrizzlyWave = 40
Schedule.PrismWave = 60
TeamInterval = { easy = 20, normal = 20, hard = 20 }

RVTest.Setup = function()
	RVTest.Expect(Kremlin ~= nil and Kremlin.Type == "carus03", "Kremlin found")
	RVTest.Expect(#Mammoths == 4, "four Black Guard Apocalypse tanks tagged (got " .. #Mammoths .. ")")
	RVTest.Expect(#CoilGuard.GetActorsByType("napowr") == 1, "the coil compound's reactor")
	RVTest.Expect(CoilGuard.PowerState == "Normal", "the compound's coils are powered by its one reactor")
	RVTest.Expect(#RA2.Tagged("Prisoners 1b") == 8, "eight prisoners")
	RVTest.Expect(RA2Data.Strings["mission:all12a"] ~= nil, "objective text exported from ra2.csf")
	RVTest.Expect(RA2Data.Speech["mis_a12_evacountdown"] ~= nil, "countdown speech exported")
	if RVTest.Done then return end

	Trigger.OnPlayerLost(Allies, function() RVTest.Fail("player lost") end)
	Trigger.OnPlayerWon(Allies, function()
		RVTest.Expect(TanyaInKremlin, "Tanya went into the Kremlin")
		RVTest.Expect(not WonByFailsafe, "won through Tanya, not the failsafe")
		RVTest.Expect((AITeamsSent or 0) >= 1, "the Soviet AI sent a team")
		RVTest.Pass("mission won; chrono arrivals: " .. table.concat(ChronoArrivals, ","))
	end)

	RVTest.WaitFor("three SEALs on the ground", 90, function() return #Allies.GetActorsByType("ghost") == 3 end, function()
		local seal = Allies.GetActorsByType("ghost")[1]
		RVTest.Expect(seal.Level == seal.MaxLevel, "SEALs are elite (level " .. seal.Level .. ")")
		RVTest.WaitFor("objective 1", 30, function() return ReactorObjective ~= nil end, TestReactor)
	end)
end

TestReactor = function()
	local reactor = CoilGuard.GetActorsByType("napowr")[1]
	Utils.Do(Allies.GetActorsByType("ghost"), function(s) s.Attack(reactor, true, true) end)
	RVTest.WaitFor("a SEAL destroys the reactor (objective 1)", 120, function() return reactor.IsDead and Allies.IsObjectiveCompleted(ReactorObjective) end, function()
		RVTest.Expect(CoilGuard.PowerState ~= "Normal", "coils without power")
	end)
	RVTest.WaitFor("chronoshifted MCV", 180, function() return MCV ~= nil end, function()
		RVTest.Expect(math.abs(MCV.Location.X - RA2.WP(10).X) + math.abs(MCV.Location.Y - RA2.WP(10).Y) <= 2, "MCV at waypoint K")
		RVTest.WaitFor("eight IFVs", 10, function() return ChronoUnits["IFVs"] ~= nil end, function()
			RVTest.Expect(#ChronoUnits["IFVs"] == 8, "eight IFVs")
		end)
		-- The player sets up on the open road south-west of the compound (zz-a12-deploy probe: the MCV can't unpack
		-- at waypoint K itself, it is too cramped).
		RVTest.After(2, function()
			MCV.Move(CPos.New(56, 20))
			MCV.Deploy()
		end)
		RVTest.WaitFor("the MCV deploys into a Construction Yard", 90, function() return #Allies.GetActorsByType("gacnst") > 0 end, function() end)
		RVTest.WaitFor("objective 2 announced", 120, function() return ObjectiveTwoAnnounced end, function() end)
		RVTest.WaitFor("Soviet AI started", 5, function() return SovietAIStarted end, function()
			RVTest.WaitFor("Soviet AI team attacks", 700, function() return (AITeamsSent or 0) >= 1 end, function()
				RVTest.Log("Soviet units produced: " .. SovietProduced .. ", team " .. AITeamNames[1])
			end)
		end)
		RVTest.After(5, TestPrisoners)
		RVTest.After(8, TestHints)
		RVTest.WaitFor("Grizzly wave", 120, function() return ChronoUnits["Grizzlies"] ~= nil end, function()
			RVTest.WaitFor("Prism wave", 60, function() return ChronoUnits["Prisms"] ~= nil end, function()
				RVTest.Expect(#Allies.GetActorsByType("sref") == 4, "four Prism Tanks")
				RVTest.WaitFor("AI team before the finale", 700, function() return (AITeamsSent or 0) >= 1 end, TestFinale)
			end)
		end)
	end)
end

TestPrisoners = function()
	RA2.Tagged("Prisoners 1a")[1].Kill()
	RVTest.WaitFor("prisoners freed", 10, function() return PrisonersFreed end, function()
		local mine = Utils.Where(RA2.Tagged("Prisoners 1b"), function(a) return a.Owner == Allies end)
		RVTest.Expect(#mine == 8, "eight prisoners join (got " .. #mine .. ")")
	end)
end

TestHints = function()
	Actor.Create("cleg", true, { Owner = Allies, Location = RA2.WP(13) })
	RVTest.WaitFor("Chrono Legionnaire hint", 10, function() return ChronoLegionHinted end, function() end)
	Actor.Create("gaweat", true, { Owner = Allies, Location = CPos.New(62, 30) })
	RVTest.WaitFor("Weather Control radar clip", 10, function() return WeatherMoviePlayed end, function() end)
end

-- The chrono reinforcements go for the Black Guard: every idle unit attack-moves to the closest of its tanks
-- and defences and attacks it once close (invulnerable here, so this proves the targets can be reached and hit).
TestFinale = function()
	local army = Utils.Concat(Utils.Concat(ChronoUnits["IFVs"], ChronoUnits["Grizzlies"]), ChronoUnits["Prisms"])
	local targets = function()
		return Utils.Where(Utils.Concat(Mammoths, BlackGuard.GetActorsByTypes(BlackGuardDefenses)), function(a) return not a.IsDead end)
	end
	RVTest.Log(#targets() .. " Black Guard targets")
	local order
	order = function()
		if KremlinSecured or RVTest.Done then return end
		local left = targets()
		Utils.Do(RA2.Alive(army), function(u)
			if not u.IsIdle or #left == 0 then return end
			-- Units can only be ordered to attack what the player sees: close in with attack-move first.
			Advance(u, Nearest(left, u.Location), 8)
		end)
		Trigger.AfterDelay(DateTime.Seconds(3), order)
	end
	order()
	local report
	report = function()
		if KremlinSecured or RVTest.Done then return end
		local pos = ""
		Utils.Do(RA2.Alive(army), function(u) pos = pos .. u.Type .. "@" .. u.Location.X .. "," .. u.Location.Y .. (u.IsIdle and "i " or " ") end)
		local hp = ""
		Utils.Do(Utils.Concat(Mammoths, BlackGuard.GetActorsByTypes(BlackGuardDefenses)), function(t) hp = hp .. t.Type .. ":" .. (t.IsDead and "dead" or t.Health) .. " " end)
		RVTest.Log("assault (" .. (Breaches or 0) .. " wall shots): " .. pos .. "| " .. hp)
		Trigger.AfterDelay(DateTime.Seconds(60), report)
	end
	report()
	RVTest.WaitFor("the Black Guard falls to the player's tanks; the Soviets surrender", 600, function() return KremlinSecured end, function()
		RVTest.Expect(not Kremlin.IsDead, "the Kremlin survived the assault")
		RVTest.WaitFor("Tanya arrives by Chronosphere", 120, function() return Tanya ~= nil end, function()
			RVTest.WaitFor("Tanya reaches the Kremlin", 60, function() return TanyaInKremlin end, function() end)
		end)
		RVTest.After(150, function() RVTest.Fail("no victory after the surrender") end)
	end)
end

-- The Soviet base and the Kremlin are walled in (Soviet walls, Kremlin walls, sandbags, fences): a unit that
-- can't find a way to its target blasts the wall segment next to it that lies closest to the target, as a player
-- would (force-fire).
clamp4 = function(v) return math.max(-4, math.min(4, v)) end
WallTypes = { nawall = true, cakrmw = true, gasand = true, cafncp = true, cafncb = true, gawall = true }
LastCell = { }
Advance = function(u, target, range)
	local key = tostring(u)
	local d = math.abs(target.Location.X - u.Location.X) + math.abs(target.Location.Y - u.Location.Y)
	if d <= range then
		u.Attack(target, true, true)
	else
		local last = LastCell[key]
		if last and last.X == u.Location.X and last.Y == u.Location.Y then
			local walls = RA2.ActorsNear(u.Location, 5, function(a) return WallTypes[a.Type] end)
			local best, bestD
			Utils.Do(walls, function(w)
				local wd = math.abs(target.Location.X - w.Location.X) + math.abs(target.Location.Y - w.Location.Y)
				if wd < d and (not best or wd < bestD) then best, bestD = w, wd end
			end)
			if best then
				Breaches = (Breaches or 0) + 1
				u.Attack(best, true, true)
			else
				-- No way to the target itself: advance a few cells towards it (with some spread) until a wall is close.
				local clamp = function(v) return math.max(-8, math.min(8, v)) end
				local dx = clamp(target.Location.X - u.Location.X) + Utils.RandomInteger(-3, 4)
				local dy = clamp(target.Location.Y - u.Location.Y) + Utils.RandomInteger(-3, 4)
				u.AttackMove(CPos.New(u.Location.X + dx, u.Location.Y + dy), 2)
			end
		else
			-- Head for a cell on this side of the target (a cell inside a building or a crowd can't be pathed to).
			local clamp = function(v) return math.max(-4, math.min(4, v)) end
			u.AttackMove(CPos.New(target.Location.X + clamp(u.Location.X - target.Location.X), target.Location.Y + clamp(u.Location.Y - target.Location.Y)), 2)
		end
	end
	LastCell[key] = u.Location
end
