-- [WCD Captured]: an Engineer taking the Weather Control Device after the Battle Lab wins too. Engineers
-- capture through an order Lua can't issue, so the test hands both buildings over, after checking the device
-- is inside the playable area and capturable.
-- map.yaml Bounds 1,30,86,270 (u = (x - y) / 2, v = x + y).
InPlayableArea = function(c)
	local u, v = math.floor((c.X - c.Y) / 2), c.X + c.Y
	return u >= 1 and u < 87 and v >= 30 and v < 300
end

RVTest.Setup = function()
	RVTest.Expect(WCD ~= nil and InPlayableArea(WCD.Location), "Weather Control Device inside the playable area")
	RVTest.Expect(WCD.HasProperty("Owner"), "device has an owner")
	if RVTest.Done then return end
	Trigger.OnPlayerLost(USSR, function() RVTest.Fail("player lost") end)
	Trigger.OnPlayerWon(USSR, function()
		if not WCDCapturedByPlayer or not LabCaptured then return RVTest.Fail("won without capturing the lab and the device") end
		RVTest.Pass("mission won by capturing the device")
	end)
	RVTest.After(20, function()
		BattleLab.Owner = USSR
		RVTest.WaitFor("lab captured", 5, function() return LabCaptured end, function()
			RVTest.After(5, function()
				WCD.Owner = USSR
				RVTest.After(30, function() RVTest.Fail("no victory after capturing the device") end)
			end)
		end)
	end)
end
