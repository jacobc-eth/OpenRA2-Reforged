-- Destroying the White House also ends the mission in victory, like capturing it [WHDestroyed, WhiteHouseTaken2].
RVTest.Setup = function()
	Trigger.OnPlayerLost(USSR, function() RVTest.Fail("player lost") end)
	Trigger.OnPlayerWon(USSR, function()
		if WhiteHouseTaken ~= "destroyed" then return RVTest.Fail("won, but not by destroying the White House") end
		RVTest.Pass("mission won after the White House was destroyed")
	end)
	RVTest.After(10, function() WhiteHouse.Kill() end)
	RVTest.After(30, function() RVTest.Fail("no victory 20 s after destroying the White House") end)
end
