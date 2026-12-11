-- Tanya's death fails the mission [Enable Failure]; so does losing the statue to the Dreadnoughts
-- before the scripted V3 attack [Enable Failure 2] (checked second, in a fresh objective state).
RVTest.Setup = function()
	Trigger.OnPlayerWon(Allies, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(Allies, function()
		RVTest.Expect(Allies.IsObjectiveFailed(TanyaObjective), "the Tanya objective is the failed one")
		RVTest.Pass("mission lost when Tanya died")
	end)
	RVTest.After(10, function() Tanya.Kill() end)
	RVTest.After(30, function() RVTest.Fail("no defeat 20s after Tanya died") end)
end
