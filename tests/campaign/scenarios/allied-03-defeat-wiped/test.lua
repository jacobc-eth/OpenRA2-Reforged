-- Losing every unit and building fails the mission [PlayerDestroyed], even before the objective is given.
RVTest.Setup = function()
	Trigger.OnPlayerWon(Allies, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(Allies, function() RVTest.Pass("mission lost when the player was wiped out") end)
	RVTest.After(5, function()
		Utils.Do(Allies.GetActors(), function(a)
			if a.HasProperty("Health") and not a.IsDead then a.Kill() end
		end)
	end)
	RVTest.After(25, function() RVTest.Fail("no defeat 20 s after losing everything") end)
end
