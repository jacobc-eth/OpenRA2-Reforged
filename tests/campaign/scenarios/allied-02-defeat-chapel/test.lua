-- Destroying the Chapel before it is captured fails the mission [Chapel Destroyed].
RVTest.Setup = function()
	Trigger.OnPlayerWon(Allies, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(Allies, function()
		RVTest.Expect(ChapelObjective ~= nil and Allies.IsObjectiveFailed(ChapelObjective), "the Chapel objective is the failed one")
		RVTest.Expect(not Allies.IsObjectiveFailed(TanyaObjective), "Tanya's objective is not failed")
		RVTest.Pass("mission lost when the Chapel was destroyed")
	end)
	RVTest.After(10, function() Chapel.Kill() end)
	RVTest.After(30, function() RVTest.Fail("no defeat 20s after the Chapel was destroyed") end)
end
