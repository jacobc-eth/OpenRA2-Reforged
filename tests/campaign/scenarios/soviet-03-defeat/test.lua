-- Losing the Psychic Beacon must fail the mission and stop the timer [Beacon Destroyed, Player Loses].
RVTest.Setup = function()
	Trigger.OnPlayerWon(USSR, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(USSR, function()
		if not BeaconLost then return RVTest.Fail("lost, but not because of the beacon") end
		RVTest.Expect(not TimerRunning, "timer stopped")
		RVTest.Pass("mission lost after the beacon was destroyed")
	end)
	RVTest.After(5, function()
		Lab.Owner = USSR
		RVTest.WaitFor("beacon handed over", 30, function()
			return PsychicBeacon ~= nil and PsychicBeacon.Owner == USSR
		end, function()
			RVTest.After(20, function() PsychicBeacon.Kill() end)
			RVTest.After(40, function() RVTest.Fail("no defeat 20s after losing the beacon") end)
		end)
	end)
end
