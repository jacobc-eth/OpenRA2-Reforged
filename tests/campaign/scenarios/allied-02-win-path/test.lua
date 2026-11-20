-- Plays the Allied 02 trigger chain to victory: every objective must appear, complete and lead to a win.
-- Captures are simulated by changing owners and fights by killing actors; Tanya is made invulnerable (rules.yaml)
-- so the test checks the mission logic, not the combat.

RVTest.Setup = function()
	RVTest.Expect(Tanya ~= nil and Tanya.Type == "tany", "Tanya found via her tag")
	RVTest.After(1, function() RVTest.Expect(Tanya.Owner == Allies, "Tanya given to the player") end)
	RVTest.Expect(Chapel ~= nil and Chapel.Type == "cacolo01", "Chapel found via its tag")
	RVTest.Expect(ConYard ~= nil and ConYard.Type == "gacnst", "Academy Construction Yard found via its tag")
	RVTest.Expect(Airfield ~= nil and Airfield.Type == "gaairc", "airfield found via its tag")
	RVTest.Expect(RA2Data.Strings["mission:all02b"] ~= nil, "objective text exported from ra2.csf")
	RVTest.Expect(RA2Data.Speech["mis_a5_allsoldier2"] ~= nil, "mission speech exported from eva.ini")
	RVTest.Expect(RA2Data.CellTags["Tanya Can Swim Text"] ~= nil, "swim hint cell tag exported")
	RVTest.Expect(#Nod.GetActorsByType("naflak") == 2, "two flak cannons at the Academy")
	RVTest.Expect(#BritishHarriers == 4, "four Harriers fly to the airfield")
	if RVTest.Done then return end

	Trigger.OnPlayerLost(Allies, function() RVTest.Fail("player lost") end)
	Trigger.OnPlayerWon(Allies, function() RVTest.Pass("mission won") end)

	RVTest.WaitFor("Rocketeers join the player", 50, function()
		return Rocketeers ~= nil and #Allies.GetActorsByType("jumpjet") >= 8
	end, function()
		RVTest.WaitFor("chapel objective", 20, function() return ChapelObjective ~= nil end, function()
			-- Four Rocketeers lost after the counter is enabled: a second wave.
			for i = 1, 4 do Rocketeers[i].Kill() end
			RVTest.WaitFor("second Rocketeer wave", 10, function() return SecondRocketeers ~= nil end, Flak)
		end)
	end)
end

Flak = function()
	Utils.Do(Nod.GetActorsByType("naflak"), function(f) f.Kill() end)
	RVTest.WaitFor("Engineers dropped into the Academy", 40, function() return EngineersDropped and (RA2.Landed or 0) >= 6 end, function()
		Airfield.Owner = Allies
		RVTest.WaitFor("Harriers handed over", 5, function() return HarrierTeam ~= nil and #Allies.GetActorsByType("orca") >= 1 end, function()
			RVTest.WaitFor("second base revealed", 20, function() return BaseRevealed end, function() end)
			-- Wait for the French to borrow Engineers and capture the Academy for the player.
			RVTest.WaitFor("Engineers lent to the French", 100, function() return FrenchEngineers ~= nil end, function()
				RVTest.Expect(#FrenchEngineers == 2, "two Engineers lent")
				RVTest.WaitFor("French capture the Chapel", 120, function() return ChapelTaken end, Chapel2)
			end)
		end)
	end)
end

Chapel2 = function()
	RVTest.Expect(Chapel.Owner == Allies, "the Chapel is handed to the player")
	RVTest.Expect(Allies.IsObjectiveCompleted(ChapelObjective), "chapel objective completed")
	RVTest.WaitFor("destroy objective", 10, function() return ForcesObjective ~= nil end, function()
		Trigger.AfterDelay(DateTime.Seconds(1), function() end)
		RA2.Tagged("Russian Harv Hit")[1].Kill()
		RVTest.WaitFor("Soviet AI started", 5, function() return SovietAI end, function()
			RVTest.WaitFor("Soviet base expanded", 200, function() return (SovietNodesBuilt or 0) >= 3 end, function()
				RVTest.WaitFor("Soviet AI team built", 200, function() return (SovietTeamsBuilt or 0) >= 1 end, function()
					Utils.Do(Soviets.GetActorsByType("naflak"), function(f) f.Kill() end)
					RVTest.WaitFor("end paratroopers landed", 60, function() return (EndParatroopers or 0) >= 20 end, Cleanup)
				end)
			end)
		end)
	end)
end

Cleanup = function()
	RVTest.Log("remaining forces " .. #RemainingForces())
	local sweep
	sweep = function()
		if RVTest.Done or Won then return end
		Utils.Do(RemainingForces(), function(a) if not a.IsDead then a.Kill() end end)
		Trigger.AfterDelay(DateTime.Seconds(1), sweep)
	end
	sweep()
	RVTest.WaitFor("victory", 60, function() return Won end, function()
		RVTest.Expect(not Allies.IsObjectiveFailed(TanyaObjective), "Tanya objective not failed")
	end)
end
