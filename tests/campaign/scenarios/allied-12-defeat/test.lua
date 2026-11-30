-- Allied 12: losing every unit fails the mission [Player Dead].

RVTest.Setup = function()
	Trigger.OnPlayerWon(Allies, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(Allies, function()
		RVTest.Expect(Lost and not KremlinLost, "lost through Player Dead")
		RVTest.Pass("mission lost after the player's units died")
	end)
	RVTest.WaitFor("three SEALs on the ground", 90, function() return #Allies.GetActorsByType("ghost") == 3 end, function()
		RVTest.After(3, function()
			Utils.Do(Allies.GetActors(), function(a) if a.HasProperty("Health") and not a.IsDead then a.Kill() end end)
			RVTest.After(20, function() RVTest.Fail("no defeat 20 s after losing everything") end)
		end)
	end)
end
