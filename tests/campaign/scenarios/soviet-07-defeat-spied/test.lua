-- An Allied spy infiltrating the Battle Lab fails the mission [LabSpied]. The spy is sent by the mission's own spy
-- logic (SpyRun, with the lab as its only target) and can't be shot here (rules.yaml).
RVTest.Setup = function()
	Trigger.OnPlayerWon(USSR, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(USSR, function()
		if LabLost ~= "MISSION:Sov07i" then return RVTest.Fail("lost, but not because of the spy: " .. tostring(LabLost)) end
		RVTest.Pass("mission lost after a spy infiltrated the Battle Lab")
	end)
	RVTest.After(10, function()
		-- The player's dogs would sniff him out.
		Utils.Do(USSR.GetActorsByType("dog"), function(d) d.Destroy() end)
		local spy = Actor.Create("spy", true, { Owner = SpyHouse, Location = Lab.Location + CVec.New(4, 4) })
		SpyRun(spy, { "Lab" })
	end)
	RVTest.After(90, function() RVTest.Fail("no defeat 80 s after sending the spy") end)
end
