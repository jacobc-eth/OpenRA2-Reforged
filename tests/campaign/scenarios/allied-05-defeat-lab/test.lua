-- Destroying the Battle Lab fails the mission [BattleLab Destroyed, Mission Failed].
RVTest.Setup = function()
	Trigger.OnPlayerWon(Allies, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(Allies, function()
		RVTest.Expect(LabDestroyed, "lost with the lab")
		RVTest.Pass("mission lost with the Battle Lab")
	end)
	RVTest.After(20, function() Lab.Kill() end)
	RVTest.After(45, function() RVTest.Fail("no defeat after the lab was destroyed") end)
end
