-- Losing every unit and building fails the mission [Player Loses]; it isn't checked before 20 s.
RVTest.Setup = function()
	Trigger.OnPlayerWon(USSR, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(USSR, function()
		RVTest.Expect(DateTime.GameTime >= DateTime.Seconds(20), "not before 20 s")
		RVTest.Pass("mission lost after losing everything")
	end)
	RVTest.WaitFor("the landing waves ashore", 60, function() return TransportsUnloaded end, function()
		Utils.Do(USSR.GetActors(), function(a) if a.HasProperty("Health") and not a.IsDead then a.Kill() end end)
		RVTest.After(30, function() RVTest.Fail("no defeat 30 s after losing everything") end)
	end)
end
