-- Losing everything fails the mission [PlayerLoss].
RVTest.Setup = function()
	Trigger.OnPlayerWon(USSR, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(USSR, function() RVTest.Pass("mission lost after losing everything") end)
	RVTest.After(15, function()
		Utils.Do(USSR.GetActors(), function(a) if a.HasProperty("Health") and not a.IsDead then a.Kill() end end)
	end)
	RVTest.After(40, function() RVTest.Fail("no defeat 25 s after losing everything") end)
end
