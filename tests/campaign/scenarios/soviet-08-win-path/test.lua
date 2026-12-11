-- Plays the Soviet 08 trigger chain to victory, fast-forwarding the mission clock (ClockSkip) between timed
-- triggers: objective and reveals, garrisons, patrols, the paratrooper drops of this difficulty, the scouts, both AI
-- houses starting and building teams, the Desolator squads, the northern base rebuilding a node, the monument
-- crates and hint, Vladimir's taunt, the beacon line, and finally an Engineer capturing the White House (a real
-- capture order: the building must be capturable) for the win. The Engineer can't be shot here (rules.yaml).

SkipTo = function(t)
	ClockSkip = math.max(ClockSkip or 0, t - math.floor(DateTime.GameTime / DateTime.Seconds(1)))
end

RVTest.Setup = function()
	RVTest.Expect(WhiteHouse ~= nil and WhiteHouse.Type == "cawash01", "White House found")
	RVTest.Expect(PsychicBeacon ~= nil and PsychicBeacon.Type == "napsyb", "Psychic Beacon found")
	RVTest.Expect(RA2Data.Strings["mission:sov08a"] ~= nil, "objective text exported")
	RVTest.Expect(RA2Data.Speech["mis_s8_sofiamonhint"] ~= nil, "Sofia's lines exported")
	RVTest.Expect(#USSR.GetActorsByType("deso") == 4 and #USSR.GetActorsByType("apoc") == 2, "starting army")
	if RVTest.Done then return end

	Trigger.OnPlayerLost(USSR, function() RVTest.Fail("player lost") end)
	Trigger.OnPlayerWon(USSR, function()
		if WhiteHouseTaken ~= "captured" then return RVTest.Fail("won without capturing the White House: " .. tostring(WhiteHouseTaken)) end
		RVTest.Pass("White House captured, mission won (" .. TeamsBuilt .. " AI teams built, " .. tostring(Rebuilt) .. " nodes rebuilt)")
	end)

	-- The player's base, so the AI conditions and the monument hint have something to look at.
	local mcv = USSR.GetActorsByType("smcv")[1]
	local base = mcv.Location
	mcv.Destroy()
	Actor.Create("nacnst", true, { Owner = USSR, Location = base })
	Actor.Create("napowr", true, { Owner = USSR, Location = base + CVec.New(4, -4) })
	Actor.Create("nahand", true, { Owner = USSR, Location = base + CVec.New(-4, -4) })
	Actor.Create("naweap", true, { Owner = USSR, Location = base + CVec.New(5, 2) })

	RVTest.After(4, function()
		RVTest.Expect(Fired["StartPatrols"] and Fired["GarrisonTroops"], "patrols and garrisons sent")
		RVTest.Expect(GarrisonOrders == 3, "three garrison buildings found (" .. tostring(GarrisonOrders) .. ")")
		-- [Monument Speech]
		Actor.Create("narefn", true, { Owner = USSR, Location = base + CVec.New(-5, 3) })
		RVTest.After(10, function()
			local garrisoned = #Utils.Where(Map.ActorsInWorld, function(a) return a.HasProperty("GarrisonerCount") and a.GarrisonerCount > 0 end)
			RVTest.Expect(garrisoned >= 3, "three buildings garrisoned by Vladimir's Conscripts (" .. garrisoned .. ")")
			local inside = 0
			Utils.Do(Map.ActorsInWorld, function(a) if a.HasProperty("GarrisonerCount") then inside = inside + a.GarrisonerCount end end)
			RVTest.Log("Conscripts in garrisons: " .. inside .. " of 24")
			RVTest.Expect(MonumentHint, "monument hint after the refinery")
			CheckMonuments()
		end)
	end)
end

CheckMonuments = function()
	Utils.Do({ "SmithCastleDestroy", "SmithDestroyed", "WashDestroyed", "MonLincolnDestroyed", "MonJeffersonDestroyed" }, function(t)
		Utils.Do(RA2.Tagged(t), function(b) b.Kill() end)
	end)
	PsychicBeacon.Kill()
	RVTest.After(3, function()
		RVTest.Expect(CratesDropped == 8, "eight monument crates (" .. tostring(CratesDropped) .. ")")
		RVTest.Expect(BeaconDestroyed, "beacon line")
		-- [VladTaunt]
		local line = RA2Data.CellTags["VladTaunt"][1]
		-- (An Engineer: invulnerable here, so the Tesla Coils next to the line cannot kill it before the poll.)
		Actor.Create("engineer", true, { Owner = USSR, Location = CPos.New(line.X, line.Y - 1) })
		RVTest.WaitFor("Vladimir's taunt", 5, function() return VladTaunted end, Timeline)
	end)
end

Timeline = function()
	SkipTo(59)
	RVTest.After(5, function()
		RVTest.Expect((Fired["Drop Paratroopers 60"] == true) == (Difficulty ~= "easy"), "first drop on Normal/Hard only")
		SkipTo(209)
		RVTest.After(5, function()
			RVTest.Expect(Fired["Drop Paratroopers 120"] and Fired["Drop Paratroopers 210"] and Fired["Send Scouts"], "drops and scouts")
			RVTest.Expect((Fired["EliteApocGuard"] == true) == (Difficulty == "hard"), "Apocalypse guard on Hard only")
			if Difficulty == "hard" then
				RVTest.Expect(EliteApocs ~= nil and #EliteApocs == 2 and EliteApocs[1].Level == 3, "two elite Apocalypse tanks (VeteranLevel=3)")
			end
			SkipTo(299)
			RVTest.WaitFor("both AI houses started", 10, function() return Fired["Vlad1 Production"] and Fired["Vlad2 Production"] end, function()
				-- A base node destroyed is rebuilt.
				Map.NamedActor("Structure1029841").Kill()
				SkipTo(799)
				RVTest.WaitFor("Desolator squads ordered", 10, function() return Fired["DesolatorSquad"] and Fired["SendTanks-Deso"] end, function()
					RVTest.WaitFor("AI teams built", 300, function() return TeamsBuilt >= 3 and (Rebuilt or 0) >= 1 end, Capture)
				end)
			end)
		end)
	end)
end

Capture = function()
	local names = { }
	for n, c in pairs(BuiltByName or { }) do names[#names + 1] = n .. "=" .. c end
	RVTest.Log("teams built: " .. table.concat(names, " "))
	local e = Actor.Create("engineer", true, { Owner = USSR, Location = WhiteHouse.Location + CVec.New(2, 6) })
	RVTest.Expect(e.CanCapture(WhiteHouse), "an Engineer can capture the White House")
	e.Capture(WhiteHouse)
	RVTest.WaitFor("White House captured", 60, function() return WhiteHouse.Owner == USSR end, function()
		RVTest.WaitFor("victory", 20, function() return false end, function() end)
	end)
end
