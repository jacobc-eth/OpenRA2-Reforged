-- The Amplifier's countdown running out fails the mission [PlayerLoss1a-e]: the player's forces change hands.
Schedule.Objective2Delay = 3
Schedule.Countdown = 30

RVTest.Setup = function()
	Trigger.OnPlayerWon(Allies, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(Allies, function()
		RVTest.Expect(AmplifierActivated, "lost to the Amplifier")
		RVTest.Expect(#Dominated.GetActors() > 0, "the player's forces went over to Yuri")
		RVTest.Pass("mission lost when the countdown ran out")
	end)
	RVTest.After(3, function()
		Actor.Create("gacnst", true, { Owner = Allies, Location = RA2.WP(39) })
	end)
	RVTest.WaitFor("countdown", 20, function() return TimerRunning end, function() end)
	RVTest.After(120, function() RVTest.Fail("no defeat after the countdown") end)
end
