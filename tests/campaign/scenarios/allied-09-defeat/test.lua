-- Losing everything after the landing fails the mission [_Loss].
RVTest.Setup = function()
	Trigger.OnPlayerWon(Allies, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(Allies, function()
		RVTest.Expect(Allies.IsObjectiveFailed(BaseObjective), "objective failed")
		RVTest.Pass("mission lost when the SEALs were wiped out")
	end)
	RVTest.WaitFor("SEALs landed", 60, function() return Landed end, function()
		RVTest.After(5, function()
			Utils.Do(Allies.GetActors(), function(a)
				if a.HasProperty("Health") and not a.IsDead then a.Kill() end
			end)
		end)
	end)
	RVTest.After(120, function() RVTest.Fail("no defeat after losing everything") end)
end
