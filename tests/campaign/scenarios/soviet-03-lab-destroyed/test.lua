-- Destroying the Battle Lab before capturing it fails the mission [Lab Damaged, Lab Destroyed, Player Loses].
RVTest.Setup = function()
	Trigger.OnPlayerWon(USSR, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(USSR, function()
		if not LabLost then return RVTest.Fail("lost, but not because of the lab") end
		RVTest.Expect(PsychicBeacon == nil, "no beacon without the lab")
		RVTest.Pass("mission lost after the Battle Lab was destroyed")
	end)
	RVTest.After(15, function() Lab.Kill() end)
	RVTest.After(40, function() RVTest.Fail("no defeat 25s after losing the lab") end)
end
