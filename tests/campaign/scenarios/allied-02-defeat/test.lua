-- Tanya's death fails the mission [Tanya Dead].
RVTest.Setup = function()
	Trigger.OnPlayerWon(Allies, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(Allies, function()
		RVTest.Expect(Allies.IsObjectiveFailed(TanyaObjective), "the Tanya objective is the failed one")
		RVTest.Pass("mission lost when Tanya died")
	end)
	RVTest.After(10, function() Tanya.Kill() end)
	RVTest.After(30, function() RVTest.Fail("no defeat 20s after Tanya died") end)
end
