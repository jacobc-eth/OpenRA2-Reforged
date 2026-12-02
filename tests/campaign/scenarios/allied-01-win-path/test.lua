-- Plays the Allied 01 trigger chain to victory: every objective must appear, complete and lead to a win.
-- Units are placed on the original cell tags instead of being walked there; Tanya is made invulnerable
-- (rules.yaml) so the test checks the mission logic, not the fight.

RVTest.Setup = function()
	RVTest.Expect(Tanya ~= nil and Tanya.Type == "tany", "Tanya found via her original tag")
	RVTest.Expect(Statue ~= nil and Statue.Type == "canewy04", "Statue of Liberty found via its tag")
	RVTest.Expect(#Dreadnoughts == 4, "four Dreadnoughts")
	RVTest.Expect(RA2Data.Strings["mission:all01a"] ~= nil, "objective text exported from ra2.csf")
	RVTest.Expect(RA2Data.Speech["mis_a1_evareachfort"] ~= nil, "mission speech exported from eva.ini")
	RVTest.Expect(RA2Data.CellTags["Change House 2a"] ~= nil, "Fort Bradley cell tag exported")
	if RVTest.Done then return end

	Trigger.OnPlayerLost(Allies, function() RVTest.Fail("player lost") end)
	Trigger.OnPlayerWon(Allies, function() RVTest.Pass("mission won") end)

	RVTest.WaitFor("Dreadnought objective", 60, function() return DreadnoughtObjective ~= nil end, function()
		RVTest.WaitFor("transports landed 10 conscripts", 30, function() return (LandedConscripts or 0) >= 10 end, function() end)
		Utils.Do(Dreadnoughts, function(d) if not d.IsDead then d.Kill() end end)
		RVTest.WaitFor("Dreadnought objective completed", 5, function() return Allies.IsObjectiveCompleted(DreadnoughtObjective) end, LibertyIsland)
	end)
end

LibertyIsland = function()
	local gis = #IslandGIs.GetActors()
	RVTest.EnterCellTag("Initial Paratroopers 1", Allies)
	RVTest.WaitFor("island GIs join the player", 3, function() return #IslandGIs.GetActors() == 0 and gis > 0 end, function()
		RVTest.WaitFor("V3 attacks the statue", 15, function() return LibertyV3 ~= nil end, function()
			RVTest.WaitFor("paratroopers landed", 40, function() return (RA2.Landed or 0) > 0 end, function() end)
			-- The map's armour makes one V3 hit destroy the statue ([V3WH] 50000% vs special_1).
			local hp = Statue.Health .. "/" .. Statue.MaxHealth
			RVTest.WaitFor("the V3 destroys the statue", 90, function() return Statue.IsDead end, function()
				RVTest.Log("statue had " .. hp .. " HP when the V3 arrived")
				RVTest.WaitFor("Harriers sent", 10, function() return #FortBradley.GetActorsByType("orca") > 0 end, function() end)
				RVTest.WaitFor("Fort Bradley objective", 75, function() return FortObjective ~= nil end, Fort)
			end)
		end)
	end)
end

Fort = function()
	RVTest.Expect(not Allies.IsObjectiveFailed(DreadnoughtObjective), "statue loss after the V3 phase is not a failure")
	RVTest.EnterCellTag("Change House 2a", Allies)
	RVTest.WaitFor("Fort Bradley handed over", 5, function()
		local cy = Utils.Where(RA2.Tagged("Change House 2b"), function(a) return a.Type == "gacnst" end)[1]
		return cy and cy.Owner == Allies
	end, function()
		RVTest.Expect(Allies.IsObjectiveCompleted(FortObjective), "fort objective completed")
		RVTest.WaitFor("supply base objective", 70, function() return BaseObjective ~= nil end, function()
			RVTest.WaitFor("V3 salvo", 40, function() return #Soviets.GetActorsByType("v3") > 0 end, function()
				Utils.Do(Soviets.GetActorsByTypes(SovietBaseTypes), function(a) a.Kill() end)
				RVTest.WaitFor("victory", 20, function() return Won end, function() end)
			end)
		end)
	end)
end
