-- Losing every Psi-Corps Trooper fails the mission [Enable Yuri Dead, Yuri's are Dead]; not before 1:40.
RVTest.Setup = function()
	Trigger.OnPlayerWon(Latin, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(Latin, function()
		if not PsiCorpsLost then return RVTest.Fail("lost, but not because of the Psi-Corps") end
		if DateTime.GameTime < DateTime.Seconds(Schedule.YuriDeadCheck) then return RVTest.Fail("lost before 1:40") end
		RVTest.Pass("mission lost after the Psi-Corps Troopers died")
	end)
	RVTest.WaitFor("Psi-Corps landed", 60, function() return #PsiCorps == YuriDropSize[Difficulty] end, function()
		Utils.Do(Latin.GetActorsByType("yuri"), function(y) y.Kill() end)
		RVTest.After(100, function() RVTest.Fail("no defeat after losing the Psi-Corps") end)
	end)
end
