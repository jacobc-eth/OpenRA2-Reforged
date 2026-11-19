-- Plays the Soviet 01 trigger chain to victory: intro paradrop, MCV deployment, the reinforcement
-- triggers (cell tags, airport capture, secret transport, attacking the Pentagon) and the win.

RVTest.Setup = function()
	RVTest.Expect(MCV ~= nil, "MCV found")
	RVTest.Expect(#Pentagon == 4, "four Pentagon wings")
	RVTest.Expect(Airport ~= nil, "airport found")
	RVTest.Expect(RA2Data.Strings["mission:sov01a"] ~= nil, "objective text exported from ra2.csf")
	RVTest.Expect(RA2Data.Speech["mis_s1_sofiacrushpentagon"] ~= nil, "Sofia's lines exported from eva.ini")
	if RVTest.Done then return end

	Trigger.OnPlayerLost(USSR, function() RVTest.Fail("player lost") end)
	Trigger.OnPlayerWon(USSR, function() RVTest.Pass("mission won") end)

	RVTest.After(5, function()
		RVTest.Expect(#Map.ActorsInCircle(RA2.WPos(75), WDist.FromCells(2), function(a) return string.sub(a.Type, 1, 5) == "lobrd" end) == 0,
			"bridge at the hut is broken at start")
	end)

	RVTest.WaitFor("21 paratroopers landed", 30, function() return (RA2.Landed or 0) >= 21 end, function()
		RVTest.WaitFor("MCV deployed", 60, function() return #USSR.GetActorsByType("nacnst") > 0 end, TestReinforcements)
	end)
end

TestReinforcements = function()
	local before = RA2.Landed
	RVTest.EnterCellTag("Tech Building 1", USSR, "e2")
	RVTest.WaitFor("airport hint paratroopers", 30, function() return RA2.Landed >= before + 6 end, function()
		local before2 = RA2.Landed
		-- RV's engineers capture through an order Lua can't issue; hand the airport over directly.
		Airport.Owner = USSR
		RVTest.WaitFor("airport captured", 30, function() return Airport.Owner == USSR end, function()
			RVTest.WaitFor("airport paratroopers", 30, function() return RA2.Landed >= before2 + 6 end, TestSecretTransport)
		end)
	end)
end

TestSecretTransport = function()
	local tanks = #USSR.GetActorsByType("htnk")
	RVTest.EnterCellTag("Secret Transport", USSR, "e2")
	RVTest.WaitFor("defecting Rhinos", 40, function() return #USSR.GetActorsByType("htnk") >= tanks + 4 end, function()
		local tanks2 = #USSR.GetActorsByType("htnk")
		local wing = Pentagon[1]
		local shooter = Actor.Create("e2", true, { Owner = USSR, Location = RA2.WP(47) })
		shooter.Attack(wing, true, true)
		RVTest.WaitFor("final wave after attacking the Pentagon", 30, function() return FinalWave end, function()
			RVTest.WaitFor("final Rhino squads", 40, function() return #USSR.GetActorsByType("htnk") >= tanks2 + 8 end, function()
				Utils.Do(Pentagon, function(w) if not w.IsDead then w.Kill() end end)
				RVTest.WaitFor("victory", 20, function() return PentagonDestroyed end, function() end)
			end)
		end)
	end)
end
