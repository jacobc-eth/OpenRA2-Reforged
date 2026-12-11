-- Plays the Soviet 12 trigger chain to victory (timers shortened): sighting the Allied fleet wakes BadGuy1
-- (and BadGuy2, BadGuy3 after it), the chronoshifted raids on the Soviet base run their course by difficulty,
-- landing on the Allied island completes the first objective, finding the captured Kirovs hands them over and
-- sets the Chronosphere objective, mining a gold field brings chronoshifted attack groups (again once they are
-- wiped out), real Apocalypse tanks ordered to attack the Chronosphere damage it, and destroying it wins.
Schedule.IslandGold = 10
Schedule.IslandFront = 15
Schedule.Seals = 15
Schedule.Carriers = 10
Schedule.TankAttack = 10
Schedule.GoldChrono = 5

RVTest.Setup = function()
	RVTest.Expect(Chronosphere ~= nil and Chronosphere.Type == "gacsph", "Chronosphere found")
	RVTest.Expect(#CapturedKirovs == 3, "three captured Kirovs")
	RVTest.Expect(RA2Data.Strings["mission:sov12c"] ~= nil, "objective text exported from ra2.csf")
	RVTest.Expect(RA2Data.Speech["mis_s12_sofia1"] ~= nil, "Sofia's lines exported from eva.ini")
	if RVTest.Done then return end

	Trigger.OnPlayerLost(USSR, function() RVTest.Fail("player lost") end)
	Trigger.OnPlayerWon(USSR, function()
		if not ChronosphereDestroyed then return RVTest.Fail("won before the Chronosphere fell") end
		RVTest.Pass("mission won (chrono teams " .. tostring(ChronoTeams) .. ", gold field attacks " .. GoldAttacks .. ", AI teams " .. tostring(AITeamsBuilt or 0) .. ")")
	end)

	RVTest.After(5, function()
		-- A Soviet Kirov sights the Allied fleet [First Contact].
		local ship = RA2.Tagged("First Contact")[1]
		Scout = Actor.Create("zep", true, { Owner = USSR, Location = ship.Location })
		RVTest.WaitFor("first contact wakes BadGuy1", 15, function() return FirstContactMade and BG1Started end, function()
			local expected = Difficulty == "easy" and 1 or 4
			RVTest.WaitFor(expected .. " chronoshifted raids", 120, function() return (ChronoTeams or 0) >= expected end, function()
				-- BadGuy2 starts 30 s after BadGuy1 (on Easy the single raid comes before that).
				RVTest.WaitFor("BadGuy2 started", 40, function() return (StartedAI or 0) >= 2 end, LandOnIsland)
			end)
		end)
	end)
end

LandOnIsland = function()
	RVTest.EnterCellTag("Text Trigger 2", USSR)
	RVTest.WaitFor("first objective complete", 10, function() return USSR.IsObjectiveCompleted(InvadeObjective) end, function()
		RVTest.Expect(KirovObjective ~= nil, "Kirov objective added")
		Actor.Create("zep", true, { Owner = USSR, Location = CapturedKirovs[1].Location + CVec.New(2, 2) })
		RVTest.WaitFor("Kirovs reclaimed", 15, function() return KirovsGained end, function()
			RVTest.Expect(#Utils.Where(CapturedKirovs, function(k) return k.Owner == USSR end) == 3, "three Kirovs handed over")
			RVTest.Expect(ChronosphereObjective ~= nil, "Chronosphere objective added")
			RVTest.EnterCellTag("Player at BG2 Gold", USSR)
			RVTest.WaitFor("chronoshifted attack group at the gold field", 20, function() return GoldAttacks >= 1 end, function()
				Utils.Do(ChronoAttackers, function(a) if not a.IsDead then a.Kill() end end)
				RVTest.WaitFor("another group once it is wiped out", 30, function() return GoldAttacks >= 2 end, function()
					AttackChronosphere()
				end)
			end)
		end)
	end)
end

-- The Chronosphere is inside the map, and a player's tanks can target and damage it with an ordinary attack
-- order (the tanks are invulnerable here: the base defences are the balance test's business).
AttackChronosphere = function()
	local c = Chronosphere.Location
	Actor.Create("camera.10c0", true, { Owner = USSR, Location = c })
	local tanks = { }
	for i = 1, 4 do
		tanks[i] = Actor.Create("apoc", true, { Owner = USSR, Location = RA2.WP(33) + CVec.New(i % 2, math.floor(i / 2)) })
	end
	RVTest.After(1, function()
		RVTest.Expect(tanks[1].CanTarget(Chronosphere), "an Apocalypse can target the Chronosphere")
		if RVTest.Done then return end
		Utils.Do(tanks, function(t) t.Attack(Chronosphere) end)
		local start = Chronosphere.Health
		RVTest.WaitFor("the tanks damage the Chronosphere", 240, function() return Chronosphere.IsDead or Chronosphere.Health < start * 0.9 end, function()
			RVTest.Log("Chronosphere at " .. (Chronosphere.IsDead and 0 or math.floor(Chronosphere.Health * 100 / Chronosphere.MaxHealth)) .. "%")
			if not Chronosphere.IsDead then Chronosphere.Kill() end
			RVTest.WaitFor("victory", 60, function() return false end, function() end)
		end)
	end)
end
