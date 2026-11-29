-- Losing every unit and building fails the mission [Player Dead, _Lose Condition, Loser].
RVTest.Setup = function()
	Trigger.OnPlayerWon(USSR, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(USSR, function()
		if not PlayerWiped then return RVTest.Fail("lost, but not because everything was destroyed") end
		RVTest.Pass("mission lost after losing everything")
	end)
	RVTest.WaitFor("landing party ashore", 90, function()
		return #USSR.GetActorsByType("smcv") == 1 and USSR.GetActorsByType("smcv")[1].IsInWorld
	end, function()
		Utils.Do(USSR.GetActors(), function(a)
			if a.HasProperty("Health") and not a.IsDead then a.Kill() end
		end)
		RVTest.After(20, function() RVTest.Fail("no defeat after losing everything") end)
	end)
end
