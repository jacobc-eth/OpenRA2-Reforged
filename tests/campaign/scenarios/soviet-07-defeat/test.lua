-- Losing the Battle Lab fails the mission [LabDestroyed].
RVTest.Setup = function()
	Trigger.OnPlayerWon(USSR, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(USSR, function()
		if LabLost ~= "MISSION:Sov07j" then return RVTest.Fail("lost, but not because the lab was destroyed: " .. tostring(LabLost)) end
		RVTest.Pass("mission lost after the Battle Lab was destroyed")
	end)
	RVTest.After(20, function() Lab.Kill() end)
	RVTest.After(45, function() RVTest.Fail("no defeat 25 s after losing the lab") end)
end
