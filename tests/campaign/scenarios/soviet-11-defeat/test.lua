-- Losing every unit and building fails the mission [Lose Condition 1, MISSION FAIL].
RVTest.Setup = function()
	Trigger.OnPlayerWon(USSR, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(USSR, function()
		if not PlayerWiped then return RVTest.Fail("lost, but not because everything was destroyed") end
		RVTest.Pass("mission lost after losing everything")
	end)
	RVTest.After(20, function()
		Utils.Do(USSR.GetActors(), function(a) if a.HasProperty("Health") and not a.IsDead then a.Kill() end end)
	end)
	RVTest.After(50, function() RVTest.Fail("no defeat 30s after losing everything") end)
end
