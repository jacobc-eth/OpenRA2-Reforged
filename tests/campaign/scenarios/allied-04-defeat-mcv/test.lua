-- Losing the MCV's landing craft before the MCV is ashore fails the mission [PlayerLoss3].
RVTest.Setup = function()
	Trigger.OnPlayerWon(Allies, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(Allies, function()
		RVTest.Expect(MCVLost, "lost with the MCV")
		RVTest.Pass("mission lost with the MCV")
	end)
	RVTest.WaitFor("landing craft", 20, function() return MCVTransport ~= nil end, function()
		RVTest.After(5, function() MCVTransport.Kill() end)
	end)
	RVTest.After(40, function() RVTest.Fail("no defeat after the MCV sank") end)
end
