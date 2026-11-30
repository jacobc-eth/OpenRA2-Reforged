-- Losing every unit and building fails the mission [_Loss (Occurs), _Loss (Game Over)].
RVTest.Setup = function()
	Trigger.OnPlayerWon(Allies, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(Allies, function()
		RVTest.Expect(Allies.IsObjectiveFailed(NukeObjective), "the nuke objective is the failed one")
		RVTest.Pass("mission lost when the player was wiped out")
	end)
	RVTest.After(3, function()
		Utils.Do(Allies.GetActors(), function(a)
			if a.HasProperty("Health") and not a.IsDead then a.Kill() end
		end)
	end)
	RVTest.After(25, function() RVTest.Fail("no defeat 22 s after losing everything") end)
end
