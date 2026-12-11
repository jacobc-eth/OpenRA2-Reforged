-- Losing Tanya fails the mission [Tanya Dies, Tanya Dies 2, Mission Failed].
RVTest.Setup = function()
	Trigger.OnPlayerWon(Allies, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(Allies, function()
		RVTest.Expect(TanyaLost, "lost with Tanya")
		RVTest.Pass("mission lost with Tanya")
	end)
	RVTest.After(30, function() Tanya.Kill() end)
	RVTest.After(60, function() RVTest.Fail("no defeat after Tanya died") end)
end
