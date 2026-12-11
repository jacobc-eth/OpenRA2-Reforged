-- Losing the Pentagon's wings and all its defences before taking command fails the mission [_Loss (Pentagon)].
RVTest.Setup = function()
	Trigger.OnPlayerWon(Allies, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(Allies, function()
		RVTest.Expect(PentagonLost, "lost through the Pentagon")
		RVTest.Expect(CommandObjective ~= nil and Allies.IsObjectiveFailed(CommandObjective), "objective 1 is the failed one")
		RVTest.Pass("mission lost when the Pentagon fell before the player took command")
	end)
	RVTest.After(5, function()
		RVTest.Expect(not CommandTaken, "the landing craft are still on the way")
		Utils.Do(Pentagon, function(a) if not a.IsDead then a.Kill() end end)
	end)
	RVTest.After(25, function() RVTest.Fail("no defeat 20 s after the Pentagon fell") end)
end
