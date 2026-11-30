-- Tanya's death fails the mission [_Loss (Tanya KIA)] (armed 50 s in).
RVTest.Setup = function()
	Trigger.OnPlayerWon(Allies, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(Allies, function()
		RVTest.Expect(TanyaObjective ~= nil and Allies.IsObjectiveFailed(TanyaObjective), "the Tanya objective is the failed one")
		RVTest.Pass("mission lost when Tanya died")
	end)
	RVTest.WaitFor("Tanya lands", 50, function() return Tanya.IsInWorld end, function()
		RVTest.After(30, function() Tanya.Kill() end)
	end)
	RVTest.After(120, function() RVTest.Fail("no defeat after Tanya died") end)
end
