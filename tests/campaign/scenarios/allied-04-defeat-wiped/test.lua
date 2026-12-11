-- Losing every unit and building fails the mission [PlayerLoss2], here after the MCV is safely ashore
-- (PlayerLoss3 is off) and the base is up.
RVTest.Setup = function()
	Trigger.OnPlayerWon(Allies, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(Allies, function()
		RVTest.Expect(Wiped, "lost by being wiped out")
		RVTest.Pass("mission lost when the player was wiped out")
	end)
	RVTest.After(5, function()
		Actor.Create("gacnst", true, { Owner = Allies, Location = RA2.WP(39) })
	end)
	RVTest.WaitFor("Construction Yard", 10, function() return ConYardBuilt end, function()
		RVTest.After(5, function()
			Utils.Do(Allies.GetActors(), function(a)
				if a.HasProperty("Health") and not a.IsDead and a.IsInWorld then a.Kill() end
			end)
		end)
	end)
	RVTest.After(60, function() RVTest.Fail("no defeat after losing everything") end)
end
