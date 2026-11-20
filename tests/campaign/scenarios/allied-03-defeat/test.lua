-- Destroying the White House fails the mission [WhiteHouseDestroyed].
RVTest.Setup = function()
	Trigger.OnPlayerWon(Allies, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(Allies, function()
		RVTest.Expect(BeaconObjective ~= nil and Allies.IsObjectiveFailed(BeaconObjective), "the Beacon objective is the failed one")
		RVTest.Pass("mission lost when the White House was destroyed")
	end)
	RVTest.After(40, function()
		RVTest.Expect(BeaconObjective ~= nil, "objective given")
		WhiteHouse.Kill()
	end)
	RVTest.After(60, function() RVTest.Fail("no defeat 20 s after the White House fell") end)
end
