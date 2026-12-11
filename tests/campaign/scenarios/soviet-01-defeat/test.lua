-- Losing every unit and building must fail the mission [Enable Mission Fail].
RVTest.Setup = function()
	Trigger.OnPlayerWon(USSR, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(USSR, function() RVTest.Pass("mission lost after losing everything") end)
	RVTest.After(35, function()
		Utils.Do(USSR.GetActors(), function(a) if a.HasProperty("Health") and not a.IsDead then a.Kill() end end)
	end)
	RVTest.After(70, function() RVTest.Fail("no defeat 35s after losing everything") end)
end
