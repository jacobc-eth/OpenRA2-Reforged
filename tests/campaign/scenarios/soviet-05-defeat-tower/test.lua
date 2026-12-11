-- Losing the Paris Tower fails the mission [Tower Destroyed].
RVTest.Setup = function()
	Trigger.OnPlayerWon(USSR, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(USSR, function() RVTest.Pass("mission lost with the tower") end)
	RVTest.After(10, function() Tower.Kill() end)
	RVTest.After(30, function() RVTest.Fail("no defeat 20 s after the tower fell") end)
end
