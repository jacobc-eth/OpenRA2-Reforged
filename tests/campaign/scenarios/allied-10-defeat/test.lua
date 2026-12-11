-- Destroying Einstein's laboratory fails the mission [Loss Einstein KIA, _Loss (Game Over)].
RVTest.Setup = function()
	Trigger.OnPlayerWon(Allies, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(Allies, function()
		RVTest.Expect(Allies.IsObjectiveFailed(LabObjective), "the laboratory objective is the failed one")
		RVTest.Pass("mission lost when the laboratory was destroyed")
	end)
	RVTest.After(30, function()
		RVTest.Expect(Lab ~= nil and not Lab.IsDead, "laboratory standing")
		Lab.Kill()
	end)
	RVTest.After(50, function() RVTest.Fail("no defeat 20 s after the laboratory fell") end)
end
