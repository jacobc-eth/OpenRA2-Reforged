-- Any damage to the President fails the mission [Pres is Dead].
RVTest.Setup = function()
	Trigger.OnPlayerWon(Latin, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(Latin, function()
		if not PresHurt then return RVTest.Fail("lost, but not because of the President") end
		RVTest.Pass("mission lost after the President was hurt")
	end)
	RVTest.WaitFor("President arrives", 60, function() return President ~= nil end, function()
		RVTest.After(5, function()
			President.Health = President.Health - 50
			RVTest.After(30, function() RVTest.Fail("no defeat 30s after hurting the President") end)
		end)
	end)
end
