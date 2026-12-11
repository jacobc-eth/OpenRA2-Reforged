-- Destroying the Battle Lab before it is captured fails the mission [BL Damaged, BL Destroyed, Loser].
RVTest.Setup = function()
	Trigger.OnPlayerWon(USSR, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(USSR, function()
		if not LabLost then return RVTest.Fail("lost, but not because of the lab") end
		RVTest.Expect(LabWarned, "'do not destroy' warning shown")
		RVTest.Pass("mission lost after the Battle Lab was destroyed")
	end)
	RVTest.After(20, function()
		BattleLab.Health = BattleLab.Health / 2
		RVTest.After(3, function()
			BattleLab.Kill()
			RVTest.After(20, function() RVTest.Fail("no defeat after losing the lab") end)
		end)
	end)
end
