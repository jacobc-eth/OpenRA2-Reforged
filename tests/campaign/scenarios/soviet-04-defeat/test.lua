-- Soviet 04: losing every unit and building fails the mission [Loss].

RVTest.Setup = function()
	Trigger.OnPlayerWon(USSR, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(USSR, function()
		RVTest.Expect(Lost, "lost through [Loss]")
		RVTest.Pass("mission lost after the player's base died")
	end)
	RVTest.After(5, function()
		Utils.Do(USSR.GetActors(), function(a) if a.HasProperty("Health") and not a.IsDead then a.Kill() end end)
		RVTest.After(20, function() RVTest.Fail("no defeat 20 s after losing everything") end)
	end)
end
