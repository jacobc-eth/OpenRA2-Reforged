-- Losing every unit and building fails the mission [PlayerLoss].
RVTest.Setup = function()
	Trigger.OnPlayerWon(USSR, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(USSR, function()
		if not PlayerLost then return RVTest.Fail("lost, but not through PlayerLoss") end
		RVTest.Pass("mission lost after losing everything")
	end)
	RVTest.After(10, function()
		Utils.Do(USSR.GetActors(), function(a) if a.HasProperty("Health") and not a.IsDead then a.Kill() end end)
	end)
	RVTest.After(30, function() RVTest.Fail("no defeat 20 s after losing everything") end)
end
