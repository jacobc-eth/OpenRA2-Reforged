-- Allied 12: losing the Kremlin fails the mission [Kremlin is Destroyed(2)], even after objective 1.

RVTest.Setup = function()
	Trigger.OnPlayerWon(Allies, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(Allies, function()
		RVTest.Expect(KremlinLost, "lost through the Kremlin")
		RVTest.Pass("mission lost with the Kremlin")
	end)
	RVTest.WaitFor("three SEALs on the ground", 90, function() return #Allies.GetActorsByType("ghost") == 3 end, function()
		CoilGuard.GetActorsByType("napowr")[1].Kill()
		RVTest.WaitFor("objective 1 completed", 10, function() return ReactorDown end, function()
			Kremlin.Kill()
			RVTest.After(20, function() RVTest.Fail("no defeat 20 s after the Kremlin fell") end)
		end)
	end)
end
